import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { FormatUtils } from '../common/utils/FormatUtils';
import { QbittorrentService } from '../service/QbittorrentService';
import { TorrentInfo } from '../model/TorrentInfo';
import { BatchTrackerResult, TrackerHealthHelper } from '../model/TrackerHealth';
import { MediaDisplayUnit, ParsedMediaMeta, TmdbMetadata } from '../model/MediaInfo';
import { MediaGroupAggregator, MediaTitleParser } from '../common/utils/MediaTitleParser';
import { LazyListDataSource, LiveTorrentIndex } from '../common/utils/LazyListDataSource';
import { TorrentListItem } from '../components/TorrentListItem';
import { CompactTorrentItem } from '../components/CompactTorrentItem';
import { MediaTorrentCard } from '../components/MediaTorrentCard';
import { MediaSeriesGroupCard } from '../components/MediaSeriesGroupCard';
import { TmdbService } from '../service/TmdbService';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';
import { TorrentDetailPage } from './TorrentDetailPage';
import { FloatingBottomSheet, TpAuroraBackdrop, TpBreakpoint, TpEmptyCard, TpHaptics, TpSegmentedControl, TpToast } from '../ui';

@Component
export struct TorrentListPage {
  private service: QbittorrentService = AppService.getService();
  private contentScroller: Scroller = new Scroller();
  @StorageProp('darkMode') darkMode: boolean = false;
  @StorageProp('windowBreakpoint') @Watch('onBreakpointChanged') windowBreakpoint: string = TpBreakpoint.SM;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @StorageLink('currentTabIndex') @Watch('onPollingContextChanged') currentTabIndex: number = 0;
  @StorageLink('isAppForeground') @Watch('onPollingContextChanged') isAppForeground: boolean = true;
  @StorageLink('pollingInterval') @Watch('onPollingContextChanged') pollingInterval: number = AppConstants.DEFAULT_POLLING_INTERVAL;
  @StorageLink('downloadTabScrollToTopToken') @Watch('onScrollToTopRequested') downloadTabScrollToTopToken: number = 0;
  @StorageLink('torrentListRefreshToken') @Watch('onRefreshRequested') torrentListRefreshToken: number = 0;
  @StorageLink('tmdbConfigVersion') @Watch('onTmdbConfigChanged') tmdbConfigVersion: number = 0;
  private readonly filterTabs: string[] = ['全部', '活跃', '下载中', '已暂停', '已完成', '异常'];
  private readonly sortLabels: string[] = ['按速率', '最近添加', '剩余时间', '按大小'];
  private readonly sortValues: string[] = ['dlspeed', 'added_on', 'eta', 'size'];

  @State torrents: TorrentInfo[] = [];
  @Provide('liveTorrentsTick') liveTorrentsTick: number = 0;
  @State activeDetailHash: string = '';
  @State selectedTab: number = 0;
  @State currentSort: string = 'dlspeed';
  @State searchQuery: string = '';
  @State selectedTagFilter: string = '';
  @State selectedCategoryFilter: string = '';
  @State selectedTrackerFilter: string = '';
  @State trackerFilterOptions: string[] = [];
  @State tabCounts: number[] = [0, 0, 0, 0, 0, 0];
  @State visibleTorrentCount: number = 0;
  @State showBackToTop: boolean = false;
  @State isLoading: boolean = false;
  @State isRefreshing: boolean = false;
  @State isPullRefreshing: boolean = false;
  @State showFilterPanel: boolean = false;
  @Provide('listSelectionMode') selectionMode: boolean = false;
  @Provide('listSelectedHashes') selectedHashes: string[] = [];
  @State @Watch('onAnySheetChanged') showBulkActionSheet: boolean = false;
  @State pendingBulkAction: string = '';
  @State @Watch('onActionMessageChanged') actionMessage: string = '';
  @State headerVisible: boolean = true;
  @State categories: string[] = [];
  @State @Watch('onAnySheetChanged') showCategoryMgmtSheet: boolean = false;
  @State newCategoryNameInput: string = '';
  @State isCreatingCategory: boolean = false;
  @State @Watch('onAnySheetChanged') showSetCategorySheet: boolean = false;
  @State isSettingCategory: boolean = false;
  @State serverTags: string[] = [];
  @State @Watch('onAnySheetChanged') showTagMgmtSheet: boolean = false;
  @State newTagNameInput: string = '';
  @State isCreatingTag: boolean = false;
  @State @Watch('onAnySheetChanged') showSetTagSheet: boolean = false;
  @State isSettingTag: boolean = false;
  @State @Watch('onAnySheetChanged') showShareLimitSheet: boolean = false;
  @State bulkShareRatioInput: string = '-2';
  @State bulkShareTimeInput: string = '-2';
  @State isSavingShareLimit: boolean = false;
  @State @Watch('onAnySheetChanged') showBatchTrackerSheet: boolean = false;
  @State batchTrackerMode: number = 0;
  @State batchTrackerUrlsInput: string = '';
  @State batchTrackerFindInput: string = '';
  @State batchTrackerReplaceInput: string = '';
  @State batchTrackerRemoveInput: string = '';
  @State isSavingBatchTracker: boolean = false;
  private readonly batchTrackerModes: string[] = ['批量添加', '替换域名/Key', '批量移除'];
  @State searchFocused: boolean = false;
  @State filterIconTick: number = 0;
  @State multiIconTick: number = 0;
  @State viewMode: string = 'media';
  @Provide('tmdbVersionTick') tmdbVersion: number = 0;
  @State viewIconTick: number = 0;
  @State @Watch('onAnySheetChanged') showManualMatchSheet: boolean = false;
  @State manualMatchCacheKey: string = '';
  @State manualMatchQuery: string = '';
  @State manualMatchResults: TmdbMetadata[] = [];
  @State isSearchingManualMatch: boolean = false;
  @State segmentBarWidth: number = 0;
  @State headerNaturalHeight: number = 0;
  @State listModeOpacity: number = 1;
  @State listModeOffsetY: number = 0;
  @State ambientBreath: boolean = false;
  @State contentOpacity: number = 0;
  @State contentOffsetY: number = 14;
  private readonly hideHeaderThreshold: number = 28;
  private readonly showHeaderThreshold: number = 6;
  private hasQueuedRefresh: boolean = false;
  private queuedRefreshFromPull: boolean = false;
  private isContextMenuOpen: boolean = false;
  private pollingTimer: number = -1;
  private torrentDataSource: LazyListDataSource<TorrentInfo> = new LazyListDataSource<TorrentInfo>();
  private mediaUnitDataSource: LazyListDataSource<MediaDisplayUnit> = new LazyListDataSource<MediaDisplayUnit>();
  private cachedVisibleTorrents: TorrentInfo[] = [];
  private cachedVisibleMediaUnits: MediaDisplayUnit[] = [];
  private visibleStartIndex: number = 0;
  private visibleEndIndex: number = 14;
  private debouncedSearchQuery: string = '';
  private searchDebounceTimer: number = -1;
  private tmdbScrollTimer: number = -1;

