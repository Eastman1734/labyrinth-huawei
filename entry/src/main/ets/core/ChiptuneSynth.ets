/**
 * 8-битный синтезатор в стиле NES, нотами в коде (порт ChiptuneSynth.kt). Каналы: импульсная мелодия (скважность 50%),
 * импульсное арпеджио (25%), треугольный бас (+ тихая октава квадратом), шумовая ударная (бочка, малый барабан, хэт).
 * PCM 16 бит моно, 22050 Гц строится кодом; результат детерминирован. Все накопления — в Float32Array,
 * ровно как FloatArray в оригинале, чтобы округления совпадали.
 *
 * Две песни: тема меню (ля минор, 30.0 с) и победная фанфара финала (до мажор, 20.0 с).
 */
export const SAMPLE_RATE: number = 22050;
const PEAK: number = 0.9;

export class Chord {
  readonly name: string;
  readonly bass: number;
  readonly arp: number[];

  constructor(name: string, bass: number, arp: number[]) {
    this.name = name;
    this.bass = bass;
    this.arp = arp;
  }

  /** Классы высот арпеджио (нота mod 12), по возрастанию. */
  pitchClasses(): number[] {
    const out: number[] = [];
    for (const n of this.arp) {
      const pc = n % 12;
      if (out.indexOf(pc) < 0) {
        out.push(pc);
      }
    }
    return out;
  }
}

export enum ArpMode {
  NONE = 0,
  PATTERN = 1,
  HOLD = 2,
}

export enum BassMode {
  NONE = 0,
  PULSE = 1,
  HOLD = 2,
}

/** Флаги ударных в такте. */
export class Drums {
  static readonly KICK: number = 1;   // бочка на долях 1 и 3
  static readonly SNARE: number = 2;  // малый барабан на долях 2 и 4
  static readonly HAT: number = 4;    // хэт на каждой «и»
  static readonly FILL: number = 8;   // дробь малого барабана шестнадцатыми на последней доле
  static readonly KICK1: number = 16; // одна бочка на первой доле
}

/**
 * Песня: темп, число тактов, аккорды и мелодия по тактам, режимы каналов по тактам.
 * lead[bar] — плоский список пар [нота MIDI, длительность в восьмых, нота, длительность, …]; нота 0 — пауза; сумма длительностей — 8.
 */
export class Song {
  readonly name: string;
  readonly bpm: number;
  readonly bars: number;
  readonly chords: Chord[];
  readonly lead: number[][];
  readonly arp: (bar: number) => ArpMode;
  readonly bass: (bar: number) => BassMode;
  readonly drums: (bar: number) => number;
  readonly fadeOutS: number;

  constructor(name: string, bpm: number, bars: number, chords: Chord[], lead: number[][],
    arp: (bar: number) => ArpMode, bass: (bar: number) => BassMode, drums: (bar: number) => number, fadeOutS: number) {
    if (chords.length !== bars || lead.length !== bars) {
      throw new Error(name + ': аккордов ' + chords.length + ', мелодия ' + lead.length + ', тактов ' + bars);
    }
    this.name = name;
    this.bpm = bpm;
    this.bars = bars;
    this.chords = chords;
    this.lead = lead;
    this.arp = arp;
    this.bass = bass;
    this.drums = drums;
    this.fadeOutS = fadeOutS;
  }

  get durationS(): number {
    return this.bars * 4 * 60.0 / this.bpm;
  }
}

// ---- ноты (MIDI): A4 = 69 ------------------------------------------------------------------------
const AM: Chord = new Chord('Am', 45, [57, 60, 64, 69]);
const F: Chord = new Chord('F', 41, [53, 57, 60, 65]);
const C: Chord = new Chord('C', 48, [55, 60, 64, 67]);
const G: Chord = new Chord('G', 43, [55, 59, 62, 67]);
const DM: Chord = new Chord('Dm', 50, [57, 62, 65, 69]);
const E: Chord = new Chord('E', 40, [52, 56, 59, 64]);

