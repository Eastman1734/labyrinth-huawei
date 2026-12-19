import { clamp } from './MathUtil';

/**
 * Цвет лабиринта по сложности d ∈ [0, 1] (порт DifficultyPalette): от холодного серо-голубого (просто) через зелёный
 * и жёлтый к красному (сложно). Цвета — ARGB как беззнаковое 32-битное число (0xFFRRGGBB), без зависимостей от платформы.
 */
const HUE_EASY: number = 205.0; // сине-голубой
const HUE_HARD: number = 2.0;   // красный

export function paletteHue(d: number): number {
  return HUE_EASY + (HUE_HARD - HUE_EASY) * clamp(d, 0.0, 1.0);
}

/** Светлый верх стенки: насыщенность растёт с d. */
export function wallTopColor(d: number): number {
  const x = clamp(d, 0.0, 1.0);
  return hsv(paletteHue(x), 0.22 + 0.60 * x, 0.95);
}

/** Тёмное основание стенки. */
export function wallBaseColor(d: number): number {
  const x = clamp(d, 0.0, 1.0);
  return hsv(paletteHue(x), 0.55 + 0.20 * x, 0.30);
}

/** Цвет значка уровня в меню. */
export function accentColor(d: number): number {
  const x = clamp(d, 0.0, 1.0);
  return hsv(paletteHue(x), 0.65 + 0.20 * x, 0.95);
}

function channel(c: number, shift: number): number {
  return (c >>> shift) & 0xFF;
}

/** Смесь двух ARGB-цветов, f ∈ [0, 1]. */
export function lerpColor(a: number, b: number, f: number): number {
  const r = lerpCh(channel(a, 16), channel(b, 16), f);
  const g = lerpCh(channel(a, 8), channel(b, 8), f);
  const bl = lerpCh(channel(a, 0), channel(b, 0), f);
  return (0xFF000000 | (r << 16) | (g << 8) | bl) >>> 0;
}

function lerpCh(x: number, y: number, f: number): number {
  return clamp(Math.round(x + (y - x) * f), 0, 255);
}

export function colorRed(c: number): number {
  return (c >>> 16) & 0xFF;
}

export function colorGreen(c: number): number {
  return (c >>> 8) & 0xFF;
}

export function colorBlue(c: number): number {
  return c & 0xFF;
}

function to255(x: number): number {
  return clamp(Math.round(x * 255), 0, 255);
}

/** HSV → ARGB; hue в градусах 0…360, s и v в [0, 1]. */
export function hsv(h: number, s: number, v: number): number {
  const hh = (((h % 360.0) + 360.0) % 360.0) / 60.0;
  const i = Math.trunc(Math.floor(hh));
  const f = hh - i;
  const p = v * (1 - s);
  const q = v * (1 - s * f);
  const t = v * (1 - s * (1 - f));
  let r: number;
  let g: number;
  let b: number;
  switch (i % 6) {
    case 0: r = v; g = t; b = p; break;
    case 1: r = q; g = v; b = p; break;
    case 2: r = p; g = v; b = t; break;
    case 3: r = p; g = q; b = v; break;
    case 4: r = t; g = p; b = v; break;
    default: r = v; g = p; b = q; break;
  }
  return (0xFF000000 | (to255(r) << 16) | (to255(g) << 8) | to255(b)) >>> 0;
}

/** «Краснота» цвета: |R − (G+B)/2|. */
export function redness(c: number): number {
  return Math.abs(colorRed(c) - (colorGreen(c) + colorBlue(c)) / 2.0);
}

/** Затемнение цвета (множитель яркости в sRGB, результат непрозрачный). Экономит энергию OLED. */
export function dimColor(color: number, factor: number): number {
  const f = clamp(factor, 0.0, 1.0);
  const r = clamp(Math.round(channel(color, 16) * f), 0, 255);
  const g = clamp(Math.round(channel(color, 8) * f), 0, 255);
  const b = clamp(Math.round(channel(color, 0) * f), 0, 255);
  return (0xFF000000 | (r << 16) | (g << 8) | b) >>> 0;
}

/** ARGB (uint32) → строка CSS «#RRGGBB» для CanvasRenderingContext2D. */
export function cssColor(argb: number): string {
  const r = colorRed(argb);
  const g = colorGreen(argb);
  const b = colorBlue(argb);
  return '#' + hex2(r) + hex2(g) + hex2(b);
}

/** ARGB с произвольной прозрачностью (alpha 0…1) → «rgba(r,g,b,a)». */
export function cssRgba(rgb: number, alpha: number): string {
  return 'rgba(' + colorRed(rgb) + ',' + colorGreen(rgb) + ',' + colorBlue(rgb) + ',' + alpha.toFixed(3) + ')';
}

function hex2(v: number): string {
  const s = v.toString(16);
  return s.length < 2 ? '0' + s : s;
}
