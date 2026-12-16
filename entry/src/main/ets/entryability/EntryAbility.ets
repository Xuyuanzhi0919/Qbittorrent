import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { PreferencesStore } from '../store/PreferencesStore';
import { resourceManager } from '@kit.LocalizationKit';
import { notificationManager } from '@kit.NotificationKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set colorMode: %{public}s', JSON.stringify(err));
    }
    PreferencesStore.getInstance().init(this.context);
    AppStorage.setOrCreate('isAppForeground', true);
    this.handleIncomingWant(want);
    hilog.info(DOMAIN, TAG, 'Ability onCreate');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.handleIncomingWant(want);
    hilog.info(DOMAIN, TAG, 'Ability onNewWant');
  }

  private handleIncomingWant(want: Want): void {
    const uri: string | undefined = want.uri;
    if (typeof uri === 'string' && uri.trim().length > 0) {
      AppStorage.setOrCreate('pendingIncomingUri', uri.trim());
      const prev: Object | undefined = AppStorage.get('incomingUriToken');
      const nextToken: number = typeof prev === 'number' ? prev + 1 : 1;
      AppStorage.setOrCreate('incomingUriToken', nextToken);
      hilog.info(DOMAIN, TAG, 'Incoming Want URI captured');
    }
    if (want.parameters !== undefined && typeof want.parameters['targetPage'] === 'string') {
      const targetPage: string = (want.parameters['targetPage'] as string).trim();
      if (targetPage.length > 0) {
        AppStorage.setOrCreate('pendingWidgetTargetPage', targetPage);
        const prevW: Object | undefined = AppStorage.get('widgetNavToken');
        const nextW: number = typeof prevW === 'number' ? prevW + 1 : 1;
        AppStorage.setOrCreate('widgetNavToken', nextW);
      }
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'Ability onWindowStageCreate');

    try {
      this.mainWindow = windowStage.getMainWindowSync();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to get main window: %{public}s', JSON.stringify(err));
      this.mainWindow = null;
    }
    this.enableImmersiveLayout();
    this.updateSystemBarColor();

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'Succeeded in loading content.');
      notificationManager.requestEnableNotification(this.context).catch((e: Error) => {
        hilog.warn(DOMAIN, TAG, 'requestEnableNotification failed: %{public}s', e.message);
      });
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    AppStorage.setOrCreate('isAppForeground', true);
    const prev: Object | undefined = AppStorage.get('foregroundResumeToken');
    const nextToken: number = typeof prev === 'number' ? prev + 1 : 1;
    AppStorage.setOrCreate('foregroundResumeToken', nextToken);
    hilog.info(DOMAIN, TAG, 'Ability onForeground');
  }

  onBackground(): void {
    AppStorage.setOrCreate('isAppForeground', false);
    AppStorage.setOrCreate('lastBackgroundTime', Date.now());
    hilog.info(DOMAIN, TAG, 'Ability onBackground');
  }

  onConfigurationChange(newConfig: Configuration): void {
    this.updateSystemBarColor();
  }

  private updateSystemBarColor(): void {
    if (this.mainWindow === null) {
      return;
    }
    const config: resourceManager.Configuration = this.context.resourceManager.getConfigurationSync();
    const colorMode: number = config.colorMode;
    const isDark: boolean = colorMode === resourceManager.ColorMode.DARK;
    AppStorage.setOrCreate('darkMode', isDark);
    const bgColor: string = '#00000000';
    const contentColor: string = isDark ? '#E5E5E5' : '#182431';
    const sysBarProps: window.SystemBarProperties = {
      statusBarColor: bgColor,
      statusBarContentColor: contentColor,
      navigationBarColor: bgColor,
      navigationBarContentColor: contentColor,
    };
    try {
      this.mainWindow.setWindowSystemBarProperties(sysBarProps);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'setWindowSystemBarProperties failed: %{public}s', JSON.stringify(err));
    }
  }

  private enableImmersiveLayout(): void {
    if (this.mainWindow === null) {
      return;
    }
    try {
      this.mainWindow.setWindowLayoutFullScreen(true);
      this.mainWindow.setWindowBackgroundColor('#00000000');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'setWindowLayoutFullScreen failed: %{public}s', JSON.stringify(err));
    }
  }
}
