import { curves } from '@kit.ArkUI';
import { hdsEffect, HdsNavDestination } from '@kit.UIDesignKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { vibrator } from '@kit.SensorServiceKit';
import { picker } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { QbittorrentService } from '../service/QbittorrentService';
import { DownloadTemplate } from '../model/DownloadTemplate';
import { PreferencesStore } from '../store/PreferencesStore';
import { AppConstants } from '../common/constants/AppConstants';
import { AppService } from './Index';

@Component
export struct AddTorrentPage {
  private service: QbittorrentService = AppService.getService();
  @StorageLink('isConnected') isConnected: boolean = false;
  @StorageProp('topAvoidHeight') topAvoidHeight: number = 48;
  @State torrentUrl: string = '';
  @State savePath: string = '';
  @State category: string = '';
  @State tags: string = '';
  @State dlLimitKbsInput: string = '';
  @State upLimitKbsInput: string = '';
  @State ratioLimitInput: string = '';
  @State seedingTimeInput: string = '';
  @State startPaused: boolean = false;
  @State showAdvancedLimits: boolean = false;
  @State templates: DownloadTemplate[] = [];
  @State serverCategories: string[] = [];
  @State serverTags: string[] = [];
  @State selectedTemplateId: string = '';
  @State showSaveTemplateSheet: boolean = false;
  @State templateNameInput: string = '';
  @State showManageTemplatesSheet: boolean = false;
  @State isAdding: boolean = false;
  @State addSucceeded: boolean = false;
  @State resultMessage: string = '';
  @State isSuccess: boolean = false;
  @State selectedFilePath: string = '';
  @State selectedFileName: string = '';

  // Motion & micro-interaction states
  @State urlFocused: boolean = false;
  @State ambientBreath: boolean = false;
  @State contentOpacity: number = 0;
  @State contentOffsetY: number = 16;
  @State ctaPressed: boolean = false;
  @State ctaLightSource: hdsEffect.PointLightSourceType = hdsEffect.PointLightSourceType.NONE;
  @State scanIconTick: number = 0;
  @State fileIconTick: number = 0;

  private pathStack: NavPathStack = new NavPathStack();
  private contentScroller: Scroller = new Scroller();
  private popTimer: number = -1;

