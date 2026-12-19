import { LEVEL_COUNT } from './Levels';

/**
 * Лучшие времена по уровням, мс (порт Progress.kt). Хранится строкой «индекс:мс,индекс:мс».
 * Разбор терпим к мусору: битые записи пропускаются, а не роняют приложение.
 */
export class Progress {
  private best: Map<number, number> = new Map<number, number>();

  bestMs(level: number): number | undefined {
    return this.best.get(level);
  }

  /** Записывает результат; true, если это новый рекорд (или первое прохождение). */
  record(level: number, ms: number): boolean {
    if (!(level >= 0 && level < LEVEL_COUNT && ms > 0)) {
      throw new Error('bad level/ms');
    }
    const old = this.best.get(level);
    if (old !== undefined && old <= ms) {
      return false;
    }
    this.best.set(level, ms);
    return true;
  }

  completedCount(): number {
    return this.best.size;
  }

  /** Первый непройденный уровень, а если все пройдены — последний. */
  nextUnfinished(): number {
    for (let i = 0; i < LEVEL_COUNT; i++) {
      if (!this.best.has(i)) {
        return i;
      }
    }
    return LEVEL_COUNT - 1;
  }

  serialize(): string {
    const keys: number[] = [];
    this.best.forEach((v: number, k: number) => {
      keys.push(k);
    });
    keys.sort((a: number, b: number): number => a - b);
    const parts: string[] = [];
    for (const k of keys) {
      parts.push(k + ':' + this.best.get(k));
    }
    return parts.join(',');
  }

  clear(): void {
    this.best.clear();
  }

  static parse(text: string | null | undefined): Progress {
    const p = new Progress();
    if (text === null || text === undefined || text.trim().length === 0) {
      return p;
    }
    const parts = text.split(',');
    for (const part of parts) {
      const kv = part.split(':');
      if (kv.length !== 2) {
        continue;
      }
      const k = toIntOrNull(kv[0].trim());
      if (k === null) {
        continue;
      }
      const v = toIntOrNull(kv[1].trim());
      if (v === null) {
        continue;
      }
      if (k >= 0 && k < LEVEL_COUNT && v > 0) {
        p.best.set(k, v);
      }
    }
    return p;
  }
}

/** Kotlin String.toIntOrNull(): [+-]?цифры в пределах Int, иначе null. */
export function toIntOrNull(s: string): number | null {
  if (!/^[+-]?[0-9]+$/.test(s)) {
    return null;
  }
  const v = parseInt(s, 10);
  if (v > 2147483647 || v < -2147483648) {
    return null;
  }
  return v;
}

/** 12 345 мс → «12.3 с» (единица — unit); от минуты — «1:15.0» без единицы. */
export function formatTime(ms: number, unit: string = 'с'): string {
  const tenths = Math.trunc((ms + 50) / 100);
  const s = Math.trunc(tenths / 10);
  const t = tenths % 10;
  const sep = (unit.length === 1 && unit.charCodeAt(0) < 0x2E80) ? ' ' : ''; // «12.3 с», но «12.3秒»
  if (s < 60) {
    return s + '.' + t + sep + unit;
  }
  const sec = s % 60;
  return Math.trunc(s / 60) + ':' + (sec < 10 ? '0' + sec : '' + sec) + '.' + t;
}
