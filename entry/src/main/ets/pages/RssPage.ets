import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { QbittorrentService } from '../service/QbittorrentService';
import { RssFeed, RssArticle, ParsedRssTitle } from '../model/RssFeed';
import { RssRule } from '../model/RssRule';
import { TorrentInfo } from '../model/TorrentInfo';
import { ServerPreferences } from '../model/ServerPreferences';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppService } from './Index';
import { FloatingBottomSheet, CenterAlertDialog } from '../components/ModalContainer';

@Component
export struct RssPage {
  private service: QbittorrentService = AppService.getService();
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @State activeTab: number = 0; // 0 = 订阅源, 1 = 自动下载规则
  @State feeds: RssFeed[] = [];
  @State rules: RssRule[] = [];
  @State categories: string[] = [];
  @State selectedFeedIndex: number = 0;
  @State isLoading: boolean = false;
  @State isRefreshing: boolean = false;
  @State actionMessage: string = '';
  @State pushedArticleKeys: string[] = [];
  @State serverTorrents: TorrentInfo[] = [];
  @State pushingKeys: string[] = [];
  @State articleSearchQuery: string = '';
  @State onlyUnpushedFilter: boolean = false;
  @State expandedArticleKey: string = '';
  @State showBackToTop: boolean = false;
  @State multiSelectMode: boolean = false;
  @State selectedArticleKeys: string[] = [];
  @State isBatchPushing: boolean = false;

  // Entrance & motion states
  @State headerOpacity: number = 0;
  @State headerOffsetY: number = 14;
  @State tabOpacity: number = 0;
  @State tabOffsetY: number = 18;
  @State contentOpacity: number = 0;
  @State contentOffsetY: number = 22;
  @State orbPulse: boolean = false;
  @State tabBarWidth: number = 0;
  @State addBtnIconTick: number = 0;
  @State refreshIconTick: number = 0;
  @State gearIconTick: number = 0;
  @State backTopIconTick: number = 0;

  // Add Feed Sheet
  @State showAddFeedSheet: boolean = false;
  @State feedUrlInput: string = '';
  @State feedNameInput: string = '';
  @State isSubmitting: boolean = false;

  // Rule Editor Sheet
  @State showRuleEditorSheet: boolean = false;
  @State editingRuleOriginalName: string = '';
  @State ruleNameInput: string = '';
  @State ruleEnabled: boolean = true;
  @State ruleMustContain: string = '';
  @State ruleMustNotContain: string = '';
  @State ruleUseRegex: boolean = false;
  @State ruleEpisodeFilter: string = '';
  @State ruleSmartFilter: boolean = true;
  @State ruleCategory: string = '';
  @State ruleSavePath: string = '';
  @State ruleAddPaused: boolean = false;
  @State ruleAffectedFeeds: string[] = [];

  // Matching Articles Preview Sheet
  @State previewRuleName: string = '';
  @State previewArticles: string[] = [];
  @State isLoadingPreview: boolean = false;

  // Delete Confirm Dialog
  @State pendingDeleteFeed: RssFeed | null = null;
  @State pendingDeleteRule: RssRule | null = null;

  // Server RSS Engine Preferences Sheet
  @State serverPrefs: ServerPreferences | null = null;
  @State showRssEngineSheet: boolean = false;
  @State prefRssProcessing: boolean = false;
  @State prefRssAutoDownload: boolean = false;
  @State prefRssRefreshMin: number = 30;
  @State isSavingEnginePrefs: boolean = false;

