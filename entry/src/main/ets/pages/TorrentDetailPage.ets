import { curves } from '@kit.ArkUI';
import { common, Want } from '@kit.AbilityKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { ProgressBar } from '../components/ProgressBar';
import { TorrentBadge } from '../components/TorrentListItem';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { QbittorrentService } from '../service/QbittorrentService';
import { MediaServerActionResult, MediaServerService } from '../service/MediaServerService';
import { TorrentInfo } from '../model/TorrentInfo';
import { TorrentFile } from '../model/TorrentFile';
import { TorrentTracker } from '../model/TorrentTracker';
import { TorrentPeer } from '../model/TorrentPeer';
import { TorrentProperties } from '../model/TorrentProperties';
import { TorrentPeersSync } from '../model/TorrentPeersSync';
import { FormatUtils } from '../common/utils/FormatUtils';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';
import {
  FloatingBottomSheet,
  CenterAlertDialog,
  TpAuroraBackdrop,
  TpTopBar,
  TpEmptyCard,
  TpGlassCard,
  TpPieceHeatmap,
  TpSegmentedControl,
  TpChartMath,
  TpHaptics
} from '../ui';

@Component
export struct TorrentDetailPage {
  private service: QbittorrentService = AppService.getService();
  @StorageLink('isAppForeground') @Watch('onPollingConfigChanged') isAppForeground: boolean = true;
  @StorageLink('pollingInterval') @Watch('onPollingConfigChanged') pollingInterval: number = AppConstants.DEFAULT_POLLING_INTERVAL;
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @Prop @Watch('onTorrentHashChanged') torrentHash: string = '';
  @Prop isEmbeddedPane: boolean = false;
  onDeleted: () => void = () => {};
  @State torrentInfo: TorrentInfo = new TorrentInfo();
  @State files: TorrentFile[] = [];
  @State pieceStates: number[] = [];
  @State fileFilterMode: number = 0; // 0 = 全部, 1 = 仅视频, 2 = 仅字幕
  @State isBatchUpdatingFiles: boolean = false;
  @State trackers: TorrentTracker[] = [];
  @State peers: TorrentPeer[] = [];
  @State properties: TorrentProperties = new TorrentProperties();
  @State showAdvanced: boolean = false;
  @State selectedTab: number = 0;
  @State isLoading: boolean = false;
  @State isPullRefreshing: boolean = false;
  @State actionMessage: string = '';
  @State @Watch('onEmbeddedModalChanged') pendingDeleteMode: string = '';
  @State isActionPending: boolean = false;
  @State @Watch('onEmbeddedModalChanged') pendingFilePriorityIndex: number = -1;
  @State @Watch('onEmbeddedModalChanged') showSpeedLimitSheet: boolean = false;
  @State speedLimitDlInput: string = '';
  @State speedLimitUlInput: string = '';
  @State isSettingSpeedLimit: boolean = false;
  @State @Watch('onEmbeddedModalChanged') showRenameSheet: boolean = false;
  @State renameInput: string = '';
  @State isRenaming: boolean = false;
  @State @Watch('onEmbeddedModalChanged') showLocationSheet: boolean = false;
  @State locationInput: string = '';
  @State isMovingLocation: boolean = false;
  @State @Watch('onEmbeddedModalChanged') showAddTrackerSheet: boolean = false;
  @State newTrackerUrlsInput: string = '';
  @State isSavingTracker: boolean = false;
  @State @Watch('onEmbeddedModalChanged') editingTrackerOrigUrl: string = '';
  @State editingTrackerNewUrl: string = '';
  @State @Watch('onEmbeddedModalChanged') showShareLimitSheet: boolean = false;
  @State shareRatioInput: string = '';
  @State shareTimeInput: string = '';
  @State isSavingShareLimit: boolean = false;
  @State segmentBarWidth: number = 0;
  @State ambientBreath: boolean = false;
  @State contentOpacity: number = 0;
  @State contentOffsetY: number = 14;
  @State ctaPressed: boolean = false;
  @State ctaLightSource: hdsEffect.PointLightSourceType = hdsEffect.PointLightSourceType.NONE;

  private pathStack: NavPathStack = new NavPathStack();
  private contentScroller: Scroller = new Scroller();
  private actionMessageTimer: number = -1;
  private refreshInterval: number = -1;
  private isRefreshing: boolean = false;
  private peerRid: number = 0;
  private hasQueuedRefresh: boolean = false;
  private queuedRefreshWithLoading: boolean = false;
  private queuedRefreshFromPull: boolean = false;

