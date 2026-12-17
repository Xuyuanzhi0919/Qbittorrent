import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { QbittorrentService } from '../service/QbittorrentService';
import { TransferInfo } from '../model/TransferInfo';
import { TorrentInfo } from '../model/TorrentInfo';
import { PtAssetAnalyzer } from '../model/PtAssetModel';
import { FormatUtils } from '../common/utils/FormatUtils';
import { AppConstants } from '../common/constants/AppConstants';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppService } from './Index';
import { motion } from '@kit.MultimodalAwarenessKit';

import { ProgressBar } from '../components/ProgressBar';
import { FloatingBottomSheet, CenterAlertDialog, TpAuroraBackdrop, TpBreakpoint, TpFormField, TpGlassCard, TpSpeedChart, TpChartMath, TpHaptics, TpToast } from '../ui';

@Component
export struct DashboardPage {
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @StorageProp('windowBreakpoint') windowBreakpoint: string = TpBreakpoint.SM;
  @StorageLink('currentTabIndex') @Watch('onPollingContextChanged') currentTabIndex: number = 0;
  @StorageLink('isAppForeground') @Watch('onPollingContextChanged') isAppForeground: boolean = true;
  @StorageLink('pollingInterval') @Watch('onPollingContextChanged') pollingInterval: number = AppConstants.DEFAULT_POLLING_INTERVAL;
  @State isLoading: boolean = false;
  @State isPullRefreshing: boolean = false;
  @State dlSpeed: number = 0;
  @State ulSpeed: number = 0;
  @State dlData: number = 0;
  @State ulData: number = 0;
  @State dlRateLimit: number = 0;
  @State ulRateLimit: number = 0;
  @State freeSpaceOnDisk: number = -1;
  @State altSpeedEnabled: boolean = false;
  @State isTogglingAltSpeed: boolean = false;
  @State dhtNodes: number = 0;
  @State connectionStatus: string = '';
  @State totalTorrentCount: number = 0;
  @State downloadingCount: number = 0;
  @State version: string = '';
  @State showStats: boolean = false;
  @State seedingCount: number = 0;
  @State pausedCount: number = 0;
  @State activeTorrents: TorrentInfo[] = [];
  @State averageSpeed: number = 0;
  @State peakSpeed: number = 0;
  @State etaSeconds: number = -1;
  @State totalDownloadedBytes: number = 0;
  @State sessionSeconds: number = 0;
  @State actionMessage: string = '';
  @State @Watch('onAnySheetChanged') pendingDeleteHash: string = '';
  @State expandedTaskHash: string = '';
  @State @Watch('onAnySheetChanged') showGlobalLimitSheet: boolean = false;
  @State globalLimitDlInput: string = '';
  @State globalLimitUlInput: string = '';
  @State isSettingGlobalLimit: boolean = false;
  @State fabX: number = -1;
  @State fabY: number = -1;
  @State pageWidth: number = 0;
  @State limitTop: number = 0;
  @State pageHeight: number = 0;
  @State speedHistory: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  @State dlTrendSamples: number[] = [0, 0];
  @State ulTrendSamples: number[] = [0, 0];
  @State showSpeedTrend: boolean = true;
  @State headerOpacity: number = 0;
  @State headerOffsetY: number = 10;
  @State heroOpacity: number = 0;
  @State heroOffsetY: number = 18;
  @State heroScale: number = 0.96;
  @State bentoOpacity: number = 0;
  @State bentoOffsetY: number = 22;
  @State tasksOpacity: number = 0;
  @State tasksOffsetY: number = 26;
  @State ambientBreath: boolean = false;
  @State fabPressed: boolean = false;
  @State altSpeedPressed: boolean = false;
  @State fabLightSource: hdsEffect.PointLightSourceType = hdsEffect.PointLightSourceType.NONE;

  private isRefreshing: boolean = false;
  private service: QbittorrentService | null = null;
  private refreshInterval: number = -1;
  private actionMessageTimer: number = -1;
  private entranceTimers: number[] = [];
  private sessionStartTime: number = 0;
  private recentSpeedSamples: number[] = [];
  private hasQueuedRefresh: boolean = false;
  private queuedRefreshWithLoading: boolean = false;
  private fabDragStartX: number = 0;
  private fabDragStartY: number = 0;
  private suppressNextFabClick: boolean = false;
  private readonly fabWidth: number = 82;
  private readonly fabHeight: number = 40;
  private holdingHandChangedCallback: Callback<motion.HoldingHandStatus> = (status: motion.HoldingHandStatus): void => {
    this.handleHoldingHandChanged(status);
  };

  aboutToAppear(): void {
    this.service = AppService.getService();
    this.updateVersion();
    this.sessionStartTime = Date.now();
    this.startHoldingHandMonitoring();
    this.playEntranceMotion();
    this.refreshData();
    this.startAutoRefresh();
  }

