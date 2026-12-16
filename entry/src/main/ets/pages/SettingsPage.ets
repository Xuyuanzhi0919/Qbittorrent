import { ConnectionManager } from '../service/ConnectionManager';
import { QbittorrentService } from '../service/QbittorrentService';
import { ServerConfig } from '../model/ServerConfig';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';
import { DemoDataProvider } from '../mock/DemoDataProvider';

@Component
export struct SettingsPage {
  private connectionManager: ConnectionManager = AppService.getConnectionManager();
  private service: QbittorrentService = AppService.getService();
  @StorageLink('isConnected') @Watch('onConnectionStateChanged') isConnected: boolean = false;
  @StorageLink('guestMode') @Watch('onConnectionStateChanged') guestMode: boolean = false;
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @State serverUrl: string = '';
  @State serverUsername: string = '';
  @State serverVersion: string = '';
  @State webApiVersion: string = '';
  @State pollingInterval: number = AppConstants.DEFAULT_POLLING_INTERVAL;
  @State isDisconnecting: boolean = false;
  @State actionMessage: string = '';
  @State @Watch('onAnySheetChanged') showDisconnectConfirm: boolean = false;
  @State @Watch('onAnySheetChanged') showServerListSheet: boolean = false;
  @State savedServers: ServerConfig[] = [];
  @State isSwitchingServer: boolean = false;
  private actionMessageTimer: number = -1;
  private readonly pollingOptions: number[] = [1000, 2000, 5000, 10000];

  async aboutToAppear(): Promise<void> {
    this.syncConnectionDisplay();
    const store: PreferencesStore = PreferencesStore.getInstance();
    this.pollingInterval = await store.loadPollingInterval();
    AppStorage.setOrCreate('pollingInterval', this.pollingInterval);
    this.savedServers = await this.connectionManager.refreshSavedServers();
    await this.loadServerVersions();
  }

  private onConnectionStateChanged(): void {
    this.syncConnectionDisplay();
    this.loadServerVersions();
  }

  private syncConnectionDisplay(): void {
    if (this.guestMode) {
      this.serverUrl = DemoDataProvider.getServerUrl();
      this.serverUsername = DemoDataProvider.getUsername();
      this.serverVersion = 'Demo';
      this.webApiVersion = 'WebUI API v2';
      return;
    }
    const config = this.connectionManager.serverConfig;
    if (config !== null) {
      this.serverUrl = config.url;
      this.serverUsername = config.username;
    } else {
      this.serverUrl = '';
      this.serverUsername = '';
    }
  }

  private async loadServerVersions(): Promise<void> {
    if (this.guestMode || !this.isConnected) {
      if (!this.guestMode) {
        this.serverVersion = '';
        this.webApiVersion = '';
      }
      return;
    }
    const appVer: string = await this.service.getVersion();
    const apiVer: string = await this.service.getWebApiVersion();
    this.serverVersion = appVer.trim();
    this.webApiVersion = apiVer.trim();
  }

  aboutToDisappear(): void {
    if (this.actionMessageTimer !== -1) {
      clearTimeout(this.actionMessageTimer);
      this.actionMessageTimer = -1;
    }
    AppStorage.setOrCreate('showRootTabBar', true);
  }

  private onAnySheetChanged(): void {
    AppStorage.setOrCreate('showRootTabBar', !this.showDisconnectConfirm && !this.showServerListSheet);
  }

  private async handleSwitchServer(serverId: string): Promise<void> {
    if (this.isSwitchingServer) {
      return;
    }
    this.isSwitchingServer = true;
    const result = await this.connectionManager.switchServer(serverId);
    this.isSwitchingServer = false;
    if (result.success) {
      await this.service.bootstrapAfterConnect();
      this.guestMode = false;
      this.isConnected = true;
      this.showServerListSheet = false;
      this.syncConnectionDisplay();
      await this.loadServerVersions();
      this.showActionMessage('已切换服务器');
    } else {
      this.showActionMessage(result.error || '切换服务器失败');
    }
  }

  private async handleDeleteServer(serverId: string): Promise<void> {
    await this.connectionManager.deleteSavedServer(serverId);
    this.savedServers = await this.connectionManager.refreshSavedServers();
    this.isConnected = this.connectionManager.isConnected;
    this.showActionMessage('已移除服务器');
  }

  private async handleDisconnect(): Promise<void> {
    if (this.isDisconnecting) {
      return;
    }
    this.isDisconnecting = true;
    try {
      this.service.stopPolling();
      this.service.resetSyncCache();
      await this.connectionManager.disconnect();
      this.isConnected = false;
    } finally {
      this.isDisconnecting = false;
      this.showDisconnectConfirm = false;
    }
  }

  private exitGuestMode(): void {
    this.guestMode = false;
    this.showDisconnectConfirm = false;
    AppStorage.setOrCreate('currentTabIndex', 0);
    AppService.getNavPathStack().clear();
  }

