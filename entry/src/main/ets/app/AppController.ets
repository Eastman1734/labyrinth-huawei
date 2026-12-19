import { accentColor } from '../core/Palette';
import { AUTHORS, I18n, LANG_CODES, LANG_NATIVE_NAMES, S, langFromCode } from '../core/I18n';
import { LEVEL_COUNT, LEVEL_PER_TIER, LEVEL_TIERS, LevelCatalog, LevelDef, superLevel } from '../core/Levels';
import { Progress } from '../core/Progress';
import { RowKind } from '../core/RoundText';
import { clamp } from '../core/MathUtil';
import { CutsceneModel } from './CutsceneModel';
import { GameSession, Transition, WinResult } from './GameSession';
import { MenuItem, MenuModel } from './MenuModel';
import { Prefs } from './Prefs';

export enum Screen {
  LOGO = 0,
  MAIN = 1,
  LEVELS = 2,
  SETTINGS = 3,
  ABOUT = 4,
  GAME = 5,
  PAUSE = 6,
  ENDING = 7,
}

/** Окружение приложения: время, язык системы, таймеры, «не гасить экран». */
export interface AppServices {
  nowMs(): number;
  /** Код языка системы («ru», «zh», «ko»…). */
  systemLanguage(): string;
  versionName(): string;
  setKeepScreenOn(on: boolean): void;
  quit(): void;
  /** Отложенный вызов с ключом (повторный post с тем же ключом заменяет прежний). */
  post(key: string, delayMs: number, fn: () => void): void;
  cancel(key: string): void;
}

/** Проигрыватель темы (platform/ThemePlayer.ets). start идемпотентен; stop можно вызывать всегда. */
export interface AudioPlayer {
  start(): void;
  stop(): void;
}

const LOGO_MS: number = 3200;
const WIN_PAUSE_MS: number = 2300;
const KEY_AUTO: string = 'autoAdvance';
const KEY_NEXT: string = 'nextLevel';

/**
 * Корень приложения (порт AppRoot): заставка → главное меню → {уровни, «Супер-игра», настройки, о программе, финал}
 * → игра ↔ пауза. 10 языков (по системе или вручную); все тексты строятся из таблицы ядра при каждом показе экрана,
 * поэтому смена языка перерисовывает меню на лету. Все ручки «ощущения» — только в «Настройках».
 */
export class AppController {
  readonly svc: AppServices;
  readonly prefs: Prefs;
  readonly game: GameSession;
  readonly menu: MenuModel;
  readonly cutscene: CutsceneModel;
  readonly music: AudioPlayer;
  readonly victory: AudioPlayer;
  readonly progress: Progress;
  i18n: I18n;

  screen: Screen = Screen.LOGO;
  // что показывать (аналог visibility дочерних View)
  logoVisible: boolean = true;
  menuVisible: boolean = false;
  gameVisible: boolean = false;
  cutsceneVisible: boolean = false;
  logoStartMs: number = 0;
  logoHint: string = '';
  /** Растёт, когда нужно перерисовать верхний слой (смена экрана и т.п.). */
  uiVersion: number = 0;

  private menuParent: Screen = Screen.MAIN;
  private running: boolean = false;
  private resetProgressArmedUntil: number = 0;
  private superRunSeed: number = 0;
  private pendingEnding: boolean = false;

  constructor(svc: AppServices, prefs: Prefs, game: GameSession, menu: MenuModel, cutscene: CutsceneModel,
    music: AudioPlayer, victory: AudioPlayer) {
    this.svc = svc;
    this.prefs = prefs;
    this.game = game;
    this.menu = menu;
    this.cutscene = cutscene;
    this.music = music;
    this.victory = victory;
    this.progress = Progress.parse(prefs.progress);
    this.i18n = this.resolveLang();
    this.applyLanguage();
  }

  private tr(key: S, args: string[] = []): string {
    return this.i18n.t(key, args);
  }

  private touchUi(): void {
    this.uiVersion++;
  }