const THEME_A: number[][] = [
  [76, 2, 72, 1, 76, 1, 81, 2, 76, 1, 72, 1], // Am
  [77, 2, 72, 1, 77, 1, 81, 2, 77, 1, 72, 1], // F
  [79, 2, 76, 1, 79, 1, 84, 2, 79, 1, 76, 1], // C
  [79, 2, 74, 1, 79, 1, 83, 2, 79, 1, 74, 1], // G
];
const THEME_B: number[][] = [
  [77, 3, 76, 1, 74, 2, 69, 2], // Dm
  [72, 3, 71, 1, 69, 2, 64, 2], // Am
  [71, 2, 68, 2, 71, 2, 76, 2], // E
  [81, 4, 0, 2, 76, 2],         // Am
];

function menuLead(bar: number): number[] {
  if (bar === 2) {
    return [76, 2, 72, 2, 67, 4];
  } else if (bar === 3) {
    return [71, 2, 74, 2, 79, 4];
  } else if (bar >= 4 && bar <= 7) {
    return THEME_A[bar - 4];
  } else if (bar >= 8 && bar <= 11) {
    return THEME_B[bar - 8];
  } else if (bar === 12) {
    return THEME_A[0];
  } else if (bar === 13) {
    return THEME_A[1];
  } else if (bar === 14) {
    return THEME_A[3];
  } else if (bar === 15) {
    return [81, 8];
  }
  return [];
}

function menuLeadAll(): number[][] {
  const out: number[][] = [];
  for (let b = 0; b < 16; b++) {
    out.push(menuLead(b));
  }
  return out;
}

function menuDrums(bar: number): number {
  switch (bar) {
    case 0: return 0;
    case 1: return Drums.KICK | Drums.HAT;
    case 15: return Drums.KICK1;
    case 3:
    case 11: return Drums.KICK | Drums.SNARE | Drums.HAT | Drums.FILL;
    default: return Drums.KICK | Drums.SNARE | Drums.HAT;
  }
}

function victoryDrums(bar: number): number {
  switch (bar) {
    case 0: return 0;
    case 1: return Drums.KICK | Drums.SNARE;
    case 7:
    case 10: return Drums.KICK | Drums.SNARE | Drums.HAT | Drums.FILL;
    case 11: return Drums.KICK1;
    default: return Drums.KICK | Drums.SNARE | Drums.HAT;
  }
}

/**
 * Тема меню: такты 1–4 вступление, 5–8 тема A (Am F C G), 9–12 тема B (Dm Am E Am), 13–16 тема A с каденцией и затуханием.
 */
export const MENU_SONG: Song = new Song('menu', 128.0, 16,
  [AM, F, C, G, AM, F, C, G, DM, AM, E, AM, AM, F, G, AM],
  menuLeadAll(),
  (bar: number): ArpMode => bar < 15 ? ArpMode.PATTERN : ArpMode.HOLD,
  (bar: number): BassMode => bar === 0 ? BassMode.NONE : (bar === 15 ? BassMode.HOLD : BassMode.PULSE),
  menuDrums,
  1.2);

/** Победная фанфара финала (до мажор, 144 уд/мин, 12 тактов = 20.0 с — ровно длина мультика). */
export const VICTORY_SONG: Song = new Song('victory', 144.0, 12,
  [C, C, F, G, C, AM, F, G, C, F, G, C],
  [
    [67, 1, 72, 1, 76, 1, 79, 3, 76, 1, 79, 1], // C   горн
    [84, 3, 79, 1, 84, 4],                       // C   верхняя до
    [81, 2, 77, 1, 81, 1, 84, 2, 81, 1, 77, 1], // F
    [86, 2, 83, 1, 79, 1, 86, 2, 83, 1, 79, 1], // G
    [84, 2, 79, 1, 76, 1, 79, 2, 76, 1, 72, 1], // C
    [81, 2, 76, 1, 72, 1, 76, 2, 72, 1, 69, 1], // Am
    [77, 3, 81, 1, 84, 2, 81, 2],                // F   подъём
    [83, 3, 86, 1, 88, 4],                       // G
    [84, 2, 88, 2, 84, 2, 79, 2],                // C   тема выше
    [84, 2, 81, 2, 77, 4],                       // F
    [86, 2, 83, 2, 79, 2, 83, 2],                // G   каденция
    [84, 8],                                     // C   финал
  ],
  (bar: number): ArpMode => bar < 11 ? ArpMode.PATTERN : ArpMode.HOLD,
  (bar: number): BassMode => (bar === 0 || bar === 11) ? BassMode.HOLD : BassMode.PULSE,
  victoryDrums,
  1.0);