  private async savePollingInterval(interval: number): Promise<void> {
    this.pollingInterval = interval;
    AppStorage.setOrCreate('pollingInterval', interval);
    const store: PreferencesStore = PreferencesStore.getInstance();
    await store.savePollingInterval(interval);
    this.showActionMessage(`已切换为 ${Math.floor(interval / 1000)} 秒刷新`);
  }

  private openServerConfig(): void {
    AppService.pushPage('ServerConfig');
  }

  private getPollingLabel(): string {
    return `${Math.floor(this.pollingInterval / 1000)} 秒`;
  }

  private getServerAddressText(): string {
    if (this.serverUrl.trim().length > 0) {
      return this.serverUrl;
    }
    return this.guestMode ? DemoDataProvider.getServerUrl() : '未配置';
  }

  private getAccountText(): string {
    if (this.serverUsername.trim().length > 0) {
      return this.serverUsername;
    }
    return this.guestMode ? DemoDataProvider.getUsername() : '未配置';
  }

  private showActionMessage(message: string): void {
    this.actionMessage = message;
    if (this.actionMessageTimer !== -1) {
      clearTimeout(this.actionMessageTimer);
    }
    this.actionMessageTimer = setTimeout(() => {
      this.actionMessage = '';
      this.actionMessageTimer = -1;
    }, 2200);
  }

  private getStatusColor(): Resource {
    if (this.guestMode) {
      return $r('app.color.accent_color');
    }
    return this.isConnected ? $r('app.color.success_color') : $r('app.color.error_color');
  }

