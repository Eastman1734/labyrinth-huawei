import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MazeGenerator } from '../build/node/core/MazeGenerator.ts';
import { MazeSpec } from '../build/node/core/MazeSpec.ts';
import { Maze } from '../build/node/core/Maze.ts';
import { BallWorld, PhysicsConfig } from '../build/node/core/Physics.ts';
import { LevelCatalog, LevelDef } from '../build/node/core/Levels.ts';
import { SplitMix64 } from '../build/node/core/Rng.ts';
import { STANDARD_GRAVITY, TWO_PI, hypot, toRadians } from '../build/node/core/MathUtil.ts';
import { golden } from './util.ts';

function gameCfg(def: LevelDef, maze: Maze): PhysicsConfig {
  const c = new PhysicsConfig(def.spec().ballRadiusPx, 2.0 * maze.outerEdgeRadius / 0.09);
  c.gravityScale = 1.6;
  return c;
}

interface Scenario { label: string; level: number; dt: number; every: number; inputSeed: number; rotate: boolean; abuse: boolean; rows: number[][] }

test('физика: траектории шарика повторяют оригинал (30–40 с игры, тяжёлые удары, вращение)', () => {
  const g = golden<{ scenarios: Scenario[] }>('physics.json');
  const report: string[] = [];
  for (const sc of g.scenarios) {
    const def = LevelCatalog.levels[sc.level];
    const maze = MazeGenerator.generate(def.spec());
    const world = new BallWorld(maze, gameCfg(def, maze));
    const rng = SplitMix64.fromNumber(sc.inputSeed);
    let gx = 0, gy = 0, om = 0, al = 0, nextChange = 0, t = 0, frame = 0, row = 0;
    let maxDev = 0;
    let firstBad = '';
    while (row < sc.rows.length) {
      if (t >= nextChange) {
        nextChange = t + rng.nextDoubleRange(0.05, 0.5);
        const big = sc.abuse && rng.nextDouble() < 0.3;
        const lim = big ? 30.0 : 5.5;
        gx = rng.nextDoubleRange(-lim, lim); gy = rng.nextDoubleRange(-lim, lim);
        if (sc.rotate) { om = rng.nextDoubleRange(-8.0, 8.0); al = rng.nextDoubleRange(-40.0, 40.0); } else { om = 0; al = 0; }
      }
      world.step(sc.dt, gx, gy, om, al);
      if (frame % sc.every === 0) {
        const w = sc.rows[row++];
        const dev = Math.max(Math.abs(world.x - w[0]), Math.abs(world.y - w[1]));
        if (dev > maxDev) maxDev = dev;
        if (dev > 1e-6 && firstBad === '') firstBad = `кадр ${frame}: (${world.x}, ${world.y}) vs (${w[0]}, ${w[1]})`;
        assert.equal(world.reachedGoal ? 1 : 0, w[5], `${sc.label}: reachedGoal на кадре ${frame}`);
      }
      t += sc.dt; frame++;
    }
    report.push(`${sc.label}: макс. отклонение ${maxDev.toExponential(2)} px за ${row} точек`);
    assert.ok(maxDev <= 1e-6, `${sc.label}: траектория разошлась с оригиналом. ${firstBad}`);
  }
  console.log('  ' + report.join('\n  '));
});

interface SolveRow { level: number; frames: number; reached: boolean; x: number; y: number }

