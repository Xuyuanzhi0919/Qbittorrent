import { curves } from '@kit.ArkUI';
import { common, ConfigurationConstant, Want } from '@kit.AbilityKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ConnectionManager } from '../service/ConnectionManager';
import { QbittorrentService } from '../service/QbittorrentService';
import { ServerConfig } from '../model/ServerConfig';
import { ServerPreferences } from '../model/ServerPreferences';
import { ServerStatusSnapshot } from '../model/ServerStatusSnapshot';
import { DownloadHistoryRecord } from '../model/DownloadHistoryRecord';
import { ServerLogEntry, PeerLogEntry, ServerLogType } from '../model/ServerLogEntry';
import { TorrentInfo } from '../model/TorrentInfo';
import { TmdbConfig } from '../model/MediaInfo';
import { TmdbService, TmdbTestResult } from '../service/TmdbService';
import { MediaServerConfig, MediaServerType } from '../model/MediaServerModel';
import { MediaServerActionResult, MediaServerService } from '../service/MediaServerService';
import {
  PruneCandidate,
  PrunePolicy,
  PtAssetAnalyzer,
  PtSiteAsset
} from '../model/PtAssetModel';
import { FormatUtils } from '../common/utils/FormatUtils';
import {
  BatchTrackerResult,
  HealthScanReport,
  TrackerDomainSummary,
  TrackerHealthItem
} from '../model/TrackerHealth';
import { AppLockService } from '../service/AppLockService';
import { LiveDownloadService } from '../service/LiveDownloadService';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';
import {
  FloatingBottomSheet,
  CenterAlertDialog,
  TpAuroraBackdrop,
  TpBreakpoint,
  TpSegmentedControl,
  TpToastBanner,
  TpSheetHeader,
  TpDialogActions,
  TpFormField,
  TpHaptics
} from '../ui';

@Component
export struct SettingsPage {
  private connectionManager: ConnectionManager = AppService.getConnectionManager();
  private service: QbittorrentService = AppService.getService();
  @StorageLink('isConnected') @Watch('onConnectionStateChanged') isConnected: boolean = false;
  @StorageLink('openPtPruneToken') @Watch('onOpenPtPruneRequested') openPtPruneToken: number = 0;
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @StorageProp('windowBreakpoint') windowBreakpoint: string = TpBreakpoint.SM;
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
  @State @Watch('onAnySheetChanged') showFeedbackSheet: boolean = false;
  @State @Watch('onAnySheetChanged') showHistorySheet: boolean = false;
  @State @Watch('onAnySheetChanged') showServerLogsSheet: boolean = false;
  @State @Watch('onAnySheetChanged') showTrackerHealthSheet: boolean = false;
  @State @Watch('onAnySheetChanged') showTmdbConfigSheet: boolean = false;
  @State @Watch('onAnySheetChanged') showPtAssetSheet: boolean = false;
  @State @Watch('onAnySheetChanged') showMediaServerSheet: boolean = false;
  @State logsIconTick: number = 0;
  @State healthIconTick: number = 0;
  @State tmdbIconTick: number = 0;
  @State ptAssetIconTick: number = 0;
  @State mediaServerIconTick: number = 0;
  @State mediaServerSummaryText: string = 'Emby / Jellyfin / Plex 刮削与一键观影';
  @State mediaServerTypeIndex: number = 0; // 0=Emby, 1=Jellyfin, 2=Plex
  @State mediaServerUrlInput: string = '';
  @State mediaServerKeyInput: string = '';
  @State mediaServerAutoRefresh: boolean = true;
  @State mediaServerNasRootInput: string = '';
  @State mediaServerPlayBaseInput: string = '';
  @State mediaServerTestStatus: string = '';
  @State isTestingMediaServer: boolean = false;
  @State isSavingMediaServer: boolean = false;
  @State ptAssetTab: number = 0; // 0 = 站点资产, 1 = 智能清盘
  @State isLoadingPtAssets: boolean = false;
  @State ptAllTorrents: TorrentInfo[] = [];
  @State ptSiteAssets: PtSiteAsset[] = [];
  @State prunePresetIndex: number = 1; // 0 = 宽松(3天/1.0), 1 = 标准(7天/1.0), 2 = 严格(14天/2.0)
  @State pruneCandidates: PruneCandidate[] = [];
  @State selectedPruneHashes: string[] = [];
  @State pruneDeleteFiles: boolean = true;
  @State isExecutingPrune: boolean = false;
  @State tmdbApiKeyInput: string = '';
  @State tmdbApiBaseInput: string = '';
  @State tmdbImageBaseInput: string = '';
  @State tmdbEnableBangumi: boolean = true;
  @State tmdbEnableDouban: boolean = true;
  @State tmdbEnableFreeFallback: boolean = true;
  @State tmdbTestStatus: string = '';
  @State tmdbSummaryText: string = '多源免 Key 刮削已启用 · 豆瓣 / BGM / 欧美';
  @State isTestingTmdb: boolean = false;
  @State isSavingTmdb: boolean = false;
  @State trackerHealthTab: number = 0; // 0 = 异常巡检, 1 = Tracker 域名
  @State healthIssueFilter: number = 0; // 0 = 全部, 1 = Tracker 异常, 2 = 错误/缺失, 3 = 无种停滞
  @State isScanningHealth: boolean = false;
  @State healthScanDone: number = 0;
  @State healthScanTotal: number = 0;
  @State healthReport: HealthScanReport = new HealthScanReport();
  @State isRunningHealthAction: boolean = false;
  @State domainReplaceTarget: string = '';
  @State domainReplaceHashes: string[] = [];
  @State domainReplaceFindInput: string = '';
  @State domainReplaceNewInput: string = '';
  @State serverLogsTab: number = 0; // 0 = 主日志, 1 = 封禁 IP
  @State serverLogLevelFilter: number = 0; // 0 = 全部, 1 = 警告/严重, 2 = 仅严重
  @State serverLogQuery: string = '';
  @State serverMainLogs: ServerLogEntry[] = [];
  @State serverPeerLogs: PeerLogEntry[] = [];
  @State isLoadingLogs: boolean = false;
  @State feedbackTypeIndex: number = 0; // 0 = Bug 反馈, 1 = 新功能建议, 2 = 体验优化
  @State feedbackTitleInput: string = '';
  @State feedbackBodyInput: string = '';
  @State feedbackAttachEnv: boolean = true;
  @State feedbackIconTick: number = 0;
  @State historyIconTick: number = 0;
  @State downloadHistory: DownloadHistoryRecord[] = [];
  @State historyFilterSource: string = 'all'; // 'all' | 'rss' | 'search'
  @State serverSnapshots: Record<string, ServerStatusSnapshot> = {};
  @State isProbingServers: boolean = false;
  @StorageLink('appLockEnabled') appLockEnabled: boolean = false;
  @State isTogglingAppLock: boolean = false;
  @State liveProgressEnabled: boolean = true;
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
  private readonly pollingOptions: number[] = [0, 3000, 5000, 10000];
  private readonly pollingLabels: string[] = ['智能', '3s', '5s', '10s'];
  private readonly themeLabels: string[] = ['跟随系统', '浅色', '深色'];

  async aboutToAppear(): Promise<void> {
    this.syncConnectionDisplay();
    this.playEntranceMotion();
    const store: PreferencesStore = PreferencesStore.getInstance();
    this.pollingInterval = await store.loadPollingInterval();
    AppStorage.setOrCreate('pollingInterval', this.pollingInterval);
    this.appLockEnabled = await store.loadAppLockEnabled();
    this.liveProgressEnabled = await store.loadLiveProgressEnabled();
    this.downloadHistory = await store.loadDownloadHistory();
    this.savedServers = await this.connectionManager.refreshSavedServers();
    await this.refreshTmdbSummary();
    await this.refreshMediaServerSummary();
    await this.loadServerVersions();
  }

  private async refreshMediaServerSummary(): Promise<void> {
    const svc: MediaServerService = MediaServerService.getInstance();
    await svc.ensureInitialized();
    const cfg: MediaServerConfig = svc.getConfig();
    if (cfg.isServerConfigured()) {
      this.mediaServerSummaryText = `${cfg.getServerTypeLabel()} 已联动${cfg.autoRefreshOnComplete ? ' · 下完自动入库' : ''}`;
    } else if (cfg.hasPlayMapping()) {
      this.mediaServerSummaryText = '已配置 WebDAV/SMB 一键观影映射';
    } else {
      this.mediaServerSummaryText = 'Emby / Jellyfin / Plex 刮削与一键观影';
    }
  }

  private async openMediaServerSheet(): Promise<void> {
    const svc: MediaServerService = MediaServerService.getInstance();
    await svc.ensureInitialized();
    const cfg: MediaServerConfig = svc.getConfig();
    this.mediaServerTypeIndex = cfg.serverType === 'jellyfin' ? 1 : (cfg.serverType === 'plex' ? 2 : 0);
    this.mediaServerUrlInput = cfg.serverUrl;
    this.mediaServerKeyInput = cfg.apiKey;
    this.mediaServerAutoRefresh = cfg.autoRefreshOnComplete;
    this.mediaServerNasRootInput = cfg.nasRootPath;
    this.mediaServerPlayBaseInput = cfg.playBaseUrl;
    this.mediaServerTestStatus = '';
    this.showMediaServerSheet = true;
  }

  private buildMediaServerConfigFromInputs(): MediaServerConfig {
    const cfg: MediaServerConfig = new MediaServerConfig();
    const types: MediaServerType[] = ['emby', 'jellyfin', 'plex'];
    cfg.serverType = types[this.mediaServerTypeIndex] || 'emby';
    cfg.serverUrl = this.mediaServerUrlInput.trim();
    cfg.apiKey = this.mediaServerKeyInput.trim();
    cfg.autoRefreshOnComplete = this.mediaServerAutoRefresh;
    cfg.nasRootPath = this.mediaServerNasRootInput.trim();
    cfg.playBaseUrl = this.mediaServerPlayBaseInput.trim();
    return cfg;
  }

