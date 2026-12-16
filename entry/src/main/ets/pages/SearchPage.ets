import { QbittorrentService } from '../service/QbittorrentService';
import { SearchPlugin, SearchResultItem, SearchResultsPage } from '../model/SearchResult';
import { FormatUtils } from '../common/utils/FormatUtils';
import { AppService } from './Index';

@Component
export struct SearchPage {
  private service: QbittorrentService = AppService.getService();
  @StorageLink('guestMode') guestMode: boolean = false;
  @State keyword: string = '';
  @State plugins: SearchPlugin[] = [];
  @State results: SearchResultItem[] = [];
  @State isSearching: boolean = false;
  @State actionMessage: string = '';
  private activeSearchId: number = -1;
  private pollTimer: number = -1;
  private pathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.loadPlugins();
  }

  aboutToDisappear(): void {
    this.stopAndCleanupSearch();
  }

  private async loadPlugins(): Promise<void> {
    if (this.guestMode) {
      this.actionMessage = '演示模式暂不支持搜索插件';
      return;
    }
    this.plugins = await this.service.fetchSearchPlugins();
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

  private async handleStartSearch(): Promise<void> {
    const query: string = this.keyword.trim();
    if (this.guestMode) {
      this.actionMessage = '演示模式暂不支持搜索插件';
      return;
    }
    if (query.length === 0) {
      return;
    }
    this.stopAndCleanupSearch();
    this.results = [];
    this.actionMessage = '';
    this.isSearching = true;

    const searchId: number = await this.service.startSearch(query);
    if (searchId < 0) {
      this.isSearching = false;
      this.actionMessage = '启动搜索失败，请确认服务端已安装并启用搜索插件';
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
    const page: SearchResultsPage | null = await this.service.fetchSearchResults(this.activeSearchId, 60, 0);
    if (page === null) {
      return;
    }
    const sorted: SearchResultItem[] = page.results.slice();
    sorted.sort((a: SearchResultItem, b: SearchResultItem) => b.nbSeeders - a.nbSeeders);
    this.results = sorted;
    if (page.status === 'Stopped') {
      if (this.pollTimer !== -1) {
        clearInterval(this.pollTimer);
        this.pollTimer = -1;
      }
      this.isSearching = false;
    }
  }

  private async handleDownload(item: SearchResultItem): Promise<void> {
    if (item.fileUrl.length === 0) {
      this.actionMessage = '该结果缺少有效下载链接';
      return;
    }
    const ok: boolean = await this.service.addTorrent(item.fileUrl);
    this.actionMessage = ok ? `已添加下载：${item.fileName}` : '添加下载失败';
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

  build() {
    NavDestination() {
      Column({ space: 12 }) {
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

          Text('种子搜索')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))

          Blank()

          Text(`插件 ${this.getEnabledPluginCount()}/${this.plugins.length}`)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')

        Row({ space: 8 }) {
          TextInput({ placeholder: '输入关键词搜索全网种子…', text: this.keyword })
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .backgroundColor($r('app.color.card_background'))
            .borderRadius(14)
            .padding({ left: 14, right: 14 })
            .onChange((v: string) => { this.keyword = v; })
            .onSubmit(() => { this.handleStartSearch(); })

          Button(this.isSearching ? '停止' : '搜索')
            .height(44)
            .fontSize(13)
            .fontColor('#FFFFFF')
            .backgroundColor(this.isSearching ? $r('app.color.error_color') : $r('app.color.accent_color'))
            .borderRadius(14)
            .onClick(() => {
              if (this.isSearching) {
                this.stopAndCleanupSearch();
              } else {
                this.handleStartSearch();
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

        Scroll() {
          Column({ space: 8 }) {
            if (this.isSearching && this.results.length === 0) {
              Row({ space: 8 }) {
                LoadingProgress().width(20).height(20).color($r('app.color.accent_color'))
                Text('正在通过服务端插件搜索...').fontSize(13).fontColor($r('app.color.text_secondary'))
              }.padding(28)
            } else if (this.results.length === 0) {
              Column({ space: 6 }) {
                Text(this.plugins.length === 0 ? '服务端尚未安装搜索插件' : '输入关键词开始搜索')
                  .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                Text('搜索结果按做种数降序排列，支持一键推送到 qBittorrent')
                  .fontSize(12).fontColor($r('app.color.text_secondary'))
              }
              .width('100%').padding(28).backgroundColor($r('app.color.card_background')).borderRadius(20).alignItems(HorizontalAlign.Center)
            } else {
              ForEach(this.results, (item: SearchResultItem, idx?: number) => {
                Column({ space: 6 }) {
                  Text(item.fileName)
                    .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                  Row({ space: 10 }) {
                    Text(FormatUtils.formatFileSize(item.fileSize))
                      .fontSize(12).fontColor($r('app.color.text_secondary'))
                    Text(`做种 ${item.nbSeeders}`)
                      .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.success_color'))
                    Text(`下载 ${item.nbLeechers}`)
                      .fontSize(12).fontColor($r('app.color.text_secondary'))
                    Blank()
                    Text('下载')
                      .fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
                      .onClick(() => { this.handleDownload(item); })
                  }.width('100%')
                }
                .width('100%').padding(14).backgroundColor($r('app.color.card_background')).borderRadius(16)
              }, (item: SearchResultItem, idx?: number) => `${idx ?? 0}_${item.fileName}`)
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
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.page_background'))
    .onReady((context: NavDestinationContext) => {
      this.pathStack = context.pathStack;
    })
  }
}
