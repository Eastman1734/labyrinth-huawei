import { STANDARD_GRAVITY, clamp } from './MathUtil';

/**
 * Параллакс «2.5D» (порт Parallax.kt): при наклоне часов верх стенки (он выше пола) смещается относительно основания.
 * Сглаживание — критически демпфированная пружина с точным решением на шаг: результат не зависит от частоты кадров,
 * перерегулирования нет, а когда наклон перестал меняться, система приходит в покой (isSettled).
 * Оси как у ядра: x вправо, y ВВЕРХ.
 */
export class Parallax {
  private readonly omega: number;
  private readonly maxSin: number;
  /** Сглаженные sinθ по осям (положительное x — наклон вправо вниз). */
  sx: number = 0.0;
  sy: number = 0.0;
  private vx: number = 0.0;
  private vy: number = 0.0;

  constructor(omega: number = 18.0, maxSin: number = 0.5) {
    this.omega = omega;
    this.maxSin = maxSin;
  }

  /** tiltX, tiltY — эффективная гравитация в плоскости, м/с² (после нуля). */
  update(dt: number, tiltX: number, tiltY: number): void {
    if (!(dt > 0.0)) {
      throw new Error('dt must be positive');
    }
    const tx = clamp(tiltX / STANDARD_GRAVITY, -this.maxSin, this.maxSin);
    const ty = clamp(tiltY / STANDARD_GRAVITY, -this.maxSin, this.maxSin);
    const k = Math.exp(-this.omega * dt);

    const ex = this.sx - tx;
    const bx = this.vx + this.omega * ex;
    this.sx = tx + (ex + bx * dt) * k;
    this.vx = (this.vx - this.omega * bx * dt) * k;

    const ey = this.sy - ty;
    const by = this.vy + this.omega * ey;
    this.sy = ty + (ey + by * dt) * k;
    this.vy = (this.vy - this.omega * by * dt) * k;
  }

  /** Смещение (в пикселях) точки на высоте heightPx над полом: dx вправо, dy ВВЕРХ (физические оси). */
  shiftX(heightPx: number, gain: number): number {
    return heightPx * gain * this.sx;
  }

  shiftY(heightPx: number, gain: number): number {
    return heightPx * gain * this.sy;
  }

  /** Пружина успокоилась: новые кадры для параллакса не нужны, пока наклон не изменится. */
  isSettled(tiltX: number, tiltY: number): boolean {
    const tx = clamp(tiltX / STANDARD_GRAVITY, -this.maxSin, this.maxSin);
    const ty = clamp(tiltY / STANDARD_GRAVITY, -this.maxSin, this.maxSin);
    return Math.abs(this.sx - tx) < 2e-4 && Math.abs(this.sy - ty) < 2e-4 &&
      Math.abs(this.vx) < 2e-3 && Math.abs(this.vy) < 2e-3;
  }

  reset(): void {
    this.sx = 0.0;
    this.sy = 0.0;
    this.vx = 0.0;
    this.vy = 0.0;
  }
}
