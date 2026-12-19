import { ActivityGate } from '../core/ActivityGate';
import { clamp, hypot, toDegrees, STANDARD_GRAVITY } from '../core/MathUtil';
import { Maze } from '../core/Maze';
import { MazeGenerator } from '../core/MazeGenerator';
import { BallWorld, PhysicsConfig } from '../core/Physics';
import { DESIGN_RADIUS, LevelCatalog, LevelDef } from '../core/Levels';
import { I18n, Lang, S } from '../core/I18n';
import { HapticPolicy } from '../core/HapticPolicy';
import { Parallax } from '../core/Parallax';
import { dimColor, lerpColor, wallBaseColor, wallTopColor } from '../core/Palette';
import { StillnessDetector } from '../core/StillnessDetector';
import { TiltInput, TiltMode } from '../core/TiltInput';
import { Prefs } from './Prefs';

export enum Transition {
  NONE = 0,
  FLIP = 1,
  FLIP_IN = 2,
}

export enum GameState {
  IDLE = 0,
  FLIPPING = 1,
  WAIT_ZERO = 2,
  PLAYING = 3,
  WON = 4,
}

export const SLICES: number = 4;
export const WALL_HEIGHT_IN_RINGS: number = 0.55;
const ZERO_TIMEOUT_NS: number = 3000000000;

/** Что показать в итоге прохождения: подпись над временем и признак рекорда (подсвечивается). */
export class WinResult {
  readonly record: boolean;
  readonly caption: string;

  constructor(record: boolean, caption: string) {
    this.record = record;
    this.caption = caption;
  }
}

/** Датчики (реализация — platform/SensorHub.ets; отсчёты идут в GameSession.onAccelerometer/onGravity/onGyroscope). */
export interface SensorControl {
  readonly hasAccelerometer: boolean;
  readonly hasGravity: boolean;
  readonly hasGyroscope: boolean;
  /** true — профиль «эко»; возвращает true, если значение изменилось. Применяется при следующем start. */
  setEco(eco: boolean): boolean;
  start(): void;
  stop(): void;
  enterIdle(): void;
  exitIdle(): void;
}

/** Приёмник отсчётов датчиков. Метки времени — наносекунды с запуска системы (timestamp из SensorServiceKit). */
export interface SensorSink {
  onAccelerometer(x: number, y: number, z: number, tNs: number): void;
  onGravity(x: number, y: number, z: number, tNs: number): void;
  onGyroscope(x: number, y: number, z: number, tNs: number): void;
}

/** Всё, что игровая сессия берёт у окружения. */
export interface GameHost {
  /** Монотонное время, нс. */
  nowNs(): number;
  /** Вызывается при прохождении: уровень и время (мс). undefined — подпись по умолчанию. */
  onWin(def: LevelDef, ms: number): WinResult | undefined;
  onTapPause(): void;
  /** Короткий импульс при ударе о стенку; amplitude 1…255 (шкала HapticPolicy). */
  pulse(amplitude: number): void;
  winHaptic(): void;
  longPressHaptic(): void;
  /** Запустить цикл кадров (идемпотентно). */
  requestFrame(): void;
  cancelFrames(): void;
}

/** Текст баннера поверх игры. */
export class Banner {
  text: string = '';
  caption: string | undefined = undefined;
  highlight: boolean = false;
  untilNs: number = 0;
}

/**
 * Игровая сессия: модель лабиринта + физика + ввод + состояния (порт GameView без рисования).
 * Слои сцены рисует SceneRenderer по данным отсюда. Состояния: IDLE → FLIPPING («монета») → WAIT_ZERO (автонуль) →
 * PLAYING → WON. Цикл кадров запускает хост (DisplaySync); frame() возвращает false, когда кадры можно остановить (простой).
 */
export class GameSession implements SensorSink {
  readonly host: GameHost;
  readonly sensors: SensorControl;
  readonly tilt: TiltInput = new TiltInput(TiltMode.LIVE);
  readonly gate: ActivityGate = new ActivityGate();
  readonly parallax: Parallax = new Parallax();
  readonly stillness: StillnessDetector = new StillnessDetector();
  readonly policy: HapticPolicy = new HapticPolicy();
  i18n: I18n = new I18n(Lang.EN);

