import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TiltInput, TiltMode, TAU_LIVE, TAU_CALM, MAX_ZERO, MAX_GAP_S, MAX_ALPHA } from '../build/node/core/TiltInput.ts';
import { Parallax } from '../build/node/core/Parallax.ts';
import { StillnessDetector } from '../build/node/core/StillnessDetector.ts';
import { ActivityGate } from '../build/node/core/ActivityGate.ts';
import { HapticPolicy } from '../build/node/core/HapticPolicy.ts';
import { mazeIndex, pixelCost, wallArea } from '../build/node/core/DisplayPower.ts';
import { MazeGenerator } from '../build/node/core/MazeGenerator.ts';
import { LevelCatalog } from '../build/node/core/Levels.ts';
import { wallTopColor } from '../build/node/core/Palette.ts';
import { golden, near, sameBits } from './util.ts';
import { STANDARD_GRAVITY } from '../build/node/core/MathUtil.ts';

interface TiltCase { k: number; mode0: number; events: [string, number, number, number, number, number, number][]; outs: number[][] }

test('TiltInput: 6 потоков по 400 событий (акселерометр, гравитация, гироскоп, режимы, поворот, нуль) совпадают с Kotlin', () => {
  const g = golden<{ cases: TiltCase[]; consts: Record<string, number> }>('tilt.json');
  assert.equal(TAU_LIVE, g.consts.tauLive);
  assert.equal(TAU_CALM, g.consts.tauCalm);
  assert.equal(MAX_GAP_S, g.consts.maxGap);
  assert.equal(MAX_ALPHA, g.consts.maxAlpha);
  sameBits(MAX_ZERO, g.consts.maxZero, 'MAX_ZERO');
  let maxDev = 0;
  for (const c of g.cases) {
    const tilt = new TiltInput(c.mode0 === 0 ? TiltMode.LIVE : TiltMode.CALM);
    c.events.forEach((e, i) => {
      const [op, x, y, z, tNs, modeAfter, rot] = e;
      switch (op) {
        case 'a': tilt.onAccelerometer(x, y, z, tNs); break;
        case 'g': tilt.onGravity(x, y, z, tNs); break;
        case 'y': tilt.onGyroscope(x * 0.2, y * 0.2, z * 0.3, tNs); break;
        case 'm': tilt.mode = modeAfter as TiltMode; break;
        case 'r': tilt.setDisplayRotation(rot); break;
        case 'c': tilt.calibrateZero(); break;
        case 'z': tilt.resetZero(); break;
        default: assert.fail('unknown op ' + op);
      }
      const o = c.outs[i];
      const got = [tilt.gx, tilt.gy, tilt.omegaZ, tilt.alphaZ, tilt.viewGx, tilt.viewGy, tilt.accGx, tilt.accGy];
      got.forEach((v, j) => { maxDev = Math.max(maxDev, Math.abs(v - o[j])); near(v, o[j], `case ${c.k} event ${i} (${op}) field ${j}`, 1e-9); });
      assert.equal(tilt.gravitySensorSeen ? 1 : 0, o[8], `case ${c.k} event ${i}: gravitySensorSeen`);
      near(tilt.zeroX, o[9], `case ${c.k} event ${i}: zeroX`, 1e-9);
      near(tilt.zeroY, o[10], `case ${c.k} event ${i}: zeroY`, 1e-9);
      assert.equal(tilt.mode, modeAfter, `case ${c.k} event ${i}: mode`);
    });
  }
  console.log(`  макс. отклонение выходов TiltInput от Kotlin: ${maxDev.toExponential(2)} м/с²`);
});

test('TiltInput: конвенция осей — правая сторона вниз (x датчика < 0) даёт gx > 0; отказ от калибровки круче 40°', () => {
  const t = new TiltInput(TiltMode.LIVE);
  for (let i = 0; i < 100; i++) t.onAccelerometer(-3.0, 0.0, 9.3, 1_000_000_000 + i * 10_000_000);
  assert.ok(t.gx > 2.9, `gx=${t.gx}`);
  assert.equal(t.calibrateZero(), true);
  assert.ok(Math.abs(t.gx) < 1e-9);
  const steep = new TiltInput(TiltMode.LIVE);
  for (let i = 0; i < 300; i++) steep.onAccelerometer(-STANDARD_GRAVITY * 0.9, 0.0, 3.0, 1_000_000_000 + i * 10_000_000);
  assert.equal(steep.calibrateZero(), false);
  assert.ok(MAX_ZERO < STANDARD_GRAVITY * 0.65);
  // поворот дисплея на 90°: X' = Y, Y' = −X
  const r = new TiltInput(TiltMode.LIVE);
  r.setDisplayRotation(1);
  for (let i = 0; i < 100; i++) r.onAccelerometer(0.0, -3.0, 9.3, 1_000_000_000 + i * 10_000_000);
  assert.ok(r.gx > 2.9 && Math.abs(r.gy) < 1e-6);
});

test('Parallax, StillnessDetector, ActivityGate, HapticPolicy: последовательности совпадают с Kotlin', () => {
  const g = golden<{ parallax: [number, number, number, number, number, number, number, boolean][]; stillness: [number, number, boolean][]; gate: [number, boolean, number, number, number, boolean, number, boolean, boolean, boolean][]; haptic: [number, number, number][]; powerMazes: number[][]; pixelCost: number[][] }>('misc.json');
  const par = new Parallax();
  g.parallax.forEach((r, i) => {
    par.update(r[0], r[1], r[2]);
    near(par.sx, r[3], `parallax sx ${i}`, 1e-12); near(par.sy, r[4], `parallax sy ${i}`, 1e-12);
    near(par.shiftX(18.0, 1.3), r[5], `shiftX ${i}`, 1e-10); near(par.shiftY(18.0, 1.3), r[6], `shiftY ${i}`, 1e-10);
    assert.equal(par.isSettled(r[1], r[2]), r[7], `isSettled ${i}`);
  });
  const st = new StillnessDetector();
  g.stillness.forEach((r, i) => assert.equal(st.update(1.0 / 60, r[0], r[1]), r[2], `stillness ${i}`));
  const gate = new ActivityGate();
  let wakes = 0, idles = 0;
  g.gate.forEach((r, i) => {
    const res = gate.onFrame(1.0 / 60, r[0], r[1], r[2], r[3], r[4], 0.5, 0.25);
    let wake = false;
    if (r[5]) wake = gate.shouldWake(0.0, r[6], 0.25);
    assert.equal(res, r[7], `gate onFrame ${i}`);
    assert.equal(gate.idle, r[8], `gate idle ${i}`);
    assert.equal(wake, r[9], `gate wake ${i}`);
    if (wake) wakes++;
    if (gate.idle) idles++;
  });
  assert.ok(idles > 20 && wakes >= 1, `сценарий должен реально засыпать (${idles}) и просыпаться (${wakes})`);
  const hp = new HapticPolicy();
  g.haptic.forEach((r, i) => {
    if (i === 100) { hp.strength = 5; hp.thresholdPxS = 300.0; }
    assert.equal(hp.onImpact(r[0], r[1]), r[2], `haptic ${i}`);
  });
  g.powerMazes.forEach((r, i) => {
    const d = LevelCatalog.levels[i];
    const m = MazeGenerator.generate(d.spec());
    near(wallArea(m), r[0], `wallArea ${i}`, 1e-6);
    near(mazeIndex(m, wallTopColor(d.difficulty)), r[1], `mazeIndex ${i}`, 1e-12);
  });
  g.pixelCost.forEach((r) => near(pixelCost(r[0]), r[1], `pixelCost ${r[0]}`, 1e-12));
});
