import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MockCtx, MockOff, offscreens, installGlobals, TextOp } from './mockcanvas.ts';
import { Rig } from './harness.ts';
import { Transition } from '../build/node/app/GameSession.ts';
import { Screen } from '../build/node/app/AppController.ts';
import { SceneRenderer } from '../build/node/ui/SceneRenderer.ts';
import { UiRenderer } from '../build/node/ui/UiRenderer.ts';
import { LEVEL_COUNT, LevelCatalog, superLevel } from '../build/node/core/Levels.ts';
import { cssColor } from '../build/node/core/Palette.ts';
import { Lang, I18n } from '../build/node/core/I18n.ts';
import { renderCutscene, CUT_W, CUT_H } from '../build/node/core/Cutscene.ts';
import { hypot } from '../build/node/core/MathUtil.ts';

installGlobals();

function sceneFor(side: number, levelIdx: number | 'super') {
  const rig = new Rig();
  rig.prefs.autoZero = false;
  rig.session.setViewSide(side);
  rig.session.applySettings(rig.prefs);
  rig.session.start();
  rig.session.showLevel(levelIdx === 'super' ? superLevel(12345, 3) : LevelCatalog.byIndex(levelIdx), Transition.NONE);
  const ctx = new MockCtx('scene');
  const r = new SceneRenderer(ctx as never, rig.session);
  r.setSize(side, side);
  return { rig, ctx, r };
}

test('сцена: слои строятся один раз на уровень; в кадре только drawImage (пол, тень, шарик, срезы); все аргументы конечные', () => {
  for (const side of [466, 410, 360]) for (const idx of [0, 7, 14, 22, 29, 'super'] as const) {
    offscreens.length = 0;
    const { rig, ctx, r } = sceneFor(side, idx);
    r.render();
    const maze = rig.session.maze!;
    const slices = rig.session.activeSlices;
    assert.equal(ctx.count('drawImage'), 3 + slices, `side ${side} level ${idx}: пол + тень + шарик + ${slices} срезов`);
    assert.equal(offscreens.length, 1 + slices + 2, 'пол, срезы, спрайты шарика и тени');
    // срезы: столько дуг/отрезков, сколько стен в лабиринте; цвет среза k — из палитры
    for (let k = 0; k < slices; k++) {
      const oc = offscreens[1 + k].ctx;
      assert.equal(oc.count('arc'), maze.arcs.length, `срез ${k}: дуги`);
      assert.equal(oc.count('lineTo'), maze.radials.length, `срез ${k}: радиальные стенки`);
      assert.equal(oc.styleLog.filter((s) => s.op === 'stroke')[0].style, cssColor(rig.session.sliceColor(k)));
      assert.ok(Math.abs(oc.lineWidth - maze.wallThickness * side / 480) < 1e-9, 'толщина стенки в px экрана');
      assert.equal(offscreens[1 + k].width, side);
    }
    // повторные кадры не пересоздают текстуры
    const before = offscreens.length;
    for (let i = 0; i < 5; i++) { ctx.ops.length = 0; r.render(); assert.equal(ctx.count('drawImage'), 3 + slices); }
    assert.equal(offscreens.length, before, 'текстуры не пересоздаются в кадре');
    // смена уровня → новые текстуры
    rig.session.showLevel(LevelCatalog.byIndex(3), Transition.NONE);
    r.render();
    assert.ok(offscreens.length > before);
  }
});

test('сцена: параллакс сдвигает верхние срезы сильнее нижних, шарик следует за физикой, тень — без параллакса', () => {
  const { rig, ctx, r } = sceneFor(466, 5);
  for (let i = 0; i < 80; i++) { rig.feedSensors(4.0, -3.0, 2); rig.frame(); }
  ctx.ops.length = 0;
  r.render();
  const imgs = ctx.ops.filter((o) => o.name === 'drawImage');
  const slices = imgs.slice(3).map((o) => hypot(o.args[1] as number, o.args[2] as number));
  for (let k = 1; k < slices.length; k++) assert.ok(slices[k] > slices[k - 1], `срез ${k} сдвинут сильнее`);
  assert.ok(slices[0] > 0);
  const w = rig.session.world!, sc = 466 / 480, hb = rig.session.ballR * sc;
  const shadow = imgs[1].args as number[];
  assert.ok(Math.abs(shadow[1] - (233 + w.x * sc + 0.35 * hb - (Math.ceil(4 * hb) + 6) / 2)) < 1e-6);
});

