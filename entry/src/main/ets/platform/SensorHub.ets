import { sensor } from '@kit.SensorServiceKit';
import { SensorControl, SensorSink } from '../app/GameSession';
import { SensorProfile } from '../core/ActivityGate';

/**
 * Знак показаний акселерометра/гравитации. Ядро (TiltInput) ждёт конвенцию Android: на столе экраном вверх датчик
 * читает (0, 0, +9.81), то есть вектор «вверх». Для SensorServiceKit это НЕ подтверждено документацией (см. README,
 * «Проверить на часах»). Если на часах шарик катится ПРОТИВ наклона — поставьте −1: это единственное место, где знак меняется.
 */
export const SENSOR_ACCEL_SIGN: number = 1;

/**
 * Датчики через @kit.SensorServiceKit (sensor.on / sensor.off): акселерометр, датчик гравитации, гироскоп.
 * Профили частоты (в наносекундах; если аппарат не умеет так часто — берётся его минимум, это документировано в SDK):
 *   рабочий   — 10 мс (100 Гц) при eco=false, 20 мс (50 Гц) при eco=true — как в оригинале;
 *   простой   — только акселерометр (на нём «просыпаемся»), гравитация и гироскоп отключаются.
 * Публичный sensor.on не даёт аппаратной пакетной выдачи (maxReportLatency), поэтому «эко» здесь — только меньшая частота.
 */
export class SensorHub implements SensorControl {
  hasAccelerometer: boolean = false;
  hasGravity: boolean = false;
  hasGyroscope: boolean = false;

  private sink: SensorSink;
  private eco: boolean = true;
  private active: boolean = false;
  private idle: boolean = false;
  private accOn: boolean = false;
  private grvOn: boolean = false;
  private gyrOn: boolean = false;

  constructor(sink: SensorSink) {
    this.sink = sink;
    this.probe();
  }

  /** Какие датчики есть: пробная подписка и сразу отписка (неподдерживаемый датчик бросает исключение). */
  private probe(): void {
    this.hasAccelerometer = this.tryOn(sensor.SensorId.ACCELEROMETER);
    this.hasGravity = this.tryOn(sensor.SensorId.GRAVITY);
    this.hasGyroscope = this.tryOn(sensor.SensorId.GYROSCOPE);
  }

  private tryOn(id: sensor.SensorId): boolean {
    try {
      switch (id) {
        case sensor.SensorId.ACCELEROMETER:
          sensor.on(sensor.SensorId.ACCELEROMETER, (d: sensor.AccelerometerResponse): void => {
          }, { interval: 'normal' });
          sensor.off(sensor.SensorId.ACCELEROMETER);
          return true;
        case sensor.SensorId.GRAVITY:
          sensor.on(sensor.SensorId.GRAVITY, (d: sensor.GravityResponse): void => {
          }, { interval: 'normal' });
          sensor.off(sensor.SensorId.GRAVITY);
          return true;
        default:
          sensor.on(sensor.SensorId.GYROSCOPE, (d: sensor.GyroscopeResponse): void => {
          }, { interval: 'normal' });
          sensor.off(sensor.SensorId.GYROSCOPE);
          return true;
      }
    } catch (e) {
      return false;
    }
  }

  setEco(eco: boolean): boolean {
    const changed = this.eco !== eco;
    this.eco = eco;
    return changed;
  }

  private periodNs(): number {
    return (this.eco ? SensorProfile.ECO_PERIOD_US : SensorProfile.FULL_PERIOD_US) * 1000;
  }

  start(): void {
    if (this.active) {
      return;
    }
    this.active = true;
    this.idle = false;
    this.subscribeAcc(this.periodNs());
    this.subscribeAux(this.periodNs());
  }

  stop(): void {
    this.active = false;
    this.idle = false;
    this.unsubscribeAll();
  }

  /** Простой: оставляем акселерометр на редкой частоте, остальные датчики выключаем. */
  enterIdle(): void {
    if (!this.active || this.idle) {
      return;
    }
    this.idle = true;
    this.unsubscribeAux();
    this.unsubscribeAcc();
    this.subscribeAcc(SensorProfile.IDLE_PERIOD_US * 1000);
  }

  exitIdle(): void {
    if (!this.active || !this.idle) {
      return;
    }
    this.idle = false;
    this.unsubscribeAcc();
    this.subscribeAcc(this.periodNs());
    this.subscribeAux(this.periodNs());
  }

  private subscribeAcc(intervalNs: number): void {
    if (!this.hasAccelerometer || this.accOn) {
      return;
    }
    try {
      sensor.on(sensor.SensorId.ACCELEROMETER, (d: sensor.AccelerometerResponse): void => {
        this.sink.onAccelerometer(SENSOR_ACCEL_SIGN * d.x, SENSOR_ACCEL_SIGN * d.y, SENSOR_ACCEL_SIGN * d.z, d.timestamp);
      }, { interval: intervalNs });
      this.accOn = true;
    } catch (e) {
      this.hasAccelerometer = false;
    }
  }

  private subscribeAux(intervalNs: number): void {
    if (this.hasGravity && !this.grvOn) {
      try {
        sensor.on(sensor.SensorId.GRAVITY, (d: sensor.GravityResponse): void => {
          this.sink.onGravity(SENSOR_ACCEL_SIGN * d.x, SENSOR_ACCEL_SIGN * d.y, SENSOR_ACCEL_SIGN * d.z, d.timestamp);
        }, { interval: intervalNs });
        this.grvOn = true;
      } catch (e) {
        this.hasGravity = false;
      }
    }
    if (this.hasGyroscope && !this.gyrOn) {
      try {
        sensor.on(sensor.SensorId.GYROSCOPE, (d: sensor.GyroscopeResponse): void => {
          this.sink.onGyroscope(d.x, d.y, d.z, d.timestamp);
        }, { interval: intervalNs });
        this.gyrOn = true;
      } catch (e) {
        this.hasGyroscope = false;
      }
    }
  }

  private unsubscribeAcc(): void {
    if (this.accOn) {
      try {
        sensor.off(sensor.SensorId.ACCELEROMETER);
      } catch (e) {
        // уже отписаны
      }
      this.accOn = false;
    }
  }

  private unsubscribeAux(): void {
    if (this.grvOn) {
      try {
        sensor.off(sensor.SensorId.GRAVITY);
      } catch (e) {
        // уже отписаны
      }
      this.grvOn = false;
    }
    if (this.gyrOn) {
      try {
        sensor.off(sensor.SensorId.GYROSCOPE);
      } catch (e) {
        // уже отписаны
      }
      this.gyrOn = false;
    }
  }

  private unsubscribeAll(): void {
    this.unsubscribeAux();
    this.unsubscribeAcc();
  }
}