  // ---- язык ---------------------------------------------------------------------------------------------
  private resolveLang(): I18n {
    return new I18n(this.prefs.lang === 'auto' ? langFromCode(this.svc.systemLanguage()) : langFromCode(this.prefs.lang));
  }

  /** Применить язык из настроек: пересобрать всё, что показывает текст. */
  applyLanguage(): void {
    this.i18n = this.resolveLang();
    this.game.i18n = this.i18n;
    this.logoHint = this.tr(S.TAP_TO_START);
    switch (this.screen) {
      case Screen.MAIN:
        this.show(this.tr(S.APP_NAME), this.mainItems(), 0, false, true);
        break;
      case Screen.LEVELS:
        this.show(this.tr(S.LEVELS), this.levelItems(), 0, this.menuParent === Screen.PAUSE, true);
        break;
      case Screen.SETTINGS:
        this.show(this.tr(S.SETTINGS), this.settingsItems(), 0, this.menuParent === Screen.PAUSE, true);
        break;
      case Screen.ABOUT:
        this.show(this.tr(S.ABOUT), this.aboutItems(), 0, this.menuParent === Screen.PAUSE, true);
        break;
      case Screen.PAUSE:
        this.show(this.tr(S.PAUSE), this.pauseItems(), 0, true, true);
        break;
      default:
        break;
    }
    this.touchUi();
  }

  // ---- жизненный цикл -------------------------------------------------------------------------------------
  begin(): void {
    this.screen = Screen.LOGO;
    this.logoVisible = true;
    this.logoStartMs = this.svc.nowMs();
    this.svc.cancel(KEY_AUTO);
    this.svc.post(KEY_AUTO, LOGO_MS, () => {
      if (this.screen === Screen.LOGO) {
        this.toMain();
      }
    });
    this.touchUi();
  }

  onResume(): void {
    this.running = true;
    if (this.screen === Screen.GAME) {
      this.game.start();
    }
    if (this.screen === Screen.ENDING) {
      this.toMain(); // из фоновой работы мультик не возобновляем
    }
  }

  onPause(): void {
    this.running = false;
    this.game.stop();
    this.cutscene.stop();
    this.music.stop();
    this.victory.stop();
  }

  /** true — обработано; false — выходить из приложения. */
  onBack(): boolean {
    switch (this.screen) {
      case Screen.LOGO:
        this.toMain();
        return true;
      case Screen.MAIN:
        return false;
      case Screen.LEVELS:
      case Screen.SETTINGS:
      case Screen.ABOUT:
        if (this.menuParent === Screen.PAUSE) {
          this.showPause();
        } else {
          this.toMain();
        }
        return true;
      case Screen.GAME:
        this.showPause();
        return true;
      case Screen.PAUSE:
        this.resumeGame();
        return true;
      default:
        this.toMain();
        return true;
    }
  }

  tapLogo(): void {
    if (this.screen === Screen.LOGO) {
      this.toMain();
    }
  }

  // ---- переходы ---------------------------------------------------------------------------------------------
  private toMain(): void {
    this.svc.cancel(KEY_AUTO);
    this.svc.cancel(KEY_NEXT);
    this.screen = Screen.MAIN;
    this.menuParent = Screen.MAIN;
    this.svc.setKeepScreenOn(false);
    this.game.stop();
    this.gameVisible = false;
    this.cutscene.stop();
    this.cutsceneVisible = false;
    this.victory.stop();
    this.logoVisible = false;
    this.show(this.tr(S.APP_NAME), this.mainItems());
  }

  private show(title: string, items: MenuItem[], scrollTo: number = 0, dim: boolean = false, keepScroll: boolean = false): void {
    this.menuVisible = true;
    this.menu.dimmed = dim;
    this.menu.setContent(title, items, scrollTo, keepScroll);
    this.touchUi();
  }

