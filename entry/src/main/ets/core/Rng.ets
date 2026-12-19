import { clamp } from './MathUtil';

const TWO32: number = 4294967296;

// константы SplitMix64 (0x9E3779B97F4A7C15, 0xBF58476D1CE4E5B9, 0x94D049BB133111EB) в виде половинок uint32
const GOLDEN_HI: number = 0x9E3779B9;
const GOLDEN_LO: number = 0x7F4A7C15;
const MIX1_HI: number = 0xBF58476D;
const MIX1_LO: number = 0x1CE4E5B9;
const MIX2_HI: number = 0x94D049BB;
const MIX2_LO: number = 0x133111EB;

/**
 * SplitMix64 — маленький детерминированный генератор (порт Kotlin-класса SplitMix64).
 *
 * Состояние — 64 бита. В ArkTS нет Long, а BigInt в горячем коде медленный, поэтому 64-битная арифметика
 * (сложение, умножение по модулю 2^64, сдвиги) ведётся на двух половинах uint32 — результат бит-в-бит равен Kotlin.
 * Последовательность одинакова на любой платформе: seed однозначно задаёт лабиринт.
 */
export class SplitMix64 {
  private sHi: number;
  private sLo: number;
  private oHi: number = 0;
  private oLo: number = 0;

  /** Точное начальное состояние половинами uint32. */
  constructor(seedHi: number, seedLo: number) {
    this.sHi = seedHi >>> 0;
    this.sLo = seedLo >>> 0;
  }

  /** Seed из безопасного целого (|x| < 2^53); отрицательные — как дополнительный код Long. */
  static fromNumber(seed: number): SplitMix64 {
    return new SplitMix64(hiOf(seed), loOf(seed));
  }

  /** Seed = runSeed * mul + add по модулю 2^64 (как `runSeed * 1_000_003L + n` в Kotlin). */
  static fromLinear(runSeed: number, mul: number, add: number): SplitMix64 {
    // (hi,lo) * mul, где mul < 2^32
    const a = mulLow64(hiOf(runSeed), loOf(runSeed), 0, mul >>> 0);
    const b = add64(a.hi, a.lo, hiOf(add), loOf(add));
    return new SplitMix64(b.hi, b.lo);
  }

  /** Следующее 64-битное число; результат — в [lastHi] и [lastLo] (без выделения памяти). */
  nextLong(): void {
    // state += GOLDEN
    let s = this.sLo + GOLDEN_LO;
    this.sLo = s >>> 0;
    this.sHi = (this.sHi + GOLDEN_HI + (s > 0xFFFFFFFF ? 1 : 0)) >>> 0;
    let zHi = this.sHi;
    let zLo = this.sLo;
    // z = (z xor (z ushr 30)) * MIX1
    let tLo = ((zLo >>> 30) | (zHi << 2)) >>> 0;
    let tHi = zHi >>> 30;
    zLo = (zLo ^ tLo) >>> 0;
    zHi = (zHi ^ tHi) >>> 0;
    let m = mulLow64(zHi, zLo, MIX1_HI, MIX1_LO);
    zHi = m.hi;
    zLo = m.lo;
    // z = (z xor (z ushr 27)) * MIX2
    tLo = ((zLo >>> 27) | (zHi << 5)) >>> 0;
    tHi = zHi >>> 27;
    zLo = (zLo ^ tLo) >>> 0;
    zHi = (zHi ^ tHi) >>> 0;
    m = mulLow64(zHi, zLo, MIX2_HI, MIX2_LO);
    zHi = m.hi;
    zLo = m.lo;
    // return z xor (z ushr 31)
    tLo = ((zLo >>> 31) | (zHi << 1)) >>> 0;
    tHi = zHi >>> 31;
    this.oLo = (zLo ^ tLo) >>> 0;
    this.oHi = (zHi ^ tHi) >>> 0;
  }

  lastHi(): number {
    return this.oHi;
  }

  lastLo(): number {
    return this.oLo;
  }

  /** Равномерно в [0, bound): ((nextLong ushr 33) % bound). */
  nextInt(bound: number): number {
    if (!(bound > 0)) {
      throw new Error('bound must be positive');
    }
    this.nextLong();
    return (this.oHi >>> 1) % bound;
  }

  /** Равномерно в [0, 1): (nextLong ushr 11) * 2^-53. */
  nextDouble(): number {
    this.nextLong();
    const v53: number = this.oHi * 2097152 + (this.oLo >>> 11); // hi * 2^21 + (lo >>> 11): ровно 53 бита
    return v53 * (1.0 / 9007199254740992);
  }

  nextDoubleRange(from: number, until: number): number {
    return from + (until - from) * this.nextDouble();
  }
}

class Pair64 {
  hi: number = 0;
  lo: number = 0;
}

export function hiOf(x: number): number {
  return Math.floor(x / TWO32) >>> 0;
}

export function loOf(x: number): number {
  return (((x % TWO32) + TWO32) % TWO32) >>> 0;
}

function add64(aHi: number, aLo: number, bHi: number, bLo: number): Pair64 {
  const s = aLo + bLo;
  const r = new Pair64();
  r.lo = s >>> 0;
  r.hi = (aHi + bHi + (s > 0xFFFFFFFF ? 1 : 0)) >>> 0;
  return r;
}

/** Младшие 64 бита произведения двух 64-битных чисел (половинки uint32). Точно: все промежуточные < 2^53. */
function mulLow64(aHi: number, aLo: number, bHi: number, bLo: number): Pair64 {
  const a0 = aLo & 0xFFFF;
  const a1 = aLo >>> 16;
  const b0 = bLo & 0xFFFF;
  const b1 = bLo >>> 16;
  const p00 = a0 * b0;
  const p01 = a0 * b1;
  const p10 = a1 * b0;
  const p11 = a1 * b1;
  const mid = p01 + p10;                              // < 2^33
  const loTotal = p00 + (mid % 65536) * 65536;        // < 2^33
  const carry = Math.floor(loTotal / TWO32);
  const hiPart = p11 + Math.floor(mid / 65536) + carry + Math.imul(aHi, bLo) + Math.imul(aLo, bHi);
  const out = new Pair64();
  out.lo = loTotal >>> 0;
  out.hi = hiPart >>> 0;
  return out;
}

/** Нужен тестам: произведение 64×64 → младшие 64 бита, как строка hex (16 символов). */
export function mulLow64Hex(aHi: number, aLo: number, bHi: number, bLo: number): string {
  const r = mulLow64(aHi, aLo, bHi, bLo);
  return hex32(r.hi) + hex32(r.lo);
}

export function hex32(v: number): string {
  let s = (v >>> 0).toString(16);
  while (s.length < 8) {
    s = '0' + s;
  }
  return s;
}

/** Ограничение на случай, если кто-то передаст не-конечное число в seed. */
export function safeSeed(v: number): number {
  return clamp(Math.trunc(v), -9007199254740991, 9007199254740991);
}
