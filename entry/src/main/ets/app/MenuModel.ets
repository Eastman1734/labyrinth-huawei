import { clamp } from '../core/MathUtil';
import { MenuLayout, RowKind, TextLine, TEXT_ASCENT, TEXT_DESCENT } from '../core/RoundText';

/** Элемент списка-меню (порт ListMenuView.Item). Собирается цепочкой: new MenuItem(kind, label).withSub(...).withTap(...). */
export class MenuItem {
  readonly kind: RowKind;
  readonly label: string;
  sub: (() => string) | undefined = undefined;
  hasAccent: boolean = false;
  accent: number = 0;
  tap: (() => void) | undefined = undefined;
  step: ((dir: number) => void) | undefined = undefined;

  constructor(kind: RowKind, label: string) {
    this.kind = kind;
    this.label = label;
  }

  withSub(fn: () => string): MenuItem {
    this.sub = fn;
    return this;
  }

  withAccent(argb: number): MenuItem {
    this.hasAccent = true;
    this.accent = argb;
    return this;
  }

  withTap(fn: () => void): MenuItem {
    this.tap = fn;
    return this;
  }

  withStep(fn: (dir: number) => void): MenuItem {
    this.step = fn;
    return this;
  }

  /** Есть ли вторая строка: только у ROW с подписью (как в оригинале). */
  get hasSubLine(): boolean {
    return this.sub !== undefined && this.kind === RowKind.ROW;
  }
}

/**
 * Универсальный прокручиваемый список для всех экранов-меню (порт логики ListMenuView; рисует MenuRenderer).
 *  • ROW — строка с подписью, необязательной второй строкой и цветной точкой; тап — tap;
 *  • STEPPER — параметр «‹ значение ›»: тап по левой трети — −1, по правой — +1, по центру — tap;
 *  • HEADER — подзаголовок группы.
 * Прокрутка — вертикальное перетаскивание. Тексты второй строки вычисляются при каждой отрисовке.
 */
export class MenuModel {
  title: string = '';
  items: MenuItem[] = [];
  scrollY: number = 0;
  width: number = 0;
  height: number = 0;
  /** Порог отличия касания от перетаскивания, px (Android: scaledTouchSlop ≈ 8 dp). */
  slop: number = 16;
  /** Затемнённая подложка (меню поверх паузы). */
  dimmed: boolean = false;
  onInvalidate: (() => void) | undefined = undefined;

  private startScroll: number = 0;
  private downY: number = 0;
  private dragging: boolean = false;
  private pendingScroll: number = -1;

  setSize(w: number, h: number): void {
    this.width = w;
    this.height = h;
    if (h > 0 && this.pendingScroll >= 0) {
      const idx = this.pendingScroll;
      this.pendingScroll = -1;
      this.scrollToItem(idx);
    }
    this.scrollY = clamp(this.scrollY, 0.0, this.maxScroll());
  }

  /** keepScroll — оставить положение прокрутки (например, при смене языка в настройках). */
  setContent(title: string, items: MenuItem[], scrollToIndex: number = 0, keepScroll: boolean = false): void {
    this.title = title;
    this.items = items;
    if (keepScroll) {
      this.scrollY = clamp(this.scrollY, 0.0, this.maxScroll());
    } else {
      this.scrollY = 0;
      if (this.height > 0) {
        this.scrollToItem(scrollToIndex);
      } else {
        this.pendingScroll = scrollToIndex;
      }
    }
    this.invalidate();
  }

  refresh(): void {
    this.invalidate();
  }

  private invalidate(): void {
    const cb = this.onInvalidate;
    if (cb !== undefined) {
      cb();
    }
  }

  // ---- геометрия (макет — в ядре: MenuLayout) ------------------------------------------------------
  get unit(): number { return Math.min(this.width, this.height) / 480; }
  get radius(): number { return Math.min(this.width, this.height) / 2; }
  get margin(): number { return MenuLayout.EDGE_MARGIN * this.unit; }
  get listTop(): number { return this.height * MenuLayout.LIST_TOP_FRAC; }
  get listBottom(): number { return this.height * MenuLayout.LIST_BOTTOM_FRAC; }

