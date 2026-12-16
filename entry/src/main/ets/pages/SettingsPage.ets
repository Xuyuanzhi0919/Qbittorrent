import { curves } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConnectionManager } from '../service/ConnectionManager';
import { QbittorrentService } from '../service/QbittorrentService';
import { ServerConfig } from '../model/ServerConfig';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';

@Component
export struct SettingsPage {
  private connectionManager: ConnectionManager = AppService.getConnectionManager();
  private service: QbittorrentService = AppService.getService();
  @StorageLink('isConnected') @Watch('onConnectionStateChanged') isConnected: boolean = false;
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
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
  @State pollingBarWidth: number = 0;
  @State themeBarWidth: number = 0;
  @State themeModeIndex: number = 0; // 0 = 跟随系统, 1 = 浅色, 2 = 深色
  @State pingMs: number = -1;
  @State isPinging: boolean = false;
  @State rssIconTick: number = 0;
  @State searchIconTick: number = 0;
  @State ambientBreath: boolean = false;
  @State card1Opacity: number = 0;
  @State card1OffsetY: number = 14;
  @State card2Opacity: number = 0;
  @State card2OffsetY: number = 20;
  @State card3Opacity: number = 0;
  @State card3OffsetY: number = 26;
  private actionMessageTimer: number = -1;
  private entranceTimers: number[] = [];
  private readonly pollingOptions: number[] = [1000, 2000, 5000, 10000];
  private readonly themeLabels: string[] = ['跟随系统', '浅色', '深色'];

  async aboutToAppear(): Promise<void> {
    this.syncConnectionDisplay();
    this.playEntranceMotion();
    const store: PreferencesStore = PreferencesStore.getInstance();
    this.pollingInterval = await store.loadPollingInterval();
    AppStorage.setOrCreate('pollingInterval', this.pollingInterval);
    this.savedServers = await this.connectionManager.refreshSavedServers();
    await this.loadServerVersions();
  }

