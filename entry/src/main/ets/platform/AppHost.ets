import { bundleManager, common } from '@kit.AbilityKit';
import { displaySync } from '@kit.ArkGraphics2D';
import { LengthMetricsUnit, window } from '@kit.ArkUI';
import { systemDateTime } from '@kit.BasicServicesKit';
import { i18n } from '@kit.LocalizationKit';
import { image } from '@kit.ImageKit';
import { AppController, AppServices, Screen } from '../app/AppController';
import { CutsceneModel } from '../app/CutsceneModel';
import { GameHost, GameSession, SensorSink, WinResult } from '../app/GameSession';
import { MenuModel } from '../app/MenuModel';
import { Prefs } from '../app/Prefs';
import { MENU_SONG, VICTORY_SONG, renderSong } from '../core/ChiptuneSynth';
import { LevelDef } from '../core/Levels';
import { SceneRenderer } from '../ui/SceneRenderer';
import { UiRenderer } from '../ui/UiRenderer';
import { Haptics } from './Haptics';
import { PrefsStorage } from './PrefsStorage';
import { SensorHub } from './SensorHub';
import { ThemePlayer, parseWav } from './ThemePlayer';

const LONG_PRESS_MS: number = 500;

/** Касание, приведённое к физическим пикселям Canvas. */
export enum TouchPhase {
  DOWN = 0,
  MOVE = 1,
  UP = 2,
  CANCEL = 3,
}

/** Пробрасывает отсчёты датчиков в сессию (сессия создаётся после SensorHub: ей нужен SensorControl). */
class SinkProxy implements SensorSink {
  target: SensorSink | undefined = undefined;

  onAccelerometer(x: number, y: number, z: number, tNs: number): void {
    const t = this.target;
    if (t !== undefined) {
      t.onAccelerometer(x, y, z, tNs);
    }
  }

  onGravity(x: number, y: number, z: number, tNs: number): void {
    const t = this.target;
    if (t !== undefined) {
      t.onGravity(x, y, z, tNs);
    }
  }

  onGyroscope(x: number, y: number, z: number, tNs: number): void {
    const t = this.target;
    if (t !== undefined) {
      t.onGyroscope(x, y, z, tNs);
    }
  }
}

/**
 * Склейка приложения с платформой HarmonyOS. Владеет игровой сессией, контроллером экранов, датчиками, вибро, звуком,
 * хранилищем и рендерерами; гоняет цикл кадров через DisplaySync (@kit.ArkGraphics2D). Цикл идёт, только пока есть что
 * менять (заставка, мультик, игра в движении); в простое останавливается, а акселерометр будит его (ActivityGate в ядре).
 * Всё выполняется в главном потоке UI.
 */
export class AppHost implements GameHost, AppServices {
  /** Окно ставит EntryAbility до загрузки страницы: нужно для «не гасить экран». */
  static mainWindow: window.Window | undefined = undefined;
  static current: AppHost | undefined = undefined;

  readonly context: common.UIAbilityContext;
  readonly storage: PrefsStorage;
  readonly prefs: Prefs;
  readonly haptics: Haptics = new Haptics();
  readonly menu: MenuModel = new MenuModel();
  readonly cutscene: CutsceneModel = new CutsceneModel();
  readonly session: GameSession;
  readonly controller: AppController;
  private readonly sinkProxy: SinkProxy = new SinkProxy();
  private scene: SceneRenderer | undefined = undefined;
  private ui: UiRenderer | undefined = undefined;
  private sync: displaySync.DisplaySync | undefined = undefined;
  private looping: boolean = false;
  private timers: Map<string, number> = new Map<string, number>();
  private sizeKnown: boolean = false;
  private started: boolean = false;
  private pxPerVp: number = 3;
  /** Растёт при каждом запросе перерисовать верхний слой. */
  private uiDirty: boolean = true;
  private lastUiVersion: number = -1;
  private sceneShown: boolean = false;
  private logoLoaded: boolean = false;

  // касания в игре
  private pressTimer: number = -1;
  private pressX: number = 0;
  private pressY: number = 0;
  private pressActive: boolean = false;
  private longFired: boolean = false;

  /** Вызывается, когда меняются параметры «монеты»: Index применяет их к компоненту Canvas (rotate/scale/translate). */
  onFlip: ((rotYDeg: number, scale: number, shiftYFrac: number) => void) | undefined = undefined;
  private flipWasActive: boolean = false;

