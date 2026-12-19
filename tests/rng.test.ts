import { test } from 'node:test';
import assert from 'node:assert/strict';
import { SplitMix64, mulLow64Hex } from '../build/node/core/Rng.ts';
import { golden, hex64, sameBits } from './util.ts';

interface RngCase { seed: string; longs: string[]; ints: number[][]; doubles: number[]; ranged: number[] }
interface Lin { runSeed: string; n: string; longs: string[] }

function seedHiLo(s: string): [number, number] {
  const v = BigInt.asUintN(64, BigInt(s));
  return [Number(v >> 32n), Number(v & 0xFFFFFFFFn)];
}

test('SplitMix64: первые 24 числа совпадают с Kotlin бит-в-бит', () => {
  const g = golden<{ cases: RngCase[]; linear: Lin[] }>('rng.json');
  for (const c of g.cases) {
    const [hi, lo] = seedHiLo(c.seed);
    const r = new SplitMix64(hi, lo);
    c.longs.forEach((want, i) => {
      r.nextLong();
      assert.equal(hex64(r.lastHi(), r.lastLo()), want, `seed ${c.seed} #${i}`);
    });
  }
});

test('SplitMix64: nextInt(bound), nextDouble(), nextDouble(from, until) совпадают', () => {
  const g = golden<{ cases: RngCase[] }>('rng.json');
  const bounds = [1, 2, 3, 5, 7, 10, 48, 1000, 65537];
  for (const c of g.cases) {
    const [hi, lo] = seedHiLo(c.seed);
    const r2 = new SplitMix64(hi, lo);
    bounds.forEach((b, bi) => {
      const got = [0, 1, 2, 3].map(() => r2.nextInt(b));
      assert.deepEqual(got, c.ints[bi], `seed ${c.seed} bound ${b}`);
    });
    const r3 = new SplitMix64(hi, lo);
    c.doubles.forEach((want, i) => sameBits(r3.nextDouble(), want, `double ${c.seed}#${i}`));
    const r4 = new SplitMix64(hi, lo);
    c.ranged.forEach((want, i) => sameBits(r4.nextDoubleRange(-3.0, 8.5), want, `ranged ${c.seed}#${i}`));
  }
});

test('SplitMix64.fromNumber и fromLinear (runSeed·1000003+n по модулю 2^64) совпадают с Kotlin Long', () => {
  const g = golden<{ cases: RngCase[]; linear: Lin[] }>('rng.json');
  for (const c of g.cases) {
    const asNum = Number(BigInt(c.seed));
    if (!Number.isSafeInteger(asNum)) continue;
    const r = SplitMix64.fromNumber(asNum);
    const [hi, lo] = seedHiLo(c.seed);
    const ref = new SplitMix64(hi, lo);
    for (let i = 0; i < 6; i++) {
      r.nextLong(); ref.nextLong();
      assert.equal(hex64(r.lastHi(), r.lastLo()), hex64(ref.lastHi(), ref.lastLo()), `fromNumber(${c.seed})`);
    }
  }
  for (const l of g.linear) {
    const r = SplitMix64.fromLinear(Number(l.runSeed), 1000003, Number(l.n));
    l.longs.forEach((want, i) => {
      r.nextLong();
      assert.equal(hex64(r.lastHi(), r.lastLo()), want, `linear ${l.runSeed},${l.n} #${i}`);
    });
  }
});

test('64-битное умножение по модулю 2^64 (на 20 000 случайных пар) совпадает с BigInt', () => {
  const r = new SplitMix64(0xDEADBEEF, 0x12345678);
  for (let i = 0; i < 20000; i++) {
    r.nextLong(); const ah = r.lastHi(), al = r.lastLo();
    r.nextLong(); const bh = r.lastHi(), bl = r.lastLo();
    const a = (BigInt(ah) << 32n) | BigInt(al);
    const b = (BigInt(bh) << 32n) | BigInt(bl);
    const want = BigInt.asUintN(64, a * b).toString(16).padStart(16, '0');
    assert.equal(mulLow64Hex(ah, al, bh, bl), want);
  }
});
