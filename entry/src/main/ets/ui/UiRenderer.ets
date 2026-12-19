import { LengthMetricsUnit } from '@kit.ArkUI';
import { MenuLayout, LineRole, halfChord, RowKind } from '../core/RoundText';
import { CUT_DURATION_S, CUT_H, CUT_W } from '../core/Cutscene';
import { cssColor, colorRed, colorGreen, colorBlue } from '../core/Palette';
import { I18n, S } from '../core/I18n';
import { GameSession } from '../app/GameSession';
import { CutsceneModel } from '../app/CutsceneModel';
import { MenuModel } from '../app/MenuModel';
import { drawFitted, fontOf, measureFit } from './TextFit';

const GOLD: string = '#FFD54F';
const WHITE: string = '#FFFFFF';

/**
 * Верхний слой: заставка, меню, баннеры и диагностика поверх игры, финальный мультик (порт ListMenuView.onDraw,
 * HudView.onDraw, CutsceneView.onDraw, LogoView.onDraw). Всё рисуется на одном Canvas; перерисовка — только по изменению.
 * Текст — только через measureFit/drawFitted (правило хорды круглого экрана из ядра).
 */
export class UiRenderer {
  private readonly ctx: CanvasRenderingContext2D;
  w: number = 0;
  h: number = 0;
  private logo: ImageBitmap | undefined = undefined;
  private cutBitmap: ImageBitmap | undefined = undefined;
  private cutCanvas: OffscreenCanvas | undefined = undefined;
  private cutData: ImageData | undefined = undefined;
  private cutFrameKey: number = -1;

  constructor(ctx: CanvasRenderingContext2D) {
    this.ctx = ctx;
  }

  setSize(wPx: number, hPx: number): void {
    this.w = wPx;
    this.h = hPx;
  }

  /** Логотип (растр 880×407): загружается хостом один раз и освобождается после заставки. */
  setLogo(bmp: ImageBitmap | undefined): void {
    this.logo = bmp;
  }

  get unit(): number {
    return Math.min(this.w, this.h) / 480;
  }

  clear(): void {
    this.ctx.clearRect(0, 0, this.w, this.h);
  }

  fillBlack(): void {
    this.ctx.fillStyle = '#000000';
    this.ctx.fillRect(0, 0, this.w, this.h);
  }

  // ---- заставка ----------------------------------------------------------------------------------------------
  drawLogo(elapsedS: number, hint: string): void {
    const c = this.ctx;
    this.fillBlack();
    const bmp = this.logo;
    if (bmp === undefined) {
      return;
    }
    const u = Math.min(this.w, this.h);
    const lw = u * 0.92;
    const lh = lw * bmp.height / bmp.width;
    c.globalAlpha = Math.max(0, Math.min(1, elapsedS / 0.8));
    c.drawImage(bmp, (this.w - lw) / 2, (this.h - lh) / 2 - u * 0.02, lw, lh);
    c.globalAlpha = 1;
    if (elapsedS > 1.4) {
      c.globalAlpha = Math.max(0, Math.min(1, (110 + 90 * Math.sin((elapsedS - 1.4) * 3.2)) / 255));
      c.fillStyle = WHITE;
      drawFitted(c, false, hint, this.w / 2, this.h * 0.82, this.h / 2, u / 2, u * 0.045, u * 0.030, MenuLayout.EDGE_MARGIN * u / 480);
      c.globalAlpha = 1;
    }
  }