  level: LevelDef = LevelCatalog.byIndex(0);
  maze: Maze | undefined = undefined;
  world: BallWorld | undefined = undefined;
  cfg: PhysicsConfig = new PhysicsConfig(6.0, 2.0 * DESIGN_RADIUS / 0.09);
  ballR: number = 6.0;
  wallH: number = 14.0;
  wallTop: number = 0xFFBCD3E3;
  wallBase: number = 0xFF2B3C4B;
  parallaxGain: number = 1.8;
  wallBrightness: number = 1.0;
  activeSlices: number = SLICES;
  debug: boolean = false;
  /** Поворот дисплея 0…3 (90° × n), задаёт хост. */
  displayRotation: number = 0;

  state: GameState = GameState.IDLE;
  levelTimeS: number = 0.0;
  moved: boolean = false;

  /** Растут при смене уровня / параметров слоёв: рендерер перестраивает текстуры. */
  levelVersion: number = 0;
  layersVersion: number = 0;
  /** Растёт при изменении баннера/диагностики: хост перерисовывает верхний слой. */
  hudVersion: number = 0;
  readonly banner: Banner = new Banner();

  // «монета»: параметры текущего кадра переворота
  flipping: boolean = false;
  flipRotationY: number = 0;   // градусы
  flipScale: number = 1;
  flipShiftY: number = 0;      // доля высоты экрана (вверх отрицательна, как translationY)

  private autoZero: boolean = true;
  private vibroOn: boolean = true;
  private idleGateOn: boolean = true;
  private running: boolean = false;
  private framePosted: boolean = false;
  private lastFrameNs: number = 0;
  private stateSinceNs: number = 0;
  private viewSide: number = 0;
  private pendingLevel: LevelDef | undefined = undefined;
  private pendingTransition: Transition = Transition.NONE;

  private flipActive: boolean = false;
  private flipFull: boolean = true;
  private flipSwapped: boolean = false;
  private flipDef: LevelDef | undefined = undefined;
  private flipStartNs: number = 0;
  private flipDurNs: number = 0;

  private hudDrawnVersion: number = -1;
  private hudDrawnVisible: boolean = false;

  constructor(host: GameHost, sensors: SensorControl) {
    this.host = host;
    this.sensors = sensors;
  }

  /** Перечитать настройки из Prefs (вызывается при изменении в меню). */
  applySettings(prefs: Prefs): void {
    this.cfg = this.cfg.withFeel(prefs.gravity, prefs.wallFriction, prefs.restitution, prefs.rolling);
    const w = this.world;
    if (w !== undefined) {
      w.config = this.cfg;
    }
    this.parallaxGain = prefs.parallax;
    this.autoZero = prefs.autoZero;
    this.vibroOn = prefs.vibro;
    this.debug = prefs.debug;
    this.idleGateOn = prefs.idleGate;
    const ecoChanged = this.sensors.setEco(prefs.sensorEco);
    if (ecoChanged && this.running) {
      this.sensors.stop();
      this.sensors.start();
    }
    const bright = prefs.wallBrightness;
    const slices = clamp(prefs.layers, 2, SLICES);
    if (bright !== this.wallBrightness || slices !== this.activeSlices) {
      this.wallBrightness = bright;
      this.activeSlices = slices;
      this.layersVersion++;
    }
    this.gate.reset();
    this.policy.thresholdPxS = prefs.vibroThreshold;
    this.policy.strength = prefs.vibroStrength;
    this.tilt.mode = (prefs.calm && this.sensors.hasGravity) ? TiltMode.CALM : TiltMode.LIVE;
    this.hudVersion++;
    this.ensureFrames();
  }

  start(): void {
    if (this.running) {
      return;
    }
    this.running = true;
    this.lastFrameNs = 0;
    this.gate.reset();
    this.sensors.start();
    this.ensureFrames();
  }

  stop(): void {
    this.running = false;
    this.sensors.stop();
    this.framePosted = false;
    this.host.cancelFrames();
  }

  get isRunning(): boolean {
    return this.running;
  }

