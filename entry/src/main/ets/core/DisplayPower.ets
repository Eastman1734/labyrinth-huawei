import { Maze } from './Maze';

const WR: number = 1.0;
const WG: number = 0.85;
const WB: number = 1.6;

function lin(c8: number): number {
  const c = c8 / 255.0;
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

/**
 * Грубая ОЦЕНКА доли мощности OLED-экрана, которую «ест» картинка (порт DisplayPower). Модель для сравнения вариантов,
 * а не измерение.
 */
export function pixelCost(argb: number): number {
  return (WR * lin((argb >>> 16) & 0xFF) + WG * lin((argb >>> 8) & 0xFF) + WB * lin(argb & 0xFF)) / (WR + WG + WB);
}

/** Площадь стенок (px²) по осевым линиям: дуги и радиальные отрезки × толщина. */
export function wallArea(maze: Maze): number {
  let sum = 0.0;
  for (const a of maze.arcs) {
    sum += a.radius * a.sweep;
  }
  for (const r of maze.radials) {
    sum += r.length;
  }
  return sum * maze.wallThickness;
}

/** Индекс 0…1: средняя стоимость пикселя экрана радиуса screenRadius при данной картинке. */
export function mazeIndex(maze: Maze, wallColor: number, floorColor: number = 0xFF0E141A, screenRadius: number = 240.0): number {
  const screen = Math.PI * screenRadius * screenRadius;
  const walls = Math.min(wallArea(maze), Math.PI * maze.outerEdgeRadius * maze.outerEdgeRadius);
  const floor = Math.PI * maze.outerEdgeRadius * maze.outerEdgeRadius - walls;
  return (walls * pixelCost(wallColor) + floor * pixelCost(floorColor)) / screen;
}