  aboutToDisappear(): void {
    this.stopHoldingHandMonitoring();
    this.stopAutoRefresh();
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

  private playEntranceMotion(): void {
    const uiContext = this.getUIContext();
    uiContext.animateTo({ curve: curves.springMotion(0.36, 0.82) }, () => {
      this.headerOpacity = 1;
      this.headerOffsetY = 0;
    });
    this.entranceTimers.push(setTimeout(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.40, 0.82) }, () => {
        this.heroOpacity = 1;
        this.heroOffsetY = 0;
        this.heroScale = 1;
      });
    }, 45));
    this.entranceTimers.push(setTimeout(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.42, 0.84) }, () => {
        this.bentoOpacity = 1;
        this.bentoOffsetY = 0;
      });
    }, 95));
    this.entranceTimers.push(setTimeout(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.44, 0.84) }, () => {
        this.tasksOpacity = 1;
        this.tasksOffsetY = 0;
      });
    }, 145));
    this.entranceTimers.push(setTimeout(() => {
      this.ambientBreath = true;
    }, 180));
  }

  private triggerHaptic(_effectId: string = 'haptic.effect.soft'): void {
    TpHaptics.light();
  }

  private onAnySheetChanged(): void {
    const anyOpen: boolean = this.pendingDeleteHash.length > 0 || this.showGlobalLimitSheet;
    AppStorage.setOrCreate('showRootTabBar', !anyOpen);
  }

  private startHoldingHandMonitoring(): void {
    if (!canIUse('SystemCapability.MultimodalAwareness.Motion') || TpBreakpoint.isWide(this.windowBreakpoint)) {
      return;
    }
    try {
      motion.on('holdingHandChanged', this.holdingHandChangedCallback);
      hilog.info(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, 'Holding hand monitoring started');
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG,
        `Holding hand monitoring failed: ${error.code}, ${error.message}`);
    }
  }

  private stopHoldingHandMonitoring(): void {
    try {
      motion.off('holdingHandChanged', this.holdingHandChangedCallback);
      hilog.info(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, 'Holding hand monitoring stopped');
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG,
        `Stop holding hand monitoring failed: ${error.code}, ${error.message}`);
    }
  }

  private handleHoldingHandChanged(status: motion.HoldingHandStatus): void {
    if (this.pageWidth <= 0) {
      return;
    }
    if (status === motion.HoldingHandStatus.LEFT_HAND_HELD) {
      this.moveFabToEdge(true);
      return;
    }
    if (status === motion.HoldingHandStatus.RIGHT_HAND_HELD) {
      this.moveFabToEdge(false);
    }
  }

  private moveFabToEdge(left: boolean): void {
    const targetX: number = left ? 20 : this.pageWidth - this.fabWidth - 20;
    const targetY: number = this.fabY < 0 ?
      this.clampFabY(this.pageHeight - this.rootTabBarReserveHeight - this.fabHeight - 16) :
      this.clampFabY(this.fabY);
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.78) }, () => {
      this.fabX = this.clampFabX(targetX);
      this.fabY = targetY;
    });
  }

  private updatePageSize(width: number, height: number): void {
    this.pageWidth = width;
    this.pageHeight = height;
    if (this.fabX < 0 || this.fabY < 0) {
      this.resetFabPosition();
      return;
    }
    this.fabX = this.clampFabX(this.fabX);
    this.fabY = this.clampFabY(this.fabY);
  }

  private resetFabPosition(): void {
    this.fabX = this.clampFabX(this.pageWidth - this.fabWidth - 20);
    this.fabY = this.clampFabY(this.pageHeight - this.rootTabBarReserveHeight - this.fabHeight - 16);
  }

  private clampFabX(x: number): number {
    if (this.pageWidth <= 0) {
      return 20;
    }
    const maxX: number = Math.max(20, this.pageWidth - this.fabWidth - 20);
    if (x < 20) {
      return 20;
    }
    if (x > maxX) {
      return maxX;
    }
    return x;
  }

  private clampFabY(y: number): number {
    const minY: number = 88;
    if (this.pageHeight <= 0) {
      return minY;
    }
    const maxY: number = Math.max(minY, this.pageHeight - this.rootTabBarReserveHeight - this.fabHeight - 16);
    if (y < minY) {
      return minY;
    }
    if (y > maxY) {
      return maxY;
    }
    return y;
  }

  private attachFabToEdge(): void {
    const centerX: number = this.fabX + this.fabWidth / 2;
    const targetX: number = centerX < this.pageWidth / 2 ? 20 : this.pageWidth - this.fabWidth - 20;
    this.triggerHaptic('haptic.effect.soft');
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.78) }, () => {
      this.fabX = this.clampFabX(targetX);
      this.fabY = this.clampFabY(this.fabY);
    });
  }

  private updateVersion(): void {
    if (this.service) {
      this.service.getVersion().then((version: string) => { this.version = version.trim(); });
    }
  }

  private onPollingContextChanged(): void {
    this.stopAutoRefresh();
    if (this.currentTabIndex === 0 && this.isAppForeground) {
      this.updateVersion();
      this.refreshData();
      this.startAutoRefresh();
    }
  }

  private startAutoRefresh(): void {
    if (this.currentTabIndex !== 0 || !this.isAppForeground) {
      return;
    }
    if (this.refreshInterval === -1) {
      const isActive: boolean = this.downloadingCount > 0 || this.dlSpeed > 0 || this.ulSpeed > 0;
      const interval: number = AppConstants.resolveEffectivePollingMs(this.pollingInterval, isActive);
      this.refreshInterval = setTimeout(() => {
        this.refreshInterval = -1;
        this.refreshData().finally(() => {
          this.startAutoRefresh();
        });
      }, interval);
    }
  }

  private stopAutoRefresh(): void {
    if (this.refreshInterval !== -1) {
      clearTimeout(this.refreshInterval);
      this.refreshInterval = -1;
    }
  }

  private async pauseTorrentByHash(hash: string): Promise<void> {
    if (!this.service || hash.length === 0) {
      return;
    }
    const success = await this.service.pauseTorrents([hash]);
    if (!success) {
      this.showActionMessage('暂停失败');
      return;
    }
    this.showActionMessage('任务已暂停');
    await this.refreshData();
  }

  private showActionMessage(message: string): void {
    TpToast.show(message);
  }

  private requestDeleteTorrent(hash: string): void {
    if (hash.length === 0) {
      return;
    }
    this.pendingDeleteHash = hash;
  }

  private openTorrentDetail(hash: string): void {
    if (hash.length === 0) {
      return;
    }
    AppService.pushPage('TorrentDetail', hash);
  }

  private cancelDeleteTorrent(): void {
    this.pendingDeleteHash = '';
  }

  private async confirmDeleteTorrent(): Promise<void> {
    if (this.pendingDeleteHash.length === 0) {
      return;
    }
    const hash = this.pendingDeleteHash;
    await this.deleteTorrentByHash(hash);
    this.pendingDeleteHash = '';
  }

  private async deleteTorrentByHash(hash: string): Promise<void> {
    if (!this.service || hash.length === 0) {
      return;
    }
    const success = await this.service.deleteTorrents([hash], false);
    await this.refreshData();
    const exists = this.activeTorrents.some((torrent: TorrentInfo) => torrent.hash === hash);
    if (success || !exists) {
      this.showActionMessage('任务已删除');
      return;
    }
    this.showActionMessage('删除失败');
  }

  private async refreshData(showLoading: boolean = false): Promise<void> {
    if (!this.service) {
      this.isPullRefreshing = false;
      return;
    }
    if (this.isRefreshing) {
      this.hasQueuedRefresh = true;
      this.queuedRefreshWithLoading = this.queuedRefreshWithLoading || showLoading;
      return;
    }
    this.isRefreshing = true;
    if (showLoading) {
      this.isLoading = true;
    }

    try {
      const torrents: TorrentInfo[] = await this.service.fetchTorrentList();
      let info: TransferInfo | null = this.service.getLastSyncedTransferInfo();
      if (info === null || info.free_space_on_disk < 0) {
        this.service.resetSyncCache();
        await this.service.fetchSyncedTorrentList();
        const refreshedInfo: TransferInfo | null = this.service.getLastSyncedTransferInfo();
        if (refreshedInfo !== null) {
          info = refreshedInfo;
        }
      }
      if (info === null) {
        info = await this.service.fetchTransferInfo();
      }
      if (info !== null) {
        this.dlSpeed = info.dl_info_speed;
        this.ulSpeed = info.up_info_speed;
        this.dlTrendSamples = TpChartMath.appendSample(this.dlTrendSamples, info.dl_info_speed, 48);
        this.ulTrendSamples = TpChartMath.appendSample(this.ulTrendSamples, info.up_info_speed, 48);
        this.dlData = info.dl_info_data;
        this.ulData = info.up_info_data;
        this.dlRateLimit = info.dl_rate_limit;
        this.ulRateLimit = info.up_rate_limit;
        if (info.free_space_on_disk >= 0) {
          this.freeSpaceOnDisk = info.free_space_on_disk;
        }
        this.altSpeedEnabled = info.use_alt_speed_limits;
        this.dhtNodes = info.dht_nodes;
        this.connectionStatus = info.connection_status;
      }

      this.totalTorrentCount = torrents.length;
      this.seedingCount = torrents.filter((t: TorrentInfo) => t.isCompleted() && !t.isPaused()).length;
      this.downloadingCount = 0;
      this.pausedCount = 0;
      this.totalDownloadedBytes = 0;
      this.etaSeconds = -1;
      const activeTorrents: TorrentInfo[] = [];

      for (const torrent of torrents) {
        if (torrent.isDownloading()) {
          this.downloadingCount++;
          activeTorrents.push(torrent);
        }
        if (torrent.isPaused()) {
          this.pausedCount++;
        }
        this.totalDownloadedBytes += Math.max(0, torrent.downloaded);
        if (torrent.isDownloading() && torrent.eta > 0 && torrent.eta < 8640000) {
          if (this.etaSeconds < 0 || torrent.eta < this.etaSeconds) {
            this.etaSeconds = torrent.eta;
          }
        }
      }
      activeTorrents.sort((a: TorrentInfo, b: TorrentInfo) => b.dlspeed - a.dlspeed);
      this.activeTorrents = activeTorrents.slice(0, 2);

      const totalSpeed = this.getTotalSpeed();
      this.peakSpeed = Math.max(this.peakSpeed, totalSpeed);
      this.pushRecentSpeedSample(totalSpeed);
      this.averageSpeed = this.getRecentAverageSpeed();
      this.sessionSeconds = Math.max(0, Math.floor((Date.now() - this.sessionStartTime) / 1000));
    } catch (err) {
      hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `Dashboard: ${JSON.stringify(err)}`);
    } finally {
      const shouldRefreshAgain: boolean = this.hasQueuedRefresh;
      const nextShowLoading: boolean = this.queuedRefreshWithLoading;
      this.hasQueuedRefresh = false;
      this.queuedRefreshWithLoading = false;
      this.isLoading = false;
      this.isPullRefreshing = false;
      if (shouldRefreshAgain) {
        this.isRefreshing = false;
        this.refreshData(nextShowLoading);
        return;
      }
      this.isRefreshing = false;
    }
  }

  private getTotalSpeed(): number {
    return this.dlSpeed + this.ulSpeed;
  }

  private pushRecentSpeedSample(speed: number): void {
    this.recentSpeedSamples.push(speed);
    if (this.recentSpeedSamples.length > 10) {
      this.recentSpeedSamples.shift();
    }
    const next: number[] = this.speedHistory.slice(1);
    next.push(Math.max(0, speed));
    this.speedHistory = next;
  }

  private getSparkBarHeightByIndex(idx: number): number {
    const sample: number = idx >= 0 && idx < this.speedHistory.length ? this.speedHistory[idx] : 0;
    return this.getSparkBarHeight(sample);
  }

  private getSparkBarHeight(sample: number): number {
    let maxVal: number = 1024;
    for (const s of this.speedHistory) {
      if (s > maxVal) {
        maxVal = s;
      }
    }
    const ratio: number = Math.max(0, Math.min(1, sample / maxVal));
    return Math.round(6 + ratio * 28);
  }

  private isDiskSpaceLow(): boolean {
    return this.freeSpaceOnDisk >= 0 && this.freeSpaceOnDisk < 10 * 1024 * 1024 * 1024;
  }

  private getRecentAverageSpeed(): number {
    if (this.recentSpeedSamples.length === 0) {
      return 0;
    }
    let total = 0;
    for (const sample of this.recentSpeedSamples) {
      total += sample;
    }
    return Math.floor(total / this.recentSpeedSamples.length);
  }

  private getConnectionText(): string {
    if (this.connectionStatus === 'connected') {
      return '公网已连接';
    }
    if (this.connectionStatus === 'firewalled') {
      return '内网';
    }
    if (this.connectionStatus === 'disconnected') {
      return '离线';
    }
    return '检测中';
  }

  private getConnectionColor(): ResourceStr {
    if (this.connectionStatus === 'connected') {
      return $r('app.color.success_color');
    }
    if (this.connectionStatus === 'firewalled') {
      return $r('app.color.accent_color');
    }
    return $r('app.color.error_color');
  }

  private formatDashboardSpeed(bytesPerSecond: number): string {
    if (bytesPerSecond < 1024) {
      return `${bytesPerSecond.toFixed(0)} B/s`;
    }
    const kiloBytes = bytesPerSecond / 1024;
    if (kiloBytes < 10) {
      return `${kiloBytes.toFixed(1)} KB/s`;
    }
    if (kiloBytes < 1000) {
      return `${kiloBytes.toFixed(0)} KB/s`;
    }
    if (bytesPerSecond < 1024 * 1024 * 1024) {
      return `${(bytesPerSecond / (1024 * 1024)).toFixed(2)} MB/s`;
    }
    return `${(bytesPerSecond / (1024 * 1024 * 1024)).toFixed(2)} GB/s`;
  }

  private getAverageSpeedText(): string {
    return this.formatHeroMetricSpeed(this.averageSpeed);
  }

  private getPeakSpeedText(): string {
    return this.formatHeroMetricSpeed(this.peakSpeed);
  }

  private formatHeroMetricSpeed(bytesPerSecond: number): string {
    if (bytesPerSecond < 1024) {
      return `${bytesPerSecond.toFixed(0)} B/s`;
    }
    if (bytesPerSecond < 1024 * 1024) {
      return `${(bytesPerSecond / 1024).toFixed(0)} KB/s`;
    }
    if (bytesPerSecond < 1024 * 1024 * 1024) {
      return `${(bytesPerSecond / (1024 * 1024)).toFixed(1)} MB/s`;
    }
    return `${(bytesPerSecond / (1024 * 1024 * 1024)).toFixed(1)} GB/s`;
  }

  private getEtaText(): string {
    if (this.etaSeconds < 0) {
      return '--';
    }
    return FormatUtils.formatEta(this.etaSeconds);
  }

  private getSessionText(): string {
    const hours = Math.floor(this.sessionSeconds / 3600);
    const minutes = Math.floor((this.sessionSeconds % 3600) / 60);
    const seconds = this.sessionSeconds % 60;
    const hh = hours.toString().padStart(2, '0');
    const mm = minutes.toString().padStart(2, '0');
    const ss = seconds.toString().padStart(2, '0');
    return `${hh}:${mm}:${ss}`;
  }

  private getTaskProgressText(torrent: TorrentInfo): string {
    return `${Math.floor(torrent.progress * 100)}%`;
  }

  private getTaskDownloadedText(torrent: TorrentInfo): string {
    let downloadedBytes = torrent.size - torrent.amount_left;
    if (downloadedBytes <= 0 && torrent.progress > 0 && torrent.size > 0) {
      downloadedBytes = Math.floor(torrent.progress * torrent.size);
    }
    if (downloadedBytes <= 0) {
      downloadedBytes = torrent.downloaded;
    }
    return `已下载 ${FormatUtils.formatFileSize(Math.max(0, downloadedBytes))} / ${FormatUtils.formatFileSize(torrent.size)}`;
  }

  private getTaskSpeedText(torrent: TorrentInfo): string {
    const dl = `↓ ${this.formatDashboardSpeed(torrent.dlspeed)}`;
    const ul = `↑ ${this.formatDashboardSpeed(torrent.upspeed)}`;
    return `${this.getTaskProgressText(torrent)} · ${dl} ${ul}`;
  }

  private getTaskEtaText(torrent: TorrentInfo): string {
    if (torrent.eta > 0 && torrent.eta < 8640000) {
      return `剩余 ${FormatUtils.formatEta(torrent.eta)}`;
    }
    return '剩余 --';
  }

  private getTaskPeersText(torrent: TorrentInfo): string {
    const peers = torrent.num_leechs + torrent.num_seeds;
    return `${peers} peers`;
  }

  private getTaskTypeText(torrent: TorrentInfo): string {
    const name = torrent.name.toLowerCase();
    if (name.endsWith('.mp4') || name.endsWith('.mkv') || name.endsWith('.avi')) {
      return '视频文件';
    }
    if (name.endsWith('.iso')) {
      return '系统镜像';
    }
    if (name.endsWith('.zip') || name.endsWith('.rar') || name.endsWith('.7z')) {
      return '压缩文件';
    }
    return '下载任务';
  }

  private getTaskProgressWidth(torrent: TorrentInfo): string {
    if (torrent.progress <= 0) {
      return '0%';
    }
    const percent: number = Math.min(100, Math.max(2, Math.floor(torrent.progress * 100)));
    return `${percent}%`;
  }

  private getTaskRenderKey(torrent: TorrentInfo): string {
    return `${torrent.hash}_${torrent.state}_${Math.floor(torrent.progress * 1000)}_${torrent.dlspeed}_${torrent.upspeed}_${torrent.num_seeds}_${torrent.num_leechs}`;
  }

  private getGlobalLimitSummaryText(): string {
    const dlText: string = this.dlRateLimit > 0
      ? `↓ ${this.formatDashboardSpeed(this.dlRateLimit)}` : '↓ 不限速';
    const ulText: string = this.ulRateLimit > 0
      ? `↑ ${this.formatDashboardSpeed(this.ulRateLimit)}` : '↑ 不限速';
    return `${dlText}  ${ulText}`;
  }

  private openGlobalLimitSheet(): void {
    const dlKbs: number = this.dlRateLimit > 0 ? Math.round(this.dlRateLimit / 1024) : 0;
    const ulKbs: number = this.ulRateLimit > 0 ? Math.round(this.ulRateLimit / 1024) : 0;
    this.globalLimitDlInput = dlKbs > 0 ? dlKbs.toString() : '';
    this.globalLimitUlInput = ulKbs > 0 ? ulKbs.toString() : '';
    this.showGlobalLimitSheet = true;
  }

  private async handleToggleAltSpeed(): Promise<void> {
    if (!this.service || this.isTogglingAltSpeed) {
      return;
    }
    this.isTogglingAltSpeed = true;
    const result = await this.service.toggleSpeedLimitsModeWithResult();
    this.isTogglingAltSpeed = false;
    if (result.success) {
      this.altSpeedEnabled = await this.service.fetchSpeedLimitsMode();
      this.showActionMessage(this.altSpeedEnabled ? '已开启备用限速（龟速模式）' : '已关闭备用限速');
      await this.refreshData();
    } else {
      this.showActionMessage(result.error.length > 0 ? `切换备用限速失败：${result.error}` : '切换备用限速失败');
    }
  }

  private async handleSetGlobalLimit(): Promise<void> {
    if (!this.service) {
      return;
    }
    const dlKbs: number = parseInt(this.globalLimitDlInput);
    const ulKbs: number = parseInt(this.globalLimitUlInput);
    const dlBytes: number = isNaN(dlKbs) || dlKbs < 0 ? 0 : dlKbs * 1024;
    const ulBytes: number = isNaN(ulKbs) || ulKbs < 0 ? 0 : ulKbs * 1024;
    this.isSettingGlobalLimit = true;
    const dlOk: boolean = await this.service.setGlobalDownloadLimit(dlBytes);
    const ulOk: boolean = await this.service.setGlobalUploadLimit(ulBytes);
    this.isSettingGlobalLimit = false;
    this.showGlobalLimitSheet = false;
    this.showActionMessage(dlOk && ulOk ? '全局限速已设置' : '部分设置失败');
    await this.refreshData();
  }

  private toggleTaskExpanded(hash: string): void {
    this.triggerHaptic('haptic.effect.soft');
    this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
      if (this.expandedTaskHash === hash) {
        this.expandedTaskHash = '';
        return;
      }
      this.expandedTaskHash = hash;
    });
  }

  build() {
    Stack() {
      TpAuroraBackdrop()

      Refresh({ refreshing: $$this.isPullRefreshing }) {
        Scroll() {
          Column() {
            Column({ space: 10 }) {
              this.headerSection()
              if (TpBreakpoint.isWide(this.windowBreakpoint)) {
                Row({ space: 12 }) {
                  Column({ space: 10 }) {
                    this.heroSection()
                    this.quickControlStrip()
                  }
                  .layoutWeight(52)

                  Column({ space: 10 }) {
                    this.speedTrendCard()
                  }
                  .layoutWeight(48)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
              } else {
                this.heroSection()
                this.quickControlStrip()
                this.speedTrendCard()
              }
              this.bentoGrid()

              if (this.freeSpaceOnDisk > 0 && this.freeSpaceOnDisk < PtAssetAnalyzer.LOW_DISK_THRESHOLD_BYTES) {
                this.lowDiskWarningBanner()
              }

              this.tasksSection()
            }
            .width('100%')
            .constraintSize({ maxWidth: 1120 })
            .padding({ left: 16, right: 16, top: 56, bottom: this.rootTabBarReserveHeight + 66 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
        .scrollBar(BarState.Off)
        .align(Alignment.Top).edgeEffect(EdgeEffect.Spring)
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .blur(this.showGlobalLimitSheet || this.pendingDeleteHash.length > 0 ? 16 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })
      }
      .onRefreshing(() => {
        this.isPullRefreshing = true;
        this.refreshData(false);
      })

      if (this.pendingDeleteHash.length > 0) {
        this.deleteConfirmDialog()
      }
      if (this.showGlobalLimitSheet) {
        this.globalLimitSheet()
      }
      if (this.pendingDeleteHash.length === 0 && !this.showGlobalLimitSheet) {
        this.newTaskFloatingButton()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
    .onAreaChange((_old: Area, newV: Area) => {
      this.updatePageSize(newV.width as number, newV.height as number);
    })
  }

  @Builder
  speedTrendCard() {
    TpGlassCard({ cardPadding: 14, contentSpace: 10 }) {
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.dot_radiowaves_left_and_right'))
            .fontSize(15)
            .fontColor([$r('app.color.accent_color')])
          Text('实时速率趋势')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
        }
        Blank()
        Text(this.showSpeedTrend ? '收起' : '展开')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.accent_color'))
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
          .onClick(() => {
            this.triggerHaptic();
            this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.84) }, () => {
              this.showSpeedTrend = !this.showSpeedTrend;
            });
          })
      }
      .width('100%')

      if (this.showSpeedTrend) {
        TpSpeedChart({
          dlSamples: this.dlTrendSamples,
          ulSamples: this.ulTrendSamples,
          chartHeight: 100
        })
      }
    }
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
    .backgroundColor($r('app.color.glass_bg_card'))
    .backdropBlur(20)
    .border({
      width: 1,
      color: $r('app.color.glass_border')
    })
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  deleteConfirmDialog() {
    CenterAlertDialog({
      iconResource: $r('sys.symbol.trash'),
      iconColor: $r('app.color.error_color'),
      iconBgColor: $r('app.color.dashboard_surface_danger'),
      onDismiss: () => {
        this.cancelDeleteTorrent();
      }
    }) {
      Column({ space: 6 }) {
        Text('删除任务')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('只删除任务，不删除已下载文件。')
          .fontSize(13)
          .fontWeight(FontWeight.Normal)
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
          .onClick(() => {
            this.cancelDeleteTorrent();
          })
        Button('删除')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.error_color'))
          .borderRadius(999)
          .onClick(() => {
            this.confirmDeleteTorrent();
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
  }

  @Builder
  headerSection() {
    Row() {
      Column({ space: 2 }) {
        Text('仪表盘').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).letterSpacing(-0.4)
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      Row({ space: 6 }) {
        if (this.connectionStatus === 'connected') {
          Image($r('app.media.tp_online')).width(8).height(8)
        } else {
          Row().width(8).height(8).borderRadius(4).backgroundColor(this.getConnectionColor())
        }
        Text(this.getConnectionText()).fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      }
      .height(30).padding({ left: 12, right: 12 }).backgroundColor($r('app.color.card_background')).borderRadius(999)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
    }
    .width('100%').height(38)
    .opacity(this.headerOpacity)
    .translate({ y: this.headerOffsetY })
  }

  @Builder
  lowDiskWarningBanner() {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(`磁盘剩余空间偏低（${FormatUtils.formatFileSize(this.freeSpaceOnDisk)}）`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.warning_color'))
        Text('建议通过智能清盘参谋安全清理达标死种，避免爆盘')
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('智能清盘')
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.warning_color'))
        .borderRadius(999)
        .onClick(() => {
          TpHaptics.light();
          AppStorage.setOrCreate('currentTabIndex', 2);
          AppStorage.setOrCreate('openPtPruneToken', Date.now());
        })
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 11, bottom: 11 })
    .borderRadius(16)
    .backgroundColor($r('app.color.dashboard_surface_warning'))
    .border({ width: 1, color: $r('app.color.download_warn_border') })
  }

  @Builder
  newTaskFloatingButton() {
    Stack() {
      Row({ space: 7 }) {
        Image($r('app.media.tp_plus')).width(16).height(16)
        Text('新建').fontSize(13).fontWeight(FontWeight.Bold).fontColor(Color.White)
      }
      .width(this.fabWidth).height(this.fabHeight).justifyContent(FlexAlign.Center)
      .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
      .borderRadius(99)
      .shadow({ radius: this.fabPressed ? 8 : 16, color: '#400A59F7', offsetY: this.fabPressed ? 3 : 6 })
      .scale({ x: this.fabPressed ? 0.93 : 1, y: this.fabPressed ? 0.93 : 1 })
      .animation({ curve: curves.springMotion(0.32, 0.72) })
      .visualEffect(
        new hdsEffect.HdsEffectBuilder()
          .pointLight({
            sourceType: this.fabLightSource,
            illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
          })
          .buildEffect()
      )
      .position({ x: this.fabX < 0 ? this.clampFabX(this.pageWidth - this.fabWidth - 20) : this.fabX,
        y: this.fabY < 0 ? this.clampFabY(this.pageHeight - this.rootTabBarReserveHeight - this.fabHeight - 16) : this.fabY })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.fabPressed = true;
          this.fabLightSource = hdsEffect.PointLightSourceType.BRIGHT;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.fabPressed = false;
          this.fabLightSource = hdsEffect.PointLightSourceType.NONE;
        }
      })
      .gesture(
        PanGesture({ fingers: 1 })
          .onActionStart(() => {
            this.fabDragStartX = this.fabX < 0 ? this.clampFabX(this.pageWidth - this.fabWidth - 20) : this.fabX;
            this.fabDragStartY = this.fabY < 0 ? this.clampFabY(this.pageHeight - this.rootTabBarReserveHeight - this.fabHeight - 16) : this.fabY;
            this.suppressNextFabClick = false;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (Math.abs(event.offsetX) > 4 || Math.abs(event.offsetY) > 4) {
              this.suppressNextFabClick = true;
            }
            this.fabX = this.clampFabX(this.fabDragStartX + event.offsetX);
            this.fabY = this.clampFabY(this.fabDragStartY + event.offsetY);
          })
          .onActionEnd(() => {
            if (this.suppressNextFabClick) {
              this.attachFabToEdge();
            }
          })
      )
      .onClick(() => {
        if (this.suppressNextFabClick) {
          this.suppressNextFabClick = false;
          return;
        }
        this.triggerHaptic('haptic.effect.soft');
        AppService.pushPage('AddTorrent');
      })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  heroGlassBackdrop() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image($r('app.media.tp_hero_glass_bg'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)

      // Left-to-right cobalt scrim guaranteeing high contrast for live speed digits
      Row()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 90,
          colors: [['#7A08266E', 0], ['#3D0A3A9C', 0.52], ['#1408266E', 1]]
        })

      // Top & bottom subtle vertical vignette matching hero-wave composition
      Row()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 0,
          colors: [['#9904184D', 0], ['#0004184D', 0.42], ['#0004184D', 0.65], ['#5504184D', 1]]
        })

      // Gentle breathing ambient glow harmonized with the 3D crystal sculpture
      Row()
        .width(150)
        .height(150)
        .borderRadius(75)
        .backgroundColor('#60A5FA')
        .opacity(this.ambientBreath ? 0.22 : 0.08)
        .scale({ x: this.ambientBreath ? 1.12 : 0.94, y: this.ambientBreath ? 1.12 : 0.94 })
        .blur(38)
        .position({ x: '62%', y: -42 })
        .animation({
          duration: 3200,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })
    }
    .width('100%')
    .height('100%')
    .clip(true)
  }

  @Builder
  heroSection() {
    Column({ space: 6 }) {
        Row() {
          Row({ space: 6 }) {
            Row()
              .width(7)
              .height(7)
              .borderRadius(3.5)
              .backgroundColor(this.getTotalSpeed() > 0 ? '#4ADE80' : '#93C5FD')
              .opacity(this.ambientBreath ? 1 : 0.45)
              .animation({
                duration: 1500,
                curve: Curve.EaseInOut,
                iterations: -1,
                playMode: PlayMode.Alternate
              })
            Text('实时总速率').fontSize(12).fontWeight(FontWeight.Medium).fontColor('#DBEAFE')
          }
          Blank()
          Row({ space: 5 }) {
            Text(`qB ${this.version || '--'}`).fontSize(11).fontWeight(FontWeight.Medium).fontColor(Color.White)
            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(10)
              .fontColor(['#DBEAFE'])
              .rotate({ angle: this.showStats ? 180 : 0 })
              .animation({ duration: 220, curve: Curve.FastOutSlowIn })
          }
          .padding({ left: 10, right: 9, top: 4, bottom: 4 }).backgroundColor('#29FFFFFF').borderRadius(99)
        }
        .width('100%')

        // Primary speed readout + live 10-bar sparkline trend
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text(this.formatDashboardSpeed(this.getTotalSpeed()))
              .fontSize(32).fontWeight(FontWeight.Bold).fontColor(Color.White)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .letterSpacing(-0.6)
            Text(`本次会话 ↓ ${FormatUtils.formatFileSize(this.dlData)} · ↑ ${FormatUtils.formatFileSize(this.ulData)}`)
              .fontSize(11).fontColor('#DBEAFE')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // Live animated sparkline bars (direct index binding preserves node identity for smooth height animation)
          Row({ space: 3 }) {
            Row().width(5).height(this.getSparkBarHeightByIndex(0)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(1)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(2)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(3)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(4)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(5)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(6)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(7)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(8)).borderRadius(3).backgroundColor('#73FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
            Row().width(5).height(this.getSparkBarHeightByIndex(9)).borderRadius(3).backgroundColor('#FFFFFF').animation({ duration: 360, curve: Curve.FastOutSlowIn })
          }
          .height(36)
          .alignItems(VerticalAlign.Bottom)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor('#1EFFFFFF')
          .borderRadius(10)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text('平均速率').fontSize(10).fontColor('#BFDBFE')
            Text(this.getAverageSpeedText())
              .fontSize(13).minFontSize(10).maxFontSize(13)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontWeight(FontWeight.Bold)
              .fontColor(Color.White).width('100%')
          }
          .layoutWeight(1).height(46).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
          .padding({ left: 10, right: 6 }).backgroundColor('#29FFFFFF').borderRadius(12)

          Column({ space: 3 }) {
            Text('峰值速率').fontSize(10).fontColor('#BFDBFE')
            Text(this.getPeakSpeedText())
              .fontSize(13).minFontSize(10).maxFontSize(13)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontWeight(FontWeight.Bold)
              .fontColor(Color.White).width('100%')
          }
          .layoutWeight(1).height(46).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
          .padding({ left: 10, right: 6 }).backgroundColor('#29FFFFFF').borderRadius(12)

          Column({ space: 3 }) {
            Text('剩余磁盘').fontSize(10).fontColor('#BFDBFE')
            Text(this.freeSpaceOnDisk >= 0 ? FormatUtils.formatFileSize(this.freeSpaceOnDisk) : '--')
              .fontSize(13).minFontSize(10).maxFontSize(13)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontWeight(FontWeight.Bold)
              .fontColor(Color.White).width('100%')
          }
          .layoutWeight(1).height(46).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
          .padding({ left: 10, right: 6 }).backgroundColor('#29FFFFFF').borderRadius(12)
        }
        .width('100%')
        .margin({ top: 4 })

        if (this.showStats) {
          Column({ space: 5 }) {
            Row() {
              Text(`运行 ${this.getSessionText()} · 预计完成 ${this.getEtaText()}`)
                .fontSize(11).fontColor('#E0EAFF')
              Blank()
              if (this.isDiskSpaceLow()) {
                Text('磁盘空间偏低')
                  .fontSize(10).fontWeight(FontWeight.Bold).fontColor('#FEF08A')
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                  .backgroundColor('#40F59E0B').borderRadius(99)
              }
            }.width('100%')
            Text(`累计下载 ${FormatUtils.formatFileSize(this.totalDownloadedBytes)} · 活动 ${this.downloadingCount} / 做种 ${this.seedingCount}`)
              .fontSize(11).fontColor('#DBEAFE').width('100%')
          }
          .width('100%')
          .padding({ top: 8 })
          .border({ width: { top: 1 }, color: '#26FFFFFF' })
          .transition(
            TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut })
              .combine(TransitionEffect.translate({ y: -6 }))
          )
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 18, right: 18, top: 16, bottom: 15 })
      .borderRadius(24)
      .clip(true)
      .backgroundColor('#0A369D')
      .background(this.heroGlassBackdrop())
      .border({ width: 1, color: '#33FFFFFF' })
      .shadow({ radius: 22, color: '#380A59F7', offsetY: 10 })
      .opacity(this.heroOpacity)
      .scale({ x: this.heroScale, y: this.heroScale })
      .translate({ y: this.heroOffsetY })
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
          this.showStats = !this.showStats;
        });
      })
  }

  @Builder
  quickControlStrip() {
    Row({ space: 10 }) {
      // 1-tap Alt Speed (Turtle Mode) pill
      Row({ space: 8 }) {
        if (this.isTogglingAltSpeed) {
          LoadingProgress().width(16).height(16).color(this.altSpeedEnabled ? Color.White : $r('app.color.accent_color'))
        } else {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(16)
            .fontColor([this.altSpeedEnabled ? Color.White : $r('app.color.accent_color')])
        }
        Column({ space: 1 }) {
          Text('龟速模式')
            .fontSize(13).fontWeight(FontWeight.Bold)
            .fontColor(this.altSpeedEnabled ? Color.White : $r('app.color.text_primary'))
          Text(this.altSpeedEnabled ? '备用限速已开' : '点击一键切换')
            .fontSize(10)
            .fontColor(this.altSpeedEnabled ? '#E0EAFF' : $r('app.color.text_hint'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .height(54)
      .padding({ left: 14, right: 12 })
      .borderRadius(18)
      .backgroundColor(this.altSpeedEnabled ? $r('app.color.accent_color') : $r('app.color.card_background'))
      .border({
        width: 1,
        color: this.altSpeedEnabled ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
      })
      .scale({ x: this.altSpeedPressed ? 0.96 : 1, y: this.altSpeedPressed ? 0.96 : 1 })
      .animation({ curve: curves.springMotion(0.32, 0.78) })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.altSpeedPressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.altSpeedPressed = false;
        }
      })
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.handleToggleAltSpeed();
      })

      // Global Speed Limit pill
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
          .fontSize(16)
          .fontColor([$r('app.color.accent_color')])
        Column({ space: 1 }) {
          Text('全局限速')
            .fontSize(13).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(this.getGlobalLimitSummaryText())
            .fontSize(10).fontColor($r('app.color.text_hint'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .height(54)
      .padding({ left: 14, right: 12 })
      .borderRadius(18)
      .backgroundColor($r('app.color.card_background'))
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .visualEffect(
        new hdsEffect.HdsEffectBuilder()
          .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
          .buildEffect()
      )
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.openGlobalLimitSheet();
      })
    }
    .width('100%')
    .opacity(this.bentoOpacity)
    .translate({ y: this.bentoOffsetY })
  }

  @Builder
  bentoGrid() {
    GridRow({ columns: { sm: 2, md: 4, lg: 4 }, gutter: { x: 10, y: 9 } }) {
      GridCol({ span: 1 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Image($r('app.media.tp_down')).width(7).height(7)
            Text('下载速度').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          Text(this.formatHeroMetricSpeed(this.dlSpeed))
            .fontSize(20).minFontSize(13).maxFontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.dlRateLimit > 0 ? `限速 ${this.formatDashboardSpeed(this.dlRateLimit)}` : '不限速')
            .fontSize(11).fontColor($r('app.color.text_hint'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        .width('100%').height(84).padding({ left: 14, right: 10 }).alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.card_background')).borderRadius(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .visualEffect(
          new hdsEffect.HdsEffectBuilder()
            .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
            .buildEffect()
        )
      }

      GridCol({ span: 1 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Image($r('app.media.tp_up')).width(7).height(7)
            Text('上传速度').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          Text(this.formatHeroMetricSpeed(this.ulSpeed))
            .fontSize(20).minFontSize(13).maxFontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.ulRateLimit > 0 ? `限速 ${this.formatDashboardSpeed(this.ulRateLimit)}` : '不限速')
            .fontSize(11).fontColor($r('app.color.text_hint'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        .width('100%').height(84).padding({ left: 14, right: 10 }).alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.card_background')).borderRadius(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .visualEffect(
          new hdsEffect.HdsEffectBuilder()
            .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
            .buildEffect()
        )
      }

      GridCol({ span: 1 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Image($r('app.media.tp_tasks')).width(7).height(7)
            Text('进行中任务').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          Text(`${this.downloadingCount} / ${this.totalTorrentCount}`)
            .fontSize(20).minFontSize(13).maxFontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(`${this.pausedCount} 已暂停 · ${this.seedingCount} 做种`)
            .fontSize(11).fontColor($r('app.color.text_hint'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        .width('100%').height(84).padding({ left: 14, right: 10 }).alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.card_background')).borderRadius(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .visualEffect(
          new hdsEffect.HdsEffectBuilder()
            .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
            .buildEffect()
        )
      }

      GridCol({ span: 1 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Image($r('app.media.tp_dht')).width(7).height(7)
            Text('DHT 节点').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          Text(this.dhtNodes.toString())
            .fontSize(20).minFontSize(13).maxFontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.dhtNodes > 200 ? '网络健康' : this.dhtNodes > 30 ? '已连接' : '搜索中')
            .fontSize(11).fontColor($r('app.color.text_hint'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        .width('100%').height(84).padding({ left: 14, right: 10 }).alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.card_background')).borderRadius(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .visualEffect(
          new hdsEffect.HdsEffectBuilder()
            .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
            .buildEffect()
        )
      }
    }
    .width('100%')
    .opacity(this.bentoOpacity)
    .translate({ y: this.bentoOffsetY })
  }

  @Builder
  tasksSection() {
    Column({ space: 8 }) {
      Row() {
        Text('活动任务').fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        Text('查看全部 ›').fontSize(12).fontColor($r('app.color.accent_color'))
          .onClick(() => { this.currentTabIndex = 1; })
      }
      .width('100%')
      if (this.isLoading) {
        this.tasksSkeleton()
      } else if (this.activeTorrents.length === 0) {
        this.emptyTaskCard()
      }

      if (!this.isLoading && this.activeTorrents.length > 0) {
        GridRow({ columns: { sm: 1, md: 2, lg: 2 }, gutter: { x: 10, y: 8 } }) {
          ForEach(this.activeTorrents, (torrent: TorrentInfo, index?: number) => {
            GridCol({ span: 1 }) {
              Column({ space: 8 }) {
                this.taskRow(index as number)
                if (this.expandedTaskHash === torrent.hash) {
                  this.taskExpandedPanel(index as number)
                }
              }
              .width('100%')
            }
          }, (torrent: TorrentInfo) => this.getTaskRenderKey(torrent))
        }
        .width('100%')
      }
    }
    .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .opacity(this.tasksOpacity)
    .translate({ y: this.tasksOffsetY })
  }

  @Builder
  tasksSkeleton() {
    Column({ space: 8 }) {
      this.taskSkeletonRow()
      this.taskSkeletonRow()
    }
    .width('100%')
  }

  @Builder
  taskSkeletonRow() {
    Column({ space: 8 }) {
      Row() {
        Column({ space: 6 }) {
          Row()
            .width(162)
            .height(13)
            .backgroundColor($r('app.color.dashboard_border'))
            .borderRadius(999)
          Row()
            .width(196)
            .height(11)
            .backgroundColor($r('app.color.dashboard_surface_muted'))
            .borderRadius(999)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row()
          .width(56)
          .height(24)
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.glass_bg_chip'))
    .borderRadius(18)
  }

  @Builder
  emptyTaskCard() {
    Column({ space: 8 }) {
      Text('暂无活动任务')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .width('100%')
    .padding(14)
    .backgroundColor($r('app.color.dashboard_surface_soft'))
    .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  taskRow(index: number) {
    Column({ space: 5 }) {
      Text(this.activeTorrents[index].name).fontSize(13).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(`${this.getTaskProgressText(this.activeTorrents[index])} · ↓ ${this.formatHeroMetricSpeed(this.activeTorrents[index].dlspeed)} · ${this.getTaskEtaText(this.activeTorrents[index])}`)
        .fontSize(11).fontColor($r('app.color.text_secondary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      ProgressBar({ progress: this.activeTorrents[index].progress, barHeight: 4 })
    }
    .width('100%').height(65).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
    .padding({ left: 12, right: 12 }).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
    .onClick(() => { this.toggleTaskExpanded(this.activeTorrents[index].hash); })
  }

  @Builder
  taskExpandedPanel(index: number) {
    Column({ space: 8 }) {
      Text(this.getTaskDownloadedText(this.activeTorrents[index]))
        .fontSize(11)
        .fontWeight(FontWeight.Normal)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(8)
          .backgroundColor($r('app.color.dashboard_progress_track'))
          .borderRadius(999)
        Row()
          .width(this.getTaskProgressWidth(this.activeTorrents[index]))
          .height(8)
          .linearGradient({
            angle: 90,
            colors: [
              ['#2D7DFF', 0],
              ['#6AAFFF', 1]
            ]
          })
          .borderRadius(999)
      }
      .width('100%')

      Row() {
        Text(this.getTaskSpeedText(this.activeTorrents[index]))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.accent_color'))
        Blank()
        Text(this.getTaskEtaText(this.activeTorrents[index]))
          .fontSize(11)
          .fontWeight(FontWeight.Normal)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')

      Row() {
        Text(`${this.getTaskPeersText(this.activeTorrents[index])} · ${this.getTaskTypeText(this.activeTorrents[index])}`)
          .fontSize(10)
          .fontWeight(FontWeight.Normal)
          .fontColor($r('app.color.tab_inactive_fg'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Row({ space: 4 }) {
          Text('详情')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .border({ width: 1, color: $r('app.color.download_selected_border') })
        .borderRadius(999)
        .onClick(() => {
          this.openTorrentDetail(this.activeTorrents[index].hash);
        })

        Row({ space: 4 }) {
          Text('暂停')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.card_background'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.pauseTorrentByHash(this.activeTorrents[index].hash);
        })

        Row({ space: 4 }) {
          Text('删除')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.error_color'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_danger'))
        .border({ width: 1, color: $r('app.color.download_warn_border') })
        .borderRadius(999)
        .onClick(() => {
          this.requestDeleteTorrent(this.activeTorrents[index].hash);
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.dashboard_surface_soft'))
    .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
    .transition(
      TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
        .combine(TransitionEffect.translate({ y: -6 }))
    )
  }

  private overlapsLimitCard(): boolean {
    return this.fabY < this.limitTop + 55 && this.fabY + this.fabHeight > this.limitTop + 4;
  }

  @Builder
  globalSpeedLimitCard() {
    Row() {
      Column({ space: 3 }) {
        Text('全局限速').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(this.getGlobalLimitSummaryText()).fontSize(12).fontColor($r('app.color.text_secondary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)
      Text('修改').fontSize(12).fontColor($r('app.color.accent_color'))
        .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    }
    .height(59)
    .padding({
      left: this.overlapsLimitCard() && this.fabX < this.pageWidth / 2 ? this.fabWidth + 18 : 16,
      right: this.overlapsLimitCard() && this.fabX >= this.pageWidth / 2 ? this.fabWidth + 18 : 16
    })
    .onAreaChange((_previous: Area, area: Area) => {
      this.limitTop = area.globalPosition.y as number;
    })
    .backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .onClick(() => { this.openGlobalLimitSheet(); })
  }

  @Builder
  globalLimitSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSettingGlobalLimit) {
          this.showGlobalLimitSheet = false;
        }
      }
    }) {
      this.globalLimitSheetContent()
    }
  }

  @Builder
  globalLimitSheetContent() {
    Column({ space: 0 }) {
      Column({ space: 6 }) {
        Text('全局限速')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text(this.altSpeedEnabled ? '龟速模式 · 已开启' : '龟速模式 · 已关闭').fontSize(12)
          .fontColor($r('app.color.accent_color'))
          .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .onClick(() => { this.handleToggleAltSpeed(); })
        Text('对所有任务生效，0 或留空表示不限速')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ bottom: 20 })

      Column({ space: 8 }) {
        TpFormField({
          label: '↓ 下载速度上限（KB/s）',
          placeholder: '0 = 不限速',
          value: this.globalLimitDlInput,
          inputType: InputType.Number,
          inputHeight: 48,
          onValueChange: (v: string) => {
            this.globalLimitDlInput = v;
          }
        })
        Row({ space: 8 }) {
          this.speedPresetChip('不限速', '', true)
          this.speedPresetChip('1 MB/s', '1024', true)
          this.speedPresetChip('5 MB/s', '5120', true)
          this.speedPresetChip('10 MB/s', '10240', true)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ bottom: 20 })

      Column({ space: 8 }) {
        TpFormField({
          label: '↑ 上传速度上限（KB/s）',
          placeholder: '0 = 不限速',
          value: this.globalLimitUlInput,
          inputType: InputType.Number,
          inputHeight: 48,
          onValueChange: (v: string) => {
            this.globalLimitUlInput = v;
          }
        })
        Row({ space: 8 }) {
          this.speedPresetChip('不限速', '', false)
          this.speedPresetChip('512 KB', '512', false)
          this.speedPresetChip('1 MB/s', '1024', false)
          this.speedPresetChip('2 MB/s', '2048', false)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ bottom: 28 })

      Button(this.isSettingGlobalLimit ? '设置中...' : '确认设置')
        .width('100%')
        .height(50)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.dashboard_primary_action_fg'))
        .backgroundColor($r('app.color.dashboard_primary_action_bg'))
        .borderRadius(999)
        .enabled(!this.isSettingGlobalLimit)
        .onClick(() => {
          this.handleSetGlobalLimit();
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  speedPresetChip(label: string, value: string, isDownload: boolean) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(
        (isDownload ? this.globalLimitDlInput : this.globalLimitUlInput) === value
          ? $r('app.color.accent_color')
          : $r('app.color.text_secondary')
      )
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .backgroundColor(
        (isDownload ? this.globalLimitDlInput : this.globalLimitUlInput) === value
          ? $r('app.color.dashboard_surface_info')
          : $r('app.color.dashboard_surface_soft')
      )
      .borderRadius(999)
      .onClick(() => {
        if (isDownload) {
          this.globalLimitDlInput = value;
        } else {
          this.globalLimitUlInput = value;
        }
      })
  }

  @Builder
  primaryActionChip(title: string, action: () => void) {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(16)
        .fontColor([$r('app.color.dashboard_primary_action_fg')])
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.dashboard_primary_action_fg'))
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.dashboard_primary_action_bg'))
    .borderRadius(999)
    .onClick(action)
  }

  @Builder
  secondaryActionChip(title: string, action: () => void) {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.arrow_up_right'))
        .fontSize(16)
        .fontColor([$r('app.color.accent_color')])
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.card_background'))
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(999)
    .onClick(action)
  }
}