  // ---- меню ------------------------------------------------------------------------------------------------------
  drawMenu(m: MenuModel): void {
    const c = this.ctx;
    const u = m.unit;
    const cx = this.w / 2;
    const cy = this.h / 2;
    const r = m.radius;
    c.clearRect(0, 0, this.w, this.h);
    c.fillStyle = m.dimmed ? 'rgba(0,0,0,0.902)' : '#000000'; // 0xE6000000 поверх паузы, иначе чёрный
    c.fillRect(0, 0, this.w, this.h);

    c.fillStyle = GOLD;
    drawFitted(c, true, m.title, cx, this.h * MenuLayout.TITLE_BASELINE_FRAC, cy, r, MenuLayout.TITLE_MAX * u, MenuLayout.TITLE_MIN * u, m.margin);
    const lineY = this.h * (MenuLayout.TITLE_BASELINE_FRAC + 0.03);
    const lineHalf = Math.min(120 * u, halfChord(r - m.margin, lineY - cy));
    c.fillStyle = 'rgba(255,255,255,0.133)'; // 0x22FFFFFF
    c.fillRect(cx - lineHalf, lineY, lineHalf * 2, 2 * u);

    c.save();
    c.beginPath();
    c.rect(0, m.listTop, this.w, m.listBottom - m.listTop);
    c.clip();
    let y = m.listTop - m.scrollY;
    for (const it of m.items) {
      const rh = m.rowH(it);
      if (y + rh >= m.listTop && y <= m.listBottom) {
        this.drawItem(m, it.kind, it.label, it.sub, it.hasAccent, it.accent, it.hasSubLine, y + rh / 2, cx, cy, r, u);
      }
      y += rh;
    }
    c.restore();
    c.globalAlpha = 1;
    this.drawScrollArc(m, cx, cy, r, u);
  }

  private drawItem(m: MenuModel, kind: RowKind, label: string, sub: (() => string) | undefined, hasAccent: boolean, accent: number,
    hasSub: boolean, mid: number, cx: number, cy: number, r: number, u: number): void {
    const c = this.ctx;
    const subText = hasSub && sub !== undefined ? sub() : '';
    for (const line of MenuLayout.lines(kind, hasSub)) {
      const baseline = mid + line.baselineOffset * u;
      const maxS = line.maxSize * u;
      const minS = line.minSize * u;
      const fade = m.fadeFor(baseline, maxS); // у кромок строки плавно гаснут, а не обрезаются посреди букв
      if (fade < 0.04) {
        continue;
      }
      switch (line.role) {
        case LineRole.HEADER:
          c.globalAlpha = 0.6 * fade;
          c.fillStyle = WHITE;
          drawFitted(c, false, label.toUpperCase(), cx, baseline, cy, r, maxS, minS, m.margin);
          break;
        case LineRole.ROW_LABEL: {
          const extra = hasAccent ? MenuLayout.DOT_EXTRA * u : 0.0;
          c.globalAlpha = fade;
          c.fillStyle = WHITE;
          const res = drawFitted(c, false, label, cx, baseline, cy, r, maxS, minS, m.margin, extra);
          if (hasAccent && res.fits) {
            c.fillStyle = cssColor(accent);
            c.beginPath();
            c.arc(cx - res.width / 2 - 24 * u, baseline - 0.33 * res.size, 11 * u, 0, 2 * Math.PI);
            c.fill();
          }
          break;
        }
        case LineRole.ROW_SUB:
          c.globalAlpha = 0.6 * fade;
          c.fillStyle = WHITE;
          drawFitted(c, false, subText, cx, baseline, cy, r, maxS, minS, m.margin);
          break;
        case LineRole.STEP_LABEL:
          c.globalAlpha = 0.6 * fade;
          c.fillStyle = WHITE;
          drawFitted(c, false, label, cx, baseline, cy, r, maxS, minS, m.margin);
          break;
        default: {
          const value = sub !== undefined ? sub() : '';
          c.globalAlpha = fade;
          c.fillStyle = GOLD;
          drawFitted(c, false, value, cx, baseline, cy, r, maxS, minS, m.margin, 150 * u);
          // под значением остаётся место для стрелок «‹ ›» по краям хорды
          const arrowDx = m.arrowDx(halfChord(r - m.margin, baseline - cy));
          c.fillStyle = WHITE;
          c.font = fontOf(false, 54 * u);
          c.textAlign = 'center';
          c.textBaseline = 'alphabetic';
          c.fillText('‹', cx - arrowDx, baseline);
          c.fillText('›', cx + arrowDx, baseline);
          break;
        }
      }
    }
    c.globalAlpha = 1;
  }

  /** Индикатор прокрутки — дуга вдоль правой кромки (на круглом экране прямая полоска вылезла бы за край). */
  private drawScrollArc(m: MenuModel, cx: number, cy: number, r: number, u: number): void {
    const thumb = m.scrollThumb();
    if (thumb === null) {
      return;
    }
    const c = this.ctx;
    const ar = r - 7 * u;
    c.lineWidth = 4 * u;
    c.lineCap = 'round';
    c.strokeStyle = 'rgba(255,255,255,0.133)';
    c.beginPath();
    c.arc(cx, cy, ar, -32 * Math.PI / 180, 32 * Math.PI / 180);
    c.stroke();
    c.strokeStyle = 'rgba(255,255,255,0.6)';
    c.beginPath();
    c.arc(cx, cy, ar, thumb[0] * Math.PI / 180, (thumb[0] + thumb[1]) * Math.PI / 180);
    c.stroke();
  }

