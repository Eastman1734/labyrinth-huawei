import { LengthMetricsUnit } from '@kit.ArkUI';
import { cssColor } from '../core/Palette';
import { TWO_PI } from '../core/MathUtil';
import { GameSession, SLICES } from '../app/GameSession';

/** Цвета сцены (оригинал: floorPaint / holePaint / holeRing). */
const FLOOR: string = '#0E141A';
const HOLE: string = '#050709';
const HOLE_RING: string = '#A8741C';

/**
 * Рисует игровую сцену (порт GameView: слои + applyTransforms). Идея оригинала сохранена: геометрия лабиринта рисуется
 * ОДИН раз на уровень в текстуры (OffscreenCanvas → ImageBitmap), а в каждом кадре текстуры только раскладываются со
 * сдвигами параллакса (drawImage) — векторная перерисовка стен в кадре не выполняется.
 * Слои: пол с лункой; 2…4 «среза» стен (верхние смещаются сильнее); спрайты шарика и тени. Порядок: пол, тень, шарик, срезы.
 * Все размеры — в физических пикселях; масштаб = min(w, h) / 480 (расчётная сетка оригинала).
 */
export class SceneRenderer {
  private readonly ctx: CanvasRenderingContext2D;
  private readonly session: GameSession;
  private w: number = 0;
  private h: number = 0;
  private scale: number = 1;
  private floor: ImageBitmap | undefined = undefined;
  private slices: ImageBitmap[] = [];
  private ball: ImageBitmap | undefined = undefined;
  private shadow: ImageBitmap | undefined = undefined;
  private ballPx: number = 0;
  private shadowPx: number = 0;
  private builtLevel: number = -1;
  private builtLayers: number = -1;
  private builtSize: number = -1;

  constructor(ctx: CanvasRenderingContext2D, session: GameSession) {
    this.ctx = ctx;
    this.session = session;
  }

  setSize(wPx: number, hPx: number): void {
    this.w = wPx;
    this.h = hPx;
    this.scale = Math.min(wPx, hPx) / 480;
  }

  /** Очистить холст сцены (когда игра скрыта). */
  clearAll(): void {
    this.ctx.clearRect(0, 0, this.w, this.h);
  }

  get side(): number {
    return Math.min(this.w, this.h);
  }

  /** Один кадр. Текстуры перестраиваются только при смене уровня/параметров слоёв/размера. */
  render(): void {
    const ctx = this.ctx;
    ctx.clearRect(0, 0, this.w, this.h);
    const s = this.session;
    const world = s.world;
    const maze = s.maze;
    if (world === undefined || maze === undefined || this.w === 0) {
      return;
    }
    this.ensureTextures();
    const floor = this.floor;
    const ball = this.ball;
    const shadow = this.shadow;
    if (floor === undefined || ball === undefined || shadow === undefined) {
      return;
    }
    const sc = this.scale;
    const cx = this.w / 2;
    const cy = this.h / 2;
    const par = s.parallax;
    const gain = s.parallaxGain;
    ctx.drawImage(floor, 0, 0);
    const hb = s.ballR * sc;
    // тень лежит на полу: без параллакса, свет сверху-слева
    ctx.drawImage(shadow, cx + world.x * sc + 0.35 * hb - this.shadowPx / 2, cy - world.y * sc + 0.45 * hb - this.shadowPx / 2);
    ctx.drawImage(ball, cx + world.x * sc + par.shiftX(hb, gain) - this.ballPx / 2, cy - world.y * sc - par.shiftY(hb, gain) - this.ballPx / 2);
    const n = Math.min(s.activeSlices, this.slices.length);
    for (let k = 0; k < n; k++) {
      const hk = s.wallH * (k + 1) / s.activeSlices * sc;
      ctx.drawImage(this.slices[k], par.shiftX(hk, gain), -par.shiftY(hk, gain));
    }
  }


  private ensureTextures(): void {
    const s = this.session;
    const sizeKey = Math.round(this.w) * 10007 + Math.round(this.h);
    if (this.builtLevel === s.levelVersion && this.builtLayers === s.layersVersion && this.builtSize === sizeKey && this.floor !== undefined) {
      return;
    }
    this.builtLevel = s.levelVersion;
    this.builtLayers = s.layersVersion;
    this.builtSize = sizeKey;
    this.buildFloor();
    this.buildSlices();
    this.buildSprites();
  }