  private getStatusText(): string {
    if (this.guestMode) {
      return '示例体验';
    }
    return this.isConnected ? '已连接' : '未连接';
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 12 }) {
          if (this.actionMessage.length > 0) {
            this.actionBanner()
          }

          this.headerSection()

          this.statusCard()

          this.pollingGroup()
          this.aboutGroup()
          this.disconnectArea()
          if (!this.guestMode) {
            this.toolsGroup()
          }
          Blank().height(this.rootTabBarReserveHeight + 14)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 56 })
      }
      .align(Alignment.Top).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .blur(this.showDisconnectConfirm || this.showServerListSheet ? 16 : 0)
      .animation({ duration: 220, curve: Curve.EaseOut })

      if (this.showDisconnectConfirm) {
        this.disconnectConfirmDialog()
      }
      if (this.showServerListSheet) {
        this.serverListSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }

  @Builder
  actionBanner() {
    Row() {
      Text(this.actionMessage)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Blank()
      Text('关闭')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.accent_color'))
        .onClick(() => {
          this.actionMessage = '';
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.card_background'))
    .backdropBlur(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  headerSection() {
    Row() {
      Text('我的').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      Blank()
      Row({ space: 6 }) {
        if (this.isConnected) {
          Image($r('app.media.tp_online')).width(8).height(8)
        } else {
          Circle().width(8).height(8).fill(this.getStatusColor())
        }
        Text(this.getStatusText()).fontSize(12).fontColor($r('app.color.text_primary'))
      }
      .height(28).padding({ left: 12, right: 12 }).backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
    }
    .width('100%').height(37)
  }

  @Builder
  statusCard() {
    Row({ space: 12 }) {
      Row() {
        Image($r('app.media.tp_profile')).width(22).height(22)
      }
      .width(48).height(48).justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(16)
      Column({ space: 3 }) {
        Text('qBittorrent 账户').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(`${this.getAccountText()} · ${this.getServerAddressText().replace(/^https?:\/\//, '')}`)
          .fontSize(12).fontColor($r('app.color.text_secondary'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .onClick(() => { this.openServerConfig(); })
      Text('管理').fontSize(12).fontColor($r('app.color.accent_color'))
        .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 }).onClick(() => {
        if (this.guestMode) {
          this.openServerConfig();
          return;
        }
        this.connectionManager.refreshSavedServers().then((list: ServerConfig[]) => {
          this.savedServers = list;
          this.showServerListSheet = true;
        });
      })
    }
    .width('100%').padding(16).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  settingsRow(label: string, value: string, icon: Resource, action: () => void) {
    Row({ space: 12 }) {
      Row() {
        SymbolGlyph(icon)
          .fontSize(16)
          .fontColor([$r('app.color.accent_color')])
      }
      .width(28)
      .height(28)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.dashboard_surface_info'))
      .borderRadius(999)

      Column({ space: 3 }) {
        Text(label)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
        Text(value)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.tab_inactive_fg')])
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .onClick(action)
  }

  @Builder
  pollingGroup() {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 3 }) {
          Text('数据刷新间隔').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Text('实时作用于仪表盘、列表与详情页').fontSize(11).fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text(this.getPollingLabel()).fontSize(13).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.accent_color'))
      }
      Row({ space: 8 }) {
        ForEach(this.pollingOptions, (ms: number) => {
          Text(`${Math.floor(ms / 1000)}s`).fontSize(12).fontWeight(FontWeight.Bold)
            .fontColor(this.pollingInterval === ms ? Color.White : $r('app.color.text_secondary'))
            .height(32).layoutWeight(1).textAlign(TextAlign.Center).borderRadius(99)
            .backgroundColor(this.pollingInterval === ms ? $r('app.color.accent_color') : $r('app.color.dashboard_surface_muted'))
            .onClick(() => { this.savePollingInterval(ms); })
        }, (ms: number) => ms.toString())
      }
    }
    .width('100%').padding(16).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  toolsGroup() {
    Column() {
      this.settingsRow('RSS 订阅管理', '自动追更与一键推送', $r('sys.symbol.link'), () => {
        AppService.pushPage('RssFeeds');
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 52 })

      this.settingsRow('内置种子搜索', '调用服务端搜索插件', $r('sys.symbol.magnifyingglass'), () => {
        AppService.pushPage('TorrentSearch');
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.card_background'))
    .backdropBlur(22)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .borderRadius(24)
    .clip(true)
  }

  @Builder
  aboutGroup() {
    Column({ space: 12 }) {
      this.infoRow('应用版本', 'v1.0.2')
      this.infoRow('qBittorrent 版本', this.serverVersion || '--')
      this.infoRow('WebUI API', this.webApiVersion || '--')
    }
    .width('100%').padding(16).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label).fontSize(13).fontColor($r('app.color.text_primary'))
      Blank()
      Text(value).fontSize(13).fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
  }

  @Builder
  disconnectArea() {
    Text(this.guestMode ? '退出示例体验' : (this.isDisconnecting ? '断开中…' : '断开当前服务器'))
      .width('100%').height(45).textAlign(TextAlign.Center).fontSize(14).fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.error_color')).backgroundColor($r('app.color.error_bg')).borderRadius(99)
    .onClick(() => {
      if (this.isDisconnecting) {
        return;
      }
      if (this.guestMode) {
        this.exitGuestMode();
        return;
      }
      this.showDisconnectConfirm = true;
    })
  }

  @Builder
  disconnectConfirmDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => {
          if (!this.isDisconnecting) {
            this.showDisconnectConfirm = false;
          }
        })

      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text('断开服务器')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('将断开当前 qBittorrent 连接，并返回服务器配置页。')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Row({ space: 10 }) {
          Button('取消')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.dashboard_surface_muted'))
            .borderRadius(999)
            .enabled(!this.isDisconnecting)
            .onClick(() => {
              this.showDisconnectConfirm = false;
            })

          Button(this.isDisconnecting ? '断开中…' : '确认断开')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.error_color'))
            .borderRadius(999)
            .enabled(!this.isDisconnecting)
            .onClick(() => {
              this.handleDisconnect();
            })
        }
        .width('100%')
      }
      .width(290)
      .padding(20)
      .backgroundColor($r('app.color.card_background'))
      .borderRadius(24)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  serverListSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => {
          if (!this.isSwitchingServer) {
            this.showServerListSheet = false;
          }
        })

      Column({ space: 14 }) {
        Row() {
          Text('已保存的服务器')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Text('+ 添加')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent_color'))
            .onClick(() => {
              this.showServerListSheet = false;
              this.openServerConfig();
            })
        }
        .width('100%')

        if (this.savedServers.length === 0) {
          Text('暂无已保存的服务器')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .padding({ top: 16, bottom: 16 })
        } else {
          Column({ space: 8 }) {
            ForEach(this.savedServers, (srv: ServerConfig) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(srv.getDisplayName())
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${srv.url} · ${srv.username || 'API Key'}`)
                    .fontSize(11)
                    .fontColor($r('app.color.text_secondary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                .onClick(() => {
                  this.handleSwitchServer(srv.id);
                })

                if (this.connectionManager.serverConfig?.id === srv.id && this.isConnected) {
                  Text('当前')
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.success_color'))
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .backgroundColor($r('app.color.dashboard_surface_success'))
                    .borderRadius(999)
                } else {
                  Text('切换')
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.accent_color'))
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .backgroundColor($r('app.color.dashboard_surface_info'))
                    .borderRadius(999)
                    .onClick(() => {
                      this.handleSwitchServer(srv.id);
                    })
                }

                Text('删除')
                  .fontSize(11)
                  .fontColor($r('app.color.error_color'))
                  .padding({ left: 6, right: 6, top: 4, bottom: 4 })
                  .onClick(() => {
                    this.handleDeleteServer(srv.id);
                  })
              }
              .width('100%')
              .padding(12)
              .backgroundColor($r('app.color.dashboard_surface_soft'))
              .borderRadius(14)
            }, (srv: ServerConfig) => srv.id)
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 18, bottom: 38 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 })
    }
    .width('100%')
    .height('100%')
  }
}
