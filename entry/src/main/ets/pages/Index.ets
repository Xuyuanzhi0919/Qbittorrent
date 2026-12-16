import { ConnectionManager } from '../service/ConnectionManager';
import { QbittorrentService } from '../service/QbittorrentService';
import { ServerConfigPage } from './ServerConfigPage';
import { DashboardPage } from './DashboardPage';
import { TorrentListPage } from './TorrentListPage';
import { TorrentDetailPage } from './TorrentDetailPage';
import { AddTorrentPage } from './AddTorrentPage';
import { SettingsPage } from './SettingsPage';
import { RssPage } from './RssPage';
import { SearchPage } from './SearchPage';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/constants/AppConstants';
import { PreferencesStore } from '../store/PreferencesStore';
import { window } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';

// 全局服务实例
export class AppService {
  private static connectionManager: ConnectionManager | null = null;
  private static service: QbittorrentService | null = null;
  private static navPathStack: NavPathStack | null = null;

  static getConnectionManager(): ConnectionManager {
    if (!AppService.connectionManager) {
      AppService.connectionManager = new ConnectionManager();
    }
    return AppService.connectionManager;
  }

  static getService(): QbittorrentService {
    if (!AppService.service) {
      AppService.service = new QbittorrentService(AppService.getConnectionManager());
    }
    return AppService.service;
  }

  static getNavPathStack(): NavPathStack {
    return AppService.navPathStack ?? new NavPathStack();
  }

  static setNavPathStack(stack: NavPathStack): void {
    AppService.navPathStack = stack;
  }

  static pushPage(name: string, param?: Object): void {
    if (param === undefined) {
      AppService.getNavPathStack().pushPath({ name: name });
      return;
    }
    AppService.getNavPathStack().pushPath({ name: name, param: param });
  }
}

@Entry
@Component
struct Index {
  @State navPathStack: NavPathStack = new NavPathStack();
  @StorageLink('currentTabIndex') currentTabIndex: number = 0;
  @StorageLink('downloadTabScrollToTopToken') downloadTabScrollToTopToken: number = 0;
  @StorageLink('torrentListRefreshToken') torrentListRefreshToken: number = 0;
  @StorageLink('isConnected') @Watch('onConnectedChanged') isConnected: boolean = false;
  @StorageLink('showRootTabBar') showRootTabBar: boolean = true;
  @StorageLink('incomingUriToken') @Watch('onIncomingUriReceived') incomingUriToken: number = 0;
  @State isLoading: boolean = true;
  @State bottomAvoidHeight: number = 0;
  private tabsController: HdsTabsController = new HdsTabsController();
  aboutToAppear(): void {
    AppStorage.setOrCreate('isConnected', false);
    AppStorage.setOrCreate('currentTabIndex', 0);
    AppStorage.setOrCreate('downloadTabScrollToTopToken', 0);
    AppStorage.setOrCreate('torrentListRefreshToken', 0);
    AppStorage.setOrCreate('rootTabBarReserveHeight', 0);
    AppStorage.setOrCreate('topAvoidHeight', 48);
    AppStorage.setOrCreate('showRootTabBar', true);
    AppStorage.setOrCreate('isAppForeground', true);
    AppStorage.setOrCreate('pollingInterval', AppConstants.DEFAULT_POLLING_INTERVAL);
    AppStorage.setOrCreate('pendingIncomingUri', '');
    AppStorage.setOrCreate('incomingUriToken', 0);
    AppService.setNavPathStack(this.navPathStack);
    this.getBottomAvoidArea();
    this.initApp();
  }

