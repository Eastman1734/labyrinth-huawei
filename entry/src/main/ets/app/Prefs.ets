import { Progress } from '../core/Progress';

/** Хранилище «ключ → значение». На часах — @kit.ArkData preferences (platform/PrefsStorage.ets), в тестах — память. */
export interface KeyValueStore {
  getNumber(key: string, def: number): number;
  getBool(key: string, def: boolean): boolean;
  getString(key: string, def: string): string;
  putNumber(key: string, value: number): void;
  putBool(key: string, value: boolean): void;
  putString(key: string, value: string): void;
  remove(key: string): void;
}

export class MemoryStore implements KeyValueStore {
  private data: Map<string, number | boolean | string> = new Map<string, number | boolean | string>();

  getNumber(key: string, def: number): number {
    const v = this.data.get(key);
    return typeof v === 'number' ? v : def;
  }

  getBool(key: string, def: boolean): boolean {
    const v = this.data.get(key);
    return typeof v === 'boolean' ? v : def;
  }

  getString(key: string, def: string): string {
    const v = this.data.get(key);
    return typeof v === 'string' ? v : def;
  }

  putNumber(key: string, value: number): void {
    this.data.set(key, value);
  }

  putBool(key: string, value: boolean): void {
    this.data.set(key, value);
  }

  putString(key: string, value: string): void {
    this.data.set(key, value);
  }

  remove(key: string): void {
    this.data.delete(key);
  }
}

const RESETTABLE: string[] = ['gravity', 'wallFriction', 'restitution', 'rolling', 'calm', 'autoZero', 'parallax', 'debug',
  'music', 'vibro', 'vibroThreshold', 'vibroStrength', 'sensorEco', 'idleGate', 'wallBrightness', 'layers', 'lang'];

function f32(v: number): number {
  return Math.fround(v);
}

function clampInt(v: number, lo: number, hi: number): number {
  return v < lo ? lo : (v > hi ? hi : v);
}

/**
 * Все настройки и прогресс (порт Prefs.kt). Умолчания — здесь; «Сбросить настройки» возвращает их, не трогая прогресс.
 * Вещественные значения хранятся как float32, ровно как SharedPreferences.getFloat в оригинале (поэтому 1.6 читается как 1.600000023841858).
 */
export class Prefs {
  private readonly sp: KeyValueStore;

  constructor(store: KeyValueStore) {
    this.sp = store;
  }

  private d(key: string, def: number): number {
    return f32(this.sp.getNumber(key, f32(def)));
  }

  private putD(key: string, v: number): void {
    this.sp.putNumber(key, f32(v));
  }

  // физика
  get gravity(): number { return this.d('gravity', 1.6); }
  set gravity(v: number) { this.putD('gravity', v); }
  get wallFriction(): number { return this.d('wallFriction', 0.05); }
  set wallFriction(v: number) { this.putD('wallFriction', v); }
  get restitution(): number { return this.d('restitution', 0.35); }
  set restitution(v: number) { this.putD('restitution', v); }
  get rolling(): number { return this.d('rolling', 0.012); }
  set rolling(v: number) { this.putD('rolling', v); }
  // управление
  get calm(): boolean { return this.sp.getBool('calm', false); }
  set calm(v: boolean) { this.sp.putBool('calm', v); }
  get autoZero(): boolean { return this.sp.getBool('autoZero', true); }
  set autoZero(v: boolean) { this.sp.putBool('autoZero', v); }
  // графика
  get parallax(): number { return this.d('parallax', 1.8); }
  set parallax(v: number) { this.putD('parallax', v); }
  get debug(): boolean { return this.sp.getBool('debug', false); }
  set debug(v: boolean) { this.sp.putBool('debug', v); }
  // звук и вибро
  get music(): boolean { return this.sp.getBool('music', true); }
  set music(v: boolean) { this.sp.putBool('music', v); }
  get vibro(): boolean { return this.sp.getBool('vibro', true); }
  set vibro(v: boolean) { this.sp.putBool('vibro', v); }
  get vibroThreshold(): number { return this.d('vibroThreshold', 700.0); }
  set vibroThreshold(v: number) { this.putD('vibroThreshold', v); }
  get vibroStrength(): number { return Math.trunc(this.sp.getNumber('vibroStrength', 2)); }
  set vibroStrength(v: number) { this.sp.putNumber('vibroStrength', Math.trunc(v)); }
  // энергия
  get sensorEco(): boolean { return this.sp.getBool('sensorEco', true); }
  set sensorEco(v: boolean) { this.sp.putBool('sensorEco', v); }
  get idleGate(): boolean { return this.sp.getBool('idleGate', true); }
  set idleGate(v: boolean) { this.sp.putBool('idleGate', v); }
  get wallBrightness(): number { return this.d('wallBrightness', 1.0); }
  set wallBrightness(v: number) { this.putD('wallBrightness', v); }
  /** Число слоёв-срезов стен (2…4): меньше слоёв — меньше работы GPU. */
  get layers(): number { return clampInt(Math.trunc(this.sp.getNumber('layers', 4)), 2, 4); }
  set layers(v: number) { this.sp.putNumber('layers', clampInt(Math.trunc(v), 2, 4)); }
  // язык: "auto" — как в системе, иначе код ("ru", "ko"…)
  get lang(): string { return this.sp.getString('lang', 'auto'); }
  set lang(v: string) { this.sp.putString('lang', v); }
  // финал и «Супер-игра»
  get endingSeen(): boolean { return this.sp.getBool('endingSeen', false); }
  set endingSeen(v: boolean) { this.sp.putBool('endingSeen', v); }
  get superBest(): number { return Math.trunc(this.sp.getNumber('superBest', 0)); }
  set superBest(v: number) { this.sp.putNumber('superBest', Math.trunc(v)); }
  // прогресс
  get progress(): string { return this.sp.getString('progress', ''); }
  set progress(v: string) { this.sp.putString('progress', v); }

  resetSettings(): void {
    for (const k of RESETTABLE) {
      this.sp.remove(k);
    }
  }

  resetProgress(): void {
    this.progress = new Progress().serialize();
    this.superBest = 0;
    this.endingSeen = false;
  }

  /** Строка для лога — чтобы можно было прислать значения и сделать их умолчаниями. */
  summary(): string {
    return 'gravity=' + this.gravity.toFixed(2) + ' wallFriction=' + this.wallFriction.toFixed(3) + ' restitution=' + this.restitution.toFixed(2) +
      ' rolling=' + this.rolling.toFixed(4) + ' parallax=' + this.parallax.toFixed(1) + ' autoZero=' + this.autoZero + ' calm=' + this.calm +
      ' vibro=' + this.vibro + ' thr=' + this.vibroThreshold.toFixed(0) + ' strength=' + this.vibroStrength + ' sensorEco=' + this.sensorEco +
      ' idleGate=' + this.idleGate + ' wallBrightness=' + this.wallBrightness.toFixed(1) + ' layers=' + this.layers;
  }
}
