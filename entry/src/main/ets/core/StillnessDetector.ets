import { hypot } from './MathUtil';

/**
 * «Часы держат неподвижно» (порт StillnessDetector): вектор наклона остаётся в пределах tolerance (м/с²)
 * от опорного не менее windowS секунд. Нужен для автонуля в начале уровня.
 */
export class StillnessDetector {
  private readonly tolerance: number;
  private readonly windowS: number;
  private refX: number = 0.0;
  private refY: number = 0.0;
  private stillFor: number = 0.0;
  private primed: boolean = false;

  constructor(tolerance: number = 0.15, windowS: number = 0.6) {
    this.tolerance = tolerance;
    this.windowS = windowS;
  }

  update(dt: number, gx: number, gy: number): boolean {
    if (!this.primed || hypot(gx - this.refX, gy - this.refY) > this.tolerance) {
      this.refX = gx;
      this.refY = gy;
      this.stillFor = 0.0;
      this.primed = true;
    } else {
      this.stillFor += dt;
    }
    return this.stillFor >= this.windowS;
  }

  reset(): void {
    this.primed = false;
    this.stillFor = 0.0;
  }
}