  /** Запросить следующий кадр, если цикл не идёт (не дублируя запросы). */
  ensureFrames(): void {
    if (!this.running) {
      return;
    }
    this.sensors.exitIdle(); // вернуть все датчики (если были в простое)
    if (this.framePosted) {
      return;
    }
    this.framePosted = true;
    this.lastFrameNs = 0;
    this.host.requestFrame();
  }

  // ---- датчики: отсчёты уходят в TiltInput как есть --------------------------------------------------

  onAccelerometer(x: number, y: number, z: number, tNs: number): void {
    this.tilt.onAccelerometer(x, y, z, tNs);
    this.onSensorSample();
  }

  onGravity(x: number, y: number, z: number, tNs: number): void {
    this.tilt.onGravity(x, y, z, tNs);
    this.onSensorSample();
  }

  onGyroscope(x: number, y: number, z: number, tNs: number): void {
    this.tilt.onGyroscope(x, y, z, tNs);
    this.onSensorSample();
  }

  /** В простое кадры остановлены, а акселерометр идёт — отсюда цикл кадров просыпается. */
  private onSensorSample(): void {
    if (this.gate.idle && this.gate.shouldWake(this.tilt.omegaZ, this.tilt.accGx, this.tilt.accGy)) {
      this.ensureFrames();
    }
  }

  /** Размер квадрата сцены, px. До первого вызова showLevel откладывается. */
  setViewSide(side: number): void {
    this.viewSide = side;
    const p = this.pendingLevel;
    if (p !== undefined) {
      const tr = this.pendingTransition;
      this.pendingLevel = undefined;
      this.showLevel(p, tr);
    }
  }

  // ---- уровни ------------------------------------------------------------------------------------------

  showLevel(def: LevelDef, transition: Transition): void {
    if (this.viewSide === 0) {
      this.pendingLevel = def;
      this.pendingTransition = transition;
      return;
    }
    this.gate.reset();
    this.ensureFrames();
    this.cancelFlip();
    if (transition === Transition.NONE) {
      this.loadLevel(def);
      this.beginLevel();
    } else {
      this.startFlip(def, transition === Transition.FLIP);
    }
  }

  /** Заново тот же уровень (из паузы). */
  restart(): void {
    this.showLevel(this.level, Transition.NONE);
  }

  private loadLevel(def: LevelDef): void {
    this.level = def;
    const spec = def.spec();
    const m = MazeGenerator.generate(spec);
    this.maze = m;
    this.ballR = spec.ballRadiusPx;
    this.wallH = WALL_HEIGHT_IN_RINGS * spec.ringWidthPx;
    this.wallTop = wallTopColor(def.difficulty);
    this.wallBase = wallBaseColor(def.difficulty);
    this.cfg = this.cfg.withMaze(this.ballR, 2.0 * m.outerEdgeRadius / 0.09);
    this.world = new BallWorld(m, this.cfg);
    this.levelVersion++;
  }

  /** После загрузки: ждём, пока часы замрут (автонуль), либо сразу играем. */
  private beginLevel(): void {
    this.levelTimeS = 0.0;
    this.moved = false;
    this.stillness.reset();
    this.policy.reset();
    this.stateSinceNs = this.host.nowNs();
    this.state = this.autoZero ? GameState.WAIT_ZERO : GameState.PLAYING;
    this.flash(this.i18n.t(S.LEVEL_BANNER, [this.level.label]), 1300);
  }

  // ---- «монета» --------------------------------------------------------------------------------------

  private startFlip(def: LevelDef, full: boolean): void {
    this.state = GameState.FLIPPING;
    this.flipActive = true;
    this.flipping = true;
    this.flipFull = full;
    this.flipSwapped = false;
    this.flipDef = def;
    this.flipStartNs = this.host.nowNs();
    this.flipDurNs = (full ? 780 : 420) * 1000000;
    this.updateFlip(this.flipStartNs);
  }

  /** Отмена текущего переворота: как ValueAnimator.cancel() — сначала onAnimationEnd оригинала. */
  private cancelFlip(): void {
    if (!this.flipActive) {
      return;
    }
    this.endFlip();
  }