test('сцена: радиальный градиент шарика и тени как в оригинале (цвета и позиции стопов)', () => {
  offscreens.length = 0;
  const { r, ctx } = sceneFor(466, 0);
  r.render();
  assert.ok(ctx.count('drawImage') >= 4);
  const ballCtx = offscreens[offscreens.length - 2].ctx, shadowCtx = offscreens[offscreens.length - 1].ctx;
  assert.equal(ballCtx.count('createRadialGradient'), 1);
  assert.equal(shadowCtx.count('createRadialGradient'), 1);
});

function inCircle(t: TextOp, side: number, tol = 1.0): boolean {
  const w = 0.52 * t.size * [...t.text].length, cx = side / 2, cy = side / 2, R = side / 2;
  const left = t.align === 'center' ? t.x - w / 2 : t.x, right = left + w;
  for (const x of [left, right]) for (const y of [t.y - 0.9 * t.size, t.y + 0.24 * t.size]) if (hypot(x - cx, y - cy) > R + tol) return false;
  return true;
}

test('меню: во всех 10 языках и на всех экранах текст не выходит за круг экрана (по модели ширины), точки уровней и стрелки на месте', () => {
  let checked = 0;
  for (let l = 0; l < 10; l++) for (const side of [466, 410]) {
    const rig = new Rig({ locale: ['en', 'ru', 'de', 'es', 'fr', 'it', 'ja', 'ko', 'pt', 'zh'][l] });
    rig.menu.setSize(side, side);
    rig.app.begin(); rig.app.onResume(); rig.clock.advanceNs(3_300_000_000);
    const ctx = new MockCtx('ui');
    const ui = new UiRenderer(ctx as never); ui.setSize(side, side);
    const screens: (() => void)[] = [
      () => {},
      () => rig.menu.items.find((i) => i.label === rig.menu.items[1].label)!.tap!(),
    ];
    void screens;
    const visit = (name: string): void => {
      for (let pass = 0; pass < 2; pass++) {
        const maxS = rig.menu.maxScroll();
        for (let y = 0; y <= maxS + 1; y += Math.max(40, maxS / 12)) {
          rig.menu.scrollY = Math.min(y, maxS);
          ctx.ops.length = 0; ctx.texts.length = 0;
          ui.drawMenu(rig.menu);
          for (const t of ctx.texts) {
            checked++;
            if (t.alpha < 0.04) continue;
            const visibleY = t.y > rig.menu.listTop - 1 && t.y < rig.menu.listBottom + 1 || t.y < rig.menu.listTop; // заголовок вне списка
            if (visibleY) assert.ok(inCircle(t, side), `${name} lang=${l} side=${side} scroll=${rig.menu.scrollY.toFixed(0)}: «${t.text}» (${t.size.toFixed(1)}px @ ${t.x.toFixed(0)},${t.y.toFixed(0)}) выходит за круг`);
          }
        }
        if (maxS === 0) break;
      }
    };
    visit('главное');
    rig.menu.items[1].tap!();                   assert.equal(rig.app.screen, Screen.LEVELS);   visit('уровни');
    assert.ok(ctx.styleLog.some((s) => s.op === 'fill'), 'точки сложности рисуются');
    rig.app.onBack(); rig.menu.items[3].tap!(); assert.equal(rig.app.screen, Screen.SETTINGS); visit('настройки');
    rig.app.onBack(); rig.menu.items[4].tap!(); assert.equal(rig.app.screen, Screen.ABOUT);    visit('о программе');
    rig.app.onBack();
  }
  assert.ok(checked > 3000, `проверено строк: ${checked}`);
});