export function totalSamples(song: Song, sampleRate: number = SAMPLE_RATE): number {
  return Math.round(song.durationS * sampleRate);
}

const ARP_PATTERN: number[] = [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1, 0, 1, 2, 1];

export function midiToHz(n: number): number {
  return 440.0 * Math.pow(2.0, (n - 69) / 12.0);
}

// ---- огибающие и генераторы -------------------------------------------------------------------

class Env {
  readonly attack: number;
  readonly decay: number;
  readonly sustain: number;
  readonly release: number;

  constructor(attack: number, decay: number, sustain: number, release: number) {
    this.attack = attack;
    this.decay = decay;
    this.sustain = sustain;
    this.release = release;
  }

  private body(x: number): number {
    if (x < this.attack) {
      return x / this.attack;
    } else if (x < this.attack + this.decay) {
      return 1.0 - (1.0 - this.sustain) * ((x - this.attack) / this.decay);
    }
    return this.sustain;
  }

  level(t: number, len: number): number {
    if (t <= len) {
      return this.body(t);
    }
    return this.body(len) * Math.max(1.0 - (t - len) / this.release, 0.0);
  }
}

const LEAD_ENV: Env = new Env(0.004, 0.12, 0.65, 0.04);
const ARP_ENV: Env = new Env(0.002, 0.07, 0.25, 0.01);
const BASS_ENV: Env = new Env(0.003, 0.10, 0.75, 0.03);

/** 15-битный регистр сдвига как у шумового канала NES. */
class Lfsr {
  private reg: number = 1;
  private acc: number = 0.0;

  next(rate: number, sr: number): number {
    this.acc += rate / sr;
    while (this.acc >= 1.0) {
      const bit = (this.reg ^ (this.reg >> 1)) & 1;
      this.reg = (this.reg >> 1) | (bit << 14);
      this.acc -= 1.0;
    }
    return (this.reg & 1) === 0 ? 1.0 : -1.0;
  }
}

const WAVE_PULSE: number = 0;
const WAVE_TRIANGLE: number = 1;

function wave(w: number, phase: number, duty: number): number {
  if (w === WAVE_PULSE) {
    // импульс с нулевым средним: иначе несимметричная скважность даёт постоянное смещение
    return (phase < duty ? 1.0 - duty : -duty) * 2.0;
  }
  return 4.0 * Math.abs(phase - 0.5) - 1.0;
}

const f32 = Math.fround;

/** Одна нота тонального канала; сэмплы добавляются в buf. kind: 0 — импульс, иначе треугольник. */
export function addTone(buf: Float32Array, sr: number, startS: number, lenS: number, hz: number, kind: number, duty: number,
  gain: number, attack: number, decay: number, sustain: number, release: number, vibrato: boolean = false): void {
  const env = new Env(attack, decay, sustain, release);
  const w = kind === 0 ? WAVE_PULSE : WAVE_TRIANGLE;
  const i0 = Math.round(startS * sr);
  const i1 = Math.min(buf.length, Math.round((startS + lenS + release) * sr));
  let phase = 0.0;
  for (let i = i0; i < i1; i++) {
    const t = (i - i0) / sr;
    let f = hz;
    if (vibrato && t > 0.15) {
      f *= Math.pow(2.0, 0.25 / 12.0 * Math.sin(2 * Math.PI * 5.5 * t));
    }
    phase += f / sr;
    phase -= Math.floor(phase);
    buf[i] = buf[i] + f32(wave(w, phase, duty) * env.level(t, lenS) * gain);
  }
}

