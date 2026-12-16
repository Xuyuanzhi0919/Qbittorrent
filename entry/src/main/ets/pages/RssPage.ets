import { QbittorrentService } from '../service/QbittorrentService';
import { RssFeed, RssArticle } from '../model/RssFeed';
import { AppService } from './Index';

@Component
export struct RssPage {
  private service: QbittorrentService = AppService.getService();
  @StorageLink('guestMode') guestMode: boolean = false;
  @State feeds: RssFeed[] = [];
  @State selectedFeedIndex: number = 0;
  @State isLoading: boolean = false;
  @State actionMessage: string = '';
  @State showAddSheet: boolean = false;
  @State feedUrlInput: string = '';
  @State feedNameInput: string = '';
  @State isSubmitting: boolean = false;
  private pathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.loadFeeds();
  }

  private async loadFeeds(): Promise<void> {
    if (this.guestMode) {
      this.actionMessage = '演示模式暂不支持 RSS 订阅';
      return;
    }
    this.isLoading = true;
    this.feeds = await this.service.fetchRssFeeds(true);
    if (this.selectedFeedIndex >= this.feeds.length) {
      this.selectedFeedIndex = 0;
    }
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
    this.showAddSheet = false;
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

              Text('RSS 订阅')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
            }

            Blank()

            Text('+ 添加订阅')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .backgroundColor($r('app.color.dashboard_surface_info'))
              .borderRadius(999)
              .onClick(() => {
                if (!this.guestMode) {
                  this.showAddSheet = true;
                }
              })
          }
          .width('100%')

          if (this.actionMessage.length > 0) {
            Row() {
              Text(this.actionMessage).fontSize(12).fontColor($r('app.color.text_primary')).layoutWeight(1)
              Text('关闭').fontSize(11).fontColor($r('app.color.accent_color')).onClick(() => { this.actionMessage = ''; })
            }
            .width('100%').padding(10).backgroundColor($r('app.color.card_background')).borderRadius(12)
          }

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
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 52 })
        .backgroundColor($r('app.color.page_background'))

        if (this.showAddSheet) {
          Stack({ alignContent: Alignment.Bottom }) {
            Row().width('100%').height('100%').backgroundColor($r('app.color.dashboard_overlay'))
              .onClick(() => { if (!this.isSubmitting) { this.showAddSheet = false; } })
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
      }
      .width('100%').height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.page_background'))
    .onReady((context: NavDestinationContext) => {
      this.pathStack = context.pathStack;
    })
  }
}