  private async getBottomAvoidArea(): Promise<void> {
    const uiContext = this.getUIContext();
    try {
      const hostContext = uiContext.getHostContext();
      const mainWindow: window.Window = window.findWindow('MainWindow') ??
        await window.getLastWindow(hostContext);
      const navAvoid: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.bottomAvoidHeight = uiContext.px2vp(navAvoid.bottomRect.height);

      const sysAvoid: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutoutAvoid: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const sysTopVp: number = uiContext.px2vp(sysAvoid.topRect.height);
      const cutoutTopVp: number = uiContext.px2vp(cutoutAvoid.topRect.top + cutoutAvoid.topRect.height);
      const safeTopVp: number = Math.max(44, sysTopVp, cutoutTopVp);
      AppStorage.setOrCreate('topAvoidHeight', safeTopVp);
    } catch (err) {
      hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG,
        `Failed to get avoid area: ${JSON.stringify(err)}`);
      this.bottomAvoidHeight = 28;
      AppStorage.setOrCreate('topAvoidHeight', 48);
    }
    AppStorage.setOrCreate('rootTabBarReserveHeight', Math.max(18, this.bottomAvoidHeight) + 60);
  }

  private async initApp(): Promise<void> {
    const savedInterval: number = await PreferencesStore.getInstance().loadPollingInterval();
    AppStorage.setOrCreate('pollingInterval', savedInterval);
    const connectionManager = AppService.getConnectionManager();
    const hasConfig: boolean = await connectionManager.loadSavedConfig();
    if (hasConfig) {
      const connected: boolean = await connectionManager.autoReconnect();
      if (connected) {
        await AppService.getService().bootstrapAfterConnect();
      }
      this.isConnected = connected;
    }
    this.isLoading = false;
    this.openAddTorrentIfIncomingUri();
  }

  private onIncomingUriReceived(): void {
    this.openAddTorrentIfIncomingUri();
  }

  private openAddTorrentIfIncomingUri(): void {
    if (this.isLoading || !this.isConnected) {
      return;
    }
    const raw: Object | undefined = AppStorage.get('pendingIncomingUri');
    if (typeof raw === 'string' && raw.length > 0) {
      AppService.pushPage('AddTorrent');
    }
  }

  private onConnectedChanged(): void {
    if (!this.isConnected) {
      this.navPathStack.clear();
    }
  }

  private triggerTabHaptic(): void {
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: 'haptic.effect.soft', count: 1 },
        { usage: 'touch' }
      ).catch((_err: BusinessError) => {
        // Ignore on unsupported hardware
      });
    } catch (_err) {
      // Ignore
    }
  }

  private buildTabBarStyle(icon: Resource, title: string): BottomTabBarStyle {
    return new BottomTabBarStyle(icon, title)
      .iconStyle({
        selectedColor: $r('app.color.accent_color'),
        unselectedColor: $r('app.color.text_secondary')
      })
      .labelStyle({
        selectedColor: $r('app.color.accent_color'),
        unselectedColor: $r('app.color.text_secondary')
      });
  }

  @Builder
  navDestinationBuilder(name: string, param: Object) {
    if (name === 'ServerConfig') {
      ServerConfigPage()
    } else if (name === 'TorrentDetail') {
      TorrentDetailPage({ torrentHash: param as string })
    } else if (name === 'AddTorrent') {
      AddTorrentPage()
    } else if (name === 'RssFeeds') {
      RssPage()
    } else if (name === 'TorrentSearch') {
      SearchPage()
    }
  }

  build() {
    Navigation(this.navPathStack) {
      if (this.isLoading) {
        Column() {
          Column({ space: 16 }) {
            LoadingProgress()
              .width(48)
              .height(48)
              .color($r('app.color.accent_color'))
            Column({ space: 4 }) {
              Text('TorrentPilot')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Text('远程下载控制台')
                .fontSize(14)
                .fontColor($r('app.color.text_secondary'))
            }
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.page_background'))
      } else if (!this.isConnected) {
        ServerConfigPage({ isEmbeddedRoot: true })
      } else {
        HdsTabs({ index: this.currentTabIndex, controller: this.tabsController }) {
          TabContent() { DashboardPage() }
            .tabBar(this.buildTabBarStyle($r('app.media.tp_home'), '首页'))
          TabContent() { TorrentListPage() }
            .tabBar(this.buildTabBarStyle($r('app.media.tp_download'), '下载'))
          TabContent() { SettingsPage() }
            .tabBar(this.buildTabBarStyle($r('app.media.tp_user'), '我的'))
        }
        .barOverlap(true)
        .barPosition(BarPosition.End)
        .vertical(false)
        .scrollable(false)
        .animationDuration(0)
        .barHeight(this.showRootTabBar ? 56 : 0)
        .barFloatingStyle({
          barBottomMargin: Math.max(18, this.bottomAvoidHeight),
          adaptToHandedness: true,
          systemMaterialEffect: {
            materialType: hdsMaterial.MaterialType.IMMERSIVE,
            materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
          }
        })
        .onTabBarClick((index: number) => {
          this.triggerTabHaptic();
          if (index === 1 && this.currentTabIndex === 1) {
            this.downloadTabScrollToTopToken++;
          }
        })
        .onChange((index: number) => {
          this.currentTabIndex = index;
        })
        .width('100%')
        .height('100%')
      }
    }
    .mode(NavigationMode.Stack)
    .navDestination(this.navDestinationBuilder)
    .titleMode(NavigationTitleMode.Mini)
    .backgroundColor($r('app.color.page_background'))
    .hideTitleBar(true)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .width('100%')
    .height('100%')
  }
}
