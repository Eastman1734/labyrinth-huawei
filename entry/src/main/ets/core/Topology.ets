/**
 * Граф ячеек круглого лабиринта (порт Topology.kt). Кольцо 0 — центральный диск (одна ячейка, цель).
 * Кольцо i ≥ 1 состоит из sectors[i] секторов; sectors[i] равно sectors[i-1] или удвоенному.
 * Идентификатор ячейки: offset[ring] + индекс сектора (угол растёт против часовой).
 */
const EMPTY: Int32Array = new Int32Array(0);

export class Topology {
  readonly sectors: Int32Array;
  readonly rings: number;
  readonly offset: Int32Array;
  readonly cellCount: number;
  private readonly cellRing: Int32Array;

  constructor(sectors: number[] | Int32Array) {
    const sec = new Int32Array(sectors.length);
    for (let i = 0; i < sectors.length; i++) {
      sec[i] = sectors[i];
    }
    if (!(sec.length > 0 && sec[0] === 1)) {
      throw new Error('sectors[0] must be 1 (center)');
    }
    for (let i = 1; i < sec.length; i++) {
      if (!(sec[i] >= 3)) {
        throw new Error('ring ' + i + ' has < 3 sectors');
      }
      if (i >= 2 && !(sec[i] === sec[i - 1] || sec[i] === 2 * sec[i - 1])) {
        throw new Error('ring ' + i + ': sector count must equal or double the previous ring');
      }
    }
    this.sectors = sec;
    this.rings = sec.length - 1;
    this.offset = new Int32Array(sec.length);
    let o = 0;
    for (let r = 0; r < sec.length; r++) {
      this.offset[r] = o;
      o += sec[r];
    }
    this.cellCount = o;
    this.cellRing = new Int32Array(o);
    for (let r = 0; r < sec.length; r++) {
      for (let j = 0; j < sec[r]; j++) {
        this.cellRing[this.offset[r] + j] = r;
      }
    }
  }

  id(ring: number, sector: number): number {
    return this.offset[ring] + sector;
  }

  ringOf(id: number): number {
    return this.cellRing[id];
  }

  sectorOf(id: number): number {
    return id - this.offset[this.cellRing[id]];
  }

  /** Следующий сектор того же кольца (против часовой). Только для ring ≥ 1. */
  next(id: number): number {
    const r = this.cellRing[id];
    const c = this.sectors[r];
    return this.offset[r] + (id - this.offset[r] + 1) % c;
  }

  prev(id: number): number {
    const r = this.cellRing[id];
    const c = this.sectors[r];
    return this.offset[r] + (id - this.offset[r] + c - 1) % c;
  }

  /** Внутренний сосед: для кольца 1 — центр (0), для центра — −1. */
  parent(id: number): number {
    const r = this.cellRing[id];
    if (r === 0) {
      return -1;
    }
    if (r === 1) {
      return 0;
    }
    const j = id - this.offset[r];
    return this.sectors[r] === this.sectors[r - 1] ? this.offset[r - 1] + j : this.offset[r - 1] + Math.floor(j / 2);
  }

  children(id: number): Int32Array {
    const r = this.cellRing[id];
    if (r === this.rings) {
      return EMPTY;
    }
    if (r === 0) {
      const out = new Int32Array(this.sectors[1]);
      for (let k = 0; k < out.length; k++) {
        out[k] = this.offset[1] + k;
      }
      return out;
    }
    const j = id - this.offset[r];
    if (this.sectors[r + 1] === this.sectors[r]) {
      const one = new Int32Array(1);
      one[0] = this.offset[r + 1] + j;
      return one;
    }
    const two = new Int32Array(2);
    two[0] = this.offset[r + 1] + 2 * j;
    two[1] = this.offset[r + 1] + 2 * j + 1;
    return two;
  }

  /** Все геометрические соседи (независимо от стен). Порядок как в оригинале: prev, next, parent, дети. */
  neighbors(id: number): Int32Array {
    const r = this.cellRing[id];
    const ch = this.children(id);
    if (r === 0) {
      return ch;
    }
    const out = new Int32Array(3 + ch.length);
    out[0] = this.prev(id);
    out[1] = this.next(id);
    out[2] = this.parent(id);
    for (let k = 0; k < ch.length; k++) {
      out[3 + k] = ch[k];
    }
    return out;
  }
}