  private endFlip(): void {
    this.flipActive = false;
    this.flipping = false;
    this.flipRotationY = 0;
    this.flipScale = 1;
    this.flipShiftY = 0;
    const def = this.flipDef;
    if (this.state === GameState.FLIPPING && def !== undefined) {
      if (!this.flipSwapped) {
        this.loadLevel(def);
      }
      this.beginLevel();
    }
  }

  /** AccelerateDecelerateInterpolator: (cos((t+1)π)/2) + 0.5. */
  private static ease(t: number): number {
    return (Math.cos((t + 1) * Math.PI) / 2) + 0.5;
  }

  private updateFlip(nowNs: number): void {
    const def = this.flipDef;
    if (!this.flipActive || def === undefined) {
      return;
    }
    const raw = clamp((nowNs - this.flipStartNs) / this.flipDurNs, 0, 1);
    const p = GameSession.ease(raw);
    const lift = Math.sin(Math.PI * p);
    if (this.flipFull) {
      if (p < 0.5) {
        this.flipRotationY = 180 * p;
      } else {
        if (!this.flipSwapped) {
          this.flipSwapped = true;
          this.loadLevel(def); // на ребре (невидим) подменяем лабиринт
        }
        this.flipRotationY = 180 * p - 180;
      }
      this.flipScale = 1 + 0.10 * lift; // подброс: монета вверх и крупнее, потом обратно
      this.flipShiftY = -0.05 * lift;
    } else {
      if (!this.flipSwapped) {
        this.flipSwapped = true;
        this.loadLevel(def);
      }
      this.flipRotationY = -90 * (1 - p);
      this.flipScale = 1 + 0.06 * lift;
      this.flipShiftY = 0;
    }
    if (raw >= 1) {
      this.endFlip();
    }
  }

  // ---- кадр ----------------------------------------------------------------------------------------------

  /**
   * Один кадр (порт doFrame). frameTimeNs — монотонная метка кадра. true — запросить следующий кадр;
   * false — в покое кадры не нужны (разбудит слушатель датчиков).
   */
  frame(frameTimeNs: number): boolean {
    this.framePosted = false;
    if (!this.running) {
      return false;
    }
    const dt = this.lastFrameNs === 0 ? 1.0 / 60 : clamp((frameTimeNs - this.lastFrameNs) * 1e-9, 1e-3, 0.05);
    this.lastFrameNs = frameTimeNs;

    this.tilt.setDisplayRotation(this.displayRotation);
    this.parallax.update(dt, this.tilt.viewGx, this.tilt.viewGy);
    const now = this.host.nowNs();
    this.updateFlip(now);
    this.stepGame(dt, now);

    // Остановка кадров в покое: ничего не меняется — перерисовывать нечего. Диагностика отключает остановку.
    if (this.idleGateOn && !this.debug && (this.state === GameState.PLAYING || this.state === GameState.WON)) {
      const w = this.world;
      const speed = w !== undefined ? hypot(w.vx, w.vy) : 0.0;
      if (this.gate.onFrame(dt, speed, this.parallax.isSettled(this.tilt.viewGx, this.tilt.viewGy), this.tilt.omegaZ,
        this.tilt.gx, this.tilt.gy, this.tilt.accGx, this.tilt.accGy)) {
        this.sensors.enterIdle(); // в простое — один акселерометр
        return false;
      }
    } else {
      this.gate.reset();
    }
    this.framePosted = true;
    return true;
  }

