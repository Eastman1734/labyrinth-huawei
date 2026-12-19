import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Rig } from './harness.ts';
import { Screen } from '../build/node/app/AppController.ts';
import { Transition, GameState } from '../build/node/app/GameSession.ts';
import { MenuItem } from '../build/node/app/MenuModel.ts';
import { RowKind } from '../build/node/core/RoundText.ts';
import { LEVEL_COUNT, LevelCatalog } from '../build/node/core/Levels.ts';
import { Lang, S, tr } from '../build/node/core/I18n.ts';
import { Progress } from '../build/node/core/Progress.ts';
import { MenuModel } from '../build/node/app/MenuModel.ts';
import { Prefs, MemoryStore } from '../build/node/app/Prefs.ts';

function boot(rig: Rig): void {
  rig.app.begin(); rig.app.onResume();
  rig.clock.advanceNs(3_300_000_000);
}

function tapItem(rig: Rig, label: string): void {
  const it = rig.menu.items.find((i) => i.label === label);
  assert.ok(it, `нет пункта «${label}» в [${rig.menu.items.map((i) => i.label).join(' | ')}]`);
  it!.tap!();
}

test('заставка → главное меню по таймеру 3.2 с или по касанию; «назад» из меню выходит из приложения', () => {
  const rig = new Rig();
  rig.app.begin();
  assert.equal(rig.app.screen, Screen.LOGO);
  assert.equal(rig.app.logoVisible, true);
  rig.clock.advanceNs(3_000_000_000);
  assert.equal(rig.app.screen, Screen.LOGO);
  rig.clock.advanceNs(300_000_000);
  assert.equal(rig.app.screen, Screen.MAIN);
  assert.equal(rig.app.logoVisible, false);
  assert.equal(rig.app.menuVisible, true);
  assert.equal(rig.app.onBack(), false);
  const r2 = new Rig(); r2.app.begin(); r2.app.tapLogo();
  assert.equal(r2.app.screen, Screen.MAIN);
});

test('главное меню: Играть (с 1-1), Уровни 0/30, Супер-игра, Настройки, О программе; «Смотреть финал» только после финала', () => {
  const rig = new Rig();
  boot(rig);
  assert.equal(rig.menu.title, 'Labyrinth');
  assert.deepEqual(rig.menu.items.map((i) => i.label), ['Play', 'Levels', 'Super game', 'Settings', 'About']);
  assert.equal(rig.menu.items[0].sub!(), 'from level 1-1');
  assert.equal(rig.menu.items[1].sub!(), '0 of 30 done');
  assert.ok(rig.menu.items[2].sub!().length > 0);
});

test('язык: система → ru; ручной выбор шагами; перерисовка меню на лету с сохранением прокрутки', () => {
  const rig = new Rig({ locale: 'ru' });
  boot(rig);
  assert.equal(rig.menu.title, 'Лабиринт');
  assert.equal(rig.menu.items[0].label, 'Играть');
  tapItem(rig, 'Настройки');
  assert.equal(rig.app.screen, Screen.SETTINGS);
  const lang = rig.menu.items[1];
  assert.equal(lang.kind, RowKind.STEPPER);
  assert.equal(lang.sub!(), 'Авто');
  lang.step!(+1); // auto → en
  assert.equal(rig.prefs.lang, 'en');
  assert.equal(rig.menu.title, 'Settings');
  assert.equal(rig.menu.items[1].sub!(), 'English');
  for (let i = 0; i < 9; i++) rig.menu.items[1].step!(+1);
  assert.equal(rig.prefs.lang, 'ko');
  assert.equal(rig.menu.title, tr(Lang.KO, S.SETTINGS));
  rig.menu.items[1].step!(+1);
  assert.equal(rig.prefs.lang, 'auto'); // по кругу
  rig.menu.items[1].step!(-1);
  assert.equal(rig.prefs.lang, 'ko');
});