  rowH(i: MenuItem): number {
    return this.unit * MenuLayout.rowHeight(i.kind, i.hasSubLine);
  }

  contentHeight(): number {
    let s = 0;
    for (const it of this.items) {
      s += this.rowH(it);
    }
    return s;
  }

  scrollable(): boolean {
    return this.contentHeight() > (this.listBottom - this.listTop) + 1;
  }

  maxScroll(): number {
    return this.scrollable() ? this.contentHeight() - (this.listBottom - this.listTop) + this.height * 0.06 : 0;
  }

  scrollToItem(index: number): void {
    if (index <= 0 || this.items.length === 0 || this.height === 0) {
      this.scrollY = 0;
      this.invalidate();
      return;
    }
    const last = Math.min(index, this.items.length - 1);
    let y = 0;
    for (let k = 0; k < last; k++) {
      y += this.rowH(this.items[k]);
    }
    this.scrollY = clamp(y - (this.listBottom - this.listTop) / 2 + this.rowH(this.items[last]) / 2, 0.0, this.maxScroll());
    this.invalidate();
  }

  /** Строки текста внутри элемента (из ядра). */
  linesOf(it: MenuItem): TextLine[] {
    return MenuLayout.lines(it.kind, it.hasSubLine);
  }

  /** Прозрачность строки у кромок списка: плавно гаснет вместо жёсткой обрезки (0…1). */
  fadeFor(baseline: number, maxSize: number): number {
    if (!this.scrollable()) {
      return 1;
    }
    const z = MenuLayout.FADE_ZONE * this.unit;
    return Math.min(
      clamp((baseline - TEXT_ASCENT * maxSize - this.listTop) / z, 0, 1),
      clamp((this.listBottom - baseline - TEXT_DESCENT * maxSize) / z, 0, 1));
  }

  /** Положение стрелок «‹ ›» относительно центра по горизонтали для строки STEPPER с базовой линией baseline. */
  arrowDx(halfChordAtBaseline: number): number {
    return clamp(halfChordAtBaseline - 30 * this.unit, 70 * this.unit, 0.30 * this.width);
  }

  /** Индикатор прокрутки: [началоГрад, длинаГрад] дуги вдоль правой кромки, либо null, если прокрутки нет. */
  scrollThumb(): number[] | null {
    const range = this.maxScroll();
    if (range <= 0) {
      return null;
    }
    const visibleFrac = clamp((this.listBottom - this.listTop) / (this.contentHeight() + this.height * 0.06), 0.1, 1);
    const thumb = 64 * visibleFrac;
    return [-32 + (64 - thumb) * (this.scrollY / range), thumb];
  }

  // ---- касания ----------------------------------------------------------------------------------------
  touchDown(x: number, y: number): void {
    this.downY = y;
    this.startScroll = this.scrollY;
    this.dragging = false;
  }

  touchMove(x: number, y: number): void {
    const dy = y - this.downY;
    if (!this.dragging && Math.abs(dy) > this.slop) {
      this.dragging = true;
    }
    if (this.dragging) {
      this.scrollY = clamp(this.startScroll - dy, 0.0, this.maxScroll());
      this.invalidate();
    }
  }

  touchUp(x: number, y: number): void {
    if (!this.dragging) {
      this.tapAt(x, y);
    }
  }

  tapAt(x: number, y: number): void {
    if (y < this.listTop || y > this.listBottom) {
      return;
    }
    let top = this.listTop - this.scrollY;
    for (const it of this.items) {
      const h = this.rowH(it);
      if (y >= top && y < top + h) {
        if (it.kind === RowKind.ROW) {
          const f = it.tap;
          if (f !== undefined) {
            f();
          }
        } else if (it.kind === RowKind.STEPPER) {
          if (x < this.width * 0.36) {
            const s = it.step;
            if (s !== undefined) {
              s(-1);
            }
          } else if (x > this.width * 0.64) {
            const s = it.step;
            if (s !== undefined) {
              s(1);
            }
          } else {
            const f = it.tap;
            if (f !== undefined) {
              f();
            }
          }
        }
        this.invalidate();
        return;
      }
      top += h;
    }
  }
}
