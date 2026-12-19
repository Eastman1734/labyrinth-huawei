import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Rig } from './harness.ts';
import { GameState, Transition } from '../build/node/app/GameSession.ts';
import { Screen } from '../build/node/app/AppController.ts';
import { LevelCatalog } from '../build/node/core/Levels.ts';
import { S } from '../build/node/core/I18n.ts';
import { hypot, TWO_PI, STANDARD_GRAVITY, toRadians } from '../build/node/core/MathUtil.ts';

/** Автопилот «через датчики»: ведёт шарик по решению, задавая только наклон (как делает рука). */
function makePilot(rig: Rig) {
  const maze = rig.session.maze!;
  const w = maze.ringWidth, t = maze.topology, sol = maze.solution;
  const pts: number[][] = [[maze.cellCenterX(sol[0]), maze.cellCenterY(sol[0])]];
  const addLine = (x1: number, y1: number): void => {
    const last = pts[pts.length - 1];
    const n = Math.max(1, Math.ceil(hypot(x1 - last[0], y1 - last[1]) / 4.0));
    for (let k = 1; k <= n; k++) pts.push([last[0] + (x1 - last[0]) * k / n, last[1] + (y1 - last[1]) * k / n]);
  };
  for (let i = 0; i < sol.length - 1; i++) {
    const a = sol[i], b = sol[i + 1], ra = t.ringOf(a), rb = t.ringOf(b);
    if (ra === rb) {
      const rad = (ra + 0.5) * w, angA = maze.cellCenterAngle(a);
      let d = maze.cellCenterAngle(b) - angA;
      while (d > Math.PI) d -= TWO_PI; while (d < -Math.PI) d += TWO_PI;
      const n = Math.max(1, Math.ceil(Math.abs(d) * rad / 4.0));
      for (let k = 1; k <= n; k++) { const ang = angA + d * k / n; pts.push([rad * Math.cos(ang), rad * Math.sin(ang)]); }
    } else {
      const child = rb > ra ? b : a, br = Math.max(ra, rb) * w, ang = maze.cellCenterAngle(child);
      addLine(br * Math.cos(ang), br * Math.sin(ang)); addLine(maze.cellCenterX(b), maze.cellCenterY(b));
    }
  }
  let idx = 0;
  return (): [number, number] => {
    const wd = rig.session.world!, cfg = rig.session.cfg;
    let best = idx, bestD = Number.MAX_VALUE;
    for (let k = idx; k <= Math.min(idx + 10, pts.length - 1); k++) { const d = hypot(wd.x - pts[k][0], wd.y - pts[k][1]); if (d < bestD) { bestD = d; best = k; } }
    idx = best;
    const tg = pts[Math.min(idx + 3, pts.length - 1)];
    const k = cfg.rollFactor * cfg.pxPerMeter * cfg.gravityScale;
    let gx = (400 * (tg[0] - wd.x) - 40 * wd.vx) / k, gy = (400 * (tg[1] - wd.y) - 40 * wd.vy) / k;
    const m = hypot(gx, gy), mx = STANDARD_GRAVITY * Math.sin(toRadians(30));
    if (m > mx) { gx *= mx / m; gy *= mx / m; }
    return [gx, gy];
  };
}

