import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MazeGenerator } from '../build/node/core/MazeGenerator.ts';
import { MazeSpec } from '../build/node/core/MazeSpec.ts';
import { Maze } from '../build/node/core/Maze.ts';
import { LevelCatalog, LEVEL_COUNT, superLevel, LevelDef, LEVEL_TIERS, LEVEL_PER_TIER, LEVEL_FIRST_RINGS, LEVEL_CANDIDATES } from '../build/node/core/Levels.ts';
import { golden, near, sameBits } from './util.ts';

interface MazeG {
  rings: number; seed: number; bias: number; outer: number; ringWidth: number; wall: number; ball: number;
  sectors: number[]; openNext: string; openIn: string; startCell: number; solution: number[]; dist: number[];
  startX: number; startY: number; outerEdge: number; goalRadius: number;
  arcs: number[][]; radials: number[][];
}

function bits(a: Uint8Array): string {
  return Array.from(a).join('');
}

/** Сверяет лабиринт с эталоном: топология и решение — точно, геометрия — с допуском на libm. */
function checkMaze(spec: MazeSpec, g: MazeG, ctx: string): Maze {
  const m = MazeGenerator.generate(spec);
  assert.deepEqual(Array.from(m.topology.sectors), g.sectors, `${ctx}: секторы`);
  assert.equal(bits(m.openNext), g.openNext, `${ctx}: openNext`);
  assert.equal(bits(m.openIn), g.openIn, `${ctx}: openIn`);
  assert.equal(m.startCell, g.startCell, `${ctx}: старт`);
  assert.deepEqual(Array.from(m.solution), g.solution, `${ctx}: решение`);
  assert.deepEqual(Array.from(m.distFromCenter), g.dist, `${ctx}: расстояния от центра`);
  sameBits(m.ringWidth, g.ringWidth, `${ctx}: ringWidth`);
  sameBits(m.wallThickness, g.wall, `${ctx}: wall`);
  sameBits(spec.ballRadiusPx, g.ball, `${ctx}: ball`);
  sameBits(m.outerEdgeRadius, g.outerEdge, `${ctx}: outerEdge`);
  sameBits(m.goalRadius, g.goalRadius, `${ctx}: goal`);
  near(m.startX, g.startX, `${ctx}: startX`, 1e-9);
  near(m.startY, g.startY, `${ctx}: startY`, 1e-9);
  assert.equal(m.arcs.length, g.arcs.length, `${ctx}: число дуг`);
  m.arcs.forEach((a, i) => {
    assert.equal(a.boundary, g.arcs[i][0]);
    near(a.radius, g.arcs[i][1], `${ctx}: arc ${i} r`);
    near(a.startAngle, g.arcs[i][2], `${ctx}: arc ${i} start`);
    near(a.sweep, g.arcs[i][3], `${ctx}: arc ${i} sweep`);
  });
  assert.equal(m.radials.length, g.radials.length, `${ctx}: число радиальных стенок`);
  m.radials.forEach((w, i) => {
    assert.equal(w.ring, g.radials[i][0]);
    near(w.angle, g.radials[i][1], `${ctx}: radial ${i} angle`);
    near(w.innerRadius, g.radials[i][2], `${ctx}: radial ${i} inner`);
    near(w.outerRadius, g.radials[i][3], `${ctx}: radial ${i} outer`);
  });
  return m;
}

interface LevelsG {
  levels: { index: number; tier: number; number: number; rings: number; seed: number; bias: number; label: string; difficulty: number; maze: MazeG }[];
  selectForTier: number[][][];
  supers: { runSeed: string; n: number; seed: number; bias: number; rings: number; label: string; maze: MazeG }[];
  extra: MazeG[];
  counts: { tiers: number; perTier: number; count: number; firstRings: number; candidates: number };
}

test('каталог: 30 уровней, константы и описание каждого уровня совпадают с Kotlin', () => {
  const g = golden<LevelsG>('levels.json');
  assert.equal(LEVEL_COUNT, 30);
  assert.equal(LEVEL_TIERS, g.counts.tiers);
  assert.equal(LEVEL_PER_TIER, g.counts.perTier);
  assert.equal(LEVEL_COUNT, g.counts.count);
  assert.equal(LEVEL_FIRST_RINGS, g.counts.firstRings);
  assert.equal(LEVEL_CANDIDATES, g.counts.candidates);
  assert.equal(LevelCatalog.levels.length, g.levels.length);
  for (const gl of g.levels) {
    const d = LevelCatalog.levels[gl.index];
    assert.equal(d.index, gl.index);
    assert.equal(d.tier, gl.tier);
    assert.equal(d.slot, gl.number);
    assert.equal(d.rings, gl.rings);
    assert.equal(d.seed, gl.seed);
    assert.equal(d.bias, gl.bias);
    assert.equal(d.label, gl.label);
    sameBits(d.difficulty, gl.difficulty, `difficulty ${gl.index}`);
  }
});