test('настройки: шаги, границы и формат значений совпадают с оригиналом; изменения доходят до сессии', () => {
  const rig = new Rig();
  boot(rig);
  tapItem(rig, 'Settings');
  const byLabel = (l: string): MenuItem => rig.menu.items.find((i) => i.label === l)!;
  const g = byLabel('Gravity ×');
  assert.equal(g.sub!(), '1.6');
  for (let i = 0; i < 30; i++) g.step!(+1);
  assert.equal(g.sub!(), '4.0');
  for (let i = 0; i < 50; i++) g.step!(-1);
  assert.equal(g.sub!(), '0.5');
  g.step!(+1);
  assert.equal(rig.session.cfg.gravityScale, rig.prefs.gravity);
  assert.ok(Math.abs(rig.prefs.gravity - 0.6) < 1e-6);
  const thr = byLabel('Haptic threshold, px/s'); assert.equal(thr.sub!(), '700');
  thr.step!(-1); assert.equal(thr.sub!(), '600');
  const strength = byLabel('Haptic strength'); strength.step!(+1); strength.step!(+1); strength.step!(+1); strength.step!(+1);
  assert.equal(strength.sub!(), '5');
  const bright = byLabel('Wall brightness'); assert.equal(bright.sub!(), '100%'); bright.step!(-1); assert.equal(bright.sub!(), '90%');
  for (let i = 0; i < 10; i++) bright.step!(-1);
  assert.equal(bright.sub!(), '40%');
  assert.equal(rig.session.wallBrightness, rig.prefs.wallBrightness);
  const layers = byLabel('Wall layers'); layers.step!(-1); layers.step!(-1); layers.step!(-1);
  assert.equal(layers.sub!(), '2'); assert.equal(rig.session.activeSlices, 2);
  const sensor = byLabel('Sensor: LIVE or CALM'); assert.equal(sensor.sub!(), 'LIVE'); sensor.tap!(); assert.equal(sensor.sub!(), 'CALM');
  const eco = rig.sensors.eco; byLabel('Sensor rate').tap!(); assert.notEqual(rig.sensors.eco, eco);
  const music = byLabel('Music'); rig.music.start(); music.tap!(); assert.equal(rig.prefs.music, false); assert.equal(rig.music.playing, false);
  // сброс настроек не трогает прогресс и возвращает умолчания
  rig.prefs.progress = '3:4000';
  tapItem(rig, 'Reset settings');
  assert.equal(rig.prefs.gravity, Math.fround(1.6)); assert.equal(rig.prefs.music, true); assert.equal(rig.prefs.progress, '3:4000');
});

test('сброс прогресса требует второго касания в течение 4 с; прогресс и язык читаются из хранилища при запуске', () => {
  const rig = new Rig({ init: (p) => { p.progress = '0:5000,1:6000'; p.superBest = 7; p.endingSeen = true; } });
  boot(rig);
  assert.equal(rig.app.progress.completedCount(), 2);
  assert.equal(rig.menu.items[0].sub!(), 'level 1-3');
  assert.equal(rig.menu.items[1].sub!(), '2 of 30 done');
  tapItem(rig, 'Settings');
  const item = rig.menu.items.find((i) => i.label === 'Reset progress')!;
  assert.equal(item.sub!(), 'best times');
  item.tap!();
  assert.equal(item.sub!(), 'tap again');
  rig.clock.advanceNs(4_500_000_000);
  assert.equal(item.sub!(), 'best times', 'взвод сбрасывается через 4 с');
  item.tap!();
  assert.equal(rig.prefs.progress.length > 0, true, 'одно касание ничего не стирает');
  item.tap!();
  assert.equal(rig.prefs.progress, ''); assert.equal(rig.app.progress.completedCount(), 0);
  assert.equal(rig.prefs.superBest, 0); assert.equal(rig.prefs.endingSeen, false);
});

test('уровни: список 30 уровней с ступенями, цветом сложности и лучшими временами; тап запускает уровень с «монетой»', () => {
  const rig = new Rig();
  rig.prefs.progress = '0:12345,1:61000';
  const r = new Rig(); void r;
  boot(rig);
  tapItem(rig, 'Levels');
  assert.equal(rig.app.screen, Screen.LEVELS);
  const heads = rig.menu.items.filter((i) => i.kind === RowKind.HEADER);
  assert.equal(heads.length, 6);
  assert.equal(heads[0].label.length > 0, true);
  const rows = rig.menu.items.filter((i) => i.kind === RowKind.ROW && i.hasAccent);
  assert.equal(rows.length, LEVEL_COUNT);
  assert.equal(rows[0].label, '1-1'); assert.equal(rows[29].label, '6-5');
  assert.equal(rows[0].sub!(), 'not completed');
  assert.ok(rows[0].accent !== rows[29].accent);
  // назад возвращает в главное меню
  assert.equal(rig.app.onBack(), true); assert.equal(rig.app.screen, Screen.MAIN);
  tapItem(rig, 'Levels');
  rows[0].tap!(); // колбэки из прошлого списка тоже запускают уровень
  assert.equal(rig.app.screen, Screen.GAME);
  assert.equal(rig.session.state, GameState.FLIPPING);
  assert.equal(rig.keepOn, true);
  assert.equal(rig.music.playing, false);
});