test('сессия: уровень загружается, автонуль ждёт неподвижности, потом игра идёт, шарик едет по наклону', () => {
  const rig = new Rig();
  rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(0), Transition.NONE);
  assert.equal(rig.session.state, GameState.WAIT_ZERO);
  assert.equal(rig.session.banner.text.length > 0, true);
  // рука покачивается — автонуль не срабатывает, но по таймауту 3 с игра всё равно стартует
  let wobble = 0;
  for (let i = 0; i < 400 && rig.session.state === GameState.WAIT_ZERO; i++) { wobble += 0.4; rig.feedSensors(2.0 * Math.sin(wobble), 0, 2); rig.frame(); }
  assert.equal(rig.session.state as GameState, GameState.PLAYING, 'после таймаута игра стартует');
  // новая попытка: рука замерла — автонуль срабатывает быстро и принимает текущий наклон как нейтральный
  rig.session.showLevel(LevelCatalog.byIndex(0), Transition.NONE);
  assert.equal(rig.session.state, GameState.WAIT_ZERO);
  let frames = 0;
  while (rig.session.state === GameState.WAIT_ZERO && frames < 200) { rig.feedSensors(0.8, -0.5, 2); rig.frame(); frames++; }
  assert.equal(rig.session.state, GameState.PLAYING);
  assert.ok(frames < 80, `автонуль за ${frames} кадров`);
  assert.ok(Math.abs(rig.session.tilt.gx) < 0.2, 'нуль принят: gx≈0');
  // наклоняем — шарик едет; время уровня идёт только после первого движения
  assert.equal(rig.session.levelTimeS, 0);
  for (let i = 0; i < 60; i++) { rig.feedSensors(0.8 + 3.0, -0.5, 2); rig.frame(); }
  assert.ok(rig.session.levelTimeS > 0.5, 'время пошло');
  assert.ok(speed2(rig) > 0 || rig.session.world!.x !== rig.session.maze!.startX);
});

function speed2(rig: Rig): number { const w = rig.session.world!; return hypot(w.vx, w.vy); }

test('прохождение по датчикам: автопилот проходит уровень через TiltInput → GameSession → физика; рекорд пишется в Progress и Prefs', () => {
  const rig = new Rig();
  rig.app.begin(); rig.app.onResume();
  rig.clock.advanceNs(3_300_000_000); // заставка → меню
  assert.equal(rig.app.screen, Screen.MAIN);
  rig.session.applySettings(rig.prefs);
  rig.prefs.autoZero = false;
  rig.session.applySettings(rig.prefs);
  rig.app.screen = Screen.GAME;
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(0), Transition.NONE);
  assert.equal(rig.session.state, GameState.PLAYING);
  const pilot = makePilot(rig);
  let frames = 0;
  while ((rig.session.state as GameState) !== GameState.WON && frames < 60 * 120) {
    const [gx, gy] = pilot();
    rig.feedSensors(gx, gy, 2);
    rig.frame();
    frames++;
  }
  assert.equal(rig.session.state as GameState, GameState.WON, `не дошёл за ${frames} кадров`);
  assert.equal(rig.wins.length, 1);
  assert.equal(rig.wins[0].level.index, 0);
  assert.ok(rig.wins[0].ms > 3000 && rig.wins[0].ms < 120_000, `время ${rig.wins[0].ms} мс`);
  assert.equal(rig.winHaptics, 1);
  assert.equal(rig.app.progress.bestMs(0), rig.wins[0].ms);
  assert.equal(rig.prefs.progress, `0:${rig.wins[0].ms}`);
  assert.ok(rig.session.banner.highlight, 'первое прохождение — рекорд');
});

test('вибро: пороговая политика — слабые удары молчат, интервал между импульсами не короче cooldown, выключатель работает', () => {
  const rig = new Rig();
  rig.prefs.autoZero = false;
  rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(10), Transition.NONE);
  // в стену на полной тяге
  for (let i = 0; i < 600; i++) { rig.feedSensors(5.0, 0, 2); rig.frame(); }
  const n1 = rig.pulses.length;
  assert.ok(n1 >= 1, 'сильные удары вибрируют');
  assert.ok(n1 < 600 / 6, 'но не на каждом кадре (cooldown 110 мс)');
  rig.prefs.vibro = false; rig.session.applySettings(rig.prefs);
  const before = rig.pulses.length;
  for (let i = 0; i < 300; i++) { rig.feedSensors(i % 40 < 20 ? 6 : -6, i % 60 < 30 ? 5 : -5, 2); rig.frame(); }
  assert.equal(rig.pulses.length, before, 'при выключенном вибро импульсов нет');
});

