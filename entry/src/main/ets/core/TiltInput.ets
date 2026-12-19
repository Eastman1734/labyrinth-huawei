import { STANDARD_GRAVITY, hypot, toRadians } from './MathUtil';

export enum TiltMode {
  /** Акселерометр: шарик реагирует и на наклон, и на рывки руки (как настоящая игрушка). */
  LIVE = 0,
  /** Датчик гравитации (фьюжн с гироскопом): только наклон, без реакции на встряску — спокойнее при ходьбе. */
  CALM = 1,
}

export const TAU_LIVE: number = 0.020;          // с: акселерометр почти без запаздывания
export const TAU_CALM: number = 0.050;
export const TAU_VIEW_GRAVITY: number = 0.060;  // «для зрения» от датчика гравитации
export const TAU_VIEW_ACCEL: number = 0.150;    // «для зрения» от акселерометра
export const TAU_ACC_ONLY: number = 0.030;      // для пробуждения из простоя
export const TAU_ZERO: number = 0.500;          // медленный фильтр для калибровки нуля
export const TAU_GYRO: number = 0.020;
export const TAU_ALPHA: number = 0.080;
export const MAX_GAP_S: number = 0.25;          // пауза больше — считаем поток заново
export const MAX_ALPHA: number = 200.0;         // рад/с²
export const MAX_ZERO: number = STANDARD_GRAVITY * Math.sin(toRadians(40.0));

/**
 * Превращает сырые показания датчиков в вход физики BallWorld.step (порт TiltInput.kt). Чистая логика, без платформы.
 *
 * Конвенция осей (как у Android и, по документации, у SensorServiceKit — см. README «Проверить на часах»):
 * акселерометр И датчик гравитации на столе экраном вверх читают (0, 0, +9.81), то есть вектор «вверх». Поэтому
 * эффективная гравитация в плоскости экрана равна −(x, y) показания: правая сторона вниз ⇒ x датчика < 0 ⇒ gx > 0.
 *
 * Выход (оси экрана: x вправо, y вверх; м/с²): gx, gy после поворота дисплея, фильтра и вычитания нуля;
 * omegaZ, alphaZ — угловая скорость и ускорение вокруг нормали к экрану (против часовой +).
 * Метки времени — наносекунды (как timestamp в SensorServiceKit) в виде number (безопасное целое до 2^53).
 */
export class TiltInput {
  private modeValue: TiltMode;
  gx: number = 0.0;
  gy: number = 0.0;
  omegaZ: number = 0.0;
  alphaZ: number = 0.0;
  /** Наклон для ЗРЕНИЯ (параллакс, подсветка): не зависит от режима игры и почти не реагирует на рывки. */
  viewGx: number = 0.0;
  viewGy: number = 0.0;
  /** Эффективное ускорение в плоскости экрана ТОЛЬКО по акселерометру (для пробуждения из простоя). */
  accGx: number = 0.0;
  accGy: number = 0.0;
  /** Пришёл ли хоть один отсчёт датчика гравитации (без него режим CALM недоступен). */
  gravitySensorSeen: boolean = false;
  /** Текущий нуль наклона в осях экрана (м/с²). */
  zeroX: number = 0.0;
  zeroY: number = 0.0;

  private rotation: number = 0; // 0..3 = ROTATION_0/90/180/270

  private accX: number = 0.0;
  private accY: number = 0.0;
  private grvX: number = 0.0;
  private grvY: number = 0.0;

  private fx: number = 0.0;
  private fy: number = 0.0;
  private sx: number = 0.0;
  private sy: number = 0.0;
  private needInit: boolean = true;

  private vfx: number = 0.0;
  private vfy: number = 0.0;
  private lastViewNs: number = 0;
  private afx: number = 0.0;
  private afy: number = 0.0;
  private lastAccWakeNs: number = 0;

  private lastAccNs: number = 0;
  private lastGrvNs: number = 0;
  private lastGyroNs: number = 0;
  private wFiltered: number = 0.0;
  private wPrev: number = 0.0;
  private alphaFiltered: number = 0.0;
  private gyroInit: boolean = false;

  constructor(mode: TiltMode = TiltMode.LIVE) {
    this.modeValue = mode;
  }

  get mode(): TiltMode {
    return this.modeValue;
  }

  set mode(value: TiltMode) {
    if (this.modeValue !== value) {
      this.modeValue = value;
      this.needInit = true;
    }
  }

  /** Поворот дисплея 0..3 (90° × n). Датчики не поворачиваются вместе с дисплеем — поворачиваем сами. */
  setDisplayRotation(rotation: number): void {
    const r = ((rotation % 4) + 4) % 4;
    if (r !== this.rotation) {
      this.rotation = r;
      this.needInit = true;
    }
  }

  onAccelerometer(x: number, y: number, z: number, tNs: number): void {
    this.accX = -this.screenX(x, y);
    this.accY = -this.screenY(x, y);
    this.feedAccOnly(this.accX, this.accY, tNs);
    if (!this.gravitySensorSeen) {
      this.feedView(this.accX, this.accY, tNs, TAU_VIEW_ACCEL);
    }
    if (this.modeValue === TiltMode.LIVE) {
      const last = this.lastAccNs;
      this.lastAccNs = tNs;
      this.feed(this.accX, this.accY, tNs, last, TAU_LIVE);
    } else {
      this.lastAccNs = tNs;
    }
  }