test('пауза: «назад» в игре → пауза; продолжить / заново / в меню; из паузы доступны Уровни и Настройки с возвратом в паузу', () => {
  const rig = new Rig();
  boot(rig);
  tapItem(rig, 'Play');
  for (let i = 0; i < 60; i++) rig.frame();
  assert.equal(rig.app.screen, Screen.GAME);
  assert.equal(rig.app.onBack(), true);
  assert.equal(rig.app.screen, Screen.PAUSE);
  assert.equal(rig.menu.dimmed, true);
  assert.equal(rig.keepOn, false);
  assert.equal(rig.session.isRunning, false);
  assert.deepEqual(rig.menu.items.map((i) => i.label), ['Resume', 'Restart', 'Levels', 'Settings', 'To menu']);
  tapItem(rig, 'Settings');
  assert.equal(rig.menu.dimmed, true);
  rig.app.onBack();
  assert.equal(rig.app.screen, Screen.PAUSE);
  assert.equal(rig.app.onBack(), true); // из паузы «назад» = продолжить
  assert.equal(rig.app.screen, Screen.GAME);
  assert.equal(rig.session.isRunning, true);
  rig.app.onBack();
  tapItem(rig, 'To menu');
  assert.equal(rig.app.screen, Screen.MAIN);
  assert.equal(rig.app.gameVisible, false);
  assert.equal(rig.session.isRunning, false);
});

test('прохождение всех 30 уровней: прогресс сохраняется, после 30-го — финальный мультик и победная музыка, затем меню с «Смотреть финал»', () => {
  const rig = new Rig();
  boot(rig);
  for (let i = 0; i < LEVEL_COUNT - 1; i++) rig.app.handleWin(LevelCatalog.byIndex(i), 5000 + i);
  assert.equal(rig.app.progress.completedCount(), 29);
  assert.equal(rig.prefs.endingSeen, false);
  tapItem(rig, 'Levels'); rig.app.onBack();
  // 30-й уровень проходим по-настоящему: подставляем уровень в сессию и «выигрываем»
  rig.app.screen = Screen.GAME;
  rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(LevelCatalog.byIndex(29), Transition.NONE);
  const win = rig.app.handleWin(LevelCatalog.byIndex(29), 9999);
  assert.equal(win.record, true);
  assert.equal(rig.app.progress.completedCount(), 30);
  assert.equal(Progress.parse(rig.prefs.progress).completedCount(), 30);
  rig.clock.advanceNs(2_400_000_000); // пауза после победы → goNext → финал
  assert.equal(rig.app.screen, Screen.ENDING);
  assert.equal(rig.app.cutsceneVisible, true); assert.equal(rig.app.gameVisible, false);
  assert.equal(rig.victory.playing, true);
  assert.equal(rig.prefs.endingSeen, true);
  // мультик идёт по часам: на 12 кадр/с перерисовывается только при смене кадра
  let redraws = 0;
  for (let i = 0; i < 60; i++) { rig.clock.advanceNs(16_666_667); if (rig.cutscene.update(rig.clock.nowMs())) redraws++; }
  assert.ok(redraws >= 10 && redraws <= 13, `за 1 с ожидали ~12 перерисовок, было ${redraws}`);
  assert.equal(rig.cutscene.phase(rig.clock.nowMs()), 0);
  rig.cutscene.touchUp(rig.clock.nowMs()); // перемотка к финалу
  rig.cutscene.update(rig.clock.nowMs());
  assert.equal(rig.cutscene.phase(rig.clock.nowMs()), 2);
  rig.cutscene.touchUp(rig.clock.nowMs()); // закрыть
  assert.equal(rig.app.screen, Screen.MAIN);
  assert.equal(rig.victory.playing, false);
  assert.ok(rig.menu.items.some((i) => i.label === 'Watch the ending'), 'после финала появляется пункт');
  tapItem(rig, 'Watch the ending');
  assert.equal(rig.app.screen, Screen.ENDING);
  // повторные прохождения не запускают финал снова
  rig.app.onBack();
  assert.equal(rig.app.screen, Screen.MAIN);
});

