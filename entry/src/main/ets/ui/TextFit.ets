import { Fit, fitText } from '../core/RoundText';

/** Шрифт Canvas: «[bold ]<размер>px sans-serif» — системный шрифт HarmonyOS (HarmonyOS Sans с запасными гарнитурами для CJK). */
export function fontOf(bold: boolean, sizePx: number): string {
  return (bold ? 'bold ' : '') + sizePx.toFixed(1) + 'px sans-serif';
}

/**
 * Подбор кегля под хорду круглого экрана и измерение (порт Fit.measure): единственный способ рисовать текст в приложении.
 * Ширину даёт ctx.measureText на каждом пробном кегле; правило — в ядре (RoundText.fitText), там же его тесты.
 * После вызова ctx.font установлен на подобранный кегль.
 */
export function measureFit(ctx: CanvasRenderingContext2D, bold: boolean, text: string, baseline: number, cy: number,
  radius: number, maxSize: number, minSize: number, margin: number, extra: number = 0.0): Fit {
  const f = fitText(radius, baseline - cy, maxSize, minSize, margin, extra, (s: number): number => {
    ctx.font = fontOf(bold, s);
    return ctx.measureText(text).width;
  });
  ctx.font = fontOf(bold, f.size);
  return new Fit(f.size, f.fits, ctx.measureText(text).width, f.allowed);
}

/** Рисует text по центру cx; строка, не помещающаяся даже минимальным кеглем, не рисуется (её всё равно не видно). */
export function drawFitted(ctx: CanvasRenderingContext2D, bold: boolean, text: string, cx: number, baseline: number, cy: number,
  radius: number, maxSize: number, minSize: number, margin: number, extra: number = 0.0): Fit {
  const r = measureFit(ctx, bold, text, baseline, cy, radius, maxSize, minSize, margin, extra);
  if (r.fits) {
    ctx.textAlign = 'center';
    ctx.textBaseline = 'alphabetic';
    ctx.fillText(text, cx, baseline);
  }
  return r;
}
