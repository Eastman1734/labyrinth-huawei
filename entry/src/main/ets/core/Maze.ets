import { TWO_PI } from './MathUtil';
import { Topology } from './Topology';

/**
 * Дуговая стенка: осевая линия — дуга радиуса [radius] от [startAngle] на [sweep] радиан (против часовой).
 * Концы скруглены (капсула). Соседние закрытые ячейки одной границы слиты в одну дугу.
 */
export class ArcWall {
  readonly boundary: number;
  readonly radius: number;
  readonly startAngle: number;
  readonly sweep: number;
  readonly isFull: boolean;
  readonly sx: number;
  readonly sy: number;
  readonly ex: number;
  readonly ey: number;

  constructor(boundary: number, radius: number, startAngle: number, sweep: number) {
    this.boundary = boundary;
    this.radius = radius;
    this.startAngle = startAngle;
    this.sweep = sweep;
    this.isFull = sweep >= TWO_PI - 1e-9;
    this.sx = radius * Math.cos(startAngle);
    this.sy = radius * Math.sin(startAngle);
    this.ex = radius * Math.cos(startAngle + sweep);
    this.ey = radius * Math.sin(startAngle + sweep);
  }
}

/** Радиальная стенка: отрезок на луче [angle] от [innerRadius] до [outerRadius] (по осевой линии), концы скруглены. */
export class RadialWall {
  readonly ring: number;
  readonly angle: number;
  readonly innerRadius: number;
  readonly outerRadius: number;
  readonly ux: number;
  readonly uy: number;
  readonly sx: number;
  readonly sy: number;
  readonly ex: number;
  readonly ey: number;
  readonly length: number;

  constructor(ring: number, angle: number, innerRadius: number, outerRadius: number) {
    this.ring = ring;
    this.angle = angle;
    this.innerRadius = innerRadius;
    this.outerRadius = outerRadius;
    this.ux = Math.cos(angle);
    this.uy = Math.sin(angle);
    this.sx = innerRadius * this.ux;
    this.sy = innerRadius * this.uy;
    this.ex = outerRadius * this.ux;
    this.ey = outerRadius * this.uy;
    this.length = outerRadius - innerRadius;
  }
}

/**
 * Готовый лабиринт (порт Maze.kt): граф проходов + стенки-примитивы + старт/цель.
 * openNext[id] — проход между ячейкой id и следующим сектором того же кольца;
 * openIn[id] — проход между ячейкой id и её внутренним соседом (родителем).
 */
export class Maze {
  readonly topology: Topology;
  readonly ringWidth: number;
  readonly wallThickness: number;
  readonly openNext: Uint8Array;
  readonly openIn: Uint8Array;
  /** Шарик, центр которого ближе этого радиуса к центру, «упал в лунку». 0 — цели нет. */
  readonly goalRadius: number;
  readonly ringCount: number;
  readonly outerWallRadius: number;
  readonly outerEdgeRadius: number;
  readonly arcs: ArcWall[];
  readonly radials: RadialWall[];
  readonly arcsByBoundary: ArcWall[][];
  readonly radialsByRing: RadialWall[][];
  readonly distFromCenter: Int32Array;
  readonly startCell: number;
  readonly solution: Int32Array;
  readonly startX: number;
  readonly startY: number;

  constructor(topology: Topology, ringWidth: number, wallThickness: number, openNext: Uint8Array, openIn: Uint8Array,
    goalRadius: number) {
    if (!(openNext.length === topology.cellCount && openIn.length === topology.cellCount)) {
      throw new Error('openNext/openIn size mismatch');
    }
    this.topology = topology;
    this.ringWidth = ringWidth;
    this.wallThickness = wallThickness;
    this.openNext = openNext;
    this.openIn = openIn;
    this.goalRadius = goalRadius;
    this.ringCount = topology.rings;
    this.outerWallRadius = (this.ringCount + 1) * ringWidth;
    this.outerEdgeRadius = this.outerWallRadius + wallThickness / 2;

    const sectors = topology.sectors;
    const arcList: ArcWall[] = [];
    const radialList: RadialWall[] = [];
    for (let ring = 1; ring <= this.ringCount; ring++) {
      const c = sectors[ring];
      const delta = TWO_PI / c;
      const closed = new Uint8Array(c);
      for (let j = 0; j < c; j++) {
        closed[j] = openIn[topology.id(ring, j)] === 0 ? 1 : 0;
      }
      mergeClosedRuns(arcList, ring, ring * ringWidth, closed, delta);
      for (let j = 0; j < c; j++) {
        if (openNext[topology.id(ring, j)] === 0) {
          radialList.push(new RadialWall(ring, ((j + 1) % c) * delta, ring * ringWidth, (ring + 1) * ringWidth));
        }
      }
    }
    arcList.push(new ArcWall(this.ringCount + 1, this.outerWallRadius, 0.0, TWO_PI));
    this.arcs = arcList;
    this.radials = radialList;
    const byBoundary: ArcWall[][] = [];
    for (let k = 0; k < this.ringCount + 2; k++) {
      const row: ArcWall[] = [];
      for (const a of arcList) {
        if (a.boundary === k) {
          row.push(a);
        }
      }
      byBoundary.push(row);
    }
    this.arcsByBoundary = byBoundary;
    const byRing: RadialWall[][] = [];
    for (let r = 0; r < this.ringCount + 1; r++) {
      const row: RadialWall[] = [];
      for (const w of radialList) {
        if (w.ring === r) {
          row.push(w);
        }
      }
      byRing.push(row);
    }
    this.radialsByRing = byRing;

    // BFS от центра по открытым проходам
    const n = topology.cellCount;
    const dist = new Int32Array(n).fill(-1);
    const parent = new Int32Array(n).fill(-1);
    const queue = new Int32Array(n);
    let qh = 0;
    let qt = 0;
    dist[0] = 0;
    queue[qt++] = 0;
    while (qh < qt) {
      const cur = queue[qh++];
      const nbs = Maze.openNeighborsOf(topology, openNext, openIn, cur);
      for (const nb of nbs) {
        if (dist[nb] < 0) {
          dist[nb] = dist[cur] + 1;
          parent[nb] = cur;
          queue[qt++] = nb;
        }
      }
    }
    this.distFromCenter = dist;
    let best = 0;
    if (this.ringCount >= 1) {
      let bestD = -1;
      for (let j = 0; j < sectors[this.ringCount]; j++) {
        const id = topology.id(this.ringCount, j);
        if (dist[id] > bestD) {
          bestD = dist[id];
          best = id;
        }
      }
    }
    this.startCell = best;
    const path: number[] = [];
    let cur = best;
    while (cur !== -1) {
      path.push(cur);
      cur = parent[cur];
    }
    this.solution = Int32Array.from(path);
    this.startX = this.cellCenterX(best);
    this.startY = this.cellCenterY(best);
  }