  private playEntranceMotion(): void {
    const uiContext = this.getUIContext();
    uiContext.animateTo({ curve: curves.springMotion(0.38, 0.82) }, () => {
      this.card1Opacity = 1;
      this.card1OffsetY = 0;
    });
    this.entranceTimers.push(setTimeout(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.40, 0.84) }, () => {
        this.card2Opacity = 1;
        this.card2OffsetY = 0;
      });
    }, 55));
    this.entranceTimers.push(setTimeout(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.42, 0.84) }, () => {
        this.card3Opacity = 1;
        this.card3OffsetY = 0;
      });
    }, 110));
    this.entranceTimers.push(setTimeout(() => {
      this.ambientBreath = true;
    }, 160));
  }

  private applyThemeMode(index: number): void {
    this.triggerHaptic();
    this.themeModeIndex = index;
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext) {
        const mode: ConfigurationConstant.ColorMode = index === 1
          ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
          : (index === 2
            ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
            : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
        hostContext.getApplicationContext().setColorMode(mode);
      }
    } catch (_err) {
      // Ignore on unsupported runtime
    }
  }

  private async handlePingServer(): Promise<void> {
    if (!this.isConnected || this.isPinging) {
      return;
    }
    this.triggerHaptic();
    this.isPinging = true;
    const start: number = Date.now();
    const ver: string = await this.service.getVersion();
    const elapsed: number = Math.max(1, Date.now() - start);
    this.isPinging = false;
    if (ver.trim().length > 0) {
      this.pingMs = elapsed;
      this.serverVersion = ver.trim();
      this.showActionMessage(`节点响应 ${elapsed} ms`);
    } else {
      this.pingMs = -1;
      this.showActionMessage('节点暂无响应');
    }
  }

  private triggerHaptic(): void {
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: 'haptic.effect.soft', count: 1 },
        { usage: 'touch' }
      ).catch((_err: BusinessError) => {
        // Ignore on unsupported devices
      });
    } catch (_err) {
      // Ignore
    }
  }

  private getSelectedPollingIndex(): number {
    const idx: number = this.pollingOptions.indexOf(this.pollingInterval);
    return idx >= 0 ? idx : 2;
  }

  private onConnectionStateChanged(): void {
    this.syncConnectionDisplay();
    this.loadServerVersions();
  }

  private syncConnectionDisplay(): void {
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
    if (!this.isConnected) {
      this.serverVersion = '';
      this.webApiVersion = '';
      return;
    }
    const appVer: string = await this.service.getVersion();
    const apiVer: string = await this.service.getWebApiVersion();
    this.serverVersion = appVer.trim();
    this.webApiVersion = apiVer.trim();
  }

  aboutToDisappear(): void {
    for (const id of this.entranceTimers) {
      clearTimeout(id);
    }
    this.entranceTimers = [];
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
    return '未配置';
  }

  private getAccountText(): string {
    if (this.serverUsername.trim().length > 0) {
      return this.serverUsername;
    }
    return '未配置';
  }

  private showActionMessage(message: string): void {
    this.actionMessage = message;
    if (this.actionMessageTimer !== -1) {
      clearTimeout(this.actionMessageTimer);
    }
    this.actionMessageTimer = setTimeout(() => {
      this.actionMessage = '';
      this.actionMessageTimer = -1;
    }, 1800);
  }

  private getStatusColor(): Resource {
    return this.isConnected ? $r('app.color.success_color') : $r('app.color.error_color');
  }

  private getStatusText(): string {
    return this.isConnected ? '已连接' : '未连接';
  }

  @Builder
  private ambientPageBackground() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 165,
          colors: [
            [$r('app.color.page_gradient_top'), 0],
            [$r('app.color.page_gradient_mid'), 0.24],
            [$r('app.color.page_background'), 0.65]
          ]
        })

      Row()
        .width(240)
        .height(240)
        .borderRadius(120)
        .backgroundColor($r('app.color.login_decor_primary'))
        .opacity(this.ambientBreath ? 0.50 : 0.26)
        .scale({ x: this.ambientBreath ? 1.10 : 0.94, y: this.ambientBreath ? 1.10 : 0.94 })
        .blur(74)
        .position({ x: '50%', y: -65 })
        .animation({
          duration: 4400,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      this.ambientPageBackground()

      Scroll() {
        Column({ space: 14 }) {
          this.headerSection()

          this.statusCard()

          this.toolsGroup()
          this.preferencesGroup()
          this.disconnectArea()
          this.quietFooterInfo()
          Blank().height(this.rootTabBarReserveHeight + 14)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.topAvoidHeight + 10 })
      }
      .align(Alignment.Top).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .blur(this.showDisconnectConfirm || this.showServerListSheet ? 16 : 0)
      .animation({ duration: 220, curve: Curve.EaseOut })

      // Subtle non-intrusive floating toast capsule (never pushes layout)
      if (this.actionMessage.length > 0) {
        this.subtleToast()
      }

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
  subtleToast() {
    Row({ space: 6 }) {
      Row()
        .width(6).height(6).borderRadius(3)
        .backgroundColor($r('app.color.accent_color'))
      Text(this.actionMessage)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
    }
    .padding({ left: 12, right: 14, top: 7, bottom: 7 })
    .margin({ top: this.topAvoidHeight + 8 })
    .borderRadius(999)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, {
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1.0
    })
    .border({ width: 1, color: $r('app.color.glass_border') })
    .shadow({ radius: 14, color: '#140F1729', offsetY: 4 })
    .transition(
      TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut })
        .combine(TransitionEffect.translate({ y: -10 }))
    )
    .onClick(() => {
      this.actionMessage = '';
    })
  }

  @Builder
  headerSection() {
    Row() {
      Text('我的').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).letterSpacing(-0.4)
      Blank()
      Row({ space: 6 }) {
        if (this.isPinging) {
          LoadingProgress().width(12).height(12).color($r('app.color.accent_color'))
        } else if (this.isConnected) {
          Row()
            .width(7).height(7).borderRadius(3.5)
            .backgroundColor($r('app.color.success_color'))
            .opacity(this.ambientBreath ? 1 : 0.45)
            .animation({ duration: 1500, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate })
        } else {
          Row().width(7).height(7).borderRadius(3.5).backgroundColor(this.getStatusColor())
        }
        Text(this.isConnected && this.pingMs > 0 ? `${this.pingMs} ms` : this.getStatusText())
          .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
      }
      .height(28).padding({ left: 11, right: 11 }).backgroundColor($r('app.color.card_background')).borderRadius(999)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick(() => { this.handlePingServer(); })
    }
    .width('100%').height(38)
    .opacity(this.card1Opacity)
    .translate({ y: this.card1OffsetY })
  }

  @Builder
  statusCard() {
    Row({ space: 12 }) {
      Row() {
        SymbolGlyph($r('sys.symbol.person'))
          .fontSize(22)
          .fontColor([Color.White])
      }
      .width(46).height(46).justifyContent(FlexAlign.Center)
      .linearGradient({ angle: 135, colors: [['#0A59F7', 0], ['#3B82F6', 1]] })
      .borderRadius(15)
      .shadow({ radius: 12, color: '#300A59F7', offsetY: 4 })
      Column({ space: 2 }) {
        Text(this.getAccountText()).fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(this.getServerAddressText().replace(/^https?:\/\//, ''))
          .fontSize(12).fontColor($r('app.color.text_hint'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .onClick(() => {
        this.triggerHaptic();
        this.openServerConfig();
      })
      Text('切换节点').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
        .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .onClick(() => {
        this.triggerHaptic();
        this.connectionManager.refreshSavedServers().then((list: ServerConfig[]) => {
          this.savedServers = list;
          this.showServerListSheet = true;
        });
      })
    }
    .width('100%').padding(16).backgroundColor($r('app.color.card_background')).borderRadius(22)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .shadow({ radius: 14, color: $r('app.color.dashboard_shadow'), offsetY: 5 })
    .opacity(this.card1Opacity)
    .translate({ y: this.card1OffsetY })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  settingsRow(title: string, subtitle: string, icon: Resource, tick: number, action: () => void) {
    Row({ space: 12 }) {
      Row() {
        SymbolGlyph(icon)
          .fontSize(16)
          .fontColor([$r('app.color.accent_color')])
          .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), tick)
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.dashboard_surface_info'))
      .borderRadius(10)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(subtitle)
          .fontSize(11)
          .fontColor($r('app.color.text_hint'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([$r('app.color.text_hint')])
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .onClick(() => {
      this.triggerHaptic();
      action();
    })
  }

  @Builder
  toolsGroup() {
    Column() {
      this.settingsRow('RSS 自动追更', '订阅源与关键词规则', $r('sys.symbol.link'), this.rssIconTick, () => {
        this.rssIconTick += 1;
        AppService.pushPage('RssFeeds');
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('内置种子搜索', '服务端搜索插件', $r('sys.symbol.magnifyingglass'), this.searchIconTick, () => {
        this.searchIconTick += 1;
        AppService.pushPage('TorrentSearch');
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.card_background'))
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .borderRadius(22)
    .clip(true)
    .opacity(this.card2Opacity)
    .translate({ y: this.card2OffsetY })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  preferencesGroup() {
    Column({ space: 14 }) {
      // Appearance mode switcher (HarmonyOS native setColorMode)
      Column({ space: 8 }) {
        Row() {
          Text('外观主题').fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Blank()
          Text(this.themeLabels[this.themeModeIndex]).fontSize(11).fontColor($r('app.color.text_hint'))
        }.width('100%')

        Stack({ alignContent: Alignment.Start }) {
          if (this.themeBarWidth > 0) {
            Row()
              .width((this.themeBarWidth - 8) / 3)
              .height(30)
              .borderRadius(99)
              .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
              .shadow({ radius: 8, color: '#2B0A59F7', offsetY: 2 })
              .translate({ x: this.themeModeIndex * ((this.themeBarWidth - 8) / 3) })
              .animation({ curve: curves.springMotion(0.32, 0.78) })
          }
          Row() {
            ForEach(this.themeLabels, (label: string, idx: number) => {
              Text(label).fontSize(12).fontWeight(FontWeight.Medium)
                .fontColor(this.themeModeIndex === idx ? Color.White : $r('app.color.text_secondary'))
                .height(30).layoutWeight(1).textAlign(TextAlign.Center).borderRadius(99)
                .animation({ duration: 200, curve: Curve.FastOutSlowIn })
                .onClick(() => { this.applyThemeMode(idx); })
            }, (label: string) => label)
          }.width('100%')
        }
        .width('100%').height(38).padding(4).borderRadius(99)
        .backgroundColor($r('app.color.dashboard_surface_muted'))
        .onAreaChange((_old: Area, area: Area) => {
          this.themeBarWidth = area.width as number;
        })
      }

      Divider().color($r('app.color.dashboard_border_soft'))

      // Polling interval switcher
      Column({ space: 8 }) {
        Row() {
          Text('刷新间隔').fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Blank()
          Text(this.getPollingLabel()).fontSize(11).fontColor($r('app.color.text_hint'))
        }.width('100%')

        Stack({ alignContent: Alignment.Start }) {
          if (this.pollingBarWidth > 0) {
            Row()
              .width((this.pollingBarWidth - 8) / 4)
              .height(30)
              .borderRadius(99)
              .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
              .shadow({ radius: 8, color: '#2B0A59F7', offsetY: 2 })
              .translate({ x: this.getSelectedPollingIndex() * ((this.pollingBarWidth - 8) / 4) })
              .animation({ curve: curves.springMotion(0.32, 0.78) })
          }
          Row() {
            ForEach(this.pollingOptions, (ms: number) => {
              Text(`${Math.floor(ms / 1000)}s`).fontSize(12).fontWeight(FontWeight.Medium)
                .fontColor(this.pollingInterval === ms ? Color.White : $r('app.color.text_secondary'))
                .height(30).layoutWeight(1).textAlign(TextAlign.Center).borderRadius(99)
                .animation({ duration: 200, curve: Curve.FastOutSlowIn })
                .onClick(() => {
                  this.triggerHaptic();
                  this.savePollingInterval(ms);
                })
            }, (ms: number) => ms.toString())
          }.width('100%')
        }
        .width('100%').height(38).padding(4).borderRadius(99)
        .backgroundColor($r('app.color.dashboard_surface_muted'))
        .onAreaChange((_old: Area, area: Area) => {
          this.pollingBarWidth = area.width as number;
        })
      }
    }
    .width('100%').padding(16).backgroundColor($r('app.color.card_background')).borderRadius(22)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .opacity(this.card3Opacity)
    .translate({ y: this.card3OffsetY })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  quietFooterInfo() {
    Text(`TorrentPilot v1.1.0 · qB ${this.serverVersion || '--'} · API ${this.webApiVersion || '--'}`)
      .fontSize(11)
      .fontColor($r('app.color.text_hint'))
      .opacity(0.75)
      .textAlign(TextAlign.Center)
      .width('100%')
      .padding({ top: 4 })
      .opacity(this.card3Opacity)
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
    Text(this.isDisconnecting ? '断开中…' : '断开当前服务器')
      .width('100%').height(46).textAlign(TextAlign.Center).fontSize(14).fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.error_color')).backgroundColor($r('app.color.error_bg')).borderRadius(99)
      .opacity(this.card3Opacity)
      .translate({ y: this.card3OffsetY })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
      .onClick(() => {
        if (this.isDisconnecting) {
          return;
        }
        this.triggerHaptic();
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