  private makeCanvas(w: number, h: number): OffscreenCanvas {
    return new OffscreenCanvas(Math.max(1, Math.round(w)), Math.max(1, Math.round(h)), LengthMetricsUnit.PX);
  }

  private buildFloor(): void {
    const maze = this.session.maze;
    if (maze === undefined) {
      return;
    }
    const oc = this.makeCanvas(this.w, this.h);
    const g = oc.getContext('2d', new RenderingContextSettings(true));
    const cx = this.w / 2;
    const cy = this.h / 2;
    const sc = this.scale;
    g.fillStyle = FLOOR;
    g.beginPath();
    g.arc(cx, cy, maze.outerEdgeRadius * sc, 0, TWO_PI);
    g.fill();
    g.fillStyle = HOLE;
    g.beginPath();
    g.arc(cx, cy, maze.goalRadius * sc, 0, TWO_PI);
    g.fill();
    g.strokeStyle = HOLE_RING;
    g.lineWidth = 1.5 * sc;
    g.beginPath();
    g.arc(cx, cy, maze.goalRadius * sc, 0, TWO_PI);
    g.stroke();
    this.floor = oc.transferToImageBitmap();
  }

  private buildSlices(): void {
    const maze = this.session.maze;
    if (maze === undefined) {
      return;
    }
    const out: ImageBitmap[] = [];
    const cx = this.w / 2;
    const cy = this.h / 2;
    const sc = this.scale;
    for (let k = 0; k < this.session.activeSlices && k < SLICES; k++) {
      const oc = this.makeCanvas(this.w, this.h);
      const g = oc.getContext('2d', new RenderingContextSettings(true));
      g.strokeStyle = cssColor(this.session.sliceColor(k));
      g.lineWidth = maze.wallThickness * sc;
      g.lineCap = 'round';
      g.beginPath();
      for (const a of maze.arcs) {
        const r = a.radius * sc;
        if (a.isFull) {
          g.moveTo(cx + r, cy);
          g.arc(cx, cy, r, 0, TWO_PI);
        } else {
          // ось y экрана вниз: угол ядра φ → экранный −φ, обход против часовой → counterclockwise
          g.moveTo(cx + a.sx * sc, cy - a.sy * sc);
          g.arc(cx, cy, r, -a.startAngle, -(a.startAngle + a.sweep), true);
        }
      }
      for (const rw of maze.radials) {
        g.moveTo(cx + rw.sx * sc, cy - rw.sy * sc);
        g.lineTo(cx + rw.ex * sc, cy - rw.ey * sc);
      }
      g.stroke();
      out.push(oc.transferToImageBitmap());
    }
    this.slices = out;
  }

  private buildSprites(): void {
    const sc = this.scale;
    const r = this.session.ballR * sc;
    this.ballPx = Math.ceil(2 * r) + 6;
    const bc = this.makeCanvas(this.ballPx, this.ballPx);
    const bg = bc.getContext('2d', new RenderingContextSettings(true));
    const bx = this.ballPx / 2;
    const by = this.ballPx / 2;
    const grad = bg.createRadialGradient(bx - 0.3 * r, by - 0.35 * r, 0, bx - 0.3 * r, by - 0.35 * r, 1.35 * r);
    grad.addColorStop(0, '#FFE2C4');
    grad.addColorStop(0.45, '#FF7A1A');
    grad.addColorStop(1, '#7A3000');
    bg.fillStyle = grad;
    bg.beginPath();
    bg.arc(bx, by, r, 0, TWO_PI);
    bg.fill();
    this.ball = bc.transferToImageBitmap();

    this.shadowPx = Math.ceil(4 * r) + 6;
    const sc2 = this.makeCanvas(this.shadowPx, this.shadowPx);
    const sg = sc2.getContext('2d', new RenderingContextSettings(true));
    const sr = 1.5 * r;
    const sx = this.shadowPx / 2;
    const gs = sg.createRadialGradient(sx, sx, 0, sx, sx, sr);
    gs.addColorStop(0, 'rgba(0,0,0,0.667)');
    gs.addColorStop(0.35, 'rgba(0,0,0,0.667)');
    gs.addColorStop(1, 'rgba(0,0,0,0)');
    sg.fillStyle = gs;
    sg.beginPath();
    sg.arc(sx, sx, sr, 0, TWO_PI);
    sg.fill();
    this.shadow = sc2.transferToImageBitmap();
  }
}