  private stepGame(dt: number, nowNs: number): void {
    const w = this.world;
    if (w === undefined) {
      return;
    }
    if (this.state === GameState.WAIT_ZERO) {
      // шарик стоит, пока игрок устраивает руку; когда часы замерли — этот наклон становится нейтральным
      const still = this.stillness.update(dt, this.tilt.viewGx, this.tilt.viewGy);
      if (still && this.tilt.calibrateZero()) {
        this.flash(this.i18n.t(S.ZERO_SET), 800);
        this.state = GameState.PLAYING;
      } else if (nowNs - this.stateSinceNs > ZERO_TIMEOUT_NS) {
        this.state = GameState.PLAYING;
      } else if (!this.hasBanner()) {
        this.flash(this.i18n.t(S.HOLD_STILL), 700);
      }
    } else if (this.state === GameState.PLAYING) {
      w.step(dt, this.tilt.gx, this.tilt.gy, this.tilt.omegaZ, this.tilt.alphaZ);
      if (!this.moved && hypot(w.vx, w.vy) > 5.0) {
        this.moved = true;
      }
      if (this.moved) {
        this.levelTimeS += dt;
      }
      if (this.vibroOn) {
        const amp = this.policy.onImpact(Math.trunc(nowNs / 1000000), w.lastImpactSpeed);
        if (amp > 0) {
          this.host.pulse(amp);
        }
      }
      if (w.reachedGoal) {
        this.state = GameState.WON;
        const ms = Math.max(Math.trunc(this.levelTimeS * 1000), 1);
        const res = this.host.onWin(this.level, ms);
        const r = res !== undefined ? res : new WinResult(false, this.i18n.t(S.DONE));
        if (this.vibroOn) {
          this.host.winHaptic();
        }
        this.showBanner(this.i18n.time(ms), 2000, r.caption, r.record);
      }
    }
  }

  // ---- жесты ------------------------------------------------------------------------------------------

  onTap(): void {
    if (this.state === GameState.PLAYING || this.state === GameState.WAIT_ZERO) {
      this.host.onTapPause();
    }
  }

  onLongPress(): void {
    if (this.state !== GameState.PLAYING && this.state !== GameState.WAIT_ZERO) {
      return;
    }
    this.host.longPressHaptic();
    this.flash(this.tilt.calibrateZero() ? this.i18n.t(S.ZERO_SET) : this.i18n.t(S.TOO_STEEP), 1000);
    this.gate.reset();
    this.ensureFrames();
  }

  // ---- баннеры и диагностика ----------------------------------------------------------------------------

  flash(msg: string, ms: number = 1500): void {
    this.showBanner(msg, ms, undefined, false);
  }

  showBanner(msg: string, ms: number, caption: string | undefined, highlight: boolean): void {
    this.banner.text = msg;
    this.banner.caption = caption;
    this.banner.highlight = highlight;
    this.banner.untilNs = this.host.nowNs() + ms * 1000000;
    this.hudVersion++;
  }

  hasBanner(): boolean {
    return this.host.nowNs() < this.banner.untilNs;
  }

  /** Нужно ли перерисовать верхний слой (баннер появился/исчез/изменился либо включена диагностика). */
  consumeHudDirty(): boolean {
    const visible = this.hasBanner();
    const dirty = this.hudVersion !== this.hudDrawnVersion || visible !== this.hudDrawnVisible || this.debug;
    this.hudDrawnVersion = this.hudVersion;
    this.hudDrawnVisible = visible;
    return dirty;
  }

  /** Две строки диагностики (порт drawDebug). */
  debugLines(): string[] {
    const td = toDegrees(Math.asin(clamp(hypot(this.tilt.gx, this.tilt.gy) / STANDARD_GRAVITY, 0.0, 1.0)));
    const sensors = (this.sensors.hasAccelerometer ? 'A' : '-') + (this.sensors.hasGravity ? 'G' : '-') + (this.sensors.hasGyroscope ? 'Y' : '-');
    const mode = this.tilt.mode === TiltMode.LIVE ? 'LIVE' : 'CALM';
    const l1 = mode + ' rot=' + this.displayRotation + ' [' + sensors + '] ' + this.level.label;
    const l2 = 'gx ' + signed2(this.tilt.gx) + ' gy ' + signed2(this.tilt.gy) + '  ' + td.toFixed(1) + '°';
    return [l1, l2];
  }

  /** Цвет среза стен k (0…activeSlices−1): от основания к верху, затемнённый яркостью. */
  sliceColor(k: number): number {
    return dimColor(lerpColor(this.wallBase, this.wallTop, (k + 1.0) / this.activeSlices), this.wallBrightness);
  }
}

function signed2(v: number): string {
  return (v < 0 ? '-' : '+') + Math.abs(v).toFixed(2);
}
