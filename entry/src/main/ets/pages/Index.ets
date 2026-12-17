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
import { DownloadTemplate } from '../model/DownloadTemplate';
import { TorrentInfo } from '../model/TorrentInfo';
import { curves, window } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { FloatingBottomSheet, TpBreakpoint, TpHaptics, TpToastBanner } from '../ui';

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
  @StorageLink('currentTabIndex') @Watch('onCurrentTabIndexChanged') currentTabIndex: number = 0;
  @StorageLink('downloadTabScrollToTopToken') downloadTabScrollToTopToken: number = 0;
  @StorageLink('torrentListRefreshToken') torrentListRefreshToken: number = 0;
  @StorageLink('isConnected') @Watch('onConnectedChanged') isConnected: boolean = false;
  @StorageLink('showRootTabBar') showRootTabBar: boolean = true;
  @StorageLink('incomingUriToken') @Watch('onIncomingUriReceived') incomingUriToken: number = 0;
  @StorageLink('widgetNavToken') @Watch('onWidgetNavReceived') widgetNavToken: number = 0;
  @StorageLink('widgetQuickActionToken') @Watch('onWidgetQuickActionReceived') widgetQuickActionToken: number = 0;
  @StorageLink('foregroundResumeToken') @Watch('onForegroundResumed') foregroundResumeToken: number = 0;
  @StorageLink('appLockEnabled') appLockEnabled: boolean = false;
  @StorageProp('windowBreakpoint') @Watch('onBreakpointChanged') windowBreakpoint: string = TpBreakpoint.SM;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @State isAppLocked: boolean = false;
  @State isAuthenticatingLock: boolean = false;
  @State isLoading: boolean = true;
  @State bottomAvoidHeight: number = 0;
  @State showQuickDropSheet: boolean = false;
  @State quickDropUri: string = '';
  @State quickDropDisplayName: string = '';
  @State quickDropTemplates: DownloadTemplate[] = [];
  @State selectedQuickTemplateId: string = '';
  @State isPushingQuickDrop: boolean = false;
  @State rootToastMessage: string = '';
  private rootToastTimer: number = -1;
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
    AppStorage.setOrCreate('pendingWidgetQuickAction', '');
    AppStorage.setOrCreate('widgetQuickActionToken', 0);
    AppStorage.setOrCreate('openPtPruneToken', 0);
    AppStorage.setOrCreate('tmdbConfigVersion', 0);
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
    AppStorage.setOrCreate('rootTabBarReserveHeight', Math.max(18, this.bottomAvoidHeight) + 64);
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
      this.executeWidgetQuickActionIfPending();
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
      this.executeWidgetQuickActionIfPending();
    }
  }

  private onCurrentTabIndexChanged(): void {
    try {
      this.tabsController.changeIndex(this.currentTabIndex);
    } catch (_err) {
      // Ignore if tabs not mounted yet
    }
  }

  private showRootToast(message: string): void {
    this.rootToastMessage = message;
    if (this.rootToastTimer !== -1) {
      clearTimeout(this.rootToastTimer);
    }
    this.rootToastTimer = setTimeout(() => {
      this.rootToastMessage = '';
      this.rootToastTimer = -1;
    }, 2200);
  }

  private onWidgetQuickActionReceived(): void {
    this.executeWidgetQuickActionIfPending();
  }

  private async executeWidgetQuickActionIfPending(): Promise<void> {
    if (this.isLoading || !this.isConnected || this.isAppLocked) {
      return;
    }
    const raw: Object | undefined = AppStorage.get('pendingWidgetQuickAction');
    if (typeof raw !== 'string' || raw.length === 0) {
      return;
    }
    AppStorage.setOrCreate('pendingWidgetQuickAction', '');
    const service: QbittorrentService = AppService.getService();
    if (raw === 'toggleAltSpeed') {
      const res = await service.toggleSpeedLimitsModeWithResult();
      if (res.success) {
        const enabled: boolean = await service.fetchSpeedLimitsMode();
        this.showRootToast(enabled ? '已开启备用限速（龟速模式）' : '已恢复全速下载');
        await service.fetchTorrentList();
        AppStorage.setOrCreate('torrentListRefreshToken', Date.now());
      } else {
        this.showRootToast('切换限速模式失败');
      }
      return;
    }
    if (raw === 'togglePauseAll') {
      const list: TorrentInfo[] = await service.fetchTorrentList();
      const activeHashes: string[] = [];
      const pausedHashes: string[] = [];
      for (let i: number = 0; i < list.length; i++) {
        if (list[i].isPaused()) {
          pausedHashes.push(list[i].hash);
        } else if (list[i].isDownloading()) {
          activeHashes.push(list[i].hash);
        }
      }
      if (activeHashes.length > 0) {
        const ok: boolean = await service.pauseTorrents(activeHashes);
        this.showRootToast(ok ? `已暂停 ${activeHashes.length} 个下载任务` : '暂停任务失败');
      } else if (pausedHashes.length > 0) {
        const ok: boolean = await service.resumeTorrents(pausedHashes);
        this.showRootToast(ok ? `已继续 ${pausedHashes.length} 个暂停任务` : '继续任务失败');
      } else {
        this.showRootToast('当前无待切换状态的任务');
      }
      await service.fetchTorrentList();
      AppStorage.setOrCreate('torrentListRefreshToken', Date.now());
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

  private async openAddTorrentIfIncomingUri(): Promise<void> {
    if (this.isLoading || !this.isConnected || this.isAppLocked) {
      return;
    }
    const raw: Object | undefined = AppStorage.get('pendingIncomingUri');
    if (typeof raw !== 'string' || raw.trim().length === 0) {
      return;
    }
    const uri: string = raw.trim();
    if (uri.startsWith('file://') || uri.startsWith('datashare://')) {
      AppService.pushPage('AddTorrent');
      return;
    }
    AppStorage.setOrCreate('pendingIncomingUri', '');
    this.quickDropUri = uri;
    this.quickDropDisplayName = this.extractDisplayNameFromUri(uri);
    this.quickDropTemplates = await PreferencesStore.getInstance().loadDownloadTemplates();
    this.selectedQuickTemplateId = '';
    this.showQuickDropSheet = true;
    AppStorage.setOrCreate('showRootTabBar', false);
  }

  private extractDisplayNameFromUri(uri: string): string {
    const dnMatch: RegExpMatchArray | null = uri.match(/[?&]dn=([^&]+)/i);
    if (dnMatch !== null && dnMatch[1].length > 0) {
      try {
        return decodeURIComponent(dnMatch[1].replace(/\+/g, ' '));
      } catch (_e) {
        return dnMatch[1];
      }
    }
    return uri.length > 64 ? `${uri.substring(0, 64)}…` : uri;
  }

  private closeQuickDropSheet(): void {
    this.showQuickDropSheet = false;
    this.quickDropUri = '';
    AppStorage.setOrCreate('showRootTabBar', true);
  }

  private async handleQuickDropPush(): Promise<void> {
    if (this.isPushingQuickDrop || this.quickDropUri.length === 0) {
      return;
    }
    this.isPushingQuickDrop = true;
    let chosen: DownloadTemplate | null = null;
    for (let i: number = 0; i < this.quickDropTemplates.length; i++) {
      if (this.quickDropTemplates[i].id === this.selectedQuickTemplateId) {
        chosen = this.quickDropTemplates[i];
        break;
      }
    }
    const ok: boolean = await AppService.getService().addTorrent(
      this.quickDropUri,
      chosen !== null ? chosen.savePath : '',
      chosen !== null ? chosen.category : '',
      chosen !== null ? chosen.tags : '',
      chosen !== null ? chosen.startPaused : false,
      chosen !== null ? chosen.dlLimitKbs * 1024 : 0,
      chosen !== null ? chosen.upLimitKbs * 1024 : 0,
      chosen !== null ? chosen.ratioLimit : -2,
      chosen !== null ? chosen.seedingTimeLimit : -2
    );
    this.isPushingQuickDrop = false;
    this.closeQuickDropSheet();
    if (ok) {
      TpHaptics.medium();
      this.showRootToast(chosen !== null ? `已按「${chosen.name}」推送到 NAS` : '已极速推送到 NAS');
      AppStorage.setOrCreate('torrentListRefreshToken', Date.now());
    } else {
      this.showRootToast('推送失败，请检查服务器连接');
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
          barWidth: { smallWidth: 236, mediumWidth: 312, largeWidth: 376 },
          barBottomMargin: Math.max(18, this.bottomAvoidHeight),
          adaptToHandedness: false,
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

      if (this.showQuickDropSheet) {
        FloatingBottomSheet({
          onDismiss: () => {
            if (!this.isPushingQuickDrop) {
              this.closeQuickDropSheet();
            }
          }
        }) {
          Column({ space: 14 }) {
            Row() {
              Column({ space: 2 }) {
                Text('1 秒极速投递到 NAS')
                  .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                Text('已识别外部分享的磁力/种子链接')
                  .fontSize(11).fontColor($r('app.color.text_hint'))
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)

              Text('关闭')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
                .onClick(() => {
                  if (!this.isPushingQuickDrop) {
                    this.closeQuickDropSheet();
                  }
                })
            }.width('100%')

            Text(this.quickDropDisplayName)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .padding(12)
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
              .borderRadius(12)

            if (this.quickDropTemplates.length > 0) {
              Column({ space: 6 }) {
                Text('选择下载模板（可选）').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                Scroll() {
                  Row({ space: 8 }) {
                    Text('默认路径')
                      .fontSize(12)
                      .fontWeight(this.selectedQuickTemplateId === '' ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.selectedQuickTemplateId === '' ? Color.White : $r('app.color.text_primary'))
                      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                      .backgroundColor(this.selectedQuickTemplateId === '' ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                      .borderRadius(999)
                      .onClick(() => { this.selectedQuickTemplateId = ''; })

                    ForEach(this.quickDropTemplates, (tpl: DownloadTemplate) => {
                      Text(tpl.name)
                        .fontSize(12)
                        .fontWeight(this.selectedQuickTemplateId === tpl.id ? FontWeight.Bold : FontWeight.Medium)
                        .fontColor(this.selectedQuickTemplateId === tpl.id ? Color.White : $r('app.color.text_primary'))
                        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                        .backgroundColor(this.selectedQuickTemplateId === tpl.id ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                        .borderRadius(999)
                        .onClick(() => { this.selectedQuickTemplateId = tpl.id; })
                    }, (tpl: DownloadTemplate) => tpl.id)
                  }
                }
                .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
              }.width('100%')
            }

            Row({ space: 10 }) {
              Button('完整编辑')
                .height(44)
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
                .backgroundColor($r('app.color.modal_input_bg'))
                .borderRadius(999)
                .padding({ left: 18, right: 18 })
                .enabled(!this.isPushingQuickDrop)
                .onClick(() => {
                  const uriCopy: string = this.quickDropUri;
                  this.closeQuickDropSheet();
                  AppStorage.setOrCreate('pendingIncomingUri', uriCopy);
                  AppService.pushPage('AddTorrent');
                })

              Button(this.isPushingQuickDrop ? '推送中…' : '立即推送到 NAS')
                .layoutWeight(1)
                .height(44)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.accent_color'))
                .borderRadius(999)
                .enabled(!this.isPushingQuickDrop)
                .onClick(() => {
                  this.handleQuickDropPush();
                })
            }.width('100%')
          }.width('100%')
        }
      }

      if (this.rootToastMessage.length > 0) {
        Column() {
          TpToastBanner({ message: this.rootToastMessage, bottomOffset: Math.max(24, this.bottomAvoidHeight) + 74 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(HorizontalAlign.Center)
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
  }
}