  private toastTimer: number = -1;
  private pendingTimers: number[] = [];
  private feedListScroller: ListScroller = new ListScroller();
  private ruleListScroller: ListScroller = new ListScroller();
  private pathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.startEntranceAnimations();
    this.loadAll();
  }

  aboutToDisappear(): void {
    if (this.toastTimer !== -1) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
    for (const id of this.pendingTimers) {
      clearTimeout(id);
    }
    this.pendingTimers = [];
  }

  private scheduleTimer(fn: () => void, delayMs: number): void {
    const id: number = setTimeout(() => {
      this.pendingTimers = this.pendingTimers.filter((t: number) => t !== id);
      fn();
    }, delayMs);
    this.pendingTimers.push(id);
  }

  private startEntranceAnimations(): void {
    const uiContext = this.getUIContext();
    uiContext.animateTo({ curve: curves.springMotion(0.38, 0.84) }, () => {
      this.headerOpacity = 1;
      this.headerOffsetY = 0;
    });
    uiContext.animateTo({ curve: curves.springMotion(0.42, 0.84), delay: 60 }, () => {
      this.tabOpacity = 1;
      this.tabOffsetY = 0;
    });
    uiContext.animateTo({ curve: curves.springMotion(0.46, 0.86), delay: 120 }, () => {
      this.contentOpacity = 1;
      this.contentOffsetY = 0;
    });
    uiContext.animateTo({ duration: 4600, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate }, () => {
      this.orbPulse = true;
    });
  }

  private triggerHaptic(effectId: string = 'haptic.effect.click'): void {
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: effectId, count: 1 },
        { id: 0, usage: 'touch' }
      ).catch((_e: BusinessError) => {});
    } catch (_err) {
      // Ignore haptic failure on unsupported devices
    }
  }

  private showToast(msg: string): void {
    if (this.toastTimer !== -1) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
    this.actionMessage = msg;
    this.toastTimer = setTimeout(() => {
      this.actionMessage = '';
      this.toastTimer = -1;
    }, 2600);
  }

  private hasAnyModalOpen(): boolean {
    return this.showAddFeedSheet || this.showRuleEditorSheet || this.previewRuleName.length > 0 ||
      this.pendingDeleteFeed !== null || this.pendingDeleteRule !== null || this.showRssEngineSheet;
  }

  private openRssEngineSheet(): void {
    this.triggerHaptic();
    if (this.serverPrefs !== null) {
      this.prefRssProcessing = this.serverPrefs.rss_processing_enabled;
      this.prefRssAutoDownload = this.serverPrefs.rss_auto_downloading_enabled;
      this.prefRssRefreshMin = this.serverPrefs.rss_refresh_interval;
    }
    this.showRssEngineSheet = true;
  }

  private async handleSaveRssEnginePrefs(): Promise<void> {
    if (this.isSavingEnginePrefs) {
      return;
    }
    this.triggerHaptic();
    this.isSavingEnginePrefs = true;
    const patch: Record<string, Object> = {
      'rss_processing_enabled': this.prefRssProcessing,
      'rss_auto_downloading_enabled': this.prefRssAutoDownload,
      'rss_refresh_interval': this.prefRssRefreshMin
    };
    const ok: boolean = await this.service.updateServerPreferences(patch);
    this.isSavingEnginePrefs = false;
    if (ok) {
      this.showRssEngineSheet = false;
      this.serverPrefs = await this.service.fetchServerPreferences();
      this.showToast('服务端 RSS 引擎设置已保存');
      await this.loadFeedsQuietly();
    } else {
      this.showToast('保存服务端 RSS 设置失败');
    }
  }

  private async loadAll(): Promise<void> {
    this.isLoading = true;
    const savedKeys: string[] = await PreferencesStore.getInstance().loadPushedDownloadKeys();
    this.pushedArticleKeys = savedKeys;
    const feedsResult: RssFeed[] = await this.service.fetchRssFeeds(true);
    const rulesResult: RssRule[] = await this.service.fetchRssRules();
    const catsResult: string[] = await this.service.fetchCategories();
    const torrentsResult: TorrentInfo[] = await this.service.fetchTorrentList();
    const prefsResult: ServerPreferences | null = await this.service.fetchServerPreferences();
    this.feeds = feedsResult;
    this.rules = rulesResult;
    this.categories = catsResult;
    this.serverTorrents = torrentsResult;
    this.serverPrefs = prefsResult;
    if (this.selectedFeedIndex >= this.feeds.length) {
      this.selectedFeedIndex = 0;
    }
    this.isLoading = false;
  }

  private async handlePullRefresh(): Promise<void> {
    this.isRefreshing = true;
    if (this.activeTab === 0) {
      this.feeds = await this.service.fetchRssFeeds(true);
      this.serverTorrents = await this.service.fetchTorrentList();
      if (this.selectedFeedIndex >= this.feeds.length) {
        this.selectedFeedIndex = 0;
      }
    } else {
      this.rules = await this.service.fetchRssRules();
    }
    this.isRefreshing = false;
  }

  private async loadFeeds(): Promise<void> {
    this.isLoading = true;
    this.feeds = await this.service.fetchRssFeeds(true);
    if (this.selectedFeedIndex >= this.feeds.length) {
      this.selectedFeedIndex = 0;
    }
    this.isLoading = false;
  }

  private async loadRules(): Promise<void> {
    this.isLoading = true;
    this.rules = await this.service.fetchRssRules();
    this.isLoading = false;
  }

  private async handleAddFeed(): Promise<void> {
    const url: string = this.feedUrlInput.trim();
    if (url.length === 0 || this.isSubmitting) {
      return;
    }
    this.triggerHaptic();
    this.isSubmitting = true;
    const customName: string = this.feedNameInput.trim();
    const ok: boolean = await this.service.addRssFeed(url, customName);
    this.isSubmitting = false;
    this.showAddFeedSheet = false;
    if (ok) {
      this.feedUrlInput = '';
      this.feedNameInput = '';
      this.showToast('RSS 订阅已添加，正在同步条目…');
      await this.loadFeeds();
      // Auto-select the newly added feed
      for (let i: number = 0; i < this.feeds.length; i++) {
        if (this.feeds[i].url === url || (customName.length > 0 && this.feeds[i].name === customName)) {
          this.selectedFeedIndex = i;
          break;
        }
      }
      // qBittorrent fetches RSS XML asynchronously; re-fetch once after 1.8s so articles appear immediately
      this.scheduleTimer(() => {
        this.loadFeedsQuietly();
      }, 1800);
    } else {
      this.showToast('添加订阅失败，请检查 URL');
    }
  }

  private async pasteFeedUrlFromClipboard(): Promise<void> {
    this.triggerHaptic('haptic.effect.soft');
    try {
      const sysPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      const data: pasteboard.PasteData = await sysPasteboard.getData();
      const text: string = data.getPrimaryText().trim();
      if (text.length > 0) {
        this.feedUrlInput = text;
        this.showToast('已安全粘贴剪贴板链接');
      } else {
        this.showToast('剪贴板为空');
      }
    } catch (_err) {
      this.showToast('读取剪贴板失败');
    }
  }

  private async scanFeedUrlQrCode(): Promise<void> {
    this.triggerHaptic('haptic.effect.soft');
    try {
      const options: scanBarcode.ScanOptions = {
        scanTypes: [scanCore.ScanType.ALL],
        enableMultiMode: false,
        enableAlbum: true
      };
      const hostCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(hostCtx, options);
      const scanned: string = (result.originalValue || '').trim();
      if (scanned.length > 0) {
        this.feedUrlInput = scanned;
        this.showToast('已扫码填入 RSS 链接');
      }
    } catch (_err) {
      // User cancelled or scanner unavailable
    }
  }

  private async loadFeedsQuietly(): Promise<void> {
    const updated: RssFeed[] = await this.service.fetchRssFeeds(true);
    const updatedTorrents: TorrentInfo[] = await this.service.fetchTorrentList();
    this.feeds = updated;
    this.serverTorrents = updatedTorrents;
    if (this.selectedFeedIndex >= this.feeds.length) {
      this.selectedFeedIndex = 0;
    }
  }

  private async handleRefreshFeed(feed: RssFeed): Promise<void> {
    this.triggerHaptic();
    this.refreshIconTick += 1;
    const ok: boolean = await this.service.refreshRssItem(feed.path);
    this.showToast(ok ? '已请求刷新，正在同步…' : '刷新失败');
    if (ok) {
      await this.loadFeedsQuietly();
      this.scheduleTimer(() => {
        this.loadFeedsQuietly();
      }, 1600);
    }
  }

  private async confirmDeleteFeed(): Promise<void> {
    const feed: RssFeed | null = this.pendingDeleteFeed;
    this.pendingDeleteFeed = null;
    if (feed === null) {
      return;
    }
    this.triggerHaptic();
    const ok: boolean = await this.service.removeRssItem(feed.path);
    this.showToast(ok ? `已删除订阅源「${feed.name}」` : '删除订阅源失败');
    if (ok) {
      await this.loadFeeds();
    }
  }

  private getArticleKey(article: RssArticle): string {
    return `${article.id}_${article.title}`;
  }

  private extractHexHash(url: string): string {
    if (url.length === 0) {
      return '';
    }
    const btihMatch: RegExpMatchArray | null = url.match(/btih:([a-fA-F0-9]{40})/i);
    if (btihMatch !== null && btihMatch.length > 1) {
      return btihMatch[1].toLowerCase();
    }
    const hexMatch: RegExpMatchArray | null = url.match(/\b([a-fA-F0-9]{40})\b/);
    if (hexMatch !== null && hexMatch.length > 1) {
      return hexMatch[1].toLowerCase();
    }
    return '';
  }

  private getArticleDownloadStatus(article: RssArticle): string {
    const targetUrl: string = article.torrentURL.length > 0 ? article.torrentURL : article.link;
    const extractedHash: string = this.extractHexHash(targetUrl);
    const normalizedTitle: string = article.title.trim().toLowerCase();

    for (const torrent of this.serverTorrents) {
      if (extractedHash.length > 0 && torrent.hash.toLowerCase() === extractedHash) {
        return torrent.isCompleted() ? 'completed' : 'downloading';
      }
      if (normalizedTitle.length > 0 && torrent.name.trim().toLowerCase() === normalizedTitle) {
        return torrent.isCompleted() ? 'completed' : 'downloading';
      }
    }

    const key: string = this.getArticleKey(article);
    if (this.pushedArticleKeys.includes(key) ||
      (extractedHash.length > 0 && this.pushedArticleKeys.includes(extractedHash)) ||
      (targetUrl.length > 0 && this.pushedArticleKeys.includes(targetUrl))) {
      return 'pushed';
    }
    return 'none';
  }

  private getArticleActionLabel(status: string): string {
    if (status === 'completed') {
      return '已完成';
    }
    if (status === 'downloading') {
      return '下载中';
    }
    if (status === 'pushed') {
      return '已推送';
    }
    return '推送下载';
  }

  private async handleDownloadArticle(article: RssArticle): Promise<void> {
    if (this.getArticleDownloadStatus(article) !== 'none') {
      return;
    }
    const key: string = this.getArticleKey(article);
    if (this.pushingKeys.includes(key)) {
      return;
    }
    const target: string = article.torrentURL.length > 0 ? article.torrentURL : article.link;
    if (target.length === 0) {
      this.showToast('该条目缺少可用下载链接');
      return;
    }
    this.triggerHaptic();
    const pushingNext: string[] = this.pushingKeys.slice();
    pushingNext.push(key);
    this.pushingKeys = pushingNext;

    const ok: boolean = await this.service.addTorrent(target);
    this.pushingKeys = this.pushingKeys.filter((k: string) => k !== key);

    if (ok) {
      const next: string[] = this.pushedArticleKeys.slice();
      if (!next.includes(key)) {
        next.push(key);
      }
      const extractedHash: string = this.extractHexHash(target);
      if (extractedHash.length > 0 && !next.includes(extractedHash)) {
        next.push(extractedHash);
      }
      this.pushedArticleKeys = next;
      await PreferencesStore.getInstance().savePushedDownloadKeys(next);
      this.showToast(`已推送下载：${article.title}`);
    } else {
      this.showToast('推送下载失败');
    }
  }

  private openNewRuleSheet(): void {
    this.editingRuleOriginalName = '';
    this.ruleNameInput = '';
    this.ruleEnabled = true;
    this.ruleMustContain = '';
    this.ruleMustNotContain = '';
    this.ruleUseRegex = false;
    this.ruleEpisodeFilter = '';
    this.ruleSmartFilter = true;
    this.ruleCategory = '';
    this.ruleSavePath = '';
    this.ruleAddPaused = false;
    const allFeedUrls: string[] = [];
    for (const f of this.feeds) {
      if (f.url.length > 0) {
        allFeedUrls.push(f.url);
      }
    }
    this.ruleAffectedFeeds = allFeedUrls;
    this.showRuleEditorSheet = true;
  }

  private openEditRuleSheet(rule: RssRule): void {
    this.triggerHaptic();
    this.editingRuleOriginalName = rule.name;
    this.ruleNameInput = rule.name;
    this.ruleEnabled = rule.enabled;
    this.ruleMustContain = rule.mustContain;
    this.ruleMustNotContain = rule.mustNotContain;
    this.ruleUseRegex = rule.useRegex;
    this.ruleEpisodeFilter = rule.episodeFilter;
    this.ruleSmartFilter = rule.smartFilter;
    this.ruleCategory = rule.assignedCategory;
    this.ruleSavePath = rule.savePath;
    this.ruleAddPaused = rule.addPaused;
    this.ruleAffectedFeeds = rule.affectedFeeds.slice();
    this.showRuleEditorSheet = true;
  }

  private toggleRuleFeedSelection(feedUrl: string): void {
    if (feedUrl.length === 0) {
      return;
    }
    const next: string[] = [];
    let found: boolean = false;
    for (const u of this.ruleAffectedFeeds) {
      if (u === feedUrl) {
        found = true;
      } else {
        next.push(u);
      }
    }
    if (!found) {
      next.push(feedUrl);
    }
    this.ruleAffectedFeeds = next;
  }

  private async handleSaveRule(): Promise<void> {
    const name: string = this.ruleNameInput.trim();
    if (name.length === 0 || this.isSubmitting) {
      this.showToast('请输入规则名称');
      return;
    }
    this.triggerHaptic();
    const rule: RssRule = new RssRule();
    rule.name = name;
    rule.enabled = this.ruleEnabled;
    rule.mustContain = this.ruleMustContain.trim();
    rule.mustNotContain = this.ruleMustNotContain.trim();
    rule.useRegex = this.ruleUseRegex;
    rule.episodeFilter = this.ruleEpisodeFilter.trim();
    rule.smartFilter = this.ruleSmartFilter;
    rule.assignedCategory = this.ruleCategory.trim();
    rule.savePath = this.ruleSavePath.trim();
    rule.addPaused = this.ruleAddPaused;
    rule.affectedFeeds = this.ruleAffectedFeeds.slice();

    this.isSubmitting = true;
    const ok: boolean = await this.service.setRssRule(rule);
    if (ok && this.editingRuleOriginalName.length > 0 && this.editingRuleOriginalName !== name) {
      await this.service.removeRssRule(this.editingRuleOriginalName);
    }
    this.isSubmitting = false;
    this.showRuleEditorSheet = false;
    if (ok) {
      this.showToast(`自动下载规则「${name}」已保存`);
      await this.loadRules();
    } else {
      this.showToast('保存自动下载规则失败');
    }
  }

  private async handleToggleRuleEnabled(rule: RssRule): Promise<void> {
    this.triggerHaptic();
    const updated: RssRule = new RssRule();
    updated.name = rule.name;
    updated.enabled = !rule.enabled;
    updated.mustContain = rule.mustContain;
    updated.mustNotContain = rule.mustNotContain;
    updated.useRegex = rule.useRegex;
    updated.episodeFilter = rule.episodeFilter;
    updated.smartFilter = rule.smartFilter;
    updated.assignedCategory = rule.assignedCategory;
    updated.savePath = rule.savePath;
    updated.addPaused = rule.addPaused;
    updated.affectedFeeds = rule.affectedFeeds.slice();

    const ok: boolean = await this.service.setRssRule(updated);
    if (ok) {
      this.showToast(updated.enabled ? `已启用「${rule.name}」` : `已停用「${rule.name}」`);
      await this.loadRules();
    } else {
      this.showToast('更新规则状态失败');
    }
  }

  private async confirmDeleteRule(): Promise<void> {
    const rule: RssRule | null = this.pendingDeleteRule;
    this.pendingDeleteRule = null;
    if (rule === null) {
      return;
    }
    this.triggerHaptic();
    const ok: boolean = await this.service.removeRssRule(rule.name);
    this.showToast(ok ? `已删除规则「${rule.name}」` : '删除规则失败');
    if (ok) {
      await this.loadRules();
    }
  }

  private async handlePreviewRuleMatches(rule: RssRule): Promise<void> {
    this.triggerHaptic();
    this.previewRuleName = rule.name;
    this.previewArticles = [];
    this.isLoadingPreview = true;
    this.previewArticles = await this.service.fetchRssMatchingArticles(rule.name);
    this.isLoadingPreview = false;
  }

  private isRssEngineReady(): boolean {
    return this.serverPrefs !== null &&
      this.serverPrefs.rss_processing_enabled &&
      this.serverPrefs.rss_auto_downloading_enabled;
  }

  private getFilteredArticles(): RssArticle[] {
    const feed: RssFeed | null = this.getCurrentFeed();
    if (feed === null) {
      return [];
    }
    const query: string = this.articleSearchQuery.trim().toLowerCase();
    const result: RssArticle[] = [];
    for (const article of feed.articles) {
      if (query.length > 0 && !article.title.toLowerCase().includes(query)) {
        continue;
      }
      if (this.onlyUnpushedFilter && this.getArticleDownloadStatus(article) !== 'none') {
        continue;
      }
      result.push(article);
    }
    return result;
  }

  private formatFriendlyDate(raw: string): string {
    if (raw.length === 0) {
      return '近期发布';
    }
    const ts: number = Date.parse(raw);
    if (isNaN(ts)) {
      return raw;
    }
    const diffMs: number = Date.now() - ts;
    if (diffMs >= 0 && diffMs < 60 * 1000) {
      return '刚刚';
    }
    if (diffMs >= 0 && diffMs < 60 * 60 * 1000) {
      return `${Math.floor(diffMs / 60000)} 分钟前`;
    }
    if (diffMs >= 0 && diffMs < 24 * 60 * 60 * 1000) {
      return `${Math.floor(diffMs / 3600000)} 小时前`;
    }
    const d: Date = new Date(ts);
    const mm: string = (d.getMonth() + 1) < 10 ? `0${d.getMonth() + 1}` : `${d.getMonth() + 1}`;
    const dd: string = d.getDate() < 10 ? `0${d.getDate()}` : `${d.getDate()}`;
    const hh: string = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
    const mi: string = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
    return `${mm}-${dd} ${hh}:${mi}`;
  }

  private openRuleFromArticle(article: RssArticle): void {
    this.triggerHaptic();
    const cleaned: string = article.title.replace(/\[[^\]]*\]/g, ' ').replace(/\s+/g, ' ').trim();
    const keyword: string = cleaned.length > 0 ? cleaned.substring(0, Math.min(24, cleaned.length)).trim() : article.title.substring(0, 20);
    this.editingRuleOriginalName = '';
    this.ruleNameInput = keyword.length > 0 ? `${keyword} 追更` : '新追更规则';
    this.ruleEnabled = true;
    this.ruleMustContain = keyword;
    this.ruleMustNotContain = '';
    this.ruleUseRegex = false;
    this.ruleEpisodeFilter = '';
    this.ruleSmartFilter = true;
    this.ruleCategory = '';
    this.ruleSavePath = '';
    this.ruleAddPaused = false;
    const currentFeed: RssFeed | null = this.getCurrentFeed();
    this.ruleAffectedFeeds = currentFeed !== null && currentFeed.url.length > 0 ? [currentFeed.url] : [];
    this.showRuleEditorSheet = true;
  }

  private toggleSelectArticle(article: RssArticle): void {
    if (this.getArticleDownloadStatus(article) !== 'none') {
      return;
    }
    this.triggerHaptic();
    const key: string = this.getArticleKey(article);
    if (this.selectedArticleKeys.includes(key)) {
      this.selectedArticleKeys = this.selectedArticleKeys.filter((k: string) => k !== key);
      if (this.selectedArticleKeys.length === 0) {
        this.multiSelectMode = false;
      }
    } else {
      const next: string[] = this.selectedArticleKeys.slice();
      next.push(key);
      this.selectedArticleKeys = next;
    }
  }

  private enterMultiSelectWithArticle(article: RssArticle): void {
    if (this.getArticleDownloadStatus(article) !== 'none') {
      this.showToast('该条目已推送或已在下载队列');
      return;
    }
    this.triggerHaptic();
    this.multiSelectMode = true;
    const key: string = this.getArticleKey(article);
    if (!this.selectedArticleKeys.includes(key)) {
      const next: string[] = this.selectedArticleKeys.slice();
      next.push(key);
      this.selectedArticleKeys = next;
    }
  }

  private selectAllUnpushedArticles(): void {
    this.triggerHaptic();
    const filtered: RssArticle[] = this.getFilteredArticles();
    const next: string[] = [];
    for (const article of filtered) {
      if (this.getArticleDownloadStatus(article) === 'none') {
        next.push(this.getArticleKey(article));
      }
    }
    this.selectedArticleKeys = next;
    if (next.length === 0) {
      this.showToast('当前列表没有可推送的条目');
    }
  }

  private exitMultiSelect(): void {
    this.multiSelectMode = false;
    this.selectedArticleKeys = [];
  }

  private async handleBatchPushSelected(): Promise<void> {
    if (this.isBatchPushing || this.selectedArticleKeys.length === 0) {
      return;
    }
    this.triggerHaptic();
    this.isBatchPushing = true;
    const feed: RssFeed | null = this.getCurrentFeed();
    const articles: RssArticle[] = feed !== null ? feed.articles : [];
    let successCount: number = 0;
    const nextPushed: string[] = this.pushedArticleKeys.slice();

    for (const article of articles) {
      const key: string = this.getArticleKey(article);
      if (!this.selectedArticleKeys.includes(key)) {
        continue;
      }
      if (this.getArticleDownloadStatus(article) !== 'none') {
        continue;
      }
      const target: string = article.torrentURL.length > 0 ? article.torrentURL : article.link;
      if (target.length === 0) {
        continue;
      }
      const ok: boolean = await this.service.addTorrent(target);
      if (ok) {
        successCount++;
        if (!nextPushed.includes(key)) {
          nextPushed.push(key);
        }
        const extractedHash: string = this.extractHexHash(target);
        if (extractedHash.length > 0 && !nextPushed.includes(extractedHash)) {
          nextPushed.push(extractedHash);
        }
      }
    }

    this.pushedArticleKeys = nextPushed;
    await PreferencesStore.getInstance().savePushedDownloadKeys(nextPushed);
    this.isBatchPushing = false;
    this.exitMultiSelect();
    if (successCount > 0) {
      this.showToast(`已批量推送 ${successCount} 个任务`);
    } else {
      this.showToast('批量推送失败');
    }
  }

  private getCurrentFeed(): RssFeed | null {
    if (this.feeds.length === 0 || this.selectedFeedIndex < 0 || this.selectedFeedIndex >= this.feeds.length) {
      return null;
    }
    return this.feeds[this.selectedFeedIndex];
  }

  private getEnabledRuleCount(): number {
    let count: number = 0;
    for (const r of this.rules) {
      if (r.enabled) {
        count++;
      }
    }
    return count;
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        // Unified 3-stop aurora backdrop + breathing orbs
        Stack() {
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              angle: 168,
              colors: [
                [$r('app.color.page_gradient_top'), 0.0],
                [$r('app.color.page_gradient_mid'), 0.36],
                [$r('app.color.page_background'), 0.82]
              ]
            })

          Row()
            .width(240)
            .height(240)
            .borderRadius(120)
            .backgroundColor($r('app.color.dashboard_decor_primary'))
            .opacity(this.orbPulse ? 0.52 : 0.28)
            .blur(56)
            .position({ x: '52%', y: -50 })

          Row()
            .width(190)
            .height(190)
            .borderRadius(95)
            .backgroundColor($r('app.color.dashboard_decor_secondary'))
            .opacity(this.orbPulse ? 0.28 : 0.48)
            .blur(50)
            .position({ x: -50, y: 180 })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)

        // Main content column
        Column({ space: 12 }) {
          // Header
          Row({ space: 10 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(17)
                .fontColor([$r('app.color.text_primary')])
            }
            .width(36).height(36)
            .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
            .backgroundColor($r('app.color.glass_bg_elevated'))
            .border({ width: 1, color: $r('app.color.glass_border') })
            .borderRadius(18)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
            .onClick(() => {
              this.triggerHaptic();
              this.pathStack.pop();
            })

            Column({ space: 1 }) {
              Text('RSS 自动追更')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .letterSpacing(-0.3)
              Text(`${this.feeds.length} 订阅源 · ${this.getEnabledRuleCount()}/${this.rules.length} 规则生效`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            if (this.multiSelectMode) {
              Text('全选未下')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.accent_color'))
                .padding({ left: 11, right: 11, top: 7, bottom: 7 })
                .backgroundColor($r('app.color.dashboard_surface_info'))
                .borderRadius(999)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                .onClick(() => {
                  this.selectAllUnpushedArticles();
                })

              Text('取消')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .padding({ left: 11, right: 11, top: 7, bottom: 7 })
                .backgroundColor($r('app.color.glass_bg_elevated'))
                .border({ width: 1, color: $r('app.color.glass_border') })
                .borderRadius(999)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                .onClick(() => {
                  this.triggerHaptic();
                  this.exitMultiSelect();
                })
            } else {
              if (this.serverPrefs !== null) {
                Stack({ alignContent: Alignment.TopEnd }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.gearshape'))
                      .fontSize(16)
                      .fontColor([$r('app.color.text_primary')])
                      .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.gearIconTick)
                  }
                  .width(34).height(34)
                  .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
                  .backgroundColor($r('app.color.glass_bg_elevated'))
                  .border({ width: 1, color: $r('app.color.glass_border') })
                  .borderRadius(17)
                  .visualEffect(
                    new hdsEffect.HdsEffectBuilder()
                      .pointLight({
                        sourceType: hdsEffect.PointLightSourceType.NONE,
                        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
                      })
                      .buildEffect()
                  )

                  Row()
                    .width(8).height(8).borderRadius(4)
                    .backgroundColor(this.isRssEngineReady() ? $r('app.color.success_color') : $r('app.color.error_color'))
                    .border({ width: 1.5, color: $r('app.color.card_background') })
                }
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
                .onClick(() => {
                  this.gearIconTick += 1;
                  this.openRssEngineSheet();
                })
              }

              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.plus'))
                  .fontSize(13)
                  .fontColor([$r('app.color.tab_active_fg')])
                  .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.addBtnIconTick)
                Text(this.activeTab === 0 ? '添加订阅' : '新建规则')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.tab_active_fg'))
              }
              .height(34)
              .padding({ left: 13, right: 14 })
              .backgroundColor($r('app.color.accent_color'))
              .borderRadius(999)
              .shadow({ radius: 10, color: '#330A59F7', offsetY: 3 })
              .visualEffect(
                new hdsEffect.HdsEffectBuilder()
                  .pointLight({
                    sourceType: hdsEffect.PointLightSourceType.NONE,
                    illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT
                  })
                  .buildEffect()
              )
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
              .onClick(() => {
                this.triggerHaptic();
                this.addBtnIconTick += 1;
                if (this.activeTab === 0) {
                  this.showAddFeedSheet = true;
                } else {
                  this.openNewRuleSheet();
                }
              })
            }
          }
          .width('100%')
          .opacity(this.headerOpacity)
          .translate({ y: this.headerOffsetY })

          // Physical spring-gliding segmented tab switcher
          Stack({ alignContent: Alignment.Start }) {
            if (this.tabBarWidth > 0) {
              Row()
                .width((this.tabBarWidth - 8) / 2)
                .height(34)
                .borderRadius(11)
                .backgroundColor($r('app.color.card_background'))
                .shadow({ radius: 8, color: '#1A0F1729', offsetY: 2 })
                .translate({ x: this.activeTab === 0 ? 0 : (this.tabBarWidth - 8) / 2 })
                .animation({ curve: curves.springMotion(0.32, 0.82) })
            }

            Row() {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.dot_radiowaves_left_and_right'))
                  .fontSize(13)
                  .fontColor([this.activeTab === 0 ? $r('app.color.accent_color') : $r('app.color.text_secondary')])
                Text(`订阅源 (${this.feeds.length})`)
                  .fontSize(12)
                  .fontWeight(this.activeTab === 0 ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.activeTab === 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
              }
              .layoutWeight(1).height(34).justifyContent(FlexAlign.Center).borderRadius(11)
              .onClick(() => {
                if (this.activeTab !== 0) {
                  this.triggerHaptic();
                  this.activeTab = 0;
                }
              })

              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
                  .fontSize(13)
                  .fontColor([this.activeTab === 1 ? $r('app.color.accent_color') : $r('app.color.text_secondary')])
                Text(`自动规则 (${this.rules.length})`)
                  .fontSize(12)
                  .fontWeight(this.activeTab === 1 ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.activeTab === 1 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
              }
              .layoutWeight(1).height(34).justifyContent(FlexAlign.Center).borderRadius(11)
              .onClick(() => {
                if (this.activeTab !== 1) {
                  this.triggerHaptic();
                  this.exitMultiSelect();
                  this.showBackToTop = false;
                  this.activeTab = 1;
                }
              })
            }
            .width('100%')
          }
          .width('100%')
          .height(42)
          .padding(4)
          .borderRadius(15)
          .backgroundColor($r('app.color.glass_bg_chip'))
          .border({ width: 1, color: $r('app.color.glass_border') })
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const w: number = Number(newVal.width);
            if (w > 0) {
              this.tabBarWidth = w;
            }
          })
          .opacity(this.tabOpacity)
          .translate({ y: this.tabOffsetY })

          // Tab Content with Pull-to-Refresh
          Refresh({ refreshing: $$this.isRefreshing }) {
            if (this.activeTab === 0) {
              this.feedsTabContent()
            } else {
              this.rulesTabContent()
            }
          }
          .onRefreshing(() => {
            this.handlePullRefresh();
          })
          .layoutWeight(1)
          .width('100%')
          .opacity(this.contentOpacity)
          .translate({ y: this.contentOffsetY })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: this.topAvoidHeight + 10 })
        .blur(this.hasAnyModalOpen() ? 16 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })

        // Floating back-to-top frosted glass button
        if (this.showBackToTop && !this.multiSelectMode && !this.hasAnyModalOpen()) {
          Row() {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(18)
                .fontColor([$r('app.color.text_primary')])
                .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.backTopIconTick)
            }
            .width(44)
            .height(44)
            .borderRadius(22)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
              colorMode: ThemeColorMode.SYSTEM,
              adaptiveColor: AdaptiveColor.DEFAULT,
              scale: 1.0
            })
            .backgroundColor($r('app.color.glass_bg_elevated'))
            .border({ width: 1, color: $r('app.color.glass_border') })
            .shadow({ radius: 18, color: '#240F1729', offsetY: 6 })
            .visualEffect(
              new hdsEffect.HdsEffectBuilder()
                .pointLight({
                  sourceType: hdsEffect.PointLightSourceType.NONE,
                  illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT
                })
                .buildEffect()
            )
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.backTopIconTick += 1;
              if (this.activeTab === 0) {
                this.feedListScroller.scrollToIndex(0, true);
              } else {
                this.ruleListScroller.scrollToIndex(0, true);
              }
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .padding({ right: 20, bottom: 28 })
          .hitTestBehavior(HitTestMode.Transparent)
          .transition(
            TransitionEffect.asymmetric(
              TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.75, y: 0.75 }))
                .animation({ curve: curves.springMotion(0.32, 0.82) }),
              TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.75, y: 0.75 }))
                .animation({ duration: 160, curve: Curve.EaseIn })
            )
          )
        }

        // Floating glass batch-push capsule in multi-select mode
        if (this.multiSelectMode && !this.hasAnyModalOpen()) {
          Row({ space: 10 }) {
            Button('取消')
              .layoutWeight(1)
              .height(44)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.modal_input_bg'))
              .border({ width: 1, color: $r('app.color.dashboard_border') })
              .borderRadius(999)
              .enabled(!this.isBatchPushing)
              .onClick(() => {
                this.triggerHaptic();
                this.exitMultiSelect();
              })

            Button(this.isBatchPushing ? '正在推送…' : `一键推送 (${this.selectedArticleKeys.length})`)
              .layoutWeight(2.4)
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.tab_active_fg'))
              .backgroundColor($r('app.color.accent_color'))
              .borderRadius(999)
              .shadow({ radius: 14, color: '#380A59F7', offsetY: 4 })
              .enabled(!this.isBatchPushing && this.selectedArticleKeys.length > 0)
              .onClick(() => {
                this.handleBatchPushSelected();
              })
          }
          .width('92%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
            colorMode: ThemeColorMode.SYSTEM,
            adaptiveColor: AdaptiveColor.DEFAULT,
            scale: 1.0
          })
          .backgroundColor($r('app.color.glass_bg_elevated'))
          .border({ width: 1, color: $r('app.color.glass_border') })
          .borderRadius(999)
          .shadow({ radius: 24, color: '#260F1729', offsetY: 8 })
          .margin({ bottom: 22 })
          .transition(
            TransitionEffect.asymmetric(
              TransitionEffect.translate({ y: 80 }).combine(TransitionEffect.OPACITY)
                .animation({ curve: curves.springMotion(0.35, 0.85) }),
              TransitionEffect.translate({ y: 60 }).combine(TransitionEffect.OPACITY)
                .animation({ duration: 180, curve: Curve.EaseIn })
            )
          )
        }

        // Lightweight floating glass toast
        if (this.actionMessage.length > 0 && !this.hasAnyModalOpen()) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.info_circle_fill'))
              .fontSize(14)
              .fontColor([$r('app.color.accent_color')])
            Text(this.actionMessage)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 260 })
          }
          .padding({ left: 14, right: 16, top: 10, bottom: 10 })
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, {
            colorMode: ThemeColorMode.SYSTEM,
            adaptiveColor: AdaptiveColor.DEFAULT,
            scale: 1.0
          })
          .backgroundColor($r('app.color.glass_bg_elevated'))
          .border({ width: 1, color: $r('app.color.glass_border') })
          .borderRadius(999)
          .shadow({ radius: 16, color: '#1F0F1729', offsetY: 6 })
          .margin({ bottom: 26 })
          .transition(
            TransitionEffect.asymmetric(
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 }))
                .animation({ curve: curves.springMotion(0.35, 0.85) }),
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 12 }))
                .animation({ duration: 180, curve: Curve.EaseIn })
            )
          )
          .onClick(() => {
            this.actionMessage = '';
          })
        }

        // Modals
        if (this.showAddFeedSheet) {
          this.addFeedSheet()
        }
        if (this.showRuleEditorSheet) {
          this.ruleEditorSheet()
        }
        if (this.previewRuleName.length > 0) {
          this.matchingPreviewSheet()
        }
        if (this.pendingDeleteFeed !== null) {
          this.deleteFeedConfirmDialog()
        }
        if (this.pendingDeleteRule !== null) {
          this.deleteRuleConfirmDialog()
        }
        if (this.showRssEngineSheet) {
          this.rssEngineSheet()
        }
      }
      .width('100%').height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.page_background'))
    .onReady((context: NavDestinationContext) => {
      this.pathStack = context.pathStack;
    })
  }

  @Builder
  private feedContextMenu(feed: RssFeed) {
    Menu() {
      MenuItem({ content: '立即刷新此源' })
        .onClick(() => {
          this.handleRefreshFeed(feed);
        })
      MenuItem({ content: '为此源新建追更规则' })
        .onClick(() => {
          this.triggerHaptic('haptic.effect.soft');
          this.openNewRuleSheet();
          if (feed.url.length > 0) {
            this.ruleAffectedFeeds = [feed.url];
          }
        })
      MenuItem({ content: '删除此订阅源' })
        .contentFontColor($r('app.color.error_color'))
        .onClick(() => {
          this.triggerHaptic();
          this.pendingDeleteFeed = feed;
        })
    }
  }

  @Builder
  private articleSwipeActions(article: RssArticle) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
          .fontSize(15).fontColor([$r('app.color.text_primary')])
        Text('建规则').fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      }
      .width(62).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .backgroundColor($r('app.color.dashboard_surface_soft'))
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .borderRadius(16)
      .onClick(() => {
        this.openRuleFromArticle(article);
      })

      if (this.getArticleDownloadStatus(article) === 'none') {
        Column({ space: 3 }) {
          SymbolGlyph($r('sys.symbol.arrow_down_circle'))
            .fontSize(15).fontColor([$r('app.color.tab_active_fg')])
          Text('推送').fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
        }
        .width(62).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .backgroundColor($r('app.color.accent_color'))
        .borderRadius(16)
        .onClick(() => {
          this.handleDownloadArticle(article);
        })
      }
    }
    .padding({ left: 8 })
  }

  @Builder
  private ruleSwipeActions(rule: RssRule) {
    Row() {
      Column({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(16).fontColor([$r('app.color.tab_active_fg')])
        Text('删除').fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
      }
      .width(66).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .backgroundColor($r('app.color.error_color'))
      .borderRadius(16)
      .onClick(() => {
        this.triggerHaptic();
        this.pendingDeleteRule = rule;
      })
    }
    .padding({ left: 8 })
  }

  @Builder
  private feedsTabContent() {
    List({ space: 10, scroller: this.feedListScroller }) {
      // Feed pills row scrolls naturally with the list so reading area is maximized
      if (this.feeds.length > 0) {
        ListItem() {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.feeds, (feed: RssFeed, idx?: number) => {
                Stack({ alignContent: Alignment.TopEnd }) {
                  Row({ space: 5 }) {
                    if (feed.hasError) {
                      Row().width(6).height(6).borderRadius(3).backgroundColor($r('app.color.error_color'))
                    }
                    Text(feed.name)
                      .fontSize(12)
                      .fontWeight(this.selectedFeedIndex === (idx ?? 0) ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.selectedFeedIndex === (idx ?? 0) ? $r('app.color.tab_active_fg') : $r('app.color.text_primary'))
                    Text(`${feed.articles.length}`)
                      .fontSize(10)
                      .fontColor(this.selectedFeedIndex === (idx ?? 0) ? '#CCFFFFFF' : $r('app.color.text_secondary'))
                  }
                  .padding({ left: 13, right: this.selectedFeedIndex === (idx ?? 0) ? 14 : 12, top: 7, bottom: 7 })
                  .margin({ top: 5, right: this.selectedFeedIndex === (idx ?? 0) ? 5 : 0 })
                  .backgroundColor(this.selectedFeedIndex === (idx ?? 0) ? $r('app.color.accent_color') : $r('app.color.card_background'))
                  .border({
                    width: 1,
                    color: this.selectedFeedIndex === (idx ?? 0) ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
                  })
                  .borderRadius(999)
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
                  .bindContextMenu(this.feedContextMenu(feed), ResponseType.LongPress)
                  .onClick(() => {
                    this.triggerHaptic('haptic.effect.soft');
                    this.exitMultiSelect();
                    this.selectedFeedIndex = idx ?? 0;
                  })

                  // Show top-right '×' delete badge ONLY on the active feed pill to prevent accidental taps
                  if (this.selectedFeedIndex === (idx ?? 0)) {
                    Row() {
                      SymbolGlyph($r('sys.symbol.xmark'))
                        .fontSize(8)
                        .fontColor([$r('app.color.tab_active_fg')])
                    }
                    .width(17)
                    .height(17)
                    .borderRadius(8.5)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor($r('app.color.error_color'))
                    .border({ width: 1.5, color: $r('app.color.card_background') })
                    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
                    .onClick(() => {
                      this.triggerHaptic();
                      this.pendingDeleteFeed = feed;
                    })
                  }
                }
              }, (feed: RssFeed) => `${feed.path}_${feed.articles.length}_${feed.hasError}`)
            }
            .padding({ right: 4 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }
      }

      if (this.isLoading) {
        ListItem() {
          Column({ space: 10 }) {
            LoadingProgress().width(30).height(30).color($r('app.color.accent_color'))
            Text('正在同步订阅源…').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .width('100%').padding({ top: 48, bottom: 48 }).alignItems(HorizontalAlign.Center)
        }
      } else if (this.getCurrentFeed() === null) {
        ListItem() {
          Column({ space: 10 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.dot_radiowaves_left_and_right'))
                .fontSize(26)
                .fontColor([$r('app.color.accent_color')])
            }
            .width(56).height(56).borderRadius(28)
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)

            Text('暂无 RSS 订阅源')
              .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text('添加动漫、剧集或 PT 站点的 RSS 链接，随时一键推送或配合规则自动追更')
              .fontSize(12).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
            Button('+ 添加第一个订阅源')
              .height(40).fontSize(13).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.tab_active_fg'))
              .backgroundColor($r('app.color.accent_color'))
              .borderRadius(999)
              .padding({ left: 18, right: 18 })
              .margin({ top: 4 })
              .onClick(() => {
                this.triggerHaptic();
                this.showAddFeedSheet = true;
              })
          }
          .width('100%').padding(28)
          .backgroundColor($r('app.color.card_background'))
          .border({ width: 1, color: $r('app.color.dashboard_border') })
          .borderRadius(22)
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        // Decluttered inline search + filter bar (embeds article count, pull-to-refresh handles refresh)
        if ((this.getCurrentFeed() as RssFeed).articles.length > 0) {
          ListItem() {
            Row({ space: 8 }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.magnifyingglass'))
                  .fontSize(14).fontColor([$r('app.color.text_hint')])
                TextInput({
                  placeholder: `在 ${(this.getCurrentFeed() as RssFeed).articles.length} 条更新中筛选…`,
                  text: this.articleSearchQuery
                })
                  .layoutWeight(1).height(36).fontSize(12)
                  .fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
                  .backgroundColor(Color.Transparent).padding({ left: 0, right: 0 })
                  .onChange((v: string) => { this.articleSearchQuery = v; })
                if (this.articleSearchQuery.trim().length > 0 || this.onlyUnpushedFilter) {
                  Text(`${this.getFilteredArticles().length}/${(this.getCurrentFeed() as RssFeed).articles.length}`)
                    .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                }
                if (this.articleSearchQuery.length > 0) {
                  SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                    .fontSize(14).fontColor([$r('app.color.text_hint')])
                    .onClick(() => { this.articleSearchQuery = ''; })
                }
              }
              .layoutWeight(1).height(38).padding({ left: 12, right: 10 })
              .backgroundColor($r('app.color.card_background'))
              .border({ width: 1, color: $r('app.color.dashboard_border') })
              .borderRadius(999)

              Text(this.onlyUnpushedFilter ? '仅未下' : '全部')
                .fontSize(11).fontWeight(FontWeight.Medium)
                .fontColor(this.onlyUnpushedFilter ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
                .padding({ left: 11, right: 11, top: 9, bottom: 9 })
                .backgroundColor(this.onlyUnpushedFilter ? $r('app.color.accent_color') : $r('app.color.card_background'))
                .border({ width: 1, color: this.onlyUnpushedFilter ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
                .borderRadius(999)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                .onClick(() => {
                  this.triggerHaptic();
                  this.onlyUnpushedFilter = !this.onlyUnpushedFilter;
                })
            }
            .width('100%')
          }
        }

        if ((this.getCurrentFeed() as RssFeed).isLoading && (this.getCurrentFeed() as RssFeed).articles.length === 0) {
          ListItem() {
            Column({ space: 8 }) {
              LoadingProgress().width(26).height(26).color($r('app.color.accent_color'))
              Text('服务端正在拉取该订阅源…').fontSize(13).fontColor($r('app.color.text_secondary'))
            }
            .width('100%').padding(26)
            .backgroundColor($r('app.color.card_background'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(20).alignItems(HorizontalAlign.Center)
          }
        } else if ((this.getCurrentFeed() as RssFeed).hasError && (this.getCurrentFeed() as RssFeed).articles.length === 0) {
          ListItem() {
            Column({ space: 8 }) {
              Row() {
                SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                  .fontSize(22).fontColor([$r('app.color.error_color')])
              }
              .width(46).height(46).borderRadius(23)
              .backgroundColor($r('app.color.dashboard_surface_danger'))
              .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)

              Text('订阅源拉取失败')
                .fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
              Text('服务端无法获取该 RSS 地址（常见原因：公共 RSSHub 限流/拦截、网络超时或非有效 XML），下拉刷新重试或更换源地址。')
                .fontSize(12).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
            }
            .width('100%').padding(22)
            .backgroundColor($r('app.color.card_background'))
            .border({ width: 1, color: $r('app.color.download_warn_border') })
            .borderRadius(20).alignItems(HorizontalAlign.Center)
          }
        } else if ((this.getCurrentFeed() as RssFeed).articles.length > 0 && this.getFilteredArticles().length === 0) {
          ListItem() {
            Column({ space: 8 }) {
              Text('没有符合筛选条件的条目')
                .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
              Text('清空筛选')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                .onClick(() => {
                  this.articleSearchQuery = '';
                  this.onlyUnpushedFilter = false;
                })
            }
            .width('100%').padding(24)
            .backgroundColor($r('app.color.card_background'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(20).alignItems(HorizontalAlign.Center)
          }
        }

        ForEach(this.getFilteredArticles(), (article: RssArticle, idx?: number) => {
          ListItem() {
            this.articleCardItem(article, RssArticle.parseTitle(article.title))
          }
          .swipeAction({
            end: this.multiSelectMode ? undefined : {
              builder: () => {
                this.articleSwipeActions(article);
              }
            }
          })
        }, (article: RssArticle, idx?: number) => `${idx ?? 0}_${article.id}_${article.title}`)

        ListItem() {
          Row().height(this.multiSelectMode ? 88 : 36)
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .onScrollIndex((start: number) => {
      const shouldShow: boolean = start >= 3;
      if (this.showBackToTop !== shouldShow) {
        this.showBackToTop = shouldShow;
      }
    })
  }

  @Builder
  private articleCardItem(article: RssArticle, parsed: ParsedRssTitle) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        if (this.multiSelectMode) {
          SymbolGlyph(this.selectedArticleKeys.includes(this.getArticleKey(article))
            ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
            .fontSize(19)
            .fontColor([this.selectedArticleKeys.includes(this.getArticleKey(article))
              ? $r('app.color.accent_color')
              : (this.getArticleDownloadStatus(article) === 'none' ? $r('app.color.text_hint') : $r('app.color.dashboard_border'))])
            .margin({ top: 1 })
        } else if (!article.isRead && this.getArticleDownloadStatus(article) === 'none') {
          Row().width(6).height(6).borderRadius(3).backgroundColor($r('app.color.accent_color')).margin({ top: 6 })
        }

        Text(this.expandedArticleKey === this.getArticleKey(article) ? article.title : parsed.cleanTitle)
          .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          .maxLines(this.expandedArticleKey === this.getArticleKey(article) ? 8 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      // Structured metadata chips (Fansub / Resolution / Language / Codec / Size)
      if (parsed.group.length > 0 || parsed.resolution.length > 0 || parsed.language.length > 0 ||
        parsed.codec.length > 0 || parsed.sizeText.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          if (parsed.group.length > 0) {
            Text(parsed.group)
              .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
              .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
              .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(7)
              .margin({ right: 5, bottom: 4 })
          }
          if (parsed.resolution.length > 0) {
            Text(parsed.resolution)
              .fontSize(10).fontWeight(FontWeight.Bold).fontColor($r('app.color.accent_color'))
              .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
              .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(7)
              .margin({ right: 5, bottom: 4 })
          }
          if (parsed.language.length > 0) {
            Text(parsed.language)
              .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.success_color'))
              .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
              .backgroundColor($r('app.color.dashboard_surface_success')).borderRadius(7)
              .margin({ right: 5, bottom: 4 })
          }
          if (parsed.codec.length > 0) {
            Text(parsed.codec)
              .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.warning_color'))
              .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
              .backgroundColor($r('app.color.dashboard_surface_warning')).borderRadius(7)
              .margin({ right: 5, bottom: 4 })
          }
          if (parsed.sizeText.length > 0) {
            Text(parsed.sizeText)
              .fontSize(10).fontColor($r('app.color.text_hint'))
              .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
              .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(7)
              .margin({ right: 5, bottom: 4 })
          }
        }
        .width('100%')
      }

      Row({ space: 6 }) {
        Text(this.formatFriendlyDate(article.date))
          .fontSize(11).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })

        if (!this.multiSelectMode && this.expandedArticleKey === this.getArticleKey(article)) {
          Text('建规则')
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 9, right: 9, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(999)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
            .onClick(() => { this.openRuleFromArticle(article); })
        }

        if (!this.multiSelectMode) {
          Row({ space: 4 }) {
            if (this.pushingKeys.includes(this.getArticleKey(article))) {
              LoadingProgress().width(12).height(12).color($r('app.color.accent_color'))
              Text('推送中…')
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
            } else {
              SymbolGlyph(this.getArticleDownloadStatus(article) === 'none'
                ? $r('sys.symbol.arrow_down_circle')
                : (this.getArticleDownloadStatus(article) === 'downloading'
                  ? $r('sys.symbol.arrow_down') : $r('sys.symbol.checkmark')))
                .fontSize(13)
                .fontColor([this.getArticleDownloadStatus(article) === 'none'
                  ? $r('app.color.accent_color')
                  : (this.getArticleDownloadStatus(article) === 'downloading'
                    ? $r('app.color.accent_color') : $r('app.color.success_color'))])
              Text(this.getArticleActionLabel(this.getArticleDownloadStatus(article)))
                .fontSize(12).fontWeight(FontWeight.Medium)
                .fontColor(this.getArticleDownloadStatus(article) === 'none'
                  ? $r('app.color.accent_color')
                  : (this.getArticleDownloadStatus(article) === 'downloading'
                    ? $r('app.color.accent_color') : $r('app.color.success_color')))
            }
          }
          .padding({ left: 11, right: 12, top: 5, bottom: 5 })
          .backgroundColor(this.getArticleDownloadStatus(article) === 'none'
            ? $r('app.color.dashboard_surface_info')
            : (this.getArticleDownloadStatus(article) === 'downloading'
              ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_success')))
          .opacity(this.getArticleDownloadStatus(article) === 'none' ? 1 : 0.85)
          .borderRadius(999)
          .enabled(this.getArticleDownloadStatus(article) === 'none' && !this.pushingKeys.includes(this.getArticleKey(article)))
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .onClick(() => { this.handleDownloadArticle(article); })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%').padding(14)
    .backgroundColor(this.multiSelectMode && this.selectedArticleKeys.includes(this.getArticleKey(article))
      ? $r('app.color.download_selected_bg') : $r('app.color.card_background'))
    .border({
      width: 1,
      color: (this.multiSelectMode && this.selectedArticleKeys.includes(this.getArticleKey(article))) ||
        this.expandedArticleKey === this.getArticleKey(article)
        ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
    })
    .borderRadius(20)
    .shadow({ radius: 12, color: $r('app.color.dashboard_shadow'), offsetY: 4 })
    .onClick(() => {
      if (this.multiSelectMode) {
        this.toggleSelectArticle(article);
      } else {
        const k: string = this.getArticleKey(article);
        this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
          this.expandedArticleKey = this.expandedArticleKey === k ? '' : k;
        });
      }
    })
    .gesture(
      LongPressGesture({ repeat: false, duration: 380 })
        .onAction(() => {
          if (!this.multiSelectMode) {
            this.enterMultiSelectWithArticle(article);
          }
        })
    )
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: hdsEffect.PointLightSourceType.NONE,
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT
        })
        .buildEffect()
    )
  }

  @Builder
  private rulesTabContent() {
    List({ space: 10, scroller: this.ruleListScroller }) {
      if (this.isLoading) {
        ListItem() {
          Column({ space: 10 }) {
            LoadingProgress().width(30).height(30).color($r('app.color.accent_color'))
            Text('正在加载自动规则…').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .width('100%').padding({ top: 48, bottom: 48 }).alignItems(HorizontalAlign.Center)
        }
      } else if (this.rules.length === 0) {
        ListItem() {
          Column({ space: 10 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
                .fontSize(26)
                .fontColor([$r('app.color.accent_color')])
            }
            .width(56).height(56).borderRadius(28)
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)

            Text('暂无自动下载规则')
              .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text('支持关键词正则匹配、剧集智能过滤、自动分类与指定保存路径')
              .fontSize(12).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
            Button('+ 新建第一条规则')
              .height(40).fontSize(13).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.tab_active_fg'))
              .backgroundColor($r('app.color.accent_color'))
              .borderRadius(999)
              .padding({ left: 18, right: 18 })
              .margin({ top: 4 })
              .onClick(() => {
                this.triggerHaptic();
                this.openNewRuleSheet();
              })
          }
          .width('100%').padding(28)
          .backgroundColor($r('app.color.card_background'))
          .border({ width: 1, color: $r('app.color.dashboard_border') })
          .borderRadius(22)
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        ForEach(this.rules, (rule: RssRule) => {
          ListItem() {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Row()
                  .width(8).height(8).borderRadius(4)
                  .backgroundColor(rule.enabled ? $r('app.color.success_color') : $r('app.color.text_hint'))

                Text(rule.name)
                  .fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: rule.enabled })
                  .selectedColor($r('app.color.accent_color'))
                  .onChange((isOn: boolean) => {
                    if (isOn !== rule.enabled) {
                      this.handleToggleRuleEnabled(rule);
                    }
                  })
              }.width('100%')

              // Rule filter summary block
              if (rule.mustContain.length > 0 || rule.mustNotContain.length > 0 || rule.episodeFilter.length > 0) {
                Column({ space: 4 }) {
                  if (rule.mustContain.length > 0) {
                    Text(`包含：${rule.mustContain}${rule.useRegex ? '（正则）' : ''}`)
                      .fontSize(12).fontColor($r('app.color.text_primary')).width('100%')
                      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  if (rule.mustNotContain.length > 0) {
                    Text(`排除：${rule.mustNotContain}`)
                      .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  if (rule.episodeFilter.length > 0) {
                    Text(`剧集过滤：${rule.episodeFilter}`)
                      .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color')).width('100%')
                  }
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor($r('app.color.dashboard_surface_soft'))
                .borderRadius(12)
              }

              // Meta pills + preview action
              Row({ space: 6 }) {
                Text(`${rule.affectedFeeds.length} 个订阅源`)
                  .fontSize(11).fontColor($r('app.color.text_secondary'))
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(8)
                if (rule.assignedCategory.length > 0) {
                  Text(`分类 ${rule.assignedCategory}`)
                    .fontSize(11).fontColor($r('app.color.accent_color'))
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(8)
                }
                if (rule.smartFilter) {
                  Text('智能追更')
                    .fontSize(11).fontColor($r('app.color.success_color'))
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .backgroundColor($r('app.color.dashboard_surface_success')).borderRadius(8)
                }
                Blank()
                Text('预览匹配')
                  .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                  .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                  .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                  .onClick(() => { this.handlePreviewRuleMatches(rule); })
              }.width('100%').alignItems(VerticalAlign.Center)
            }
            .width('100%').padding(16)
            .backgroundColor($r('app.color.card_background'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(20)
            .shadow({ radius: 12, color: $r('app.color.dashboard_shadow'), offsetY: 4 })
            .onClick(() => {
              this.openEditRuleSheet(rule);
            })
            .visualEffect(
              new hdsEffect.HdsEffectBuilder()
                .pointLight({
                  sourceType: hdsEffect.PointLightSourceType.NONE,
                  illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT
                })
                .buildEffect()
            )
          }
          .swipeAction({
            end: {
              builder: () => {
                this.ruleSwipeActions(rule);
              }
            }
          })
        }, (rule: RssRule) => `${rule.name}_${rule.enabled}_${rule.mustContain}_${rule.assignedCategory}`)

        ListItem() {
          Row().height(36)
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .onScrollIndex((start: number) => {
      const shouldShow: boolean = start >= 3;
      if (this.showBackToTop !== shouldShow) {
        this.showBackToTop = shouldShow;
      }
    })
  }

  @Builder
  private deleteFeedConfirmDialog() {
    CenterAlertDialog({
      iconResource: $r('sys.symbol.trash'),
      iconColor: $r('app.color.error_color'),
      iconBgColor: $r('app.color.dashboard_surface_danger'),
      onDismiss: () => {
        this.pendingDeleteFeed = null;
      }
    }) {
      Column({ space: 6 }) {
        Text('删除订阅源')
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(`确定要移除「${this.pendingDeleteFeed?.name ?? ''}」吗？`)
          .fontSize(13).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
      }
      .width('100%').alignItems(HorizontalAlign.Center)

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({ width: 1, color: $r('app.color.dashboard_border') })
          .borderRadius(999)
          .onClick(() => { this.pendingDeleteFeed = null; })
        Button('删除')
          .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.error_color'))
          .borderRadius(999)
          .onClick(() => { this.confirmDeleteFeed(); })
      }
      .width('100%').margin({ top: 4 })
    }
  }

  @Builder
  private deleteRuleConfirmDialog() {
    CenterAlertDialog({
      iconResource: $r('sys.symbol.trash'),
      iconColor: $r('app.color.error_color'),
      iconBgColor: $r('app.color.dashboard_surface_danger'),
      onDismiss: () => {
        this.pendingDeleteRule = null;
      }
    }) {
      Column({ space: 6 }) {
        Text('删除自动规则')
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(`确定要删除规则「${this.pendingDeleteRule?.name ?? ''}」吗？`)
          .fontSize(13).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
      }
      .width('100%').alignItems(HorizontalAlign.Center)

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.modal_input_bg'))
          .border({ width: 1, color: $r('app.color.dashboard_border') })
          .borderRadius(999)
          .onClick(() => { this.pendingDeleteRule = null; })
        Button('删除')
          .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.error_color'))
          .borderRadius(999)
          .onClick(() => { this.confirmDeleteRule(); })
      }
      .width('100%').margin({ top: 4 })
    }
  }

  @Builder
  private addFeedSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSubmitting) {
          this.showAddFeedSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Text('添加 RSS 订阅').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.qrcode'))
              .fontSize(13).fontColor([$r('app.color.accent_color')])
            Text('扫码').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
          }
          .height(30).padding({ left: 10, right: 10 })
          .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .onClick(() => { this.scanFeedUrlQrCode(); })

          PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
            .height(30)
            .fontSize(12)
            .iconSize(12)
            .fontColor($r('app.color.tab_active_fg'))
            .iconColor($r('app.color.tab_active_fg'))
            .backgroundColor($r('app.color.accent_color'))
            .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
              if (result === PasteButtonOnClickResult.SUCCESS) {
                this.pasteFeedUrlFromClipboard();
              }
            })
        }.width('100%')

        TextInput({ placeholder: 'RSS 订阅地址 (https://...)', text: this.feedUrlInput })
          .height(46).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
          .onChange((v: string) => { this.feedUrlInput = v; })
        TextInput({ placeholder: '显示名称（可选）', text: this.feedNameInput })
          .height(46).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
          .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(14)
          .onChange((v: string) => { this.feedNameInput = v; })

        // Quick preset feed chip
        Row({ space: 6 }) {
          Text('常用示例：').fontSize(11).fontColor($r('app.color.text_hint'))
          Text('蜜柑计划 Classic')
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
            .onClick(() => {
              this.triggerHaptic();
              this.feedUrlInput = 'https://mikanani.me/RSS/Classic';
              if (this.feedNameInput.trim().length === 0) {
                this.feedNameInput = '蜜柑新番';
              }
            })
        }.width('100%')

        Button(this.isSubmitting ? '添加中...' : '确认添加')
          .width('100%').height(46).fontColor($r('app.color.tab_active_fg'))
          .backgroundColor(this.feedUrlInput.trim().length > 0 ? $r('app.color.accent_color') : $r('app.color.text_hint'))
          .borderRadius(999)
          .enabled(!this.isSubmitting && this.feedUrlInput.trim().length > 0)
          .onClick(() => { this.handleAddFeed(); })
      }
      .width('100%')
    }
  }

  @Builder
  private ruleEditorSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSubmitting) {
          this.showRuleEditorSheet = false;
        }
      }
    }) {
      Column({ space: 12 }) {
        Row() {
          Text(this.editingRuleOriginalName.length > 0 ? '编辑自动下载规则' : '新建自动下载规则')
            .fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('关闭').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => {
              if (!this.isSubmitting) {
                this.showRuleEditorSheet = false;
              }
            })
        }.width('100%')

        Scroll() {
          Column({ space: 10 }) {
            TextInput({ placeholder: '规则名称（如：新番 1080P 追更）', text: this.ruleNameInput })
              .height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
              .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
              .onChange((v: string) => { this.ruleNameInput = v; })

            TextInput({ placeholder: '必须包含关键词（如：1080P 简日）', text: this.ruleMustContain })
              .height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
              .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
              .onChange((v: string) => { this.ruleMustContain = v; })

            TextInput({ placeholder: '排除关键词（如：720P HEVC）', text: this.ruleMustNotContain })
              .height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
              .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
              .onChange((v: string) => { this.ruleMustNotContain = v; })

            TextInput({ placeholder: '剧集过滤（如：1x01-24; 可选）', text: this.ruleEpisodeFilter })
              .height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
              .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
              .onChange((v: string) => { this.ruleEpisodeFilter = v; })

            Row({ space: 8 }) {
              Text(this.ruleUseRegex ? '正则匹配 · 开' : '正则匹配')
                .fontSize(12).fontColor(this.ruleUseRegex ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.ruleUseRegex ? $r('app.color.dashboard_surface_info') : $r('app.color.modal_input_bg'))
                .borderRadius(999)
                .onClick(() => { this.ruleUseRegex = !this.ruleUseRegex; })

              Text(this.ruleSmartFilter ? '智能追更 · 开' : '智能追更')
                .fontSize(12).fontColor(this.ruleSmartFilter ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.ruleSmartFilter ? $r('app.color.dashboard_surface_info') : $r('app.color.modal_input_bg'))
                .borderRadius(999)
                .onClick(() => { this.ruleSmartFilter = !this.ruleSmartFilter; })

              Text(this.ruleAddPaused ? '添加暂停 · 开' : '添加即下载')
                .fontSize(12).fontColor(this.ruleAddPaused ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.ruleAddPaused ? $r('app.color.dashboard_surface_info') : $r('app.color.modal_input_bg'))
                .borderRadius(999)
                .onClick(() => { this.ruleAddPaused = !this.ruleAddPaused; })
            }.width('100%')

            TextInput({ placeholder: '自动分配分类（可选）', text: this.ruleCategory })
              .height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
              .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
              .onChange((v: string) => { this.ruleCategory = v; })

            if (this.categories.length > 0) {
              Scroll() {
                Row({ space: 6 }) {
                  ForEach(this.categories, (cat: string) => {
                    Text(cat)
                      .fontSize(11)
                      .fontColor(this.ruleCategory === cat ? $r('app.color.tab_active_fg') : $r('app.color.accent_color'))
                      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                      .backgroundColor(this.ruleCategory === cat ? $r('app.color.accent_color') : $r('app.color.dashboard_surface_info'))
                      .borderRadius(999)
                      .onClick(() => { this.ruleCategory = this.ruleCategory === cat ? '' : cat; })
                  }, (cat: string) => cat)
                }
              }
              .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
            }

            TextInput({ placeholder: '自定义保存路径（可选）', text: this.ruleSavePath })
              .height(44).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
              .backgroundColor($r('app.color.modal_input_bg')).border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
              .onChange((v: string) => { this.ruleSavePath = v; })

            if (this.feeds.length > 0) {
              Column({ space: 6 }) {
                Text('适用订阅源').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
                Scroll() {
                  Row({ space: 6 }) {
                    ForEach(this.feeds, (feed: RssFeed) => {
                      Text(feed.name)
                        .fontSize(11)
                        .fontColor(this.ruleAffectedFeeds.includes(feed.url) ? $r('app.color.tab_active_fg') : $r('app.color.text_primary'))
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .backgroundColor(this.ruleAffectedFeeds.includes(feed.url) ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                        .borderRadius(999)
                        .onClick(() => { this.toggleRuleFeedSelection(feed.url); })
                    }, (feed: RssFeed) => feed.path)
                  }
                }
                .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
              }.width('100%')
            }
          }.width('100%')
        }
        .constraintSize({ maxHeight: 400 })
        .scrollBar(BarState.Off)

        Button(this.isSubmitting ? '保存中...' : '保存规则')
          .width('100%').height(46).fontColor($r('app.color.tab_active_fg')).backgroundColor($r('app.color.accent_color')).borderRadius(999)
          .enabled(!this.isSubmitting)
          .onClick(() => { this.handleSaveRule(); })
      }
      .width('100%')
    }
  }

  @Builder
  private rssEngineSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        if (!this.isSavingEnginePrefs) {
          this.showRssEngineSheet = false;
        }
      }
    }) {
      Column({ space: 14 }) {
        Row() {
          Column({ space: 2 }) {
            Text('服务端 RSS 引擎设置')
              .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text('直接同步到 qBittorrent 服务端配置')
              .fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Text('关闭')
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => {
              if (!this.isSavingEnginePrefs) {
                this.showRssEngineSheet = false;
              }
            })
        }.width('100%')

        Row() {
          Column({ space: 2 }) {
            Text('启用 RSS 订阅获取')
              .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Text('允许服务端定时拉取所有订阅源更新')
              .fontSize(11).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.prefRssProcessing })
            .selectedColor($r('app.color.accent_color'))
            .onChange((val: boolean) => {
              this.prefRssProcessing = val;
            })
        }
        .width('100%').padding(12)
        .backgroundColor($r('app.color.modal_input_bg'))
        .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
        .borderRadius(14)

        Row() {
          Column({ space: 2 }) {
            Text('启用 RSS 种子自动下载')
              .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Text('匹配自动下载规则时由服务端自动添加任务')
              .fontSize(11).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.prefRssAutoDownload })
            .selectedColor($r('app.color.accent_color'))
            .onChange((val: boolean) => {
              this.prefRssAutoDownload = val;
            })
        }
        .width('100%').padding(12)
        .backgroundColor($r('app.color.modal_input_bg'))
        .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
        .borderRadius(14)

        Column({ space: 8 }) {
          Text('后台刷新间隔（分钟）')
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary')).width('100%')
          Row({ space: 8 }) {
            ForEach([5, 15, 30, 60], (mins: number) => {
              Text(`${mins} 分钟`)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .fontWeight(this.prefRssRefreshMin === mins ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.prefRssRefreshMin === mins ? $r('app.color.tab_active_fg') : $r('app.color.text_primary'))
                .padding({ top: 9, bottom: 9 })
                .backgroundColor(this.prefRssRefreshMin === mins ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
                .border({ width: 1, color: this.prefRssRefreshMin === mins ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
                .borderRadius(12)
                .onClick(() => {
                  this.triggerHaptic();
                  this.prefRssRefreshMin = mins;
                })
            }, (mins: number) => `${mins}`)
          }.width('100%')
        }.width('100%')

        Button(this.isSavingEnginePrefs ? '保存中…' : '保存到服务端')
          .width('100%').height(46).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.accent_color'))
          .borderRadius(999)
          .enabled(!this.isSavingEnginePrefs)
          .onClick(() => {
            this.handleSaveRssEnginePrefs();
          })
      }
      .width('100%')
    }
  }

  @Builder
  private matchingPreviewSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.previewRuleName = '';
      }
    }) {
      Column({ space: 12 }) {
        Row() {
          Text(`匹配预览：${this.previewRuleName}`)
            .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('关闭').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
            .onClick(() => { this.previewRuleName = ''; })
        }.width('100%')

        if (this.isLoadingPreview) {
          LoadingProgress().width(26).height(26).color($r('app.color.accent_color')).margin({ top: 16, bottom: 16 })
        } else if (this.previewArticles.length === 0) {
          Text('当前订阅源中暂无匹配该规则的条目')
            .fontSize(13).fontColor($r('app.color.text_secondary')).padding({ top: 16, bottom: 16 })
        } else {
          Scroll() {
            Column({ space: 8 }) {
              ForEach(this.previewArticles, (title: string, idx?: number) => {
                Text(title)
                  .fontSize(12).fontColor($r('app.color.text_primary'))
                  .width('100%').padding(10).backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') }).borderRadius(12)
              }, (title: string, idx?: number) => `${idx ?? 0}_${title}`)
            }.width('100%')
          }
          .constraintSize({ maxHeight: 320 }).scrollBar(BarState.Off)
        }
      }
      .width('100%')
    }
  }
}
