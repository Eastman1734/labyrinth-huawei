// Тестовое окружение для прикладного слоя: фальшивые часы, таймеры, датчики и «руки», которые играют по датчикам.
import { AppController, AppServices, AudioPlayer } from '../build/node/app/AppController.ts';
import { CutsceneModel } from '../build/node/app/CutsceneModel.ts';
import { GameHost, GameSession, SensorControl, WinResult } from '../build/node/app/GameSession.ts';
import { MenuModel } from '../build/node/app/MenuModel.ts';
import { MemoryStore, Prefs } from '../build/node/app/Prefs.ts';
import { LevelDef } from '../build/node/core/Levels.ts';
import { STANDARD_GRAVITY, hypot } from '../build/node/core/MathUtil.ts';

export class FakeClock {
  ns = 1_000_000_000;
  timers = new Map<string, { at: number; fn: () => void }>();
  nowMs(): number { return this.ns / 1e6 + 1_700_000_000_000; }
  advanceNs(d: number): void {
    this.ns += d;
    const due = [...this.timers.entries()].filter(([, t]) => t.at <= this.nowMs()).sort((a, b) => a[1].at - b[1].at);
    for (const [k, t] of due) { this.timers.delete(k); t.fn(); }
  }
}

export class FakeSensors implements SensorControl {
  hasAccelerometer = true; hasGravity = true; hasGyroscope = true;
  eco = true; started = false; idle = false; starts = 0; idleEnters = 0;
  setEco(e: boolean): boolean { const ch = this.eco !== e; this.eco = e; return ch; }
  start(): void { this.started = true; this.idle = false; this.starts++; }
  stop(): void { this.started = false; this.idle = false; }
  enterIdle(): void { this.idle = true; this.idleEnters++; }
  exitIdle(): void { this.idle = false; }
}

export class FakeAudio implements AudioPlayer {
  playing = false; starts = 0;
  start(): void { if (!this.playing) { this.playing = true; this.starts++; } }
  stop(): void { this.playing = false; }
}

export class Rig {
  clock = new FakeClock();
  store = new MemoryStore();
  prefs = new Prefs(this.store);
  sensors = new FakeSensors();
  music = new FakeAudio();
  victory = new FakeAudio();
  pulses: number[] = [];
  winHaptics = 0; longHaptics = 0; framesRequested = 0; pausesRequested = 0;
  wins: { level: LevelDef; ms: number }[] = [];
  quit = 0; keepOn = false; locale = 'en';
  app!: AppController;
  session: GameSession;
  menu = new MenuModel();
  cutscene = new CutsceneModel();

  constructor(opts: { locale?: string; init?: (p: Prefs) => void } = {}) {
    if (opts.locale) this.locale = opts.locale;
    if (opts.init) opts.init(this.prefs);
    const rig = this;
    const host: GameHost = {
      nowNs: () => rig.clock.ns,
      onWin: (def: LevelDef, ms: number): WinResult | undefined => { rig.wins.push({ level: def, ms }); return rig.app.handleWin(def, ms); },
      onTapPause: () => { rig.pausesRequested++; rig.app.onBack(); },
      pulse: (a: number) => { rig.pulses.push(a); },
      winHaptic: () => { rig.winHaptics++; },
      longPressHaptic: () => { rig.longHaptics++; },
      requestFrame: () => { rig.framesRequested++; },
      cancelFrames: () => { rig.framesRequested = 0; },
    };
    this.session = new GameSession(host, this.sensors);
    const svc: AppServices = {
      nowMs: () => rig.clock.nowMs(),
      systemLanguage: () => rig.locale,
      versionName: () => '1.0.0',
      setKeepScreenOn: (on: boolean) => { rig.keepOn = on; },
      quit: () => { rig.quit++; },
      post: (key: string, ms: number, fn: () => void) => { rig.clock.timers.set(key, { at: rig.clock.nowMs() + ms, fn }); },
      cancel: (key: string) => { rig.clock.timers.delete(key); },
    };
    this.app = new AppController(svc, this.prefs, this.session, this.menu, this.cutscene, this.music, this.victory);
    this.menu.setSize(466, 466);
    this.session.setViewSide(466);
  }

  /** Один кадр 60 Гц: время идёт, кадр отдаётся сессии. Возвращает «нужен ли следующий кадр». */
  frame(): boolean {
    this.clock.advanceNs(16_666_667);
    return this.session.frame(this.clock.ns);
  }

  /** Подать датчики «рука держит часы» с заданным эффективным наклоном (м/с², в осях экрана). Знак — конвенция SensorHub: показание = −g. */
  feedSensors(gx: number, gy: number, nSamples = 1): void {
    for (let i = 0; i < nSamples; i++) {
      const t = this.clock.ns + i * 10_000_000;
      const z = Math.sqrt(Math.max(STANDARD_GRAVITY * STANDARD_GRAVITY - gx * gx - gy * gy, 0));
      this.session.onAccelerometer(-gx, -gy, z, t);
      this.session.onGravity(-gx, -gy, z, t);
      this.session.onGyroscope(0, 0, 0, t);
    }
  }
}

export function speed(rig: Rig): number {
  const w = rig.session.world!;
  return hypot(w.vx, w.vy);
}
