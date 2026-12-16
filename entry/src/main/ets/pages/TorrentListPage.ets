import { iconTint } from '../components/PageHeading';
import { QbittorrentService } from '../service/QbittorrentService';
import { TorrentInfo } from '../model/TorrentInfo';
import { TorrentListItem } from '../components/TorrentListItem';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';

@Component
export struct TorrentListPage {
  private service: QbittorrentService = AppService.getService();
  private contentScroller: Scroller = new Scroller();
  @StorageProp('darkMode') darkMode: boolean = false;
  @StorageLink('rootTabBarReserveHeight') rootTabBarReserveHeight: number = 0;
  @StorageLink('currentTabIndex') @Watch('onPollingContextChanged') currentTabIndex: number = 0;
  @StorageLink('isAppForeground') @Watch('onPollingContextChanged') isAppForeground: boolean = true;
  @StorageLink('pollingInterval') @Watch('onPollingContextChanged') pollingInterval: number = AppConstants.DEFAULT_POLLING_INTERVAL;
  @StorageLink('downloadTabScrollToTopToken') @Watch('onScrollToTopRequested') downloadTabScrollToTopToken: number = 0;
  @StorageLink('torrentListRefreshToken') @Watch('onRefreshRequested') torrentListRefreshToken: number = 0;
  private readonly filterTabs: string[] = ['全部', '下载中', '已暂停', '已完成'];
  private readonly sortLabels: string[] = ['按速率', '最近添加', '剩余时间', '按大小'];
  private readonly sortValues: string[] = ['dlspeed', 'added_on', 'eta', 'size'];

  @State torrents: TorrentInfo[] = [];
  @State selectedTab: number = 0;
  @State currentSort: string = 'dlspeed';
  @State searchQuery: string = '';
  @State selectedTagFilter: string = '';
  @State selectedCategoryFilter: string = '';
  @State isLoading: boolean = false;
  @State isRefreshing: boolean = false;
  @State isPullRefreshing: boolean = false;
  @State showFilterPanel: boolean = false;
  @State selectionMode: boolean = false;
  @State selectedHashes: string[] = [];
  @State @Watch('onAnySheetChanged') showBulkActionSheet: boolean = false;
  @State pendingBulkAction: string = '';
  @State actionMessage: string = '';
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
  private readonly hideHeaderThreshold: number = 28;
  private readonly showHeaderThreshold: number = 6;
  private hasQueuedRefresh: boolean = false;
  private queuedRefreshFromPull: boolean = false;
  private pollingTimer: number = -1;

  aboutToAppear(): void {
    this.refreshData(false);
    this.refreshCategories();
    this.refreshTags();
    this.startAutoRefresh();
  }

  aboutToDisappear(): void {
    this.stopAutoRefresh();
    AppStorage.setOrCreate('showRootTabBar', true);
  }

  private onAnySheetChanged(): void {
    const anyOpen: boolean = this.showBulkActionSheet || this.showCategoryMgmtSheet ||
      this.showSetCategorySheet || this.showTagMgmtSheet || this.showSetTagSheet || this.showShareLimitSheet;
    AppStorage.setOrCreate('showRootTabBar', !anyOpen);
  }

  private onScrollToTopRequested(): void {
    this.headerVisible = true;
    this.contentScroller.scrollEdge(Edge.Top);
  }

  private onRefreshRequested(): void {
    this.refreshData(false);
  }

  private updateHeaderVisibility(): void {
    const offsetY: number = this.contentScroller.currentOffset().yOffset;
    if (this.headerVisible && offsetY > this.hideHeaderThreshold) {
      this.headerVisible = false;
      return;
    }
    if (!this.headerVisible && offsetY < this.showHeaderThreshold) {
      this.headerVisible = true;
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
      const interval: number = this.pollingInterval >= 1000 ? this.pollingInterval : AppConstants.DEFAULT_POLLING_INTERVAL;
      this.pollingTimer = setInterval(() => {
        this.refreshData(false);
      }, interval);
    }
  }

