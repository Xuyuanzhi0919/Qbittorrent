import { curves } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ConnectionManager } from '../service/ConnectionManager';
import { QbittorrentService } from '../service/QbittorrentService';
import { ServerConfig } from '../model/ServerConfig';
import { ServerPreferences } from '../model/ServerPreferences';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';
import { FloatingBottomSheet, CenterAlertDialog } from '../components/ModalContainer';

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
  @State @Watch('onAnySheetChanged') showServerPrefsSheet: boolean = false;
  @State serverPrefsSummary: string = '定时限速排期 · 默认保存路径';
  @State isLoadingServerPrefs: boolean = false;
  @State isSavingServerPrefs: boolean = false;
  @State prefSchedulerEnabled: boolean = false;
  @State prefSchedulerDays: number = 0;
  @State prefFromHourInput: string = '8';
  @State prefToHourInput: string = '23';
  @State prefAltDlKbsInput: string = '512';
  @State prefAltUlKbsInput: string = '128';
  @State prefSavePathInput: string = '';
  @State prefMaxActiveDlInput: string = '3';
  @State prefsIconTick: number = 0;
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
      this.serverPrefsSummary = '定时限速排期 · 默认保存路径';
      return;
    }
    const appVer: string = await this.service.getVersion();
    const apiVer: string = await this.service.getWebApiVersion();
    this.serverVersion = appVer.trim();
    this.webApiVersion = apiVer.trim();
    const prefs: ServerPreferences | null = await this.service.fetchServerPreferences();
    if (prefs !== null) {
      this.applyLoadedServerPrefs(prefs);
    }
  }

  private applyLoadedServerPrefs(prefs: ServerPreferences): void {
    this.prefSchedulerEnabled = prefs.scheduler_enabled;
    this.prefSchedulerDays = prefs.scheduler_days <= 2 ? prefs.scheduler_days : 0;
    this.prefFromHourInput = prefs.schedule_from_hour.toString();
    this.prefToHourInput = prefs.schedule_to_hour.toString();
    this.prefAltDlKbsInput = prefs.alt_dl_limit > 0 ? Math.round(prefs.alt_dl_limit / 1024).toString() : '0';
    this.prefAltUlKbsInput = prefs.alt_up_limit > 0 ? Math.round(prefs.alt_up_limit / 1024).toString() : '0';
    this.prefSavePathInput = prefs.save_path;
    this.prefMaxActiveDlInput = prefs.max_active_downloads.toString();
    this.serverPrefsSummary = prefs.getScheduleSummary();
  }

  private async openServerPrefsSheet(): Promise<void> {
    if (!this.isConnected) {
      this.showActionMessage('请先连接 qBittorrent 服务器');
      return;
    }
    this.showServerPrefsSheet = true;
    this.isLoadingServerPrefs = true;
    const prefs: ServerPreferences | null = await this.service.fetchServerPreferences();
    this.isLoadingServerPrefs = false;
    if (prefs !== null) {
      this.applyLoadedServerPrefs(prefs);
    }
  }

  private parseClampedInt(raw: string, min: number, max: number, fallback: number): number {
    const parsed: number = parseInt(raw.trim());
    if (isNaN(parsed)) {
      return fallback;
    }
    if (parsed < min) {
      return min;
    }
    if (parsed > max) {
      return max;
    }
    return parsed;
  }

  private async handleSaveServerPrefs(): Promise<void> {
    if (this.isSavingServerPrefs) {
      return;
    }
    this.triggerHaptic();
    const fromHour: number = this.parseClampedInt(this.prefFromHourInput, 0, 23, 8);
    const toHour: number = this.parseClampedInt(this.prefToHourInput, 0, 23, 23);
    const altDlKbs: number = this.parseClampedInt(this.prefAltDlKbsInput, 0, 1048576, 0);
    const altUlKbs: number = this.parseClampedInt(this.prefAltUlKbsInput, 0, 1048576, 0);
    const maxActiveDl: number = this.parseClampedInt(this.prefMaxActiveDlInput, -1, 500, 3);

    const patch: Record<string, Object> = {
      'scheduler_enabled': this.prefSchedulerEnabled,
      'scheduler_days': this.prefSchedulerDays,
      'schedule_from_hour': fromHour,
      'schedule_from_min': 0,
      'schedule_to_hour': toHour,
      'schedule_to_min': 0,
      'alt_dl_limit': altDlKbs * 1024,
      'alt_up_limit': altUlKbs * 1024,
      'max_active_downloads': maxActiveDl
    };
    const trimmedPath: string = this.prefSavePathInput.trim();
    if (trimmedPath.length > 0) {
      patch['save_path'] = trimmedPath;
    }

    this.isSavingServerPrefs = true;
    const ok: boolean = await this.service.updateServerPreferences(patch);
    this.isSavingServerPrefs = false;
    if (ok) {
      this.showServerPrefsSheet = false;
      const latest: ServerPreferences | null = await this.service.fetchServerPreferences();
      if (latest !== null) {
        this.applyLoadedServerPrefs(latest);
      }
      this.showActionMessage('服务端参数已保存');
    } else {
      this.showActionMessage('保存服务端参数失败');
    }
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
    AppStorage.setOrCreate('showRootTabBar', !this.showDisconnectConfirm && !this.showServerListSheet && !this.showServerPrefsSheet);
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
      .blur(this.showDisconnectConfirm || this.showServerListSheet || this.showServerPrefsSheet ? 16 : 0)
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
      if (this.showServerPrefsSheet) {
        this.serverPrefsSheet()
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

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('服务端参数与定时限速', this.serverPrefsSummary, $r('sys.symbol.slider_horizontal_2'), this.prefsIconTick, () => {
        this.prefsIconTick += 1;
        this.openServerPrefsSheet();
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
    Text(`TorrentPilot v1.3.0 · qB ${this.serverVersion || '--'} · API ${this.webApiVersion || '--'}`)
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
    CenterAlertDialog({
      iconResource: $r('sys.symbol.power'),
      iconColor: $r('app.color.error_color'),
      iconBgColor: $r('app.color.dashboard_surface_danger'),
      onDismiss: () => {
        if (!this.isDisconnecting) {
          this.showDisconnectConfirm = false;
        }
      }
    }) {
      Column({ space: 6 }) {
        Text('断开服务器')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('将断开当前 qBittorrent 连接，并返回服务器配置页。')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({ width: 1, color: $r('app.color.dashboard_border') })
          .borderRadius(999)
          .enabled(!this.isDisconnecting)
          .onClick(() => {
            this.showDisconnectConfirm = false;
          })

        Button(this.isDisconnecting ? '断开中…' : '确认断开')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.error_color'))
          .borderRadius(999)
          .enabled(!this.isDisconnecting)
          .onClick(() => {
            this.handleDisconnect();
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
  }

  @Builder
  serverListSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSwitchingServer) {
          this.showServerListSheet = false;
        }
      }
    }) {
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
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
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
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
              .borderRadius(16)
            }, (srv: ServerConfig) => srv.id)
          }
          .width('100%')
        }
      }
      .width('100%')
    }
  }

  @Builder
  serverPrefsSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingServerPrefs) {
          this.showServerPrefsSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('服务端参数与定时限速')
              .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text('基于 qBittorrent app/preferences 实时同步')
              .fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Text('关闭')
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => {
              if (!this.isSavingServerPrefs) {
                this.showServerPrefsSheet = false;
              }
            })
        }.width('100%')

        if (this.isLoadingServerPrefs) {
          Row({ space: 8 }) {
            LoadingProgress().width(22).height(22).color($r('app.color.accent_color'))
            Text('正在读取服务端配置…').fontSize(13).fontColor($r('app.color.text_secondary'))
          }
          .width('100%').justifyContent(FlexAlign.Center).padding({ top: 24, bottom: 24 })
        } else {
          Scroll() {
            Column({ space: 12 }) {
              // Scheduler master toggle
              Row() {
                Column({ space: 2 }) {
                  Text('启用定时限速排期')
                    .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  Text('按设定周期与时段自动切换备用限速')
                    .fontSize(11).fontColor($r('app.color.text_secondary'))
                }
                .alignItems(HorizontalAlign.Start).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.prefSchedulerEnabled })
                  .selectedColor($r('app.color.accent_color'))
                  .onChange((val: boolean) => {
                    this.prefSchedulerEnabled = val;
                  })
              }
              .width('100%').padding(12)
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
              .borderRadius(14)

              // Schedule days chips
              Row({ space: 8 }) {
                ForEach([0, 1, 2], (dayCode: number) => {
                  Text(ServerPreferences.formatSchedulerDays(dayCode))
                    .layoutWeight(1)
                    .textAlign(TextAlign.Center)
                    .fontSize(12)
                    .fontWeight(this.prefSchedulerDays === dayCode ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(this.prefSchedulerDays === dayCode ? $r('app.color.tab_active_fg') : $r('app.color.text_primary'))
                    .padding({ top: 8, bottom: 8 })
                    .backgroundColor(this.prefSchedulerDays === dayCode ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                    .border({ width: 1, color: this.prefSchedulerDays === dayCode ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
                    .borderRadius(12)
                    .onClick(() => {
                      this.triggerHaptic();
                      this.prefSchedulerDays = dayCode;
                    })
                }, (dayCode: number) => `${dayCode}`)
              }.width('100%')

              // Time range inputs
              Row({ space: 10 }) {
                Column({ space: 4 }) {
                  Text('开始时段（0-23 点）').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                  TextInput({ placeholder: '8', text: this.prefFromHourInput })
                    .type(InputType.Number).height(42).fontColor($r('app.color.text_primary'))
                    .backgroundColor($r('app.color.modal_input_bg'))
                    .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                    .onChange((v: string) => { this.prefFromHourInput = v; })
                }.layoutWeight(1)

                Column({ space: 4 }) {
                  Text('结束时段（0-23 点）').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                  TextInput({ placeholder: '23', text: this.prefToHourInput })
                    .type(InputType.Number).height(42).fontColor($r('app.color.text_primary'))
                    .backgroundColor($r('app.color.modal_input_bg'))
                    .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                    .onChange((v: string) => { this.prefToHourInput = v; })
                }.layoutWeight(1)
              }.width('100%')

              // Alt speed limits
              Row({ space: 10 }) {
                Column({ space: 4 }) {
                  Text('备用下载限速 (KB/s)').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                  TextInput({ placeholder: '0 = 不限', text: this.prefAltDlKbsInput })
                    .type(InputType.Number).height(42).fontColor($r('app.color.text_primary'))
                    .backgroundColor($r('app.color.modal_input_bg'))
                    .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                    .onChange((v: string) => { this.prefAltDlKbsInput = v; })
                }.layoutWeight(1)

                Column({ space: 4 }) {
                  Text('备用上传限速 (KB/s)').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                  TextInput({ placeholder: '0 = 不限', text: this.prefAltUlKbsInput })
                    .type(InputType.Number).height(42).fontColor($r('app.color.text_primary'))
                    .backgroundColor($r('app.color.modal_input_bg'))
                    .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                    .onChange((v: string) => { this.prefAltUlKbsInput = v; })
                }.layoutWeight(1)
              }.width('100%')

              // Default save path & max active downloads
              Column({ space: 4 }) {
                Text('服务端默认保存路径').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                TextInput({ placeholder: '/downloads', text: this.prefSavePathInput })
                  .height(42).fontColor($r('app.color.text_primary'))
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                  .onChange((v: string) => { this.prefSavePathInput = v; })
              }.width('100%')

              Column({ space: 4 }) {
                Text('最大同时下载任务数（-1 表示不限）').fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                TextInput({ placeholder: '3', text: this.prefMaxActiveDlInput })
                  .type(InputType.Number).height(42).fontColor($r('app.color.text_primary'))
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                  .onChange((v: string) => { this.prefMaxActiveDlInput = v; })
              }.width('100%')
            }
            .width('100%')
          }
          .constraintSize({ maxHeight: 380 })
          .scrollBar(BarState.Off)

          Button(this.isSavingServerPrefs ? '保存中…' : '同步保存到服务端')
            .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(999)
            .enabled(!this.isSavingServerPrefs)
            .onClick(() => {
              this.handleSaveServerPrefs();
            })
        }
      }
      .width('100%')
    }
  }
}