  private startLevel(def: LevelDef, transition: Transition): void {
    this.music.stop();
    this.victory.stop();
    this.svc.cancel(KEY_NEXT);
    this.screen = Screen.GAME;
    this.svc.setKeepScreenOn(true);
    this.menuVisible = false;
    this.cutscene.stop();
    this.cutsceneVisible = false;
    this.gameVisible = true;
    this.game.applySettings(this.prefs);
    this.game.i18n = this.i18n;
    this.game.showLevel(def, transition);
    if (this.running) {
      this.game.start();
    }
    this.touchUi();
  }

  private startSuper(): void {
    this.superRunSeed = this.svc.nowMs() * 1000 + Math.floor(Math.random() * 1000);
    this.startLevel(superLevel(this.superRunSeed, 1), Transition.FLIP_IN);
  }

  private showPause(): void {
    this.svc.cancel(KEY_NEXT);
    this.screen = Screen.PAUSE;
    this.menuParent = Screen.PAUSE;
    this.svc.setKeepScreenOn(false);
    this.game.stop();
    this.show(this.tr(S.PAUSE), this.pauseItems(), 0, true);
  }

  private resumeGame(): void {
    this.screen = Screen.GAME;
    this.svc.setKeepScreenOn(true);
    this.menuVisible = false;
    this.game.applySettings(this.prefs);
    this.game.start();
    this.touchUi();
  }

  private openLevels(): void {
    this.screen = Screen.LEVELS;
    this.show(this.tr(S.LEVELS), this.levelItems(), this.levelScrollIndex(), this.menuParent === Screen.PAUSE);
  }

  private openSettings(): void {
    this.screen = Screen.SETTINGS;
    this.show(this.tr(S.SETTINGS), this.settingsItems(), 0, this.menuParent === Screen.PAUSE);
  }

  private openAbout(): void {
    this.screen = Screen.ABOUT;
    this.show(this.tr(S.ABOUT), this.aboutItems(), 0, this.menuParent === Screen.PAUSE);
  }

  /** Финал: пиксельный мультик с победной музыкой. */
  private startEnding(): void {
    this.svc.cancel(KEY_NEXT);
    this.music.stop();
    this.victory.stop();
    this.game.stop();
    this.gameVisible = false;
    this.menuVisible = false;
    this.screen = Screen.ENDING;
    this.svc.setKeepScreenOn(true);
    this.prefs.endingSeen = true;
    this.cutsceneVisible = true;
    this.cutscene.onFinished = () => {
      this.toMain();
    };
    if (this.prefs.music) {
      this.victory.start();
    }
    this.cutscene.start(this.svc.nowMs());
    this.touchUi();
  }

  /** Вызывается игровой сессией при прохождении уровня. */
  handleWin(def: LevelDef, ms: number): WinResult {
    this.svc.cancel(KEY_NEXT);
    this.svc.post(KEY_NEXT, WIN_PAUSE_MS, () => {
      this.goNext();
    });
    if (def.isSuper) {
      const n = def.superIndex;
      const record = n > this.prefs.superBest;
      if (record) {
        this.prefs.superBest = n;
      }
      return new WinResult(record, this.tr(S.SUPER_STREAK, [String(n)]));
    }
    const record = this.progress.record(def.index, ms);
    this.prefs.progress = this.progress.serialize();
    if (this.progress.completedCount() >= LEVEL_COUNT && !this.prefs.endingSeen) {
      this.pendingEnding = true;
    }
    return new WinResult(record, record ? this.tr(S.NEW_RECORD) : this.tr(S.DONE));
  }

  private goNext(): void {
    if (this.screen !== Screen.GAME) {
      return;
    }
    const cur = this.game.level;
    if (cur.isSuper) {
      this.game.showLevel(superLevel(this.superRunSeed, cur.superIndex + 1), Transition.FLIP);
      return;
    }
    if (this.pendingEnding) {
      this.pendingEnding = false;
      this.startEnding();
      return;
    }
    const next = cur.index + 1;
    if (next < LEVEL_COUNT) {
      this.game.showLevel(LevelCatalog.byIndex(next), Transition.FLIP);
    } else {
      this.toMain();
    }
  }

