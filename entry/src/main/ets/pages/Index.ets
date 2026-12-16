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
  @StorageLink('guestMode') guestMode: boolean = false;
  @StorageLink('isConnected') @Watch('onConnectedChanged') isConnected: boolean = false;
  @StorageLink('showRootTabBar') showRootTabBar: boolean = true;
  @StorageLink('incomingUriToken') @Watch('onIncomingUriReceived') incomingUriToken: number = 0;
  @State isLoading: boolean = true;
  @State bottomAvoidHeight: number = 0;
  aboutToAppear(): void {
    AppStorage.setOrCreate('isConnected', false);
    AppStorage.setOrCreate('currentTabIndex', 0);
    AppStorage.setOrCreate('downloadTabScrollToTopToken', 0);
    AppStorage.setOrCreate('torrentListRefreshToken', 0);
    AppStorage.setOrCreate('guestMode', false);
    AppStorage.setOrCreate('rootTabBarReserveHeight', 0);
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
    try {
      const mainWindow: window.Window = window.findWindow('MainWindow') ??
        await window.getLastWindow(getContext(this));
      const avoidArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.bottomAvoidHeight = px2vp(avoidArea.bottomRect.height);
    } catch (err) {
      hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG,
        `Failed to get bottom avoid area: ${JSON.stringify(err)}`);
      this.bottomAvoidHeight = 28;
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
    if (!this.isConnected && !this.guestMode) {
      this.navPathStack.clear();
    }
  }

  @Builder
  tabItem(index: number, title: string, normal: Resource, active: Resource) {
    Column({ space: 2 }) {
      Image(this.currentTabIndex === index ? active : normal).width(20).height(20)
      Text(title).fontSize(11)
        .fontWeight(this.currentTabIndex === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTabIndex === index ? '#0A59F7' : $r('app.color.text_secondary'))
    }
    .layoutWeight(1).height(46).justifyContent(FlexAlign.Center).borderRadius(99)
    .backgroundColor(this.currentTabIndex === index ? $r('app.color.dashboard_surface_info') : Color.Transparent)
    .accessibilityLevel('yes').accessibilityText(title).accessibilitySelected(this.currentTabIndex === index)
    .onClick(() => {
      if (index === 1 && this.currentTabIndex === 1) {
        this.downloadTabScrollToTopToken++;
      }
      this.currentTabIndex = index;
    })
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
      } else if (!this.isConnected && !this.guestMode) {
        ServerConfigPage({ isEmbeddedRoot: true })
      } else {
        Stack({ alignContent: Alignment.Bottom }) {
          Tabs({ index: this.currentTabIndex }) {
            TabContent() { DashboardPage() }
            TabContent() { TorrentListPage() }
            TabContent() { SettingsPage() }
          }
          .barHeight(0).scrollable(false).animationDuration(0)
          .onChange((index: number) => { this.currentTabIndex = index; })
          .width('100%').height('100%')

          if (this.showRootTabBar) {
            Row() {
              this.tabItem(0, '首页', $r('app.media.tp_home'), $r('app.media.tp_home_on'))
              this.tabItem(1, '下载', $r('app.media.tp_download'), $r('app.media.tp_download_on'))
              this.tabItem(2, '我的', $r('app.media.tp_user'), $r('app.media.tp_user_on'))
            }
            .width('calc(100% - 32vp)').height(60).padding({ left: 8, right: 8 })
            .backgroundColor($r('app.color.tab_bar_background')).borderRadius(30)
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .shadow({ radius: 20, color: '#140F1729', offsetY: 6 })
            .margin({ bottom: Math.max(18, this.bottomAvoidHeight) })
          }
        }
        .width('100%').height('100%')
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
