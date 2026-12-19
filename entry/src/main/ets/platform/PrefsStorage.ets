import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { KeyValueStore } from '../app/Prefs';

/**
 * Хранилище настроек на @kit.ArkData preferences (аналог SharedPreferences). Чтение синхронное; запись — putSync плюс
 * отложенный flush (одним вызовом после серии изменений), чтобы не писать на диск при каждом шаге в меню.
 */
export class PrefsStorage implements KeyValueStore {
  private readonly store: preferences.Preferences;
  private flushTimer: number = -1;

  constructor(context: common.Context) {
    this.store = preferences.getPreferencesSync(context, { name: 'labyrinth' });
  }

  getNumber(key: string, def: number): number {
    const v = this.store.getSync(key, def);
    return typeof v === 'number' ? v : def;
  }

  getBool(key: string, def: boolean): boolean {
    const v = this.store.getSync(key, def);
    return typeof v === 'boolean' ? v : def;
  }

  getString(key: string, def: string): string {
    const v = this.store.getSync(key, def);
    return typeof v === 'string' ? v : def;
  }

  putNumber(key: string, value: number): void {
    this.store.putSync(key, value);
    this.scheduleFlush();
  }

  putBool(key: string, value: boolean): void {
    this.store.putSync(key, value);
    this.scheduleFlush();
  }

  putString(key: string, value: string): void {
    this.store.putSync(key, value);
    this.scheduleFlush();
  }

  remove(key: string): void {
    this.store.deleteSync(key);
    this.scheduleFlush();
  }

  private scheduleFlush(): void {
    if (this.flushTimer >= 0) {
      return;
    }
    this.flushTimer = setTimeout((): void => {
      this.flushTimer = -1;
      this.flushNow();
    }, 300);
  }

  /** Принудительная запись (при уходе в фон). */
  flushNow(): void {
    if (this.flushTimer >= 0) {
      clearTimeout(this.flushTimer);
      this.flushTimer = -1;
    }
    this.store.flush().catch((): void => {
    });
  }
}
