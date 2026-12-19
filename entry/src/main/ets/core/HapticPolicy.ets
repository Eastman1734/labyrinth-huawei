import { clamp } from './MathUtil';

const MIN_AMP: number[] = [20, 30, 45, 65, 90];
const MAX_AMP: number[] = [45, 70, 100, 140, 200];
const NEVER: number = -4.0e18;

/**
 * Когда и насколько вибрировать при ударе шарика о стенку (порт HapticPolicy). Принцип — минимум: только сильные
 * удары, пауза между импульсами. Возвращает «условную амплитуду» 1…255 (шкала оригинала на Android) или 0 — не вибрировать.
 * Платформенный слой переводит эту амплитуду в доступные на HarmonyOS средства (см. Haptics.ets).
 */
export class HapticPolicy {
  thresholdPxS: number;
  strength: number;
  cooldownMs: number;
  private lastPulseMs: number = NEVER;

  /** Скорость удара, при которой амплитуда достигает максимума своего диапазона (px/с). */
  static readonly MAX_SPEED: number = 2000.0;
  /** Длительность импульса, мс. */
  static readonly PULSE_MS: number = 10;

  constructor(thresholdPxS: number = 700.0, strength: number = 2, cooldownMs: number = 110) {
    this.thresholdPxS = thresholdPxS;
    this.strength = strength;
    this.cooldownMs = cooldownMs;
  }

  onImpact(nowMs: number, impactSpeed: number): number {
    if (impactSpeed < this.thresholdPxS) {
      return 0;
    }
    if (nowMs - this.lastPulseMs < this.cooldownMs) {
      return 0;
    }
    this.lastPulseMs = nowMs;
    const s = clamp(Math.trunc(this.strength), 1, 5) - 1;
    const t = clamp((impactSpeed - this.thresholdPxS) / Math.max(HapticPolicy.MAX_SPEED - this.thresholdPxS, 1.0), 0.0, 1.0);
    return Math.trunc(MIN_AMP[s] + (MAX_AMP[s] - MIN_AMP[s]) * t);
  }

  reset(): void {
    this.lastPulseMs = NEVER;
  }
}