  readonly sensors: SensorHub;
  private readonly music: ThemePlayer;
  private readonly victory: ThemePlayer;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
    this.storage = new PrefsStorage(context);
    this.prefs = new Prefs(this.storage);
    this.sensors = new SensorHub(this.sinkProxy);
    this.session = new GameSession(this, this.sensors);
    this.sinkProxy.target = this.session;
    this.music = new ThemePlayer((): Int16Array => this.loadTheme('menu_theme.wav', true), 30500);
    this.victory = new ThemePlayer((): Int16Array => this.loadTheme('victory_theme.wav', false), 20500);
    this.controller = new AppController(this, this.prefs, this.session, this.menu, this.cutscene, this.music, this.victory);
    this.menu.onInvalidate = (): void => {
      this.uiDirty = true;
      this.ensureLoop();
    };
    AppHost.current = this;
  }

  // ---- подключение холстов ------------------------------------------------------------------------------------------
  attach(sceneCtx: CanvasRenderingContext2D, uiCtx: CanvasRenderingContext2D): void {
    this.scene = new SceneRenderer(sceneCtx, this.session);
    this.ui = new UiRenderer(uiCtx);
    this.logoLoaded = false;
  }

  /** Размер холста в физических пикселях; pxPerVp нужен для порога перетаскивания. */
  onSize(wPx: number, hPx: number, pxPerVp: number): void {
    if (wPx <= 0 || hPx <= 0) {
      return;
    }
    this.pxPerVp = pxPerVp;
    const sc = this.scene;
    const ui = this.ui;
    if (sc === undefined || ui === undefined) {
      return;
    }
    sc.setSize(wPx, hPx);
    ui.setSize(wPx, hPx);
    this.menu.slop = 8 * pxPerVp;
    this.menu.setSize(wPx, hPx);
    this.session.setViewSide(Math.min(wPx, hPx));
    this.sizeKnown = true;
    if (!this.started) {
      this.started = true;
      this.loadLogo();
      // музыка — первое действие при запуске: звук идёт вместе с заставкой
      if (this.prefs.music) {
        this.music.start();
      }
      this.controller.begin();
      this.controller.onResume(); // первый показ: ability уже на переднем плане (onForeground пришёл до создания хоста)
    }
    this.uiDirty = true;
    this.ensureLoop();
  }

  // ---- жизненный цикл ---------------------------------------------------------------------------------------------
  onForeground(): void {
    this.controller.onResume();
    this.refreshDisplayRotation();
    this.uiDirty = true;
    this.ensureLoop();
  }

  onBackground(): void {
    this.controller.onPause();
    this.storage.flushNow();
    this.stopLoop();
  }

  /** Системный жест «назад». true — обработано приложением; false — система закроет приложение. */
  onBackPress(): boolean {
    const handled = this.controller.onBack();
    this.uiDirty = true;
    this.ensureLoop();
    return handled;
  }

  private refreshDisplayRotation(): void {
    // у часов экран не поворачивается; значение оставлено для диагностики и для устройств с поворотом
    this.session.displayRotation = 0;
  }

  // ---- цикл кадров -------------------------------------------------------------------------------------------------------
  requestFrame(): void {
    this.ensureLoop();
  }

  cancelFrames(): void {
    // игра остановлена; цикл сам остановится, если больше нечего рисовать
  }

  private ensureLoop(): void {
    if (this.looping || !this.sizeKnown) {
      return;
    }
    if (this.sync === undefined) {
      const s = displaySync.create();
      s.setExpectedFrameRateRange({ expectedFrameRateRange: { min: 30, max: 60, expected: 60 } });
      s.on('frame', (info: displaySync.IntervalInfo): void => {
        this.onFrame(info.timestamp);
      });
      this.sync = s;
    }
    this.looping = true;
    this.sync.start();
  }

  private stopLoop(): void {
    this.looping = false;
    const s = this.sync;
    if (s !== undefined) {
      s.stop();
    }
  }

  private onFrame(timestampNs: number): void {
    const app = this.controller;
    const ui = this.ui;
    const scene = this.scene;
    if (ui === undefined || scene === undefined) {
      return;
    }
    let keep = false;
    const nowMs = this.nowMs();

    if (app.logoVisible) {
      ui.drawLogo((nowMs - app.logoStartMs) / 1000.0, app.logoHint);
      keep = true;
      this.uiDirty = false;
    } else if (this.logoLoaded) {
      ui.setLogo(undefined); // растр логотипа после заставки больше не нужен
      this.logoLoaded = false;
    }

    if (app.cutsceneVisible && this.cutscene.running) {
      if (this.cutscene.update(nowMs) || this.uiDirty) {
        ui.drawCutscene(this.cutscene, app.i18n, nowMs);
        this.uiDirty = false;
      }
      keep = true;
    }

    if (app.gameVisible) {
      if (!this.sceneShown) {
        this.sceneShown = true;
      }
      if (this.session.isRunning) {
        const cont = this.session.frame(timestampNs);
        scene.render();
        this.applyFlip();
        if (cont) {
          keep = true;
        }
      } else if (!this.sceneRenderedWhilePaused) {
        scene.render();
        this.sceneRenderedWhilePaused = true;
      }
    } else if (this.sceneShown) {
      this.sceneShown = false;
      scene.clearAll();
    }
    if (this.session.isRunning) {
      this.sceneRenderedWhilePaused = false;
    }

    if (app.uiVersion !== this.lastUiVersion) {
      this.lastUiVersion = app.uiVersion;
      this.uiDirty = true;
    }
    if (app.gameVisible && !app.menuVisible && this.session.consumeHudDirty()) {
      this.uiDirty = true;
    }
    if (this.uiDirty && !app.logoVisible && !(app.cutsceneVisible && this.cutscene.running)) {
      this.drawUi(ui, nowMs);
      this.uiDirty = false;
    }
    // баннер исчезает по таймеру, даже если кадры остановлены: перерисуем сами
    this.scheduleBannerExpiry();

    if (!keep && !this.uiDirty) {
      this.stopLoop();
    }
  }

  private sceneRenderedWhilePaused: boolean = false;

  private drawUi(ui: UiRenderer, nowMs: number): void {
    const app = this.controller;
    if (app.menuVisible) {
      ui.drawMenu(this.menu);
    } else if (app.gameVisible) {
      ui.drawHud(this.session);
    } else if (app.cutsceneVisible) {
      ui.drawCutscene(this.cutscene, app.i18n, nowMs);
    } else {
      ui.clear();
    }
  }

  private bannerTimer: number = -1;

  private scheduleBannerExpiry(): void {
    if (this.bannerTimer >= 0 || !this.session.hasBanner()) {
      return;
    }
    const left = Math.max(40, (this.session.banner.untilNs - this.nowNs()) / 1000000 + 40);
    this.bannerTimer = setTimeout((): void => {
      this.bannerTimer = -1;
      this.session.hudVersion++;
      this.uiDirty = true;
      this.ensureLoop();
    }, left);
  }

  private applyFlip(): void {
    const s = this.session;
    const cb = this.onFlip;
    if (cb === undefined) {
      return;
    }
    if (s.flipping) {
      cb(s.flipRotationY, s.flipScale, s.flipShiftY);
      this.flipWasActive = true;
    } else if (this.flipWasActive) {
      this.flipWasActive = false;
      cb(0, 1, 0);
    }
  }

  // ---- касания ----------------------------------------------------------------------------------------------------------------
  onTouch(phase: TouchPhase, xPx: number, yPx: number): void {
    const app = this.controller;
    if (app.screen === Screen.LOGO) {
      if (phase === TouchPhase.UP) {
        app.tapLogo();
        this.uiDirty = true;
        this.ensureLoop();
      }
      return;
    }
    if (app.menuVisible) {
      if (phase === TouchPhase.DOWN) {
        this.menu.touchDown(xPx, yPx);
      } else if (phase === TouchPhase.MOVE) {
        this.menu.touchMove(xPx, yPx);
      } else if (phase === TouchPhase.UP) {
        this.menu.touchUp(xPx, yPx);
        this.uiDirty = true;
        this.ensureLoop();
      }
      return;
    }
    if (app.cutsceneVisible) {
      if (phase === TouchPhase.UP) {
        this.cutscene.touchUp(this.nowMs());
        this.uiDirty = true;
        this.ensureLoop();
      }
      return;
    }
    if (app.screen === Screen.GAME) {
      this.gameTouch(phase, xPx, yPx);
    }
  }

  /** Жесты игры: короткое касание — пауза; долгое (0.5 с) — «принять наклон за нейтральный». */
  private gameTouch(phase: TouchPhase, x: number, y: number): void {
    if (phase === TouchPhase.DOWN) {
      this.pressActive = true;
      this.longFired = false;
      this.pressX = x;
      this.pressY = y;
      this.clearPressTimer();
      this.pressTimer = setTimeout((): void => {
        this.pressTimer = -1;
        if (this.pressActive) {
          this.longFired = true;
          this.session.onLongPress();
          this.ensureLoop();
        }
      }, LONG_PRESS_MS);
    } else if (phase === TouchPhase.MOVE) {
      if (this.pressActive && Math.abs(x - this.pressX) + Math.abs(y - this.pressY) > 8 * this.pxPerVp) {
        this.pressActive = false;
        this.clearPressTimer();
      }
    } else if (phase === TouchPhase.UP) {
      const wasTap = this.pressActive && !this.longFired;
      this.pressActive = false;
      this.clearPressTimer();
      if (wasTap) {
        this.session.onTap();
        this.uiDirty = true;
        this.ensureLoop();
      }
    } else {
      this.pressActive = false;
      this.clearPressTimer();
    }
  }

  private clearPressTimer(): void {
    if (this.pressTimer >= 0) {
      clearTimeout(this.pressTimer);
      this.pressTimer = -1;
    }
  }

  // ---- GameHost ---------------------------------------------------------------------------------------------------------------
  nowNs(): number {
    return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, true);
  }

  onWin(def: LevelDef, ms: number): WinResult | undefined {
    return this.controller.handleWin(def, ms);
  }

  onTapPause(): void {
    this.controller.onBack();
    this.uiDirty = true;
    this.ensureLoop();
  }

  pulse(amplitude: number): void {
    this.haptics.pulse(amplitude);
  }

  winHaptic(): void {
    this.haptics.confirm();
  }

  longPressHaptic(): void {
    this.haptics.longPress();
  }

  // ---- AppServices ------------------------------------------------------------------------------------------------------------
  nowMs(): number {
    return Math.floor(systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, false));
  }

  systemLanguage(): string {
    try {
      return i18n.System.getSystemLanguage();
    } catch (e) {
      return 'en';
    }
  }

  versionName(): string {
    try {
      const v = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
      return v.length > 0 ? v : '1.0.0';
    } catch (e) {
      return '1.0.0';
    }
  }

  setKeepScreenOn(on: boolean): void {
    const w = AppHost.mainWindow;
    if (w !== undefined) {
      w.setWindowKeepScreenOn(on).catch((): void => {
      });
    }
  }

  quit(): void {
    this.context.terminateSelf().catch((): void => {
    });
  }

  post(key: string, delayMs: number, fn: () => void): void {
    this.cancel(key);
    const id = setTimeout((): void => {
      this.timers.delete(key);
      fn();
      this.uiDirty = true;
      this.ensureLoop();
    }, delayMs);
    this.timers.set(key, id);
  }

  cancel(key: string): void {
    const id = this.timers.get(key);
    if (id !== undefined) {
      clearTimeout(id);
      this.timers.delete(key);
    }
  }

  // ---- ресурсы -----------------------------------------------------------------------------------------------------------------
  private loadTheme(fileName: string, menuTheme: boolean): Int16Array {
    try {
      const bytes = this.context.resourceManager.getRawFileContentSync(fileName);
      return parseWav(bytes);
    } catch (e) {
      // запасной путь, как в оригинале: если готового файла нет — считаем тему кодом (несколько секунд на часах)
      return renderSong(menuTheme ? MENU_SONG : VICTORY_SONG);
    }
  }

  private loadLogo(): void {
    const ui = this.ui;
    if (ui === undefined) {
      return;
    }
    try {
      const bytes = this.context.resourceManager.getRawFileContentSync('logo.png');
      const buf = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      const src = image.createImageSource(buf);
      const pm = src.createPixelMapSync();
      ui.setLogo(new ImageBitmap(pm, LengthMetricsUnit.PX));
      this.logoLoaded = true;
      src.release().catch((): void => {
      });
    } catch (e) {
      ui.setLogo(undefined); // без логотипа заставка остаётся чёрной с подсказкой
    }
  }
}
