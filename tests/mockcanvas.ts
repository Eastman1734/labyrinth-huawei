// Мок CanvasRenderingContext2D / OffscreenCanvas: записывает вызовы и проверяет, что в них нет NaN/Infinity.
// Ширина текста — модель 0.52·кегль·число_символов (настоящие метрики шрифта HarmonyOS в Node недоступны).
export interface TextOp { text: string; x: number; y: number; size: number; bold: boolean; align: string; alpha: number }
export interface Op { name: string; args: unknown[] }

export class MockCtx {
  ops: Op[] = [];
  texts: TextOp[] = [];
  fillStyle: unknown = '#000'; strokeStyle: unknown = '#000'; lineWidth = 1; lineCap = 'butt'; font = '10px sans-serif';
  textAlign = 'start'; textBaseline = 'alphabetic'; globalAlpha = 1; imageSmoothingEnabled = true;
  styleLog: { op: string; style: unknown }[] = [];
  constructor(public label = 'ctx') {}

  private rec(name: string, args: unknown[]): void {
    for (const a of args) if (typeof a === 'number' && !Number.isFinite(a)) throw new Error(`${this.label}.${name}: нечисловой аргумент ${a} (${JSON.stringify(args)})`);
    this.ops.push({ name, args });
  }
  count(name: string): number { return this.ops.filter((o) => o.name === name).length; }
  fontSize(): number { const m = /([\d.]+)px/.exec(this.font); return m ? parseFloat(m[1]) : 10; }

  clearRect(...a: number[]): void { this.rec('clearRect', a); }
  fillRect(...a: number[]): void { this.rec('fillRect', a); this.styleLog.push({ op: 'fillRect', style: this.fillStyle }); }
  beginPath(): void { this.rec('beginPath', []); }
  moveTo(...a: number[]): void { this.rec('moveTo', a); }
  lineTo(...a: number[]): void { this.rec('lineTo', a); }
  arc(...a: unknown[]): void { this.rec('arc', a); }
  rect(...a: number[]): void { this.rec('rect', a); }
  closePath(): void { this.rec('closePath', []); }
  clip(): void { this.rec('clip', []); }
  save(): void { this.rec('save', []); }
  restore(): void { this.rec('restore', []); }
  fill(): void { this.rec('fill', []); this.styleLog.push({ op: 'fill', style: this.fillStyle }); }
  stroke(): void { this.rec('stroke', []); this.styleLog.push({ op: 'stroke', style: this.strokeStyle }); }
  drawImage(...a: unknown[]): void { this.rec('drawImage', a); }
  putImageData(...a: unknown[]): void { this.rec('putImageData', a); }
  createImageData(w: number, h: number): { data: Uint8ClampedArray; width: number; height: number } { this.rec('createImageData', [w, h]); return { data: new Uint8ClampedArray(w * h * 4), width: w, height: h }; }
  createRadialGradient(...a: number[]): { addColorStop(o: number, c: string): void; stops: [number, string][] } {
    this.rec('createRadialGradient', a);
    const stops: [number, string][] = [];
    return { stops, addColorStop(o: number, c: string): void { stops.push([o, c]); } };
  }
  measureText(t: string): { width: number } { return { width: 0.52 * this.fontSize() * [...t].length }; }
  fillText(text: string, x: number, y: number): void {
    this.rec('fillText', [text, x, y]);
    this.texts.push({ text, x, y, size: this.fontSize(), bold: this.font.startsWith('bold'), align: this.textAlign, alpha: this.globalAlpha });
  }
  transferToImageBitmap(): { width: number; height: number; from: MockCtx } { return { width: this.cw, height: this.ch, from: this }; }
  cw = 0; ch = 0;
}

export const offscreens: MockOff[] = [];
export class MockOff {
  ctx: MockCtx;
  constructor(public width: number, public height: number, public unit?: number) {
    this.ctx = new MockCtx('offscreen#' + offscreens.length); this.ctx.cw = width; this.ctx.ch = height; offscreens.push(this);
  }
  getContext(): MockCtx { return this.ctx; }
  transferToImageBitmap(): { width: number; height: number; from: MockCtx } { return this.ctx.transferToImageBitmap(); }
}

export function installGlobals(): void {
  const g = globalThis as unknown as Record<string, unknown>;
  g.OffscreenCanvas = MockOff;
  g.RenderingContextSettings = class { constructor(public aa: boolean) {} };
  g.ImageBitmap = class { constructor(public data: unknown, public unit?: number) {} width = 880; height = 407; };
}
