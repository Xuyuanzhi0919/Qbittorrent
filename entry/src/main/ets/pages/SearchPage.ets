import { curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { QbittorrentService } from '../service/QbittorrentService';
import { SearchCategory, SearchPlugin, SearchPluginPreset, SearchResultItem, SearchResultsPage } from '../model/SearchResult';
import { RssArticle, ParsedRssTitle } from '../model/RssFeed';
import { TorrentInfo } from '../model/TorrentInfo';
import { PreferencesStore } from '../store/PreferencesStore';
import { FormatUtils } from '../common/utils/FormatUtils';
import { AppService } from './Index';
import { FloatingBottomSheet, CenterAlertDialog } from '../components/ModalContainer';

@Component
export struct SearchPage {
  private service: QbittorrentService = AppService.getService();
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @State keyword: string = '';
  @State plugins: SearchPlugin[] = [];
  @State results: SearchResultItem[] = [];
  @State isSearching: boolean = false;
  @State isLoadingPlugins: boolean = false;
  @State isUpdatingPlugins: boolean = false;
  @State actionMessage: string = '';
  @State sortMode: number = 0; // 0 = 做种最多, 1 = 体积最大, 2 = 下载最多
  @State selectedCategory: string = 'all';
  @State selectedPluginScope: string = 'enabled'; // 'enabled' or specific plugin.name
  @State addedUrls: string[] = [];
  @State pushingUrls: string[] = [];
  @State serverTorrents: TorrentInfo[] = [];
  @State recentKeywords: string[] = [];
  @State expandedResultKey: string = '';
  @State showBackToTop: boolean = false;
  @State showFilterRow: boolean = true;

  // Plugin Manager Sheet
  @State showPluginsSheet: boolean = false;
  @State pluginSheetTab: number = 0; // 0 = 已安装, 1 = 插件市场/安装
  @State customPluginUrlInput: string = '';
  @State installingPluginUrls: string[] = [];
  @State pendingUninstallPlugin: SearchPlugin | null = null;

  // Entrance & motion states
  @State headerOpacity: number = 0;
  @State headerOffsetY: number = 14;
  @State searchBarOpacity: number = 0;
  @State searchBarOffsetY: number = 18;
  @State contentOpacity: number = 0;
  @State contentOffsetY: number = 22;
  @State orbPulse: boolean = false;
  @State searchIconTick: number = 0;
  @State backTopIconTick: number = 0;

  private readonly quickKeywords: string[] = ['Ubuntu', '4K', '1080p', 'HDR'];
  private readonly categories: SearchCategory[] = [
    new SearchCategory('all', '全部'),
    new SearchCategory('movies', '电影'),
    new SearchCategory('tv', '剧集'),
    new SearchCategory('anime', '动漫'),
    new SearchCategory('music', '音乐'),
    new SearchCategory('games', '游戏'),
    new SearchCategory('software', '软件'),
    new SearchCategory('books', '书籍')
  ];
  private readonly pluginCatalog: SearchPluginPreset[] = SearchPluginPreset.getCatalog();
  private resultListScroller: ListScroller = new ListScroller();
  private titleParseCache: Map<string, ParsedRssTitle> = new Map<string, ParsedRssTitle>();
  private activeSearchId: number = -1;
  private pollTimer: number = -1;
  private toastTimer: number = -1;
  private pendingTimers: number[] = [];
  private pathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.startEntranceAnimations();
    this.loadPlugins();
  }

  aboutToDisappear(): void {
    this.stopAndCleanupSearch();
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
      this.searchBarOpacity = 1;
      this.searchBarOffsetY = 0;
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
    return this.showPluginsSheet || this.pendingUninstallPlugin !== null;
  }

  private async loadPlugins(): Promise<void> {
    this.isLoadingPlugins = true;
    const savedKeys: string[] = await PreferencesStore.getInstance().loadPushedDownloadKeys();
    this.addedUrls = savedKeys;
    this.plugins = await this.service.fetchSearchPlugins();
    this.serverTorrents = await this.service.fetchTorrentList();
    if (this.selectedPluginScope !== 'enabled') {
      let stillExists: boolean = false;
      for (const p of this.plugins) {
        if (p.name === this.selectedPluginScope && p.enabled) {
          stillExists = true;
          break;
        }
      }
      if (!stillExists) {
        this.selectedPluginScope = 'enabled';
      }
    }
    this.isLoadingPlugins = false;
  }

  private isPluginInstalled(presetId: string): boolean {
    const target: string = presetId.toLowerCase();
    for (const p of this.plugins) {
      if (p.name.toLowerCase() === target || p.fullName.toLowerCase().includes(target)) {
        return true;
      }
    }
    return false;
  }

  private async handleTogglePluginEnabled(plugin: SearchPlugin, enable: boolean): Promise<void> {
    this.triggerHaptic('haptic.effect.soft');
    const ok: boolean = await this.service.enableSearchPlugins([plugin.name], enable);
    if (ok) {
      this.showToast(enable ? `已启用插件「${plugin.fullName || plugin.name}」` : `已禁用插件「${plugin.fullName || plugin.name}」`);
      await this.loadPlugins();
    } else {
      this.showToast('切换插件状态失败');
    }
  }

  private async handleInstallPluginUrl(url: string, displayName: string): Promise<void> {
    const trimmed: string = url.trim();
    if (trimmed.length === 0 || this.installingPluginUrls.includes(trimmed)) {
      return;
    }
    this.triggerHaptic();
    const nextInstalling: string[] = this.installingPluginUrls.slice();
    nextInstalling.push(trimmed);
    this.installingPluginUrls = nextInstalling;

    const ok: boolean = await this.service.installSearchPlugins([trimmed]);
    this.installingPluginUrls = this.installingPluginUrls.filter((u: string) => u !== trimmed);

    if (ok) {
      if (trimmed === this.customPluginUrlInput.trim()) {
        this.customPluginUrlInput = '';
      }
      this.showToast(`已提交安装「${displayName}」，正在同步插件…`);
      await this.loadPlugins();
      this.scheduleTimer(() => {
        this.loadPlugins();
      }, 2200);
    } else {
      this.showToast('安装失败，请确认服务端已安装 Python 3 且可访问该链接');
    }
  }

  private async confirmUninstallPlugin(): Promise<void> {
    const target: SearchPlugin | null = this.pendingUninstallPlugin;
    this.pendingUninstallPlugin = null;
    if (target === null) {
      return;
    }
    this.triggerHaptic();
    const ok: boolean = await this.service.uninstallSearchPlugins([target.name]);
    if (ok) {
      this.showToast(`已卸载插件「${target.fullName || target.name}」`);
      await this.loadPlugins();
    } else {
      this.showToast('卸载插件失败');
    }
  }

  private async handleUpdateAllPlugins(): Promise<void> {
    if (this.isUpdatingPlugins) {
      return;
    }
    this.triggerHaptic();
    this.isUpdatingPlugins = true;
    const ok: boolean = await this.service.updateSearchPlugins();
    this.isUpdatingPlugins = false;
    if (ok) {
      this.showToast('已请求服务端检查更新全部插件');
      this.scheduleTimer(() => {
        this.loadPlugins();
      }, 2000);
    } else {
      this.showToast('检查更新失败');
    }
  }

  private async pasteCustomPluginUrl(): Promise<void> {
    this.triggerHaptic('haptic.effect.soft');
    try {
      const sysPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      const data: pasteboard.PasteData = await sysPasteboard.getData();
      const text: string = data.getPrimaryText().trim();
      if (text.length > 0) {
        this.customPluginUrlInput = text;
        this.showToast('已粘贴插件地址');
      } else {
        this.showToast('剪贴板为空');
      }
    } catch (_err) {
      this.showToast('读取剪贴板失败');
    }
  }

  private async scanPluginQrCode(): Promise<void> {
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
        this.customPluginUrlInput = scanned;
        this.showToast('已扫码填入插件地址');
      }
    } catch (_err) {
      // Cancelled
    }
  }

  private stopAndCleanupSearch(): void {
    if (this.pollTimer !== -1) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
    if (this.activeSearchId >= 0) {
      const idToDelete: number = this.activeSearchId;
      this.activeSearchId = -1;
      this.service.deleteSearch(idToDelete);
    }
    this.isSearching = false;
  }

  private recordRecentKeyword(query: string): void {
    const next: string[] = [query];
    for (const k of this.recentKeywords) {
      if (k !== query && next.length < 6) {
        next.push(k);
      }
    }
    this.recentKeywords = next;
  }

  private sortResultsList(list: SearchResultItem[]): SearchResultItem[] {
    const sorted: SearchResultItem[] = list.slice();
    if (this.sortMode === 1) {
      sorted.sort((a: SearchResultItem, b: SearchResultItem) => b.fileSize - a.fileSize);
    } else if (this.sortMode === 2) {
      sorted.sort((a: SearchResultItem, b: SearchResultItem) => b.nbLeechers - a.nbLeechers);
    } else {
      sorted.sort((a: SearchResultItem, b: SearchResultItem) => b.nbSeeders - a.nbSeeders);
    }
    return sorted;
  }

  private applySortMode(mode: number): void {
    if (this.sortMode === mode) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.sortMode = mode;
    if (this.results.length > 0) {
      this.results = this.sortResultsList(this.results);
    }
  }

  private async handleStartSearch(): Promise<void> {
    const query: string = this.keyword.trim();
    if (query.length === 0) {
      return;
    }
    if (this.getEnabledPluginCount() === 0) {
      this.showToast('请先安装并启用至少一个搜索插件');
      this.pluginSheetTab = this.plugins.length === 0 ? 1 : 0;
      this.showPluginsSheet = true;
      return;
    }
    this.triggerHaptic();
    this.searchIconTick += 1;
    this.recordRecentKeyword(query);
    this.stopAndCleanupSearch();
    this.results = [];
    this.actionMessage = '';
    this.showFilterRow = false;
    this.isSearching = true;

    const searchId: number = await this.service.startSearch(query, this.selectedPluginScope, this.selectedCategory);
    if (searchId < 0) {
      this.isSearching = false;
      this.showToast('启动搜索失败，请检查服务端插件状态');
      return;
    }
    this.activeSearchId = searchId;
    await this.pollResultsOnce();
    if (this.isSearching) {
      this.pollTimer = setInterval(() => {
        this.pollResultsOnce();
      }, 1500);
    }
  }

  private async pollResultsOnce(): Promise<void> {
    if (this.activeSearchId < 0) {
      return;
    }
    const page: SearchResultsPage | null = await this.service.fetchSearchResults(this.activeSearchId, 80, 0);
    if (page === null) {
      return;
    }
    this.results = this.sortResultsList(page.results);
    if (page.status === 'Stopped') {
      if (this.pollTimer !== -1) {
        clearInterval(this.pollTimer);
        this.pollTimer = -1;
      }
      this.isSearching = false;
    }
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

  private getItemDownloadStatus(item: SearchResultItem): string {
    const extractedHash: string = this.extractHexHash(item.fileUrl);
    const normalizedName: string = item.fileName.trim().toLowerCase();
    for (const torrent of this.serverTorrents) {
      if (extractedHash.length > 0 && torrent.hash.toLowerCase() === extractedHash) {
        return torrent.isCompleted() ? 'completed' : 'downloading';
      }
      if (normalizedName.length > 0 && torrent.name.trim().toLowerCase() === normalizedName) {
        return torrent.isCompleted() ? 'completed' : 'downloading';
      }
    }
    if (this.addedUrls.includes(item.fileUrl) ||
      (extractedHash.length > 0 && this.addedUrls.includes(extractedHash))) {
      return 'pushed';
    }
    return 'none';
  }

  private getItemActionLabel(status: string): string {
    if (status === 'completed') {
      return '已完成';
    }
    if (status === 'downloading') {
      return '下载中';
    }
    if (status === 'pushed') {
      return '已推送';
    }
    return '下载';
  }

  private getParsedTitle(raw: string): ParsedRssTitle {
    const cached: ParsedRssTitle | undefined = this.titleParseCache.get(raw);
    if (cached !== undefined) {
      return cached;
    }
    const parsed: ParsedRssTitle = RssArticle.parseTitle(raw);
    if (this.titleParseCache.size > 300) {
      this.titleParseCache.clear();
    }
    this.titleParseCache.set(raw, parsed);
    return parsed;
  }

  private getCategoryDisplayName(id: string): string {
    for (const c of this.categories) {
      if (c.id === id) {
        return c.name;
      }
    }
    return '全部';
  }

  private getPluginScopeDisplayName(): string {
    if (this.selectedPluginScope === 'enabled') {
      return '全部插件';
    }
    for (const p of this.plugins) {
      if (p.name === this.selectedPluginScope) {
        return p.fullName.length > 0 ? p.fullName : p.name;
      }
    }
    return this.selectedPluginScope;
  }

  private selectCategoryAndSearch(catId: string): void {
    if (this.selectedCategory === catId) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.selectedCategory = catId;
    if (this.keyword.trim().length > 0 && (this.results.length > 0 || this.isSearching)) {
      this.handleStartSearch();
    }
  }

  private selectPluginScopeAndSearch(scope: string): void {
    if (this.selectedPluginScope === scope) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.selectedPluginScope = scope;
    if (this.keyword.trim().length > 0 && (this.results.length > 0 || this.isSearching)) {
      this.handleStartSearch();
    }
  }

  private async handleDownload(item: SearchResultItem): Promise<void> {
    if (this.getItemDownloadStatus(item) !== 'none' || this.pushingUrls.includes(item.fileUrl)) {
      return;
    }
    if (item.fileUrl.length === 0) {
      this.showToast('该结果缺少有效下载链接');
      return;
    }
    this.triggerHaptic();
    const pushingNext: string[] = this.pushingUrls.slice();
    pushingNext.push(item.fileUrl);
    this.pushingUrls = pushingNext;

    const ok: boolean = await this.service.addTorrent(item.fileUrl);
    this.pushingUrls = this.pushingUrls.filter((u: string) => u !== item.fileUrl);

    if (ok) {
      const next: string[] = this.addedUrls.slice();
      if (!next.includes(item.fileUrl)) {
        next.push(item.fileUrl);
      }
      const extractedHash: string = this.extractHexHash(item.fileUrl);
      if (extractedHash.length > 0 && !next.includes(extractedHash)) {
        next.push(extractedHash);
      }
      this.addedUrls = next;
      await PreferencesStore.getInstance().savePushedDownloadKeys(next);
      this.showToast(`已添加下载：${item.fileName}`);
    } else {
      this.showToast('添加下载失败');
    }
  }

  private getEnabledPluginCount(): number {
    let count: number = 0;
    for (const p of this.plugins) {
      if (p.enabled) {
        count++;
      }
    }
    return count;
  }

  private getEnabledPlugins(): SearchPlugin[] {
    const list: SearchPlugin[] = [];
    for (const p of this.plugins) {
      if (p.enabled) {
        list.push(p);
      }
    }
    return list;
  }

  private extractSiteHost(url: string): string {
    if (url.length === 0) {
      return '';
    }
    let clean: string = url.replace(/^https?:\/\//i, '');
    const slashIdx: number = clean.indexOf('/');
    if (slashIdx > 0) {
      clean = clean.substring(0, slashIdx);
    }
    return clean.replace(/^www\./i, '');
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
            .position({ x: '50%', y: -48 })

          Row()
            .width(190)
            .height(190)
            .borderRadius(95)
            .backgroundColor($r('app.color.dashboard_decor_secondary'))
            .opacity(this.orbPulse ? 0.28 : 0.48)
            .blur(50)
            .position({ x: -46, y: 200 })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)

        // Main content
        Column({ space: 10 }) {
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
              this.triggerHaptic('haptic.effect.soft');
              this.pathStack.pop();
            })

            Column({ space: 1 }) {
              Text('种子搜索')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .letterSpacing(-0.3)
              Text(this.isSearching ? '正在聚合服务端插件结果…' : `已启用 ${this.getEnabledPluginCount()} 个服务端搜索插件`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Row({ space: 5 }) {
              Row()
                .width(7).height(7).borderRadius(3.5)
                .backgroundColor(this.getEnabledPluginCount() > 0 ? $r('app.color.success_color') : $r('app.color.error_color'))
              Text(`插件 ${this.getEnabledPluginCount()}/${this.plugins.length}`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
            }
            .height(32)
            .padding({ left: 11, right: 12 })
            .backgroundColor($r('app.color.glass_bg_elevated'))
            .border({ width: 1, color: $r('app.color.glass_border') })
            .borderRadius(999)
            .visualEffect(
              new hdsEffect.HdsEffectBuilder()
                .pointLight({
                  sourceType: hdsEffect.PointLightSourceType.NONE,
                  illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
                })
                .buildEffect()
            )
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.pluginSheetTab = this.plugins.length === 0 ? 1 : 0;
              this.showPluginsSheet = true;
            })
          }
          .width('100%')
          .opacity(this.headerOpacity)
          .translate({ y: this.headerOffsetY })

          // Frosted Glass Search Capsule
          Row({ space: 8 }) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(16)
                .fontColor([$r('app.color.accent_color')])
                .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.searchIconTick)

              TextInput({ placeholder: '输入关键词搜索全网种子…', text: this.keyword })
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .fontColor($r('app.color.text_primary'))
                .placeholderColor($r('app.color.text_hint'))
                .caretColor($r('app.color.accent_color'))
                .backgroundColor(Color.Transparent)
                .padding({ left: 0, right: 0 })
                .onChange((v: string) => { this.keyword = v; })
                .onSubmit(() => { this.handleStartSearch(); })

              if (this.keyword.length > 0) {
                SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                  .fontSize(16)
                  .fontColor([$r('app.color.text_hint')])
                  .onClick(() => {
                    this.keyword = '';
                  })
              }
            }
            .layoutWeight(1)
            .height(46)
            .padding({ left: 14, right: 12 })
            .backgroundColor($r('app.color.card_background'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(999)
            .shadow({ radius: 10, color: $r('app.color.dashboard_shadow'), offsetY: 3 })

            Button(this.isSearching ? '停止' : '搜索')
              .height(46)
              .padding({ left: 18, right: 18 })
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.tab_active_fg'))
              .backgroundColor(this.isSearching ? $r('app.color.error_color') : $r('app.color.accent_color'))
              .borderRadius(999)
              .shadow({ radius: 12, color: this.isSearching ? '#33DC2626' : '#380A59F7', offsetY: 4 })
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
                if (this.isSearching) {
                  this.triggerHaptic();
                  this.stopAndCleanupSearch();
                } else {
                  this.handleStartSearch();
                }
              })
          }
          .width('100%')
          .opacity(this.searchBarOpacity)
          .translate({ y: this.searchBarOffsetY })

          // Native List for Category Strip, Plugin Scope, Sort Bar & Search Results
          List({ space: 10, scroller: this.resultListScroller }) {
            // Collapsible Category + Plugin Scope filters (always left-aligned, auto re-search on change!)
            if (this.results.length === 0 || this.showFilterRow) {
              ListItem() {
                Scroll() {
                  Row({ space: 6 }) {
                    ForEach(this.categories, (cat: SearchCategory) => {
                      Text(cat.name)
                        .fontSize(12)
                        .fontWeight(this.selectedCategory === cat.id ? FontWeight.Bold : FontWeight.Medium)
                        .fontColor(this.selectedCategory === cat.id ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
                        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                        .backgroundColor(this.selectedCategory === cat.id ? $r('app.color.accent_color') : $r('app.color.card_background'))
                        .border({
                          width: 1,
                          color: this.selectedCategory === cat.id ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
                        })
                        .borderRadius(999)
                        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                        .onClick(() => {
                          this.selectCategoryAndSearch(cat.id);
                        })
                    }, (cat: SearchCategory) => cat.id)
                  }
                }
                .align(Alignment.Start)
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
              }

              if (this.getEnabledPlugins().length >= 2) {
                ListItem() {
                  Scroll() {
                    Row({ space: 6 }) {
                      Text('全部插件')
                        .fontSize(11)
                        .fontWeight(this.selectedPluginScope === 'enabled' ? FontWeight.Bold : FontWeight.Medium)
                        .fontColor(this.selectedPluginScope === 'enabled' ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .backgroundColor(this.selectedPluginScope === 'enabled' ? $r('app.color.dashboard_surface_info') : $r('app.color.card_background'))
                        .border({ width: 1, color: this.selectedPluginScope === 'enabled' ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
                        .borderRadius(999)
                        .onClick(() => {
                          this.selectPluginScopeAndSearch('enabled');
                        })

                      ForEach(this.getEnabledPlugins(), (p: SearchPlugin) => {
                        Text(p.fullName.length > 0 ? p.fullName : p.name)
                          .fontSize(11)
                          .fontWeight(this.selectedPluginScope === p.name ? FontWeight.Bold : FontWeight.Medium)
                          .fontColor(this.selectedPluginScope === p.name ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                          .backgroundColor(this.selectedPluginScope === p.name ? $r('app.color.dashboard_surface_info') : $r('app.color.card_background'))
                          .border({ width: 1, color: this.selectedPluginScope === p.name ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
                          .borderRadius(999)
                          .onClick(() => {
                            this.selectPluginScopeAndSearch(p.name);
                          })
                      }, (p: SearchPlugin) => p.name)
                    }
                  }
                  .align(Alignment.Start)
                  .scrollable(ScrollDirection.Horizontal)
                  .scrollBar(BarState.Off)
                  .width('100%')
                }
              }
            }

            // Sort bar + Filter collapse toggle when results exist
            if (this.results.length > 0) {
              ListItem() {
                Row({ space: 6 }) {
                  Row({ space: 4 }) {
                    if (this.isSearching) {
                      LoadingProgress().width(12).height(12).color($r('app.color.accent_color'))
                    }
                    Text(`${this.results.length} 条`)
                      .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
                  }

                  Row({ space: 3 }) {
                    SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
                      .fontSize(11)
                      .fontColor([this.showFilterRow || this.selectedCategory !== 'all' || this.selectedPluginScope !== 'enabled'
                        ? $r('app.color.accent_color') : $r('app.color.text_secondary')])
                    Text(this.selectedCategory !== 'all' || this.selectedPluginScope !== 'enabled'
                      ? `${this.getCategoryDisplayName(this.selectedCategory)}·${this.getPluginScopeDisplayName()}`
                      : (this.showFilterRow ? '收起筛选' : '筛选'))
                      .fontSize(11).fontWeight(FontWeight.Medium)
                      .fontColor(this.showFilterRow || this.selectedCategory !== 'all' || this.selectedPluginScope !== 'enabled'
                        ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      .constraintSize({ maxWidth: 96 })
                  }
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(this.showFilterRow ? $r('app.color.dashboard_surface_info') : $r('app.color.card_background'))
                  .border({ width: 1, color: this.showFilterRow ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
                  .borderRadius(999)
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                  .onClick(() => {
                    this.triggerHaptic('haptic.effect.soft');
                    this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
                      this.showFilterRow = !this.showFilterRow;
                    });
                  })

                  Blank()
                  this.sortChip('做种', 0)
                  this.sortChip('体积', 1)
                  this.sortChip('下载', 2)
                }
                .width('100%')
                .padding({ left: 2, right: 2 })
              }
            }

            if (this.isSearching && this.results.length === 0) {
              ListItem() {
                Column({ space: 12 }) {
                  LoadingProgress().width(32).height(32).color($r('app.color.accent_color'))
                  Text('正在通过服务端插件全网检索…')
                    .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
                }
                .width('100%').padding({ top: 52, bottom: 52 })
                .backgroundColor($r('app.color.card_background'))
                .border({ width: 1, color: $r('app.color.dashboard_border') })
                .borderRadius(22)
                .alignItems(HorizontalAlign.Center)
              }
            } else if (this.results.length === 0) {
              ListItem() {
                Column({ space: 12 }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.magnifyingglass'))
                      .fontSize(26)
                      .fontColor([$r('app.color.accent_color')])
                      .symbolEffect(new PulseSymbolEffect(), true)
                  }
                  .width(56).height(56).borderRadius(28)
                  .backgroundColor($r('app.color.dashboard_surface_info'))
                  .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)

                  Text(this.plugins.length === 0 ? '服务端尚未安装搜索插件' : '输入关键词开始全网搜种')
                    .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))

                  Text(this.plugins.length === 0
                    ? '内置精选开源插件库，支持一键远程安装到 qBittorrent 服务端（需服务端具备 Python 3 环境）'
                    : '聚合服务端已启用插件，默认按做种数降序，支持左滑一键推送下载')
                    .fontSize(12).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)

                  if (this.plugins.length === 0) {
                    Button('+ 一键安装搜索插件')
                      .height(42)
                      .padding({ left: 20, right: 20 })
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor($r('app.color.tab_active_fg'))
                      .backgroundColor($r('app.color.accent_color'))
                      .borderRadius(999)
                      .shadow({ radius: 12, color: '#380A59F7', offsetY: 4 })
                      .margin({ top: 4 })
                      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
                      .onClick(() => {
                        this.triggerHaptic();
                        this.pluginSheetTab = 1;
                        this.showPluginsSheet = true;
                      })
                  } else {
                    Column({ space: 8 }) {
                      Text(this.recentKeywords.length > 0 ? '最近搜索' : '快捷尝试')
                        .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_hint'))

                      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
                        ForEach(this.recentKeywords.length > 0 ? this.recentKeywords : this.quickKeywords, (kw: string) => {
                          Text(kw)
                            .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                            .backgroundColor($r('app.color.dashboard_surface_info'))
                            .borderRadius(999)
                            .margin({ right: 6, bottom: 6 })
                            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                            .onClick(() => {
                              this.keyword = kw;
                              this.handleStartSearch();
                            })
                        }, (kw: string) => kw)
                      }
                      .width('100%')
                    }
                    .width('100%')
                    .padding({ top: 6 })
                    .alignItems(HorizontalAlign.Center)
                  }
                }
                .width('100%').padding(26)
                .backgroundColor($r('app.color.card_background'))
                .border({ width: 1, color: $r('app.color.dashboard_border') })
                .borderRadius(22)
                .alignItems(HorizontalAlign.Center)
              }
            } else {
              ForEach(this.results, (item: SearchResultItem, idx?: number) => {
                ListItem() {
                  this.searchResultCard(item, this.getParsedTitle(item.fileName))
                }
                .swipeAction({
                  end: this.getItemDownloadStatus(item) === 'none' ? {
                    builder: () => {
                      this.resultSwipeActions(item);
                    }
                  } : undefined
                })
              }, (item: SearchResultItem, idx?: number) => `${idx ?? 0}_${item.fileName}_${item.fileSize}`)

              ListItem() {
                Row().height(36)
              }
            }
          }
          .width('100%')
          .layoutWeight(1)
          .cachedCount(6)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onScrollIndex((start: number) => {
            const shouldShow: boolean = start >= 3;
            if (this.showBackToTop !== shouldShow) {
              this.showBackToTop = shouldShow;
            }
          })
          .opacity(this.contentOpacity)
          .translate({ y: this.contentOffsetY })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: this.topAvoidHeight + 10 })
        .blur(this.hasAnyModalOpen() ? 16 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })

        // Floating back-to-top glass button
        if (this.showBackToTop && !this.hasAnyModalOpen()) {
          Row() {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(18)
                .fontColor([$r('app.color.text_primary')])
                .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.backTopIconTick)
            }
            .width(44).height(44).borderRadius(22)
            .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
            .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
              colorMode: ThemeColorMode.SYSTEM,
              adaptiveColor: AdaptiveColor.DEFAULT,
              scale: 1.0
            })
            .backgroundColor($r('app.color.glass_bg_elevated'))
            .border({ width: 1, color: $r('app.color.glass_border') })
            .shadow({ radius: 18, color: '#240F1729', offsetY: 6 })
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.backTopIconTick += 1;
              this.resultListScroller.scrollToIndex(0, true);
            })
          }
          .width('100%').justifyContent(FlexAlign.End)
          .padding({ right: 20, bottom: 28 })
          .hitTestBehavior(HitTestMode.Transparent)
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

        // Plugin Manager & Catalog Sheet
        if (this.showPluginsSheet) {
          this.pluginsSheet()
        }

        // Uninstall Plugin Confirm Dialog
        if (this.pendingUninstallPlugin !== null) {
          this.uninstallPluginConfirmDialog()
        }
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.page_background'))
    .onReady((context: NavDestinationContext) => {
      this.pathStack = context.pathStack;
    })
  }

  @Builder
  private resultSwipeActions(item: SearchResultItem) {
    Row() {
      Column({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.arrow_down_circle'))
          .fontSize(16).fontColor([$r('app.color.tab_active_fg')])
        Text('下载').fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
      }
      .width(64).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .backgroundColor($r('app.color.accent_color'))
      .borderRadius(16)
      .onClick(() => {
        this.handleDownload(item);
      })
    }
    .padding({ left: 8 })
  }

  @Builder
  private searchResultCard(item: SearchResultItem, parsed: ParsedRssTitle) {
    Column({ space: 8 }) {
      Text(this.expandedResultKey === item.fileUrl ? item.fileName : parsed.cleanTitle)
        .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        .maxLines(this.expandedResultKey === item.fileUrl ? 8 : 2)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')

      if (parsed.group.length > 0 || parsed.resolution.length > 0 || parsed.language.length > 0 ||
        parsed.codec.length > 0 || this.extractSiteHost(item.siteUrl).length > 0) {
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
          if (this.extractSiteHost(item.siteUrl).length > 0) {
            Text(this.extractSiteHost(item.siteUrl))
              .fontSize(10).fontColor($r('app.color.text_hint'))
              .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
              .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(7)
              .margin({ right: 5, bottom: 4 })
          }
        }
        .width('100%')
      }

      Row({ space: 6 }) {
        Text(FormatUtils.formatFileSize(item.fileSize))
          .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
          .padding({ left: 8, right: 8, top: 3.5, bottom: 3.5 })
          .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(8)

        Text(`↑ ${item.nbSeeders}`)
          .fontSize(11).fontWeight(FontWeight.Bold).fontColor($r('app.color.success_color'))
          .padding({ left: 8, right: 8, top: 3.5, bottom: 3.5 })
          .backgroundColor($r('app.color.dashboard_surface_success')).borderRadius(8)

        Text(`↓ ${item.nbLeechers}`)
          .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
          .padding({ left: 8, right: 8, top: 3.5, bottom: 3.5 })
          .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(8)

        Blank()

        Row({ space: 4 }) {
          if (this.pushingUrls.includes(item.fileUrl)) {
            LoadingProgress().width(12).height(12).color($r('app.color.tab_active_fg'))
            Text('添加中…').fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.tab_active_fg'))
          } else {
            SymbolGlyph(this.getItemDownloadStatus(item) === 'none'
              ? $r('sys.symbol.arrow_down_circle')
              : (this.getItemDownloadStatus(item) === 'downloading'
                ? $r('sys.symbol.arrow_down') : $r('sys.symbol.checkmark')))
              .fontSize(13)
              .fontColor([this.getItemDownloadStatus(item) === 'none'
                ? $r('app.color.tab_active_fg')
                : (this.getItemDownloadStatus(item) === 'downloading'
                  ? $r('app.color.accent_color') : $r('app.color.success_color'))])
            Text(this.getItemActionLabel(this.getItemDownloadStatus(item)))
              .fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(this.getItemDownloadStatus(item) === 'none'
                ? $r('app.color.tab_active_fg')
                : (this.getItemDownloadStatus(item) === 'downloading'
                  ? $r('app.color.accent_color') : $r('app.color.success_color')))
          }
        }
        .padding({ left: 11, right: 12, top: 5, bottom: 5 })
        .backgroundColor(this.getItemDownloadStatus(item) === 'none'
          ? $r('app.color.accent_color')
          : (this.getItemDownloadStatus(item) === 'downloading'
            ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_success')))
        .opacity(this.getItemDownloadStatus(item) === 'none' ? 1 : 0.85)
        .borderRadius(999)
        .enabled(this.getItemDownloadStatus(item) === 'none' && !this.pushingUrls.includes(item.fileUrl))
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .onClick(() => { this.handleDownload(item); })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%').padding(15)
    .backgroundColor($r('app.color.card_background'))
    .border({ width: 1, color: this.expandedResultKey === item.fileUrl ? $r('app.color.accent_color') : $r('app.color.dashboard_border') })
    .borderRadius(20)
    .shadow({ radius: 12, color: $r('app.color.dashboard_shadow'), offsetY: 4 })
    .onClick(() => {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
        this.expandedResultKey = this.expandedResultKey === item.fileUrl ? '' : item.fileUrl;
      });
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

  @Builder
  private sortChip(label: string, mode: number) {
    Text(label)
      .fontSize(11)
      .fontWeight(this.sortMode === mode ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.sortMode === mode ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .backgroundColor(this.sortMode === mode ? $r('app.color.accent_color') : $r('app.color.card_background'))
      .border({
        width: 1,
        color: this.sortMode === mode ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
      })
      .borderRadius(999)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick(() => {
        this.applySortMode(mode);
      })
  }

  @Builder
  private pluginsSheet() {
    FloatingBottomSheet({
      onDismiss: () => {
        this.showPluginsSheet = false;
      }
    }) {
      Column({ space: 12 }) {
        // Header
        Row() {
          Column({ space: 2 }) {
            Text('搜索插件中心')
              .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text(`已启用 ${this.getEnabledPluginCount()} / 已安装 ${this.plugins.length} 个`)
              .fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          Row({ space: 6 }) {
            if (this.plugins.length > 0) {
              Text(this.isUpdatingPlugins ? '更新中…' : '检查更新')
                .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                .enabled(!this.isUpdatingPlugins)
                .onClick(() => {
                  this.handleUpdateAllPlugins();
                })
            }
            Text('关闭')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor($r('app.color.modal_input_bg')).borderRadius(999)
              .onClick(() => {
                this.showPluginsSheet = false;
              })
          }
        }
        .width('100%')

        // Dual tab switcher inside Plugin Sheet
        Row({ space: 6 }) {
          Text(`已安装 (${this.plugins.length})`)
            .layoutWeight(1).textAlign(TextAlign.Center).height(34)
            .fontSize(12).fontWeight(this.pluginSheetTab === 0 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.pluginSheetTab === 0 ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
            .backgroundColor(this.pluginSheetTab === 0 ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
            .borderRadius(999)
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.pluginSheetTab = 0;
            })

          Text('安装插件 / 市场')
            .layoutWeight(1).textAlign(TextAlign.Center).height(34)
            .fontSize(12).fontWeight(this.pluginSheetTab === 1 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.pluginSheetTab === 1 ? $r('app.color.tab_active_fg') : $r('app.color.text_secondary'))
            .backgroundColor(this.pluginSheetTab === 1 ? $r('app.color.accent_color') : $r('app.color.modal_input_bg'))
            .borderRadius(999)
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.pluginSheetTab = 1;
            })
        }
        .width('100%')

        if (this.pluginSheetTab === 0) {
          if (this.isLoadingPlugins) {
            Row({ space: 8 }) {
              LoadingProgress().width(20).height(20).color($r('app.color.accent_color'))
              Text('正在同步插件列表…').fontSize(12).fontColor($r('app.color.text_secondary'))
            }.width('100%').justifyContent(FlexAlign.Center).padding({ top: 24, bottom: 24 })
          } else if (this.plugins.length === 0) {
            Column({ space: 10 }) {
              Text('尚未安装任何搜索插件')
                .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text('切换到「安装插件 / 市场」即可一键下发安装到 qBittorrent 服务端')
                .fontSize(12).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
              Button('前往插件市场')
                .height(38).padding({ left: 18, right: 18 }).fontSize(12).fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.tab_active_fg')).backgroundColor($r('app.color.accent_color')).borderRadius(999)
                .onClick(() => {
                  this.triggerHaptic('haptic.effect.soft');
                  this.pluginSheetTab = 1;
                })
            }
            .width('100%').padding({ top: 20, bottom: 20 }).alignItems(HorizontalAlign.Center)
          } else {
            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.plugins, (plugin: SearchPlugin) => {
                  Row({ space: 8 }) {
                    Column({ space: 2 }) {
                      Text(plugin.fullName.length > 0 ? plugin.fullName : plugin.name)
                        .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(`${plugin.name}${plugin.version.length > 0 ? ' · v' + plugin.version : ''}${plugin.supportedCategories.length > 0 ? ' · ' + plugin.supportedCategories.length + ' 分类' : ''}`)
                        .fontSize(11).fontColor($r('app.color.text_secondary'))
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Toggle({ type: ToggleType.Switch, isOn: plugin.enabled })
                      .selectedColor($r('app.color.accent_color'))
                      .onChange((val: boolean) => {
                        if (val !== plugin.enabled) {
                          this.handleTogglePluginEnabled(plugin, val);
                        }
                      })

                    Row() {
                      SymbolGlyph($r('sys.symbol.trash'))
                        .fontSize(14).fontColor([$r('app.color.error_color')])
                    }
                    .width(30).height(30).borderRadius(15)
                    .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
                    .backgroundColor($r('app.color.dashboard_surface_danger'))
                    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
                    .onClick(() => {
                      this.triggerHaptic();
                      this.pendingUninstallPlugin = plugin;
                    })
                  }
                  .width('100%').padding(12)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(14)
                }, (plugin: SearchPlugin) => `${plugin.name}_${plugin.enabled}_${plugin.version}`)
              }
              .width('100%')
            }
            .constraintSize({ maxHeight: 340 })
            .scrollBar(BarState.Off)
          }
        } else {
          // Tab 1: Custom URL Install + Curated Preset Catalog
          Column({ space: 10 }) {
            // Custom .py plugin URL input with PasteButton & ScanKit
            Row({ space: 6 }) {
              TextInput({ placeholder: '输入自定义 .py 插件直链…', text: this.customPluginUrlInput })
                .layoutWeight(1).height(42).fontSize(12)
                .fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
                .backgroundColor($r('app.color.modal_input_bg'))
                .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(12)
                .onChange((v: string) => { this.customPluginUrlInput = v; })

              Button(this.installingPluginUrls.includes(this.customPluginUrlInput.trim()) ? '安装中' : '安装')
                .height(42).padding({ left: 14, right: 14 }).fontSize(12).fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.tab_active_fg'))
                .backgroundColor(this.customPluginUrlInput.trim().length > 0 ? $r('app.color.accent_color') : $r('app.color.text_hint'))
                .borderRadius(12)
                .enabled(this.customPluginUrlInput.trim().length > 0 && !this.installingPluginUrls.includes(this.customPluginUrlInput.trim()))
                .onClick(() => {
                  this.handleInstallPluginUrl(this.customPluginUrlInput, '自定义插件');
                })
            }.width('100%')

            Row({ space: 8 }) {
              PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
                .height(28).fontSize(11).iconSize(11)
                .fontColor($r('app.color.tab_active_fg')).iconColor($r('app.color.tab_active_fg'))
                .backgroundColor($r('app.color.accent_color'))
                .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                  if (result === PasteButtonOnClickResult.SUCCESS) {
                    this.pasteCustomPluginUrl();
                  }
                })

              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.qrcode')).fontSize(12).fontColor([$r('app.color.accent_color')])
                Text('扫码导入').fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
              }
              .height(28).padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
              .onClick(() => { this.scanPluginQrCode(); })

              Blank()
              Text('需服务端具备 Python 3').fontSize(10).fontColor($r('app.color.text_hint'))
            }.width('100%')

            // Preset catalog list
            Scroll() {
              Column({ space: 8 }) {
                ForEach(this.pluginCatalog, (preset: SearchPluginPreset) => {
                  Row({ space: 10 }) {
                    Column({ space: 3 }) {
                      Row({ space: 6 }) {
                        Text(preset.name)
                          .fontSize(13).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                        Text(preset.tag)
                          .fontSize(10).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                          .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(6)
                      }
                      Text(preset.desc)
                        .fontSize(11).fontColor($r('app.color.text_secondary'))
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    if (this.isPluginInstalled(preset.id)) {
                      Row({ space: 3 }) {
                        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(11).fontColor([$r('app.color.success_color')])
                        Text('已安装').fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.success_color'))
                      }
                      .padding({ left: 9, right: 10, top: 5, bottom: 5 })
                      .backgroundColor($r('app.color.dashboard_surface_success')).borderRadius(999)
                    } else if (this.installingPluginUrls.includes(preset.url)) {
                      Row({ space: 4 }) {
                        LoadingProgress().width(12).height(12).color($r('app.color.accent_color'))
                        Text('安装中').fontSize(11).fontColor($r('app.color.accent_color'))
                      }
                      .padding({ left: 9, right: 10, top: 5, bottom: 5 })
                      .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                    } else {
                      Text('安装')
                        .fontSize(11).fontWeight(FontWeight.Bold).fontColor($r('app.color.tab_active_fg'))
                        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                        .backgroundColor($r('app.color.accent_color')).borderRadius(999)
                        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                        .onClick(() => {
                          this.handleInstallPluginUrl(preset.url, preset.name);
                        })
                    }
                  }
                  .width('100%').padding(11)
                  .backgroundColor($r('app.color.modal_input_bg'))
                  .border({ width: 1, color: $r('app.color.dashboard_border_soft') })
                  .borderRadius(14)
                }, (preset: SearchPluginPreset) => `${preset.id}_${this.isPluginInstalled(preset.id)}`)
              }
              .width('100%')
            }
            .constraintSize({ maxHeight: 280 })
            .scrollBar(BarState.Off)
          }
          .width('100%')
        }
      }
      .width('100%')
    }
  }

  @Builder
  private uninstallPluginConfirmDialog() {
    CenterAlertDialog({
      iconResource: $r('sys.symbol.trash'),
      iconColor: $r('app.color.error_color'),
      iconBgColor: $r('app.color.dashboard_surface_danger'),
      onDismiss: () => {
        this.pendingUninstallPlugin = null;
      }
    }) {
      Column({ space: 6 }) {
        Text('卸载搜索插件')
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(`确定要卸载「${this.pendingUninstallPlugin?.fullName || this.pendingUninstallPlugin?.name || ''}」吗？`)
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
          .onClick(() => { this.pendingUninstallPlugin = null; })
        Button('卸载')
          .layoutWeight(1).height(44).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.tab_active_fg'))
          .backgroundColor($r('app.color.error_color'))
          .borderRadius(999)
          .onClick(() => { this.confirmUninstallPlugin(); })
      }
      .width('100%').margin({ top: 4 })
    }
  }
}