  private static openNeighborsOf(topology: Topology, openNext: Uint8Array, openIn: Uint8Array, id: number): number[] {
    const out: number[] = [];
    if (topology.ringOf(id) >= 1) {
      if (openNext[id] !== 0) {
        out.push(topology.next(id));
      }
      const p = topology.prev(id);
      if (openNext[p] !== 0) {
        out.push(p);
      }
      if (openIn[id] !== 0) {
        out.push(topology.parent(id));
      }
    }
    const ch = topology.children(id);
    for (let k = 0; k < ch.length; k++) {
      if (openIn[ch[k]] !== 0) {
        out.push(ch[k]);
      }
    }
    return out;
  }

  /** Ячейки, соединённые с [id] открытым проходом. */
  openNeighbors(id: number): number[] {
    return Maze.openNeighborsOf(this.topology, this.openNext, this.openIn, id);
  }

  connected(a: number, b: number): boolean {
    if (a === b) {
      return true;
    }
    return this.openNeighbors(a).indexOf(b) >= 0;
  }

  /** Ячейка, в которой лежит точка (за пределами внешнего кольца — внешняя ячейка). */
  cellAt(x: number, y: number): number {
    const ring = Math.min(Math.trunc(Math.sqrt(x * x + y * y) / this.ringWidth), this.ringCount);
    if (ring === 0) {
      return 0;
    }
    let phi = Math.atan2(y, x);
    if (phi < 0) {
      phi += TWO_PI;
    }
    const c = this.topology.sectors[ring];
    return this.topology.id(ring, Math.min(Math.trunc(phi / TWO_PI * c), c - 1));
  }

  cellCenterAngle(id: number): number {
    const r = this.topology.ringOf(id);
    return (this.topology.sectorOf(id) + 0.5) * TWO_PI / this.topology.sectors[r];
  }

  cellCenterX(id: number): number {
    return this.topology.ringOf(id) === 0 ? 0.0 :
      (this.topology.ringOf(id) + 0.5) * this.ringWidth * Math.cos(this.cellCenterAngle(id));
  }

  cellCenterY(id: number): number {
    return this.topology.ringOf(id) === 0 ? 0.0 :
      (this.topology.ringOf(id) + 0.5) * this.ringWidth * Math.sin(this.cellCenterAngle(id));
  }

  /** Пустая круглая арена (одна внешняя стенка, цели нет) — для тестов физики. */
  static arena(radiusPx: number, wallThicknessPx: number): Maze {
    return new Maze(new Topology([1]), radiusPx, wallThicknessPx, new Uint8Array(1), new Uint8Array(1), 0.0);
  }
}

/** Склеивает подряд идущие закрытые ячейки границы в максимальные дуги (с учётом перехода через 2π). */
function mergeClosedRuns(out: ArcWall[], boundary: number, radius: number, closed: Uint8Array, delta: number): void {
  const c = closed.length;
  let firstOpen = -1;
  for (let i = 0; i < c; i++) {
    if (closed[i] === 0) {
      firstOpen = i;
      break;
    }
  }
  if (firstOpen < 0) {
    out.push(new ArcWall(boundary, radius, 0.0, TWO_PI));
    return;
  }
  let runStart = 0;
  let runLen = 0;
  for (let k = 1; k <= c; k++) {
    const j = (firstOpen + k) % c;
    if (closed[j] !== 0) {
      if (runLen === 0) {
        runStart = j;
      }
      runLen++;
    } else if (runLen > 0) {
      out.push(new ArcWall(boundary, radius, runStart * delta, runLen * delta));
      runLen = 0;
    }
  }
}
