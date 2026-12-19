import { TWO_PI } from './MathUtil';
import { Maze } from './Maze';
import { MazeSpec } from './MazeSpec';
import { SplitMix64 } from './Rng';
import { Topology } from './Topology';

/**
 * Генератор (порт MazeGenerator.kt): случайный остов графа ячеек (поиск в глубину с возвратом, итеративный) →
 * совершенный лабиринт. Вес тангенциальных шагов даёт длинные кольцевые коридоры. Центр — цель;
 * старт — самая далёкая по дереву ячейка внешнего кольца.
 */
export class MazeGenerator {
  static sectorCounts(spec: MazeSpec): Int32Array {
    const w = spec.ringWidthPx;
    const minArc = spec.minArcPx;
    const s = new Int32Array(spec.rings + 1);
    s[0] = 1;
    s[1] = Math.floor(TWO_PI * w / minArc);
    if (!(s[1] >= 3)) {
      throw new Error('Слишком крупный шарик/стенки для кольца 1 (секторов ' + s[1] + ')');
    }
    for (let i = 2; i <= spec.rings; i++) {
      const c = s[i - 1];
      const tooWide = TWO_PI * (i + 0.5) * w / c > spec.maxCellArcInRingWidths * w;
      const canSplit = TWO_PI * i * w / (2 * c) >= minArc;
      s[i] = (tooWide && canSplit) ? 2 * c : c;
    }
    return s;
  }

  static generate(spec: MazeSpec): Maze {
    const topo = new Topology(MazeGenerator.sectorCounts(spec));
    const n = topo.cellCount;
    const rng = SplitMix64.fromNumber(spec.seed);
    const visited = new Uint8Array(n);
    const openNext = new Uint8Array(n);
    const openIn = new Uint8Array(n);

    const maxNb = Math.max(8, topo.sectors[1] + 1);
    const cand = new Int32Array(maxNb);
    const weight = new Float64Array(maxNb);
    const stack = new Int32Array(n);
    let sp = 0;
    stack[sp++] = 0;
    visited[0] = 1;

    while (sp > 0) {
      const cur = stack[sp - 1];
      let cnt = 0;
      let total = 0.0;
      const nbs = topo.neighbors(cur);
      for (let q = 0; q < nbs.length; q++) {
        const nb = nbs[q];
        if (visited[nb] !== 0) {
          continue;
        }
        const wgt = topo.ringOf(nb) === topo.ringOf(cur) ? spec.tangentialBias : 1.0;
        cand[cnt] = nb;
        weight[cnt] = wgt;
        total += wgt;
        cnt++;
      }
      if (cnt === 0) {
        sp--;
        continue;
      }
      let pick = rng.nextDouble() * total;
      let chosen = cnt - 1;
      for (let k = 0; k < cnt; k++) {
        pick -= weight[k];
        if (pick < 0.0) {
          chosen = k;
          break;
        }
      }
      const nb = cand[chosen];
      MazeGenerator.carve(topo, openNext, openIn, cur, nb);
      visited[nb] = 1;
      stack[sp++] = nb;
    }

    const w = spec.ringWidthPx;
    return new Maze(topo, w, spec.wallThicknessPx, openNext, openIn, 0.45 * w);
  }

  private static carve(topo: Topology, openNext: Uint8Array, openIn: Uint8Array, a: number, b: number): void {
    const ra = topo.ringOf(a);
    const rb = topo.ringOf(b);
    if (ra === rb) {
      if (topo.next(a) === b) {
        openNext[a] = 1;
      } else {
        openNext[b] = 1;
      }
    } else {
      openIn[rb > ra ? b : a] = 1;
    }
  }
}
