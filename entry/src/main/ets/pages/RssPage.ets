import { QbittorrentService } from '../service/QbittorrentService';
import { RssFeed, RssArticle } from '../model/RssFeed';
import { RssRule } from '../model/RssRule';
import { AppService } from './Index';

@Component
export struct RssPage {
  private service: QbittorrentService = AppService.getService();
  @State activeTab: number = 0; // 0 = 订阅源, 1 = 自动下载规则
  @State feeds: RssFeed[] = [];
  @State rules: RssRule[] = [];
  @State categories: string[] = [];
  @State selectedFeedIndex: number = 0;
  @State isLoading: boolean = false;
  @State actionMessage: string = '';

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

  private pathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.loadAll();
  }

  private async loadAll(): Promise<void> {
    this.isLoading = true;
    const feedsResult: RssFeed[] = await this.service.fetchRssFeeds(true);
    const rulesResult: RssRule[] = await this.service.fetchRssRules();
    const catsResult: string[] = await this.service.fetchCategories();
    this.feeds = feedsResult;
    this.rules = rulesResult;
    this.categories = catsResult;
    if (this.selectedFeedIndex >= this.feeds.length) {
      this.selectedFeedIndex = 0;
    }
    this.isLoading = false;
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
    this.isSubmitting = true;
    const ok: boolean = await this.service.addRssFeed(url, this.feedNameInput.trim());
    this.isSubmitting = false;
    this.showAddFeedSheet = false;
    if (ok) {
      this.feedUrlInput = '';
      this.feedNameInput = '';
      this.actionMessage = 'RSS 订阅已添加';
      await this.loadFeeds();
    } else {
      this.actionMessage = '添加订阅失败，请检查 URL';
    }
  }

  private async handleRefreshFeed(feed: RssFeed): Promise<void> {
    const ok: boolean = await this.service.refreshRssItem(feed.path);
    this.actionMessage = ok ? '已请求刷新订阅' : '刷新失败';
    if (ok) {
      await this.loadFeeds();
    }
  }

  private async handleDeleteFeed(feed: RssFeed): Promise<void> {
    const ok: boolean = await this.service.removeRssItem(feed.path);
    this.actionMessage = ok ? '已删除订阅源' : '删除失败';
    if (ok) {
      await this.loadFeeds();
    }
  }

  private async handleDownloadArticle(article: RssArticle): Promise<void> {
    const target: string = article.torrentURL.length > 0 ? article.torrentURL : article.link;
    if (target.length === 0) {
      this.actionMessage = '该条目缺少可用下载链接';
      return;
    }
    const ok: boolean = await this.service.addTorrent(target);
    this.actionMessage = ok ? `已推送下载：${article.title}` : '推送下载失败';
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
      this.actionMessage = '请输入规则名称';
      return;
    }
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
      this.actionMessage = `自动下载规则「${name}」已保存`;
      await this.loadRules();
    } else {
      this.actionMessage = '保存自动下载规则失败';
    }
  }

  private async handleToggleRuleEnabled(rule: RssRule): Promise<void> {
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
      this.actionMessage = updated.enabled ? `已启用规则「${rule.name}」` : `已停用规则「${rule.name}」`;
      await this.loadRules();
    } else {
      this.actionMessage = '更新规则状态失败';
    }
  }

  private async handleDeleteRule(rule: RssRule): Promise<void> {
    const ok: boolean = await this.service.removeRssRule(rule.name);
    this.actionMessage = ok ? `已删除规则「${rule.name}」` : '删除规则失败';
    if (ok) {
      await this.loadRules();
    }
  }

  private async handlePreviewRuleMatches(rule: RssRule): Promise<void> {
    this.previewRuleName = rule.name;
    this.previewArticles = [];
    this.isLoadingPreview = true;
    this.previewArticles = await this.service.fetchRssMatchingArticles(rule.name);
    this.isLoadingPreview = false;
  }

  private getCurrentFeed(): RssFeed | null {
    if (this.feeds.length === 0 || this.selectedFeedIndex < 0 || this.selectedFeedIndex >= this.feeds.length) {
      return null;
    }
    return this.feeds[this.selectedFeedIndex];
  }

  build() {
    NavDestination() {
      Stack() {
        Column({ space: 12 }) {
          Row() {
            Row({ space: 8 }) {
              Row() {
                SymbolGlyph($r('sys.symbol.chevron_left'))
                  .fontSize(17)
                  .fontColor([$r('app.color.text_primary')])
              }
              .width(34).height(34)
              .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
              .backgroundColor($r('app.color.card_background')).borderRadius(17)
              .onClick(() => { this.pathStack.pop(); })

              Text('RSS 自动追更')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
            }

            Blank()

            Text(this.activeTab === 0 ? '+ 添加订阅' : '+ 新建规则')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .backgroundColor($r('app.color.dashboard_surface_info'))
              .borderRadius(999)
              .onClick(() => {
                if (this.activeTab === 0) {
                  this.showAddFeedSheet = true;
                } else {
                  this.openNewRuleSheet();
                }
              })
          }
          .width('100%')

          // Dual-tab segmented switcher
          Row() {
            Row() {
              Text(`订阅源 (${this.feeds.length})`)
                .fontSize(12)
                .fontWeight(this.activeTab === 0 ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.activeTab === 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
            }
            .layoutWeight(1).height(34).justifyContent(FlexAlign.Center).borderRadius(10)
            .backgroundColor(this.activeTab === 0 ? $r('app.color.card_background') : Color.Transparent)
            .onClick(() => { this.activeTab = 0; })

            Row() {
              Text(`自动下载规则 (${this.rules.length})`)
                .fontSize(12)
                .fontWeight(this.activeTab === 1 ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.activeTab === 1 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
            }
            .layoutWeight(1).height(34).justifyContent(FlexAlign.Center).borderRadius(10)
            .backgroundColor(this.activeTab === 1 ? $r('app.color.card_background') : Color.Transparent)
            .onClick(() => { this.activeTab = 1; })
          }
          .width('100%').height(42).padding(4).borderRadius(13)
          .backgroundColor($r('app.color.login_input_background'))

          if (this.actionMessage.length > 0) {
            Row() {
              Text(this.actionMessage).fontSize(12).fontColor($r('app.color.text_primary')).layoutWeight(1)
              Text('关闭').fontSize(11).fontColor($r('app.color.accent_color')).onClick(() => { this.actionMessage = ''; })
            }
            .width('100%').padding(10).backgroundColor($r('app.color.card_background')).borderRadius(12)
          }

          if (this.activeTab === 0) {
            this.feedsTabContent()
          } else {
            this.rulesTabContent()
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 52 })
        .backgroundColor($r('app.color.page_background'))

        if (this.showAddFeedSheet) {
          this.addFeedSheet()
        }
        if (this.showRuleEditorSheet) {
          this.ruleEditorSheet()
        }
        if (this.previewRuleName.length > 0) {
          this.matchingPreviewSheet()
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
  private feedsTabContent() {
    Column({ space: 10 }) {
      if (this.feeds.length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.feeds, (feed: RssFeed, idx?: number) => {
              Text(feed.name)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.selectedFeedIndex === (idx ?? 0) ? '#FFFFFF' : $r('app.color.text_primary'))
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .backgroundColor(this.selectedFeedIndex === (idx ?? 0) ? $r('app.color.accent_color') : $r('app.color.card_background'))
                .borderRadius(999)
                .onClick(() => {
                  this.selectedFeedIndex = idx ?? 0;
                })
            }, (feed: RssFeed) => feed.path)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      Scroll() {
        Column({ space: 10 }) {
          if (this.isLoading) {
            LoadingProgress().width(28).height(28).color($r('app.color.accent_color')).margin({ top: 32 })
          } else if (this.getCurrentFeed() === null) {
            Column({ space: 6 }) {
              Text('暂无 RSS 订阅源')
                .fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
              Text('点击右上角「+ 添加订阅」添加资源站点 RSS 链接')
                .fontSize(12).fontColor($r('app.color.text_secondary'))
            }
            .width('100%').padding(28).backgroundColor($r('app.color.card_background')).borderRadius(20).alignItems(HorizontalAlign.Center)
          } else {
            Row({ space: 8 }) {
              Text(`${(this.getCurrentFeed() as RssFeed).articles.length} 条更新`)
                .fontSize(12).fontColor($r('app.color.text_secondary'))
              Blank()
              Text('刷新')
                .fontSize(12).fontColor($r('app.color.accent_color'))
                .onClick(() => { this.handleRefreshFeed(this.getCurrentFeed() as RssFeed); })
              Text('删除源')
                .fontSize(12).fontColor($r('app.color.error_color'))
                .onClick(() => { this.handleDeleteFeed(this.getCurrentFeed() as RssFeed); })
            }
            .width('100%').padding({ left: 4, right: 4 })

            ForEach((this.getCurrentFeed() as RssFeed).articles, (article: RssArticle, idx?: number) => {
              Column({ space: 6 }) {
                Text(article.title)
                  .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                Row() {
                  Text(article.date)
                    .fontSize(11).fontColor($r('app.color.text_secondary')).layoutWeight(1)
                  Text('推送下载')
                    .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                    .onClick(() => { this.handleDownloadArticle(article); })
                }.width('100%')
              }
              .width('100%').padding(14).backgroundColor($r('app.color.card_background')).borderRadius(16)
            }, (article: RssArticle, idx?: number) => `${idx ?? 0}_${article.id}_${article.title}`)
          }
        }
        .width('100%')
        .padding({ bottom: 32 })
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  private rulesTabContent() {
    Scroll() {
      Column({ space: 10 }) {
        if (this.isLoading) {
          LoadingProgress().width(28).height(28).color($r('app.color.accent_color')).margin({ top: 32 })
        } else if (this.rules.length === 0) {
          Column({ space: 6 }) {
            Text('暂无自动下载规则')
              .fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            Text('支持关键词匹配、剧集过滤、自动分类与指定保存路径')
              .fontSize(12).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
          }
          .width('100%').padding(28).backgroundColor($r('app.color.card_background')).borderRadius(20).alignItems(HorizontalAlign.Center)
        } else {
          ForEach(this.rules, (rule: RssRule) => {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Text(rule.name)
                  .fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                Text(rule.enabled ? '已启用' : '已停用')
                  .fontSize(11).fontWeight(FontWeight.Medium)
                  .fontColor(rule.enabled ? $r('app.color.success_color') : $r('app.color.text_secondary'))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(rule.enabled ? $r('app.color.dashboard_surface_success') : $r('app.color.dashboard_surface_soft'))
                  .borderRadius(999)
                  .onClick(() => { this.handleToggleRuleEnabled(rule); })
              }.width('100%')

              if (rule.mustContain.length > 0) {
                Text(`包含：${rule.mustContain}${rule.useRegex ? '（正则）' : ''}`)
                  .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
              }
              if (rule.mustNotContain.length > 0) {
                Text(`排除：${rule.mustNotContain}`)
                  .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
              }
              if (rule.episodeFilter.length > 0) {
                Text(`剧集过滤：${rule.episodeFilter}`)
                  .fontSize(12).fontColor($r('app.color.accent_color')).width('100%')
              }
              Row({ space: 8 }) {
                Text(`订阅源 ${rule.affectedFeeds.length} 个`)
                  .fontSize(11).fontColor($r('app.color.text_hint'))
                if (rule.assignedCategory.length > 0) {
                  Text(`· 分类 ${rule.assignedCategory}`)
                    .fontSize(11).fontColor($r('app.color.text_hint'))
                }
                if (rule.smartFilter) {
                  Text('· 智能追更')
                    .fontSize(11).fontColor($r('app.color.text_hint'))
                }
              }.width('100%')

              Row({ space: 8 }) {
                Text('预览匹配')
                  .fontSize(12).fontColor($r('app.color.accent_color'))
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                  .onClick(() => { this.handlePreviewRuleMatches(rule); })
                Text('编辑')
                  .fontSize(12).fontColor($r('app.color.text_primary'))
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(999)
                  .onClick(() => { this.openEditRuleSheet(rule); })
                Blank()
                Text('删除')
                  .fontSize(12).fontColor($r('app.color.error_color'))
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
                  .onClick(() => { this.handleDeleteRule(rule); })
              }.width('100%').padding({ top: 2 })
            }
            .width('100%').padding(14).backgroundColor($r('app.color.card_background')).borderRadius(16)
          }, (rule: RssRule) => `${rule.name}_${rule.enabled}_${rule.mustContain}_${rule.assignedCategory}`)
        }
      }
      .width('100%').padding({ bottom: 32 })
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  private addFeedSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => { if (!this.isSubmitting) { this.showAddFeedSheet = false; } })
      Column({ space: 12 }) {
        Text('添加 RSS 订阅').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
        TextInput({ placeholder: 'RSS 订阅地址 (https://...)', text: this.feedUrlInput })
          .height(46).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
          .onChange((v: string) => { this.feedUrlInput = v; })
        TextInput({ placeholder: '显示名称（可选）', text: this.feedNameInput })
          .height(46).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
          .onChange((v: string) => { this.feedNameInput = v; })
        Button(this.isSubmitting ? '添加中...' : '确认添加')
          .width('100%').height(46).fontColor('#FFFFFF').backgroundColor($r('app.color.accent_color')).borderRadius(14)
          .enabled(!this.isSubmitting)
          .onClick(() => { this.handleAddFeed(); })
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 38 }).backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 24, topRight: 24 })
    }
    .width('100%').height('100%')
  }

  @Builder
  private ruleEditorSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => { if (!this.isSubmitting) { this.showRuleEditorSheet = false; } })
      Column({ space: 12 }) {
        Row() {
          Text(this.editingRuleOriginalName.length > 0 ? '编辑自动下载规则' : '新建自动下载规则')
            .fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('关闭').fontSize(13).fontColor($r('app.color.text_secondary')).onClick(() => {
            if (!this.isSubmitting) {
              this.showRuleEditorSheet = false;
            }
          })
        }.width('100%')

        Scroll() {
          Column({ space: 10 }) {
            TextInput({ placeholder: '规则名称（如：新番 1080P 追更）', text: this.ruleNameInput })
              .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
              .onChange((v: string) => { this.ruleNameInput = v; })

            TextInput({ placeholder: '必须包含关键词（如：1080P 简日）', text: this.ruleMustContain })
              .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
              .onChange((v: string) => { this.ruleMustContain = v; })

            TextInput({ placeholder: '排除关键词（如：720P HEVC）', text: this.ruleMustNotContain })
              .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
              .onChange((v: string) => { this.ruleMustNotContain = v; })

            TextInput({ placeholder: '剧集过滤（如：1x01-24; 可选）', text: this.ruleEpisodeFilter })
              .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
              .onChange((v: string) => { this.ruleEpisodeFilter = v; })

            Row({ space: 8 }) {
              Text(this.ruleUseRegex ? '正则匹配 · 开' : '正则匹配')
                .fontSize(12).fontColor(this.ruleUseRegex ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.ruleUseRegex ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
                .borderRadius(999)
                .onClick(() => { this.ruleUseRegex = !this.ruleUseRegex; })

              Text(this.ruleSmartFilter ? '智能追更 · 开' : '智能追更')
                .fontSize(12).fontColor(this.ruleSmartFilter ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.ruleSmartFilter ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
                .borderRadius(999)
                .onClick(() => { this.ruleSmartFilter = !this.ruleSmartFilter; })

              Text(this.ruleAddPaused ? '添加暂停 · 开' : '添加即下载')
                .fontSize(12).fontColor(this.ruleAddPaused ? $r('app.color.accent_color') : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.ruleAddPaused ? $r('app.color.dashboard_surface_info') : $r('app.color.dashboard_surface_soft'))
                .borderRadius(999)
                .onClick(() => { this.ruleAddPaused = !this.ruleAddPaused; })
            }.width('100%')

            TextInput({ placeholder: '自动分配分类（可选）', text: this.ruleCategory })
              .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
              .onChange((v: string) => { this.ruleCategory = v; })

            if (this.categories.length > 0) {
              Scroll() {
                Row({ space: 6 }) {
                  ForEach(this.categories, (cat: string) => {
                    Text(cat)
                      .fontSize(11)
                      .fontColor(this.ruleCategory === cat ? '#FFFFFF' : $r('app.color.accent_color'))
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
              .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
              .onChange((v: string) => { this.ruleSavePath = v; })

            if (this.feeds.length > 0) {
              Column({ space: 6 }) {
                Text('适用订阅源').fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
                Scroll() {
                  Row({ space: 6 }) {
                    ForEach(this.feeds, (feed: RssFeed) => {
                      Text(feed.name)
                        .fontSize(11)
                        .fontColor(this.ruleAffectedFeeds.includes(feed.url) ? '#FFFFFF' : $r('app.color.text_primary'))
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .backgroundColor(this.ruleAffectedFeeds.includes(feed.url) ? $r('app.color.accent_color') : $r('app.color.dashboard_surface_soft'))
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
        .constraintSize({ maxHeight: 420 })
        .scrollBar(BarState.Off)

        Button(this.isSubmitting ? '保存中...' : '保存规则')
          .width('100%').height(46).fontColor('#FFFFFF').backgroundColor($r('app.color.accent_color')).borderRadius(14)
          .enabled(!this.isSubmitting)
          .onClick(() => { this.handleSaveRule(); })
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 38 }).backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 24, topRight: 24 })
    }
    .width('100%').height('100%')
  }

  @Builder
  private matchingPreviewSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => { this.previewRuleName = ''; })
      Column({ space: 12 }) {
        Row() {
          Text(`匹配预览：${this.previewRuleName}`)
            .fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('关闭').fontSize(13).fontColor($r('app.color.text_secondary')).onClick(() => { this.previewRuleName = ''; })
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
                  .width('100%').padding(10).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(10)
              }, (title: string, idx?: number) => `${idx ?? 0}_${title}`)
            }.width('100%')
          }
          .constraintSize({ maxHeight: 320 }).scrollBar(BarState.Off)
        }
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 38 }).backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 24, topRight: 24 })
    }
    .width('100%').height('100%')
  }
}