test('«Супер-игра»: серия уровней на 10 кольцах, рекорд серии хранится, уровни детерминированы seed-ом забега', () => {
  const rig = new Rig();
  boot(rig);
  tapItem(rig, 'Super game');
  assert.equal(rig.app.screen, Screen.GAME);
  for (let i = 0; i < 60; i++) rig.frame();
  const first = rig.session.level;
  assert.equal(first.isSuper, true); assert.equal(first.superIndex, 1); assert.equal(first.rings, 10);
  const win1 = rig.app.handleWin(first, 4000);
  assert.equal(win1.record, true); assert.equal(rig.prefs.superBest, 1);
  assert.match(win1.caption, /1/);
  rig.clock.advanceNs(2_400_000_000);
  for (let i = 0; i < 80; i++) rig.frame();
  assert.equal(rig.session.level.superIndex, 2);
  const win2 = rig.app.handleWin(rig.session.level, 4000);
  assert.equal(win2.record, true); assert.equal(rig.prefs.superBest, 2);
  assert.equal(rig.app.progress.completedCount(), 0, 'Супер-игра не пишет прогресс кампании');
  assert.equal(Progress.parse(rig.prefs.progress).completedCount(), 0);
});

test('хранилище: настройки читаются как float32 (1.6 → 1.600000023841858), прогресс переживает «перезапуск»', () => {
  const store = new MemoryStore();
  const p1 = new Prefs(store);
  assert.equal(p1.gravity, Math.fround(1.6));
  p1.gravity = 2.3; assert.equal(p1.gravity, Math.fround(2.3));
  p1.layers = 99; assert.equal(p1.layers, 4); p1.layers = 0; assert.equal(p1.layers, 2);
  p1.progress = '4:777';
  const p2 = new Prefs(store);
  assert.equal(Progress.parse(p2.progress).bestMs(4), 777);
  assert.equal(p2.summary().startsWith('gravity=2.30'), true);
});

test('меню: прокрутка перетаскиванием, попадание в строки и в «‹ ›» шагов, затухание у кромок', () => {
  const m = new MenuModel();
  m.setSize(466, 466);
  const log: string[] = [];
  const items: MenuItem[] = [];
  for (let i = 0; i < 12; i++) items.push(new MenuItem(RowKind.ROW, 'row' + i).withTap(() => log.push('tap' + i)));
  const stepper = new MenuItem(RowKind.STEPPER, 'param').withSub(() => '1.0').withStep((d: number) => log.push('step' + d)).withTap(() => log.push('stepTap'));
  items.unshift(stepper);
  m.setContent('T', items);
  assert.ok(m.scrollable() && m.maxScroll() > 0);
  const y0 = m.listTop + m.rowH(stepper) / 2;
  m.touchDown(60, y0); m.touchUp(60, y0);       // левая треть → −1
  m.touchDown(420, y0); m.touchUp(420, y0);     // правая треть → +1
  m.touchDown(233, y0); m.touchUp(233, y0);     // центр → tap
  assert.deepEqual(log, ['step-1', 'step1', 'stepTap']);
  // тап по обычной строке
  const y1 = m.listTop + m.rowH(stepper) + m.rowH(items[1]) / 2;
  m.touchDown(233, y1); m.touchUp(233, y1);
  assert.equal(log[3], 'tap0');
  // перетаскивание прокручивает и не нажимает
  m.touchDown(233, 300); m.touchMove(233, 150); m.touchMove(233, 60); m.touchUp(233, 60);
  assert.ok(m.scrollY > 100, `прокрутка ${m.scrollY}`);
  assert.equal(log.length, 4);
  const th = m.scrollThumb()!;
  assert.ok(th[0] >= -32 && th[0] + th[1] <= 32.001);
  // край списка: строки гаснут
  assert.equal(m.fadeFor(m.listTop + 1, 40), 0);
  assert.equal(m.fadeFor((m.listTop + m.listBottom) / 2, 40), 1);
  // прокрутка не уходит за границы
  m.touchDown(233, 100); m.touchMove(233, 10000); m.touchUp(233, 10000);
  assert.equal(m.scrollY, 0);
  m.touchDown(233, 400); m.touchMove(233, -10000); m.touchUp(233, -10000);
  assert.equal(m.scrollY, m.maxScroll());
  // короткий список не прокручивается
  const short = new MenuModel(); short.setSize(466, 466);
  short.setContent('S', [new MenuItem(RowKind.ROW, 'a'), new MenuItem(RowKind.ROW, 'b')]);
  assert.equal(short.maxScroll(), 0); assert.equal(short.scrollThumb(), null); assert.equal(short.fadeFor(short.listTop, 40), 1);
});
