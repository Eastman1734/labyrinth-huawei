/**
 * Параметры лабиринта (порт MazeSpec.kt). Все длины в пикселях экрана 480×480 «расчётной» сетки.
 * Система координат ядра: начало — центр лабиринта, x вправо, y ВВЕРХ (как у датчиков), угол растёт против часовой.
 * Рендер переворачивает y.
 */
export class MazeSpec {
  readonly rings: number;
  readonly outerRadiusPx: number;
  readonly wallThicknessPx: number;
  readonly ballRadiusPx: number;
  readonly seed: number;
  /** Вес «тангенциального» шага (вдоль кольца) относительно радиального. */
  readonly tangentialBias: number;
  /** Минимальная свободная ширина прохода в диаметрах шарика. */
  readonly minClearance: number;
  /** Ячейка делится на две, если её средняя дуга шире этого числа ширин кольца. */
  readonly maxCellArcInRingWidths: number;

  constructor(rings: number, outerRadiusPx: number, wallThicknessPx: number, ballRadiusPx: number, seed: number,
    tangentialBias: number = 3.0, minClearance: number = 1.5, maxCellArcInRingWidths: number = 1.8) {
    this.rings = rings;
    this.outerRadiusPx = outerRadiusPx;
    this.wallThicknessPx = wallThicknessPx;
    this.ballRadiusPx = ballRadiusPx;
    this.seed = seed;
    this.tangentialBias = tangentialBias;
    this.minClearance = minClearance;
    this.maxCellArcInRingWidths = maxCellArcInRingWidths;

    if (!(rings >= 1 && rings <= 20)) {
      throw new Error('rings must be in 1..20, got ' + rings);
    }
    if (!(wallThicknessPx > 0 && ballRadiusPx > 0)) {
      throw new Error('wall thickness and ball radius must be positive');
    }
    if (!(this.corridorWidthPx >= minClearance * 2 * ballRadiusPx - 1e-9)) {
      throw new Error('Коридор ' + this.corridorWidthPx.toFixed(2) + ' px уже, чем шарик×' + minClearance);
    }
    if (!(ballRadiusPx + wallThicknessPx / 2 < this.ringWidthPx)) {
      throw new Error('Шарик не помещается в кольцо');
    }
  }

  get ringWidthPx(): number {
    return (this.outerRadiusPx - this.wallThicknessPx / 2) / (this.rings + 1);
  }

  get corridorWidthPx(): number {
    return this.ringWidthPx - this.wallThicknessPx;
  }

  /** Минимальная длина дуги ячейки по осевой линии внутренней границы: толщина стенки + проход. */
  get minArcPx(): number {
    return this.wallThicknessPx + this.minClearance * 2 * this.ballRadiusPx;
  }

  /** Копия с другим весом тангенциальных шагов (Kotlin: spec.copy(tangentialBias = …)). */
  withBias(bias: number): MazeSpec {
    return new MazeSpec(this.rings, this.outerRadiusPx, this.wallThicknessPx, this.ballRadiusPx, this.seed,
      bias, this.minClearance, this.maxCellArcInRingWidths);
  }

  /**
   * Пропорции по ширине кольца w: толщина стенки 0.16·w, радиус шарика 0.27·w.
   */
  static proportional(rings: number, seed: number, outerRadiusPx: number = 228.0): MazeSpec {
    const w = outerRadiusPx / (rings + 1 + 0.08);
    return new MazeSpec(rings, outerRadiusPx, 0.16 * w, 0.27 * w, seed);
  }
}
