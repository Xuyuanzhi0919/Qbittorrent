import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';
import { PreferencesStore } from '../store/PreferencesStore';
import { TpBreakpoint } from '../ui/utils/TpBreakpoint';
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
    PreferencesStore.getInstance().init(this.context).then(async () => {
      const savedTheme: number = await PreferencesStore.getInstance().loadThemeModeIndex();
      try {
        const mode: ConfigurationConstant.ColorMode = savedTheme === 1
          ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
          : (savedTheme === 2
            ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
            : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
        this.context.getApplicationContext().setColorMode(mode);
        if (savedTheme === 1) {
          AppStorage.setOrCreate('darkMode', false);
        } else if (savedTheme === 2) {
          AppStorage.setOrCreate('darkMode', true);
        }
      } catch (_e) {
        // ignore
      }
    });
    AppStorage.setOrCreate('isAppForeground', true);
    this.handleIncomingWant(want);
    hilog.info(DOMAIN, TAG, 'Ability onCreate');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.handleIncomingWant(want);
    hilog.info(DOMAIN, TAG, 'Ability onNewWant');
  }

  private handleIncomingWant(want: Want): void {
    let incomingUri: string = '';
    if (typeof want.uri === 'string' && want.uri.trim().length > 0) {
      incomingUri = want.uri.trim();
    } else if (want.parameters !== undefined) {
      const candidates: Object[] = [
        want.parameters['text'] as Object,
        want.parameters['ohos.want.param.text'] as Object,
        want.parameters['ability.params.text'] as Object
      ];
      for (let i: number = 0; i < candidates.length; i++) {
        if (typeof candidates[i] === 'string') {
          const extracted: string = this.extractTorrentLinkFromSharedText(candidates[i] as string);
          if (extracted.length > 0) {
            incomingUri = extracted;
            break;
          }
        }
      }
    }

    if (incomingUri.length > 0) {
      AppStorage.setOrCreate('pendingIncomingUri', incomingUri);
      const prev: Object | undefined = AppStorage.get('incomingUriToken');
      const nextToken: number = typeof prev === 'number' ? prev + 1 : 1;
      AppStorage.setOrCreate('incomingUriToken', nextToken);
      hilog.info(DOMAIN, TAG, 'Incoming Want URI captured');
    }

    if (want.parameters !== undefined && typeof want.parameters['widgetQuickAction'] === 'string') {
      const quickAct: string = (want.parameters['widgetQuickAction'] as string).trim();
      if (quickAct.length > 0) {
        AppStorage.setOrCreate('pendingWidgetQuickAction', quickAct);
        const prevQ: Object | undefined = AppStorage.get('widgetQuickActionToken');
        const nextQ: number = typeof prevQ === 'number' ? prevQ + 1 : 1;
        AppStorage.setOrCreate('widgetQuickActionToken', nextQ);
      }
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

  private extractTorrentLinkFromSharedText(raw: string): string {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const magnetMatch: RegExpMatchArray | null = trimmed.match(/magnet:\?[^\s"'<>]+/i);
    if (magnetMatch !== null) {
      return magnetMatch[0];
    }
    const httpTorrentMatch: RegExpMatchArray | null = trimmed.match(/https?:\/\/[^\s"'<>]+\.torrent(?:\?[^\s"'<>]*)?/i);
    if (httpTorrentMatch !== null) {
      return httpTorrentMatch[0];
    }
    return '';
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
      this.registerBreakpointListener();
      notificationManager.requestEnableNotification(this.context).catch((e: Error) => {
        hilog.warn(DOMAIN, TAG, 'requestEnableNotification failed: %{public}s', e.message);
      });
    });
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('windowSizeChange');
      } catch (_err) {
        // Ignore unregister failure
      }
      this.mainWindow = null;
    }
    hilog.info(DOMAIN, TAG, 'Ability onWindowStageDestroy');
  }

  private registerBreakpointListener(): void {
    if (this.mainWindow === null) {
      AppStorage.setOrCreate('windowWidthVp', 360);
      AppStorage.setOrCreate('windowHeightVp', 780);
      AppStorage.setOrCreate('windowBreakpoint', TpBreakpoint.SM);
      return;
    }
    try {
      const props: window.WindowProperties = this.mainWindow.getWindowProperties();
      this.updateWindowBreakpoint(props.windowRect.width, props.windowRect.height);
      this.mainWindow.on('windowSizeChange', (size: window.Size) => {
        this.updateWindowBreakpoint(size.width, size.height);
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'registerBreakpointListener failed: %{public}s', JSON.stringify(err));
      AppStorage.setOrCreate('windowWidthVp', 360);
      AppStorage.setOrCreate('windowHeightVp', 780);
      AppStorage.setOrCreate('windowBreakpoint', TpBreakpoint.SM);
    }
  }

  private updateWindowBreakpoint(widthPx: number, heightPx: number): void {
    let widthVp: number = 360;
    let heightVp: number = 780;
    let bp: string = TpBreakpoint.SM;
    try {
      if (this.mainWindow !== null) {
        const uiContext: UIContext = this.mainWindow.getUIContext();
        widthVp = widthPx > 0 ? Math.round(uiContext.px2vp(widthPx)) : 360;
        heightVp = heightPx > 0 ? Math.round(uiContext.px2vp(heightPx)) : 780;
        const sysBp: WidthBreakpoint = uiContext.getWindowWidthBreakpoint();
        if (sysBp === WidthBreakpoint.WIDTH_MD) {
          bp = TpBreakpoint.MD;
        } else if (sysBp === WidthBreakpoint.WIDTH_LG || sysBp === WidthBreakpoint.WIDTH_XL) {
          bp = TpBreakpoint.LG;
        } else {
          bp = TpBreakpoint.SM;
        }
      }
    } catch (_err) {
      let density: number = 3;
      try {
        const d: display.Display = display.getDefaultDisplaySync();
        if (d.densityPixels > 0) {
          density = d.densityPixels;
        }
      } catch (_e) {
        density = 3;
      }
      widthVp = widthPx > 0 ? Math.round(widthPx / density) : 360;
      heightVp = heightPx > 0 ? Math.round(heightPx / density) : 780;
      bp = TpBreakpoint.resolve(widthVp);
    }
    AppStorage.setOrCreate('windowWidthVp', widthVp);
    AppStorage.setOrCreate('windowHeightVp', heightVp);
    AppStorage.setOrCreate('windowBreakpoint', bp);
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