  // ---- содержимое меню ------------------------------------------------------------------------------------------
  private mainItems(): MenuItem[] {
    const out: MenuItem[] = [];
    out.push(new MenuItem(RowKind.ROW, this.tr(S.PLAY)).withSub((): string => {
      const i = this.progress.nextUnfinished();
      return this.progress.completedCount() === 0 ?
        this.tr(S.PLAY_FROM, [LevelCatalog.byIndex(0).label]) : this.tr(S.PLAY_LEVEL, [LevelCatalog.byIndex(i).label]);
    }).withTap((): void => {
      this.startLevel(LevelCatalog.byIndex(this.progress.nextUnfinished()), Transition.FLIP_IN);
    }));
    out.push(new MenuItem(RowKind.ROW, this.tr(S.LEVELS)).withSub((): string =>
      this.tr(S.LEVELS_DONE, [String(this.progress.completedCount()), String(LEVEL_COUNT)])).withTap((): void => {
      this.menuParent = Screen.MAIN;
      this.openLevels();
    }));
    out.push(new MenuItem(RowKind.ROW, this.tr(S.SUPER_MODE)).withSub((): string =>
      this.prefs.superBest > 0 ? this.tr(S.SUPER_BEST, [String(this.prefs.superBest)]) : this.tr(S.SUPER_SUB)).withTap((): void => {
      this.startSuper();
    }));
    out.push(new MenuItem(RowKind.ROW, this.tr(S.SETTINGS)).withTap((): void => {
      this.menuParent = Screen.MAIN;
      this.openSettings();
    }));
    out.push(new MenuItem(RowKind.ROW, this.tr(S.ABOUT)).withTap((): void => {
      this.menuParent = Screen.MAIN;
      this.openAbout();
    }));
    if (this.progress.completedCount() >= LEVEL_COUNT || this.prefs.endingSeen) {
      out.push(new MenuItem(RowKind.ROW, this.tr(S.WATCH_ENDING)).withTap((): void => {
        this.startEnding();
      }));
    }
    return out;
  }

  private pauseItems(): MenuItem[] {
    const out: MenuItem[] = [];
    out.push(new MenuItem(RowKind.ROW, this.tr(S.RESUME)).withTap((): void => {
      this.resumeGame();
    }));
    out.push(new MenuItem(RowKind.ROW, this.tr(S.RESTART)).withSub((): string => this.tr(S.PLAY_LEVEL, [this.game.level.label])).withTap((): void => {
      this.menuVisible = false;
      this.screen = Screen.GAME;
      this.svc.setKeepScreenOn(true);
      this.game.applySettings(this.prefs);
      this.game.restart();
      this.game.start();
      this.touchUi();
    }));
    if (!this.game.level.isSuper) {
      out.push(new MenuItem(RowKind.ROW, this.tr(S.LEVELS)).withTap((): void => {
        this.openLevels();
      }));
    }
    out.push(new MenuItem(RowKind.ROW, this.tr(S.SETTINGS)).withTap((): void => {
      this.openSettings();
    }));
    out.push(new MenuItem(RowKind.ROW, this.tr(S.TO_MENU)).withTap((): void => {
      this.toMain();
    }));
    return out;
  }

  private levelScrollIndex(): number {
    const target = (this.menuParent === Screen.PAUSE && !this.game.level.isSuper) ? this.game.level.index : this.progress.nextUnfinished();
    return 1 + (Math.trunc(target / LEVEL_PER_TIER) + 1) + target;
  }

  private levelItems(): MenuItem[] {
    const list: MenuItem[] = [];
    list.push(new MenuItem(RowKind.ROW, this.tr(S.BACK)).withTap((): void => {
      this.onBack();
    }));
    for (let tier = 0; tier < LEVEL_TIERS; tier++) {
      list.push(new MenuItem(RowKind.HEADER, this.tr(S.TIER, [String(tier + 1), String(LevelCatalog.ringsForTier(tier))])));
      for (const def of LevelCatalog.levels) {
        if (def.tier !== tier) {
          continue;
        }
        list.push(new MenuItem(RowKind.ROW, def.label).withAccent(accentColor(def.difficulty)).withSub((): string => {
          const best = this.progress.bestMs(def.index);
          return best !== undefined ? this.tr(S.BEST, [this.i18n.time(best)]) : this.tr(S.NOT_DONE);
        }).withTap((): void => {
          this.startLevel(def, Transition.FLIP_IN);
        }));
      }
    }
    return list;
  }

