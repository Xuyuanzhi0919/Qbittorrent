import { PageHeading } from '../components/PageHeading';
import { QbittorrentService } from '../service/QbittorrentService';
import { AppService } from './Index';
import pasteboard from '@ohos.pasteboard';
import { picker } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/constants/AppConstants';

@Component
export struct AddTorrentPage {
  private service: QbittorrentService = AppService.getService();
  @StorageLink('guestMode') guestMode: boolean = false;
  @StorageLink('isConnected') isConnected: boolean = false;
  @State torrentUrl: string = '';
  @State savePath: string = '';
  @State category: string = '';
  @State tags: string = '';
  @State startPaused: boolean = false;
  @State isAdding: boolean = false;
  @State resultMessage: string = '';
  @State isSuccess: boolean = false;
  @State selectedFilePath: string = '';
  @State selectedFileName: string = '';
  private pathStack: NavPathStack = new NavPathStack();
  private popTimer: number = -1;

  aboutToAppear(): void {
    const incoming: Object | undefined = AppStorage.get('pendingIncomingUri');
    if (typeof incoming === 'string' && incoming.length > 0) {
      AppStorage.setOrCreate('pendingIncomingUri', '');
      this.applyIncomingUri(incoming);
    }
  }

  private applyIncomingUri(uri: string): void {
    const trimmed: string = uri.trim();
    if (trimmed.startsWith('magnet:') || trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      this.torrentUrl = trimmed;
      this.resultMessage = '已从外部链接自动填入';
      this.isSuccess = true;
      return;
    }
    try {
      this.copyUriToCache(trimmed);
    } catch (err) {
      hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `Incoming file error: ${JSON.stringify(err)}`);
      this.resultMessage = '读取外部种子文件失败';
      this.isSuccess = false;
    }
  }

  private copyUriToCache(sourceUri: string): void {
    const parts: string[] = sourceUri.split('/');
    let rawName: string = parts[parts.length - 1] || 'upload.torrent';
    try {
      rawName = decodeURIComponent(rawName);
    } catch (_e) {
      // keep rawName
    }
    const fileName: string = rawName.includes('.torrent') ? rawName : rawName + '.torrent';
    const cacheDir: string = getContext(this).cacheDir;
    const destPath: string = `${cacheDir}/torrent_upload.torrent`;
    let srcFile: fs.File | null = null;
    let dstFile: fs.File | null = null;
    try {
      srcFile = fs.openSync(sourceUri, fs.OpenMode.READ_ONLY);
      dstFile = fs.openSync(destPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.copyFileSync(srcFile.fd, dstFile.fd);
    } finally {
      if (srcFile !== null) {
        fs.closeSync(srcFile);
      }
      if (dstFile !== null) {
        fs.closeSync(dstFile);
      }
    }
    this.selectedFilePath = destPath;
    this.selectedFileName = fileName;
    this.torrentUrl = '';
    this.resultMessage = `已选择: ${fileName}`;
    this.isSuccess = true;
  }

  aboutToDisappear(): void {
    if (this.popTimer !== -1) {
      clearTimeout(this.popTimer);
      this.popTimer = -1;
    }
    this.cleanupSelectedTempFile();
  }

  private cleanupSelectedTempFile(): void {
    if (this.selectedFilePath.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(this.selectedFilePath);
    } catch (_err) {
      // ignore
    }
  }

  private notifyDownloadListUpdated(): void {
    const currentRefreshValue: Object | undefined = AppStorage.get('torrentListRefreshToken');
    const currentRefreshToken: number = typeof currentRefreshValue === 'number' ? currentRefreshValue : 0;
    AppStorage.setOrCreate('torrentListRefreshToken', currentRefreshToken + 1);

    const currentScrollValue: Object | undefined = AppStorage.get('downloadTabScrollToTopToken');
    const currentScrollToken: number = typeof currentScrollValue === 'number' ? currentScrollValue : 0;
    AppStorage.setOrCreate('downloadTabScrollToTopToken', currentScrollToken + 1);
    AppStorage.setOrCreate('currentTabIndex', 1);
  }

  private async handleAdd(): Promise<void> {
    if (this.guestMode) {
      this.resultMessage = '演示模式不支持添加真实任务';
      this.isSuccess = false;
      return;
    }
    if (!this.isConnected) {
      this.resultMessage = '未连接到服务器，请先配置连接';
      this.isSuccess = false;
      return;
    }
    const hasFile: boolean = this.selectedFilePath.length > 0;
    const hasUrl: boolean = this.torrentUrl.trim().length > 0;

    if (!hasFile && !hasUrl) {
      this.resultMessage = '请输入磁力链接/种子 URL 或选择 .torrent 文件';
      this.isSuccess = false;
      return;
    }

    this.isAdding = true;
    this.resultMessage = '';

    const savePathOpt: string | undefined = this.savePath.trim().length > 0 ? this.savePath.trim() : undefined;
    const categoryOpt: string | undefined = this.category.trim().length > 0 ? this.category.trim() : undefined;
    const tagsOpt: string | undefined = this.tags.trim().length > 0 ? this.tags.trim() : undefined;

    let success: boolean;
    if (hasFile) {
      success = await this.service.addTorrentFile(
        this.selectedFilePath, this.selectedFileName,
        savePathOpt, categoryOpt, tagsOpt, this.startPaused
      );
      if (success) {
        this.cleanupSelectedTempFile();
        this.selectedFilePath = '';
        this.selectedFileName = '';
      }
    } else {
      success = await this.service.addTorrent(
        this.torrentUrl.trim(), savePathOpt, categoryOpt, tagsOpt, this.startPaused
      );
    }

    this.isAdding = false;
    if (success) {
      this.resultMessage = '任务已添加';
      this.isSuccess = true;
      this.notifyDownloadListUpdated();
      if (this.popTimer !== -1) {
        clearTimeout(this.popTimer);
      }
      this.popTimer = setTimeout(() => {
        this.popTimer = -1;
        this.pathStack.pop();
      }, 1000);
    } else {
      this.resultMessage = hasFile ? '文件添加失败，请检查服务器连接' : '添加失败，请检查链接是否有效';
      this.isSuccess = false;
    }
  }

  private async fillFromClipboard(): Promise<void> {
    try {
      const systemPasteboard = pasteboard.getSystemPasteboard();
      const pasteData = await systemPasteboard.getPasteData();
      let clipboardText: string = '';
      const recordCount: number = pasteData.getRecordCount();
      let index: number = 0;
      while (index < recordCount) {
        const record = pasteData.getRecord(index);
        const plainText = record.plainText;
        if (typeof plainText === 'string' && plainText.length > 0) {
          clipboardText = plainText;
          break;
        }
        index += 1;
      }
      if (clipboardText.length === 0) {
        this.resultMessage = '剪贴板没有可用的文本内容';
        this.isSuccess = false;
        return;
      }
      this.torrentUrl = clipboardText;
      this.resultMessage = '已从剪贴板导入';
      this.isSuccess = true;
    } catch (_err) {
      this.resultMessage = '读取剪贴板失败';
      this.isSuccess = false;
    }
  }

  private clearForm(): void {
    this.cleanupSelectedTempFile();
    this.torrentUrl = '';
    this.savePath = '';
    this.category = '';
    this.tags = '';
    this.startPaused = false;
    this.resultMessage = '';
    this.selectedFilePath = '';
    this.selectedFileName = '';
  }

  private async pickTorrentFile(): Promise<void> {
    try {
      const docPicker = new picker.DocumentViewPicker(getContext(this));
      const selectOptions = new picker.DocumentSelectOptions();
      selectOptions.maxSelectNumber = 1;
      const uris: string[] = await docPicker.select(selectOptions);
      if (!uris || uris.length === 0) {
        return;
      }
      this.copyUriToCache(uris[0]);
    } catch (err) {
      hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `File picker error: ${JSON.stringify(err)}`);
      this.resultMessage = '选择文件失败';
      this.isSuccess = false;
    }
  }

  private getServerSummaryText(): string {
    const config = AppService.getConnectionManager().serverConfig;
    if (config === null) {
      return '未连接服务器';
    }
    return `${config.url} · ${config.username}`;
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Scroll() {
          Column({ space: 12 }) {
            PageHeading({ title: '添加种子', onBack: () => { this.pathStack.pop(); } })
            if (this.resultMessage.length > 0) {
              this.resultBanner()
            }
            this.serverSummaryBar()
            this.sourceCard()
            this.locationCard()
            this.startupCard()
          }
          .width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 58, bottom: 98 })
        }
        .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
        this.bottomActionBar()
      }
      .width('100%').height('100%').backgroundColor($r('app.color.page_background'))
    }
    .hideTitleBar(true)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
    .onReady((context: NavDestinationContext) => {
      this.pathStack = context.pathStack;
    })
  }

  @Builder
  private resultBanner() {
    Row() {
      Text(this.resultMessage)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isSuccess ? $r('app.color.success_color') : $r('app.color.error_color'))

      Blank()

      Text('关闭')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.accent_color'))
        .onClick(() => {
          this.resultMessage = '';
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.isSuccess ? $r('app.color.dashboard_surface_success') : $r('app.color.dashboard_surface_danger'))
    .border({
      width: 1,
      color: this.isSuccess ? $r('app.color.success_color') : $r('app.color.error_color')
    })
    .borderRadius(16)
  }

  @Builder
  private serverSummaryBar() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text('目标服务器').fontSize(11).fontColor($r('app.color.text_hint'))
        Text(this.getServerSummaryText()).fontSize(13).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      Text(this.isConnected ? '已连接' : '未连接').fontSize(11)
        .fontColor(this.isConnected ? $r('app.color.success_color') : $r('app.color.error_color'))
        .backgroundColor(this.isConnected ? $r('app.color.success_bg') : $r('app.color.error_bg'))
        .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(99)
    }
    .height(57).padding({ left: 14, right: 14 }).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  private sourceAction(icon: Resource, label: string, action: () => void) {
    Row({ space: 6 }) {
      Image(icon).width(14).height(14)
      Text(label).fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
    }
    .height(34).layoutWeight(1).justifyContent(FlexAlign.Center)
    .borderRadius(14).backgroundColor($r('app.color.dashboard_surface_info')).onClick(action)
  }

  @Builder
  private sourceCard() {
    Column({ space: 12 }) {
      Text('磁力链接 / 种子来源').fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      if (this.selectedFileName.length > 0) {
        Row({ space: 8 }) {
          Text(this.selectedFileName).fontSize(14).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Text('清除').fontSize(12).fontColor($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(99)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 }).onClick(() => {
            this.cleanupSelectedTempFile();
            this.selectedFilePath = '';
            this.selectedFileName = '';
            this.resultMessage = '';
          })
        }
        .height(96).padding(14).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
      } else {
        TextArea({ placeholder: 'magnet:?xt=urn:btih:...', text: this.torrentUrl })
          .height(96).fontSize(13).fontColor($r('app.color.text_primary')).padding(14)
          .backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
          .placeholderColor($r('app.color.text_hint')).border({ width: 1, color: $r('app.color.dashboard_border') })
          .onChange((value: string) => {
            this.torrentUrl = value;
            this.resultMessage = '';
          })
      }
      Row({ space: 10 }) {
        this.sourceAction($r('app.media.tp_clipboard'), '从剪贴板导入', () => {
          this.cleanupSelectedTempFile();
          this.selectedFilePath = '';
          this.selectedFileName = '';
          this.fillFromClipboard();
        })
        this.sourceAction($r('app.media.tp_folder'), '选择 .torrent', () => { this.pickTorrentFile(); })
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(16)
    .backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  private field(label: string, hint: string, value: string, update: (text: string) => void) {
    Column() {
      Text(label).fontSize(11).fontColor($r('app.color.text_secondary'))
      TextInput({ text: value, placeholder: hint }).padding(0).height(21).fontSize(13)
        .fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
        .backgroundColor(Color.Transparent).borderRadius(0).onChange(update)
    }
    .layoutWeight(1).height(53).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
    .padding({ left: 12, right: 12 }).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
  }

  @Builder
  private locationCard() {
    Column({ space: 10 }) {
      Text('存储与归类（可选）').fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      Row() {
        this.field('保存路径（服务端路径）', '留空则使用服务器默认路径', this.savePath, (text: string) => { this.savePath = text; })
      }
      Row({ space: 10 }) {
        this.field('分类', '系统镜像', this.category, (text: string) => { this.category = text; })
        this.field('标签', 'linux, iso', this.tags, (text: string) => { this.tags = text; })
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(16)
    .backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  private startupCard() {
    Row() {
      Column({ space: 3 }) {
        Text('添加后暂停').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text('适合先检查分类和保存路径').fontSize(12).fontColor($r('app.color.text_secondary'))
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      Image(this.startPaused ? $r('app.media.tp_knob') : $r('app.media.tp_knob_off')).width(44).height(26)
    }
    .height(63).padding({ left: 16, right: 16 }).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .accessibilityLevel('yes').accessibilityText('添加后暂停').accessibilityChecked(this.startPaused)
    .onClick(() => { this.startPaused = !this.startPaused; })
  }

  @Builder
  private bottomActionBar() {
    Row({ space: 10 }) {
      Button('清空表单', { type: ButtonType.Normal })
        .height(50).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        .backgroundColor($r('app.color.card_background')).borderRadius(20)
        .border({ width: 1, color: $r('app.color.dashboard_border') }).borderRadius(16)
        .enabled(!this.isAdding).onClick(() => { this.clearForm(); })
      Button(this.isAdding ? '添加中…' : '添加任务', { type: ButtonType.Normal })
        .height(50).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Color.White)
        .backgroundColor($r('app.color.accent_color')).borderRadius(16)
        .enabled(!this.isAdding).onClick(() => { this.handleAdd(); })
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 22 })
    .backgroundColor($r('app.color.page_background'))
  }
}
