import { CUT_DURATION_S, CUT_H, CUT_W, renderCutscene } from '../core/Cutscene';

const FPS: number = 12.0;

/**
 * Модель финального мультика (порт логики CutsceneView): кадры строит чистая функция ядра renderCutscene (96×96),
 * 12 кадров в секунду; время идёт по часам, поэтому музыка (та же длина — 20 с) и картинка не расходятся.
 * Касание: во время мультика перематывает к финальному экрану, на финальном — вызывает onFinished.
 */
export class CutsceneModel {
  readonly pixels: Uint32Array = new Uint32Array(CUT_W * CUT_H);
  onFinished: (() => void) | undefined = undefined;
  running: boolean = false;
  private startMs: number = 0;
  private skipToEnd: boolean = false;
  private lastIdx: number = -1;
  /** Номер последнего построенного кадра: рендерер перестраивает текстуру, только когда он меняется. */
  frameKey: number = 0;
  private finishedCalled: boolean = false;

  start(nowMs: number): void {
    this.running = true;
    this.skipToEnd = false;
    this.lastIdx = -1;
    this.finishedCalled = false;
    this.startMs = nowMs;
  }

  stop(): void {
    this.running = false;
  }

  elapsed(nowMs: number): number {
    return this.skipToEnd ? CUT_DURATION_S + 0.5 : (nowMs - this.startMs) / 1000.0;
  }

  /** Обновить кадр по времени; true — картинка изменилась (нужна перерисовка). */
  update(nowMs: number): boolean {
    if (!this.running) {
      return false;
    }
    const t = this.elapsed(nowMs);
    const idx = Math.trunc(t * FPS);
    if (idx !== this.lastIdx) {
      this.lastIdx = idx;
      renderCutscene(Math.min(t, CUT_DURATION_S), this.pixels);
      this.frameKey++;
      return true;
    }
    return false;
  }

  /** 0 — без подписи; 1 — подпись перед финалом; 2 — финальный экран. */
  phase(nowMs: number): number {
    const t = this.elapsed(nowMs);
    if (t >= 15.6 && t < CUT_DURATION_S) {
      return 1;
    }
    return t >= CUT_DURATION_S ? 2 : 0;
  }

  touchUp(nowMs: number): void {
    if (this.elapsed(nowMs) >= CUT_DURATION_S) {
      if (!this.finishedCalled) {
        this.finishedCalled = true;
        const f = this.onFinished;
        if (f !== undefined) {
          f();
        }
      }
    } else {
      this.skipToEnd = true;
      this.lastIdx = -1;
    }
  }
}