  private aboutItems(): MenuItem[] {
    return [
      new MenuItem(RowKind.ROW, this.tr(S.BACK)).withTap((): void => {
        this.onBack();
      }),
      new MenuItem(RowKind.ROW, this.tr(S.APP_NAME)).withSub((): string => this.tr(S.ABOUT_VERSION, [this.svc.versionName()])),
      new MenuItem(RowKind.HEADER, this.tr(S.ABOUT_AUTHORS)),
      new MenuItem(RowKind.ROW, AUTHORS),
      new MenuItem(RowKind.HEADER, this.tr(S.ABOUT_LICENSE)),
      new MenuItem(RowKind.ROW, this.tr(S.ABOUT_LICENSE_VALUE)),
    ];
  }

  private changed(): void {
    this.game.applySettings(this.prefs);
    this.menu.refresh();
  }

  private numItem(label: string, get: () => number, set: (v: number) => void, min: number, max: number, step: number, decimals: number): MenuItem {
    return new MenuItem(RowKind.STEPPER, label).withSub((): string => get().toFixed(decimals)).withStep((dir: number): void => {
      const steps = Math.round((get() - min) / step) + dir;
      set(clamp(min + steps * step, min, max));
      this.changed();
    });
  }

  private flagItem(label: string, get: () => boolean, set: (v: boolean) => void, on: string, off: string): MenuItem {
    return new MenuItem(RowKind.STEPPER, label).withSub((): string => get() ? on : off).withStep((dir: number): void => {
      set(!get());
      this.changed();
    }).withTap((): void => {
      set(!get());
      this.changed();
    });
  }