  private stopAutoRefresh(): void {
    if (this.pollingTimer !== -1) {
      clearInterval(this.pollingTimer);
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
      this.trimSelection();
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
    this.clearSelectionState();
    this.onScrollToTopRequested();
  }

  private changeSort(index: number): void {
    this.currentSort = this.sortValues[index];
    this.onScrollToTopRequested();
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
    let i: number = 0;
    while (i < this.torrents.length) {
      if (this.torrents[i].hash === hash) {
        return this.torrents[i];
      }
      i += 1;
    }
    return null;
  }

  private matchesTab(torrent: TorrentInfo, index: number): boolean {
    if (index === 1) {
      return torrent.isDownloading();
    }
    if (index === 2) {
      return torrent.isPaused();
    }
    if (index === 3) {
      return torrent.isCompleted();
    }
    return true;
  }

  private tabCount(index: number): number {
    return this.torrents.filter((torrent: TorrentInfo) => this.matchesTab(torrent, index)).length;
  }

  private getVisibleTorrents(): TorrentInfo[] {
    const visible: TorrentInfo[] = [];
    const keyword: string = this.searchQuery.trim().toLowerCase();

    let i: number = 0;
    while (i < this.torrents.length) {
      const torrent: TorrentInfo = this.torrents[i];

      if (!this.matchesTab(torrent, this.selectedTab) || (keyword.length > 0 && !this.matchesKeyword(torrent, keyword))) {
        i += 1;
        continue;
      }
      if (this.selectedTagFilter.length > 0 && !this.matchesTag(torrent, this.selectedTagFilter)) {
        i += 1;
        continue;
      }
      if (this.selectedCategoryFilter.length > 0 && torrent.category !== this.selectedCategoryFilter) {
        i += 1;
        continue;
      }

      visible.push(torrent);
      i += 1;
    }
    visible.sort((a: TorrentInfo, b: TorrentInfo) => this.compareVisibleTorrents(a, b));
    return visible;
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

  private matchesKeyword(torrent: TorrentInfo, keyword: string): boolean {
    const name: string = torrent.name.toLowerCase();
    const tags: string = torrent.tags.toLowerCase();
    const category: string = torrent.category.toLowerCase();
    return name.includes(keyword) || tags.includes(keyword) || category.includes(keyword);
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
    this.pendingBulkAction = action;
    this.showBulkActionSheet = true;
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
    return this.showFilterPanel || this.currentSort !== this.sortValues[0] || this.selectedTagFilter.length > 0 || this.selectedCategoryFilter.length > 0;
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
    // ForEach retains the object captured by a row until its key changes.
    return `${torrent.hash}:${torrent.state}:${torrent.name}:${torrent.progress}:${torrent.dlspeed}:${torrent.upspeed}:${torrent.eta}:${torrent.size}`;
  }

  private openTorrent(hash: string): void {
    AppService.pushPage('TorrentDetail', hash);
  }

  build() {
    Stack() {
      Column({ space: 0 }) {
        Column() {
          Column({ space: 12 }) {
            this.headerSection()

            if (this.actionMessage.length > 0) {
              this.actionBanner()
            }

            this.toolbarSection()
            this.segmentSection()

            if (this.showFilterPanel && this.torrents.length > 0) {
              this.filterPanelSection()
            }

            if (this.selectionMode && this.torrents.length > 0) {
              this.bulkBarSection()
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 56, bottom: 12 })
        }
        .width('100%')
        .visibility(this.headerVisible ? Visibility.Visible : Visibility.None)
        .opacity(this.headerVisible ? 1 : 0)
        .clip(true)
        .animation({
          duration: 220,
          curve: Curve.Friction
        })

        Refresh({ refreshing: $$this.isPullRefreshing }) {
          Scroll(this.contentScroller) {
            Column({ space: 12 }) {
              this.listSection()

              Blank()
                .height(this.rootTabBarReserveHeight)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 0, bottom: 0 })
          }
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Top)
          .onDidScroll((_xOffset: number, _yOffset: number) => {
            this.updateHeaderVisibility();
          })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(Color.Transparent)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(Color.Transparent)
        .onRefreshing(() => {
          this.refreshData(true);
        })
      }
      .width('100%')
      .height('100%')
      .blur(this.showBulkActionSheet || this.showCategoryMgmtSheet || this.showSetCategorySheet ||
        this.showTagMgmtSheet || this.showSetTagSheet ? 16 : 0)
      .animation({ duration: 220, curve: Curve.EaseOut })

      Column() {
        Blank()
        if (!this.headerVisible && this.torrents.length > 0 &&
            !this.showBulkActionSheet && !this.showCategoryMgmtSheet && !this.showSetCategorySheet) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.chevron_up'))
              .fontSize(18)
              .fontColor([$r('app.color.tab_active_fg')])
          }
          .width(44)
          .height(44)
          .backgroundColor($r('app.color.accent_color'))
          .borderRadius(999)
          .shadow({ radius: 20, color: '#2563EB40', offsetX: 0, offsetY: 6 })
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
  headerSection() {
    Row({ space: 8 }) {
      Text('下载管理').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: 5 }) {
        Image($r('app.media.tp_filter')).width(14).height(14).supportSvg2(true).colorFilter(iconTint(this.darkMode))
        Text('筛选').fontSize(12)
          .fontColor(this.isFilterActive() ? $r('app.color.accent_color') : $r('app.color.text_primary'))
      }
      .padding({ left: 12, right: 12 }).height(30).backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .onClick(() => { this.toggleFilterPanel(); })
      Row({ space: 5 }) {
        Image(this.torrents.length === 0 ? $r('app.media.tp_plus') : $r('app.media.tp_multi'))
          .width(14).height(14).supportSvg2(true).colorFilter(iconTint(this.darkMode))
        Text(this.torrents.length === 0 ? '添加' : (this.selectionMode ? '取消' : '多选'))
          .fontSize(12).fontColor($r('app.color.text_primary'))
      }
      .padding({ left: 12, right: 12 }).height(30).backgroundColor($r('app.color.card_background')).borderRadius(20)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .onClick(() => { this.toggleSelectionMode(); })
    }
    .height(37)
  }

  @Builder
  segmentSection() {
    Row({ space: 8 }) {
      ForEach(this.filterTabs, (tab: string, index: number) => {
        Text(`${tab} ${this.tabCount(index)}`).minFontSize(10).maxFontSize(12)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(this.selectedTab === index ? Color.White : $r('app.color.text_secondary'))
          .fontWeight(this.selectedTab === index ? FontWeight.Bold : FontWeight.Medium)
          .layoutWeight(1).textAlign(TextAlign.Center).height(32).borderRadius(99)
          .backgroundColor(this.selectedTab === index ? $r('app.color.accent_color') : $r('app.color.card_background'))
          .border({ width: this.selectedTab === index ? 0 : 1, color: $r('app.color.dashboard_border') })
          .onClick(() => { this.changeFilter(index); })
      }, (tab: string) => tab)
    }
  }

  @Builder
  toolbarSection() {
    Row({ space: 8 }) {
      Image($r('app.media.tp_search')).width(16).height(16)
      TextInput({ placeholder: '搜索任务、标签或分类', text: this.searchQuery })
        .layoutWeight(1).height(38).padding(0).fontSize(13).fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_hint')).backgroundColor(Color.Transparent)
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .onChange((value: string) => {
          this.searchQuery = value;
          this.clearSelectionState();
          this.onScrollToTopRequested();
        })
    }
    .height(40).padding({ left: 14, right: 12 }).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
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

        Text(`结果 ${this.getVisibleTorrents().length} 项`)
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
  }

  @Builder
  bulkBarSection() {
    Scroll() {
      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Circle()
            .width(8)
            .height(8)
            .fill($r('app.color.accent_color'))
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
              selectionMode: this.selectionMode,
              isSelected: this.isSelected(torrent.hash),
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
        Circle()
          .width(60)
          .height(60)
          .fill($r('app.color.dashboard_surface_info'))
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

          Circle()
            .width(18)
            .height(18)
            .fill($r('app.color.accent_color'))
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
          this.selectedTagFilter = '';
          this.selectedCategoryFilter = '';
          this.showFilterPanel = false;
          this.headerVisible = true;
          this.contentScroller.scrollEdge(Edge.Top);
        })
    }
    .width('100%')
    .padding({ top: 28, bottom: 28 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  bulkActionSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.download_overlay'))
        .onClick(() => {
          this.cancelBulkAction();
        })

      Column({ space: 14 }) {
        Row()
          .width(46)
          .height(5)
          .backgroundColor($r('app.color.download_sheet_handle'))
          .borderRadius(999)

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
                .fontColor($r('app.color.accent_color'))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }, (name: string) => name)
        }
        .width('100%')
        .padding(12)
        .backgroundColor($r('app.color.download_sheet_surface'))
        .border({
          width: 1,
          color: $r('app.color.dashboard_border_soft')
        })
        .borderRadius(18)

