import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AppHost } from '../platform/AppHost';

/**
 * Единственная точка входа. Окно отдаём платформенному слою (нужно для «не гасить экран»), страницу грузим как есть;
 * уход в фон/возвращение пробрасываем в хост (пауза игры, остановка датчиков и музыки).
 */
export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    try {
      AppHost.mainWindow = windowStage.getMainWindowSync();
    } catch (e) {
      AppHost.mainWindow = undefined;
    }
    windowStage.loadContent('pages/Index', (err: Error | null): void => {
    });
  }

  onForeground(): void {
    const h = AppHost.current;
    if (h !== undefined) {
      h.onForeground();
    }
  }

  onBackground(): void {
    const h = AppHost.current;
    if (h !== undefined) {
      h.onBackground();
    }
  }
}