  private settingsItems(): MenuItem[] {
    const p = this.prefs;
    const on = this.tr(S.V_ON);
    const off = this.tr(S.V_OFF);
    const langOptions: string[] = ['auto'];
    for (const c of LANG_CODES) {
      langOptions.push(c);
    }
    const language = new MenuItem(RowKind.STEPPER, this.tr(S.S_LANGUAGE)).withSub((): string =>
      p.lang === 'auto' ? this.tr(S.V_AUTO) : LANG_NATIVE_NAMES[langFromCode(p.lang) as number]).withStep((dir: number): void => {
      const i = Math.max(langOptions.indexOf(p.lang), 0);
      p.lang = langOptions[(i + dir + langOptions.length) % langOptions.length];
      this.applyLanguage();
    });

    const items: MenuItem[] = [];
    items.push(new MenuItem(RowKind.ROW, this.tr(S.BACK)).withTap((): void => {
      this.onBack();
    }));
    items.push(language);
    items.push(new MenuItem(RowKind.HEADER, this.tr(S.G_SOUND)));
    items.push(this.flagItem(this.tr(S.S_MUSIC), (): boolean => p.music, (v: boolean): void => {
      p.music = v;
      if (!v) {
        this.music.stop();
        this.victory.stop();
      }
    }, on, off));
    items.push(this.flagItem(this.tr(S.S_VIBRO), (): boolean => p.vibro, (v: boolean): void => {
      p.vibro = v;
    }, on, off));
    items.push(this.numItem(this.tr(S.S_VIBRO_THR), (): number => p.vibroThreshold, (v: number): void => {
      p.vibroThreshold = v;
    }, 200.0, 1500.0, 100.0, 0));
    items.push(this.numItem(this.tr(S.S_VIBRO_STR), (): number => p.vibroStrength, (v: number): void => {
      p.vibroStrength = Math.trunc(v);
    }, 1.0, 5.0, 1.0, 0));
    items.push(new MenuItem(RowKind.HEADER, this.tr(S.G_CONTROL)));
    items.push(this.flagItem(this.tr(S.S_SENSOR), (): boolean => p.calm, (v: boolean): void => {
      p.calm = v;
    }, 'CALM', 'LIVE'));
    items.push(this.flagItem(this.tr(S.S_AUTOZERO), (): boolean => p.autoZero, (v: boolean): void => {
      p.autoZero = v;
    }, on, off));
    items.push(new MenuItem(RowKind.HEADER, this.tr(S.G_PHYSICS)));
    items.push(this.numItem(this.tr(S.S_GRAVITY), (): number => p.gravity, (v: number): void => {
      p.gravity = v;
    }, 0.5, 4.0, 0.1, 1));
    items.push(this.numItem(this.tr(S.S_WALLFRIC), (): number => p.wallFriction, (v: number): void => {
      p.wallFriction = v;
    }, 0.0, 0.30, 0.01, 2));
    items.push(this.numItem(this.tr(S.S_BOUNCE), (): number => p.restitution, (v: number): void => {
      p.restitution = v;
    }, 0.0, 0.80, 0.05, 2));
    items.push(this.numItem(this.tr(S.S_ROLLRES), (): number => p.rolling, (v: number): void => {
      p.rolling = v;
    }, 0.0, 0.030, 0.002, 3));
    items.push(new MenuItem(RowKind.HEADER, this.tr(S.G_GRAPHICS)));
    items.push(this.numItem(this.tr(S.S_PARALLAX), (): number => p.parallax, (v: number): void => {
      p.parallax = v;
    }, 0.0, 4.0, 0.2, 1));
    items.push(new MenuItem(RowKind.HEADER, this.tr(S.G_POWER)));
    items.push(this.flagItem(this.tr(S.S_SENSOR_RATE), (): boolean => p.sensorEco, (v: boolean): void => {
      p.sensorEco = v;
    }, this.tr(S.V_50HZ), this.tr(S.V_100HZ)));
    items.push(this.flagItem(this.tr(S.S_IDLEGATE), (): boolean => p.idleGate, (v: boolean): void => {
      p.idleGate = v;
    }, on, off));
    items.push(this.numItem(this.tr(S.S_LAYERS), (): number => p.layers, (v: number): void => {
      p.layers = Math.trunc(v);
    }, 2.0, 4.0, 1.0, 0));
    items.push(new MenuItem(RowKind.STEPPER, this.tr(S.S_WALLBRIGHT)).withSub((): string => Math.round(p.wallBrightness * 100) + '%').withStep((dir: number): void => {
      const steps = Math.round((p.wallBrightness - 0.4) / 0.1) + dir;
      p.wallBrightness = clamp(0.4 + steps * 0.1, 0.4, 1.0);
      this.changed();
    }));
    items.push(new MenuItem(RowKind.HEADER, this.tr(S.G_OTHER)));
    items.push(this.flagItem(this.tr(S.S_DEBUG), (): boolean => p.debug, (v: boolean): void => {
      p.debug = v;
    }, on, off));
    items.push(new MenuItem(RowKind.ROW, this.tr(S.S_RESET_SETTINGS)).withTap((): void => {
      p.resetSettings();
      this.applyLanguage();
      this.changed();
    }));
    items.push(new MenuItem(RowKind.ROW, this.tr(S.S_RESET_PROGRESS)).withSub((): string =>
      this.svc.nowMs() < this.resetProgressArmedUntil ? this.tr(S.SUB_TAP_AGAIN) : this.tr(S.SUB_BEST_TIMES)).withTap((): void => {
      const now = this.svc.nowMs();
      if (now < this.resetProgressArmedUntil) {
        p.resetProgress();
        this.progress.clear();
        this.resetProgressArmedUntil = 0;
      } else {
        this.resetProgressArmedUntil = now + 4000;
      }
      this.menu.refresh();
    }));
    return items;
  }
}