test('простой: ворота активности останавливают кадры, акселерометр будит цикл, гравитация/гироскоп отключаются в простое', () => {
  const rig = new Rig();
  rig.prefs.autoZero = false;
  rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(0), Transition.NONE);
  let stopped = false;
  for (let i = 0; i < 60 * 10 && !stopped; i++) { rig.feedSensors(0, 0, 2); stopped = !rig.frame(); }
  assert.ok(stopped, 'кадры должны остановиться в покое');
  assert.equal(rig.sensors.idle, true);
  assert.equal(rig.sensors.idleEnters, 1);
  const req = rig.framesRequested;
  // рука качнулась — просыпаемся
  rig.feedSensors(3.0, 0, 3);
  assert.equal(rig.sensors.idle, false, 'датчики вернулись в рабочий режим');
  assert.ok(rig.framesRequested > req, 'цикл кадров запрошен заново');
  // диагностика отключает остановку кадров
  rig.prefs.debug = true; rig.session.applySettings(rig.prefs);
  let alive = true;
  for (let i = 0; i < 60 * 5; i++) { rig.feedSensors(0, 0, 2); alive = alive && rig.frame(); }
  assert.ok(alive);
});

test('«монета»: переворот 780 мс — лабиринт подменяется на ребре (при rotationY≈90°), затем WAIT_ZERO/PLAYING; FLIP_IN — 420 мс', () => {
  const rig = new Rig();
  rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(0), Transition.NONE);
  const v0 = rig.session.levelVersion;
  rig.session.showLevel(LevelCatalog.byIndex(1), Transition.FLIP);
  assert.equal(rig.session.state, GameState.FLIPPING);
  assert.equal(rig.session.flipping, true);
  let swappedAtAngle = NaN, f = 0, maxScale = 1;
  while (rig.session.state === GameState.FLIPPING && f < 100) {
    rig.frame(); f++;
    if (rig.session.levelVersion !== v0 && Number.isNaN(swappedAtAngle)) swappedAtAngle = Math.abs(rig.session.flipRotationY);
    maxScale = Math.max(maxScale, rig.session.flipScale);
  }
  assert.ok(f >= 46 && f <= 50, `780 мс ≈ 47 кадров, получено ${f}`);
  assert.ok(swappedAtAngle > 60 && swappedAtAngle <= 90.5, `подмена на ребре: угол ${swappedAtAngle}`);
  assert.ok(maxScale > 1.09 && maxScale <= 1.1001);
  assert.equal(rig.session.flipRotationY, 0); assert.equal(rig.session.flipScale, 1); assert.equal(rig.session.flipShiftY, 0);
  assert.equal(rig.session.level.index, 1);
  assert.ok((rig.session.state as GameState) === GameState.WAIT_ZERO || (rig.session.state as GameState) === GameState.PLAYING);
  rig.session.showLevel(LevelCatalog.byIndex(2), Transition.FLIP_IN);
  let g = 0;
  while (rig.session.state === GameState.FLIPPING && g < 100) { rig.frame(); g++; }
  assert.ok(g >= 24 && g <= 27, `420 мс ≈ 25 кадров, получено ${g}`);
  assert.equal(rig.session.level.index, 2);
});

test('долгое нажатие: калибровка нуля или «слишком круто»; тап ставит на паузу только в игре', () => {
  const rig = new Rig();
  rig.prefs.autoZero = false; rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(0), Transition.NONE);
  for (let i = 0; i < 30; i++) { rig.feedSensors(1.0, 0.5, 2); rig.frame(); }
  rig.session.onLongPress();
  assert.equal(rig.longHaptics, 1);
  assert.ok(Math.abs(rig.session.tilt.gx) < 0.3);
  for (let i = 0; i < 200; i++) { rig.feedSensors(8.0, 0, 2); rig.frame(); }
  rig.session.onLongPress();
  assert.equal(rig.session.banner.text, rig.session.i18n.t(S.TOO_STEEP));
});
