/**
 * Текст на круглом экране (порт RoundText.kt). Доступная ширина строки зависит от высоты: на расстоянии dy от центра
 * круга радиуса R хорда равна 2·√(R² − dy²). Кегль подбирается для каждой строки по её положению.
 * Все единицы — пиксели; вертикаль — от центра круга (вниз положительно).
 */
export const TEXT_ASCENT: number = 0.90;
export const TEXT_DESCENT: number = 0.24;

export class Fit {
  readonly size: number;
  readonly fits: boolean;
  readonly width: number;
  readonly allowed: number;

  constructor(size: number, fits: boolean, width: number, allowed: number) {
    this.size = size;
    this.fits = fits;
    this.width = width;
    this.allowed = allowed;
  }
}

export function halfChord(radius: number, dy: number): number {
  return Math.abs(dy) >= radius ? 0.0 : Math.sqrt(radius * radius - dy * dy);
}

/** Ширина, доступная строке с базовой линией на baselineDy от центра при кегле size; extra — место под значки/отступы. */
export function allowedWidth(radius: number, baselineDy: number, size: number, margin: number, extra: number = 0.0): number {
  const farthest = Math.max(Math.abs(baselineDy - TEXT_ASCENT * size), Math.abs(baselineDy + TEXT_DESCENT * size));
  return Math.max(0.0, 2.0 * halfChord(radius - margin, farthest) - extra);
}

/**
 * Наибольший кегль в [minSize, maxSize], при котором строка (ширина widthAt(кегль)) помещается.
 * Если даже minSize не помещается — fits = false.
 */
export function fitText(radius: number, baselineDy: number, maxSize: number, minSize: number, margin: number,
  extra: number, widthAt: (size: number) => number): Fit {
  let size = maxSize;
  for (let i = 0; i < 8; i++) {
    const w = widthAt(size);
    const a = allowedWidth(radius, baselineDy, size, margin, extra);
    if (w <= a) {
      return new Fit(size, true, w, a);
    }
    if (size <= minSize) {
      return new Fit(size, false, w, a);
    }
    size = Math.max(minSize, size * Math.max(a / w, 0.0) * 0.99);
  }
  const w2 = widthAt(size);
  const a2 = allowedWidth(radius, baselineDy, size, margin, extra);
  return new Fit(size, w2 <= a2, w2, a2);
}

export enum RowKind {
  HEADER = 0,
  ROW = 1,
  STEPPER = 2,
}

export enum LineRole {
  HEADER = 0,
  ROW_LABEL = 1,
  ROW_SUB = 2,
  STEP_LABEL = 3,
  STEP_VALUE = 4,
}

/** Строка текста внутри элемента: смещение базовой линии от середины элемента, максимальный и минимальный кегль. */
export class TextLine {
  readonly role: LineRole;
  readonly baselineOffset: number;
  readonly maxSize: number;
  readonly minSize: number;

  constructor(role: LineRole, baselineOffset: number, maxSize: number, minSize: number) {
    this.role = role;
    this.baselineOffset = baselineOffset;
    this.maxSize = maxSize;
    this.minSize = minSize;
  }
}

/** Макет списков-меню данными (в единицах u = сторона экрана / 480). */
export class MenuLayout {
  static readonly TITLE_BASELINE_FRAC: number = 0.13;
  static readonly TITLE_MAX: number = 40.0;
  static readonly TITLE_MIN: number = 22.0;
  static readonly LIST_TOP_FRAC: number = 0.20;
  static readonly LIST_BOTTOM_FRAC: number = 0.85;
  static readonly EDGE_MARGIN: number = 14.0;
  static readonly DOT_EXTRA: number = 74.0;
  static readonly FADE_ZONE: number = 24.0;

  static rowHeight(kind: RowKind, hasSub: boolean): number {
    switch (kind) {
      case RowKind.HEADER: return 62.0;
      case RowKind.ROW: return hasSub ? 108.0 : 94.0;
      default: return 128.0;
    }
  }

  static lines(kind: RowKind, hasSub: boolean): TextLine[] {
    switch (kind) {
      case RowKind.HEADER:
        return [new TextLine(LineRole.HEADER, 10.0, 29.0, 16.0)];
      case RowKind.ROW:
        return hasSub ?
          [new TextLine(LineRole.ROW_LABEL, -6.0, 40.0, 22.0), new TextLine(LineRole.ROW_SUB, 36.0, 29.0, 16.0)] :
          [new TextLine(LineRole.ROW_LABEL, 14.0, 40.0, 22.0)];
      default:
        return [new TextLine(LineRole.STEP_LABEL, -22.0, 29.0, 16.0), new TextLine(LineRole.STEP_VALUE, 30.0, 42.0, 22.0)];
    }
  }
}