/** Тот же автопилот, что в SolveTest оригинала: ведёт шарик по решению, управляя только наклоном. */
class PathFollower {
  private pts: number[][] = [];
  private idx = 0;
  private cfg: PhysicsConfig;
  constructor(maze: Maze, cfg: PhysicsConfig) {
    this.cfg = cfg;
    const w = maze.ringWidth, t = maze.topology, sol = maze.solution;
    const list = this.pts;
    const addLine = (x1: number, y1: number): void => {
      const last = list[list.length - 1];
      const n = Math.max(1, Math.ceil(hypot(x1 - last[0], y1 - last[1]) / 4.0));
      const x0 = last[0], y0 = last[1];
      for (let k = 1; k <= n; k++) list.push([x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n]);
    };
    list.push([maze.cellCenterX(sol[0]), maze.cellCenterY(sol[0])]);
    for (let i = 0; i < sol.length - 1; i++) {
      const a = sol[i], b = sol[i + 1], ra = t.ringOf(a), rb = t.ringOf(b);
      if (ra === rb) {
        const rad = (ra + 0.5) * w, angA = maze.cellCenterAngle(a);
        let d = maze.cellCenterAngle(b) - angA;
        while (d > Math.PI) d -= TWO_PI;
        while (d < -Math.PI) d += TWO_PI;
        const n = Math.max(1, Math.ceil(Math.abs(d) * rad / 4.0));
        for (let k = 1; k <= n; k++) { const ang = angA + d * k / n; list.push([rad * Math.cos(ang), rad * Math.sin(ang)]); }
      } else {
        const child = rb > ra ? b : a, br = Math.max(ra, rb) * w, ang = maze.cellCenterAngle(child);
        addLine(br * Math.cos(ang), br * Math.sin(ang));
        addLine(maze.cellCenterX(b), maze.cellCenterY(b));
      }
    }
  }
  control(x: number, y: number, vx: number, vy: number, out: number[]): void {
    let best = this.idx, bestD = Number.MAX_VALUE;
    for (let k = this.idx; k <= Math.min(this.idx + 10, this.pts.length - 1); k++) {
      const d = hypot(x - this.pts[k][0], y - this.pts[k][1]);
      if (d < bestD) { bestD = d; best = k; }
    }
    this.idx = best;
    const tgt = this.pts[Math.min(this.idx + 3, this.pts.length - 1)];
    const ax = 400.0 * (tgt[0] - x) - 40.0 * vx, ay = 400.0 * (tgt[1] - y) - 40.0 * vy;
    const c = this.cfg;
    let gx = ax / (c.rollFactor * c.pxPerMeter * c.gravityScale), gy = ay / (c.rollFactor * c.pxPerMeter * c.gravityScale);
    const m = hypot(gx, gy), maxTilt = STANDARD_GRAVITY * Math.sin(toRadians(30.0));
    if (m > maxTilt) { gx *= maxTilt / m; gy *= maxTilt / m; }
    out[0] = gx; out[1] = gy;
  }
}

test('автопилот проходит все 30 уровней каталога наклоном, за то же число кадров, что оригинал', () => {
  const g = golden<{ solve: SolveRow[] }>('physics.json');
  let worst = 0;
  for (const def of LevelCatalog.levels) {
    const maze = MazeGenerator.generate(def.spec());
    const cfg = gameCfg(def, maze);
    const world = new BallWorld(maze, cfg);
    const pilot = new PathFollower(maze, cfg);
    const gg = [0, 0];
    let t = 0, frames = 0;
    while (t < 300.0 && !world.reachedGoal) {
      pilot.control(world.x, world.y, world.vx, world.vy, gg);
      world.step(1.0 / 60, gg[0], gg[1]);
      t += 1.0 / 60; frames++;
    }
    assert.ok(world.reachedGoal, `уровень ${def.label}: не дошёл за 300 с`);
    const want = g.solve[def.index];
    assert.equal(want.reached, true);
    assert.equal(frames, want.frames, `уровень ${def.label}: число кадров до цели (${frames}) ≠ оригинал (${want.frames})`);
    assert.ok(Math.abs(world.x - want.x) < 1e-6 && Math.abs(world.y - want.y) < 1e-6, `уровень ${def.label}: конечная точка`);
    worst = Math.max(worst, t);
  }
  console.log(`  проходимы 30 из 30, худшее время автопилота ${worst.toFixed(0)} с`);
});

/** Независимый «оракул»: брутфорс-зазор до всех стенок по определению капсулы (как Oracle.kt оригинала). */
function minGap(maze: Maze, x: number, y: number, ballRadius: number): number {
  const rc = ballRadius + maze.wallThickness / 2;
  const rho = hypot(x, y);
  let phi = Math.atan2(y, x);
  if (phi < 0) phi += TWO_PI;
  let best = Number.MAX_VALUE;
  for (const a of maze.arcs) {
    let inSpan = a.isFull;
    if (!inSpan) { let d = phi - a.startAngle; if (d < 0) d += TWO_PI; inSpan = d <= a.sweep; }
    const dist = inSpan ? Math.abs(rho - a.radius) : Math.min(hypot(x - a.sx, y - a.sy), hypot(x - a.ex, y - a.ey));
    best = Math.min(best, dist);
  }
  for (const w of maze.radials) {
    const t = Math.min(Math.max((x - w.sx) * w.ux + (y - w.sy) * w.uy, 0), w.length);
    best = Math.min(best, hypot(x - (w.sx + t * w.ux), y - (w.sy + t * w.uy)));
  }
  return best - rc;
}