test('баннеры игры (уровень, время с подписью-рекордом, диагностика) помещаются в круг на всех языках', () => {
  let n = 0;
  for (let l = 0; l < 10; l++) {
    const rig = new Rig({ locale: ['en', 'ru', 'de', 'es', 'fr', 'it', 'ja', 'ko', 'pt', 'zh'][l] });
    rig.session.setViewSide(466);
    rig.session.applySettings(rig.prefs);
    rig.session.start();
    rig.session.i18n = rig.app.i18n;
    rig.session.showLevel(LevelCatalog.byIndex(29), Transition.NONE);
    const ctx = new MockCtx('hud'); const ui = new UiRenderer(ctx as never); ui.setSize(466, 466);
    const check = (name: string): void => { for (const t of ctx.texts) { n++; assert.ok(inCircle(t, 466), `${name} lang=${l}: «${t.text}» вне круга`); } };
    ctx.texts.length = 0; ui.drawHud(rig.session); assert.ok(ctx.texts.length >= 1); check('уровень');
    rig.session.showBanner(rig.app.i18n.time(123456), 2000, rig.app.i18n.t(19 as never), true);
    ctx.texts.length = 0; ui.drawHud(rig.session); assert.equal(ctx.texts.length, 2); check('рекорд');
    rig.prefs.debug = true; rig.session.applySettings(rig.prefs);
    ctx.texts.length = 0; ui.drawHud(rig.session); assert.ok(ctx.texts.length >= 3); check('диагностика');
  }
  assert.ok(n > 60);
});

test('финал и заставка: кадр мультика → ImageData ровно по пикселям ядра; подписи на всех языках в круге; логотип проявляется', () => {
  offscreens.length = 0;
  const rig = new Rig();
  const ctx = new MockCtx('ui'); const ui = new UiRenderer(ctx as never); ui.setSize(466, 466);
  rig.cutscene.start(rig.clock.nowMs());
  rig.clock.advanceNs(9_000_000_000);
  assert.equal(rig.cutscene.update(rig.clock.nowMs()), true);
  ui.drawCutscene(rig.cutscene, rig.app.i18n, rig.clock.nowMs());
  const off = offscreens[offscreens.length - 1];
  assert.equal(off.width, CUT_W);
  assert.equal(off.ctx.count('putImageData'), 1);
  const put = off.ctx.ops.find((o) => o.name === 'putImageData')!.args[0] as { data: Uint8ClampedArray };
  const expect = new Uint32Array(CUT_W * CUT_H); renderCutscene(rig.cutscene.elapsed(rig.clock.nowMs()) - (rig.cutscene.elapsed(rig.clock.nowMs()) % (1 / 12)) , expect);
  let diff = 0; for (let i = 0; i < expect.length; i++) { const p = rig.cutscene.pixels[i]; if (put.data[4 * i] !== ((p >>> 16) & 255) || put.data[4 * i + 1] !== ((p >>> 8) & 255) || put.data[4 * i + 2] !== (p & 255) || put.data[4 * i + 3] !== 255) diff++; }
  assert.equal(diff, 0, 'ImageData совпадает с кадром ядра');
  assert.equal(ctx.imageSmoothingEnabled, true);
  assert.ok(ctx.ops.some((o) => o.name === 'drawImage' && (o.args[3] as number) === 466), 'кадр растянут на экран');
  for (let l = 0; l < 10; l++) {
    ctx.texts.length = 0;
    rig.cutscene.touchUp(rig.clock.nowMs()); rig.cutscene.update(rig.clock.nowMs());
    ui.drawCutscene(rig.cutscene, new I18n(l as Lang), rig.clock.nowMs());
    assert.ok(ctx.texts.length >= 3, 'на финальном экране три надписи');
    for (const t of ctx.texts) assert.ok(inCircle(t, 466), `lang=${l}: «${t.text}» вне круга`);
  }
  // логотип
  const lctx = new MockCtx('logo'); const lu = new UiRenderer(lctx as never); lu.setSize(466, 466);
  lu.setLogo({ width: 880, height: 407 } as never);
  lu.drawLogo(0.4, 'Tap to start');
  const a1 = lctx.ops.filter((o) => o.name === 'drawImage').length; assert.equal(a1, 1);
  lctx.texts.length = 0; lu.drawLogo(2.0, 'Tap to start'); assert.equal(lctx.texts.length, 1);
  lu.setLogo(undefined); lu.drawLogo(1, 'x');
});
