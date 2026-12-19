import { common } from '@kit.AbilityKit';
import { LengthMetricsUnit } from '@kit.ArkUI';
import { AppHost, TouchPhase } from '../platform/AppHost';

/**
 * Единственная страница. Два холста друг на друге:
 *   • нижний — игровая сцена (на нём же «монета»: 3D-поворот, масштаб и подъём компонента при смене уровня);
 *   • верхний — заставка, меню, баннеры, финальный мультик, и именно он принимает касания.
 * Вся логика — в AppHost (ets/platform) и прикладном слое (ets/app); здесь только привязка к ArkUI.
 * Холсты работают в физических пикселях (LengthMetricsUnit.PX): геометрия считается на родной сетке экрана 1:1.
 */
@Entry
@Component
struct Index {
  @State flipAngle: number = 0;
  @State flipScale: number = 1;
  @State flipShiftVp: number = 0;
  @State perspectiveVp: number = 0;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private sceneCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private uiCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private host: AppHost | undefined = undefined;
  private readyCount: number = 0;
  private heightVp: number = 0;

  aboutToAppear(): void {
    const h = new AppHost(getContext(this) as common.UIAbilityContext);
    h.onFlip = (rotYDeg: number, scale: number, shiftYFrac: number): void => {
      this.flipAngle = rotYDeg;
      this.flipScale = scale;
      this.flipShiftVp = shiftYFrac * this.heightVp;
    };
    this.host = h;
  }

  private onCanvasReady(): void {
    this.readyCount++;
    if (this.readyCount === 2 && this.host !== undefined) {
      this.host.attach(this.sceneCtx, this.uiCtx);
    }
  }

  onBackPress(): boolean {
    const h = this.host;
    return h !== undefined ? h.onBackPress() : false;
  }

  build() {
    Stack() {
      Canvas(this.sceneCtx)
        .width('100%')
        .height('100%')
        .rotate({ x: 0, y: 1, z: 0, centerX: '50%', centerY: '50%', perspective: this.perspectiveVp, angle: this.flipAngle })
        .scale({ x: this.flipScale, y: this.flipScale, centerX: '50%', centerY: '50%' })
        .translate({ x: 0, y: this.flipShiftVp })
        .onReady(() => {
          this.onCanvasReady();
        })
      Canvas(this.uiCtx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.onCanvasReady();
        })
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const wVp = Number(newValue.width);
          const hVp = Number(newValue.height);
          this.heightVp = hVp;
          this.perspectiveVp = 8 * Math.max(wVp, hVp); // умеренная перспектива при перевороте (как cameraDistance в оригинале)
          const h = this.host;
          if (h !== undefined) {
            h.onSize(vp2px(wVp), vp2px(hVp), vp2px(1));
          }
        })
        .onTouch((event: TouchEvent) => {
          const h = this.host;
          if (h === undefined) {
            return;
          }
          const t = event.changedTouches.length > 0 ? event.changedTouches[0] : event.touches[0];
          let phase = TouchPhase.CANCEL;
          if (event.type === TouchType.Down) {
            phase = TouchPhase.DOWN;
          } else if (event.type === TouchType.Move) {
            phase = TouchPhase.MOVE;
          } else if (event.type === TouchType.Up) {
            phase = TouchPhase.UP;
          }
          h.onTouch(phase, vp2px(t.x), vp2px(t.y));
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