  // ---- баннеры и диагностика поверх игры ------------------------------------------------------------------------
  drawHud(s: GameSession): void {
    const c = this.ctx;
    c.clearRect(0, 0, this.w, this.h);
    const u = this.unit;
    const cx = this.w / 2;
    const cy = this.h / 2;
    const r = Math.min(this.w, this.h) / 2;
    const m = MenuLayout.EDGE_MARGIN * u;
    if (s.debug) {
      this.drawDebug(s, cx, cy, r, u, m);
    }
    if (!s.hasBanner()) {
      return;
    }
    const b = s.banner;
    const cap = b.caption;
    if (cap === undefined) {
      const base = cy + 128 * u;
      const f = measureFit(c, false, b.text, base, cy, r, 36 * u, 18 * u, m, 48 * u);
      if (!f.fits) {
        return;
      }
      this.pill(cx - f.width / 2 - 20 * u, base - 0.80 * f.size - 10 * u, cx + f.width / 2 + 20 * u, base + 0.24 * f.size + 10 * u, 14 * u, 'rgba(0,0,0,0.753)');
      c.fillStyle = WHITE;
      c.textAlign = 'center';
      c.fillText(b.text, cx, base);
    } else {
      // две строки: мелкая подпись и крупное время; обе подбираются по хорде в своей точке
      const baseCap = cy + 92 * u;
      const baseMain = cy + 150 * u;
      const fc = measureFit(c, false, cap, baseCap, cy, r, 28 * u, 16 * u, m, 48 * u);
      const fcFont = c.font;
      const fm = measureFit(c, false, b.text, baseMain, cy, r, 54 * u, 24 * u, m, 48 * u);
      const fmFont = c.font;
      if (!fc.fits || !fm.fits) {
        return;
      }
      const w = Math.max(fc.width, fm.width);
      this.pill(cx - w / 2 - 20 * u, baseCap - 0.80 * fc.size - 10 * u, cx + w / 2 + 20 * u, baseMain + 0.24 * fm.size + 10 * u, 16 * u, 'rgba(0,0,0,0.753)');
      c.textAlign = 'center';
      c.textBaseline = 'alphabetic';
      c.font = fcFont;
      c.fillStyle = b.highlight ? '#FFD54F' : 'rgba(255,255,255,0.8)';
      c.fillText(cap, cx, baseCap);
      c.font = fmFont;
      c.fillStyle = WHITE;
      c.fillText(b.text, cx, baseMain);
    }
  }

  private drawDebug(s: GameSession, cx: number, cy: number, r: number, u: number, m: number): void {
    const c = this.ctx;
    const lines = s.debugLines();
    const b1 = cy - 34 * u;
    const b2 = cy + 4 * u;
    const f1 = measureFit(c, false, lines[0], b1, cy, r, 26 * u, 14 * u, m, 40 * u);
    const f2 = measureFit(c, false, lines[1], b2, cy, r, 26 * u, 14 * u, m, 40 * u);
    const w = Math.max(f1.width, f2.width);
    this.pill(cx - w / 2 - 16 * u, b1 - 0.80 * f1.size - 8 * u, cx + w / 2 + 16 * u, b2 + 0.24 * f2.size + 8 * u, 12 * u, 'rgba(0,0,0,0.753)');
    c.fillStyle = WHITE;
    drawFitted(c, false, lines[0], cx, b1, cy, r, 26 * u, 14 * u, m, 40 * u);
    drawFitted(c, false, lines[1], cx, b2, cy, r, 26 * u, 14 * u, m, 40 * u);
  }

