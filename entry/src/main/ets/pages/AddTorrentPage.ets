import { PageHeading } from '../components/PageHeading';
import { QbittorrentService } from '../service/QbittorrentService';
import { DownloadTemplate } from '../model/DownloadTemplate';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppService } from './Index';
import pasteboard from '@ohos.pasteboard';
import { picker } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/constants/AppConstants';

@Component
export struct AddTorrentPage {
  private service: QbittorrentService = AppService.getService();
  @StorageLink('isConnected') isConnected: boolean = false;
  @State torrentUrl: string = '';
  @State savePath: string = '';
  @State category: string = '';
  @State tags: string = '';
  @State dlLimitKbsInput: string = '';
  @State upLimitKbsInput: string = '';
  @State ratioLimitInput: string = '';
  @State seedingTimeInput: string = '';
  @State startPaused: boolean = false;
  @State templates: DownloadTemplate[] = [];
  @State selectedTemplateId: string = '';
  @State showSaveTemplateSheet: boolean = false;
  @State templateNameInput: string = '';
  @State showManageTemplatesSheet: boolean = false;
  @State isAdding: boolean = false;
  @State resultMessage: string = '';
  @State isSuccess: boolean = false;
  @State selectedFilePath: string = '';
  @State selectedFileName: string = '';
  private pathStack: NavPathStack = new NavPathStack();
  private popTimer: number = -1;

  aboutToAppear(): void {
    this.loadTemplates();
    const incoming: Object | undefined = AppStorage.get('pendingIncomingUri');
    if (typeof incoming === 'string' && incoming.length > 0) {
      AppStorage.setOrCreate('pendingIncomingUri', '');
      this.applyIncomingUri(incoming);
    }
  }

  private async loadTemplates(): Promise<void> {
    this.templates = await PreferencesStore.getInstance().loadDownloadTemplates();
  }

  private applyTemplate(tpl: DownloadTemplate): void {
    this.selectedTemplateId = tpl.id;
    this.savePath = tpl.savePath;
    this.category = tpl.category;
    this.tags = tpl.tags;
    this.dlLimitKbsInput = tpl.dlLimitKbs > 0 ? tpl.dlLimitKbs.toString() : '';
    this.upLimitKbsInput = tpl.upLimitKbs > 0 ? tpl.upLimitKbs.toString() : '';
    this.ratioLimitInput = tpl.ratioLimit >= 0 ? tpl.ratioLimit.toString() : (tpl.ratioLimit === -1 ? '-1' : '');
    this.seedingTimeInput = tpl.seedingTimeLimit >= 0 ? tpl.seedingTimeLimit.toString() : (tpl.seedingTimeLimit === -1 ? '-1' : '');
    this.startPaused = tpl.startPaused;
    this.resultMessage = `已套用模板「${tpl.name}」`;
    this.isSuccess = true;
  }

  private async handleSaveCurrentAsTemplate(): Promise<void> {
    const name: string = this.templateNameInput.trim();
    if (name.length === 0) {
      return;
    }
    const tpl: DownloadTemplate = new DownloadTemplate(name);
    tpl.savePath = this.savePath.trim();
    tpl.category = this.category.trim();
    tpl.tags = this.tags.trim();
    const dlKbs: number = parseInt(this.dlLimitKbsInput.trim());
    const ulKbs: number = parseInt(this.upLimitKbsInput.trim());
    const ratioVal: number = parseFloat(this.ratioLimitInput.trim());
    const seedMin: number = parseInt(this.seedingTimeInput.trim());
    tpl.dlLimitKbs = !isNaN(dlKbs) && dlKbs > 0 ? dlKbs : 0;
    tpl.upLimitKbs = !isNaN(ulKbs) && ulKbs > 0 ? ulKbs : 0;
    tpl.ratioLimit = !isNaN(ratioVal) ? ratioVal : -2;
    tpl.seedingTimeLimit = !isNaN(seedMin) ? seedMin : -2;
    tpl.startPaused = this.startPaused;

    const next: DownloadTemplate[] = this.templates.slice();
    next.push(tpl);
    await PreferencesStore.getInstance().saveDownloadTemplates(next);
    this.templates = next;
    this.selectedTemplateId = tpl.id;
    this.templateNameInput = '';
    this.showSaveTemplateSheet = false;
    this.resultMessage = `模板「${name}」已保存`;
    this.isSuccess = true;
  }