  onGravity(x: number, y: number, z: number, tNs: number): void {
    this.gravitySensorSeen = true;
    this.grvX = -this.screenX(x, y);
    this.grvY = -this.screenY(x, y);
    this.feedView(this.grvX, this.grvY, tNs, TAU_VIEW_GRAVITY);
    if (this.modeValue === TiltMode.CALM) {
      const last = this.lastGrvNs;
      this.lastGrvNs = tNs;
      this.feed(this.grvX, this.grvY, tNs, last, TAU_CALM);
    } else {
      this.lastGrvNs = tNs;
    }
  }

  /** Гироскоп: z — вращение вокруг нормали к экрану, от поворота дисплея не зависит. */
  onGyroscope(x: number, y: number, z: number, tNs: number): void {
    const dt = (tNs - this.lastGyroNs) * 1e-9;
    const first = !this.gyroInit || this.lastGyroNs === 0 || dt <= 0.0 || dt > MAX_GAP_S;
    this.lastGyroNs = tNs;
    if (first) {
      this.gyroInit = true;
      this.wFiltered = z;
      this.wPrev = z;
      this.alphaFiltered = 0.0;
    } else {
      this.wFiltered += (z - this.wFiltered) * (1.0 - Math.exp(-dt / TAU_GYRO));
      const rawAlpha = (this.wFiltered - this.wPrev) / dt;
      this.alphaFiltered += (rawAlpha - this.alphaFiltered) * (1.0 - Math.exp(-dt / TAU_ALPHA));
      this.wPrev = this.wFiltered;
    }
    this.omegaZ = this.wFiltered;
    this.alphaZ = Math.min(Math.max(this.alphaFiltered, -MAX_ALPHA), MAX_ALPHA);
  }

  /**
   * Принять текущий наклон за нейтральный (рука не бывает горизонтальной).
   * Отказ (false) при наклоне круче ~40°: так калибруют по ошибке, когда часы стоят вертикально.
   */
  calibrateZero(): boolean {
    if (this.needInit) {
      return false;
    }
    if (hypot(this.sx, this.sy) > MAX_ZERO) {
      return false;
    }
    this.zeroX = this.sx;
    this.zeroY = this.sy;
    this.publish();
    return true;
  }

  resetZero(): void {
    this.zeroX = 0.0;
    this.zeroY = 0.0;
    this.publish();
  }

  // ---- внутреннее ------------------------------------------------------------------------

  private feed(ex: number, ey: number, tNs: number, lastNs: number, tau: number): void {
    const dt = (tNs - lastNs) * 1e-9;
    if (this.needInit || lastNs === 0 || dt <= 0.0 || dt > MAX_GAP_S) {
      this.fx = ex;
      this.fy = ey;
      this.sx = ex;
      this.sy = ey;
      this.needInit = false;
    } else {
      const a = 1.0 - Math.exp(-dt / tau);
      this.fx += (ex - this.fx) * a;
      this.fy += (ey - this.fy) * a;
      const b = 1.0 - Math.exp(-dt / TAU_ZERO);
      this.sx += (ex - this.sx) * b;
      this.sy += (ey - this.sy) * b;
    }
    this.publish();
  }

  private publish(): void {
    this.gx = this.fx - this.zeroX;
    this.gy = this.fy - this.zeroY;
    this.viewGx = this.vfx - this.zeroX;
    this.viewGy = this.vfy - this.zeroY;
    this.accGx = this.afx - this.zeroX;
    this.accGy = this.afy - this.zeroY;
  }

  private feedAccOnly(ex: number, ey: number, tNs: number): void {
    const dt = (tNs - this.lastAccWakeNs) * 1e-9;
    const first = this.lastAccWakeNs === 0 || dt <= 0.0 || dt > MAX_GAP_S;
    this.lastAccWakeNs = tNs;
    if (first) {
      this.afx = ex;
      this.afy = ey;
    } else {
      const a = 1.0 - Math.exp(-dt / TAU_ACC_ONLY);
      this.afx += (ex - this.afx) * a;
      this.afy += (ey - this.afy) * a;
    }
    this.accGx = this.afx - this.zeroX;
    this.accGy = this.afy - this.zeroY;
  }

  private feedView(ex: number, ey: number, tNs: number, tau: number): void {
    const dt = (tNs - this.lastViewNs) * 1e-9;
    const first = this.lastViewNs === 0 || dt <= 0.0 || dt > MAX_GAP_S;
    this.lastViewNs = tNs;
    if (first || this.needInit) {
      this.vfx = ex;
      this.vfy = ey;
    } else {
      const a = 1.0 - Math.exp(-dt / tau);
      this.vfx += (ex - this.vfx) * a;
      this.vfy += (ey - this.vfy) * a;
    }
    this.viewGx = this.vfx - this.zeroX;
    this.viewGy = this.vfy - this.zeroY;
  }

  // Поворот вектора из осей устройства в оси экрана (семантика remapCoordinateSystem):
  // ROTATION_90: X' = Y, Y' = −X;  ROTATION_180: X' = −X, Y' = −Y;  ROTATION_270: X' = −Y, Y' = X.
  private screenX(x: number, y: number): number {
    switch (this.rotation) {
      case 1: return y;
      case 2: return -x;
      case 3: return -y;
      default: return x;
    }
  }

  private screenY(x: number, y: number): number {
    switch (this.rotation) {
      case 1: return -x;
      case 2: return -y;
      case 3: return x;
      default: return y;
    }
  }
}