  aboutToAppear(): void {
    this.initMediaPreferences();
    this.refreshData(false);
    this.refreshCategories();
    this.refreshTags();
    this.startAutoRefresh();
    this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.82) }, () => {
      this.contentOpacity = 1;
      this.contentOffsetY = 0;
    });
    this.ambientBreath = true;
  }

  private async initMediaPreferences(): Promise<void> {
    this.viewMode = await PreferencesStore.getInstance().loadDownloadViewMode();
    this.rebuildDerivedList();
    await TmdbService.getInstance().ensureInitialized();
    this.tmdbVersion += 1;
    this.prefetchTmdbForVisible();
  }

  private setViewMode(mode: string): void {
    if (this.viewMode === mode) {
      return;
    }
    this.viewMode = mode;
    this.headerVisible = true;
    this.listModeOpacity = 0.25;
    this.listModeOffsetY = 6;
    PreferencesStore.getInstance().saveDownloadViewMode(this.viewMode);
    this.rebuildDerivedList();
    this.getUIContext().animateTo({ curve: curves.responsiveSpringMotion(0.30, 0.90) }, () => {
      this.listModeOpacity = 1;
      this.listModeOffsetY = 0;
    });
    if (this.viewMode === 'media') {
      this.prefetchTmdbForVisible();
    }
  }

  private getViewModeIndex(): number {
    if (this.viewMode === 'media') {
      return 0;
    }
    if (this.viewMode === 'classic') {
      return 1;
    }
    return 2;
  }

  private toggleViewMode(): void {
    if (this.viewMode === 'media') {
      this.viewMode = 'classic';
    } else if (this.viewMode === 'classic') {
      this.viewMode = 'compact';
    } else {
      this.viewMode = 'media';
    }
    PreferencesStore.getInstance().saveDownloadViewMode(this.viewMode);
    this.rebuildDerivedList();
    if (this.viewMode === 'media') {
      this.prefetchTmdbForVisible();
    }
  }

  private getViewModeLabel(): string {
    if (this.viewMode === 'media') {
      return '影视';
    }
    if (this.viewMode === 'compact') {
      return '紧凑';
    }
    return '列表';
  }

  private getViewModeIcon(): Resource {
    if (this.viewMode === 'media') {
      return $r('sys.symbol.play_fill');
    }
    if (this.viewMode === 'compact') {
      return $r('sys.symbol.list_bullet');
    }
    return $r('sys.symbol.doc_text');
  }

  private getVisibleMediaUnits(): MediaDisplayUnit[] {
    return this.cachedVisibleMediaUnits;
  }

  private prefetchTmdbForVisible(): void {
    if (this.viewMode !== 'media' || this.cachedVisibleMediaUnits.length === 0) {
      return;
    }
    TmdbService.getInstance().prefetchWindow(
      this.cachedVisibleMediaUnits,
      this.visibleStartIndex,
      this.visibleEndIndex,
      () => {
        this.tmdbVersion += 1;
      }
    );
  }

  private scheduleViewportTmdbPrefetch(): void {
    if (this.viewMode !== 'media') {
      return;
    }
    if (this.tmdbScrollTimer >= 0) {
      clearTimeout(this.tmdbScrollTimer);
    }
    this.tmdbScrollTimer = setTimeout(() => {
      this.tmdbScrollTimer = -1;
      this.prefetchTmdbForVisible();
    }, 220);
  }

  private scheduleSearchRebuild(value: string): void {
    this.searchQuery = value;
    if (this.searchDebounceTimer >= 0) {
      clearTimeout(this.searchDebounceTimer);
      this.searchDebounceTimer = -1;
    }
    const trimmed: string = value.trim();
    if (trimmed.length === 0) {
      this.debouncedSearchQuery = '';
      this.rebuildDerivedList();
      this.clearSelectionState();
      this.onScrollToTopRequested();
      return;
    }
    this.searchDebounceTimer = setTimeout(() => {
      this.searchDebounceTimer = -1;
      this.debouncedSearchQuery = value;
      this.rebuildDerivedList();
      this.clearSelectionState();
      this.onScrollToTopRequested();
    }, 250);
  }

  private getTmdbMetaForUnit(unit: MediaDisplayUnit): TmdbMetadata | null {
    const tmdb: TmdbService = TmdbService.getInstance();
    const primary: TmdbMetadata | null = tmdb.getCachedMeta(unit.primaryMeta.getTmdbCacheKey());
    if (primary !== null) {
      return primary;
    }
    if (unit.torrents.length > 0) {
      return tmdb.getCachedMeta(`manual:${unit.torrents[0].hash}`);
    }
    return null;
  }

  private getTmdbPosterForUnit(unit: MediaDisplayUnit): string {
    return TmdbService.getInstance().buildPosterUrl(this.getTmdbMetaForUnit(unit));
  }

  private getTmdbTitleForUnit(unit: MediaDisplayUnit): string {
    const meta: TmdbMetadata | null = this.getTmdbMetaForUnit(unit);
    return meta !== null ? meta.title : '';
  }

  private getTmdbRatingForUnit(unit: MediaDisplayUnit): number {
    const meta: TmdbMetadata | null = this.getTmdbMetaForUnit(unit);
    return meta !== null ? meta.voteAverage : 0;
  }

  private getTmdbYearForUnit(unit: MediaDisplayUnit): string {
    const meta: TmdbMetadata | null = this.getTmdbMetaForUnit(unit);
    return meta !== null ? meta.releaseYear : '';
  }

  private getMediaUnitRenderKey(unit: MediaDisplayUnit): string {
    return unit.unitKey;
  }

  private async handleToggleGroupPause(hashes: string[], shouldResume: boolean): Promise<void> {
    if (hashes.length === 0) {
      return;
    }
    const ok: boolean = shouldResume
      ? await this.service.resumeTorrents(hashes)
      : await this.service.pauseTorrents(hashes);
    this.actionMessage = ok
      ? (shouldResume ? `已继续 ${hashes.length} 集任务` : `已暂停 ${hashes.length} 集任务`)
      : '剧集组操作失败';
    if (ok) {
      await this.refreshData(false);
    }
  }

  private triggerHaptic(): void {
    TpHaptics.light();
  }

  aboutToDisappear(): void {
    this.stopAutoRefresh();
    if (this.searchDebounceTimer >= 0) {
      clearTimeout(this.searchDebounceTimer);
      this.searchDebounceTimer = -1;
    }
    if (this.tmdbScrollTimer >= 0) {
      clearTimeout(this.tmdbScrollTimer);
      this.tmdbScrollTimer = -1;
    }
    AppStorage.setOrCreate('showRootTabBar', true);
  }

  private onActionMessageChanged(): void {
    if (this.actionMessage.length > 0) {
      const msg: string = this.actionMessage;
      this.actionMessage = '';
      TpToast.show(msg);
    }
  }

  private onAnySheetChanged(): void {
    const anyOpen: boolean = this.showBulkActionSheet || this.showCategoryMgmtSheet ||
      this.showSetCategorySheet || this.showTagMgmtSheet || this.showSetTagSheet ||
      this.showShareLimitSheet || this.showBatchTrackerSheet || this.showManualMatchSheet;
    AppStorage.setOrCreate('showRootTabBar', !anyOpen);
  }

  private onTmdbConfigChanged(): void {
    this.tmdbVersion += 1;
    this.prefetchTmdbForVisible();
  }

  private openManualPosterMatch(torrent: TorrentInfo): void {
    const parsed: ParsedMediaMeta = MediaTitleParser.parse(torrent.name);
    let key: string = parsed.getTmdbCacheKey();
    if (key.length === 0) {
      key = `manual:${torrent.hash}`;
    }
    this.manualMatchCacheKey = key;
    this.manualMatchQuery = parsed.cleanTitle.length > 0 ? parsed.cleanTitle : torrent.name;
    this.manualMatchResults = [];
    this.showManualMatchSheet = true;
    this.runManualPosterSearch();
  }

  private openManualPosterMatchForUnit(unit: MediaDisplayUnit): void {
    let key: string = unit.primaryMeta.getTmdbCacheKey();
    if (key.length === 0 && unit.torrents.length > 0) {
      key = `manual:${unit.torrents[0].hash}`;
    }
    this.manualMatchCacheKey = key;
    this.manualMatchQuery = unit.primaryMeta.cleanTitle.length > 0
      ? unit.primaryMeta.cleanTitle
      : (unit.torrents.length > 0 ? unit.torrents[0].name : '');
    this.manualMatchResults = [];
    this.showManualMatchSheet = true;
    this.runManualPosterSearch();
  }

  private async runManualPosterSearch(): Promise<void> {
    const q: string = this.manualMatchQuery.trim();
    if (q.length === 0 || this.isSearchingManualMatch) {
      return;
    }
    this.isSearchingManualMatch = true;
    this.manualMatchResults = await TmdbService.getInstance().searchManualCandidates(q);
    this.isSearchingManualMatch = false;
  }

  private async handleSelectManualPoster(candidate: TmdbMetadata): Promise<void> {
    await TmdbService.getInstance().applyManualMatch(this.manualMatchCacheKey, candidate);
    this.showManualMatchSheet = false;
    this.tmdbVersion += 1;
    this.actionMessage = `已锁定「${candidate.title}」（${candidate.getSourceBadge()}）`;
  }

  private onScrollToTopRequested(): void {
    this.headerVisible = true;
    this.contentScroller.scrollEdge(Edge.Top);
  }

  private onRefreshRequested(): void {
    this.refreshData(false);
  }

  private onBreakpointChanged(): void {
    if (TpBreakpoint.isWide(this.windowBreakpoint)) {
      this.headerVisible = true;
      this.syncActiveDetailHash();
    }
  }

  private syncActiveDetailHash(): void {
    if (!TpBreakpoint.isWide(this.windowBreakpoint)) {
      return;
    }
    const visible: TorrentInfo[] = this.getVisibleTorrents();
    if (visible.length === 0) {
      this.activeDetailHash = '';
      return;
    }
    const exists: boolean = this.activeDetailHash.length > 0 &&
      visible.some((t: TorrentInfo) => t.hash === this.activeDetailHash);
    if (!exists) {
      this.activeDetailHash = visible[0].hash;
    }
  }

  private updateHeaderVisibility(scrollOffset: number = 0, scrollState: ScrollState = ScrollState.Idle): void {
    if (TpBreakpoint.isWide(this.windowBreakpoint)) {
      if (!this.headerVisible) {
        this.headerVisible = true;
      }
      return;
    }
    const offsetY: number = this.contentScroller.currentOffset().yOffset;
    // Always show header when near top or when user swipes back upward
    if (!this.headerVisible && (offsetY <= 12 || (scrollState === ScrollState.Scroll && scrollOffset < -8))) {
      this.headerVisible = true;
      return;
    }
    // Only collapse header on lists long enough to remain scrollable after collapse
    const minItemsToCollapse: number = this.viewMode === 'compact' ? 12 : 6;
    if (this.headerVisible &&
      this.visibleTorrentCount >= minItemsToCollapse &&
      offsetY > 48 &&
      scrollOffset > 4) {
      this.headerVisible = false;
    }
  }

  private onPollingContextChanged(): void {
    this.stopAutoRefresh();
    if (this.currentTabIndex === 1 && this.isAppForeground) {
      this.refreshData(false);
      this.startAutoRefresh();
    }
  }

  private startAutoRefresh(): void {
    if (this.currentTabIndex !== 1 || !this.isAppForeground) {
      return;
    }
    if (this.pollingTimer === -1) {
      const isActive: boolean = this.torrents.some((t: TorrentInfo) => t.isDownloading() || t.dlspeed > 0 || t.upspeed > 0);
      const interval: number = AppConstants.resolveEffectivePollingMs(this.pollingInterval, isActive);
      this.pollingTimer = setTimeout(() => {
        this.pollingTimer = -1;
        if (!this.isContextMenuOpen) {
          this.refreshData(false).finally(() => {
            this.startAutoRefresh();
          });
        } else {
          this.startAutoRefresh();
        }
      }, interval);
    }
  }

  private stopAutoRefresh(): void {
    if (this.pollingTimer !== -1) {
      clearTimeout(this.pollingTimer);
      this.pollingTimer = -1;
    }
  }

  private async refreshData(fromPull: boolean): Promise<void> {
    if (this.isRefreshing) {
      if (fromPull) {
        this.isPullRefreshing = false;
      }
      this.hasQueuedRefresh = true;
      this.queuedRefreshFromPull = this.queuedRefreshFromPull || fromPull;
      if (fromPull) {
        this.isPullRefreshing = true;
      }
      return;
    }

    this.isRefreshing = true;
    if (fromPull) {
      this.isPullRefreshing = true;
    } else if (this.torrents.length === 0) {
      this.isLoading = true;
    }

    try {
      this.torrents = await this.service.fetchTorrentList();
      this.rebuildDerivedList();
      this.trimSelection();
      this.syncActiveDetailHash();
      this.prefetchTmdbForVisible();
    } finally {
      const shouldRefreshAgain: boolean = this.hasQueuedRefresh;
      const nextRefreshFromPull: boolean = this.queuedRefreshFromPull;
      this.hasQueuedRefresh = false;
      this.queuedRefreshFromPull = false;
      this.isLoading = false;
      if (shouldRefreshAgain) {
        this.isRefreshing = false;
        if (!nextRefreshFromPull) {
          this.isPullRefreshing = false;
        }
        this.refreshData(nextRefreshFromPull);
        return;
      }
      this.isRefreshing = false;
      this.isPullRefreshing = false;
    }
  }

  private changeFilter(index: number): void {
    this.selectedTab = index;
    this.rebuildDerivedList();
    this.clearSelectionState();
    this.onScrollToTopRequested();
    if (this.viewMode === 'media') {
      this.prefetchTmdbForVisible();
    }
  }

  private changeSort(index: number): void {
    this.currentSort = this.sortValues[index];
    this.rebuildDerivedList();
    this.onScrollToTopRequested();
    if (this.viewMode === 'media') {
      this.prefetchTmdbForVisible();
    }
  }

  private trimSelection(): void {
    const next: string[] = [];
    let i: number = 0;
    while (i < this.selectedHashes.length) {
      const torrent = this.findTorrent(this.selectedHashes[i]);
      if (torrent !== null && this.matchesTab(torrent, this.selectedTab)) {
        next.push(this.selectedHashes[i]);
      }
      i += 1;
    }
    this.selectedHashes = next;
    if (this.selectedHashes.length === 0) {
      this.showBulkActionSheet = false;
    }
  }

  private findTorrent(hash: string): TorrentInfo | null {
    return LiveTorrentIndex.find(hash);
  }

  private matchesTab(torrent: TorrentInfo, index: number): boolean {
    if (index === 1) {
      return torrent.isActive();
    }
    if (index === 2) {
      return torrent.isDownloading();
    }
    if (index === 3) {
      return torrent.isPaused();
    }
    if (index === 4) {
      return torrent.isCompleted();
    }
    if (index === 5) {
      return torrent.isError();
    }
    return true;
  }

  private tabCount(index: number): number {
    if (index >= 0 && index < this.tabCounts.length) {
      return this.tabCounts[index];
    }
    return 0;
  }

  private getTorrentTrackerDomain(torrent: TorrentInfo): string {
    if (torrent.tracker.trim().length > 0 && TrackerHealthHelper.isRealTrackerUrl(torrent.tracker)) {
      return TrackerHealthHelper.extractTrackerDomain(torrent.tracker);
    }
    return '';
  }

  private rebuildDerivedList(): void {
    LiveTorrentIndex.rebuild(this.torrents);

    let activeCount: number = 0;
    let downloadingCount: number = 0;
    let pausedCount: number = 0;
    let completedCount: number = 0;
    let errorCount: number = 0;
    const trackerSet: Set<string> = new Set<string>();
    const visible: TorrentInfo[] = [];
    const keyword: string = this.debouncedSearchQuery.trim().toLowerCase();

    for (let i: number = 0; i < this.torrents.length; i++) {
      const torrent: TorrentInfo = this.torrents[i];
      if (torrent.isActive()) {
        activeCount += 1;
      }
      if (torrent.isDownloading()) {
        downloadingCount += 1;
      }
      if (torrent.isPaused()) {
        pausedCount += 1;
      }
      if (torrent.isCompleted()) {
        completedCount += 1;
      }
      if (torrent.isError()) {
        errorCount += 1;
      }
      const domain: string = this.getTorrentTrackerDomain(torrent);
      if (domain.length > 0) {
        trackerSet.add(domain);
      }

      if (!this.matchesTab(torrent, this.selectedTab)) {
        continue;
      }
      if (keyword.length > 0 && !this.matchesKeyword(torrent, keyword, domain)) {
        continue;
      }
      if (this.selectedTagFilter.length > 0 && !this.matchesTag(torrent, this.selectedTagFilter)) {
        continue;
      }
      if (this.selectedCategoryFilter.length > 0 && torrent.category !== this.selectedCategoryFilter) {
        continue;
      }
      if (this.selectedTrackerFilter.length > 0 && domain !== this.selectedTrackerFilter) {
        continue;
      }
      visible.push(torrent);
    }

    visible.sort((a: TorrentInfo, b: TorrentInfo) => this.compareVisibleTorrents(a, b));

    this.tabCounts = [this.torrents.length, activeCount, downloadingCount, pausedCount, completedCount, errorCount];
    const nextTrackers: string[] = Array.from(trackerSet).sort();
    this.trackerFilterOptions = nextTrackers;
    if (this.selectedTrackerFilter.length > 0 && !trackerSet.has(this.selectedTrackerFilter)) {
      this.selectedTrackerFilter = '';
    }

    this.cachedVisibleTorrents = visible;
    this.visibleTorrentCount = visible.length;
    if (visible.length < (this.viewMode === 'compact' ? 12 : 6) && !this.headerVisible) {
      this.headerVisible = true;
    }
    this.torrentDataSource.replaceWithKeys(visible, (item: TorrentInfo) => item.hash);

    if (this.viewMode === 'media') {
      const units: MediaDisplayUnit[] = MediaGroupAggregator.groupTorrents(visible);
      this.cachedVisibleMediaUnits = units;
      this.mediaUnitDataSource.replaceWithKeys(units, (unit: MediaDisplayUnit) => unit.unitKey);
    } else {
      this.cachedVisibleMediaUnits = [];
      this.mediaUnitDataSource.clear();
    }

    this.liveTorrentsTick += 1;
  }

  private getVisibleTorrents(): TorrentInfo[] {
    return this.cachedVisibleTorrents;
  }

  private compareVisibleTorrents(a: TorrentInfo, b: TorrentInfo): number {
    if (this.selectedTab === 0) {
      const rankDiff: number = this.getTorrentDisplayRank(a) - this.getTorrentDisplayRank(b);
      if (rankDiff !== 0) {
        return rankDiff;
      }
    }

    if (this.currentSort === 'added_on') {
      return b.added_on - a.added_on;
    }
    if (this.currentSort === 'eta') {
      const aEta: number = a.eta > 0 ? a.eta : Number.MAX_SAFE_INTEGER;
      const bEta: number = b.eta > 0 ? b.eta : Number.MAX_SAFE_INTEGER;
      if (aEta !== bEta) {
        return aEta - bEta;
      }
      return b.added_on - a.added_on;
    }
    if (this.currentSort === 'size') {
      if (a.size !== b.size) {
        return b.size - a.size;
      }
      return b.added_on - a.added_on;
    }

    if (a.dlspeed !== b.dlspeed) {
      return b.dlspeed - a.dlspeed;
    }
    if (a.upspeed !== b.upspeed) {
      return b.upspeed - a.upspeed;
    }
    return b.added_on - a.added_on;
  }

  private getTorrentDisplayRank(torrent: TorrentInfo): number {
    if (torrent.isDownloading()) {
      return 0;
    }
    if (!torrent.isPaused() && !torrent.isCompleted()) {
      return 1;
    }
    if (torrent.isPaused()) {
      return 2;
    }
    return 3;
  }

  private matchesTag(torrent: TorrentInfo, targetTag: string): boolean {
    if (torrent.tags.length === 0) {
      return false;
    }
    const parts: string[] = torrent.tags.split(',');
    for (const part of parts) {
      if (part.trim() === targetTag) {
        return true;
      }
    }
    return false;
  }

  private matchesKeyword(torrent: TorrentInfo, keyword: string, trackerDomain: string = ''): boolean {
    const name: string = torrent.name.toLowerCase();
    const tags: string = torrent.tags.toLowerCase();
    const category: string = torrent.category.toLowerCase();
    const tracker: string = trackerDomain.toLowerCase();
    return name.includes(keyword) || tags.includes(keyword) || category.includes(keyword) || tracker.includes(keyword);
  }

  private getSelectedCount(): number {
    return this.selectedHashes.length;
  }

  private isSelected(hash: string): boolean {
    return this.selectedHashes.indexOf(hash) >= 0;
  }

  private toggleSelection(hash: string): void {
    const next: string[] = [];
    let found: boolean = false;
    let i: number = 0;
    while (i < this.selectedHashes.length) {
      if (this.selectedHashes[i] === hash) {
        found = true;
      } else {
        next.push(this.selectedHashes[i]);
      }
      i += 1;
    }
    if (!found) {
      next.push(hash);
    }
    this.selectedHashes = next;
  }

  private toggleSelectionMode(): void {
    if (this.torrents.length === 0) {
      AppService.pushPage('AddTorrent');
      return;
    }

    this.selectionMode = !this.selectionMode;
    if (!this.selectionMode) {
      this.selectedHashes = [];
      this.showBulkActionSheet = false;
      this.pendingBulkAction = '';
    }
  }

  private clearSelectionState(): void {
    this.selectedHashes = [];
    this.selectionMode = false;
    this.showBulkActionSheet = false;
    this.pendingBulkAction = '';
  }

  private toggleFilterPanel(): void {
    this.showFilterPanel = !this.showFilterPanel;
    this.headerVisible = true;
    if (this.showFilterPanel) {
      this.contentScroller.scrollEdge(Edge.Top);
      this.refreshCategories();
      this.refreshTags();
    }
  }

  private async refreshCategories(): Promise<void> {
    this.categories = await this.service.fetchCategories();
  }

  private async refreshTags(): Promise<void> {
    this.serverTags = await this.service.fetchTags();
  }

  private async handleCreateTag(): Promise<void> {
    const name: string = this.newTagNameInput.trim();
    if (name.length === 0 || this.isCreatingTag) {
      return;
    }
    this.isCreatingTag = true;
    const ok: boolean = await this.service.createTags([name]);
    this.isCreatingTag = false;
    if (ok) {
      this.newTagNameInput = '';
      await this.refreshTags();
    } else {
      this.actionMessage = '创建标签失败';
    }
  }

  private async handleDeleteTag(name: string): Promise<void> {
    const ok: boolean = await this.service.deleteTags([name]);
    if (ok) {
      if (this.selectedTagFilter === name) {
        this.selectedTagFilter = '';
      }
      await this.refreshTags();
    } else {
      this.actionMessage = '删除标签失败';
    }
  }

  private async handleBatchAddTag(tag: string): Promise<void> {
    if (this.isSettingTag || this.selectedHashes.length === 0) {
      return;
    }
    this.isSettingTag = true;
    const ok: boolean = await this.service.addTags(this.selectedHashes, [tag]);
    this.isSettingTag = false;
    this.showSetTagSheet = false;
    if (ok) {
      this.actionMessage = `已为选中任务添加标签「${tag}」`;
      this.selectedHashes = [];
      this.selectionMode = false;
      await this.refreshData(false);
    } else {
      this.actionMessage = '添加标签失败';
    }
  }

  private async handleBatchRemoveTag(tag: string): Promise<void> {
    if (this.isSettingTag || this.selectedHashes.length === 0) {
      return;
    }
    this.isSettingTag = true;
    const ok: boolean = await this.service.removeTags(this.selectedHashes, [tag]);
    this.isSettingTag = false;
    this.showSetTagSheet = false;
    if (ok) {
      this.actionMessage = `已移除标签「${tag}」`;
      this.selectedHashes = [];
      this.selectionMode = false;
      await this.refreshData(false);
    } else {
      this.actionMessage = '移除标签失败';
    }
  }

  private async handleCreateCategory(): Promise<void> {
    const name: string = this.newCategoryNameInput.trim();
    if (name.length === 0 || this.isCreatingCategory) {
      return;
    }
    this.isCreatingCategory = true;
    const success: boolean = await this.service.createCategory(name, '');
    this.isCreatingCategory = false;
    if (success) {
      this.newCategoryNameInput = '';
      await this.refreshCategories();
    } else {
      this.actionMessage = '创建分类失败';
    }
  }

  private async handleDeleteCategory(name: string): Promise<void> {
    const success: boolean = await this.service.removeCategories([name]);
    if (success) {
      if (this.selectedCategoryFilter === name) {
        this.selectedCategoryFilter = '';
      }
      await this.refreshCategories();
    } else {
      this.actionMessage = '删除分类失败';
    }
  }

  private async handleSetCategory(category: string): Promise<void> {
    if (this.isSettingCategory || this.selectedHashes.length === 0) {
      return;
    }
    this.isSettingCategory = true;
    const success: boolean = await this.service.setTorrentCategory(this.selectedHashes, category);
    this.isSettingCategory = false;
    this.showSetCategorySheet = false;
    if (success) {
      this.actionMessage = category.length > 0 ? `已设置分类"${category}"` : '已清除分类';
      this.selectedHashes = [];
      this.selectionMode = false;
      await this.refreshData(false);
    } else {
      this.actionMessage = '设置分类失败';
    }
  }

  private toggleSelectAll(): void {
    const visible: TorrentInfo[] = this.getVisibleTorrents();
    if (visible.length === 0) {
      return;
    }
    if (this.selectedHashes.length === visible.length) {
      this.selectedHashes = [];
      return;
    }

    const next: string[] = [];
    let i: number = 0;
    while (i < visible.length) {
      next.push(visible[i].hash);
      i += 1;
    }
    this.selectedHashes = next;
  }

  private requestBulkAction(action: string): void {
    if (this.selectedHashes.length === 0) {
      this.actionMessage = '先选择至少 1 个任务';
      return;
    }
    if (action === 'setCategory') {
      this.showSetCategorySheet = true;
      return;
    }
    if (action === 'setTag') {
      this.refreshTags();
      this.showSetTagSheet = true;
      return;
    }
    if (action === 'setShareLimits') {
      this.bulkShareRatioInput = '-2';
      this.bulkShareTimeInput = '-2';
      this.showShareLimitSheet = true;
      return;
    }
    if (action === 'manageTracker') {
      this.batchTrackerMode = 0;
      this.batchTrackerUrlsInput = '';
      this.batchTrackerFindInput = '';
      this.batchTrackerReplaceInput = '';
      this.batchTrackerRemoveInput = '';
      this.showBatchTrackerSheet = true;
      return;
    }
    this.pendingBulkAction = action;
    this.showBulkActionSheet = true;
  }

  private async handleBatchTrackerSubmit(): Promise<void> {
    if (this.isSavingBatchTracker || this.selectedHashes.length === 0) {
      return;
    }
    const hashes: string[] = this.selectedHashes.slice();
    if (this.batchTrackerMode === 0) {
      const urls: string[] = TrackerHealthHelper.parseTrackerUrls(this.batchTrackerUrlsInput);
      if (urls.length === 0) {
        this.actionMessage = '请输入至少一个有效的 http/https/udp Tracker 地址';
        return;
      }
      this.isSavingBatchTracker = true;
      const res: BatchTrackerResult = await this.service.batchAddTrackers(hashes, urls);
      this.isSavingBatchTracker = false;
      this.showBatchTrackerSheet = false;
      this.actionMessage = res.succeeded > 0
        ? `已向 ${res.succeeded}/${res.total} 个任务添加 ${urls.length} 条 Tracker`
        : '批量添加 Tracker 失败';
      if (res.succeeded > 0) {
        this.selectedHashes = [];
        this.selectionMode = false;
        await this.refreshData(false);
      }
      return;
    }

    if (this.batchTrackerMode === 1) {
      const findText: string = this.batchTrackerFindInput.trim();
      const replaceText: string = this.batchTrackerReplaceInput.trim();
      if (findText.length === 0 || replaceText.length === 0) {
        this.actionMessage = '请完整填写查找内容与替换内容';
        return;
      }
      if (findText === replaceText) {
        this.actionMessage = '查找与替换内容相同，无需变更';
        return;
      }
      this.isSavingBatchTracker = true;
      const res: BatchTrackerResult = await this.service.batchReplaceTracker(hashes, findText, replaceText);
      this.isSavingBatchTracker = false;
      this.showBatchTrackerSheet = false;
      if (res.succeeded > 0) {
        this.actionMessage = res.skipped > 0
          ? `已替换 ${res.succeeded} 个任务（${res.skipped} 个未匹配）`
          : `已成功替换 ${res.succeeded}/${res.total} 个任务的 Tracker`;
        this.selectedHashes = [];
        this.selectionMode = false;
        await this.refreshData(false);
      } else if (res.skipped === res.total) {
        this.actionMessage = '所选任务中未找到匹配的 Tracker';
      } else {
        this.actionMessage = '批量替换 Tracker 失败';
      }
      return;
    }

    const matchText: string = this.batchTrackerRemoveInput.trim();
    if (matchText.length === 0) {
      this.actionMessage = '请输入需要移除的 Tracker 域名或关键词';
      return;
    }
    this.isSavingBatchTracker = true;
    const res: BatchTrackerResult = await this.service.batchRemoveTrackers(hashes, matchText);
    this.isSavingBatchTracker = false;
    this.showBatchTrackerSheet = false;
    if (res.succeeded > 0) {
      this.actionMessage = res.skipped > 0
        ? `已从 ${res.succeeded} 个任务移除匹配 Tracker（${res.skipped} 个未匹配）`
        : `已从 ${res.succeeded}/${res.total} 个任务移除匹配 Tracker`;
      this.selectedHashes = [];
      this.selectionMode = false;
      await this.refreshData(false);
    } else if (res.skipped === res.total) {
      this.actionMessage = '所选任务中未找到匹配的 Tracker';
    } else {
      this.actionMessage = '批量移除 Tracker 失败';
    }
  }

  private cancelBulkAction(): void {
    this.showBulkActionSheet = false;
    this.pendingBulkAction = '';
  }

  private async confirmBulkAction(): Promise<void> {
    if (this.selectedHashes.length === 0) {
      this.cancelBulkAction();
      return;
    }

    let success: boolean = false;
    if (this.pendingBulkAction === 'delete') {
      success = await this.service.deleteTorrents(this.selectedHashes, false);
      this.actionMessage = success ? `已删除 ${this.selectedHashes.length} 个任务` : '批量删除失败';
    } else if (this.pendingBulkAction === 'resume') {
      success = await this.service.resumeTorrents(this.selectedHashes);
      this.actionMessage = success ? `已恢复 ${this.selectedHashes.length} 个任务` : '批量恢复失败';
    } else {
      success = await this.service.pauseTorrents(this.selectedHashes);
      this.actionMessage = success ? `已暂停 ${this.selectedHashes.length} 个任务` : '批量暂停失败';
    }

    this.cancelBulkAction();
    if (success) {
      this.selectedHashes = [];
      this.selectionMode = false;
      await this.refreshData(false);
    }
  }

  private getBulkActionLabel(): string {
    if (this.pendingBulkAction === 'delete') {
      return '删除';
    }
    if (this.pendingBulkAction === 'resume') {
      return '恢复';
    }
    return '暂停';
  }

  private getBulkConfirmButtonText(): string {
    if (this.pendingBulkAction === 'delete') {
      return '确认删除';
    }
    if (this.pendingBulkAction === 'resume') {
      return '确认恢复';
    }
    return '确认暂停';
  }

  private isFilterActive(): boolean {
    return this.showFilterPanel || this.currentSort !== this.sortValues[0] ||
      this.selectedTagFilter.length > 0 || this.selectedCategoryFilter.length > 0 ||
      this.selectedTrackerFilter.length > 0;
  }

  private shouldResumeSelection(): boolean {
    if (this.selectedHashes.length === 0) {
      return false;
    }

    let i: number = 0;
    while (i < this.selectedHashes.length) {
      const torrent: TorrentInfo | null = this.findTorrent(this.selectedHashes[i]);
      if (torrent === null || !torrent.isPaused()) {
        return false;
      }
      i += 1;
    }
    return true;
  }

  private getPanelTagOptions(): string[] {
    const values: string[] = [];
    for (const st of this.serverTags) {
      const trimmed: string = st.trim();
      if (trimmed.length > 0 && values.indexOf(trimmed) < 0) {
        values.push(trimmed);
      }
    }
    let i: number = 0;
    while (i < this.torrents.length) {
      const tagLine: string = this.torrents[i].tags;
      if (tagLine.length > 0) {
        const tags: string[] = tagLine.split(',');
        let j: number = 0;
        while (j < tags.length) {
          const tag: string = tags[j].trim();
          if (tag.length > 0 && values.indexOf(tag) < 0) {
            values.push(tag);
          }
          j += 1;
        }
      }
      i += 1;
    }
    return values;
  }

  private getAffectedNames(): string[] {
    const names: string[] = [];
    let i: number = 0;
    while (i < this.selectedHashes.length && names.length < 3) {
      const torrent: TorrentInfo | null = this.findTorrent(this.selectedHashes[i]);
      if (torrent !== null) {
        names.push(torrent.name);
      }
      i += 1;
    }
    return names;
  }

  private getTorrentRenderKey(torrent: TorrentInfo): string {
    // Keep stable hash key so periodic refreshes update TorrentListItem via @Consume
    // without destroying ListItem (preserving open context menus and swipe actions).
    return torrent.hash;
  }

  private getQueueTotalDownloadSpeed(): number {
    let total: number = 0;
    for (const t of this.torrents) {
      total += Math.max(0, t.dlspeed);
    }
    return total;
  }

  private getQueueTotalUploadSpeed(): number {
    let total: number = 0;
    for (const t of this.torrents) {
      total += Math.max(0, t.upspeed);
    }
    return total;
  }

  private async handleQuickToggleTorrent(torrent: TorrentInfo): Promise<void> {
    this.triggerHaptic();
    const ok: boolean = torrent.isPaused()
      ? await this.service.resumeTorrents([torrent.hash])
      : await this.service.pauseTorrents([torrent.hash]);
    this.actionMessage = ok
      ? (torrent.isPaused() ? `已继续：${torrent.name}` : `已暂停：${torrent.name}`)
      : '操作失败，请稍后重试';
    if (ok) {
      await this.refreshData(false);
    }
  }

  private async handleQuickReannounce(torrent: TorrentInfo): Promise<void> {
    this.triggerHaptic();
    const ok: boolean = await this.service.reannounceTorrents([torrent.hash]);
    this.actionMessage = ok ? '已向 Tracker 重新汇报' : '重新汇报失败';
  }

  private async handleQuickRecheck(torrent: TorrentInfo): Promise<void> {
    this.triggerHaptic();
    const ok: boolean = await this.service.recheckTorrents([torrent.hash]);
    this.actionMessage = ok ? '已开始强制校验文件' : '发起校验失败';
  }

  private requestSingleDelete(torrent: TorrentInfo): void {
    this.triggerHaptic();
    this.selectionMode = true;
    this.selectedHashes = [torrent.hash];
    this.pendingBulkAction = 'delete';
    this.showBulkActionSheet = true;
  }

  private openTorrent(hash: string): void {
    if (TpBreakpoint.isWide(this.windowBreakpoint)) {
      this.triggerHaptic();
      this.activeDetailHash = hash;
      return;
    }
    AppService.pushPage('TorrentDetail', hash);
  }

  @Builder
  private listMasterPane() {
    Stack() {
      Column({ space: 0 }) {
        // Always reserve top status-bar safe area so list items never overlap camera cutout
        Row()
          .width('100%')
          .height(this.topAvoidHeight)

        Column() {
          Column({ space: 12 }) {
            this.headerSection()
            this.queueSummaryStrip()

            this.toolbarSection()
            this.viewModeBarSection()
            this.segmentSection()

            if (this.showFilterPanel && this.torrents.length > 0) {
              this.filterPanelSection()
            }

            if (this.selectionMode && this.torrents.length > 0) {
              this.bulkBarSection()
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 12 })
          .translate({ y: this.headerVisible ? 0 : -16 })
          .opacity(this.headerVisible ? 1 : 0)
          .animation({ curve: curves.responsiveSpringMotion(0.34, 0.94) })
          .onAreaChange((_old: Area, area: Area) => {
            const h: number = area.height as number;
            if (h > 20 && Math.abs(h - this.headerNaturalHeight) > 1) {
              this.headerNaturalHeight = h;
            }
          })
        }
        .width('100%')
        .height(this.headerVisible ? (this.headerNaturalHeight > 0 ? this.headerNaturalHeight : undefined) : 0)
        .clip(true)
        .animation({ curve: curves.responsiveSpringMotion(0.34, 0.94) })

      Refresh({ refreshing: $$this.isPullRefreshing }) {
        List({ space: this.viewMode === 'compact' ? 8 : 12, scroller: this.contentScroller }) {
          if (this.torrents.length === 0 && !this.isLoading) {
            ListItem() {
              this.emptyQueueSection()
            }
          } else if (this.visibleTorrentCount === 0 && !this.isLoading) {
            ListItem() {
              this.emptyResultSection()
            }
          } else if (this.isLoading && this.torrents.length === 0) {
            ListItem() {
              this.loadingQueueSection()
            }
          } else if (this.viewMode === 'media') {
            LazyForEach(this.mediaUnitDataSource, (unit: MediaDisplayUnit) => {
              if (unit.isSeriesGroup) {
                ListItem() {
                  MediaSeriesGroupCard({
                    unit: unit,
                    posterUrl: this.getTmdbPosterForUnit(unit),
                    tmdbTitle: this.getTmdbTitleForUnit(unit),
                    tmdbRating: this.getTmdbRatingForUnit(unit),
                    activeDetailHash: this.activeDetailHash,
                    onOpenEpisode: (hash: string) => {
                      this.openTorrent(hash);
                    },
                    onToggleSelectEpisode: (hash: string) => {
                      this.toggleSelection(hash);
                    },
                    onToggleGroupPause: (hashes: string[], shouldResume: boolean) => {
                      this.handleToggleGroupPause(hashes, shouldResume);
                    },
                    onManualMatchPoster: () => {
                      this.openManualPosterMatchForUnit(unit);
                    }
                  })
                }
              } else {
                ListItem() {
                  Column() {
                    MediaTorrentCard({
                      torrent: unit.torrents[0],
                      meta: unit.primaryMeta,
                      posterUrl: this.getTmdbPosterForUnit(unit),
                      tmdbTitle: this.getTmdbTitleForUnit(unit),
                      tmdbRating: this.getTmdbRatingForUnit(unit),
                      tmdbYear: this.getTmdbYearForUnit(unit),
                      onItemClick: (hash: string) => {
                        this.openTorrent(hash);
                      },
                      onToggleSelect: (hash: string) => {
                        this.toggleSelection(hash);
                      }
                    })
                    .bindContextMenu(this.torrentContextMenu(unit.torrents[0]), ResponseType.LongPress, {
                      onAppear: () => {
                        this.isContextMenuOpen = true;
                      },
                      onDisappear: () => {
                        this.isContextMenuOpen = false;
                      }
                    })
                  }
                  .borderRadius(20)
                  .border({
                    width: TpBreakpoint.isWide(this.windowBreakpoint) && this.activeDetailHash === unit.torrents[0].hash ? 1.5 : 0,
                    color: $r('app.color.accent_color')
                  })
                }
                .swipeAction({
                  end: {
                    builder: () => {
                      this.swipeActionButtons(unit.torrents[0]);
                    }
                  }
                })
              }
            }, (unit: MediaDisplayUnit) => this.getMediaUnitRenderKey(unit))
          } else if (this.viewMode === 'compact') {
            LazyForEach(this.torrentDataSource, (torrent: TorrentInfo) => {
              ListItem() {
                Column() {
                  CompactTorrentItem({
                    torrent: torrent,
                    onItemClick: (hash: string) => {
                      this.openTorrent(hash);
                    },
                    onToggleSelect: (hash: string) => {
                      this.toggleSelection(hash);
                    }
                  })
                  .bindContextMenu(this.torrentContextMenu(torrent), ResponseType.LongPress, {
                    onAppear: () => {
                      this.isContextMenuOpen = true;
                    },
                    onDisappear: () => {
                      this.isContextMenuOpen = false;
                    }
                  })
                }
                .borderRadius(14)
                .border({
                  width: TpBreakpoint.isWide(this.windowBreakpoint) && this.activeDetailHash === torrent.hash ? 1.5 : 0,
                  color: $r('app.color.accent_color')
                })
              }
              .swipeAction({
                end: {
                  builder: () => {
                    this.swipeActionButtons(torrent);
                  }
                }
              })
            }, (torrent: TorrentInfo) => this.getTorrentRenderKey(torrent))
          } else {
            LazyForEach(this.torrentDataSource, (torrent: TorrentInfo) => {
              ListItem() {
                Column() {
                  TorrentListItem({
                    torrent: torrent,
                    onItemClick: (hash: string) => {
                      this.openTorrent(hash);
                    },
                    onToggleSelect: (hash: string) => {
                      this.toggleSelection(hash);
                    }
                  })
                  .bindContextMenu(this.torrentContextMenu(torrent), ResponseType.LongPress, {
                    onAppear: () => {
                      this.isContextMenuOpen = true;
                    },
                    onDisappear: () => {
                      this.isContextMenuOpen = false;
                    }
                  })
                }
                .borderRadius(20)
                .border({
                  width: TpBreakpoint.isWide(this.windowBreakpoint) && this.activeDetailHash === torrent.hash ? 1.5 : 0,
                  color: $r('app.color.accent_color')
                })
              }
              .swipeAction({
                end: {
                  builder: () => {
                    this.swipeActionButtons(torrent);
                  }
                }
              })
            }, (torrent: TorrentInfo) => this.getTorrentRenderKey(torrent))
          }

          ListItem() {
            Row().width('100%').height(this.rootTabBarReserveHeight + 16)
          }
        }
        .cachedCount(6)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .padding({ left: 16, right: 16, top: 0, bottom: 0 })
        .onScrollIndex((start: number, end: number) => {
          this.visibleStartIndex = start;
          this.visibleEndIndex = end;
          const shouldShowTop: boolean = start >= 4;
          if (this.showBackToTop !== shouldShowTop) {
            this.showBackToTop = shouldShowTop;
          }
          this.scheduleViewportTmdbPrefetch();
        })
        .onReachStart(() => {
          if (!this.headerVisible) {
            this.headerVisible = true;
          }
        })
        .onDidScroll((scrollOffset: number, scrollState: ScrollState) => {
          this.updateHeaderVisibility(scrollOffset, scrollState);
        })
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(Color.Transparent)
        .opacity(this.listModeOpacity)
        .translate({ y: this.listModeOffsetY })
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(Color.Transparent)
      .onRefreshing(() => {
        this.headerVisible = true;
        this.refreshData(true);
      })
    }
    .width('100%')
    .height('100%')

      Column() {
        Blank()
        if ((!this.headerVisible || this.showBackToTop) && this.torrents.length > 0 &&
            !this.showBulkActionSheet && !this.showCategoryMgmtSheet && !this.showSetCategorySheet) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.chevron_up'))
              .fontSize(18)
              .fontColor([$r('app.color.tab_active_fg')])
          }
          .width(44)
          .height(44)
          .linearGradient({ angle: 135, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
          .borderRadius(999)
          .shadow({ radius: 20, color: '#402563EB', offsetX: 0, offsetY: 6 })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
          .visualEffect(
            new hdsEffect.HdsEffectBuilder()
              .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
              .buildEffect()
          )
          .margin({ right: 20, bottom: this.rootTabBarReserveHeight + 16 })
          .transition(
            TransitionEffect.asymmetric(
              TransitionEffect.opacity(0)
                .combine(TransitionEffect.scale({ x: 0.75, y: 0.75 }))
                .animation({ duration: 260, curve: Curve.FastOutSlowIn }),
              TransitionEffect.opacity(0)
                .combine(TransitionEffect.scale({ x: 0.75, y: 0.75 }))
                .animation({ duration: 180, curve: Curve.EaseIn })
            )
          )
          .onClick(() => {
            this.onScrollToTopRequested();
          })
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.End)
      .justifyContent(FlexAlign.End)
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      TpAuroraBackdrop()

      if (TpBreakpoint.isWide(this.windowBreakpoint)) {
        Row({ space: 0 }) {
          Column() {
            this.listMasterPane()
          }
          .width('42%')
          .constraintSize({ minWidth: 300, maxWidth: 440 })
          .height('100%')
          .border({ width: { right: 1 }, color: $r('app.color.dashboard_border') })

          Column() {
            if (this.activeDetailHash.length > 0) {
              TorrentDetailPage({
                torrentHash: this.activeDetailHash,
                isEmbeddedPane: true,
                onDeleted: () => {
                  this.activeDetailHash = '';
                  this.refreshData(false);
                }
              })
            } else {
              Column() {
                TpEmptyCard({
                  icon: $r('sys.symbol.doc_text'),
                  title: '选择左侧任务查看详情',
                  subtitle: '折叠屏 / 平板双栏模式已开启，点击任务即可实时查看分片热力带、文件优先级与 Tracker 状态',
                  actionLabel: '+ 添加新种子',
                  onAction: () => {
                    AppService.pushPage('AddTorrent');
                  }
                })
              }
              .width('100%')
              .constraintSize({ maxWidth: 420 })
              .padding(24)
            }
          }
          .layoutWeight(1)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .height('100%')
        .opacity(this.contentOpacity)
        .translate({ y: this.contentOffsetY })
        .blur(this.showBulkActionSheet || this.showCategoryMgmtSheet || this.showSetCategorySheet ||
          this.showTagMgmtSheet || this.showSetTagSheet || this.showShareLimitSheet ||
          this.showBatchTrackerSheet || this.showManualMatchSheet ? 16 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })
      } else {
        Column() {
          this.listMasterPane()
        }
        .width('100%')
        .height('100%')
        .opacity(this.contentOpacity)
        .translate({ y: this.contentOffsetY })
        .blur(this.showBulkActionSheet || this.showCategoryMgmtSheet || this.showSetCategorySheet ||
          this.showTagMgmtSheet || this.showSetTagSheet || this.showShareLimitSheet ||
          this.showBatchTrackerSheet || this.showManualMatchSheet ? 16 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })
      }

      if (this.showBulkActionSheet) {
        this.bulkActionSheet()
      }
      if (this.showCategoryMgmtSheet) {
        this.categoryMgmtSheet()
      }
      if (this.showSetCategorySheet) {
        this.setCategorySheet()
      }
      if (this.showTagMgmtSheet) {
        this.tagMgmtSheet()
      }
      if (this.showSetTagSheet) {
        this.setTagSheet()
      }
      if (this.showShareLimitSheet) {
        this.bulkShareLimitSheet()
      }
      if (this.showBatchTrackerSheet) {
        this.batchTrackerSheet()
      }
      if (this.showManualMatchSheet) {
        this.manualPosterMatchSheet()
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
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  queueSummaryStrip() {
    Row({ space: 10 }) {
      Row({ space: 12 }) {
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.arrow_down'))
            .fontSize(12)
            .fontColor([$r('app.color.accent_color')])
            .symbolEffect(new PulseSymbolEffect(), this.getQueueTotalDownloadSpeed() > 0)
          Text(FormatUtils.formatSpeed(this.getQueueTotalDownloadSpeed()))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
        }
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.arrow_up'))
            .fontSize(12)
            .fontColor([$r('app.color.upload_color')])
            .symbolEffect(new PulseSymbolEffect(), this.getQueueTotalUploadSpeed() > 0)
          Text(FormatUtils.formatSpeed(this.getQueueTotalUploadSpeed()))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .layoutWeight(1)

      Row({ space: 4 }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(12)
          .fontColor([Color.White])
        Text('新建')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
      }
      .height(26)
      .padding({ left: 10, right: 11 })
      .borderRadius(999)
      .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick(() => {
        this.triggerHaptic();
        AppService.pushPage('AddTorrent');
      })
    }
    .width('100%')
    .height(40)
    .padding({ left: 14, right: 10 })
    .borderRadius(14)
    .backgroundColor($r('app.color.card_background'))
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  swipeActionButtons(torrent: TorrentInfo) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        SymbolGlyph(torrent.isPaused() ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
          .fontSize(16)
          .fontColor([Color.White])
        Text(torrent.isPaused() ? '继续' : '暂停')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }
      .width(60)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(torrent.isPaused() ? $r('app.color.accent_color') : $r('app.color.warning_color'))
      .borderRadius(16)
      .onClick(() => {
        this.handleQuickToggleTorrent(torrent);
      })

      Column({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(16)
          .fontColor([Color.White])
        Text('删除')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }
      .width(60)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.error_color'))
      .borderRadius(16)
      .onClick(() => {
        this.requestSingleDelete(torrent);
      })
    }
    .padding({ left: 8 })
  }

  @Builder
  torrentContextMenu(torrent: TorrentInfo) {
    Menu() {
      MenuItem({ content: torrent.isPaused() ? '继续下载' : '暂停任务' })
        .onClick(() => { this.handleQuickToggleTorrent(torrent); })
      MenuItem({ content: '查看任务详情' })
        .onClick(() => { this.openTorrent(torrent.hash); })
      MenuItem({ content: '手动匹配海报' })
        .onClick(() => { this.openManualPosterMatch(torrent); })
      MenuItem({ content: '重新汇报 Tracker' })
        .onClick(() => { this.handleQuickReannounce(torrent); })
      MenuItem({ content: '强制校验文件' })
        .onClick(() => { this.handleQuickRecheck(torrent); })
      MenuItem({ content: '进入多选模式' })
        .onClick(() => {
          this.triggerHaptic();
          this.selectionMode = true;
          this.toggleSelection(torrent.hash);
        })
      MenuItem({ content: '删除任务' })
        .contentFontColor($r('app.color.error_color'))
        .onClick(() => { this.requestSingleDelete(torrent); })
    }
  }

  @Builder
  headerSection() {
    Row({ space: 8 }) {
      Text('下载管理').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).letterSpacing(-0.4)
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
          .fontSize(14)
          .fontColor([this.isFilterActive() ? $r('app.color.accent_color') : $r('app.color.text_primary')])
          .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.filterIconTick)
        Text('筛选').fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(this.isFilterActive() ? $r('app.color.accent_color') : $r('app.color.text_primary'))
      }
      .padding({ left: 12, right: 12 }).height(32).backgroundColor($r('app.color.card_background')).borderRadius(999)
      .border({ width: 1, color: this.isFilterActive() ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
      .onClick(() => {
        this.triggerHaptic();
        this.filterIconTick += 1;
        this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
          this.toggleFilterPanel();
        });
      })
      Row({ space: 5 }) {
        SymbolGlyph(this.torrents.length === 0 ? $r('sys.symbol.plus') : $r('sys.symbol.checkmark_circle'))
          .fontSize(14)
          .fontColor([this.selectionMode ? $r('app.color.accent_color') : $r('app.color.text_primary')])
          .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.multiIconTick)
        Text(this.torrents.length === 0 ? '添加' : (this.selectionMode ? '取消' : '多选'))
          .fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(this.selectionMode ? $r('app.color.accent_color') : $r('app.color.text_primary'))
      }
      .padding({ left: 12, right: 12 }).height(32)
      .backgroundColor(this.selectionMode ? $r('app.color.dashboard_surface_info') : $r('app.color.card_background'))
      .borderRadius(999)
      .border({ width: 1, color: this.selectionMode ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
      .onClick(() => {
        this.triggerHaptic();
        this.multiIconTick += 1;
        this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
          this.toggleSelectionMode();
        });
      })
    }
    .height(38)
  }

  @Builder
  viewModeBarSection() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Start }) {
        // Spring-gliding active pill indicator
        Row()
          .width(64)
          .height(28)
          .borderRadius(9)
          .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#2563EB', 1]] })
          .shadow({ radius: 8, color: '#330A59F7', offsetY: 2 })
          .translate({ x: this.getViewModeIndex() * 64 })
          .animation({ curve: curves.springMotion(0.28, 0.80) })

        Row({ space: 0 }) {
          this.viewModeSegmentItem('media', '影视', $r('sys.symbol.play_fill'))
          this.viewModeSegmentItem('classic', '列表', $r('sys.symbol.doc_text'))
          this.viewModeSegmentItem('compact', '紧凑', $r('sys.symbol.list_bullet'))
        }
      }
      .padding(3)
      .backgroundColor($r('app.color.card_background'))
      .borderRadius(12)
      .border({ width: 1, color: $r('app.color.dashboard_border') })

      Blank()

      Text(`显示 ${this.visibleTorrentCount} 项`)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor($r('app.color.card_background'))
        .borderRadius(999)
        .border({ width: 1, color: $r('app.color.dashboard_border') })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  viewModeSegmentItem(mode: string, label: string, icon: Resource) {
    Row({ space: 4 }) {
      SymbolGlyph(icon)
        .fontSize(11)
        .fontColor([this.viewMode === mode ? Color.White : $r('app.color.text_secondary')])
      Text(label)
        .fontSize(12)
        .fontWeight(this.viewMode === mode ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.viewMode === mode ? Color.White : $r('app.color.text_secondary'))
    }
    .width(64)
    .height(28)
    .justifyContent(FlexAlign.Center)
    .borderRadius(9)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .onClick(() => {
      this.triggerHaptic();
      this.setViewMode(mode);
    })
  }

  @Builder
  segmentSection() {
    Scroll() {
      Row({ space: 6 }) {
        ForEach(this.filterTabs, (tab: string, index: number) => {
          Row({ space: 4 }) {
            Text(tab)
              .fontSize(12)
              .fontWeight(this.selectedTab === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(
                this.selectedTab === index
                  ? Color.White
                  : (index === 5 && this.tabCount(5) > 0 ? $r('app.color.error_color') : $r('app.color.text_secondary'))
              )
            Text(`${this.tabCount(index)}`)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(
                this.selectedTab === index
                  ? '#E6FFFFFF'
                  : (index === 5 && this.tabCount(5) > 0 ? $r('app.color.error_color') : $r('app.color.text_hint'))
              )
          }
          .height(34)
          .padding({ left: 12, right: 12 })
          .borderRadius(999)
          .backgroundColor(this.selectedTab === index ? $r('app.color.accent_color') : $r('app.color.card_background'))
          .border({
            width: 1,
            color: this.selectedTab === index
              ? $r('app.color.accent_color')
              : (index === 5 && this.tabCount(5) > 0 ? $r('app.color.error_color') : $r('app.color.dashboard_border'))
          })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
          .animation({ duration: 180, curve: Curve.FastOutSlowIn })
          .onClick(() => {
            this.triggerHaptic();
            this.changeFilter(index);
          })
        }, (tab: string) => tab)
      }
      .constraintSize({ minWidth: '100%' })
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  @Builder
  toolbarSection() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(15)
        .fontColor([this.searchFocused ? $r('app.color.accent_color') : $r('app.color.text_hint')])
      TextInput({ placeholder: '搜索片名、站点、标签或分类', text: this.searchQuery })
        .layoutWeight(1).height(38).padding(0).fontSize(13).fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_hint')).backgroundColor(Color.Transparent)
        .caretColor($r('app.color.accent_color'))
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .onFocus(() => { this.searchFocused = true; })
        .onBlur(() => { this.searchFocused = false; })
        .onChange((value: string) => {
          this.scheduleSearchRebuild(value);
        })
    }
    .height(42).padding({ left: 14, right: 12 }).backgroundColor($r('app.color.card_background')).borderRadius(14)
    .border({
      width: this.searchFocused ? 1.5 : 1,
      color: this.searchFocused ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
    })
    .animation({ duration: 180, curve: Curve.EaseOut })
  }

  @Builder
  filterPanelSection() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 4 }) {
          Text('筛选与排序')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('聚焦活跃下载，按速率优先查看')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text(`结果 ${this.visibleTorrentCount} 项`)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.accent_color'))
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
      }
      .width('100%')

      Row({ space: 8 }) {
        ForEach(this.sortLabels, (label: string, index?: number) => {
          if (index !== undefined) {
            Row() {
              Text(label)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.currentSort === this.sortValues[index] ? $r('app.color.tab_active_fg') : $r('app.color.text_primary'))
            }
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(this.currentSort === this.sortValues[index] ? $r('app.color.tab_active_bg') : $r('app.color.dashboard_surface_soft'))
            .border({
              width: this.currentSort === this.sortValues[index] ? 0 : 1,
              color: $r('app.color.dashboard_border')
            })
            .borderRadius(999)
            .onClick(() => {
              this.changeSort(index);
            })
          }
        }, (label: string, index?: number) => `${index}`)
      }
      .width('100%')

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Text('标签')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
          Text(this.selectedTagFilter.length > 0 ? this.selectedTagFilter : '全部')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
          Blank()
          Text('管理')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
            .onClick(() => {
              this.showTagMgmtSheet = true;
            })
        }
        .width('100%')

        Scroll() {
            Row({ space: 8 }) {
              Row() {
                Text('全部标签')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.selectedTagFilter.length === 0 ? $r('app.color.accent_color') : $r('app.color.text_primary'))
              }
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor(this.selectedTagFilter.length === 0 ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
              .border({
                width: 1,
                color: this.selectedTagFilter.length === 0 ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
              })
              .borderRadius(999)
              .onClick(() => {
                this.selectedTagFilter = '';
                this.rebuildDerivedList();
                this.clearSelectionState();
              })

              ForEach(this.getPanelTagOptions(), (tag: string) => {
                Row() {
                  Text(`#${tag}`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.selectedTagFilter === tag ? $r('app.color.accent_color') : $r('app.color.text_primary'))
                }
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor(this.selectedTagFilter === tag ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
                .border({
                  width: 1,
                  color: this.selectedTagFilter === tag ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
                })
                .borderRadius(999)
                .onClick(() => {
                  this.selectedTagFilter = this.selectedTagFilter === tag ? '' : tag;
                  this.rebuildDerivedList();
                  this.clearSelectionState();
                })
              }, (tag: string) => tag)
            }
            .constraintSize({ minWidth: '100%' })
          }
          .scrollBar(BarState.Off)
          .scrollable(ScrollDirection.Horizontal)
          .width('100%')
      }

      if (this.categories.length > 0) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text('分类')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Text(this.selectedCategoryFilter.length > 0 ? this.selectedCategoryFilter : '全部')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
            Blank()
            Text('管理')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor($r('app.color.dashboard_surface_info'))
              .borderRadius(999)
              .onClick(() => {
                this.showCategoryMgmtSheet = true;
              })
          }
          .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              Row() {
                Text('全部分类')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.selectedCategoryFilter.length === 0 ? $r('app.color.accent_color') : $r('app.color.text_primary'))
              }
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor(this.selectedCategoryFilter.length === 0 ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
              .border({
                width: 1,
                color: this.selectedCategoryFilter.length === 0 ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
              })
              .borderRadius(999)
              .onClick(() => {
                this.selectedCategoryFilter = '';
                this.rebuildDerivedList();
                this.clearSelectionState();
              })

              ForEach(this.categories, (category: string) => {
                Row() {
                  Text(category)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.selectedCategoryFilter === category ? $r('app.color.accent_color') : $r('app.color.text_primary'))
                }
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor(this.selectedCategoryFilter === category ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
                .border({
                  width: 1,
                  color: this.selectedCategoryFilter === category ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
                })
                .borderRadius(999)
                .onClick(() => {
                  this.selectedCategoryFilter = this.selectedCategoryFilter === category ? '' : category;
                  this.rebuildDerivedList();
                  this.clearSelectionState();
                })
              }, (category: string) => category)
            }
            .constraintSize({ minWidth: '100%' })
          }
          .scrollBar(BarState.Off)
          .scrollable(ScrollDirection.Horizontal)
          .width('100%')
        }
      }

      if (this.trackerFilterOptions.length > 0) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text('站点 (Tracker)')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Text(this.selectedTrackerFilter.length > 0 ? this.selectedTrackerFilter : '全部')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
          }
          .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              Row() {
                Text('全部站点')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.selectedTrackerFilter.length === 0 ? $r('app.color.accent_color') : $r('app.color.text_primary'))
              }
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor(this.selectedTrackerFilter.length === 0 ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
              .border({
                width: 1,
                color: this.selectedTrackerFilter.length === 0 ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
              })
              .borderRadius(999)
              .onClick(() => {
                this.selectedTrackerFilter = '';
                this.rebuildDerivedList();
                this.clearSelectionState();
              })

              ForEach(this.trackerFilterOptions, (domain: string) => {
                Row() {
                  Text(domain)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.selectedTrackerFilter === domain ? $r('app.color.accent_color') : $r('app.color.text_primary'))
                }
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor(this.selectedTrackerFilter === domain ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
                .border({
                  width: 1,
                  color: this.selectedTrackerFilter === domain ? $r('app.color.download_selected_border') : $r('app.color.dashboard_border')
                })
                .borderRadius(999)
                .onClick(() => {
                  this.selectedTrackerFilter = this.selectedTrackerFilter === domain ? '' : domain;
                  this.rebuildDerivedList();
                  this.clearSelectionState();
                })
              }, (domain: string) => domain)
            }
            .constraintSize({ minWidth: '100%' })
          }
          .scrollBar(BarState.Off)
          .scrollable(ScrollDirection.Horizontal)
          .width('100%')
        }
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor($r('app.color.card_background'))
    .backdropBlur(24)
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(24)
    .transition(
      TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut })
        .combine(TransitionEffect.translate({ y: -8 }))
    )
  }

  @Builder
  bulkBarSection() {
    Scroll() {
      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Row()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor($r('app.color.accent_color'))
          Text(`已选 ${this.getSelectedCount()} 项`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .borderRadius(999)

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(14)
            .fontColor([$r('app.color.text_primary')])
          Text('全选')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.toggleSelectAll();
        })

        Row({ space: 6 }) {
          SymbolGlyph(this.shouldResumeSelection() ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause_fill'))
            .fontSize(13)
            .fontColor([$r('app.color.text_primary')])
          Text(this.shouldResumeSelection() ? '继续' : '暂停')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.requestBulkAction(this.shouldResumeSelection() ? 'resume' : 'pause');
        })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(14)
            .fontColor([$r('app.color.text_primary')])
          Text('分类')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.requestBulkAction('setCategory');
        })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.flag'))
            .fontSize(14)
            .fontColor([$r('app.color.text_primary')])
          Text('标签')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.requestBulkAction('setTag');
        })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(14)
            .fontColor([$r('app.color.text_primary')])
          Text('做种')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.requestBulkAction('setShareLimits');
        })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.dot_radiowaves_left_and_right'))
            .fontSize(14)
            .fontColor([$r('app.color.accent_color')])
          Text('Tracker')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.requestBulkAction('manageTracker');
        })

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(14)
            .fontColor([$r('app.color.error_color')])
          Text('删除')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.error_color'))
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.dashboard_surface_danger'))
        .border({
          width: 1,
          color: $r('app.color.download_warn_border')
        })
        .borderRadius(999)
        .onClick(() => {
          this.requestBulkAction('delete');
        })
      }
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .constraintSize({ minWidth: '100%' })
      .alignItems(VerticalAlign.Center)
    }
    .scrollBar(BarState.Off)
    .scrollable(ScrollDirection.Horizontal)
    .width('100%')
    .backgroundColor($r('app.color.card_background'))
    .backdropBlur(20)
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(20)
    .transition(
      TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
        .combine(TransitionEffect.translate({ y: -10 }))
        .combine(TransitionEffect.scale({ x: 0.97, y: 0.97 }))
    )
  }

  @Builder
  listSection() {
    Column({ space: 12 }) {
      if (this.torrents.length === 0 && !this.isLoading) {
        this.emptyQueueSection()
      } else if (this.getVisibleTorrents().length === 0 && !this.isLoading) {
        this.emptyResultSection()
      } else if (this.isLoading && this.torrents.length === 0) {
        this.loadingQueueSection()
      } else {
        Column({ space: 12 }) {
          ForEach(this.getVisibleTorrents(), (torrent: TorrentInfo) => {
            TorrentListItem({
              torrent: torrent,
              onItemClick: (hash: string) => {
                this.openTorrent(hash);
              },
              onToggleSelect: (hash: string) => {
                this.toggleSelection(hash);
              }
            })
          }, (torrent: TorrentInfo) => this.getTorrentRenderKey(torrent))
        }
      }
    }
    .width('100%')
  }

  @Builder
  loadingQueueSection() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color($r('app.color.accent_color'))
        Text('正在同步下载队列')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      this.loadingCard()
      this.loadingCard()
    }
    .width('100%')
  }

  @Builder
  loadingCard() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Column({ space: 6 }) {
          Row()
            .width('78%')
            .height(14)
            .backgroundColor($r('app.color.dashboard_border_soft'))
            .borderRadius(999)
          Row()
            .width('56%')
            .height(12)
            .backgroundColor($r('app.color.dashboard_surface_muted'))
            .borderRadius(999)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row()
          .width(54)
          .height(24)
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
      }
      .width('100%')

      Row()
        .width('100%')
        .height(6)
        .backgroundColor($r('app.color.dashboard_progress_track'))
        .borderRadius(999)

      Row({ space: 8 }) {
        Row()
          .width(42)
          .height(22)
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
        Row()
          .width(70)
          .height(12)
          .backgroundColor($r('app.color.dashboard_surface_muted'))
          .borderRadius(999)
        Row()
          .width(64)
          .height(12)
          .backgroundColor($r('app.color.dashboard_surface_muted'))
          .borderRadius(999)
        Blank()
        Row()
          .width(48)
          .height(12)
          .backgroundColor($r('app.color.dashboard_surface_muted'))
          .borderRadius(999)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(12)
    .backgroundColor($r('app.color.glass_bg_chip'))
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(20)
  }

  @Builder
  emptyQueueSection() {
    Column({ space: 14 }) {
      Stack() {
        Row()
          .width(60)
          .height(60)
          .borderRadius(30)
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .margin({ top: 10 })

        Column({ space: 6 }) {
          Row()
            .width(76)
            .height(42)
            .backgroundColor($r('app.color.card_background'))
            .border({
              width: 1,
              color: $r('app.color.download_selected_border')
            })
            .borderRadius(16)

          Row()
            .width(18)
            .height(18)
            .borderRadius(9)
            .backgroundColor($r('app.color.accent_color'))
            .margin({ left: 56, top: -44 })
        }
      }
      .width(112)
      .height(96)

      Column({ space: 6 }) {
        Text('还没有下载任务')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('添加种子或磁力链接后，队列和批量操作会出现在这里。')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
      }
      .alignItems(HorizontalAlign.Center)

      Row({ space: 10 }) {
        Button('添加下载任务')
          .layoutWeight(1)
          .height(46)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color'))
          .borderRadius(999)
          .onClick(() => {
            AppService.pushPage('AddTorrent');
          })

        Button('查看使用说明')
          .layoutWeight(1)
          .height(46)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.dashboard_surface_soft'))
          .borderRadius(999)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ top: 26, bottom: 26, left: 18, right: 18 })
    .backgroundColor($r('app.color.glass_bg_chip'))
    .border({
      width: 1,
      color: $r('app.color.dashboard_border')
    })
    .borderRadius(22)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  emptyResultSection() {
    Column({ space: 10 }) {
      Text('没有匹配的任务')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Text('调整搜索词、标签或分类筛选后再试。')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
      Button('清空筛选')
        .height(40)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.accent_color'))
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .borderRadius(999)
        .onClick(() => {
          this.searchQuery = '';
          this.debouncedSearchQuery = '';
          this.selectedTagFilter = '';
          this.selectedCategoryFilter = '';
          this.selectedTrackerFilter = '';
          this.showFilterPanel = false;
          this.headerVisible = true;
          this.rebuildDerivedList();
          this.contentScroller.scrollEdge(Edge.Top);
        })
    }
    .width('100%')
    .padding({ top: 28, bottom: 28 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  bulkActionSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.cancelBulkAction();
      }
    }) {
      Column({ space: 14 }) {
        Column({ space: 6 }) {
          Text(`批量${this.getBulkActionLabel()} ${this.getSelectedCount()} 个任务？`)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(`系统将${this.getBulkActionLabel()}选中的下载项，并保留当前队列顺序。`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 8 }) {
          ForEach(this.getAffectedNames(), (name: string) => {
            Row() {
              Text(name)
                .layoutWeight(1)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.pendingBulkAction === 'delete' ? '移除' : this.getBulkActionLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pendingBulkAction === 'delete' ? $r('app.color.error_color') : $r('app.color.accent_color'))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }, (name: string) => name)
        }
        .width('100%')
        .padding(12)
        .backgroundColor($r('app.color.modal_input_bg'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border_soft')
        })
        .borderRadius(16)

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
              this.cancelBulkAction();
            })

          Button(this.getBulkConfirmButtonText())
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.tab_active_fg'))
            .backgroundColor(this.pendingBulkAction === 'delete' ? $r('app.color.error_color') : $r('app.color.accent_color'))
            .borderRadius(999)
            .onClick(() => {
              this.confirmBulkAction();
            })
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  categoryMgmtSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showCategoryMgmtSheet = false;
      }
    }) {
      Column({ space: 16 }) {
        Row() {
          Column({ space: 3 }) {
            Text('分类管理')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(`${this.categories.length} 个分类`)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Text('完成')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
            .onClick(() => {
              this.showCategoryMgmtSheet = false;
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 10 }) {
          TextInput({ placeholder: '输入新分类名称…', text: this.newCategoryNameInput })
            .placeholderColor($r('app.color.tab_inactive_fg'))
            .fontSize(13)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor(Color.Transparent)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.newCategoryNameInput = value;
            })
          if (this.isCreatingCategory) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color($r('app.color.accent_color'))
          } else if (this.newCategoryNameInput.trim().length > 0) {
            Text('创建')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.tab_active_fg'))
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .backgroundColor($r('app.color.accent_color'))
              .borderRadius(999)
              .onClick(() => {
                this.handleCreateCategory();
              })
          }
        }
        .width('100%')
        .height(48)
        .padding({ left: 16, right: 12 })
        .backgroundColor($r('app.color.modal_input_bg'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border')
        })
        .borderRadius(999)

        if (this.categories.length === 0) {
          Column({ space: 6 }) {
            Text('暂无分类')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Text('在上方输入名称后点击「创建」')
              .fontSize(12)
              .fontColor($r('app.color.tab_inactive_fg'))
          }
          .width('100%')
          .padding({ top: 28, bottom: 28 })
          .alignItems(HorizontalAlign.Center)
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border_soft')
          })
          .borderRadius(16)
        } else {
          Column() {
            ForEach(this.categories, (name: string, index?: number) => {
              Column() {
                if (index !== undefined && index > 0) {
                  Divider()
                    .color($r('app.color.dashboard_border_soft'))
                    .margin({ left: 14 })
                }
                Row() {
                  Row()
                    .width(8)
                    .height(8)
                    .backgroundColor($r('app.color.accent_color'))
                    .borderRadius(999)
                    .margin({ right: 12 })
                  Text(name)
                    .layoutWeight(1)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('删除')
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.error_color'))
                    .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                    .backgroundColor($r('app.color.dashboard_surface_danger'))
                    .borderRadius(999)
                    .onClick(() => {
                      this.handleDeleteCategory(name);
                    })
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 })
                .alignItems(VerticalAlign.Center)
              }
            }, (name: string) => name)
          }
          .width('100%')
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border_soft')
          })
          .borderRadius(16)
          .clip(true)
        }
      }
      .width('100%')
    }
  }

  @Builder
  setCategorySheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSettingCategory) {
          this.showSetCategorySheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Row() {
          Text('设置分类')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Blank()
          if (this.isSettingCategory) {
            LoadingProgress()
              .width(20)
              .height(20)
              .color($r('app.color.accent_color'))
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(`为 ${this.getSelectedCount()} 个任务选择分类`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        Column({ space: 8 }) {
          Row() {
            Text('清除分类（无分类）')
              .layoutWeight(1)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(14)
              .fontColor([$r('app.color.text_secondary')])
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border_soft')
          })
          .borderRadius(14)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.handleSetCategory('');
          })

          ForEach(this.categories, (name: string) => {
            Row() {
              Text(name)
                .layoutWeight(1)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(14)
                .fontColor([$r('app.color.text_secondary')])
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({
              width: 1,
              color: $r('app.color.dashboard_border_soft')
            })
            .borderRadius(14)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.handleSetCategory(name);
            })
          }, (name: string) => name)
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  tagMgmtSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showTagMgmtSheet = false;
      }
    }) {
      Column({ space: 14 }) {
        Row() {
          Text('标签管理').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('完成').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.showTagMgmtSheet = false; })
        }.width('100%')
        Row({ space: 8 }) {
          TextInput({ placeholder: '输入新标签名称…', text: this.newTagNameInput })
            .layoutWeight(1).height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
            .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
            .onChange((v: string) => { this.newTagNameInput = v; })
          Button(this.isCreatingTag ? '...' : '创建')
            .height(44).backgroundColor($r('app.color.accent_color')).fontColor($r('app.color.tab_active_fg')).borderRadius(14)
            .enabled(!this.isCreatingTag && this.newTagNameInput.trim().length > 0)
            .onClick(() => { this.handleCreateTag(); })
        }.width('100%')
        if (this.serverTags.length === 0) {
          Text('暂无服务端标签').fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 12, bottom: 12 })
        } else {
          Column({ space: 8 }) {
            ForEach(this.serverTags, (tag: string) => {
              Row() {
                Text(`#${tag}`).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  .layoutWeight(1)
                Text('删除').fontSize(12).fontColor($r('app.color.error_color'))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
                  .onClick(() => { this.handleDeleteTag(tag); })
              }.width('100%').padding(12).backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border_soft') }).borderRadius(14)
            }, (tag: string) => tag)
          }.width('100%')
        }
      }
      .width('100%')
    }
  }

  @Builder
  setTagSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSettingTag) {
          this.showSetTagSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        Row() {
          Text(`为 ${this.getSelectedCount()} 个任务设置标签`).fontSize(17).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Text('管理').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => {
              this.showSetTagSheet = false;
              this.showTagMgmtSheet = true;
            })
        }.width('100%')
        if (this.serverTags.length === 0) {
          Text('暂无可用标签，请点击右上角「管理」先创建标签').fontSize(13).fontColor($r('app.color.text_secondary'))
            .padding({ top: 12, bottom: 12 })
        } else {
          Column({ space: 8 }) {
            ForEach(this.serverTags, (tag: string) => {
              Row({ space: 8 }) {
                Text(`#${tag}`).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  .layoutWeight(1)
                Text('添加').fontSize(12).fontColor($r('app.color.accent_color'))
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                  .onClick(() => { this.handleBatchAddTag(tag); })
                Text('移除').fontSize(12).fontColor($r('app.color.error_color'))
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
                  .onClick(() => { this.handleBatchRemoveTag(tag); })
              }.width('100%').padding(12).backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border_soft') }).borderRadius(14)
            }, (tag: string) => tag)
          }.width('100%')
        }
      }
      .width('100%')
    }
  }

  private async handleBulkSetShareLimits(): Promise<void> {
    if (this.isSavingShareLimit || this.selectedHashes.length === 0) {
      return;
    }
    const parsedRatio: number = parseFloat(this.bulkShareRatioInput.trim());
    const parsedTime: number = parseInt(this.bulkShareTimeInput.trim());
    const ratioLimit: number = isNaN(parsedRatio) ? -2 : parsedRatio;
    const timeLimit: number = isNaN(parsedTime) ? -2 : parsedTime;
    this.isSavingShareLimit = true;
    const ok: boolean = await this.service.setShareLimits(this.selectedHashes, ratioLimit, timeLimit);
    this.isSavingShareLimit = false;
    this.showShareLimitSheet = false;
    if (ok) {
      this.actionMessage = `已为 ${this.selectedHashes.length} 个任务设置做种规则`;
      this.clearSelectionState();
      await this.refreshData(false);
    } else {
      this.actionMessage = '批量设置做种规则失败';
    }
  }

  @Builder
  bulkShareLimitSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingShareLimit) {
          this.showShareLimitSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Row() {
          Text(`批量设置做种规则（${this.selectedHashes.length} 项）`)
            .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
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
            .onClick(() => { this.bulkShareRatioInput = '-2'; this.bulkShareTimeInput = '-2'; })
          Text('不限做种')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.bulkShareRatioInput = '-1'; this.bulkShareTimeInput = '-1'; })
          Text('1.0 / 24h')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.bulkShareRatioInput = '1.0'; this.bulkShareTimeInput = '1440'; })
          Text('2.0 / 72h')
            .fontSize(11).fontColor($r('app.color.accent_color'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => { this.bulkShareRatioInput = '2.0'; this.bulkShareTimeInput = '4320'; })
        }.width('100%')

        Column({ space: 6 }) {
          Text('分享率上限（-2 全局，-1 不限，如 1.5）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '-2', text: this.bulkShareRatioInput })
            .type(InputType.NUMBER_DECIMAL)
            .height(44).borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => { this.bulkShareRatioInput = val; })
        }

        Column({ space: 6 }) {
          Text('做种时长上限（分钟，-2 全局，-1 不限，如 1440）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '-2', text: this.bulkShareTimeInput })
            .type(InputType.Number)
            .height(44).borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => { this.bulkShareTimeInput = val; })
        }

        Button(this.isSavingShareLimit ? '保存中...' : '应用到选中任务')
          .width('100%').height(46).fontSize(14).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color')).borderRadius(999).enabled(!this.isSavingShareLimit)
          .onClick(() => { this.handleBulkSetShareLimits(); })
      }
      .width('100%')
    }
  }

  @Builder
  batchTrackerSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingBatchTracker) {
          this.showBatchTrackerSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Row() {
          Text(`批量 Tracker 管理（${this.selectedHashes.length} 项）`)
            .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('关闭').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => {
              if (!this.isSavingBatchTracker) {
                this.showBatchTrackerSheet = false;
              }
            })
        }.width('100%')

        TpSegmentedControl({
          items: this.batchTrackerModes,
          selectedIndex: this.batchTrackerMode,
          onSelect: (idx: number) => {
            this.batchTrackerMode = idx;
          }
        })

        if (this.batchTrackerMode === 0) {
          Column({ space: 6 }) {
            Text('每行一条 Tracker 地址（支持 http / https / udp）')
              .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
            TextArea({
              placeholder: '例如：\nudp://tracker.opentrackr.org:1337/announce\nhttps://tracker.example.com/announce',
              text: this.batchTrackerUrlsInput
            })
              .height(108)
              .fontSize(13)
              .borderRadius(12)
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border') })
              .fontColor($r('app.color.text_primary'))
              .onChange((val: string) => {
                this.batchTrackerUrlsInput = val;
              })
          }
        } else if (this.batchTrackerMode === 1) {
          Column({ space: 10 }) {
            Text('支持 PT 站点域名迁移或 Passkey 批量换绑，将按子串精确替换匹配项')
              .fontSize(11).fontColor($r('app.color.text_hint')).width('100%')
            Column({ space: 6 }) {
              Text('查找内容（旧域名或旧 Passkey）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
              TextInput({ placeholder: '如 old-tracker.example.com 或旧 passkey', text: this.batchTrackerFindInput })
                .height(44).borderRadius(12)
                .backgroundColor($r('app.color.modal_input_bg'))
                .border({ width: 1, color: $r('app.color.dashboard_border') })
                .fontColor($r('app.color.text_primary'))
                .onChange((val: string) => { this.batchTrackerFindInput = val; })
            }
            Column({ space: 6 }) {
              Text('替换为（新域名或新 Passkey）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
              TextInput({ placeholder: '如 new-tracker.example.com 或新 passkey', text: this.batchTrackerReplaceInput })
                .height(44).borderRadius(12)
                .backgroundColor($r('app.color.modal_input_bg'))
                .border({ width: 1, color: $r('app.color.dashboard_border') })
                .fontColor($r('app.color.text_primary'))
                .onChange((val: string) => { this.batchTrackerReplaceInput = val; })
            }
          }
        } else {
          Column({ space: 6 }) {
            Text('移除包含以下域名或关键词的 Tracker（留空不会执行）')
              .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
            TextInput({ placeholder: '如 dead-tracker.org 或完整 announce 地址', text: this.batchTrackerRemoveInput })
              .height(44).borderRadius(12)
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border') })
              .fontColor($r('app.color.text_primary'))
              .onChange((val: string) => { this.batchTrackerRemoveInput = val; })
          }
        }

        Button(this.isSavingBatchTracker
          ? '批量处理中...'
          : (this.batchTrackerMode === 0
            ? '批量添加到选中任务'
            : (this.batchTrackerMode === 1 ? '批量替换匹配 Tracker' : '批量移除匹配 Tracker')))
          .width('100%')
          .height(46)
          .fontSize(14)
          .fontColor(Color.White)
          .backgroundColor(this.batchTrackerMode === 2 ? $r('app.color.error_color') : $r('app.color.accent_color'))
          .borderRadius(999)
          .enabled(!this.isSavingBatchTracker)
          .onClick(() => {
            this.handleBatchTrackerSubmit();
          })
      }
      .width('100%')
    }
  }

  @Builder
  manualPosterMatchSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showManualMatchSheet = false;
      }
    }) {
      Column({ space: 12 }) {
        Row() {
          Text('手动匹配影视海报')
            .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('关闭').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => {
              this.showManualMatchSheet = false;
            })
        }.width('100%')

        Row({ space: 8 }) {
          TextInput({ placeholder: '输入片名（支持中英文）跨源搜索', text: this.manualMatchQuery })
            .layoutWeight(1)
            .height(40)
            .borderRadius(12)
            .backgroundColor($r('app.color.modal_input_bg'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => {
              this.manualMatchQuery = val;
            })
            .onSubmit(() => {
              this.runManualPosterSearch();
            })

          Button(this.isSearchingManualMatch ? '搜索中' : '搜索')
            .height(40)
            .fontSize(13)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.accent_color'))
            .borderRadius(12)
            .padding({ left: 16, right: 16 })
            .enabled(!this.isSearchingManualMatch)
            .onClick(() => {
              this.runManualPosterSearch();
            })
        }.width('100%')

        if (this.isSearchingManualMatch) {
          Row({ space: 8 }) {
            LoadingProgress().width(20).height(20).color($r('app.color.accent_color'))
            Text('正在并发检索豆瓣 / Bangumi / TMDB / 欧美源…')
              .fontSize(12).fontColor($r('app.color.text_secondary'))
          }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 24, bottom: 24 })
        } else if (this.manualMatchResults.length === 0) {
          Text('未找到匹配结果，可尝试精简片名或切换中英文关键词')
            .fontSize(12).fontColor($r('app.color.text_secondary')).padding({ top: 24, bottom: 24 })
        } else {
          Scroll() {
            Column({ space: 8 }) {
              ForEach(this.manualMatchResults, (item: TmdbMetadata, idx?: number) => {
                Row({ space: 10 }) {
                  // Poster thumbnail preview (non-Douban renders direct URL; Douban downloads on select)
                  Stack({ alignContent: Alignment.Center }) {
                    if (item.source !== 'douban' && TmdbService.getInstance().buildPosterUrl(item).length > 0) {
                      Image(TmdbService.getInstance().buildPosterUrl(item))
                        .width('100%')
                        .height('100%')
                        .objectFit(ImageFit.Cover)
                        .borderRadius(8)
                    } else {
                      Column({ space: 2 }) {
                        Text(item.getSourceBadge())
                          .fontSize(9)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(Color.White)
                        Text('选后加载')
                          .fontSize(8)
                          .fontColor('#CCFFFFFF')
                      }
                      .width('100%')
                      .height('100%')
                      .justifyContent(FlexAlign.Center)
                      .alignItems(HorizontalAlign.Center)
                      .linearGradient({ angle: 145, colors: [['#0F766E', 0], ['#0EA5E9', 1]] })
                      .borderRadius(8)
                    }
                  }
                  .width(40)
                  .height(56)
                  .borderRadius(8)
                  .clip(true)
                  .backgroundColor($r('app.color.dashboard_surface_soft'))

                  Column({ space: 3 }) {
                    Row({ space: 6 }) {
                      Text(item.getSourceBadge())
                        .fontSize(10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.accent_color'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor($r('app.color.dashboard_surface_info'))
                        .borderRadius(6)

                      Text(item.title)
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                    }.width('100%')

                    Text(`${item.releaseYear.length > 0 ? item.releaseYear : '未知年份'}${item.voteAverage > 0 ? ' · ★ ' + item.voteAverage.toFixed(1) : ''}${item.originalTitle.length > 0 && item.originalTitle !== item.title ? ' · ' + item.originalTitle : ''}`)
                      .fontSize(11)
                      .fontColor($r('app.color.text_secondary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Text('选用')
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Color.White)
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                    .backgroundColor($r('app.color.accent_color'))
                    .borderRadius(999)
                }
                .width('100%')
                .padding(10)
                .backgroundColor($r('app.color.modal_input_bg'))
                .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                .borderRadius(12)
                .onClick(() => {
                  this.handleSelectManualPoster(item);
                })
              }, (item: TmdbMetadata, idx?: number) => `${item.source}_${item.tmdbId}_${idx ?? 0}`)
            }.width('100%')
          }
          .constraintSize({ maxHeight: 300 }).scrollBar(BarState.Off)
        }
      }
      .width('100%')
    }
  }
}