  private async handleDeleteTemplate(id: string): Promise<void> {
    const next: DownloadTemplate[] = this.templates.filter((t: DownloadTemplate) => t.id !== id);
    await PreferencesStore.getInstance().saveDownloadTemplates(next);
    this.templates = next;
    if (this.selectedTemplateId === id) {
      this.selectedTemplateId = '';
    }
  }

  private getUniqueUrlCount(): number {
    return DownloadTemplate.deduplicateUrls(this.torrentUrl).length;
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
    const dlKbs: number = parseInt(this.dlLimitKbsInput.trim());
    const ulKbs: number = parseInt(this.upLimitKbsInput.trim());
    const dlLimitOpt: number | undefined = !isNaN(dlKbs) && dlKbs > 0 ? dlKbs * 1024 : undefined;
    const upLimitOpt: number | undefined = !isNaN(ulKbs) && ulKbs > 0 ? ulKbs * 1024 : undefined;
    const ratioVal: number = parseFloat(this.ratioLimitInput.trim());
    const ratioOpt: number | undefined = !isNaN(ratioVal) ? ratioVal : undefined;
    const seedMin: number = parseInt(this.seedingTimeInput.trim());
    const seedTimeOpt: number | undefined = !isNaN(seedMin) ? seedMin : undefined;

    let success: boolean;
    let addedCount: number = 1;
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
      const uniqueUrls: string[] = DownloadTemplate.deduplicateUrls(this.torrentUrl);
      addedCount = uniqueUrls.length;
      success = await this.service.addTorrent(
        uniqueUrls.join('\n'),
        savePathOpt,
        categoryOpt,
        tagsOpt,
        this.startPaused,
        dlLimitOpt,
        upLimitOpt,
        ratioOpt,
        seedTimeOpt
      );
    }