  /**
   * Скруглённая плашка. Путь строится вручную (дуги + отрезки): метод CanvasRenderingContext2D.roundRect появился только
   * в API 20, а проект целится в API 12 (HarmonyOS 5.0).
   */
  private pill(l: number, t: number, rt: number, b: number, radius: number, color: string): void {
    const c = this.ctx;
    const r = Math.max(0, Math.min(radius, (rt - l) / 2, (b - t) / 2));
    c.fillStyle = color;
    c.beginPath();
    c.moveTo(l + r, t);
    c.lineTo(rt - r, t);
    c.arc(rt - r, t + r, r, -Math.PI / 2, 0);
    c.lineTo(rt, b - r);
    c.arc(rt - r, b - r, r, 0, Math.PI / 2);
    c.lineTo(l + r, b);
    c.arc(l + r, b - r, r, Math.PI / 2, Math.PI);
    c.lineTo(l, t + r);
    c.arc(l + r, t + r, r, Math.PI, 1.5 * Math.PI);
    c.closePath();
    c.fill();
  }

  // ---- финальный мультик -----------------------------------------------------------------------------------------
  drawCutscene(model: CutsceneModel, i18n: I18n, nowMs: number): void {
    const c = this.ctx;
    this.fillBlack();
    this.uploadCutFrame(model);
    const side = Math.min(this.w, this.h);
    const bmp = this.cutBitmap;
    if (bmp !== undefined) {
      c.imageSmoothingEnabled = false; // крупные чёткие пиксели
      c.drawImage(bmp, (this.w - side) / 2, (this.h - side) / 2, side, side);
      c.imageSmoothingEnabled = true;
    }
    const u = side / 480;
    const cx = this.w / 2;
    const cy = this.h / 2;
    const r = side / 2;
    const m = MenuLayout.EDGE_MARGIN * u;
    const t = model.elapsed(nowMs);
    if (t >= 15.6 && t < CUT_DURATION_S) { // подпись перед финалом
      this.pillText(i18n.t(S.END_TITLE), cx, cy - 118 * u, cy, r, 38 * u, 20 * u, m, true, WHITE);
    } else if (t >= CUT_DURATION_S) {       // финальный экран
      this.pillText(i18n.t(S.END_THE_END), cx, cy - 138 * u, cy, r, 64 * u, 30 * u, m, true, WHITE);
      this.pillText(i18n.t(S.END_TRY_SUPER), cx, cy - 78 * u, cy, r, 32 * u, 18 * u, m, false, GOLD);
      c.fillStyle = 'rgba(255,255,255,0.8)';
      drawFitted(c, false, i18n.t(S.END_TAP), cx, cy + 176 * u, cy, r, 24 * u, 14 * u, m);
    }
  }

  private pillText(s: string, cx: number, base: number, cy: number, r: number, maxS: number, minS: number, m: number, bold: boolean, color: string): void {
    const c = this.ctx;
    const u = r / 240;
    const f = measureFit(c, bold, s, base, cy, r, maxS, minS, m, 40 * u);
    if (!f.fits) {
      return;
    }
    this.pill(cx - f.width / 2 - 16 * u, base - 0.80 * f.size - 8 * u, cx + f.width / 2 + 16 * u, base + 0.24 * f.size + 8 * u, 14 * u, 'rgba(0,0,0,0.69)');
    c.fillStyle = color;
    c.textAlign = 'center';
    c.textBaseline = 'alphabetic';
    c.fillText(s, cx, base);
  }

  /** Пиксели кадра ядра (ARGB uint32) → RGBA ImageData → ImageBitmap 96×96 (перестраивается только при смене кадра). */
  private uploadCutFrame(model: CutsceneModel): void {
    if (this.cutCanvas === undefined) {
      this.cutCanvas = new OffscreenCanvas(CUT_W, CUT_H, LengthMetricsUnit.PX);
    }
    const oc = this.cutCanvas;
    const key = model.frameKey;
    if (key === this.cutFrameKey && this.cutBitmap !== undefined) {
      return;
    }
    this.cutFrameKey = key;
    const g = oc.getContext('2d', new RenderingContextSettings(false));
    if (this.cutData === undefined) {
      this.cutData = g.createImageData(CUT_W, CUT_H);
    }
    const d = this.cutData.data;
    const px = model.pixels;
    for (let i = 0; i < px.length; i++) {
      const p = px[i];
      d[4 * i] = colorRed(p);
      d[4 * i + 1] = colorGreen(p);
      d[4 * i + 2] = colorBlue(p);
      d[4 * i + 3] = 255;
    }
    g.putImageData(this.cutData, 0, 0);
    this.cutBitmap = oc.transferToImageBitmap();
  }
}