  private async handleTestMediaServer(): Promise<void> {
    if (this.isTestingMediaServer) {
      return;
    }
    this.isTestingMediaServer = true;
    this.mediaServerTestStatus = '正在测试媒体库连接…';
    const res: MediaServerActionResult = await MediaServerService.getInstance().testConnection(
      this.buildMediaServerConfigFromInputs()
    );
    this.isTestingMediaServer = false;
    this.mediaServerTestStatus = res.message;
  }

  private async handleTriggerMediaScanNow(): Promise<void> {
    if (this.isTestingMediaServer) {
      return;
    }
    this.isTestingMediaServer = true;
    const res: MediaServerActionResult = await MediaServerService.getInstance().triggerLibraryRefresh(
      this.buildMediaServerConfigFromInputs()
    );
    this.isTestingMediaServer = false;
    this.mediaServerTestStatus = res.message;
    this.showActionMessage(res.message);
  }

  private async handleSaveMediaServerConfig(): Promise<void> {
    if (this.isSavingMediaServer) {
      return;
    }
    this.isSavingMediaServer = true;
    await MediaServerService.getInstance().updateConfig(this.buildMediaServerConfigFromInputs());
    await this.refreshMediaServerSummary();
    this.isSavingMediaServer = false;
    this.showMediaServerSheet = false;
    this.showActionMessage('已保存媒体库与观影联动配置');
  }

  private async refreshTmdbSummary(): Promise<void> {
    const tmdb: TmdbService = TmdbService.getInstance();
    await tmdb.ensureInitialized();
    const cfg: TmdbConfig = tmdb.getConfig();
    const cachedCount: number = tmdb.getCachedHitCount();
    const activeSources: string[] = [];
    if (cfg.isConfigured()) {
      activeSources.push('TMDB');
    }
    if (cfg.enableDouban) {
      activeSources.push('豆瓣');
    }
    if (cfg.enableBangumi) {
      activeSources.push('BGM');
    }
    if (cfg.enableFreeFallback) {
      activeSources.push('欧美源');
    }
    if (activeSources.length > 0) {
      this.tmdbSummaryText = cachedCount > 0
        ? `${activeSources.join('/')} · 已缓存 ${cachedCount} 部海报`
        : `${activeSources.join('/')} 多源自动刮削`;
    } else {
      this.tmdbSummaryText = '仅离线解析 · 点击开启多源海报刮削';
    }
  }

  private async openTmdbConfigSheet(): Promise<void> {
    const tmdb: TmdbService = TmdbService.getInstance();
    await tmdb.ensureInitialized();
    const cfg: TmdbConfig = tmdb.getConfig();
    this.tmdbApiKeyInput = cfg.apiKey;
    this.tmdbApiBaseInput = cfg.apiBaseUrl;
    this.tmdbImageBaseInput = cfg.imageBaseUrl;
    this.tmdbEnableBangumi = cfg.enableBangumi;
    this.tmdbEnableDouban = cfg.enableDouban;
    this.tmdbEnableFreeFallback = cfg.enableFreeFallback;
    this.tmdbTestStatus = '';
    this.showTmdbConfigSheet = true;
  }

  private async handleTestTmdbConnection(): Promise<void> {
    if (this.isTestingTmdb) {
      return;
    }
    this.isTestingTmdb = true;
    this.tmdbTestStatus = '正在测试 TMDB 连通性…';
    const cfg: TmdbConfig = new TmdbConfig();
    cfg.apiKey = this.tmdbApiKeyInput.trim();
    cfg.apiBaseUrl = this.tmdbApiBaseInput.trim();
    cfg.imageBaseUrl = this.tmdbImageBaseInput.trim();
    const result: TmdbTestResult = await TmdbService.getInstance().testConnection(cfg);
    this.isTestingTmdb = false;
    this.tmdbTestStatus = result.message;
  }

  private async handleSaveTmdbConfig(): Promise<void> {
    if (this.isSavingTmdb) {
      return;
    }
    this.isSavingTmdb = true;
    const cfg: TmdbConfig = new TmdbConfig();
    cfg.apiKey = this.tmdbApiKeyInput.trim();
    cfg.apiBaseUrl = this.tmdbApiBaseInput.trim();
    cfg.imageBaseUrl = this.tmdbImageBaseInput.trim();
    cfg.enableBangumi = this.tmdbEnableBangumi;
    cfg.enableDouban = this.tmdbEnableDouban;
    cfg.enableFreeFallback = this.tmdbEnableFreeFallback;
    await TmdbService.getInstance().updateConfig(cfg);
    await this.refreshTmdbSummary();
    this.isSavingTmdb = false;
    this.showTmdbConfigSheet = false;
    this.showActionMessage('已保存多源影音海报刮削配置');
  }

  private async handleClearTmdbCache(): Promise<void> {
    await TmdbService.getInstance().clearCache();
    await this.refreshTmdbSummary();
    this.showActionMessage('已清空本地海报缓存');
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
    TpHaptics.light();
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
    AppStorage.setOrCreate('showRootTabBar',
      !this.showDisconnectConfirm && !this.showServerListSheet && !this.showServerPrefsSheet &&
      !this.showFeedbackSheet && !this.showHistorySheet && !this.showServerLogsSheet &&
      !this.showTrackerHealthSheet && !this.showTmdbConfigSheet && !this.showPtAssetSheet &&
      !this.showMediaServerSheet);
  }

  private onOpenPtPruneRequested(): void {
    if (this.openPtPruneToken > 0) {
      this.openPtAssetSheet(1);
    }
  }

  private async openPtAssetSheet(initialTab: number = 0): Promise<void> {
    if (!this.isConnected) {
      this.showActionMessage('请先连接 qBittorrent 服务器');
      return;
    }
    this.ptAssetTab = initialTab;
    this.showPtAssetSheet = true;
    await this.refreshPtAssets();
  }

  private async refreshPtAssets(): Promise<void> {
    if (this.isLoadingPtAssets) {
      return;
    }
    this.isLoadingPtAssets = true;
    this.ptAllTorrents = await this.service.fetchTorrentList('all', 'size');
    this.ptSiteAssets = PtAssetAnalyzer.buildSiteAssets(this.ptAllTorrents);
    this.recomputePruneCandidates();
    this.isLoadingPtAssets = false;
  }

  private buildActivePrunePolicy(): PrunePolicy {
    const policy: PrunePolicy = new PrunePolicy();
    if (this.prunePresetIndex === 0) {
      policy.minRatio = 1.0;
      policy.minSeedingDays = 3;
      policy.minIdleDays = 1;
    } else if (this.prunePresetIndex === 2) {
      policy.minRatio = 2.0;
      policy.minSeedingDays = 14;
      policy.minIdleDays = 7;
    } else {
      policy.minRatio = 1.0;
      policy.minSeedingDays = 7;
      policy.minIdleDays = 3;
    }
    return policy;
  }

  private recomputePruneCandidates(): void {
    this.pruneCandidates = PtAssetAnalyzer.evaluatePruneCandidates(
      this.ptAllTorrents,
      this.buildActivePrunePolicy()
    );
    this.selectedPruneHashes = [];
  }

  private togglePruneHash(hash: string): void {
    if (this.selectedPruneHashes.includes(hash)) {
      this.selectedPruneHashes = this.selectedPruneHashes.filter((h: string) => h !== hash);
    } else {
      this.selectedPruneHashes = [...this.selectedPruneHashes, hash];
    }
  }

  private toggleSelectAllPrune(): void {
    if (this.selectedPruneHashes.length === this.pruneCandidates.length) {
      this.selectedPruneHashes = [];
    } else {
      this.selectedPruneHashes = this.pruneCandidates.map((c: PruneCandidate) => c.torrent.hash);
    }
  }

  private getPtTotalSize(): number {
    let sum: number = 0;
    for (let i: number = 0; i < this.ptSiteAssets.length; i++) {
      sum += this.ptSiteAssets[i].totalSize;
    }
    return sum;
  }

  private getPtTotalUploaded(): number {
    let sum: number = 0;
    for (let i: number = 0; i < this.ptSiteAssets.length; i++) {
      sum += this.ptSiteAssets[i].totalUploaded;
    }
    return sum;
  }

  private getSelectedPruneBytes(): number {
    let sum: number = 0;
    for (let i: number = 0; i < this.pruneCandidates.length; i++) {
      if (this.selectedPruneHashes.includes(this.pruneCandidates[i].torrent.hash)) {
        sum += this.pruneCandidates[i].reclaimableBytes;
      }
    }
    return sum;
  }

  private async handleExecutePrune(): Promise<void> {
    if (this.isExecutingPrune || this.selectedPruneHashes.length === 0) {
      return;
    }
    this.isExecutingPrune = true;
    const count: number = this.selectedPruneHashes.length;
    const freedText: string = FormatUtils.formatFileSize(this.getSelectedPruneBytes());
    const ok: boolean = await this.service.deleteTorrents(this.selectedPruneHashes, this.pruneDeleteFiles);
    this.isExecutingPrune = false;
    if (ok) {
      this.showActionMessage(this.pruneDeleteFiles
        ? `已清理 ${count} 个死种，释放约 ${freedText}`
        : `已移除 ${count} 个任务（保留磁盘文件）`);
      AppStorage.setOrCreate('torrentListRefreshToken', Date.now());
      await this.refreshPtAssets();
    } else {
      this.showActionMessage('清理任务失败，请检查服务端连接');
    }
  }

  private async openTrackerHealthSheet(): Promise<void> {
    if (!this.isConnected) {
      this.showActionMessage('请先连接 qBittorrent 服务器');
      return;
    }
    this.domainReplaceTarget = '';
    this.showTrackerHealthSheet = true;
    await this.runHealthScan();
  }

