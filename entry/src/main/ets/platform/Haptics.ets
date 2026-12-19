import { vibrator } from '@kit.SensorServiceKit';
import { HapticPolicy } from '../core/HapticPolicy';

/**
 * Вибрация через @kit.SensorServiceKit (vibrator.startVibration). Разрешение: ohos.permission.VIBRATE.
 *
 * Различие с Android: у VibrationEffect.createOneShot(10 мс, амплитуда 1…255) в HarmonyOS нет прямого аналога
 * «время + амплитуда» — тип 'time' длительность принимает, а силу нет. Поэтому удары о стенку идут встроенным эффектом
 * 'haptic.effect.hard' (если поддерживается устройством, isSupportEffect) с intensity 0…100 (с API 12), а если нет —
 * коротким 'time' на PULSE_MS. Амплитуда политики (20…200 по шкале Android) переводится в intensity делением на 2.
 */
export class Haptics {
  private hard: boolean = false;
  private soft: boolean = false;
  private sharp: boolean = false;
  private enabled: boolean = true;

  constructor() {
    this.detect();
  }

  private detect(): void {
    try {
      this.hard = vibrator.isSupportEffectSync(vibrator.HapticFeedback.EFFECT_HARD);
      this.soft = vibrator.isSupportEffectSync(vibrator.HapticFeedback.EFFECT_SOFT);
      this.sharp = vibrator.isSupportEffectSync(vibrator.HapticFeedback.EFFECT_SHARP);
    } catch (e) {
      this.hard = false;
      this.soft = false;
      this.sharp = false;
    }
  }

  /** Импульс удара; amplitude — шкала HapticPolicy (1…255). */
  pulse(amplitude: number): void {
    if (!this.enabled) {
      return;
    }
    if (this.hard) {
      const intensity = Math.max(10, Math.min(100, Math.round(amplitude / 2)));
      this.run({ type: 'preset', effectId: vibrator.HapticFeedback.EFFECT_HARD, count: 1, intensity: intensity });
    } else {
      this.run({ type: 'time', duration: HapticPolicy.PULSE_MS });
    }
  }

  /** Подтверждение победы (Android: HapticFeedbackConstants.CONFIRM). */
  confirm(): void {
    if (this.sharp) {
      this.run({ type: 'preset', effectId: vibrator.HapticFeedback.EFFECT_SHARP, count: 2 });
    } else {
      this.run({ type: 'time', duration: 40 });
    }
  }

  /** Долгое нажатие (Android: LONG_PRESS). */
  longPress(): void {
    if (this.soft) {
      this.run({ type: 'preset', effectId: vibrator.HapticFeedback.EFFECT_SOFT, count: 1 });
    } else {
      this.run({ type: 'time', duration: 25 });
    }
  }

  private run(effect: vibrator.VibrateEffect): void {
    try {
      vibrator.startVibration(effect, { id: 0, usage: 'touch' }).catch((): void => {
        // нет разрешения или устройство занято: вибро — необязательная часть игры
      });
    } catch (e) {
      this.enabled = false; // нет вибромотора/разрешения — больше не пытаемся
    }
  }
}