  aboutToAppear(): void {
    this.loadData(true);
    this.startAutoRefresh();
    this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.82) }, () => {
      this.contentOpacity = 1;
      this.contentOffsetY = 0;
    });
    this.ambientBreath = true;
  }

  private onEmbeddedModalChanged(): void {
    if (!this.isEmbeddedPane) {
      return;
    }
    const anyModalOpen: boolean = this.pendingDeleteMode.length > 0 || this.pendingFilePriorityIndex >= 0 ||
      this.showSpeedLimitSheet || this.showRenameSheet || this.showLocationSheet ||
      this.showAddTrackerSheet || this.editingTrackerOrigUrl.length > 0 || this.showShareLimitSheet;
    AppStorage.setOrCreate('showRootTabBar', !anyModalOpen);
  }

  private onTorrentHashChanged(): void {
    if (this.torrentHash.length === 0) {
      return;
    }
    this.torrentInfo = new TorrentInfo();
    this.files = [];
    this.pieceStates = [];
    this.trackers = [];
    this.peers = [];
    this.peerRid = 0;
    this.fileFilterMode = 0;
    this.loadData(true, false);
  }

  private triggerHaptic(_effectId: string = 'haptic.effect.soft'): void {
    TpHaptics.light();
  }

  aboutToDisappear(): void {
    this.stopAutoRefresh();
    if (this.actionMessageTimer !== -1) {
      clearTimeout(this.actionMessageTimer);
      this.actionMessageTimer = -1;
    }
    if (this.isEmbeddedPane) {
      AppStorage.setOrCreate('showRootTabBar', true);
    }
  }

  private onPollingConfigChanged(): void {
    this.stopAutoRefresh();
    if (this.isAppForeground) {
      this.startAutoRefresh();
    }
  }

  private startAutoRefresh(): void {
    if (!this.isAppForeground) {
      return;
    }
    if (this.refreshInterval === -1) {
      const interval: number = this.pollingInterval >= 1000 ? this.pollingInterval : AppConstants.DEFAULT_POLLING_INTERVAL;
      this.refreshInterval = setInterval(() => {
        this.loadData();
      }, interval);
    }
  }

  private stopAutoRefresh(): void {
    if (this.refreshInterval !== -1) {
      clearInterval(this.refreshInterval);
      this.refreshInterval = -1;
    }
  }

  private async loadData(showLoading: boolean = false, showPullRefresh: boolean = false): Promise<void> {
    if (this.isRefreshing) {
      if (showPullRefresh) {
        this.isPullRefreshing = true;
      }
      this.hasQueuedRefresh = true;
      this.queuedRefreshWithLoading = this.queuedRefreshWithLoading || showLoading;
      this.queuedRefreshFromPull = this.queuedRefreshFromPull || showPullRefresh;
      return;
    }
    this.isRefreshing = true;
    if (showLoading) {
      this.isLoading = true;
    }
    if (showPullRefresh) {
      this.isPullRefreshing = true;
    }
    try {
      const torrent: TorrentInfo | null = await this.service.fetchTorrent(this.torrentHash);
      const matched: boolean = torrent !== null;
      if (torrent !== null) {
        this.torrentInfo = torrent;
      }
      hilog.info(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG,
        `TorrentDetail.loadData hash=${this.torrentHash} matched=${matched}`);

      const properties: TorrentProperties | null = await this.service.fetchTorrentProperties(this.torrentHash);
      if (properties !== null) {
        this.properties = properties;
      }

      if (this.selectedTab === 0 || this.pieceStates.length === 0) {
        const fetchedPieces: number[] = await this.service.fetchTorrentPieceStates(this.torrentHash);
        if (fetchedPieces.length > 0) {
          this.pieceStates = fetchedPieces;
        }
      }
      if (this.selectedTab === 3 || this.trackers.length === 0) {
        this.trackers = await this.service.fetchTorrentTrackers(this.torrentHash);
      }
      if (this.selectedTab === 1) {
        this.files = await this.service.fetchTorrentFiles(this.torrentHash);
      }
      if (this.selectedTab === 2) {
        const peerSync: TorrentPeersSync | null = await this.service.fetchTorrentPeers(this.torrentHash, this.peerRid);
        if (peerSync !== null) {
          this.applyPeerSync(peerSync);
        }
      }
    } catch (err) {
      hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `TorrentDetail: ${JSON.stringify(err)}`);
    } finally {
      const shouldRefreshAgain: boolean = this.hasQueuedRefresh;
      const nextShowLoading: boolean = this.queuedRefreshWithLoading;
      const nextShowPullRefresh: boolean = this.queuedRefreshFromPull;
      this.hasQueuedRefresh = false;
      this.queuedRefreshWithLoading = false;
      this.queuedRefreshFromPull = false;
      this.isLoading = false;
      if (shouldRefreshAgain) {
        this.isRefreshing = false;
        if (!nextShowPullRefresh) {
          this.isPullRefreshing = false;
        }
        this.loadData(nextShowLoading, nextShowPullRefresh);
        return;
      }
      this.isPullRefreshing = false;
      this.isRefreshing = false;
    }
  }

  private async onTabChange(index: number): Promise<void> {
    this.selectedTab = index;
    this.contentScroller.scrollEdge(Edge.Top);
    if (index === 1 && this.files.length > 0) {
      return;
    }
    if (index === 2 && this.peers.length > 0) {
      return;
    }
    if (index === 3 && this.trackers.length > 0) {
      return;
    }
    await this.loadData(this.files.length === 0 && this.peers.length === 0 && this.trackers.length === 0);
  }

  private applyPeerSync(peerSync: TorrentPeersSync): void {
    this.peerRid = peerSync.rid;
    if (peerSync.full_update || this.peers.length === 0) {
      this.peers = peerSync.peers;
      return;
    }

    const peerMap: Record<string, TorrentPeer> = {};
    for (const peer of this.peers) {
      peerMap[peer.id] = TorrentPeer.copyFrom(peer);
    }
    const patchIds: string[] = Object.keys(peerSync.peerPatches);
    if (patchIds.length > 0) {
      for (const peerId of patchIds) {
        const patch: Record<string, Object> = peerSync.peerPatches[peerId];
        const existing: TorrentPeer | undefined = peerMap[peerId];
        if (existing !== undefined) {
          existing.applyJson(patch, peerId);
        } else {
          peerMap[peerId] = TorrentPeer.fromJson(patch, peerId);
        }
      }
    } else {
      for (const peer of peerSync.peers) {
        peerMap[peer.id] = peer;
      }
    }
    const removedPeerMap: Record<string, boolean> = {};
    for (const removedId of peerSync.peers_removed) {
      removedPeerMap[removedId] = true;
    }
    const mergedPeers: TorrentPeer[] = [];
    const peerIds: string[] = Object.keys(peerMap);
    for (const peerId of peerIds) {
      if (!removedPeerMap[peerId]) {
        mergedPeers.push(peerMap[peerId]);
      }
    }
    this.peers = mergedPeers;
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

  private notifyTorrentListRefresh(): void {
    const currentValue: Object | undefined = AppStorage.get('torrentListRefreshToken');
    const currentToken: number = typeof currentValue === 'number' ? currentValue : 0;
    AppStorage.setOrCreate('torrentListRefreshToken', currentToken + 1);
  }

  private async handlePrimaryAction(): Promise<void> {
    if (this.isActionPending) {
      return;
    }
    this.isActionPending = true;
    let success = false;
    try {
      if (this.torrentInfo.isPaused()) {
        success = await this.service.resumeTorrents([this.torrentHash]);
        this.showActionMessage(success ? '任务已恢复' : '恢复失败');
      } else {
        success = await this.service.pauseTorrents([this.torrentHash]);
        this.showActionMessage(success ? '任务已暂停' : '暂停失败');
      }
      if (success) {
        this.notifyTorrentListRefresh();
        await this.loadData();
      }
    } finally {
      this.isActionPending = false;
    }
  }

  private async handleReannounce(): Promise<void> {
    if (this.isActionPending) {
      return;
    }
    this.isActionPending = true;
    try {
      const success = await this.service.reannounceTorrents([this.torrentHash]);
      this.showActionMessage(success ? '已重新汇报' : '重新汇报失败');
      if (success) {
        await this.loadData();
      }
    } finally {
      this.isActionPending = false;
    }
  }

  private async handleRecheck(): Promise<void> {
    if (this.isActionPending) {
      return;
    }
    this.isActionPending = true;
    try {
      const success = await this.service.recheckTorrents([this.torrentHash]);
      this.showActionMessage(success ? '已开始强制校验' : '强制校验失败');
      if (success) {
        await this.loadData();
      }
    } finally {
      this.isActionPending = false;
    }
  }

  private async handleRename(): Promise<void> {
    const nextName: string = this.renameInput.trim();
    if (nextName.length === 0 || this.isRenaming) {
      return;
    }
    this.isRenaming = true;
    const ok: boolean = await this.service.renameTorrent(this.torrentHash, nextName);
    this.isRenaming = false;
    this.showRenameSheet = false;
    this.showActionMessage(ok ? '重命名成功' : '重命名失败');
    if (ok) {
      this.notifyTorrentListRefresh();
      await this.loadData();
    }
  }

  private async handleMoveLocation(): Promise<void> {
    const nextPath: string = this.locationInput.trim();
    if (nextPath.length === 0 || this.isMovingLocation) {
      return;
    }
    this.isMovingLocation = true;
    const ok: boolean = await this.service.setLocation([this.torrentHash], nextPath);
    this.isMovingLocation = false;
    this.showLocationSheet = false;
    this.showActionMessage(ok ? '已提交移动路径请求' : '修改路径失败');
    if (ok) {
      await this.loadData();
    }
  }

  private async handleToggleSequential(): Promise<void> {
    const ok: boolean = await this.service.toggleSequentialDownload([this.torrentHash]);
    this.showActionMessage(ok ? '已切换顺序下载' : '切换失败');
    if (ok) {
      await this.loadData();
    }
  }

  private async handleToggleFirstLastPrio(): Promise<void> {
    const ok: boolean = await this.service.toggleFirstLastPiecePrio([this.torrentHash]);
    this.showActionMessage(ok ? '已切换首尾块优先' : '切换失败');
    if (ok) {
      await this.loadData();
    }
  }

  private async handleToggleForceStart(): Promise<void> {
    const next: boolean = !this.torrentInfo.force_start;
    const ok: boolean = await this.service.setForceStart([this.torrentHash], next);
    this.showActionMessage(ok ? (next ? '已开启强制开始' : '已关闭强制开始') : '设置失败');
    if (ok) {
      await this.loadData();
    }
  }

  private async handleToggleSuperSeeding(): Promise<void> {
    const next: boolean = !this.torrentInfo.super_seeding;
    const ok: boolean = await this.service.setSuperSeeding([this.torrentHash], next);
    this.showActionMessage(ok ? (next ? '已开启超级做种' : '已关闭超级做种') : '设置失败');
    if (ok) {
      await this.loadData();
    }
  }

  private async handleQueuePriority(toTop: boolean): Promise<void> {
    const ok: boolean = toTop
      ? await this.service.topPriority([this.torrentHash])
      : await this.service.bottomPriority([this.torrentHash]);
    this.showActionMessage(ok ? (toTop ? '已置顶队列' : '已置底队列') : '队列调整失败');
    if (ok) {
      this.notifyTorrentListRefresh();
      await this.loadData();
    }
  }

  private async handleAddTrackers(): Promise<void> {
    const raw: string = this.newTrackerUrlsInput.trim();
    if (raw.length === 0 || this.isSavingTracker) {
      return;
    }
    const urls: string[] = raw.split('\n').map((u: string) => u.trim()).filter((u: string) => u.length > 0);
    if (urls.length === 0) {
      return;
    }
    this.isSavingTracker = true;
    const ok: boolean = await this.service.addTrackers(this.torrentHash, urls);
    this.isSavingTracker = false;
    this.showAddTrackerSheet = false;
    this.newTrackerUrlsInput = '';
    this.showActionMessage(ok ? `已添加 ${urls.length} 个 Tracker` : '添加 Tracker 失败');
    if (ok) {
      this.trackers = await this.service.fetchTorrentTrackers(this.torrentHash);
    }
  }

  private async handleEditTracker(): Promise<void> {
    const nextUrl: string = this.editingTrackerNewUrl.trim();
    if (nextUrl.length === 0 || this.editingTrackerOrigUrl.length === 0 || this.isSavingTracker) {
      return;
    }
    this.isSavingTracker = true;
    const ok: boolean = await this.service.editTracker(this.torrentHash, this.editingTrackerOrigUrl, nextUrl);
    this.isSavingTracker = false;
    this.editingTrackerOrigUrl = '';
    this.editingTrackerNewUrl = '';
    this.showActionMessage(ok ? 'Tracker 已更新' : '更新 Tracker 失败');
    if (ok) {
      this.trackers = await this.service.fetchTorrentTrackers(this.torrentHash);
    }
  }

  private async handleRemoveTracker(url: string): Promise<void> {
    const ok: boolean = await this.service.removeTrackers(this.torrentHash, [url]);
    this.showActionMessage(ok ? '已删除 Tracker' : '删除 Tracker 失败');
    if (ok) {
      this.trackers = await this.service.fetchTorrentTrackers(this.torrentHash);
    }
  }

  private requestDelete(): void {
    this.pendingDeleteMode = 'pending';
  }

  private cancelDelete(): void {
    this.pendingDeleteMode = '';
  }

  private async handleSetFilePriority(fileIndex: number, priority: number): Promise<void> {
    this.pendingFilePriorityIndex = -1;
    const success: boolean = await this.service.setFilePriority(this.torrentHash, fileIndex, priority);
    if (success) {
      this.files = await this.service.fetchTorrentFiles(this.torrentHash);
      this.showActionMessage('文件优先级已设置');
    } else {
      this.showActionMessage('设置失败');
    }
  }

  private getFilteredFiles(): TorrentFile[] {
    if (this.fileFilterMode === 1) {
      return this.files.filter((f: TorrentFile) => TpChartMath.isVideoFile(f.name));
    }
    if (this.fileFilterMode === 2) {
      return this.files.filter((f: TorrentFile) => TpChartMath.isSubtitleFile(f.name));
    }
    return this.files;
  }

  private async handleBatchFilePriority(mode: string): Promise<void> {
    if (this.isBatchUpdatingFiles || this.files.length === 0) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.isBatchUpdatingFiles = true;
    try {
      const targetFiles: TorrentFile[] = this.getFilteredFiles();
      if (mode === 'only_video') {
        const videoIds: number[] = [];
        const nonVideoIds: number[] = [];
        for (const f of this.files) {
          if (TpChartMath.isVideoFile(f.name) || TpChartMath.isSubtitleFile(f.name)) {
            videoIds.push(f.index);
          } else {
            nonVideoIds.push(f.index);
          }
        }
        if (videoIds.length === 0) {
          this.showActionMessage('未检测到视频或字幕文件');
          return;
        }
        const ok1: boolean = await this.service.setFilesPriority(this.torrentHash, videoIds, 1);
        const ok2: boolean = nonVideoIds.length > 0
          ? await this.service.setFilesPriority(this.torrentHash, nonVideoIds, 0)
          : true;
        if (ok1 && ok2) {
          this.files = await this.service.fetchTorrentFiles(this.torrentHash);
          this.showActionMessage(`已设为仅下载 ${videoIds.length} 个视频/字幕文件`);
        } else {
          this.showActionMessage('批量设置部分失败');
        }
        return;
      }

      const ids: number[] = targetFiles.map((f: TorrentFile) => f.index);
      if (ids.length === 0) {
        this.showActionMessage('当前筛选下没有文件');
        return;
      }
      const priority: number = mode === 'high' ? 6 : (mode === 'skip' ? 0 : 1);
      const ok: boolean = await this.service.setFilesPriority(this.torrentHash, ids, priority);
      if (ok) {
        this.files = await this.service.fetchTorrentFiles(this.torrentHash);
        const label: string = priority === 6 ? '高优先级' : (priority === 0 ? '不下载' : '正常下载');
        this.showActionMessage(`已将 ${ids.length} 个文件设为${label}`);
      } else {
        this.showActionMessage('批量设置失败');
      }
    } finally {
      this.isBatchUpdatingFiles = false;
    }
  }

  private openSpeedLimitSheet(): void {
    const dlKbs: number = this.torrentInfo.dl_limit > 0 ? Math.round(this.torrentInfo.dl_limit / 1024) : 0;
    const ulKbs: number = this.torrentInfo.ul_limit > 0 ? Math.round(this.torrentInfo.ul_limit / 1024) : 0;
    this.speedLimitDlInput = dlKbs > 0 ? dlKbs.toString() : '';
    this.speedLimitUlInput = ulKbs > 0 ? ulKbs.toString() : '';
    this.showSpeedLimitSheet = true;
  }

  private async handleSetSpeedLimit(): Promise<void> {
    const dlKbs: number = parseInt(this.speedLimitDlInput);
    const ulKbs: number = parseInt(this.speedLimitUlInput);
    const dlBytes: number = isNaN(dlKbs) || dlKbs < 0 ? 0 : dlKbs * 1024;
    const ulBytes: number = isNaN(ulKbs) || ulKbs < 0 ? 0 : ulKbs * 1024;
    this.isSettingSpeedLimit = true;
    const dlOk: boolean = await this.service.setDownloadLimit(this.torrentHash, dlBytes);
    const ulOk: boolean = await this.service.setUploadLimit(this.torrentHash, ulBytes);
    this.isSettingSpeedLimit = false;
    this.showSpeedLimitSheet = false;
    this.showActionMessage(dlOk && ulOk ? '限速已设置' : '部分设置失败');
    await this.loadData();
  }

  private async confirmDelete(deleteFiles: boolean): Promise<void> {
    if (this.isActionPending) {
      return;
    }
    this.isActionPending = true;
    this.pendingDeleteMode = '';
    try {
      const success = await this.service.deleteTorrents([this.torrentHash], deleteFiles);
      if (success) {
        this.notifyTorrentListRefresh();
        if (this.isEmbeddedPane) {
          this.onDeleted();
        } else {
          this.pathStack.pop();
        }
        return;
      }
      this.showActionMessage(deleteFiles ? '删除任务和文件失败' : '删除失败');
    } finally {
      this.isActionPending = false;
    }
  }

  private getDownloadedBytes(torrent: TorrentInfo): number {
    let downloadedBytes = torrent.size - torrent.amount_left;
    if (downloadedBytes <= 0 && torrent.progress > 0 && torrent.size > 0) {
      downloadedBytes = Math.floor(torrent.progress * torrent.size);
    }
    if (downloadedBytes <= 0) {
      downloadedBytes = torrent.downloaded;
    }
    return Math.max(0, downloadedBytes);
  }

  private getTaskMetaText(): string {
    return `已下载 ${FormatUtils.formatFileSize(this.getDownloadedBytes(this.torrentInfo))} / ${FormatUtils.formatFileSize(this.getTorrentSize())} · ${this.getEtaText()}`;
  }

  private getEtaText(): string {
    const etaSeconds: number = this.getTorrentEta();
    if (etaSeconds > 0 && etaSeconds < 8640000) {
      return `剩余 ${FormatUtils.formatEta(etaSeconds)}`;
    }
    return '剩余 --';
  }

  private getTorrentSize(): number {
    const totalSize: number = this.properties.total_size;
    if (totalSize > 0) {
      return totalSize;
    }
    return this.torrentInfo.size;
  }

  private getTorrentEta(): number {
    if (this.properties.eta > 0) {
      return this.properties.eta;
    }
    return this.torrentInfo.eta;
  }

  private getTorrentSavePath(): string {
    const savePath: string = this.properties.save_path;
    if (savePath.length > 0) {
      return savePath;
    }
    return this.torrentInfo.save_path;
  }

  private getTorrentAddedOn(): number {
    const additionDate: number = this.properties.addition_date;
    if (additionDate > 0) {
      return additionDate;
    }
    return this.torrentInfo.added_on;
  }

  private getDownloadSpeedText(): string {
    if (this.properties.dl_speed > 0) {
      return FormatUtils.formatSpeed(this.properties.dl_speed);
    }
    return FormatUtils.formatSpeed(this.torrentInfo.dlspeed);
  }

  private getUploadSpeedText(): string {
    if (this.properties.up_speed > 0) {
      return FormatUtils.formatSpeed(this.properties.up_speed);
    }
    return FormatUtils.formatSpeed(this.torrentInfo.upspeed);
  }

  private getPeerMetricText(): string {
    if (this.properties.peers_total > 0) {
      return `${this.properties.peers} / ${this.properties.peers_total}`;
    }
    return (this.peers.length || this.properties.peers || this.torrentInfo.num_leechs).toString();
  }

  private getSeedMetricText(): string {
    if (this.properties.seeds_total > 0) {
      return `${this.properties.seeds} / ${this.properties.seeds_total}`;
    }
    return (this.properties.seeds || this.torrentInfo.num_seeds).toString();
  }

  private getRatioText(): string {
    if (this.properties.share_ratio > 0) {
      return this.properties.share_ratio.toFixed(2);
    }
    if (this.torrentInfo.ratio > 0) {
      return this.torrentInfo.ratio.toFixed(2);
    }
    return '0.00';
  }

  private getTrackerSummaryText(): string {
    if (this.trackers.length > 0) {
      return `Tracker ${this.trackers.length} 个活跃 · DHT 已接入`;
    }
    return 'Tracker 信息加载中';
  }

  private getPrimaryActionText(): string {
    if (this.torrentInfo.isPaused()) {
      return '恢复任务';
    }
    return '暂停任务';
  }

  private getTabTitle(index: number): string {
    if (index === 0) {
      return '概览';
    }
    if (index === 1) {
      return '文件';
    }
    if (index === 2) {
      return 'Peer';
    }
    return 'Tracker';
  }

  private getFilePriorityLabel(priority: number): string {
    if (priority === 0) {
      return '不下载';
    }
    if (priority === 1) {
      return '正常';
    }
    if (priority === 6) {
      return '高';
    }
    if (priority === 7) {
      return '最大';
    }
    return '正常';
  }

  private getTrackerStatusFillColor(tracker: TorrentTracker): ResourceStr {
    if (tracker.status === 2 || tracker.status === 3) {
      return $r('app.color.dashboard_surface_success');
    }
    if (tracker.status === 4) {
      return $r('app.color.dashboard_surface_warning');
    }
    if (tracker.status === 0) {
      return $r('app.color.dashboard_surface_danger');
    }
    return $r('app.color.dashboard_surface_info');
  }

  private getTrackerStatusTextColor(tracker: TorrentTracker): ResourceStr {
    if (tracker.status === 2 || tracker.status === 3) {
      return $r('app.color.success_color');
    }
    if (tracker.status === 4) {
      return $r('app.color.warning_color');
    }
    if (tracker.status === 0) {
      return $r('app.color.error_color');
    }
    return $r('app.color.accent_color');
  }

  private getFileRenderKey(file: TorrentFile, index: number): string {
    return `${index}_${file.name}_${Math.floor(file.progress * 1000)}_${file.priority}_${file.size}`;
  }

  private getPeerRenderKey(peer: TorrentPeer, index: number): string {
    return `${peer.id}_${Math.floor(peer.progress * 1000)}_${peer.dl_speed}_${peer.up_speed}_${index}`;
  }

  private getTrackerRenderKey(tracker: TorrentTracker, index: number): string {
    return `${index}_${tracker.url}_${tracker.status}_${tracker.num_seeds}_${tracker.num_leeches}`;
  }

  private getSpeedLimitSummaryText(): string {
    const dl: number = this.torrentInfo.dl_limit;
    const ul: number = this.torrentInfo.ul_limit;
    const dlText: string = dl > 0 ? `↓ ${FormatUtils.formatSpeed(dl)}` : '↓ 不限速';
    const ulText: string = ul > 0 ? `↑ ${FormatUtils.formatSpeed(ul)}` : '↑ 不限速';
    return `${dlText}  ${ulText}`;
  }

  @Builder
  private detailContent() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (!this.isEmbeddedPane) {
        TpAuroraBackdrop()
      }

      Column({ space: 12 }) {
        if (this.actionMessage.length > 0) {
          this.actionBanner()
        }
        this.headerSection()
        this.heroSection()
        this.segmentSection()

        Refresh({ refreshing: $$this.isPullRefreshing }) {
          Scroll(this.contentScroller) {
            Column({ space: 0 }) {
              if (this.selectedTab === 0) {
                this.overviewSection()
              } else if (this.selectedTab === 1) {
                this.filesSection()
              } else if (this.selectedTab === 2) {
                this.peersSection()
              } else {
                this.trackersSection()
              }
              Blank()
                .height(this.isEmbeddedPane ? this.rootTabBarReserveHeight + 24 : 114)
            }
            .width('100%')
          }
          .align(Alignment.Top).scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .width('100%')
        }
        .onRefreshing(() => {
          this.loadData(false, true);
        })
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .constraintSize({ maxWidth: this.isEmbeddedPane ? undefined : 960 })
      .padding({ left: 16, right: 16, top: this.topAvoidHeight + 10, bottom: 0 })
      .opacity(this.contentOpacity)
      .translate({ y: this.contentOffsetY })
      .blur(this.pendingDeleteMode.length > 0 || this.pendingFilePriorityIndex >= 0 ||
        this.showSpeedLimitSheet || this.showRenameSheet || this.showLocationSheet ||
        this.showAddTrackerSheet || this.editingTrackerOrigUrl.length > 0 || this.showShareLimitSheet ? 16 : 0)
      .animation({ duration: 220, curve: Curve.EaseOut })

      if (!this.isEmbeddedPane) {
        this.bottomActionBar()
      }

      if (this.pendingDeleteMode.length > 0) {
        this.deleteConfirmDialog()
      }
      if (this.pendingFilePriorityIndex >= 0) {
        this.filePrioritySheet()
      }
      if (this.showSpeedLimitSheet) {
        this.speedLimitSheet()
      }
      if (this.showRenameSheet) {
        this.renameSheet()
      }
      if (this.showLocationSheet) {
        this.locationSheet()
      }
      if (this.showAddTrackerSheet) {
        this.addTrackerSheet()
      }
      if (this.editingTrackerOrigUrl.length > 0) {
        this.editTrackerSheet()
      }
      if (this.showShareLimitSheet) {
        this.shareLimitSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isEmbeddedPane ? Color.Transparent : $r('app.color.page_background'))
  }

  build() {
    if (this.isEmbeddedPane) {
      this.detailContent()
    } else {
      NavDestination() {
        this.detailContent()
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.page_background'))
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      .onReady((context: NavDestinationContext) => {
        this.pathStack = context.pathStack;
      })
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
    .backgroundColor($r('app.color.card_background'))
    .backdropBlur(20)
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  headerSection() {
    TpTopBar({
      title: '任务详情',
      showBack: !this.isEmbeddedPane,
      onBack: () => {
        this.pathStack.pop();
      }
    }) {
      Row({ space: 6 }) {
        if (this.isEmbeddedPane) {
          Row({ space: 4 }) {
            SymbolGlyph(this.torrentInfo.isPaused() ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
              .fontSize(12)
              .fontColor([Color.White])
            Text(this.torrentInfo.isPaused() ? '恢复' : '暂停')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .height(30).padding({ left: 12, right: 12 }).borderRadius(99)
          .backgroundColor($r('app.color.accent_color'))
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .onClick(() => {
            this.triggerHaptic('haptic.effect.soft');
            this.handlePrimaryAction();
          })
        }

        Row({ space: 5 }) {
          Image($r('app.media.tp_announce')).width(13).height(13)
          Text('汇报').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
        }
        .height(30).padding({ left: 12, right: 12 }).borderRadius(99)
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .onClick(() => {
          this.triggerHaptic('haptic.effect.soft');
          this.handleReannounce();
        })

        if (this.isEmbeddedPane) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(12)
              .fontColor([$r('app.color.error_color')])
            Text('删除')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.error_color'))
          }
          .height(30).padding({ left: 10, right: 11 }).borderRadius(99)
          .backgroundColor($r('app.color.dashboard_surface_danger'))
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .onClick(() => {
            this.triggerHaptic('haptic.effect.soft');
            this.requestDelete();
          })
        }
      }
    }
  }

  @Builder
  metric(title: string, value: string, speed: boolean) {
    Column({ space: 4 }) {
      Text(title).fontSize(11).fontColor($r('app.color.text_hint'))
      Text(value).minFontSize(10).maxFontSize(speed ? 16 : 14).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1).height(speed ? 56 : 53).padding({ left: 10, right: 8 }).alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
  }

  @Builder
  heroSection() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text(this.torrentInfo.name || '任务信息加载中').fontSize(16).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        TorrentBadge({ torrent: this.torrentInfo })
      }
      Text(this.getTaskMetaText()).fontSize(12).fontColor($r('app.color.text_secondary'))
      ProgressBar({ progress: this.torrentInfo.progress, barHeight: 8, paused: this.torrentInfo.isPaused() })
      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.arrow_down'))
              .fontSize(11)
              .fontColor([$r('app.color.accent_color')])
              .symbolEffect(new PulseSymbolEffect(), this.torrentInfo.dlspeed > 0)
            Text('下载速度').fontSize(11).fontColor($r('app.color.text_hint'))
          }
          Text(this.getDownloadSpeedText()).minFontSize(11).maxFontSize(16).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1).height(56).padding({ left: 12, right: 10 }).alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)

        Column({ space: 4 }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.arrow_up'))
              .fontSize(11)
              .fontColor([$r('app.color.upload_color')])
              .symbolEffect(new PulseSymbolEffect(), this.torrentInfo.upspeed > 0)
            Text('上传速度').fontSize(11).fontColor($r('app.color.text_hint'))
          }
          Text(this.getUploadSpeedText()).minFontSize(11).maxFontSize(16).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1).height(56).padding({ left: 12, right: 10 }).alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(16)
    .backgroundColor($r('app.color.card_background')).borderRadius(22)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .shadow({ radius: 14, color: $r('app.color.dashboard_shadow'), offsetY: 5 })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  segmentSection() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.segmentBarWidth > 0) {
        Row()
          .width((this.segmentBarWidth - 8) / 4)
          .height(32)
          .borderRadius(99)
          .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
          .shadow({ radius: 10, color: '#2E0A59F7', offsetY: 3 })
          .translate({ x: this.selectedTab * ((this.segmentBarWidth - 8) / 4) })
          .animation({ curve: curves.springMotion(0.32, 0.78) })
      }
      Row() {
        ForEach([0, 1, 2, 3], (index: number) => {
          Text(this.getTabTitle(index)).fontSize(12)
            .fontColor(this.selectedTab === index ? Color.White : $r('app.color.text_secondary'))
            .fontWeight(this.selectedTab === index ? FontWeight.Bold : FontWeight.Medium)
            .layoutWeight(1).textAlign(TextAlign.Center).height(32).borderRadius(99)
            .animation({ duration: 200, curve: Curve.FastOutSlowIn })
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.onTabChange(index);
            })
        })
      }
      .width('100%')
    }
    .width('100%')
    .height(40)
    .padding(4)
    .borderRadius(99)
    .backgroundColor($r('app.color.card_background'))
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .onAreaChange((_old: Area, area: Area) => {
      this.segmentBarWidth = area.width as number;
    })
  }

  @Builder
  overviewSection() {
    Column({ space: 12 }) {
      if ((this.torrentInfo.isCompleted() || this.torrentInfo.progress >= 1) &&
        (MediaServerService.getInstance().getConfig().isServerConfigured() ||
          MediaServerService.getInstance().getConfig().hasPlayMapping())) {
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text('已完成 · 媒体库与观影联动')
              .fontSize(13).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text(MediaServerService.getInstance().getConfig().isServerConfigured()
              ? `联动 ${MediaServerService.getInstance().getConfig().getServerTypeLabel()} 扫描入库或直接打开观看`
              : '通过已配置的 WebDAV / SMB 映射直达播放')
              .fontSize(11).fontColor($r('app.color.text_secondary'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          if (MediaServerService.getInstance().getConfig().isServerConfigured()) {
            Text('扫描入库')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
              .onClick(async () => {
                TpHaptics.light();
                const res: MediaServerActionResult = await MediaServerService.getInstance().triggerLibraryRefresh();
                this.showActionMessage(res.message);
              })
          }

          Text('去观影')
            .fontSize(11).fontWeight(FontWeight.Bold).fontColor(Color.White)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.accent_color')).borderRadius(999)
            .onClick(() => {
              TpHaptics.light();
              const watchUrl: string = MediaServerService.getInstance().buildWatchUrl(
                this.getTorrentSavePath(),
                this.torrentInfo.name
              );
              if (watchUrl.length === 0) {
                this.showActionMessage('请先在「我的 → 媒体库联动」配置地址');
                return;
              }
              try {
                const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                const want: Want = {
                  action: 'ohos.want.action.viewData',
                  uri: watchUrl
                };
                ctx.startAbility(want).catch(() => {
                  this.showActionMessage('未找到可打开该协议的应用');
                });
              } catch (_e) {
                this.showActionMessage('无法唤起外部播放器');
              }
            })
        }
        .width('100%').padding(14)
        .backgroundColor($r('app.color.card_background')).borderRadius(20)
        .border({ width: 1, color: $r('app.color.accent_color') })
      }

      Column({ space: 10 }) {
        Text('传输概览').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Row({ space: 8 }) {
          this.metric('可用节点', this.getPeerMetricText(), false)
          this.metric('做种节点', this.getSeedMetricText(), false)
          this.metric('分享率', this.getRatioText(), false)
        }
      }
      .width('100%').alignItems(HorizontalAlign.Start).padding(16)
      .backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })

      if (this.pieceStates.length > 0) {
        TpGlassCard({ cardPadding: 14, contentSpace: 8 }) {
          TpPieceHeatmap({ pieceStates: this.pieceStates, barHeight: 14 })
        }
      }

      Column({ space: 8 }) {
        Text('存储与来源').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(`保存路径  ${this.getTorrentSavePath() || '--'}`).fontSize(12).fontColor($r('app.color.text_secondary'))
        Text(`文件大小  ${FormatUtils.formatFileSize(this.getTorrentSize())} · 添加于 ${FormatUtils.formatTimestamp(this.getTorrentAddedOn())}`)
          .fontSize(12).fontColor($r('app.color.text_secondary'))
        Text(this.getTrackerSummaryText()).fontSize(12).fontColor($r('app.color.text_secondary'))
      }
      .width('100%').alignItems(HorizontalAlign.Start).padding(16)
      .backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })

      Row() {
        Column({ space: 3 }) {
          Text('单任务限速').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Text(this.getSpeedLimitSummaryText()).fontSize(11).fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text('修改').fontSize(12).fontColor($r('app.color.accent_color'))
          .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      .height(57).padding({ left: 16, right: 16 }).backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .onClick(() => { this.openSpeedLimitSheet(); })

      Row({ space: 6 }) {
        Text(this.showAdvanced ? '收起高级操作' : '更多操作 · 校验、重命名、队列与做种规则')
          .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(11)
          .fontColor([$r('app.color.accent_color')])
          .rotate({ angle: this.showAdvanced ? 180 : 0 })
          .animation({ duration: 220, curve: Curve.FastOutSlowIn })
      }
      .height(34)
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
          this.showAdvanced = !this.showAdvanced;
        });
      })
      if (this.showAdvanced) {
        Column() {
          this.advancedActions()
        }
        .width('100%')
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ y: -8 }))
        )
      }
    }
    .width('100%')
  }

  @Builder
  advancedActions() {
    Column({ space: 10 }) {
      Text('校验任务').fontSize(12).fontColor($r('app.color.accent_color'))
        .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 }).onClick(() => { this.handleRecheck(); })
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.doc'))
            .fontSize(13)
            .fontColor([$r('app.color.accent_color')])
          Text('重命名')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .layoutWeight(1)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.card_background'))
        .backdropBlur(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .borderRadius(18)
        .onClick(() => {
          this.renameInput = this.torrentInfo.name;
          this.showRenameSheet = true;
        })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(13)
            .fontColor([$r('app.color.accent_color')])
          Text('修改路径')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .layoutWeight(1)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.card_background'))
        .backdropBlur(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .borderRadius(18)
        .onClick(() => {
          this.locationInput = this.getTorrentSavePath();
          this.showLocationSheet = true;
        })
      }
      .width('100%')

      // Sequential / Queue Strategy Card
      Column({ space: 10 }) {
        Text('下载策略与队列')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')

        Row({ space: 8 }) {
          this.strategyTogglePill('顺序下载', this.torrentInfo.seq_dl, () => { this.handleToggleSequential(); })
          this.strategyTogglePill('首尾优先', this.torrentInfo.f_l_piece_prio, () => { this.handleToggleFirstLastPrio(); })
        }.width('100%')

        Row({ space: 8 }) {
          this.strategyTogglePill('强制开始', this.torrentInfo.force_start, () => { this.handleToggleForceStart(); })
          this.strategyTogglePill('超级做种', this.torrentInfo.super_seeding, () => { this.handleToggleSuperSeeding(); })
        }.width('100%')

        Row({ space: 8 }) {
          this.strategyTogglePill('置顶队列', false, () => { this.handleQueuePriority(true); })
          this.strategyTogglePill('置底队列', false, () => { this.handleQueuePriority(false); })
        }.width('100%')

        Row() {
          Column({ space: 2 }) {
            Text('做种规则（分享率 / 时长）')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text(this.torrentInfo.getShareLimitSummary())
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('设置')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
        }
        .width('100%')
        .padding({ left: 12, right: 10, top: 10, bottom: 10 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .border({ width: 1, color: $r('app.color.dashboard_border') })
        .borderRadius(12)
        .onClick(() => {
          this.openShareLimitSheet();
        })
      }
      .width('100%')
      .padding(14)
      .backgroundColor($r('app.color.card_background'))
      .backdropBlur(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .borderRadius(20)
    }
    .width('100%')
  }

  @Builder
  strategyTogglePill(label: string, active: boolean, action: () => void) {
    Row() {
      Text(active ? `${label} · 开` : label)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(active ? $r('app.color.accent_color') : $r('app.color.text_primary'))
    }
    .layoutWeight(1)
    .height(38)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(active ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
    .border({ width: 1, color: active ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border') })
    .borderRadius(12)
    .onClick(action)
  }

  @Builder
  filesSection() {
    Column({ space: 10 }) {
      if (this.files.length === 0) {
        this.emptyStateCard('暂无文件信息')
      } else {
        TpSegmentedControl({
          items: ['全部', '仅视频', '仅字幕'],
          selectedIndex: this.fileFilterMode,
          controlHeight: 36,
          fontSize: 12,
          onSelect: (idx: number) => {
            this.fileFilterMode = idx;
          }
        })

        Scroll() {
          Row({ space: 8 }) {
            Text(this.isBatchUpdatingFiles ? '处理中…' : '仅下视频+字幕')
              .fontSize(11).fontWeight(FontWeight.Bold).fontColor($r('app.color.tab_active_fg'))
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.accent_color')).borderRadius(999)
              .enabled(!this.isBatchUpdatingFiles)
              .onClick(() => { this.handleBatchFilePriority('only_video'); })

            Text('当前全选下载')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
              .enabled(!this.isBatchUpdatingFiles)
              .onClick(() => { this.handleBatchFilePriority('normal'); })

            Text('当前全部高优')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.success_color'))
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.dashboard_surface_success')).borderRadius(999)
              .enabled(!this.isBatchUpdatingFiles)
              .onClick(() => { this.handleBatchFilePriority('high'); })

            Text('当前全部跳过')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.error_color'))
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
              .enabled(!this.isBatchUpdatingFiles)
              .onClick(() => { this.handleBatchFilePriority('skip'); })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start)
        .width('100%')

        if (this.getFilteredFiles().length === 0) {
          this.emptyStateCard('当前筛选下没有匹配文件')
        } else {
          ForEach(this.getFilteredFiles(), (file: TorrentFile, index?: number) => {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.doc'))
                .fontSize(15)
                .fontColor([$r('app.color.accent_color')])
              Text(file.name)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)

            Stack({ alignContent: Alignment.Start }) {
              Row()
                .width('100%')
                .height(6)
                .backgroundColor($r('app.color.dashboard_progress_track'))
                .borderRadius(999)
              Row()
                .width(Math.max(0, Math.min(100, Math.floor(file.progress * 100))) + '%')
                .height(6)
                .backgroundColor($r('app.color.accent_color'))
                .borderRadius(999)
            }
            .width('100%')

            Row() {
              Text(FormatUtils.formatFileSize(file.size))
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
              Text(FormatUtils.formatProgress(file.progress))
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
              Blank()
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.flag'))
                  .fontSize(11)
                  .fontColor([$r('app.color.accent_color')])
                Text(this.getFilePriorityLabel(file.priority))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.accent_color'))
              }
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.dashboard_surface_info'))
              .borderRadius(999)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.pendingFilePriorityIndex = file.index;
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor($r('app.color.glass_bg_elevated'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border')
          })
          .borderRadius(20)
        }, (file: TorrentFile, index?: number) => this.getFileRenderKey(file, index ?? 0))
        }
      }
    }
    .width('100%')
  }

  @Builder
  peersSection() {
    Column({ space: 8 }) {
      if (this.peers.length === 0) {
        this.emptyStateCard('暂无 Peer 信息')
      } else {
        ForEach(this.peers, (peer: TorrentPeer, index?: number) => {
          Column({ space: 8 }) {
            Row() {
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.person'))
                  .fontSize(14)
                  .fontColor([$r('app.color.accent_color')])
                Text(`${peer.ip}:${peer.port}`)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
              }
              Blank()
              Text(peer.client)
                .fontSize(11)
                .fontColor($r('app.color.tab_inactive_fg'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 120 })
            }
            .width('100%')

            Row({ space: 12 }) {
              Text(`进度 ${FormatUtils.formatProgress(peer.progress)}`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
              if (peer.dl_speed > 0) {
                Text(`↓ ${FormatUtils.formatSpeed(peer.dl_speed)}`)
                  .fontSize(11)
                  .fontColor($r('app.color.accent_color'))
              }
              if (peer.up_speed > 0) {
                Text(`↑ ${FormatUtils.formatSpeed(peer.up_speed)}`)
                  .fontSize(11)
                  .fontColor($r('app.color.text_secondary'))
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor($r('app.color.glass_bg_elevated'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border')
          })
          .borderRadius(20)
        }, (peer: TorrentPeer, index?: number) => this.getPeerRenderKey(peer, index ?? 0))
      }
    }
    .width('100%')
  }

  @Builder
  trackersSection() {
    Column({ space: 8 }) {
      Row() {
        Text(`Tracker (${this.trackers.length})`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text('+ 添加 Tracker')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.accent_color'))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
          .onClick(() => {
            this.newTrackerUrlsInput = '';
            this.showAddTrackerSheet = true;
          })
      }
      .width('100%')
      .padding({ left: 4, right: 4, bottom: 2 })

      if (this.trackers.length === 0) {
        this.emptyStateCard('暂无 Tracker 信息')
      } else {
        ForEach(this.trackers, (tracker: TorrentTracker, index?: number) => {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.link'))
                .fontSize(14)
                .fontColor([$r('app.color.accent_color')])
              Text(tracker.url)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)

            Row({ space: 12 }) {
              Text(tracker.getStatusLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getTrackerStatusTextColor(tracker))
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .backgroundColor(this.getTrackerStatusFillColor(tracker))
                .borderRadius(999)
              Text(`种子 ${tracker.num_seeds}`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
              Text(`下载 ${tracker.num_leeches}`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
              Blank()
              Text('编辑')
                .fontSize(11)
                .fontColor($r('app.color.accent_color'))
                .onClick(() => {
                  this.editingTrackerOrigUrl = tracker.url;
                  this.editingTrackerNewUrl = tracker.url;
                })
              Text('删除')
                .fontSize(11)
                .fontColor($r('app.color.error_color'))
                .onClick(() => {
                  this.handleRemoveTracker(tracker.url);
                })
            }
            .width('100%')

            if (tracker.msg.length > 0) {
              Text(tracker.msg)
                .fontSize(11)
                .fontColor($r('app.color.tab_inactive_fg'))
                .width('100%')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor($r('app.color.glass_bg_elevated'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border')
          })
          .borderRadius(20)
        }, (tracker: TorrentTracker, index?: number) => this.getTrackerRenderKey(tracker, index ?? 0))
      }
    }
    .width('100%')
  }

  @Builder
  emptyStateCard(message: string) {
    TpEmptyCard({
      icon: $r('sys.symbol.doc_text'),
      title: message,
      subtitle: '当前任务没有返回可展示的数据。'
    })
  }

  @Builder
  deleteConfirmDialog() {
    CenterAlertDialog({
      iconResource: $r('sys.symbol.trash'),
      iconColor: $r('app.color.error_color'),
      iconBgColor: $r('app.color.dashboard_surface_danger'),
      onDismiss: () => {
        this.cancelDelete();
      }
    }) {
      Column({ space: 6 }) {
        Text('删除任务')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('请选择删除方式')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)

      Column({ space: 8 }) {
        Button('仅删除任务')
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border')
          })
          .borderRadius(999)
          .onClick(() => {
            this.confirmDelete(false);
          })

        Button('删除任务和文件')
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.error_color'))
          .borderRadius(999)
          .onClick(() => {
            this.confirmDelete(true);
          })

        Button('取消')
          .width('100%')
          .height(42)
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor(Color.Transparent)
          .borderRadius(999)
          .onClick(() => {
            this.cancelDelete();
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
  }

  @Builder
  filePrioritySheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.pendingFilePriorityIndex = -1;
      }
    }) {
      Column({ space: 12 }) {
        Column({ space: 4 }) {
          Text('文件优先级')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('选择此文件的下载优先级')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          Button('不下载')
            .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(14)
            .onClick(() => { this.handleSetFilePriority(this.pendingFilePriorityIndex, 0); })
          Button('正常优先级')
            .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(14)
            .onClick(() => { this.handleSetFilePriority(this.pendingFilePriorityIndex, 1); })
          Button('高优先级')
            .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .border({ width: 1, color: $r('app.color.download_selected_border') })
            .borderRadius(14)
            .onClick(() => { this.handleSetFilePriority(this.pendingFilePriorityIndex, 6); })
          Button('最大优先级')
            .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(14)
            .onClick(() => { this.handleSetFilePriority(this.pendingFilePriorityIndex, 7); })

          Button('取消')
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor(Color.Transparent)
            .borderRadius(999)
            .onClick(() => {
              this.pendingFilePriorityIndex = -1;
            })
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  speedLimitSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSettingSpeedLimit) {
          this.showSpeedLimitSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Column({ space: 4 }) {
          Text('限速设置')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('0 或留空表示不限速（KB/s）')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 10 }) {
          Column({ space: 6 }) {
            Text('下载限速（KB/s）')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextInput({ placeholder: '0 = 不限速', text: this.speedLimitDlInput })
              .type(InputType.Number)
              .height(46)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border') })
              .borderRadius(14)
              .onChange((v: string) => {
                this.speedLimitDlInput = v;
              })
          }

          Column({ space: 6 }) {
            Text('上传限速（KB/s）')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextInput({ placeholder: '0 = 不限速', text: this.speedLimitUlInput })
              .type(InputType.Number)
              .height(46)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border') })
              .borderRadius(14)
              .onChange((v: string) => {
                this.speedLimitUlInput = v;
              })
          }
        }
        .width('100%')

        Row({ space: 10 }) {
          Button('取消')
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(999)
            .onClick(() => {
              if (!this.isSettingSpeedLimit) {
                this.showSpeedLimitSheet = false;
              }
            })

          Button(this.isSettingSpeedLimit ? '设置中...' : '确认设置')
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(999)
            .enabled(!this.isSettingSpeedLimit)
            .onClick(() => {
              this.handleSetSpeedLimit();
            })
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  renameSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isRenaming) {
          this.showRenameSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Text('重命名任务').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
        TextInput({ placeholder: '输入新任务名称', text: this.renameInput })
          .height(46).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
          .onChange((v: string) => { this.renameInput = v; })
        Button(this.isRenaming ? '保存中...' : '确认重命名')
          .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color')).borderRadius(999).enabled(!this.isRenaming)
          .onClick(() => { this.handleRename(); })
      }
      .width('100%')
    }
  }

  @Builder
  locationSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isMovingLocation) {
          this.showLocationSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Text('修改保存路径').fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).width('100%')
        TextInput({ placeholder: '输入服务端新路径', text: this.locationInput })
          .height(46).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
          .onChange((v: string) => { this.locationInput = v; })
        Button(this.isMovingLocation ? '移动中...' : '确认修改')
          .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color')).borderRadius(999).enabled(!this.isMovingLocation)
          .onClick(() => { this.handleMoveLocation(); })
      }
      .width('100%')
    }
  }

  @Builder
  addTrackerSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingTracker) {
          this.showAddTrackerSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Text('添加 Tracker（每行一个 URL）').fontSize(17).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).width('100%')
        TextArea({ placeholder: 'http://tracker.example.com:6969/announce', text: this.newTrackerUrlsInput })
          .height(96).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
          .onChange((v: string) => { this.newTrackerUrlsInput = v; })
        Button(this.isSavingTracker ? '添加中...' : '确认添加')
          .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color')).borderRadius(999).enabled(!this.isSavingTracker)
          .onClick(() => { this.handleAddTrackers(); })
      }
      .width('100%')
    }
  }

  @Builder
  editTrackerSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingTracker) {
          this.editingTrackerOrigUrl = '';
        }
      }
    }) {
      Column({ space: 14 }) {
        Text('编辑 Tracker URL').fontSize(17).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).width('100%')
        TextInput({ placeholder: '输入新 Tracker 地址', text: this.editingTrackerNewUrl })
          .height(46).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
          .onChange((v: string) => { this.editingTrackerNewUrl = v; })
        Button(this.isSavingTracker ? '保存中...' : '确认保存')
          .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color')).borderRadius(999).enabled(!this.isSavingTracker)
          .onClick(() => { this.handleEditTracker(); })
      }
      .width('100%')
    }
  }

  private openShareLimitSheet(): void {
    const r: number = this.torrentInfo.ratio_limit !== -2 ? this.torrentInfo.ratio_limit : this.torrentInfo.max_ratio;
    const t: number = this.torrentInfo.seeding_time_limit !== -2 ? this.torrentInfo.seeding_time_limit : this.torrentInfo.max_seeding_time;
    this.shareRatioInput = r >= 0 ? r.toString() : (r === -1 ? '-1' : '-2');
    this.shareTimeInput = t >= 0 ? t.toString() : (t === -1 ? '-1' : '-2');
    this.showShareLimitSheet = true;
  }

  private async handleSaveShareLimits(): Promise<void> {
    if (this.isSavingShareLimit) {
      return;
    }
    const parsedRatio: number = parseFloat(this.shareRatioInput.trim());
    const parsedTime: number = parseInt(this.shareTimeInput.trim());
    const ratioLimit: number = isNaN(parsedRatio) ? -2 : parsedRatio;
    const timeLimit: number = isNaN(parsedTime) ? -2 : parsedTime;
    this.isSavingShareLimit = true;
    const ok: boolean = await this.service.setShareLimits([this.torrentHash], ratioLimit, timeLimit);
    this.isSavingShareLimit = false;
    this.showShareLimitSheet = false;
    if (ok) {
      this.showActionMessage('做种规则已更新');
      await this.loadData(false);
    } else {
      this.showActionMessage('设置做种规则失败');
    }
  }

  @Builder
  shareLimitSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingShareLimit) {
          this.showShareLimitSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Row() {
          Text('做种规则').fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('关闭').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => {
              if (!this.isSavingShareLimit) {
                this.showShareLimitSheet = false;
              }
            })
        }.width('100%')

        Row({ space: 8 }) {
          Text('全局默认')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.shareRatioInput = '-2'; this.shareTimeInput = '-2'; })
          Text('不限做种')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.shareRatioInput = '-1'; this.shareTimeInput = '-1'; })
          Text('1.0 / 24h')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.shareRatioInput = '1.0'; this.shareTimeInput = '1440'; })
          Text('2.0 / 72h')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.shareRatioInput = '2.0'; this.shareTimeInput = '4320'; })
        }.width('100%')

        Column({ space: 6 }) {
          Text('分享率上限（-2 全局，-1 不限，如 1.5）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '-2', text: this.shareRatioInput })
            .type(InputType.NUMBER_DECIMAL)
            .height(44).borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => { this.shareRatioInput = val; })
        }

        Column({ space: 6 }) {
          Text('做种时长上限（分钟，-2 全局，-1 不限，如 1440）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '-2', text: this.shareTimeInput })
            .type(InputType.Number)
            .height(44).borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => { this.shareTimeInput = val; })
        }

        Button(this.isSavingShareLimit ? '保存中...' : '保存做种规则')
          .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color')).borderRadius(999).enabled(!this.isSavingShareLimit)
          .onClick(() => { this.handleSaveShareLimits(); })
      }
      .width('100%')
    }
  }

  @Builder
  bottomActionBar() {
    Row({ space: 8 }) {
      // Dominant primary play/pause action (75% visual weight)
      Row({ space: 8 }) {
        SymbolGlyph(this.torrentInfo.isPaused() ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
          .fontSize(15)
          .fontColor([Color.White])
        Text(this.getPrimaryActionText()).fontSize(15).fontWeight(FontWeight.Bold).fontColor(Color.White)
      }
      .layoutWeight(1).height(48).justifyContent(FlexAlign.Center).borderRadius(22)
      .linearGradient({ angle: 105, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
      .shadow({
        radius: this.ctaPressed ? 6 : 14,
        color: '#380A59F7',
        offsetY: this.ctaPressed ? 2 : 5
      })
      .scale({ x: this.ctaPressed ? 0.96 : 1, y: this.ctaPressed ? 0.96 : 1 })
      .animation({ curve: curves.springMotion(0.32, 0.74) })
      .visualEffect(
        new hdsEffect.HdsEffectBuilder()
          .pointLight({
            sourceType: this.ctaLightSource,
            illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
          })
          .buildEffect()
      )
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.ctaPressed = true;
          this.ctaLightSource = hdsEffect.PointLightSourceType.BRIGHT;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.ctaPressed = false;
          this.ctaLightSource = hdsEffect.PointLightSourceType.NONE;
        }
      })
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.handlePrimaryAction();
      })

      // Lightweight ghost delete action (25% visual weight)
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(15)
          .fontColor([$r('app.color.error_color')])
        Text('删除').fontSize(13).fontWeight(FontWeight.Bold).fontColor($r('app.color.error_color'))
      }
      .height(48).padding({ left: 18, right: 18 }).justifyContent(FlexAlign.Center).borderRadius(22)
      .backgroundColor($r('app.color.dashboard_surface_danger'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.requestDelete();
      })
    }
    .width('calc(100% - 32vp)')
    .constraintSize({ maxWidth: 520 })
    .padding({ left: 6, right: 6, top: 6, bottom: 6 })
    .margin({ bottom: 22 })
    .borderRadius(28)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, {
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1.0
    })
    .border({ width: 1, color: $r('app.color.glass_border') })
    .shadow({ radius: 24, color: '#1F0F1729', offsetY: 8 })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }
}