  private async runHealthScan(): Promise<void> {
    if (this.isScanningHealth) {
      return;
    }
    this.isScanningHealth = true;
    this.healthScanDone = 0;
    this.healthScanTotal = 0;
    const torrents: TorrentInfo[] = await this.service.fetchTorrentList('all', 'added_on');
    this.healthScanTotal = torrents.length;
    const report: HealthScanReport = await this.service.scanTorrentHealth(
      torrents,
      (done: number, total: number) => {
        this.healthScanDone = done;
        this.healthScanTotal = total;
      }
    );
    this.healthReport = report;
    this.isScanningHealth = false;
  }

  private getFilteredHealthIssues(): TrackerHealthItem[] {
    return this.healthReport.issues.filter((item: TrackerHealthItem) => {
      if (this.healthIssueFilter === 1) {
        return item.issueType === 'trackerError';
      }
      if (this.healthIssueFilter === 2) {
        return item.issueType === 'error' || item.issueType === 'missingFiles';
      }
      if (this.healthIssueFilter === 3) {
        return item.issueType === 'stalledNoSeeds';
      }
      return true;
    });
  }

  private getErrorIssueHashes(): string[] {
    const hashes: string[] = [];
    for (let i: number = 0; i < this.healthReport.issues.length; i++) {
      const item: TrackerHealthItem = this.healthReport.issues[i];
      if (item.issueType === 'error' || item.issueType === 'missingFiles') {
        hashes.push(item.hash);
      }
    }
    return hashes;
  }

  private async handleReannounceHealthIssues(hashes: string[]): Promise<void> {
    if (this.isRunningHealthAction || hashes.length === 0) {
      return;
    }
    this.isRunningHealthAction = true;
    const ok: boolean = await this.service.reannounceTorrents(hashes);
    this.isRunningHealthAction = false;
    this.showActionMessage(ok ? `已向 ${hashes.length} 个任务发送重新汇报` : '重新汇报失败');
  }

  private async handleRecheckErrorIssues(): Promise<void> {
    const hashes: string[] = this.getErrorIssueHashes();
    if (this.isRunningHealthAction || hashes.length === 0) {
      return;
    }
    this.isRunningHealthAction = true;
    const ok: boolean = await this.service.recheckTorrents(hashes);
    this.isRunningHealthAction = false;
    this.showActionMessage(ok ? `已对 ${hashes.length} 个错误任务发起强制校验` : '强制校验失败');
  }

  private openDomainReplace(summary: TrackerDomainSummary): void {
    this.domainReplaceTarget = summary.domain;
    this.domainReplaceHashes = summary.hashes.slice();
    this.domainReplaceFindInput = summary.domain;
    this.domainReplaceNewInput = '';
  }

  private async confirmDomainReplace(): Promise<void> {
    if (this.isRunningHealthAction || this.domainReplaceHashes.length === 0) {
      return;
    }
    const findText: string = this.domainReplaceFindInput.trim();
    const newText: string = this.domainReplaceNewInput.trim();
    if (findText.length === 0 || newText.length === 0) {
      this.showActionMessage('请填写查找内容与新域名/新 Passkey');
      return;
    }
    if (findText === newText) {
      this.showActionMessage('替换前后内容一致');
      return;
    }
    this.isRunningHealthAction = true;
    const res: BatchTrackerResult = await this.service.batchReplaceTracker(
      this.domainReplaceHashes,
      findText,
      newText
    );
    this.isRunningHealthAction = false;
    this.domainReplaceTarget = '';
    this.showActionMessage(res.succeeded > 0
      ? `已替换 ${res.succeeded}/${res.total} 个任务的 Tracker`
      : '未匹配或替换失败');
    if (res.succeeded > 0) {
      await this.runHealthScan();
    }
  }

  private async handleRemoveDomainTrackers(summary: TrackerDomainSummary): Promise<void> {
    if (this.isRunningHealthAction || summary.hashes.length === 0) {
      return;
    }
    this.isRunningHealthAction = true;
    const res: BatchTrackerResult = await this.service.batchRemoveTrackers(summary.hashes, summary.domain);
    this.isRunningHealthAction = false;
    this.showActionMessage(res.succeeded > 0
      ? `已从 ${res.succeeded} 个任务移除 ${summary.domain}`
      : '移除 Tracker 失败');
    if (res.succeeded > 0) {
      await this.runHealthScan();
    }
  }

  private async openServerLogsSheet(): Promise<void> {
    if (!this.isConnected) {
      this.showActionMessage('请先连接 qBittorrent 服务器');
      return;
    }
    this.showServerLogsSheet = true;
    await this.refreshServerLogs();
  }

  private async refreshServerLogs(): Promise<void> {
    if (this.isLoadingLogs) {
      return;
    }
    this.isLoadingLogs = true;
    const logs: ServerLogEntry[] = await this.service.fetchMainLog(true, true, true, true, -1);
    const peers: PeerLogEntry[] = await this.service.fetchPeerLog(-1);
    // Show newest entries first, keep latest 150 for smooth mobile scrolling
    this.serverMainLogs = logs.slice(-150).reverse();
    this.serverPeerLogs = peers.slice(-100).reverse();
    this.isLoadingLogs = false;
  }

  private getFilteredMainLogs(): ServerLogEntry[] {
    const q: string = this.serverLogQuery.trim().toLowerCase();
    return this.serverMainLogs.filter((entry: ServerLogEntry) => {
      if (this.serverLogLevelFilter === 1 && !entry.isWarningOrCritical()) {
        return false;
      }
      if (this.serverLogLevelFilter === 2 && entry.type !== ServerLogType.CRITICAL) {
        return false;
      }
      if (q.length > 0 && !entry.message.toLowerCase().includes(q)) {
        return false;
      }
      return true;
    });
  }