test('все 30 лабиринтов кампании идентичны оригиналу: топология, проходы, решение, стенки', () => {
  const g = golden<LevelsG>('levels.json');
  for (const gl of g.levels) {
    checkMaze(LevelCatalog.levels[gl.index].spec(), gl.maze, `уровень ${gl.label}`);
  }
});

test('таблица seed: правило отбора selectForTier воспроизводит зашитый TABLE и оригинал', () => {
  const g = golden<LevelsG>('levels.json');
  for (let tier = 0; tier < LEVEL_TIERS; tier++) {
    const sel = LevelCatalog.selectForTier(tier).map((x) => [x.seed, x.len]);
    assert.deepEqual(sel, g.selectForTier[tier], `ступень ${tier}`);
    assert.deepEqual(sel.map((x) => x[0]), LevelCatalog.levels.filter((l) => l.tier === tier).map((l) => l.seed), `TABLE ступени ${tier}`);
  }
});

test('«Супер игра»: генератор уровней даёт те же seed, вес и лабиринт, что оригинал', () => {
  const g = golden<LevelsG>('levels.json');
  for (const s of g.supers) {
    const d = superLevel(Number(s.runSeed), s.n);
    const ctx = `super run=${s.runSeed} n=${s.n}`;
    assert.equal(d.seed, s.seed, `${ctx}: seed`);
    assert.equal(d.bias, s.bias, `${ctx}: bias`);
    assert.equal(d.rings, s.rings, `${ctx}: rings`);
    assert.equal(d.label, s.label, `${ctx}: label`);
    assert.ok(d.isSuper);
    assert.equal(d.difficulty, 1.0);
    checkMaze(d.spec(), s.maze, ctx);
  }
});

test('генератор на нестандартных параметрах (1…20 колец, разные веса, отрицательный seed) совпадает с оригиналом', () => {
  const g = golden<LevelsG>('levels.json');
  for (const e of g.extra) {
    checkMaze(MazeSpec.proportional(e.rings, e.seed).withBias(e.bias), e, `rings=${e.rings} seed=${e.seed}`);
  }
});

test('инварианты лабиринта: совершенный (дерево), всё достижимо, решение — кратчайший путь', () => {
  for (const def of LevelCatalog.levels) {
    const m = MazeGenerator.generate(def.spec());
    const n = m.topology.cellCount;
    let edges = 0;
    for (let id = 0; id < n; id++) edges += m.openNeighbors(id).length;
    assert.equal(edges / 2, n - 1, `${def.label}: не дерево`);
    assert.ok(Array.from(m.distFromCenter).every((d) => d >= 0), `${def.label}: есть недостижимые ячейки`);
    assert.equal(m.solution[0], m.startCell);
    assert.equal(m.solution[m.solution.length - 1], 0);
    assert.equal(m.solution.length, m.distFromCenter[m.startCell] + 1);
    for (let i = 0; i + 1 < m.solution.length; i++) assert.ok(m.connected(m.solution[i], m.solution[i + 1]));
    assert.equal(m.cellAt(m.startX, m.startY), m.startCell, `${def.label}: старт лежит в своей ячейке`);
  }
});

test('одинаковый seed → одинаковый лабиринт; разные seed → разные', () => {
  const a = MazeGenerator.generate(MazeSpec.proportional(8, 5));
  const b = MazeGenerator.generate(MazeSpec.proportional(8, 5));
  const c = MazeGenerator.generate(MazeSpec.proportional(8, 6));
  assert.deepEqual(Array.from(a.openNext), Array.from(b.openNext));
  assert.notDeepEqual([Array.from(a.openNext), Array.from(a.openIn)], [Array.from(c.openNext), Array.from(c.openIn)]);
});

test('MazeSpec отвергает недопустимые параметры так же, как оригинал', () => {
  assert.throws(() => MazeSpec.proportional(0, 1));
  assert.throws(() => MazeSpec.proportional(21, 1));
  assert.throws(() => new MazeSpec(5, 228, 0, 5, 1));
  assert.throws(() => new MazeSpec(5, 228, 5, 40, 1)); // шарик не помещается
  assert.throws(() => new LevelDef(0, 0, 0, 5, 1).spec(-1));
  assert.throws(() => superLevel(1, 0));
});