test('фаззинг: при «злых» входах шарик не проходит сквозь стенки и не вдавливается (проверка на КАЖДОМ подшаге)', () => {
  for (const frameDt of [1.0 / 240, 1.0 / 60]) {
    let worstGap = Number.MAX_VALUE, substeps = 0, veryHard = 0, maxSpeed = 0;
    for (const rings of [4, 8, 10, 12]) for (let seed = 1; seed <= 8; seed++) {
      const spec = MazeSpec.proportional(rings, seed * 7919);
      const maze = MazeGenerator.generate(spec);
      const cfg = PhysicsConfig.forMaze(maze, spec.ballRadiusPx);
      const world = new BallWorld(maze, cfg);
      const rng = SplitMix64.fromNumber(seed * 31 + rings);
      let prevCell = maze.cellAt(world.x, world.y);
      const label = `rings=${rings} seed=${seed}`;
      world.substepListener = () => {
        substeps++;
        assert.ok(Number.isFinite(world.x) && Number.isFinite(world.y) && Number.isFinite(world.vx) && Number.isFinite(world.vy), `${label}: NaN/Inf`);
        assert.ok(hypot(world.vx, world.vy) <= cfg.maxSpeed * 1.001, `${label}: скорость выше maxSpeed`);
        const cell = maze.cellAt(world.x, world.y);
        if (!maze.connected(prevCell, cell)) assert.fail(`${label}: шарик прошёл сквозь стенку ${prevCell} → ${cell}`);
        prevCell = cell;
        const gap = minGap(maze, world.x, world.y, spec.ballRadiusPx);
        if (gap < worstGap) worstGap = gap;
        assert.ok(gap > -0.25, `${label}: вдавлен в стенку на ${-gap} px`);
      };
      let t = 0, next = 0, gx = 0, gy = 0, om = 0, al = 0;
      while (t < 40.0) {
        if (t >= next) {
          next = t + rng.nextDoubleRange(0.05, 0.5);
          const burst = rng.nextDouble() < 0.3;
          const mag = burst ? rng.nextDoubleRange(5.0, 40.0) : rng.nextDoubleRange(0.0, STANDARD_GRAVITY * Math.sin(Math.PI / 3));
          const ang = rng.nextDoubleRange(0.0, TWO_PI);
          gx = mag * Math.cos(ang); gy = mag * Math.sin(ang);
          om = rng.nextDoubleRange(-10.0, 10.0); al = rng.nextDoubleRange(-60.0, 60.0);
        }
        world.step(frameDt, gx, gy, om, al);
        if (world.lastImpactSpeed > 800.0) veryHard++;
        maxSpeed = Math.max(maxSpeed, hypot(world.vx, world.vy));
        t += frameDt;
      }
    }
    console.log(`  FUZZ dt=1/${Math.round(1 / frameDt)}: подшагов=${substeps}, ударов >800 px/с=${veryHard}, макс. скорость=${maxSpeed.toFixed(0)} px/с, худший зазор=${worstGap.toFixed(5)} px`);
    assert.ok(veryHard > 100, `фаззинг не добрался до опасного режима: veryHard=${veryHard}`);
  }
});

test('выстрел максимальной скоростью из каждой ячейки: сквозь стенку не проходит, за пределы лабиринта не вылетает', () => {
  const spec = MazeSpec.proportional(8, 11);
  const maze = MazeGenerator.generate(spec);
  const cfg = PhysicsConfig.forMaze(maze, spec.ballRadiusPx);
  const world = new BallWorld(maze, cfg);
  const rng = SplitMix64.fromNumber(5);
  for (let id = 0; id < maze.topology.cellCount; id++) for (let k = 0; k < 6; k++) {
    const ang = rng.nextDoubleRange(0.0, TWO_PI);
    world.resetTo(maze.cellCenterX(id), maze.cellCenterY(id), cfg.maxSpeed * Math.cos(ang), cfg.maxSpeed * Math.sin(ang));
    let prev = id;
    world.substepListener = () => {
      const c = maze.cellAt(world.x, world.y);
      if (!maze.connected(prev, c)) assert.fail(`выстрел из ячейки ${id} под ${ang}: сквозь стенку ${prev} → ${c}`);
      prev = c;
    };
    for (let i = 0; i < 120; i++) world.step(1.0 / 240, 0.0, 0.0);
    assert.ok(hypot(world.x, world.y) < maze.outerEdgeRadius, 'шарик вылетел за лабиринт');
  }
});

test('физика на пустой арене: шарик скатывается к стенке, цели нет, сброс возвращает старт', () => {
  const maze = Maze.arena(200, 8);
  const world = new BallWorld(maze, new PhysicsConfig(10, 2000));
  for (let i = 0; i < 600; i++) world.step(1 / 60, 3.0, 0.0);
  assert.ok(world.x > 150, 'шарик должен скатиться к правой стенке');
  assert.equal(world.reachedGoal, false);
  assert.ok(hypot(world.x, world.y) <= 200 - 10 - 4 + 1e-6);
  world.reset();
  assert.equal(world.x, maze.startX); assert.equal(world.vx, 0);
  assert.throws(() => world.step(0, 0, 0));
});