  private copyLogEntry(text: string): void {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data);
      this.showActionMessage('已复制日志内容');
    } catch (_e) {
      this.showActionMessage('复制失败');
    }
  }

  private async handleToggleAppLock(targetEnabled: boolean): Promise<void> {
    if (this.isTogglingAppLock) {
      return;
    }
    this.triggerHaptic();
    if (targetEnabled && !AppLockService.isDeviceAuthAvailable()) {
      this.showActionMessage('当前设备未设置指纹、人脸或锁屏密码');
      return;
    }
    this.isTogglingAppLock = true;
    const passed: boolean = await AppLockService.authenticate(
      targetEnabled ? '验证身份以开启应用锁' : '验证身份以关闭应用锁'
    );
    this.isTogglingAppLock = false;
    if (passed) {
      this.appLockEnabled = targetEnabled;
      await PreferencesStore.getInstance().saveAppLockEnabled(targetEnabled);
      this.showActionMessage(targetEnabled ? '已开启生物识别应用锁（切后台 30 秒后加锁）' : '已关闭生物识别应用锁');
    } else {
      this.showActionMessage('身份验证未通过，设置未更改');
    }
  }

  private async handleProbeAllServers(): Promise<void> {
    if (this.isProbingServers) {
      return;
    }
    this.triggerHaptic();
    this.isProbingServers = true;
    const snaps: ServerStatusSnapshot[] = await this.connectionManager.probeAllSavedServers();
    const map: Record<string, ServerStatusSnapshot> = {};
    for (const s of snaps) {
      map[s.serverId] = s;
    }
    this.serverSnapshots = map;
    this.isProbingServers = false;
  }

  private async openHistorySheet(): Promise<void> {
    this.downloadHistory = await PreferencesStore.getInstance().loadDownloadHistory();
    this.showHistorySheet = true;
  }

  private getFilteredHistory(): DownloadHistoryRecord[] {
    if (this.historyFilterSource === 'all') {
      return this.downloadHistory;
    }
    return this.downloadHistory.filter((r: DownloadHistoryRecord) => r.source === this.historyFilterSource);
  }

  private async handleRemoveHistoryItem(record: DownloadHistoryRecord): Promise<void> {
    this.triggerHaptic();
    await PreferencesStore.getInstance().removeDownloadHistory(record);
    this.downloadHistory = await PreferencesStore.getInstance().loadDownloadHistory();
    this.showActionMessage('已移除记录，可在原列表重新推送');
  }

  private async handleClearAllHistory(): Promise<void> {
    this.triggerHaptic();
    await PreferencesStore.getInstance().clearDownloadHistory();
    this.downloadHistory = [];
    this.showActionMessage('已清空推送历史记录');
  }

  private getFeedbackTypeLabel(index: number): string {
    if (index === 1) {
      return '新功能建议';
    }
    if (index === 2) {
      return '体验优化';
    }
    return 'Bug 反馈';
  }

  private buildFeedbackSubject(): string {
    const typeLabel: string = this.getFeedbackTypeLabel(this.feedbackTypeIndex);
    const title: string = this.feedbackTitleInput.trim();
    return title.length > 0
      ? `[TorrentPilot v${AppConstants.APP_VERSION}][${typeLabel}] ${title}`
      : `[TorrentPilot v${AppConstants.APP_VERSION}][${typeLabel}] 用户反馈`;
  }

  private buildFeedbackBody(): string {
    const lines: string[] = [];
    const desc: string = this.feedbackBodyInput.trim();
    if (desc.length > 0) {
      lines.push(desc);
    } else {
      lines.push('请在此补充问题描述或新功能建议：');
    }
    if (this.feedbackAttachEnv) {
      lines.push('');
      lines.push('--- 诊断环境（已脱敏，不含地址与密码） ---');
      lines.push(`应用版本：TorrentPilot v${AppConstants.APP_VERSION}`);
      lines.push(`qBittorrent 版本：${this.serverVersion || '未连接'}`);
      lines.push(`WebUI API 版本：${this.webApiVersion || '未连接'}`);
      lines.push(`刷新间隔：${Math.floor(this.pollingInterval / 1000)}s`);
    }
    return lines.join('\n');
  }

  private async copyFeedbackToClipboard(fallbackTip: boolean = false): Promise<void> {
    this.triggerHaptic();
    const fullText: string = `收件邮箱：${AppConstants.FEEDBACK_EMAIL}\n主题：${this.buildFeedbackSubject()}\n\n${this.buildFeedbackBody()}`;
    try {
      const pasteData: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, fullText);
      const sysPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      await sysPasteboard.setData(pasteData);
      this.showActionMessage(fallbackTip
        ? `未检测到邮件应用，已复制内容与邮箱 (${AppConstants.FEEDBACK_EMAIL})`
        : '已复制反馈内容与开发者邮箱');
    } catch (_err) {
      this.showActionMessage(`请发送邮件至 ${AppConstants.FEEDBACK_EMAIL}`);
    }
  }

  private async handleSendFeedbackEmail(): Promise<void> {
    if (this.feedbackTitleInput.trim().length === 0 && this.feedbackBodyInput.trim().length === 0) {
      this.showActionMessage('请先填写标题或具体反馈内容');
      return;
    }
    this.triggerHaptic();
    const subject: string = encodeURIComponent(this.buildFeedbackSubject());
    const body: string = encodeURIComponent(this.buildFeedbackBody());
    const mailtoUri: string = `mailto:${AppConstants.FEEDBACK_EMAIL}?subject=${subject}&body=${body}`;
    try {
      const hostCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.sendToData',
        uri: mailtoUri
      };
      await hostCtx.startAbility(want);
      this.showFeedbackSheet = false;
      this.feedbackTitleInput = '';
      this.feedbackBodyInput = '';
      this.showActionMessage('已拉起邮件客户端，感谢你的反馈');
    } catch (_err) {
      // Fallback: try viewData with mailto URI, then clipboard
      try {
        const hostCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const fallbackWant: Want = {
          action: 'ohos.want.action.viewData',
          uri: mailtoUri
        };
        await hostCtx.startAbility(fallbackWant);
        this.showFeedbackSheet = false;
        this.feedbackTitleInput = '';
        this.feedbackBodyInput = '';
        this.showActionMessage('已拉起邮件客户端，感谢你的反馈');
      } catch (_err2) {
        await this.copyFeedbackToClipboard(true);
      }
    }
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
    this.showActionMessage(interval === AppConstants.POLLING_INTERVAL_SMART
      ? '已切换为智能刷新（下载 2s / 空闲 6s）'
      : `已切换为 ${Math.floor(interval / 1000)} 秒刷新`);
  }

  private openServerConfig(): void {
    AppService.pushPage('ServerConfig');
  }

  private getPollingLabel(): string {
    if (this.pollingInterval === AppConstants.POLLING_INTERVAL_SMART) {
      return '下载 2s · 空闲 6s';
    }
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

  build() {
    Stack({ alignContent: Alignment.Top }) {
      TpAuroraBackdrop()

      Scroll() {
        Column() {
          Column({ space: 14 }) {
            this.headerSection()

            if (TpBreakpoint.isWide(this.windowBreakpoint)) {
              Row({ space: 16 }) {
                Column({ space: 14 }) {
                  this.statusCard()
                  this.toolsGroup()
                }
                .layoutWeight(1)

                Column({ space: 14 }) {
                  this.preferencesGroup()
                  this.disconnectArea()
                  this.quietFooterInfo()
                }
                .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            } else {
              this.statusCard()

              this.toolsGroup()
              this.preferencesGroup()
              this.disconnectArea()
              this.quietFooterInfo()
            }
            Blank().height(this.rootTabBarReserveHeight + 14)
          }
          .width('100%')
          .constraintSize({ maxWidth: 1040 })
          .padding({ left: 16, right: 16, top: this.topAvoidHeight + 10 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .align(Alignment.Top).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .blur(this.showDisconnectConfirm || this.showServerListSheet || this.showServerPrefsSheet ||
        this.showFeedbackSheet || this.showHistorySheet || this.showServerLogsSheet ||
        this.showTrackerHealthSheet || this.showTmdbConfigSheet || this.showPtAssetSheet ||
        this.showMediaServerSheet ? 16 : 0)
      .animation({ duration: 220, curve: Curve.EaseOut })

      Column() {
        TpToastBanner({ message: this.actionMessage, bottomOffset: this.rootTabBarReserveHeight + 16 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.End)
      .alignItems(HorizontalAlign.Center)
      .hitTestBehavior(HitTestMode.None)

      if (this.showDisconnectConfirm) {
        this.disconnectConfirmDialog()
      }
      if (this.showServerListSheet) {
        this.serverListSheet()
      }
      if (this.showServerPrefsSheet) {
        this.serverPrefsSheet()
      }
      if (this.showFeedbackSheet) {
        this.feedbackSheet()
      }
      if (this.showHistorySheet) {
        this.historySheet()
      }
      if (this.showServerLogsSheet) {
        this.serverLogsSheet()
      }
      if (this.showTrackerHealthSheet) {
        this.trackerHealthSheet()
      }
      if (this.showTmdbConfigSheet) {
        this.tmdbConfigSheet()
      }
      if (this.showPtAssetSheet) {
        this.ptAssetSheet()
      }
      if (this.showMediaServerSheet) {
        this.mediaServerSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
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

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('服务端实时日志与封禁 IP', '按级别筛选排障 · 一键复制报错', $r('sys.symbol.doc_plaintext'), this.logsIconTick, () => {
        this.logsIconTick += 1;
        this.openServerLogsSheet();
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('Tracker 维护与健康巡检', '异常任务诊断 · 域名批量替换与重连', $r('sys.symbol.dot_radiowaves_left_and_right'), this.healthIconTick, () => {
        this.healthIconTick += 1;
        this.openTrackerHealthSheet();
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('PT 站点资产与智能清盘', '按站统计做种 · 0 H&R 风险安全释盘', $r('sys.symbol.folder'), this.ptAssetIconTick, () => {
        this.ptAssetIconTick += 1;
        this.openPtAssetSheet(0);
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('影音海报与 TMDB 刮削', this.tmdbSummaryText, $r('sys.symbol.play_fill'), this.tmdbIconTick, () => {
        this.tmdbIconTick += 1;
        this.openTmdbConfigSheet();
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('媒体库联动与一键观影', this.mediaServerSummaryText, $r('sys.symbol.link'), this.mediaServerIconTick, () => {
        this.mediaServerIconTick += 1;
        this.openMediaServerSheet();
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('推送与下载历史', `已记录 ${this.downloadHistory.length} 条 · 移除后可重新推送`, $r('sys.symbol.clock'), this.historyIconTick, () => {
        this.historyIconTick += 1;
        this.openHistorySheet();
      })

      Divider()
        .color($r('app.color.dashboard_border_soft'))
        .margin({ left: 58 })

      this.settingsRow('问题反馈与新功能建议', '邮件直达开发者 · 自动附带版本诊断', $r('sys.symbol.envelope'), this.feedbackIconTick, () => {
        this.feedbackIconTick += 1;
        this.showFeedbackSheet = true;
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

        TpSegmentedControl({
          items: this.themeLabels,
          selectedIndex: this.themeModeIndex,
          controlHeight: 38,
          fontSize: 12,
          onSelect: (idx: number) => {
            this.applyThemeMode(idx);
          }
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

        TpSegmentedControl({
          items: this.pollingLabels,
          selectedIndex: this.getSelectedPollingIndex(),
          controlHeight: 38,
          fontSize: 12,
          onSelect: (idx: number) => {
            if (idx >= 0 && idx < this.pollingOptions.length) {
              this.savePollingInterval(this.pollingOptions[idx]);
            }
          }
        })
      }

      Divider().color($r('app.color.dashboard_border_soft'))

      // Biometric App Lock toggle
      Row() {
        Column({ space: 2 }) {
          Text('生物识别应用锁')
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text('启动或切后台超 30 秒需指纹/人脸解锁')
            .fontSize(11).fontColor($r('app.color.text_hint'))
        }
        .alignItems(HorizontalAlign.Start).layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.appLockEnabled })
          .selectedColor($r('app.color.accent_color'))
          .enabled(!this.isTogglingAppLock)
          .onChange((val: boolean) => {
            if (val !== this.appLockEnabled) {
              this.handleToggleAppLock(val);
            }
          })
      }
      .width('100%')

      Divider().color($r('app.color.dashboard_border_soft'))

      // Real-time download progress notification bar toggle
      Row() {
        Column({ space: 2 }) {
          Text('实时下载进度通知')
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text('有活跃下载时在通知栏与锁屏实时展示进度与速率')
            .fontSize(11).fontColor($r('app.color.text_hint'))
        }
        .alignItems(HorizontalAlign.Start).layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.liveProgressEnabled })
          .selectedColor($r('app.color.accent_color'))
          .onChange((val: boolean) => {
            if (val !== this.liveProgressEnabled) {
              this.triggerHaptic();
              this.liveProgressEnabled = val;
              LiveDownloadService.getInstance().setEnabled(val);
              this.showActionMessage(val ? '已开启实时下载进度通知' : '已关闭实时下载进度通知');
            }
          })
      }
      .width('100%')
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
    Text(`TorrentPilot v${AppConstants.APP_VERSION} · qB ${this.serverVersion || '--'} · API ${this.webApiVersion || '--'}`)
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

      TpDialogActions({
        cancelLabel: '取消',
        confirmLabel: '确认断开',
        isDanger: true,
        isLoading: this.isDisconnecting,
        onCancel: () => {
          this.showDisconnectConfirm = false;
        },
        onConfirm: () => {
          this.handleDisconnect();
        }
      })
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
        Row({ space: 6 }) {
          Text('多服务器总览')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Blank()
          if (this.savedServers.length > 0) {
            Text(this.isProbingServers ? '巡检中…' : '一键巡检')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.dashboard_surface_info'))
              .borderRadius(999)
              .enabled(!this.isProbingServers)
              .onClick(() => {
                this.handleProbeAllServers();
              })
          }
          Text('+ 添加')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.tab_active_fg'))
            .padding({ left: 11, right: 11, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.accent_color'))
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
              Column({ space: 6 }) {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      if (this.serverSnapshots[srv.id] !== undefined) {
                        Row()
                          .width(7).height(7).borderRadius(3.5)
                          .backgroundColor(this.serverSnapshots[srv.id].online ? $r('app.color.success_color') : $r('app.color.error_color'))
                      }
                      Text(srv.getDisplayName())
                        .fontSize(14)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (this.serverSnapshots[srv.id] !== undefined && this.serverSnapshots[srv.id].online && this.serverSnapshots[srv.id].latencyMs > 0) {
                        Text(`${this.serverSnapshots[srv.id].latencyMs}ms`)
                          .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.success_color'))
                      }
                    }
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

                if (this.serverSnapshots[srv.id] !== undefined) {
                  Text(this.serverSnapshots[srv.id].getSummaryLine())
                    .fontSize(11)
                    .fontColor(this.serverSnapshots[srv.id].online ? $r('app.color.accent_color') : $r('app.color.error_color'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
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
        TpSheetHeader({
          title: '服务端参数与定时限速',
          subtitle: '基于 qBittorrent app/preferences 实时同步',
          onClose: () => {
            if (!this.isSavingServerPrefs) {
              this.showServerPrefsSheet = false;
            }
          }
        })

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
                Column() {
                  TpFormField({
                    label: '开始时段（0-23 点）',
                    placeholder: '8',
                    value: this.prefFromHourInput,
                    inputType: InputType.Number,
                    onValueChange: (v: string) => { this.prefFromHourInput = v; }
                  })
                }.layoutWeight(1)

                Column() {
                  TpFormField({
                    label: '结束时段（0-23 点）',
                    placeholder: '23',
                    value: this.prefToHourInput,
                    inputType: InputType.Number,
                    onValueChange: (v: string) => { this.prefToHourInput = v; }
                  })
                }.layoutWeight(1)
              }.width('100%')

              // Alt speed limits
              Row({ space: 10 }) {
                Column() {
                  TpFormField({
                    label: '备用下载限速 (KB/s)',
                    placeholder: '0 = 不限',
                    value: this.prefAltDlKbsInput,
                    inputType: InputType.Number,
                    onValueChange: (v: string) => { this.prefAltDlKbsInput = v; }
                  })
                }.layoutWeight(1)

                Column() {
                  TpFormField({
                    label: '备用上传限速 (KB/s)',
                    placeholder: '0 = 不限',
                    value: this.prefAltUlKbsInput,
                    inputType: InputType.Number,
                    onValueChange: (v: string) => { this.prefAltUlKbsInput = v; }
                  })
                }.layoutWeight(1)
              }.width('100%')

              // Default save path & max active downloads
              TpFormField({
                label: '服务端默认保存路径',
                placeholder: '/downloads',
                value: this.prefSavePathInput,
                onValueChange: (v: string) => { this.prefSavePathInput = v; }
              })

              TpFormField({
                label: '最大同时下载任务数（-1 表示不限）',
                placeholder: '3',
                value: this.prefMaxActiveDlInput,
                inputType: InputType.Number,
                onValueChange: (v: string) => { this.prefMaxActiveDlInput = v; }
              })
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

  @Builder
  feedbackSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showFeedbackSheet = false;
      }
    }) {
      Column({ space: 12 }) {
        TpSheetHeader({
          title: '问题反馈与新功能建议',
          subtitle: `直达开发者邮箱：${AppConstants.FEEDBACK_EMAIL}`,
          onClose: () => {
            this.showFeedbackSheet = false;
          }
        })

        // Feedback category chips
        Row({ space: 8 }) {
          ForEach([0, 1, 2], (idx: number) => {
            Text(this.getFeedbackTypeLabel(idx))
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .fontSize(12)
              .fontWeight(this.feedbackTypeIndex === idx ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.feedbackTypeIndex === idx ? $r('app.color.tab_active_fg') : $r('app.color.text_primary'))
              .padding({ top: 9, bottom: 9 })
              .backgroundColor(this.feedbackTypeIndex === idx ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
              .border({ width: 1, color: this.feedbackTypeIndex === idx ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
              .borderRadius(12)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
              .onClick(() => {
                this.triggerHaptic();
                this.feedbackTypeIndex = idx;
              })
          }, (idx: number) => `${idx}`)
        }.width('100%')

        TextInput({ placeholder: '简短标题（如：RSS 规则保存异常 / 希望增加 XX 功能）', text: this.feedbackTitleInput })
          .height(44).fontSize(13).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
          .onChange((v: string) => { this.feedbackTitleInput = v; })

        TextArea({ placeholder: '详细描述复现步骤或你的功能想法…', text: this.feedbackBodyInput })
          .height(104).fontSize(13).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
          .onChange((v: string) => { this.feedbackBodyInput = v; })

        Row() {
          Column({ space: 2 }) {
            Text('附带脱敏环境信息')
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Text(`v${AppConstants.APP_VERSION} · qB ${this.serverVersion || '--'} · 不含服务器地址与密码`)
              .fontSize(10).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.feedbackAttachEnv })
            .selectedColor($r('app.color.accent_color'))
            .onChange((val: boolean) => {
              this.feedbackAttachEnv = val;
            })
        }
        .width('100%').padding(10)
        .backgroundColor($r('app.color.modal_input_bg'))
        .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
        .borderRadius(12)

        Row({ space: 10 }) {
          Button('复制内容')
            .layoutWeight(1).height(46).fontSize(13).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(999)
            .onClick(() => {
              this.copyFeedbackToClipboard(false);
            })

          Button('发送邮件')
            .layoutWeight(1.8).height(46).fontSize(14).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(999)
            .shadow({ radius: 12, color: '#380A59F7', offsetY: 4 })
            .onClick(() => {
              this.handleSendFeedbackEmail();
            })
        }.width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  historySheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showHistorySheet = false;
      }
    }) {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text('推送与下载历史')
              .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text(`共 ${this.downloadHistory.length} 条记录 · 移除后可重新推送`)
              .fontSize(11).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          if (this.downloadHistory.length > 0) {
            Text('清空')
              .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.error_color'))
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
              .onClick(() => { this.handleClearAllHistory(); })
          }
          Text('关闭')
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => { this.showHistorySheet = false; })
        }.width('100%')

        Row({ space: 6 }) {
          ForEach(['all', 'rss', 'search'], (src: string) => {
            Text(src === 'all' ? '全部' : (src === 'rss' ? 'RSS 订阅' : '种子搜索'))
              .layoutWeight(1).textAlign(TextAlign.Center).height(32)
              .fontSize(12).fontWeight(this.historyFilterSource === src ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.historyFilterSource === src ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
              .backgroundColor(this.historyFilterSource === src ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
              .borderRadius(999)
              .onClick(() => {
                this.triggerHaptic();
                this.historyFilterSource = src;
              })
          }, (src: string) => src)
        }.width('100%')

        if (this.getFilteredHistory().length === 0) {
          Text('暂无推送历史记录')
            .fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 24, bottom: 24 })
        } else {
          Scroll() {
            Column({ space: 8 }) {
              ForEach(this.getFilteredHistory(), (rec: DownloadHistoryRecord) => {
                Row({ space: 10 }) {
                  Column({ space: 3 }) {
                    Text(rec.title.length > 0 ? rec.title : rec.key)
                      .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Row({ space: 6 }) {
                      Text(rec.getSourceLabel())
                        .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(6)
                      Text(rec.getFormattedTime())
                        .fontSize(10).fontColor($r('app.color.text_hint'))
                    }
                  }
                  .alignItems(HorizontalAlign.Start).layoutWeight(1)

                  Text('移除')
                    .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.error_color'))
                    .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                    .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
                    .onClick(() => { this.handleRemoveHistoryItem(rec); })
                }
                .width('100%').padding(11)
                .backgroundColor($r('app.color.modal_input_bg'))
                .border({ width: 1, color: $r('app.color.dashboard_border_soft') }).borderRadius(14)
              }, (rec: DownloadHistoryRecord) => `${rec.key}_${rec.timestamp}`)
            }.width('100%')
          }
          .constraintSize({ maxHeight: 340 }).scrollBar(BarState.Off)
        }
      }
      .width('100%')
    }
  }

  @Builder
  serverLogsSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showServerLogsSheet = false;
      }
    }) {
      Column({ space: 12 }) {
        TpSheetHeader({
          title: '服务端实时日志',
          subtitle: `主日志 ${this.serverMainLogs.length} 条 · 封禁 IP ${this.serverPeerLogs.length} 条`,
          onClose: () => {
            this.showServerLogsSheet = false;
          }
        })

        Row({ space: 8 }) {
          Row() {
            TpSegmentedControl({
              items: [`主日志 (${this.serverMainLogs.length})`, `封禁 IP (${this.serverPeerLogs.length})`],
              selectedIndex: this.serverLogsTab,
              controlHeight: 36,
              fontSize: 12,
              onSelect: (idx: number) => {
                this.serverLogsTab = idx;
              }
            })
          }.layoutWeight(1)

          Text(this.isLoadingLogs ? '刷新中…' : '刷新')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
            .enabled(!this.isLoadingLogs)
            .onClick(() => {
              this.triggerHaptic();
              this.refreshServerLogs();
            })
        }.width('100%')

        if (this.serverLogsTab === 0) {
          Row({ space: 6 }) {
            ForEach(['全部', '警告/严重', '仅严重'], (label: string, idx: number) => {
              Text(label)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .height(30)
                .fontSize(11)
                .fontWeight(this.serverLogLevelFilter === idx ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.serverLogLevelFilter === idx ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
                .backgroundColor(this.serverLogLevelFilter === idx ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                .borderRadius(999)
                .onClick(() => {
                  this.triggerHaptic();
                  this.serverLogLevelFilter = idx;
                })
            }, (label: string, idx: number) => `${idx}_${label}`)
          }.width('100%')

          TpFormField({
            placeholder: '按关键词过滤日志（如 tracker / permission / rss）',
            value: this.serverLogQuery,
            inputHeight: 38,
            onValueChange: (v: string) => {
              this.serverLogQuery = v;
            }
          })
        }

        if (this.isLoadingLogs) {
          Row({ space: 8 }) {
            LoadingProgress().width(20).height(20).color($r('app.color.accent_color'))
            Text('正在拉取服务端日志…').fontSize(12).fontColor($r('app.color.text_secondary'))
          }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 28, bottom: 28 })
        } else if (this.serverLogsTab === 0) {
          if (this.getFilteredMainLogs().length === 0) {
            Text('当前筛选条件下暂无日志记录')
              .fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 24, bottom: 24 })
          } else {
            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.getFilteredMainLogs(), (item: ServerLogEntry) => {
                  Column({ space: 4 }) {
                    Row({ space: 6 }) {
                      Text(item.getLevelLabel())
                        .fontSize(10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(item.type === ServerLogType.CRITICAL
                          ? $r('app.color.error_color')
                          : (item.type === ServerLogType.WARNING ? $r('app.color.warning_color') : $r('app.color.accent_color')))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor(item.type === ServerLogType.CRITICAL
                          ? $r('app.color.dashboard_surface_danger')
                          : (item.type === ServerLogType.WARNING ? $r('app.color.dashboard_surface_warning') : $r('app.color.dashboard_surface_info')))
                        .borderRadius(6)
                      Text(item.getFormattedTime())
                        .fontSize(10)
                        .fontColor($r('app.color.text_hint'))
                      Blank()
                      Text('复制')
                        .fontSize(10)
                        .fontColor($r('app.color.accent_color'))
                        .onClick(() => {
                          this.copyLogEntry(`[${item.getLevelLabel()}] ${item.getFormattedTime()} ${item.message}`);
                        })
                    }.width('100%')

                    Text(item.message)
                      .fontSize(12)
                      .fontColor($r('app.color.text_primary'))
                      .lineHeight(18)
                      .width('100%')
                  }
                  .width('100%')
                  .padding(10)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(12)
                }, (item: ServerLogEntry) => `${item.id}_${item.timestamp}`)
              }.width('100%')
            }
            .constraintSize({ maxHeight: 320 }).scrollBar(BarState.Off)
          }
        } else {
          if (this.serverPeerLogs.length === 0) {
            Text('当前无被封禁的 Peer IP')
              .fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 24, bottom: 24 })
          } else {
            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.serverPeerLogs, (peer: PeerLogEntry) => {
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(peer.ip)
                        .fontSize(13).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                      Text(`${peer.getFormattedTime()}${peer.reason.length > 0 ? ' · ' + peer.reason : ''}`)
                        .fontSize(11).fontColor($r('app.color.text_secondary'))
                    }
                    .alignItems(HorizontalAlign.Start).layoutWeight(1)

                    Text(peer.blocked ? '已封禁' : '已放行')
                      .fontSize(10).fontWeight(FontWeight.Bold)
                      .fontColor(peer.blocked ? $r('app.color.error_color') : $r('app.color.success_color'))
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .backgroundColor(peer.blocked ? $r('app.color.dashboard_surface_danger') : $r('app.color.dashboard_surface_success'))
                      .borderRadius(999)
                  }
                  .width('100%').padding(10)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(12)
                }, (peer: PeerLogEntry) => `${peer.id}_${peer.ip}`)
              }.width('100%')
            }
            .constraintSize({ maxHeight: 340 }).scrollBar(BarState.Off)
          }
        }
      }
      .width('100%')
    }
  }

  @Builder
  trackerHealthSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isRunningHealthAction) {
          this.showTrackerHealthSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        TpSheetHeader({
          title: 'Tracker 维护与健康巡检',
          subtitle: this.isScanningHealth
            ? `正在巡检 ${this.healthScanDone}/${this.healthScanTotal} 个任务…`
            : `已扫 ${this.healthReport.scannedCount} 项 · 健康 ${this.healthReport.healthyCount} · 异常 ${this.healthReport.issues.length}`,
          onClose: () => {
            if (!this.isRunningHealthAction) {
              this.showTrackerHealthSheet = false;
            }
          }
        })

        Row({ space: 8 }) {
          Row() {
            TpSegmentedControl({
              items: [`异常巡检 (${this.healthReport.issues.length})`, `Tracker 域名 (${this.healthReport.domains.length})`],
              selectedIndex: this.trackerHealthTab,
              controlHeight: 36,
              fontSize: 12,
              onSelect: (idx: number) => {
                this.trackerHealthTab = idx;
              }
            })
          }.layoutWeight(1)

          Text(this.isScanningHealth ? '巡检中…' : '重新巡检')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
            .enabled(!this.isScanningHealth && !this.isRunningHealthAction)
            .onClick(() => {
              this.triggerHaptic();
              this.runHealthScan();
            })
        }.width('100%')

        if (this.isScanningHealth) {
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              LoadingProgress().width(20).height(20).color($r('app.color.accent_color'))
              Text(`正在扫描任务状态与 Tracker (${this.healthScanDone}/${this.healthScanTotal})…`)
                .fontSize(12).fontColor($r('app.color.text_secondary'))
            }.width('100%').justifyContent(FlexAlign.Center)

            if (this.healthScanTotal > 0) {
              Progress({ value: this.healthScanDone, total: this.healthScanTotal, type: ProgressType.Linear })
                .width('100%')
                .height(6)
                .color($r('app.color.accent_color'))
                .backgroundColor($r('app.color.dashboard_progress_track'))
            }
          }
          .width('100%')
          .padding({ top: 24, bottom: 24 })
        } else if (this.trackerHealthTab === 0) {
          Row({ space: 6 }) {
            ForEach(['全部', 'Tracker 异常', '错误/缺失', '无种停滞'], (label: string, idx: number) => {
              Text(label)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .height(30)
                .fontSize(11)
                .fontWeight(this.healthIssueFilter === idx ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.healthIssueFilter === idx ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
                .backgroundColor(this.healthIssueFilter === idx ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                .borderRadius(999)
                .onClick(() => {
                  this.triggerHaptic();
                  this.healthIssueFilter = idx;
                })
            }, (label: string, idx: number) => `${idx}_${label}`)
          }.width('100%')

          if (this.getFilteredHealthIssues().length > 0) {
            Row({ space: 8 }) {
              Button(this.isRunningHealthAction ? '处理中…' : `全部重新汇报 (${this.getFilteredHealthIssues().length})`)
                .layoutWeight(1)
                .height(36)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.accent_color'))
                .borderRadius(999)
                .enabled(!this.isRunningHealthAction)
                .onClick(() => {
                  const hashes: string[] = this.getFilteredHealthIssues().map((it: TrackerHealthItem) => it.hash);
                  this.handleReannounceHealthIssues(hashes);
                })

              if (this.getErrorIssueHashes().length > 0) {
                Button(`错误重检 (${this.getErrorIssueHashes().length})`)
                  .height(36)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.warning_color'))
                  .backgroundColor($r('app.color.dashboard_surface_warning'))
                  .borderRadius(999)
                  .padding({ left: 14, right: 14 })
                  .enabled(!this.isRunningHealthAction)
                  .onClick(() => {
                    this.handleRecheckErrorIssues();
                  })
              }
            }.width('100%')

            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.getFilteredHealthIssues(), (item: TrackerHealthItem) => {
                  Column({ space: 6 }) {
                    Row({ space: 8 }) {
                      Text(item.name)
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)

                      Text(item.issueLabel)
                        .fontSize(10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(item.issueType === 'error' || item.issueType === 'missingFiles'
                          ? $r('app.color.error_color')
                          : (item.issueType === 'trackerError' ? $r('app.color.warning_color') : $r('app.color.accent_color')))
                        .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                        .backgroundColor(item.issueType === 'error' || item.issueType === 'missingFiles'
                          ? $r('app.color.dashboard_surface_danger')
                          : (item.issueType === 'trackerError' ? $r('app.color.dashboard_surface_warning') : $r('app.color.dashboard_surface_info')))
                        .borderRadius(6)
                    }.width('100%')

                    Text(item.detailMessage)
                      .fontSize(11)
                      .fontColor($r('app.color.text_secondary'))
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')

                    Row({ space: 8 }) {
                      Text(`进度 ${Math.round(item.progress * 100)}% · 做种 ${item.numSeeds}`)
                        .fontSize(10)
                        .fontColor($r('app.color.text_hint'))
                      Blank()
                      Text('重连')
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.accent_color'))
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                        .backgroundColor($r('app.color.dashboard_surface_info'))
                        .borderRadius(999)
                        .onClick(() => {
                          this.handleReannounceHealthIssues([item.hash]);
                        })
                      Text('详情')
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                        .backgroundColor($r('app.color.card_background'))
                        .border({ width: 1, color: $r('app.color.dashboard_border') })
                        .borderRadius(999)
                        .onClick(() => {
                          this.showTrackerHealthSheet = false;
                          AppService.pushPage('TorrentDetail', item.hash);
                        })
                    }.width('100%')
                  }
                  .width('100%')
                  .padding(11)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(12)
                }, (item: TrackerHealthItem) => `${item.hash}_${item.issueType}`)
              }.width('100%')
            }
            .constraintSize({ maxHeight: 310 }).scrollBar(BarState.Off)
          } else {
            Column({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(28)
                .fontColor([$r('app.color.success_color')])
              Text(this.healthReport.issues.length === 0
                ? `全部 ${this.healthReport.scannedCount} 个任务状态健康`
                : '当前分类下无异常任务')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text('未检测到报错、文件缺失或 Tracker 全面失联的任务')
                .fontSize(11)
                .fontColor($r('app.color.text_hint'))
            }
            .width('100%')
            .padding({ top: 28, bottom: 28 })
            .alignItems(HorizontalAlign.Center)
          }
        } else {
          if (this.domainReplaceTarget.length > 0) {
            Column({ space: 8 }) {
              Row() {
                Text(`批量替换域名 / Passkey（涉及 ${this.domainReplaceHashes.length} 项）`)
                  .fontSize(12).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                Blank()
                Text('取消').fontSize(11).fontColor($r('app.color.text_secondary'))
                  .onClick(() => { this.domainReplaceTarget = ''; })
              }.width('100%')

              TpFormField({
                placeholder: '查找内容（默认当前域名，也可改为旧 Passkey）',
                value: this.domainReplaceFindInput,
                inputHeight: 38,
                onValueChange: (v: string) => { this.domainReplaceFindInput = v; }
              })

              TpFormField({
                placeholder: '替换为（新域名或新 Passkey）',
                value: this.domainReplaceNewInput,
                inputHeight: 38,
                onValueChange: (v: string) => { this.domainReplaceNewInput = v; }
              })

              Button(this.isRunningHealthAction ? '替换中…' : '确认批量替换')
                .width('100%')
                .height(38)
                .fontSize(12)
                .fontColor(Color.White)
                .backgroundColor($r('app.color.accent_color'))
                .borderRadius(999)
                .enabled(!this.isRunningHealthAction)
                .onClick(() => {
                  this.confirmDomainReplace();
                })
            }
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(14)
          }

          if (this.healthReport.domains.length === 0) {
            Text('当前任务中暂无外部 HTTP/UDP Tracker 域名')
              .fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 28, bottom: 28 })
          } else {
            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.healthReport.domains, (dom: TrackerDomainSummary) => {
                  Column({ space: 6 }) {
                    Row({ space: 8 }) {
                      Text(dom.domain)
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)

                      Text(`${dom.torrentCount} 任务`)
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_secondary'))
                        .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.card_background'))
                        .borderRadius(6)
                    }.width('100%')

                    Row({ space: 6 }) {
                      Text(`正常 ${dom.workingCount}`)
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.success_color'))
                        .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.dashboard_surface_success'))
                        .borderRadius(999)

                      if (dom.errorCount > 0) {
                        Text(`异常 ${dom.errorCount}`)
                          .fontSize(10)
                          .fontWeight(FontWeight.Bold)
                          .fontColor($r('app.color.error_color'))
                          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                          .backgroundColor($r('app.color.dashboard_surface_danger'))
                          .borderRadius(999)
                      }

                      Blank()

                      Text('替换')
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.accent_color'))
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                        .backgroundColor($r('app.color.dashboard_surface_info'))
                        .borderRadius(999)
                        .onClick(() => {
                          this.openDomainReplace(dom);
                        })

                      Text('移除')
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.error_color'))
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                        .backgroundColor($r('app.color.dashboard_surface_danger'))
                        .borderRadius(999)
                        .onClick(() => {
                          this.handleRemoveDomainTrackers(dom);
                        })
                    }.width('100%')
                  }
                  .width('100%')
                  .padding(11)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(12)
                }, (dom: TrackerDomainSummary) => `${dom.domain}_${dom.torrentCount}_${dom.errorCount}`)
              }.width('100%')
            }
            .constraintSize({ maxHeight: 310 }).scrollBar(BarState.Off)
          }
        }
      }
      .width('100%')
    }
  }

  @Builder
  tmdbConfigSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingTmdb) {
          this.showTmdbConfigSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        TpSheetHeader({
          title: '多源影音海报刮削',
          subtitle: '免 Key 内置豆瓣/Bangumi/欧美源瀑布流，支持叠加 TMDB',
          onClose: () => {
            if (!this.isSavingTmdb) {
              this.showTmdbConfigSheet = false;
            }
          }
        })

        // Free zero-key multi-source toggles
        Column({ space: 8 }) {
          Row() {
            Column({ space: 2 }) {
              Text('豆瓣影视（免 Key · 自动本地缓存去防盗链）')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text('擅长华语电影、国产剧与中文译名')
                .fontSize(10).fontColor($r('app.color.text_hint'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.tmdbEnableDouban })
              .selectedColor($r('app.color.accent_color'))
              .onChange((isOn: boolean) => { this.tmdbEnableDouban = isOn; })
          }.width('100%')

          Row() {
            Column({ space: 2 }) {
              Text('Bangumi 番组计划（免 Key · 国内直连）')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text('擅长新番动漫、日剧与字幕组译名')
                .fontSize(10).fontColor($r('app.color.text_hint'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.tmdbEnableBangumi })
              .selectedColor($r('app.color.accent_color'))
              .onChange((isOn: boolean) => { this.tmdbEnableBangumi = isOn; })
          }.width('100%')

          Row() {
            Column({ space: 2 }) {
              Text('TVMaze / iTunes（免 Key · 欧美兜底）')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text('擅长欧美电影与美剧高清官方海报')
                .fontSize(10).fontColor($r('app.color.text_hint'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.tmdbEnableFreeFallback })
              .selectedColor($r('app.color.accent_color'))
              .onChange((isOn: boolean) => { this.tmdbEnableFreeFallback = isOn; })
          }.width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor($r('app.color.modal_input_bg'))
        .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
        .borderRadius(14)

        Column({ space: 6 }) {
          Text('可选：TMDB API Key（v3）或 Read Access Token（v4）')
            .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '留空则仅使用本地渐变封面与画质徽标', text: this.tmdbApiKeyInput })
            .type(InputType.Password)
            .height(44)
            .borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => {
              this.tmdbApiKeyInput = val;
            })
        }

        Column({ space: 6 }) {
          Text('API 地址（国内网络可替换为自建反代，留空使用官方）')
            .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TpFormField({
            placeholder: 'https://api.themoviedb.org/3',
            value: this.tmdbApiBaseInput,
            inputHeight: 40,
            onValueChange: (val: string) => {
              this.tmdbApiBaseInput = val;
            }
          })
        }

        Column({ space: 6 }) {
          Text('图片地址（可选反代，留空使用官方 w342）')
            .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TpFormField({
            placeholder: 'https://image.tmdb.org/t/p/w342',
            value: this.tmdbImageBaseInput,
            inputHeight: 40,
            onValueChange: (val: string) => {
              this.tmdbImageBaseInput = val;
            }
          })
        }

        if (this.tmdbTestStatus.length > 0) {
          Text(this.tmdbTestStatus)
            .fontSize(12)
            .fontColor(this.tmdbTestStatus.includes('成功') ? $r('app.color.success_color') : $r('app.color.warning_color'))
            .width('100%')
        }

        Row({ space: 8 }) {
          Button(this.isTestingTmdb ? '测试中…' : '测试连通性')
            .layoutWeight(1)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
            .enabled(!this.isTestingTmdb && !this.isSavingTmdb)
            .onClick(() => {
              this.handleTestTmdbConnection();
            })

          Button(`清空缓存 (${TmdbService.getInstance().getCachedHitCount()})`)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.modal_input_bg'))
            .borderRadius(999)
            .padding({ left: 14, right: 14 })
            .enabled(!this.isSavingTmdb)
            .onClick(() => {
              this.handleClearTmdbCache();
            })
        }.width('100%')

        Button(this.isSavingTmdb ? '保存中…' : '保存配置')
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.accent_color'))
          .borderRadius(999)
          .enabled(!this.isSavingTmdb)
          .onClick(() => {
            this.handleSaveTmdbConfig();
          })
      }
      .width('100%')
    }
  }

  @Builder
  ptAssetSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isExecutingPrune) {
          this.showPtAssetSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        TpSheetHeader({
          title: 'PT 站点资产与智能清盘',
          subtitle: this.isLoadingPtAssets
            ? '正在统计各站点做种与保种数据…'
            : `${this.ptSiteAssets.length} 个站点 · 总占用 ${FormatUtils.formatFileSize(this.getPtTotalSize())} · 累计上传 ${FormatUtils.formatFileSize(this.getPtTotalUploaded())}`,
          onClose: () => {
            if (!this.isExecutingPrune) {
              this.showPtAssetSheet = false;
            }
          }
        })

        Row({ space: 8 }) {
          Row() {
            TpSegmentedControl({
              items: [`站点资产 (${this.ptSiteAssets.length})`, `智能清盘 (${this.pruneCandidates.length})`],
              selectedIndex: this.ptAssetTab,
              controlHeight: 36,
              fontSize: 12,
              onSelect: (idx: number) => {
                this.ptAssetTab = idx;
              }
            })
          }.layoutWeight(1)

          Text(this.isLoadingPtAssets ? '刷新中…' : '刷新')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
            .enabled(!this.isLoadingPtAssets && !this.isExecutingPrune)
            .onClick(() => {
              this.triggerHaptic();
              this.refreshPtAssets();
            })
        }.width('100%')

        if (this.isLoadingPtAssets) {
          Row({ space: 8 }) {
            LoadingProgress().width(20).height(20).color($r('app.color.accent_color'))
            Text('正在分析任务列表与做种时长…').fontSize(12).fontColor($r('app.color.text_secondary'))
          }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 28, bottom: 28 })
        } else if (this.ptAssetTab === 0) {
          if (this.ptSiteAssets.length === 0) {
            Text('当前服务器暂无任务数据')
              .fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 28, bottom: 28 })
          } else {
            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.ptSiteAssets, (site: PtSiteAsset) => {
                  Column({ space: 6 }) {
                    Row({ space: 8 }) {
                      Text(site.domain)
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)

                      Text(FormatUtils.formatFileSize(site.totalSize))
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.accent_color'))
                    }.width('100%')

                    // Storage share bar
                    Stack({ alignContent: Alignment.Start }) {
                      Row().width('100%').height(4).borderRadius(999).backgroundColor($r('app.color.dashboard_progress_track'))
                      Row()
                        .width(`${this.getPtTotalSize() > 0 ? Math.max(4, Math.round(site.totalSize * 100 / this.getPtTotalSize())) : 0}%`)
                        .height(4)
                        .borderRadius(999)
                        .backgroundColor($r('app.color.accent_color'))
                    }.width('100%').height(4)

                    Row({ space: 8 }) {
                      Text(`${site.seedingCount}/${site.torrentCount} 做种`)
                        .fontSize(10).fontColor($r('app.color.text_secondary'))
                      Text(`均分享率 ${site.avgRatio.toFixed(2)}`)
                        .fontSize(10).fontColor($r('app.color.text_secondary'))
                      Text(`↑ ${FormatUtils.formatSpeed(site.currentUpSpeed)}`)
                        .fontSize(10)
                        .fontColor(site.currentUpSpeed > 0 ? $r('app.color.upload_color') : $r('app.color.text_hint'))
                      Blank()
                      if (site.errorCount > 0) {
                        Text(`${site.errorCount} 异常`)
                          .fontSize(10).fontWeight(FontWeight.Bold).fontColor($r('app.color.error_color'))
                          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                          .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(6)
                      }
                    }.width('100%')
                  }
                  .width('100%')
                  .padding(11)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(12)
                }, (site: PtSiteAsset) => `${site.domain}_${site.torrentCount}_${site.totalSize}`)
              }.width('100%')
            }
            .constraintSize({ maxHeight: 330 }).scrollBar(BarState.Off)
          }
        } else {
          // Smart Prune Policy Presets
          Row({ space: 6 }) {
            ForEach(['宽松 3天/1.0', '标准 7天/1.0', '严格 14天/2.0'], (label: string, idx: number) => {
              Text(label)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .height(30)
                .fontSize(11)
                .fontWeight(this.prunePresetIndex === idx ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.prunePresetIndex === idx ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
                .backgroundColor(this.prunePresetIndex === idx ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                .borderRadius(999)
                .onClick(() => {
                  this.triggerHaptic();
                  this.prunePresetIndex = idx;
                  this.recomputePruneCandidates();
                })
            }, (label: string, idx: number) => `${idx}_${label}`)
          }.width('100%')

          Text('自动跳过活跃上传及含 keep / 保种 / hr 标签的任务，保障 0 H&R 风险')
            .fontSize(10).fontColor($r('app.color.text_hint')).width('100%')

          if (this.pruneCandidates.length === 0) {
            Column({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(26)
                .fontColor([$r('app.color.success_color')])
              Text('当前策略下无待清理死种')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text('所有已完成任务均在活跃保种期内，可切换“宽松”档位查看更多')
                .fontSize(11).fontColor($r('app.color.text_hint'))
            }
            .width('100%').padding({ top: 24, bottom: 24 }).alignItems(HorizontalAlign.Center)
          } else {
            Row({ space: 8 }) {
              Text(`可安全释盘 ${FormatUtils.formatFileSize(PtAssetAnalyzer.computeTotalReclaimable(this.pruneCandidates))}`)
                .fontSize(12).fontWeight(FontWeight.Bold).fontColor($r('app.color.accent_color'))
              Blank()
              Text(this.selectedPruneHashes.length === this.pruneCandidates.length ? '取消全选' : '全选')
                .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                .onClick(() => {
                  this.triggerHaptic();
                  this.toggleSelectAllPrune();
                })
            }.width('100%')

            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.pruneCandidates, (cand: PruneCandidate) => {
                  Row({ space: 10 }) {
                    Row() {
                      if (this.selectedPruneHashes.includes(cand.torrent.hash)) {
                        SymbolGlyph($r('sys.symbol.checkmark'))
                          .fontSize(10).fontColor([Color.White]).fontWeight(FontWeight.Bold)
                      }
                    }
                    .width(18).height(18).justifyContent(FlexAlign.Center).borderRadius(9)
                    .backgroundColor(this.selectedPruneHashes.includes(cand.torrent.hash)
                      ? $r('app.color.accent_color')
                      : Color.Transparent)
                    .border({ width: 1.5, color: $r('app.color.accent_color') })

                    Column({ space: 3 }) {
                      Row({ space: 6 }) {
                        Text(cand.torrent.name)
                          .fontSize(12).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                        Text(FormatUtils.formatFileSize(cand.reclaimableBytes))
                          .fontSize(11).fontWeight(FontWeight.Bold).fontColor($r('app.color.warning_color'))
                      }.width('100%')

                      Text(`${cand.siteDomain} · ${cand.safetyReason}`)
                        .fontSize(10).fontColor($r('app.color.text_secondary'))
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                  }
                  .width('100%')
                  .padding(10)
                  .backgroundColor(this.selectedPruneHashes.includes(cand.torrent.hash)
                    ? $r('app.color.dashboard_surface_info')
                    : $r('app.color.modal_input_bg'))
                  .border({
                    width: 1,
                    color: this.selectedPruneHashes.includes(cand.torrent.hash)
                      ? $r('app.color.accent_color')
                      : $r('app.color.dashboard_border_soft')
                  })
                  .borderRadius(12)
                  .onClick(() => {
                    this.triggerHaptic();
                    this.togglePruneHash(cand.torrent.hash);
                  })
                }, (cand: PruneCandidate) => `${cand.torrent.hash}_${this.selectedPruneHashes.includes(cand.torrent.hash)}`)
              }.width('100%')
            }
            .constraintSize({ maxHeight: 220 }).scrollBar(BarState.Off)

            Row() {
              Text('同时删除硬盘文件以释放空间')
                .fontSize(12).fontColor($r('app.color.text_primary')).layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.pruneDeleteFiles })
                .selectedColor($r('app.color.error_color'))
                .onChange((isOn: boolean) => { this.pruneDeleteFiles = isOn; })
            }.width('100%')

            Button(this.isExecutingPrune
              ? '清理中…'
              : (this.selectedPruneHashes.length > 0
                ? `安全清理 ${this.selectedPruneHashes.length} 项（释放 ${FormatUtils.formatFileSize(this.getSelectedPruneBytes())}）`
                : '请勾选要清理的死种'))
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontColor(Color.White)
              .backgroundColor(this.selectedPruneHashes.length > 0 ? $r('app.color.error_color') : $r('app.color.text_hint'))
              .borderRadius(999)
              .enabled(this.selectedPruneHashes.length > 0 && !this.isExecutingPrune)
              .onClick(() => {
                this.handleExecutePrune();
              })
          }
        }
      }
      .width('100%')
    }
  }

  @Builder
  mediaServerSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingMediaServer) {
          this.showMediaServerSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        TpSheetHeader({
          title: '媒体库联动与一键观影',
          subtitle: '下载完成自动通知媒体库刮削入库，详情页一键直达观影',
          onClose: () => {
            if (!this.isSavingMediaServer) {
              this.showMediaServerSheet = false;
            }
          }
        })

        TpSegmentedControl({
          items: ['Emby', 'Jellyfin', 'Plex'],
          selectedIndex: this.mediaServerTypeIndex,
          controlHeight: 36,
          fontSize: 12,
          onSelect: (idx: number) => {
            this.mediaServerTypeIndex = idx;
          }
        })

        Column({ space: 6 }) {
          Text('媒体服务器地址').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TpFormField({
            placeholder: '如 http://192.168.1.10:8096 或 https://emby.example.com',
            value: this.mediaServerUrlInput,
            inputHeight: 40,
            onValueChange: (v: string) => { this.mediaServerUrlInput = v; }
          })
        }

        Column({ space: 6 }) {
          Text(this.mediaServerTypeIndex === 2 ? 'X-Plex-Token' : 'API Key').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '在媒体服务器后台生成的 API Key / Token', text: this.mediaServerKeyInput })
            .type(InputType.Password)
            .height(42)
            .borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((v: string) => { this.mediaServerKeyInput = v; })
        }

        Row() {
          Text('任务下载完成自动触发媒体库扫描')
            .fontSize(12).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.mediaServerAutoRefresh })
            .selectedColor($r('app.color.accent_color'))
            .onChange((v: boolean) => { this.mediaServerAutoRefresh = v; })
        }.width('100%')

        Divider().color($r('app.color.dashboard_border_soft'))

        Column({ space: 6 }) {
          Text('可选：NAS 路径 → WebDAV / SMB 观影映射').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
          TpFormField({
            placeholder: 'NAS 保存根目录（如 /downloads/movies）',
            value: this.mediaServerNasRootInput,
            inputHeight: 38,
            onValueChange: (v: string) => { this.mediaServerNasRootInput = v; }
          })
          TpFormField({
            placeholder: '映射观影前缀（如 https://nas:5006/movies 或 smb://...）',
            value: this.mediaServerPlayBaseInput,
            inputHeight: 38,
            onValueChange: (v: string) => { this.mediaServerPlayBaseInput = v; }
          })
        }

        if (this.mediaServerTestStatus.length > 0) {
          Text(this.mediaServerTestStatus)
            .fontSize(12)
            .fontColor(this.mediaServerTestStatus.includes('成功') || this.mediaServerTestStatus.includes('已通知')
              ? $r('app.color.success_color')
              : $r('app.color.warning_color'))
            .width('100%')
        }

        Row({ space: 8 }) {
          Button(this.isTestingMediaServer ? '测试中…' : '测试连接')
            .layoutWeight(1).height(40).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color')).backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .enabled(!this.isTestingMediaServer && !this.isSavingMediaServer)
            .onClick(() => { this.handleTestMediaServer(); })

          Button('立即扫描入库')
            .layoutWeight(1).height(40).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .enabled(!this.isTestingMediaServer && !this.isSavingMediaServer)
            .onClick(() => { this.handleTriggerMediaScanNow(); })
        }.width('100%')

        Button(this.isSavingMediaServer ? '保存中…' : '保存配置')
          .width('100%').height(44).fontSize(14).fontColor(Color.White)
          .backgroundColor($r('app.color.accent_color')).borderRadius(999)
          .enabled(!this.isSavingMediaServer)
          .onClick(() => { this.handleSaveMediaServerConfig(); })
      }
      .width('100%')
    }
  }
}