function addKick(buf: Float32Array, sr: number, startS: number, gain: number): void {
  const i0 = Math.round(startS * sr);
  const i1 = Math.min(buf.length, i0 + Math.trunc(0.16 * sr));
  let phase = 0.0;
  for (let i = i0; i < i1; i++) {
    const t = (i - i0) / sr;
    phase += (45.0 + 120.0 * Math.exp(-t / 0.03)) / sr;
    phase -= Math.floor(phase);
    buf[i] = buf[i] + f32(wave(WAVE_TRIANGLE, phase, 0.5) * Math.exp(-t / 0.05) * gain);
  }
}

function addNoise(buf: Float32Array, sr: number, startS: number, lenS: number, rate: number, tau: number, gain: number,
  toneHz: number = 0.0): void {
  const lfsr = new Lfsr();
  const i0 = Math.round(startS * sr);
  const i1 = Math.min(buf.length, i0 + Math.trunc(lenS * sr));
  let phase = 0.0;
  for (let i = i0; i < i1; i++) {
    const t = (i - i0) / sr;
    let v = lfsr.next(rate, sr) * Math.exp(-t / tau);
    if (toneHz > 0) {
      phase += toneHz / sr;
      phase -= Math.floor(phase);
      v += 0.5 * wave(WAVE_TRIANGLE, phase, 0.5) * Math.exp(-t / 0.03);
    }
    buf[i] = buf[i] + f32(v * gain);
  }
}

/**
 * Строит песню. Длина — ровно totalSamples; пик нормирован на 0.9 полной шкалы; последние fadeOutS с — затухание.
 * Порядок вызовов внутри такта (арпеджио → бас → ударные → мелодия) фиксирован: он определяет порядок сложения
 * вещественных чисел, а значит и побайтовую воспроизводимость.
 */