  aboutToAppear(): void {
    this.loadInitialOptions();
    this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.82) }, () => {
      this.contentOpacity = 1;
      this.contentOffsetY = 0;
    });
    this.ambientBreath = true;

    const incoming: Object | undefined = AppStorage.get('pendingIncomingUri');
    if (typeof incoming === 'string' && incoming.length > 0) {
      AppStorage.setOrCreate('pendingIncomingUri', '');
      this.applyIncomingUri(incoming);
    }
  }

  aboutToDisappear(): void {
    if (this.popTimer !== -1) {
      clearTimeout(this.popTimer);
      this.popTimer = -1;
    }
    this.cleanupSelectedTempFile();
  }

  private async loadInitialOptions(): Promise<void> {
    this.templates = await PreferencesStore.getInstance().loadDownloadTemplates();
    if (this.isConnected) {
      this.serverCategories = await this.service.fetchCategories();
      this.serverTags = await this.service.fetchTags();
    }
  }

  private triggerHaptic(effectId: string = 'haptic.effect.soft'): void {
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: effectId, count: 1 },
        { usage: 'touch' }
      ).catch((_err: BusinessError) => {
        // Ignore on unsupported hardware
      });
    } catch (_err) {
      // Ignore
    }
  }

  private applyTemplate(tpl: DownloadTemplate): void {
    this.triggerHaptic('haptic.effect.soft');
    this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
      this.selectedTemplateId = tpl.id;
      this.savePath = tpl.savePath;
      this.category = tpl.category;
      this.tags = tpl.tags;
      this.dlLimitKbsInput = tpl.dlLimitKbs > 0 ? tpl.dlLimitKbs.toString() : '';
      this.upLimitKbsInput = tpl.upLimitKbs > 0 ? tpl.upLimitKbs.toString() : '';
      this.ratioLimitInput = tpl.ratioLimit >= 0 ? tpl.ratioLimit.toString() : (tpl.ratioLimit === -1 ? '-1' : '');
      this.seedingTimeInput = tpl.seedingTimeLimit >= 0 ? tpl.seedingTimeLimit.toString() : (tpl.seedingTimeLimit === -1 ? '-1' : '');
      this.startPaused = tpl.startPaused;
      if (tpl.dlLimitKbs > 0 || tpl.upLimitKbs > 0 || tpl.ratioLimit !== -2 || tpl.seedingTimeLimit !== -2) {
        this.showAdvancedLimits = true;
      }
      this.resultMessage = `已套用模板「${tpl.name}」`;
      this.isSuccess = true;
    });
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
    this.triggerHaptic('haptic.effect.sharp');
    this.templates = next;
    this.selectedTemplateId = tpl.id;
    this.templateNameInput = '';
    this.showSaveTemplateSheet = false;
    this.resultMessage = `模板「${name}」已保存`;
    this.isSuccess = true;
  }

  private async handleDeleteTemplate(id: string): Promise<void> {
    this.triggerHaptic('haptic.effect.soft');
    const next: DownloadTemplate[] = this.templates.filter((t: DownloadTemplate) => t.id !== id);
    await PreferencesStore.getInstance().saveDownloadTemplates(next);
    this.templates = next;
    if (this.selectedTemplateId === id) {
      this.selectedTemplateId = '';
    }
  }

  private toggleQuickTag(tag: string): void {
    this.triggerHaptic('haptic.effect.soft');
    const current: string[] = this.tags.split(',')
      .map((s: string) => s.trim())
      .filter((s: string) => s.length > 0);
    const exists: boolean = current.includes(tag);
    const next: string[] = exists
      ? current.filter((s: string) => s !== tag)
      : current.concat([tag]);
    this.tags = next.join(', ');
  }

  private hasQuickTag(tag: string): boolean {
    const current: string[] = this.tags.split(',')
      .map((s: string) => s.trim())
      .filter((s: string) => s.length > 0);
    return current.includes(tag);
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
    this.copyUriToCache(trimmed);
  }

  private copyUriToCache(sourceUri: string): void {
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      this.resultMessage = '无法访问缓存目录';
      this.isSuccess = false;
      return;
    }
    const parts: string[] = sourceUri.split('/');
    let rawName: string = parts[parts.length - 1] || 'upload.torrent';
    try {
      rawName = decodeURIComponent(rawName);
    } catch (_e) {
      // keep rawName
    }
    const fileName: string = rawName.includes('.torrent') ? rawName : rawName + '.torrent';
    const destPath: string = `${hostContext.cacheDir}/torrent_upload.torrent`;
    let srcFile: fs.File | null = null;
    let dstFile: fs.File | null = null;
    try {
      srcFile = fs.openSync(sourceUri, fs.OpenMode.READ_ONLY);
      dstFile = fs.openSync(destPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.copyFileSync(srcFile.fd, dstFile.fd);
      this.selectedFilePath = destPath;
      this.selectedFileName = fileName;
      this.torrentUrl = '';
      this.resultMessage = `已选择: ${fileName}`;
      this.isSuccess = true;
    } catch (err) {
      hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `Copy file error: ${JSON.stringify(err)}`);
      this.resultMessage = '读取种子文件失败';
      this.isSuccess = false;
    } finally {
      try {
        if (srcFile !== null) {
          fs.closeSync(srcFile);
        }
      } catch (_e) {
        // ignore
      }
      try {
        if (dstFile !== null) {
          fs.closeSync(dstFile);
        }
      } catch (_e) {
        // ignore
      }
    }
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
    if (this.isAdding || this.addSucceeded) {
      return;
    }
    if (!this.isConnected) {
      this.triggerHaptic('haptic.effect.hard');
      this.resultMessage = '未连接到服务器，请先配置连接';
      this.isSuccess = false;
      return;
    }
    const hasFile: boolean = this.selectedFilePath.length > 0;
    const hasUrl: boolean = this.torrentUrl.trim().length > 0;

    if (!hasFile && !hasUrl) {
      this.triggerHaptic('haptic.effect.hard');
      this.resultMessage = '请输入磁力链接/种子 URL 或选择 .torrent 文件';
      this.isSuccess = false;
      return;
    }

    this.triggerHaptic('haptic.effect.soft');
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
      this.triggerHaptic('haptic.effect.sharp');
      this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.78) }, () => {
        this.addSucceeded = true;
        this.resultMessage = addedCount > 1 ? `已批量添加 ${addedCount} 个任务（已自动去重）` : '任务已添加';
        this.isSuccess = true;
      });
      this.notifyDownloadListUpdated();
      if (this.popTimer !== -1) {
        clearTimeout(this.popTimer);
      }
      this.popTimer = setTimeout(() => {
        this.popTimer = -1;
        this.pathStack.pop();
      }, 750);
    } else {
      this.triggerHaptic('haptic.effect.hard');
      this.resultMessage = hasFile ? '文件添加失败，请检查服务器连接' : '添加失败，请检查链接是否有效';
      this.isSuccess = false;
    }
  }

  // HarmonyOS PasteButton Security Component handler (zero-popup clipboard read)
  private async handleSecurePaste(result: PasteButtonOnClickResult): Promise<void> {
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      this.resultMessage = '剪贴板授权未通过，请重试';
      this.isSuccess = false;
      return;
    }
    try {
      const systemPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      const pasteData: pasteboard.PasteData = await systemPasteboard.getData();
      const text: string = pasteData.getPrimaryText();
      if (!text || text.trim().length === 0) {
        this.resultMessage = '剪贴板没有可用的文本内容';
        this.isSuccess = false;
        return;
      }
      this.cleanupSelectedTempFile();
      this.selectedFilePath = '';
      this.selectedFileName = '';
      const merged: string = this.torrentUrl.trim().length > 0
        ? `${this.torrentUrl.trim()}\n${text.trim()}`
        : text.trim();
      const deduped: string[] = DownloadTemplate.deduplicateUrls(merged);
      this.torrentUrl = deduped.join('\n');
      this.triggerHaptic('haptic.effect.soft');
      this.resultMessage = deduped.length > 1
        ? `已从剪贴板安全导入，共 ${deduped.length} 条去重链接`
        : '已从剪贴板安全导入';
      this.isSuccess = true;
    } catch (_err) {
      this.resultMessage = '读取剪贴板失败';
      this.isSuccess = false;
    }
  }

  // HarmonyOS ScanKit QR/Barcode scanner for magnet / torrent links
  private async handleScanLink(): Promise<void> {
    this.triggerHaptic('haptic.effect.soft');
    this.scanIconTick += 1;
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      this.resultMessage = '无法获取当前上下文，暂不支持扫码';
      this.isSuccess = false;
      return;
    }
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE, scanCore.ScanType.ALL],
      enableMultiMode: false,
      enableAlbum: true
    };
    try {
      const scanResult: scanBarcode.ScanResult = await scanBarcode.startScanForResult(hostContext, options);
      if (scanResult && scanResult.originalValue && scanResult.originalValue.trim().length > 0) {
        this.cleanupSelectedTempFile();
        this.selectedFilePath = '';
        this.selectedFileName = '';
        const merged: string = this.torrentUrl.trim().length > 0
          ? `${this.torrentUrl.trim()}\n${scanResult.originalValue.trim()}`
          : scanResult.originalValue.trim();
        const deduped: string[] = DownloadTemplate.deduplicateUrls(merged);
        this.torrentUrl = deduped.join('\n');
        this.triggerHaptic('haptic.effect.sharp');
        this.resultMessage = '已从扫码导入下载链接';
        this.isSuccess = true;
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      if (bizErr.code === 1000500002) {
        return;
      }
      this.resultMessage = '当前设备不支持扫码或扫码已取消';
      this.isSuccess = false;
    }
  }

  private clearForm(): void {
    this.triggerHaptic('haptic.effect.soft');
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
    this.triggerHaptic('haptic.effect.soft');
    this.fileIconTick += 1;
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      this.resultMessage = '无法打开文件选择器';
      this.isSuccess = false;
      return;
    }
    try {
      const docPicker = new picker.DocumentViewPicker(hostContext);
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

  private getServerShortName(): string {
    const config = AppService.getConnectionManager().serverConfig;
    if (config === null) {
      return '未连接';
    }
    return config.getDisplayName();
  }

  private getPrimaryButtonText(): string {
    if (this.isAdding) {
      return '正在推送任务…';
    }
    if (this.addSucceeded) {
      return '任务已添加';
    }
    const count: number = this.selectedFileName.length > 0 ? 1 : this.getUniqueUrlCount();
    return count > 1 ? `批量添加 ${count} 个任务` : '添加任务';
  }

  @Builder
  private ambientPageBackground() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 165,
          colors: [
            [$r('app.color.page_gradient_top'), 0],
            [$r('app.color.page_gradient_mid'), 0.24],
            [$r('app.color.page_background'), 0.65]
          ]
        })

      Row()
        .width(240)
        .height(240)
        .borderRadius(120)
        .backgroundColor($r('app.color.login_decor_primary'))
        .opacity(this.ambientBreath ? 0.50 : 0.26)
        .scale({ x: this.ambientBreath ? 1.10 : 0.94, y: this.ambientBreath ? 1.10 : 0.94 })
        .blur(74)
        .position({ x: '50%', y: -65 })
        .animation({
          duration: 4400,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        this.ambientPageBackground()

        Scroll(this.contentScroller) {
          Column({ space: 14 }) {
            this.compactHeaderRow()
            if (this.resultMessage.length > 0) {
              this.resultBanner()
            }
            this.templatesQuickStrip()
            this.sourceCard()
            this.optionsCard()
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 16, right: 16, top: this.topAvoidHeight + 10, bottom: 112 })
          .opacity(this.contentOpacity)
          .translate({ y: this.contentOffsetY })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .blur(this.showSaveTemplateSheet || this.showManageTemplatesSheet ? 16 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })

        this.bottomActionBar()

        if (this.showSaveTemplateSheet) {
          this.saveTemplateSheet()
        }
        if (this.showManageTemplatesSheet) {
          this.manageTemplatesSheet()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_background'))
    }
    .hideTitleBar(true)
    .onReady((context: NavDestinationContext) => {
      this.pathStack = context.pathStack;
    })
  }

  @Builder
  private resultBanner() {
    Row({ space: 8 }) {
      SymbolGlyph(this.isSuccess ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.exclamationmark_circle_fill'))
        .fontSize(15)
        .fontColor([this.isSuccess ? $r('app.color.success_color') : $r('app.color.error_color')])
        .symbolEffect(new PulseSymbolEffect(), !this.isSuccess)
      Text(this.resultMessage)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isSuccess ? $r('app.color.success_color') : $r('app.color.error_color'))
        .layoutWeight(1)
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
      color: this.isSuccess ? $r('app.color.success_color') : $r('app.color.download_warn_border')
    })
    .borderRadius(16)
    .transition(
      TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
        .combine(TransitionEffect.translate({ y: -6 }))
    )
  }

  @Builder
  private compactHeaderRow() {
    Row({ space: 10 }) {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(17)
          .fontColor([$r('app.color.text_primary')])
      }
      .width(36)
      .height(36)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.card_background'))
      .borderRadius(18)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityLevel('yes')
      .accessibilityText('返回')
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.pathStack.pop();
      })

      Text('添加种子')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .letterSpacing(-0.3)

      Blank()

      // Compact live server status pill (replaces bulky 58vp server card)
      Row({ space: 6 }) {
        Row()
          .width(7)
          .height(7)
          .borderRadius(3.5)
          .backgroundColor(this.isConnected ? $r('app.color.success_color') : $r('app.color.error_color'))
          .opacity(this.ambientBreath ? 1 : 0.45)
          .animation({ duration: 1500, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate })
        Text(this.getServerShortName())
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 120 })
      }
      .height(30)
      .padding({ left: 10, right: 11 })
      .backgroundColor($r('app.color.card_background'))
      .borderRadius(999)
      .border({ width: 1, color: $r('app.color.dashboard_border') })
    }
    .width('100%')
    .height(40)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private templatesQuickStrip() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.templates, (tpl: DownloadTemplate) => {
          Row({ space: 5 }) {
            Row()
              .width(5)
              .height(5)
              .borderRadius(2.5)
              .backgroundColor(this.selectedTemplateId === tpl.id ? Color.White : $r('app.color.accent_color'))
            Text(tpl.name)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.selectedTemplateId === tpl.id ? Color.White : $r('app.color.text_primary'))
          }
          .height(32)
          .padding({ left: 11, right: 13 })
          .backgroundColor(this.selectedTemplateId === tpl.id
            ? $r('app.color.accent_color')
            : $r('app.color.card_background'))
          .border({
            width: 1,
            color: this.selectedTemplateId === tpl.id
              ? $r('app.color.accent_color')
              : $r('app.color.dashboard_border')
          })
          .borderRadius(999)
          .animation({ duration: 200, curve: Curve.FastOutSlowIn })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .onClick(() => { this.applyTemplate(tpl); })
        }, (tpl: DownloadTemplate) => tpl.id)

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(11)
            .fontColor([$r('app.color.accent_color')])
          Text('存为模板')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
        }
        .height(32)
        .padding({ left: 11, right: 12 })
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .borderRadius(999)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .onClick(() => {
          this.triggerHaptic('haptic.effect.soft');
          this.showSaveTemplateSheet = true;
        })

        if (this.templates.length > 0) {
          Text('管理')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .height(32)
            .padding({ left: 11, right: 11 })
            .backgroundColor($r('app.color.card_background'))
            .border({ width: 1, color: $r('app.color.dashboard_border') })
            .borderRadius(999)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.showManageTemplatesSheet = true;
            })
        }
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  private sourceCard() {
    Column({ space: 12 }) {
      // Top row: Title + compact PasteButton & ScanKit triggers
      Row({ space: 6 }) {
        Text('种子来源')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))

        if (this.selectedFileName.length === 0 && this.getUniqueUrlCount() > 1) {
          Text(`${this.getUniqueUrlCount()} 条`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.accent_color'))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .borderRadius(999)
        }

        Blank()

        PasteButton({
          icon: PasteIconStyle.LINES,
          text: PasteDescription.PASTE,
          buttonType: ButtonType.Capsule
        })
          .height(28)
          .fontSize(11)
          .iconSize(12)
          .padding({ left: 10, right: 11, top: 2, bottom: 2 })
          .fontColor($r('app.color.accent_color'))
          .iconColor($r('app.color.accent_color'))
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
            this.handleSecurePaste(result);
          })

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.line_viewfinder'))
            .fontSize(12)
            .fontColor([$r('app.color.accent_color')])
            .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.scanIconTick)
          Text('扫码')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
        }
        .height(28)
        .padding({ left: 10, right: 11 })
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .borderRadius(999)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .onClick(() => { this.handleScanLink(); })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.selectedFileName.length > 0) {
        Row({ space: 10 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.doc'))
              .fontSize(18)
              .fontColor([$r('app.color.accent_color')])
          }
          .width(38)
          .height(38)
          .borderRadius(12)
          .justifyContent(FlexAlign.Center)
          .backgroundColor($r('app.color.dashboard_surface_info'))

          Column({ space: 2 }) {
            Text(this.selectedFileName)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('已就绪 · 本地 .torrent 文件')
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('移除')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.error_color'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor($r('app.color.dashboard_surface_danger'))
            .borderRadius(999)
            .onClick(() => {
              this.triggerHaptic('haptic.effect.soft');
              this.cleanupSelectedTempFile();
              this.selectedFilePath = '';
              this.selectedFileName = '';
              this.resultMessage = '';
            })
        }
        .width('100%')
        .padding(12)
        .backgroundColor($r('app.color.dashboard_surface_muted'))
        .borderRadius(14)
        .border({ width: 1, color: $r('app.color.download_selected_border') })
      } else {
        TextArea({ placeholder: '粘贴 magnet: 或种子 URL（支持多行批量自动去重）', text: this.torrentUrl })
          .height(92)
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .padding(12)
          .backgroundColor(this.urlFocused ? $r('app.color.card_background') : $r('app.color.dashboard_surface_muted'))
          .borderRadius(14)
          .caretColor($r('app.color.accent_color'))
          .placeholderColor($r('app.color.text_hint'))
          .border({
            width: this.urlFocused ? 1.5 : 1,
            color: this.urlFocused ? $r('app.color.accent_color') : $r('app.color.dashboard_border')
          })
          .animation({ duration: 180, curve: Curve.EaseOut })
          .onFocus(() => { this.urlFocused = true; })
          .onBlur(() => { this.urlFocused = false; })
          .onChange((value: string) => {
            this.torrentUrl = value;
            this.resultMessage = '';
          })

        // Subtle file upload bar inside the same source card
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(15)
            .fontColor([$r('app.color.accent_color')])
            .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.fileIconTick)
          Text('或从本地选择 .torrent 种子文件')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([$r('app.color.text_hint')])
        }
        .width('100%')
        .height(40)
        .padding({ left: 12, right: 12 })
        .backgroundColor($r('app.color.dashboard_surface_soft'))
        .borderRadius(12)
        .border({ width: 1, style: BorderStyle.Dashed, color: $r('app.color.dashboard_border') })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
        .onClick(() => { this.pickTorrentFile(); })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(22)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .shadow({ radius: 14, color: $r('app.color.dashboard_shadow'), offsetY: 5 })
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  private field(label: string, hint: string, value: string, update: (text: string) => void) {
    Column({ space: 2 }) {
      Text(label).fontSize(11).fontColor($r('app.color.text_secondary'))
      TextInput({ text: value, placeholder: hint }).padding(0).height(22).fontSize(13)
        .fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_hint'))
        .caretColor($r('app.color.accent_color'))
        .backgroundColor(Color.Transparent).borderRadius(0).onChange(update)
    }
    .layoutWeight(1).height(52).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
    .padding({ left: 12, right: 12 }).backgroundColor($r('app.color.dashboard_surface_muted')).borderRadius(14)
  }

  @Builder
  private optionsCard() {
    Column({ space: 12 }) {
      Row() {
        Text('下载选项')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Row({ space: 3 }) {
          Text(this.showAdvancedLimits ? '收起高级' : '限速与做种')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(11)
            .fontColor([$r('app.color.accent_color')])
            .rotate({ angle: this.showAdvancedLimits ? 180 : 0 })
            .animation({ duration: 220, curve: Curve.FastOutSlowIn })
        }
        .onClick(() => {
          this.triggerHaptic('haptic.effect.soft');
          this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
            this.showAdvancedLimits = !this.showAdvancedLimits;
          });
        })
      }
      .width('100%')

      Row() {
        this.field('保存路径（服务端路径）', '留空使用默认路径', this.savePath, (text: string) => { this.savePath = text; })
      }
      Row({ space: 10 }) {
        this.field('分类', '如：电影', this.category, (text: string) => { this.category = text; })
        this.field('标签', '如：4k, pt', this.tags, (text: string) => { this.tags = text; })
      }

      if (this.serverCategories.length > 0) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.serverCategories, (cat: string) => {
              Text(cat)
                .fontSize(11).fontWeight(FontWeight.Medium)
                .fontColor(this.category === cat ? Color.White : $r('app.color.accent_color'))
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(this.category === cat ? $r('app.color.accent_color') : $r('app.color.dashboard_surface_info'))
                .borderRadius(999)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                .onClick(() => {
                  this.triggerHaptic('haptic.effect.soft');
                  this.category = this.category === cat ? '' : cat;
                })
            }, (cat: string) => cat)
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }

      if (this.serverTags.length > 0) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.serverTags, (tag: string) => {
              Text(`#${tag}`)
                .fontSize(11).fontWeight(FontWeight.Medium)
                .fontColor(this.hasQuickTag(tag) ? Color.White : $r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(this.hasQuickTag(tag) ? $r('app.color.accent_color') : $r('app.color.dashboard_surface_soft'))
                .borderRadius(999)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                .onClick(() => { this.toggleQuickTag(tag); })
            }, (tag: string) => tag)
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }

      if (this.showAdvancedLimits) {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            this.field('下载限速 (KB/s)', '留空不限', this.dlLimitKbsInput, (text: string) => { this.dlLimitKbsInput = text; })
            this.field('上传限速 (KB/s)', '留空不限', this.upLimitKbsInput, (text: string) => { this.upLimitKbsInput = text; })
          }
          Row({ space: 10 }) {
            this.field('分享率上限', '-2全局 / -1不限', this.ratioLimitInput, (text: string) => { this.ratioLimitInput = text; })
            this.field('做种时长 (分钟)', '-2全局 / -1不限', this.seedingTimeInput, (text: string) => { this.seedingTimeInput = text; })
          }
        }
        .width('100%')
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ y: -8 }))
        )
      }

      Divider().color($r('app.color.divider_color')).opacity(0.6)

      // Start paused toggle integrated cleanly inside Options card
      Row() {
        Column({ space: 2 }) {
          Text('添加后暂停')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text('先检查文件列表再手动开始下载')
            .fontSize(11)
            .fontColor($r('app.color.text_hint'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Image(this.startPaused ? $r('app.media.tp_knob') : $r('app.media.tp_knob_off'))
          .width(44)
          .height(26)
          .animation({ duration: 180, curve: Curve.EaseOut })
      }
      .width('100%')
      .padding({ top: 2 })
      .accessibilityLevel('yes')
      .accessibilityText('添加后暂停')
      .accessibilityChecked(this.startPaused)
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.startPaused = !this.startPaused;
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(22)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .shadow({ radius: 14, color: $r('app.color.dashboard_shadow'), offsetY: 5 })
    .clip(true)
    .visualEffect(
      new hdsEffect.HdsEffectBuilder()
        .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
        .buildEffect()
    )
  }

  @Builder
  private bottomActionBar() {
    Row({ space: 8 }) {
      // Lightweight ghost clear action (25% visual weight)
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(15)
          .fontColor([$r('app.color.text_secondary')])
        Text('清空')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
      }
      .height(48)
      .padding({ left: 16, right: 16 })
      .justifyContent(FlexAlign.Center)
      .borderRadius(22)
      .backgroundColor(Color.Transparent)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick(() => {
        if (!this.isAdding) {
          this.clearForm();
        }
      })

      // Dominant primary CTA (75% visual weight)
      Row({ space: 8 }) {
        if (this.isAdding) {
          LoadingProgress().width(18).height(18).color(Color.White)
        } else if (this.addSucceeded) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(18).fontColor([Color.White])
            .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.addSucceeded)
        }
        Text(this.getPrimaryButtonText())
          .fontSize(15).fontWeight(FontWeight.Bold).fontColor(Color.White)
      }
      .height(48).layoutWeight(1).justifyContent(FlexAlign.Center).borderRadius(22)
      .linearGradient({
        angle: 105,
        colors: this.addSucceeded
          ? [['#16A34A', 0], ['#22C55E', 1]]
          : [['#0A59F7', 0], ['#2563EB', 1]]
      })
      .shadow({
        radius: this.ctaPressed ? 6 : 14,
        color: this.addSucceeded ? '#3D16A34A' : '#380A59F7',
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
        if (this.isAdding || this.addSucceeded) {
          return;
        }
        if (event.type === TouchType.Down) {
          this.ctaPressed = true;
          this.ctaLightSource = hdsEffect.PointLightSourceType.BRIGHT;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.ctaPressed = false;
          this.ctaLightSource = hdsEffect.PointLightSourceType.NONE;
        }
      })
      .onClick(() => { this.handleAdd(); })
    }
    .width('calc(100% - 32vp)')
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
