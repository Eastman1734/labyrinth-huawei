import { hypot } from './MathUtil';

/**
 * Когда можно остановить цикл кадров (порт ActivityGate): на экране ничего не меняется — перерисовывать нечего.
 * «Покой» = шарик стоит, параллакс успокоился, вращения нет и вектор наклона держится постоянным не менее idleAfterS.
 * Пробуждение — из слушателя датчиков (shouldWake).
 */
export class ActivityGate {
  private readonly idleAfterS: number;
  private readonly inputTolerance: number;
  private readonly omegaLimit: number;
  idle: boolean = false;
  private quietFor: number = 0.0;
  private refGx: number = 0.0;
  private refGy: number = 0.0;
  private refAx: number = 0.0;
  private refAy: number = 0.0;
  private primed: boolean = false;

  constructor(idleAfterS: number = 1.0, inputTolerance: number = 0.10, omegaLimit: number = 0.25) {
    this.idleAfterS = idleAfterS;
    this.inputTolerance = inputTolerance;
    this.omegaLimit = omegaLimit;
  }

  /** Вызывается каждый кадр. Возвращает true, если цикл кадров пора остановить. */
  onFrame(dt: number, ballSpeedPxS: number, parallaxSettled: boolean, omegaZ: number,
    gx: number, gy: number, accGx: number, accGy: number): boolean {
    if (this.idle) {
      return true;
    }
    const still = ballSpeedPxS < 1.0 && parallaxSettled && Math.abs(omegaZ) < this.omegaLimit;
    const steady = this.primed && hypot(gx - this.refGx, gy - this.refGy) <= this.inputTolerance;
    if (still && steady) {
      this.quietFor += dt;
    } else {
      this.quietFor = 0.0;
      this.refGx = gx;
      this.refGy = gy;
      this.primed = true;
    }
    if (this.quietFor >= this.idleAfterS) {
      this.idle = true;
      this.refAx = accGx;
      this.refAy = accGy;
    }
    return this.idle;
  }

  /** Вызывается из слушателя датчиков, пока кадры остановлены. true — разбудить цикл кадров. */
  shouldWake(omegaZ: number, accGx: number, accGy: number): boolean {
    if (!this.idle) {
      return false;
    }
    const wake = hypot(accGx - this.refAx, accGy - this.refAy) > this.inputTolerance || Math.abs(omegaZ) >= this.omegaLimit;
    if (wake) {
      this.reset();
    }
    return wake;
  }

  reset(): void {
    this.idle = false;
    this.quietFor = 0.0;
    this.primed = false;
  }
}

/** Профили частоты датчиков (оригинал, мкс). На HarmonyOS интервал задаётся в наносекундах — см. SensorHub.ets. */
export class SensorProfile {
  static readonly FULL_PERIOD_US: number = 10000;
  static readonly FULL_BATCH_US: number = 0;
  static readonly ECO_PERIOD_US: number = 20000;
  static readonly ECO_BATCH_US: number = 16000;
  static readonly IDLE_PERIOD_US: number = 20000;
}
