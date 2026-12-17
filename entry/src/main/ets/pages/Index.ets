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
import { AppLockService } from '../service/AppLockService';
import { curves, window } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { TpBreakpoint, TpHaptics } from '../ui';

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
  @StorageLink('widgetNavToken') @Watch('onWidgetNavReceived') widgetNavToken: number = 0;
  @StorageLink('foregroundResumeToken') @Watch('onForegroundResumed') foregroundResumeToken: number = 0;
  @StorageLink('appLockEnabled') appLockEnabled: boolean = false;
  @StorageProp('windowBreakpoint') @Watch('onBreakpointChanged') windowBreakpoint: string = TpBreakpoint.SM;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @State isAppLocked: boolean = false;
  @State isAuthenticatingLock: boolean = false;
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
    AppStorage.setOrCreate('pendingWidgetTargetPage', '');
    AppStorage.setOrCreate('widgetNavToken', 0);
    AppStorage.setOrCreate('lastBackgroundTime', 0);
    AppStorage.setOrCreate('foregroundResumeToken', 0);
    AppStorage.setOrCreate('appLockEnabled', false);
    if (AppStorage.get('windowBreakpoint') === undefined) {
      AppStorage.setOrCreate('windowBreakpoint', TpBreakpoint.SM);
    }
    if (AppStorage.get('windowWidthVp') === undefined) {
      AppStorage.setOrCreate('windowWidthVp', 360);
    }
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
    this.syncRootTabReserveHeight();
  }

  private onBreakpointChanged(): void {
    this.syncRootTabReserveHeight();
  }

  private syncRootTabReserveHeight(): void {
    if (TpBreakpoint.isTabletRail(this.windowBreakpoint)) {
      AppStorage.setOrCreate('rootTabBarReserveHeight', 16);
    } else {
      AppStorage.setOrCreate('rootTabBarReserveHeight', Math.max(18, this.bottomAvoidHeight) + 60);
    }
  }

  private async initApp(): Promise<void> {
    const savedInterval: number = await PreferencesStore.getInstance().loadPollingInterval();
    AppStorage.setOrCreate('pollingInterval', savedInterval);
    const lockEnabled: boolean = await PreferencesStore.getInstance().loadAppLockEnabled();
    this.appLockEnabled = lockEnabled;
    if (lockEnabled) {
      this.isAppLocked = true;
    }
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
    if (this.isAppLocked) {
      this.triggerUnlockAuth();
    } else {
      this.openAddTorrentIfIncomingUri();
      this.openWidgetTargetIfPending();
    }
  }

  private onForegroundResumed(): void {
    if (!this.appLockEnabled || this.isAppLocked) {
      return;
    }
    const rawBgTime: Object | undefined = AppStorage.get('lastBackgroundTime');
    const bgTime: number = typeof rawBgTime === 'number' ? rawBgTime : 0;
    if (AppLockService.shouldLockOnResume(this.appLockEnabled, bgTime)) {
      this.isAppLocked = true;
      this.triggerUnlockAuth();
    }
  }

  private async triggerUnlockAuth(): Promise<void> {
    if (this.isAuthenticatingLock) {
      return;
    }
    this.isAuthenticatingLock = true;
    const passed: boolean = await AppLockService.authenticate('验证身份以解锁 TorrentPilot');
    this.isAuthenticatingLock = false;
    if (passed) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.86) }, () => {
        this.isAppLocked = false;
      });
      this.openAddTorrentIfIncomingUri();
      this.openWidgetTargetIfPending();
    }
  }

  private onWidgetNavReceived(): void {
    this.openWidgetTargetIfPending();
  }

  private openWidgetTargetIfPending(): void {
    if (this.isLoading || !this.isConnected || this.isAppLocked) {
      return;
    }
    const raw: Object | undefined = AppStorage.get('pendingWidgetTargetPage');
    if (typeof raw === 'string' && raw.length > 0) {
      AppStorage.setOrCreate('pendingWidgetTargetPage', '');
      AppService.pushPage(raw);
    }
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
    TpHaptics.light();
  }

  @Builder
  private sideRailItem(index: number, icon: Resource, label: string) {
    Column({ space: 4 }) {
      Image(icon)
        .width(20)
        .height(20)
        .fillColor(this.currentTabIndex === index ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
      Text(label)
        .fontSize(11)
        .fontWeight(this.currentTabIndex === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTabIndex === index ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
    }
    .width(58)
    .height(54)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(16)
    .backgroundColor(this.currentTabIndex === index ? $r('app.color.dashboard_surface_info') : Color.Transparent)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .onClick(() => {
      this.triggerTabHaptic();
      if (index === 1 && this.currentTabIndex === 1) {
        this.downloadTabScrollToTopToken++;
      }
      this.currentTabIndex = index;
    })
  }

  @Builder
  private tabletNavigationRail() {
    Column({ space: 12 }) {
      // Brand crest
      Row() {
        Text('TP')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
      }
      .width(42)
      .height(42)
      .borderRadius(14)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .linearGradient({ angle: 135, colors: [['#0A59F7', 0], ['#3B82F6', 1]] })
      .shadow({ radius: 12, color: '#330A59F7', offsetY: 4 })
      .margin({ bottom: 8 })

      this.sideRailItem(0, $r('app.media.tp_home'), '首页')
      this.sideRailItem(1, $r('app.media.tp_download'), '下载')
      this.sideRailItem(2, $r('app.media.tp_user'), '我的')

      Blank()

      // Quick add torrent FAB inside rail
      Row() {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(18)
          .fontColor([Color.White])
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .linearGradient({ angle: 135, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
      .shadow({ radius: 14, color: '#380A59F7', offsetY: 4 })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityLevel('yes')
      .accessibilityText('添加种子')
      .onClick(() => {
        this.triggerTabHaptic();
        AppService.pushPage('AddTorrent');
      })
    }
    .width(76)
    .height('100%')
    .padding({ top: this.topAvoidHeight + 12, bottom: Math.max(20, this.bottomAvoidHeight) })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.glass_bg_elevated'))
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1.0
    })
    .border({ width: { right: 1 }, color: $r('app.color.dashboard_border') })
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
    Stack() {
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
      } else if (TpBreakpoint.isTabletRail(this.windowBreakpoint)) {
        Row({ space: 0 }) {
          this.tabletNavigationRail()
          Stack() {
            if (this.currentTabIndex === 0) {
              DashboardPage()
            } else if (this.currentTabIndex === 1) {
              TorrentListPage()
            } else {
              SettingsPage()
            }
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .height('100%')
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
      .blur(this.isAppLocked ? 24 : 0)

      if (this.isAppLocked) {
        Column({ space: 18 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.lock_fill'))
              .fontSize(32)
              .fontColor([$r('app.color.accent_color')])
          }
          .width(76)
          .height(76)
          .borderRadius(38)
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .border({ width: 1, color: $r('app.color.glass_border') })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .shadow({ radius: 22, color: '#2E0A59F7', offsetY: 6 })

          Column({ space: 6 }) {
            Text('TorrentPilot 已锁定')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text('请通过指纹、人脸或锁屏密码验证身份')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Center)

          Button(this.isAuthenticatingLock ? '正在验证…' : '立即解锁')
            .height(46)
            .padding({ left: 32, right: 32 })
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(999)
            .shadow({ radius: 16, color: '#380A59F7', offsetY: 6 })
            .enabled(!this.isAuthenticatingLock)
            .onClick(() => {
              this.triggerUnlockAuth();
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundBlurStyle(BlurStyle.BACKGROUND_THICK, {
          colorMode: ThemeColorMode.SYSTEM,
          adaptiveColor: AdaptiveColor.DEFAULT,
          scale: 1.0
        })
        .backgroundColor($r('app.color.modal_surface_bg'))
        .transition(TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height('100%')
  }
}