        Row({ space: 10 }) {
          Button('取消')
            .layoutWeight(1)
            .height(46)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.dashboard_surface_soft'))
            .borderRadius(999)
            .onClick(() => {
              this.cancelBulkAction();
            })

          Button(this.getBulkConfirmButtonText())
            .layoutWeight(1)
            .height(46)
            .fontSize(13)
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
      .padding({ left: 20, right: 20, top: 16, bottom: 40 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  categoryMgmtSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.download_overlay'))
        .onClick(() => {
          this.showCategoryMgmtSheet = false;
        })

      Column({ space: 18 }) {
        Row()
          .width(46)
          .height(5)
          .backgroundColor($r('app.color.download_sheet_handle'))
          .borderRadius(999)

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
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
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
        .height(50)
        .padding({ left: 16, right: 12 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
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
          .padding({ top: 30, bottom: 30 })
          .alignItems(HorizontalAlign.Center)
          .backgroundColor($r('app.color.dashboard_surface_soft'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border')
          })
          .borderRadius(18)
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
          .backgroundColor($r('app.color.download_sheet_surface'))
          .border({
            width: 1,
            color: $r('app.color.dashboard_border_soft')
          })
          .borderRadius(18)
          .clip(true)
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 14, bottom: 40 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  setCategorySheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.download_overlay'))
        .onClick(() => {
          if (!this.isSettingCategory) {
            this.showSetCategorySheet = false;
          }
        })

      Column({ space: 14 }) {
        Row()
          .width(46)
          .height(5)
          .backgroundColor($r('app.color.download_sheet_handle'))
          .borderRadius(999)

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
          .padding({ left: 12, right: 12, top: 12, bottom: 12 })
          .backgroundColor($r('app.color.download_sheet_surface'))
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
            .padding({ left: 12, right: 12, top: 12, bottom: 12 })
            .backgroundColor($r('app.color.download_sheet_surface'))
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
      .padding({ left: 20, right: 20, top: 16, bottom: 40 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  tagMgmtSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor($r('app.color.download_overlay'))
        .onClick(() => { this.showTagMgmtSheet = false; })
      Column({ space: 14 }) {
        Row() {
          Text('标签管理').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('完成').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
            .onClick(() => { this.showTagMgmtSheet = false; })
        }.width('100%')
        Row({ space: 8 }) {
          TextInput({ placeholder: '输入新标签名称…', text: this.newTagNameInput })
            .layoutWeight(1).height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
            .onChange((v: string) => { this.newTagNameInput = v; })
          Button(this.isCreatingTag ? '...' : '创建')
            .height(44).backgroundColor($r('app.color.accent_color')).fontColor('#FFFFFF').borderRadius(12)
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
              }.width('100%').padding(12).backgroundColor($r('app.color.download_sheet_surface')).borderRadius(12)
            }, (tag: string) => tag)
          }.width('100%')
        }
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 40 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
    }
    .width('100%').height('100%')
  }

  @Builder
  setTagSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor($r('app.color.download_overlay'))
        .onClick(() => { if (!this.isSettingTag) { this.showSetTagSheet = false; } })
      Column({ space: 12 }) {
        Row() {
          Text(`为 ${this.getSelectedCount()} 个任务设置标签`).fontSize(17).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Text('管理').fontSize(13).fontColor($r('app.color.accent_color')).onClick(() => {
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
              }.width('100%').padding(12).backgroundColor($r('app.color.download_sheet_surface')).borderRadius(12)
            }, (tag: string) => tag)
          }.width('100%')
        }
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 40 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
    }
    .width('100%').height('100%')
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
    Stack({ alignContent: Alignment.Bottom }) {
      Row()
        .width('100%').height('100%')
        .backgroundColor($r('app.color.download_overlay'))
        .onClick(() => {
          if (!this.isSavingShareLimit) {
            this.showShareLimitSheet = false;
          }
        })

      Column({ space: 14 }) {
        Row() {
          Text(`批量设置做种规则（${this.selectedHashes.length} 项）`)
            .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('关闭').fontSize(13).fontColor($r('app.color.text_secondary')).onClick(() => {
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
            .backgroundColor($r('app.color.login_input_background'))
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => { this.bulkShareRatioInput = val; })
        }

        Column({ space: 6 }) {
          Text('做种时长上限（分钟，-2 全局，-1 不限，如 1440）').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ placeholder: '-2', text: this.bulkShareTimeInput })
            .type(InputType.Number)
            .height(44).borderRadius(12)
            .backgroundColor($r('app.color.login_input_background'))
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => { this.bulkShareTimeInput = val; })
        }

        Button(this.isSavingShareLimit ? '保存中...' : '应用到选中任务')
          .width('100%').height(46).fontSize(14).fontColor($r('app.color.dashboard_primary_action_fg'))
          .backgroundColor($r('app.color.dashboard_primary_action_bg')).borderRadius(14).enabled(!this.isSavingShareLimit)
          .onClick(() => { this.handleBulkSetShareLimits(); })
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 40 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
    }
    .width('100%').height('100%')
  }
}