    this.isAdding = false;
    if (success) {
      this.resultMessage = addedCount > 1 ? `已批量添加 ${addedCount} 个任务（已自动去重）` : '任务已添加';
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
    this.dlLimitKbsInput = '';
    this.upLimitKbsInput = '';
    this.ratioLimitInput = '';
    this.seedingTimeInput = '';
    this.selectedTemplateId = '';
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
            this.templatesCard()
            this.sourceCard()
            this.locationCard()
            this.startupCard()
          }
          .width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 58, bottom: 98 })
        }
        .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
        this.bottomActionBar()
        if (this.showSaveTemplateSheet) {
          this.saveTemplateSheet()
        }
        if (this.showManageTemplatesSheet) {
          this.manageTemplatesSheet()
        }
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
      Row() {
        Text('磁力链接 / 种子来源').fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        if (this.selectedFileName.length === 0 && this.getUniqueUrlCount() > 1) {
          Text(`批量 ${this.getUniqueUrlCount()} 条 · 自动去重`)
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
        }
      }.width('100%')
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
      Row({ space: 10 }) {
        this.field('下载限速 (KB/s)', '留空不限', this.dlLimitKbsInput, (text: string) => { this.dlLimitKbsInput = text; })
        this.field('上传限速 (KB/s)', '留空不限', this.upLimitKbsInput, (text: string) => { this.upLimitKbsInput = text; })
      }
      Row({ space: 10 }) {
        this.field('分享率上限', '-2全局 / -1不限', this.ratioLimitInput, (text: string) => { this.ratioLimitInput = text; })
        this.field('做种时长 (分钟)', '-2全局 / -1不限', this.seedingTimeInput, (text: string) => { this.seedingTimeInput = text; })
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

  @Builder
  private templatesCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('下载模板').fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        Text('+ 存为模板')
          .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent_color'))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor($r('app.color.dashboard_surface_info')).borderRadius(999)
          .onClick(() => { this.showSaveTemplateSheet = true; })
        if (this.templates.length > 0) {
          Text('管理')
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(999)
            .onClick(() => { this.showManageTemplatesSheet = true; })
        }
      }.width('100%')

      if (this.templates.length === 0) {
        Text('可将常用路径、分类、标签、限速与做种规则保存为模板，下次一键填入')
          .fontSize(12).fontColor($r('app.color.text_hint')).width('100%')
      } else {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.templates, (tpl: DownloadTemplate) => {
              Column({ space: 2 }) {
                Text(tpl.name)
                  .fontSize(12).fontWeight(FontWeight.Bold)
                  .fontColor(this.selectedTemplateId === tpl.id ? Color.White : $r('app.color.text_primary'))
                Text(tpl.getSummary())
                  .fontSize(10)
                  .fontColor(this.selectedTemplateId === tpl.id ? '#E0EAFF' : $r('app.color.text_secondary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .constraintSize({ maxWidth: 180 })
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor(this.selectedTemplateId === tpl.id
                ? $r('app.color.accent_color')
                : $r('app.color.dashboard_surface_soft'))
              .borderRadius(12)
              .onClick(() => { this.applyTemplate(tpl); })
            }, (tpl: DownloadTemplate) => tpl.id)
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }
    }
    .width('100%').padding(14).backgroundColor($r('app.color.card_background')).borderRadius(20)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
  }

  @Builder
  private saveTemplateSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => { this.showSaveTemplateSheet = false; })
      Column({ space: 12 }) {
        Text('保存当前配置为模板').fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
        Text('将保存当前填写的路径、分类、标签、限速、做种规则与暂停开关')
          .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
        TextInput({ placeholder: '模板名称（如：4K 电影 / PT 保种）', text: this.templateNameInput })
          .height(44).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
          .onChange((v: string) => { this.templateNameInput = v; })
        Button('保存模板')
          .width('100%').height(46).fontColor(Color.White).backgroundColor($r('app.color.accent_color')).borderRadius(14)
          .onClick(() => { this.handleSaveCurrentAsTemplate(); })
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 38 }).backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 24, topRight: 24 })
    }
    .width('100%').height('100%')
  }

  @Builder
  private manageTemplatesSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor($r('app.color.dashboard_overlay'))
        .onClick(() => { this.showManageTemplatesSheet = false; })
      Column({ space: 12 }) {
        Row() {
          Text('管理下载模板').fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Blank()
          Text('完成').fontSize(13).fontColor($r('app.color.accent_color'))
            .onClick(() => { this.showManageTemplatesSheet = false; })
        }.width('100%')

        ForEach(this.templates, (tpl: DownloadTemplate) => {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(tpl.name).fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
              Text(tpl.getSummary()).fontSize(11).fontColor($r('app.color.text_secondary'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start).layoutWeight(1)
            Text('删除')
              .fontSize(12).fontColor($r('app.color.error_color'))
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor($r('app.color.dashboard_surface_danger')).borderRadius(999)
              .onClick(() => { this.handleDeleteTemplate(tpl.id); })
          }
          .width('100%').padding(12).backgroundColor($r('app.color.dashboard_surface_soft')).borderRadius(12)
        }, (tpl: DownloadTemplate) => tpl.id)
      }
      .width('100%').padding({ left: 20, right: 20, top: 18, bottom: 38 }).backgroundColor($r('app.color.card_background'))
      .borderRadius({ topLeft: 24, topRight: 24 })
    }
    .width('100%').height('100%')
  }
}