export function renderSong(song: Song, sampleRate: number = SAMPLE_RATE): Int16Array {
  const sr = sampleRate;
  const n = totalSamples(song, sr);
  const buf = new Float32Array(n);
  const eighth = 60.0 / song.bpm / 2;
  const sixteenth = eighth / 2;
  const barS = eighth * 8;

  for (let bar = 0; bar < song.bars; bar++) {
    const t0 = bar * barS;
    const chord = song.chords[bar];

    // арпеджио
    const am = song.arp(bar);
    if (am === ArpMode.PATTERN) {
      for (let k = 0; k < 16; k++) {
        addTone(buf, sr, t0 + k * sixteenth, sixteenth * 0.9, midiToHz(chord.arp[ARP_PATTERN[k]]), 0, 0.25,
          0.14, ARP_ENV.attack, ARP_ENV.decay, ARP_ENV.sustain, ARP_ENV.release);
      }
    } else if (am === ArpMode.HOLD) {
      for (const tone of chord.arp) {
        addTone(buf, sr, t0, barS, midiToHz(tone), 0, 0.25, 0.08, 0.004, 0.3, 0.6, 0.2);
      }
    }

    // бас: треугольник + тихая квадратная октава
    const bm = song.bass(bar);
    if (bm === BassMode.PULSE) {
      for (let slot = 0; slot < 8; slot++) {
        const note = chord.bass + ((slot === 2 || slot === 6) ? 12 : 0);
        const s = t0 + slot * eighth;
        addTone(buf, sr, s, eighth * 0.85, midiToHz(note), 1, 0.5, 0.30, BASS_ENV.attack, BASS_ENV.decay, BASS_ENV.sustain, BASS_ENV.release);
        addTone(buf, sr, s, eighth * 0.85, midiToHz(note + 12), 0, 0.5, 0.06, BASS_ENV.attack, 0.08, 0.5, BASS_ENV.release);
      }
    } else if (bm === BassMode.HOLD) {
      addTone(buf, sr, t0, barS, midiToHz(chord.bass), 1, 0.5, 0.30, 0.003, 0.3, 0.7, 0.3);
    }

    // ударные
    const d = song.drums(bar);
    if ((d & (Drums.KICK | Drums.SNARE | Drums.HAT)) !== 0) {
      for (let slot = 0; slot < 8; slot++) {
        const s = t0 + slot * eighth;
        if ((d & Drums.KICK) !== 0 && slot % 4 === 0) {
          addKick(buf, sr, s, 0.45);
        }
        if ((d & Drums.SNARE) !== 0 && slot % 4 === 2) {
          addNoise(buf, sr, s, 0.16, 9000.0, 0.05, 0.28, 190.0);
        }
        if ((d & Drums.HAT) !== 0 && slot % 2 === 1) {
          addNoise(buf, sr, s, 0.05, 16000.0, 0.012, 0.10);
        }
      }
    }
    if ((d & Drums.FILL) !== 0) { // «заполнение» перед сменой темы
      for (let k = 0; k < 4; k++) {
        addNoise(buf, sr, t0 + 6 * eighth + k * sixteenth, 0.12, 9000.0, 0.05, 0.22, 190.0);
      }
    }
    if ((d & Drums.KICK1) !== 0) {
      addKick(buf, sr, t0, 0.45);
    }

    // мелодия
    let pos = 0;
    const lead = song.lead[bar];
    for (let q = 0; q + 1 < lead.length; q += 2) {
      const note = lead[q];
      const len = lead[q + 1];
      if (note !== 0) {
        addTone(buf, sr, t0 + pos * eighth, len * eighth * 0.95, midiToHz(note), 0, 0.5,
          0.30, LEAD_ENV.attack, LEAD_ENV.decay, LEAD_ENV.sustain, LEAD_ENV.release, len >= 4);
      }
      pos += len;
    }
  }

  // нормировка по пику и затухание хвоста
  let peak = 0;
  for (let i = 0; i < n; i++) {
    const a = Math.abs(buf[i]);
    if (a > peak) {
      peak = a;
    }
  }
  const k = peak > 0 ? f32(PEAK / peak) : 1;
  const fadeStart = n - Math.trunc(song.fadeOutS * sr);
  const out = new Int16Array(n);
  for (let i = 0; i < n; i++) {
    let v = f32(buf[i] * k);
    if (i >= fadeStart) {
      let f = f32((n - i) / (n - fadeStart));
      f = f < 0 ? 0 : (f > 1 ? 1 : f);
      v = f32(v * f);
    }
    let q = Math.round(f32(v * 32767));
    q = q < -32767 ? -32767 : (q > 32767 ? 32767 : q);
    out[i] = q;
  }
  return out;
}

/** Упаковка PCM 16 бит моно в WAV (RIFF, 44-байтный заголовок). */
export function toWav(pcm: Int16Array, sampleRate: number = SAMPLE_RATE): Uint8Array {
  const dataLen = pcm.length * 2;
  const out = new Uint8Array(44 + dataLen);
  let p = 0;
  const i32 = (v: number): void => {
    out[p++] = v & 0xFF;
    out[p++] = (v >> 8) & 0xFF;
    out[p++] = (v >> 16) & 0xFF;
    out[p++] = (v >> 24) & 0xFF;
  };
  const i16 = (v: number): void => {
    out[p++] = v & 0xFF;
    out[p++] = (v >> 8) & 0xFF;
  };
  const tag = (s: string): void => {
    for (let k = 0; k < s.length; k++) {
      out[p++] = s.charCodeAt(k);
    }
  };
  tag('RIFF');
  i32(36 + dataLen);
  tag('WAVE');
  tag('fmt ');
  i32(16);
  i16(1);
  i16(1);
  i32(sampleRate);
  i32(sampleRate * 2);
  i16(2);
  i16(16);
  tag('data');
  i32(dataLen);
  for (let i = 0; i < pcm.length; i++) {
    i16(pcm[i]);
  }
  return out;
}
