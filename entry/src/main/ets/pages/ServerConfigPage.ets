import { curves } from '@kit.ArkUI';
import { autoFillManager } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { ConnectionManager } from '../service/ConnectionManager';
import { ServerConfig } from '../model/ServerConfig';
import { AppService } from './Index';
import { Logger } from '../common/utils/Logger';
import { PreferencesStore } from '../store/PreferencesStore';
import { TpBreakpoint, TpHaptics } from '../ui';

type AuthMode = 'credentials' | 'apikey';

@Component
export struct ServerConfigPage {
  @Prop isEmbeddedRoot: boolean = false;
  private connectionManager: ConnectionManager = AppService.getConnectionManager();
  private store: PreferencesStore = PreferencesStore.getInstance();
  @StorageLink('isConnected') isConnected: boolean = false;
  @StorageProp('windowBreakpoint') windowBreakpoint: string = TpBreakpoint.SM;

  @State serverName: string = '';
  @State serverUrl: string = '';
  @State username: string = '';
  @State password: string = '';
  @State apiKey: string = '';
  @State savedServers: ServerConfig[] = [];
  @State selectedServerId: string = '';
  @State rememberPassword: boolean = true;
  @State isLoading: boolean = false;
  @State connectSucceeded: boolean = false;
  @State errorMessage: string = '';
  @State hintMessage: string = '';
  @State showAlias: boolean = false;
  @State authMode: AuthMode = 'credentials';

  // Micro-interaction & motion states
  @State focusedField: string = '';
  @State urlFocusTick: number = 0;
  @State aliasFocusTick: number = 0;
  @State userFocusTick: number = 0;
  @State passFocusTick: number = 0;
  @State keyFocusTick: number = 0;
  @State heroOpacity: number = 0;
  @State heroOffsetY: number = 14;
  @State heroScale: number = 0.92;
  @State cardOpacity: number = 0;
  @State cardOffsetY: number = 22;
  @State ctaOpacity: number = 0;
  @State ctaOffsetY: number = 26;
  @State ambientBreath: boolean = false;
  @State ctaPressed: boolean = false;
  @State cardShakeX: number = 0;

  private timers: number[] = [];

  async aboutToAppear(): Promise<void> {
    this.rememberPassword = await this.store.loadRememberPassword();
    this.savedServers = await this.connectionManager.refreshSavedServers();
    Logger.info('ServerConfigPage: rememberPassword=' + this.rememberPassword);

    const config = this.connectionManager.serverConfig;
    if (config !== null) {
      this.selectedServerId = config.id;
      this.serverName = config.name;
      this.serverUrl = config.url;
      this.username = config.username;
      if (this.rememberPassword) {
        this.password = config.password;
        this.apiKey = config.apiKey;
      } else {
        this.password = '';
        this.apiKey = '';
      }
      if (this.apiKey.trim().length > 0 && this.username.trim().length === 0) {
        this.authMode = 'apikey';
      }
      if (this.serverName.trim().length > 0) {
        this.showAlias = true;
      }
    }

    this.playEntranceMotion();
  }

  aboutToDisappear(): void {
    for (const id of this.timers) {
      clearTimeout(id);
    }
    this.timers = [];
  }

  private scheduleTimer(fn: () => void, delayMs: number): void {
    const id: number = setTimeout(() => {
      fn();
    }, delayMs);
    this.timers.push(id);
  }

  // HarmonyOS SensorServiceKit preset haptic feedback
  private triggerHaptic(_effectId: string = 'haptic.effect.soft'): void {
    TpHaptics.light();
  }

  private showHint(message: string): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
      this.hintMessage = message;
    });
    this.scheduleTimer(() => {
      if (this.hintMessage === message) {
        this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
          this.hintMessage = '';
        });
      }
    }, 2600);
  }

  private playEntranceMotion(): void {
    const uiContext = this.getUIContext();
    // Beat 1: Hero visual card
    uiContext.animateTo({ curve: curves.springMotion(0.38, 0.82) }, () => {
      this.heroOpacity = 1;
      this.heroOffsetY = 0;
      this.heroScale = 1;
    });

    // Beat 2: Form card slides up smoothly
    this.scheduleTimer(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.42, 0.84) }, () => {
        this.cardOpacity = 1;
        this.cardOffsetY = 0;
      });
    }, 65);

    // Beat 3: Primary CTA anchors in
    this.scheduleTimer(() => {
      uiContext.animateTo({ curve: curves.springMotion(0.44, 0.84) }, () => {
        this.ctaOpacity = 1;
        this.ctaOffsetY = 0;
      });
    }, 125);

    // Ambient subtle breathing glow
    this.scheduleTimer(() => {
      this.ambientBreath = true;
    }, 180);
  }

  private triggerErrorShake(): void {
    this.triggerHaptic('haptic.effect.hard');
    const uiContext = this.getUIContext();
    const offsets: number[] = [-10, 9, -6, 4, -2, 0];
    let elapsed: number = 0;
    for (let i = 0; i < offsets.length; i++) {
      const targetX: number = offsets[i];
      this.scheduleTimer(() => {
        uiContext.animateTo({ duration: 52, curve: Curve.EaseInOut }, () => {
          this.cardShakeX = targetX;
        });
      }, elapsed);
      elapsed += 52;
    }
  }

  private showError(message: string): void {
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.errorMessage = message;
      this.hintMessage = '';
    });
    this.triggerErrorShake();
  }

  private clearError(): void {
    if (this.errorMessage.length > 0) {
      this.getUIContext().animateTo({ duration: 160, curve: Curve.EaseOut }, () => {
        this.errorMessage = '';
      });
    }
  }

  private switchAuthMode(mode: AuthMode): void {
    if (this.authMode === mode || this.isLoading) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.clearError();
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.82) }, () => {
      this.authMode = mode;
    });
  }

  private applySavedServer(srv: ServerConfig): void {
    if (this.isLoading) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
      this.selectedServerId = srv.id;
      this.serverName = srv.name;
      this.serverUrl = srv.url;
      this.username = srv.username;
      this.password = this.rememberPassword ? srv.password : '';
      this.apiKey = this.rememberPassword ? srv.apiKey : '';
      this.authMode = (this.apiKey.trim().length > 0 && this.username.trim().length === 0) ? 'apikey' : 'credentials';
      this.showAlias = srv.name.trim().length > 0;
      this.errorMessage = '';
    });
  }

  private resetForNewServer(): void {
    if (this.isLoading) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
      this.selectedServerId = '';
      this.serverName = '';
      this.serverUrl = '';
      this.username = '';
      this.password = '';
      this.apiKey = '';
      this.errorMessage = '';
    });
  }

  // Smart parser for QR scan & PasteButton payloads
  private applyImportedPayload(raw: string, sourceLabel: string): void {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      this.showError(`${sourceLabel}内容为空`);
      return;
    }

    // 1. JSON payload: {"url":"...","username":"...","password":"...","apiKey":"...","name":"..."}
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        const parsed: Record<string, Object> = JSON.parse(trimmed) as Record<string, Object>;
        const jsonUrl: string = typeof parsed['url'] === 'string' ? (parsed['url'] as string).trim() : '';
        const jsonUser: string = typeof parsed['username'] === 'string' ? (parsed['username'] as string).trim() : '';
        const jsonPass: string = typeof parsed['password'] === 'string' ? (parsed['password'] as string) : '';
        const jsonKey: string = typeof parsed['apiKey'] === 'string' ? (parsed['apiKey'] as string).trim() : '';
        const jsonName: string = typeof parsed['name'] === 'string' ? (parsed['name'] as string).trim() : '';
        if (jsonUrl.length > 0) {
          this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
            this.selectedServerId = '';
            this.serverUrl = jsonUrl;
            if (jsonUser.length > 0) {
              this.username = jsonUser;
            }
            if (jsonPass.length > 0) {
              this.password = jsonPass;
            }
            if (jsonKey.length > 0) {
              this.apiKey = jsonKey;
              if (jsonUser.length === 0) {
                this.authMode = 'apikey';
              }
            }
            if (jsonName.length > 0) {
              this.serverName = jsonName;
              this.showAlias = true;
            }
            this.errorMessage = '';
          });
          this.triggerHaptic('haptic.effect.soft');
          this.showHint(`已从${sourceLabel}导入完整服务器配置`);
          return;
        }
      } catch (_err) {
        // Fall through to URL/token parsing
      }
    }

    // 2. URL with optional embedded credentials: http(s)://user:pass@host:port/path
    const urlMatch: RegExpExecArray | null = /^(https?:\/\/)(?:([^:@\/\s]+)(?::([^@\/\s]*))?@)?([^\s]+)$/i.exec(trimmed);
    if (urlMatch !== null) {
      const scheme: string = urlMatch[1];
      const embeddedUser: string = urlMatch[2] ? decodeURIComponent(urlMatch[2]) : '';
      const embeddedPass: string = urlMatch[3] ? decodeURIComponent(urlMatch[3]) : '';
      const hostAndPath: string = urlMatch[4];
      this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
        this.selectedServerId = '';
        this.serverUrl = `${scheme}${hostAndPath}`;
        if (embeddedUser.length > 0) {
          this.username = embeddedUser;
          this.authMode = 'credentials';
        }
        if (embeddedPass.length > 0) {
          this.password = embeddedPass;
        }
        this.errorMessage = '';
      });
      this.triggerHaptic('haptic.effect.soft');
      this.showHint(embeddedUser.length > 0
        ? `已从${sourceLabel}填入地址与账号`
        : `已从${sourceLabel}填入服务器地址`);
      return;
    }

    // 3. Host:port without scheme (e.g. 192.168.1.100:8080)
    if (/^[a-zA-Z0-9.-]+:\d+(\/.*)?$/.test(trimmed)) {
      this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
        this.selectedServerId = '';
        this.serverUrl = `http://${trimmed}`;
        this.errorMessage = '';
      });
      this.triggerHaptic('haptic.effect.soft');
      this.showHint(`已从${sourceLabel}补全并填入服务器地址`);
      return;
    }

    // 4. Otherwise treat as API Key if in apikey mode or long token
    if (this.authMode === 'apikey' || (trimmed.length >= 16 && !trimmed.includes(' '))) {
      this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
        this.authMode = 'apikey';
        this.apiKey = trimmed;
        this.errorMessage = '';
      });
      this.triggerHaptic('haptic.effect.soft');
      this.showHint(`已从${sourceLabel}填入 API 密钥`);
      return;
    }

    this.showError(`未能识别${sourceLabel}中的服务器地址`);
  }

  // HarmonyOS ScanKit system QR/Barcode scanner
  private async handleScanServer(): Promise<void> {
    if (this.isLoading || this.connectSucceeded) {
      return;
    }
    this.triggerHaptic('haptic.effect.soft');
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      this.showError('无法获取当前上下文，暂不支持扫码');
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
        this.applyImportedPayload(scanResult.originalValue, '扫码');
      }
    } catch (err) {
      const bizErr = err as BusinessError;
      // 1000500002 is user cancelled scan
      if (bizErr.code === 1000500002) {
        return;
      }
      Logger.warn(`ServerConfigPage: scan failed code=${bizErr.code} msg=${bizErr.message}`);
      this.showError('当前设备不支持扫码或扫码已取消');
    }
  }

  // HarmonyOS PasteButton security component handler
  private async handleSecurePaste(result: PasteButtonOnClickResult): Promise<void> {
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      this.showError('剪贴板授权未通过，请重试');
      return;
    }
    try {
      const systemPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      const pasteData: pasteboard.PasteData = await systemPasteboard.getData();
      const text: string = pasteData.getPrimaryText();
      if (!text || text.trim().length === 0) {
        this.showError('剪贴板中暂无可用文本');
        return;
      }
      this.applyImportedPayload(text, '剪贴板');
    } catch (err) {
      const bizErr = err as BusinessError;
      Logger.warn(`ServerConfigPage: paste failed code=${bizErr.code} msg=${bizErr.message}`);
      this.showError('读取剪贴板失败');
    }
  }

  // Trigger HarmonyOS Password Vault auto-save after successful login
  private requestPasswordVaultSave(): void {
    if (this.authMode !== 'credentials' || !this.rememberPassword) {
      return;
    }
    try {
      autoFillManager.requestAutoSave(this.getUIContext());
    } catch (err) {
      const bizErr = err as BusinessError;
      Logger.info(`ServerConfigPage: autoFill requestAutoSave skipped code=${bizErr.code}`);
    }
  }

  private async handleConnect(): Promise<void> {
    if (this.isLoading || this.connectSucceeded) {
      return;
    }
    if (this.serverUrl.trim().length === 0) {
      this.showError('请输入服务器地址，例如 http://192.168.1.100:8080');
      return;
    }
    const effectiveUsername: string = this.authMode === 'credentials' ? this.username.trim() : '';
    const effectivePassword: string = this.authMode === 'credentials' ? this.password : '';
    const effectiveApiKey: string = this.authMode === 'apikey' ? this.apiKey.trim() : '';

    if (this.authMode === 'credentials' && effectiveUsername.length === 0) {
      this.showError('请输入用户名');
      return;
    }
    if (this.authMode === 'apikey' && effectiveApiKey.length === 0) {
      this.showError('请输入 qBittorrent API 密钥');
      return;
    }
    if (effectiveUsername.length > 128) {
      this.showError('用户名不能超过 128 个字符');
      return;
    }
    if (effectivePassword.length > 256) {
      this.showError('密码不能超过 256 个字符');
      return;
    }
    if (effectiveApiKey.length > 512) {
      this.showError('API 密钥不能超过 512 个字符');
      return;
    }

    this.triggerHaptic('haptic.effect.soft');
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
      this.isLoading = true;
      this.errorMessage = '';
      this.hintMessage = '';
      this.focusedField = '';
    });

    Logger.info('ServerConfigPage: connecting with rememberPassword=' + this.rememberPassword);

    const result = await this.connectionManager.connect(
      this.serverUrl.trim(),
      effectiveUsername,
      effectivePassword,
      this.rememberPassword,
      effectiveApiKey,
      this.serverName.trim()
    );

    if (result.success) {
      this.requestPasswordVaultSave();
      await AppService.getService().bootstrapAfterConnect();
      Logger.info('ServerConfigPage: connection successful');
      this.triggerHaptic('haptic.effect.sharp');
      this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.78) }, () => {
        this.isLoading = false;
        this.connectSucceeded = true;
      });
      this.scheduleTimer(() => {
        this.isConnected = true;
        AppStorage.setOrCreate('currentTabIndex', 0);
        AppService.getNavPathStack().clear();
      }, 320);
    } else {
      this.isConnected = this.connectionManager.isConnected;
      this.isLoading = false;
      const errText: string = result.error || '连接失败，请检查服务器地址与凭据';
      Logger.error('ServerConfigPage: connection failed: ' + errText);
      this.showError(errText);
    }
  }

  private getFieldBorderColor(fieldKey: string): Resource {
    if (this.focusedField === fieldKey) {
      return $r('app.color.accent_color');
    }
    return $r('app.color.login_input_border');
  }

  private getFieldIconColor(fieldKey: string): Resource {
    if (this.focusedField === fieldKey) {
      return $r('app.color.accent_color');
    }
    return $r('app.color.text_hint');
  }

  private getFieldBgColor(fieldKey: string): Resource {
    if (this.focusedField === fieldKey) {
      return $r('app.color.card_background');
    }
    return $r('app.color.login_input_background');
  }

  build() {
    if (this.isEmbeddedRoot) {
      this.pageContent()
    } else {
      NavDestination() {
        this.pageContent()
      }
      .hideTitleBar(true)
      .hideBackButton(true)
    }
  }

  @Builder
  private ambientBackground() {
    Stack() {
      // Top-right soft ambient spotlight
      Row()
        .width(260)
        .height(260)
        .borderRadius(130)
        .backgroundColor($r('app.color.login_decor_primary'))
        .opacity(this.ambientBreath ? 0.55 : 0.30)
        .scale({ x: this.ambientBreath ? 1.08 : 0.96, y: this.ambientBreath ? 1.08 : 0.96 })
        .blur(72)
        .position({ x: '52%', y: -70 })
        .animation({
          duration: 3600,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

      // Left-mid secondary cool glow
      Row()
        .width(220)
        .height(220)
        .borderRadius(110)
        .backgroundColor($r('app.color.login_decor_secondary'))
        .opacity(this.ambientBreath ? 0.38 : 0.22)
        .scale({ x: this.ambientBreath ? 0.95 : 1.06, y: this.ambientBreath ? 0.95 : 1.06 })
        .blur(64)
        .position({ x: -75, y: 120 })
        .animation({
          duration: 4200,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private heroHeader() {
    Stack({ alignContent: Alignment.Start }) {
      // Hero illustration with subtle breathing zoom
      Image($r('app.media.login_hero'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .scale({ x: this.ambientBreath ? 1.04 : 1.0, y: this.ambientBreath ? 1.04 : 1.0 })
        .animation({
          duration: 4800,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

      // Subtle left readability gradient so typography stays razor sharp
      Row()
        .width('68%')
        .height('100%')
        .linearGradient({
          angle: 90,
          colors: [['#EBFFFFFF', 0], ['#B8F4F8FF', 0.58], ['#00F4F8FF', 1]]
        })

      // Left-aligned typographic overlay (no icon)
      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.connectSucceeded ? '#16A34A' : '#0A59F7')
          Text(this.connectSucceeded ? '连接已就绪' : 'qBittorrent WebUI')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.connectSucceeded ? '#15803D' : '#0A59F7')
        }
        .padding({ left: 8, right: 9, top: 4, bottom: 4 })
        .backgroundColor(this.connectSucceeded ? '#E6ECFDF5' : '#E6EBF3FF')
        .borderRadius(999)
        .animation({ duration: 220, curve: Curve.EaseOut })

        Text('TorrentPilot')
          .fontSize(25)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0F172A')
          .letterSpacing(-0.5)

        Text(this.connectSucceeded ? '正在进入控制台…' : '高速远程下载控制台')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.connectSucceeded ? '#15803D' : '#475569')
          .animation({ duration: 220, curve: Curve.EaseOut })
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 20, right: 16 })
    }
    .width('100%')
    .height(TpBreakpoint.isWide(this.windowBreakpoint) ? 210 : 146)
    .borderRadius(22)
    .clip(true)
    .border({ width: 1, color: $r('app.color.dashboard_border') })
    .shadow({
      radius: 20,
      color: $r('app.color.dashboard_shadow'),
      offsetY: 8
    })
    .opacity(this.heroOpacity)
    .scale({ x: this.heroScale, y: this.heroScale })
    .translate({ y: this.heroOffsetY })
  }

  @Builder
  private savedServersStrip() {
    Column({ space: 8 }) {
      Row() {
        Text('快速切换节点')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
        Blank()
        Text(`${this.savedServers.length} 个已保存`)
          .fontSize(11)
          .fontColor($r('app.color.text_hint'))
      }
      .width('100%')

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.savedServers, (srv: ServerConfig) => {
            Row({ space: 6 }) {
              Row()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor(this.selectedServerId === srv.id ? Color.White : $r('app.color.accent_color'))
              Text(srv.getDisplayName())
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.selectedServerId === srv.id ? Color.White : $r('app.color.text_primary'))
            }
            .height(34)
            .padding({ left: 12, right: 14 })
            .backgroundColor(this.selectedServerId === srv.id
              ? $r('app.color.accent_color')
              : $r('app.color.dashboard_surface_soft'))
            .border({
              width: 1,
              color: this.selectedServerId === srv.id
                ? $r('app.color.accent_color')
                : $r('app.color.dashboard_border')
            })
            .borderRadius(999)
            .shadow(this.selectedServerId === srv.id
              ? { radius: 10, color: '#300A59F7', offsetY: 3 }
              : { radius: 0, color: Color.Transparent })
            .animation({ duration: 200, curve: Curve.FastOutSlowIn })
            .onClick(() => {
              this.applySavedServer(srv);
            })
          }, (srv: ServerConfig) => srv.id)

          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(12)
              .fontColor([$r('app.color.accent_color')])
            Text('新节点')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
          }
          .height(34)
          .padding({ left: 11, right: 13 })
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
          .onClick(() => {
            this.resetForNewServer();
          })
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  private authModeSegmentedSwitch() {
    Row() {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.person'))
          .fontSize(13)
          .fontColor([this.authMode === 'credentials' ? $r('app.color.accent_color') : $r('app.color.text_secondary')])
        Text('账号密码')
          .fontSize(12)
          .fontWeight(this.authMode === 'credentials' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.authMode === 'credentials' ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height(34)
      .justifyContent(FlexAlign.Center)
      .borderRadius(10)
      .backgroundColor(this.authMode === 'credentials' ? $r('app.color.card_background') : Color.Transparent)
      .shadow(this.authMode === 'credentials'
        ? { radius: 6, color: $r('app.color.shadow_color'), offsetY: 2 }
        : { radius: 0, color: Color.Transparent })
      .animation({ duration: 220, curve: Curve.FastOutSlowIn })
      .onClick(() => {
        this.switchAuthMode('credentials');
      })

      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.key'))
          .fontSize(13)
          .fontColor([this.authMode === 'apikey' ? $r('app.color.accent_color') : $r('app.color.text_secondary')])
        Text('API 密钥')
          .fontSize(12)
          .fontWeight(this.authMode === 'apikey' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.authMode === 'apikey' ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height(34)
      .justifyContent(FlexAlign.Center)
      .borderRadius(10)
      .backgroundColor(this.authMode === 'apikey' ? $r('app.color.card_background') : Color.Transparent)
      .shadow(this.authMode === 'apikey'
        ? { radius: 6, color: $r('app.color.shadow_color'), offsetY: 2 }
        : { radius: 0, color: Color.Transparent })
      .animation({ duration: 220, curve: Curve.FastOutSlowIn })
      .onClick(() => {
        this.switchAuthMode('apikey');
      })
    }
    .width('100%')
    .height(42)
    .padding(4)
    .borderRadius(13)
    .backgroundColor($r('app.color.login_input_background'))
  }

  @Builder
  private formCard() {
    Column({ space: 15 }) {
      if (this.savedServers.length > 0) {
        this.savedServersStrip()
        Divider().color($r('app.color.divider_color')).opacity(0.6)
      }

      // Server URL field + HarmonyOS quick-import actions (ScanKit & PasteButton)
      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Text('服务器地址')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))

          Blank()

          // ScanKit QR quick import
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.line_viewfinder'))
              .fontSize(12)
              .fontColor([$r('app.color.accent_color')])
            Text('扫码')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_color'))
          }
          .height(26)
          .padding({ left: 9, right: 10 })
          .backgroundColor($r('app.color.dashboard_surface_info'))
          .borderRadius(999)
          .onClick(() => {
            this.handleScanServer();
          })

          // HarmonyOS Security Component: PasteButton (zero-popup clipboard authorization)
          PasteButton({
            icon: PasteIconStyle.LINES,
            text: PasteDescription.PASTE,
            buttonType: ButtonType.Capsule
          })
            .height(26)
            .fontSize(11)
            .iconSize(12)
            .padding({ left: 9, right: 10, top: 2, bottom: 2 })
            .fontColor($r('app.color.accent_color'))
            .iconColor($r('app.color.accent_color'))
            .backgroundColor($r('app.color.dashboard_surface_info'))
            .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
              this.handleSecurePaste(result);
            })

          // Optional alias toggle
          Row({ space: 2 }) {
            Text(this.showAlias ? '收起' : '备注')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(10)
              .fontColor([$r('app.color.text_secondary')])
              .rotate({ angle: this.showAlias ? 180 : 0 })
              .animation({ duration: 220, curve: Curve.FastOutSlowIn })
          }
          .height(26)
          .padding({ left: 6, right: 4 })
          .onClick(() => {
            this.triggerHaptic('haptic.effect.soft');
            this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.84) }, () => {
              this.showAlias = !this.showAlias;
            });
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.link'))
            .fontSize(16)
            .fontColor([this.getFieldIconColor('url')])
            .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.urlFocusTick)
            .animation({ duration: 180, curve: Curve.EaseOut })
          TextInput({ placeholder: 'http://192.168.1.100:8080', text: this.serverUrl })
            .type(InputType.URL)
            .layoutWeight(1)
            .placeholderColor($r('app.color.text_hint'))
            .fontColor($r('app.color.text_primary'))
            .caretColor($r('app.color.accent_color'))
            .backgroundColor(Color.Transparent)
            .fontSize(14)
            .padding(0)
            .onFocus(() => {
              this.focusedField = 'url';
              this.urlFocusTick += 1;
            })
            .onBlur(() => {
              if (this.focusedField === 'url') {
                this.focusedField = '';
              }
            })
            .onChange((value: string) => {
              this.serverUrl = value;
              this.clearError();
            })
        }
        .width('100%')
        .height(48)
        .padding({ left: 14, right: 14 })
        .borderRadius(14)
        .backgroundColor(this.getFieldBgColor('url'))
        .border({
          width: this.focusedField === 'url' ? 1.5 : 1,
          color: this.getFieldBorderColor('url')
        })
        .animation({ duration: 180, curve: Curve.EaseOut })
      }

      // Expandable Alias field
      if (this.showAlias) {
        Column({ space: 6 }) {
          Text('节点备注（可选）')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.flag'))
              .fontSize(16)
              .fontColor([this.getFieldIconColor('alias')])
              .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.aliasFocusTick)
              .animation({ duration: 180, curve: Curve.EaseOut })
            TextInput({ placeholder: '例如：家里 NAS / 客厅服务器', text: this.serverName })
              .layoutWeight(1)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor(Color.Transparent)
              .fontSize(14)
              .padding(0)
              .maxLength(64)
              .onFocus(() => {
                this.focusedField = 'alias';
                this.aliasFocusTick += 1;
              })
              .onBlur(() => {
                if (this.focusedField === 'alias') {
                  this.focusedField = '';
                }
              })
              .onChange((value: string) => {
                this.serverName = value;
              })
          }
          .width('100%')
          .height(46)
          .padding({ left: 14, right: 14 })
          .borderRadius(14)
          .backgroundColor(this.getFieldBgColor('alias'))
          .border({
            width: this.focusedField === 'alias' ? 1.5 : 1,
            color: this.getFieldBorderColor('alias')
          })
          .animation({ duration: 180, curve: Curve.EaseOut })
        }
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ y: -8 }))
        )
      }

      // Segmented auth mode switcher
      this.authModeSegmentedSwitch()

      // Credential inputs (HarmonyOS Password Vault auto-fill enabled)
      if (this.authMode === 'credentials') {
        Column({ space: 12 }) {
          Column({ space: 6 }) {
            Text('用户名')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')

            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.person'))
                .fontSize(16)
                .fontColor([this.getFieldIconColor('username')])
                .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.userFocusTick)
                .animation({ duration: 180, curve: Curve.EaseOut })
              TextInput({ placeholder: 'admin', text: this.username })
                .type(InputType.USER_NAME)
                .enableAutoFill(true)
                .layoutWeight(1)
                .placeholderColor($r('app.color.text_hint'))
                .fontColor($r('app.color.text_primary'))
                .caretColor($r('app.color.accent_color'))
                .backgroundColor(Color.Transparent)
                .fontSize(14)
                .padding(0)
                .maxLength(128)
                .onFocus(() => {
                  this.focusedField = 'username';
                  this.userFocusTick += 1;
                })
                .onBlur(() => {
                  if (this.focusedField === 'username') {
                    this.focusedField = '';
                  }
                })
                .onChange((value: string) => {
                  this.username = value;
                  this.clearError();
                })
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 14 })
            .borderRadius(14)
            .backgroundColor(this.getFieldBgColor('username'))
            .border({
              width: this.focusedField === 'username' ? 1.5 : 1,
              color: this.getFieldBorderColor('username')
            })
            .animation({ duration: 180, curve: Curve.EaseOut })
          }

          Column({ space: 6 }) {
            Text('密码')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')

            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.lock'))
                .fontSize(16)
                .fontColor([this.getFieldIconColor('password')])
                .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.passFocusTick)
                .animation({ duration: 180, curve: Curve.EaseOut })
              TextInput({ placeholder: '输入 WebUI 登录密码', text: this.password })
                .type(InputType.Password)
                .enableAutoFill(true)
                .showPasswordIcon(true)
                .layoutWeight(1)
                .placeholderColor($r('app.color.text_hint'))
                .fontColor($r('app.color.text_primary'))
                .caretColor($r('app.color.accent_color'))
                .backgroundColor(Color.Transparent)
                .fontSize(14)
                .padding(0)
                .maxLength(256)
                .onFocus(() => {
                  this.focusedField = 'password';
                  this.passFocusTick += 1;
                })
                .onBlur(() => {
                  if (this.focusedField === 'password') {
                    this.focusedField = '';
                  }
                })
                .onChange((value: string) => {
                  this.password = value;
                  this.clearError();
                })
                .onSubmit(() => {
                  this.handleConnect();
                })
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 10 })
            .borderRadius(14)
            .backgroundColor(this.getFieldBgColor('password'))
            .border({
              width: this.focusedField === 'password' ? 1.5 : 1,
              color: this.getFieldBorderColor('password')
            })
            .animation({ duration: 180, curve: Curve.EaseOut })
          }
        }
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ x: -10 }))
        )
      } else {
        Column({ space: 6 }) {
          Row() {
            Text('API 密钥')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Blank()
            Text('适用于 qBittorrent 5.x')
              .fontSize(11)
              .fontColor($r('app.color.text_hint'))
          }
          .width('100%')

          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.key'))
              .fontSize(16)
              .fontColor([this.getFieldIconColor('apiKey')])
              .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.keyFocusTick)
              .animation({ duration: 180, curve: Curve.EaseOut })
            TextInput({ placeholder: '粘贴 Bearer API Token', text: this.apiKey })
              .type(InputType.Password)
              .showPasswordIcon(true)
              .layoutWeight(1)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor(Color.Transparent)
              .fontSize(14)
              .padding(0)
              .maxLength(512)
              .onFocus(() => {
                this.focusedField = 'apiKey';
                this.keyFocusTick += 1;
              })
              .onBlur(() => {
                if (this.focusedField === 'apiKey') {
                  this.focusedField = '';
                }
              })
              .onChange((value: string) => {
                this.apiKey = value;
                this.clearError();
              })
              .onSubmit(() => {
                this.handleConnect();
              })
          }
          .width('100%')
          .height(48)
          .padding({ left: 14, right: 10 })
          .borderRadius(14)
          .backgroundColor(this.getFieldBgColor('apiKey'))
          .border({
            width: this.focusedField === 'apiKey' ? 1.5 : 1,
            color: this.getFieldBorderColor('apiKey')
          })
          .animation({ duration: 180, curve: Curve.EaseOut })
        }
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ x: 10 }))
        )
      }

      // Remember credentials row
      Row() {
        Column({ space: 2 }) {
          Text('记住凭据')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text('下次启动自动重连，并支持系统密码保险箱')
            .fontSize(11)
            .fontColor($r('app.color.text_hint'))
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Image(this.rememberPassword ? $r('app.media.tp_knob') : $r('app.media.tp_knob_off'))
          .width(44)
          .height(26)
          .animation({ duration: 180, curve: Curve.EaseOut })
      }
      .width('100%')
      .padding({ top: 2 })
      .accessibilityLevel('yes')
      .accessibilityText('记住凭据')
      .accessibilityChecked(this.rememberPassword)
      .onClick(() => {
        this.triggerHaptic('haptic.effect.soft');
        this.rememberPassword = !this.rememberPassword;
      })

      // Inline animated info hint (from ScanKit / PasteButton)
      if (this.hintMessage.length > 0 && this.errorMessage.length === 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(15)
            .fontColor([$r('app.color.accent_color')])
          Text(this.hintMessage)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_color'))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .borderRadius(12)
        .backgroundColor($r('app.color.dashboard_surface_info'))
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ y: -5 }))
        )
      }

      // Inline animated error banner with PulseSymbolEffect
      if (this.errorMessage.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle_fill'))
            .fontSize(16)
            .fontColor([$r('app.color.error_color')])
            .symbolEffect(new PulseSymbolEffect(), true)
          Text(this.errorMessage)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.error_color'))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .borderRadius(12)
        .backgroundColor($r('app.color.login_error_background'))
        .border({ width: 1, color: $r('app.color.download_warn_border') })
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut })
            .combine(TransitionEffect.translate({ y: -6 }))
        )
      }
    }
    .width('100%')
    .padding(20)
    .borderRadius(24)
    .backgroundColor($r('app.color.card_background'))
    .border({
      width: 1,
      color: this.errorMessage.length > 0 ? $r('app.color.download_warn_border') : $r('app.color.dashboard_border')
    })
    .shadow({
      radius: 24,
      color: $r('app.color.dashboard_shadow'),
      offsetY: 10
    })
    .opacity(this.isLoading ? 0.78 : this.cardOpacity)
    .translate({ x: this.cardShakeX, y: this.cardOffsetY })
    .clip(true)
    .animation({ duration: 200, curve: Curve.EaseOut })
  }

  @Builder
  private primaryActionButton() {
    Row({ space: 8 }) {
      if (this.isLoading) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(Color.White)
        Text('正在连接服务器…')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
      } else if (this.connectSucceeded) {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
          .fontSize(18)
          .fontColor([Color.White])
          .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP), this.connectSucceeded)
        Text('连接成功')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
      } else {
        Text('连接服务器')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
        SymbolGlyph($r('sys.symbol.arrow_right'))
          .fontSize(15)
          .fontColor([Color.White])
      }
    }
    .width('100%')
    .height(52)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .linearGradient({
      angle: 105,
      colors: this.connectSucceeded
        ? [['#16A34A', 0], ['#22C55E', 1]]
        : [['#0A59F7', 0], ['#2563EB', 1]]
    })
    .shadow({
      radius: this.ctaPressed ? 8 : 18,
      color: this.connectSucceeded ? '#3D16A34A' : '#3B0A59F7',
      offsetY: this.ctaPressed ? 3 : 8
    })
    .scale({ x: this.ctaPressed ? 0.97 : 1, y: this.ctaPressed ? 0.97 : 1 })
    .opacity(this.ctaOpacity)
    .translate({ y: this.ctaOffsetY })
    .animation({ curve: curves.springMotion(0.32, 0.74) })
    .onTouch((event: TouchEvent) => {
      if (this.isLoading || this.connectSucceeded) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.ctaPressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.ctaPressed = false;
      }
    })
    .onClick(() => {
      this.handleConnect();
    })
  }

  @Builder
  private wideFeatureItem(icon: Resource, title: string, desc: string) {
    Row({ space: 10 }) {
      Row() {
        SymbolGlyph(icon)
          .fontSize(15)
          .fontColor([$r('app.color.accent_color')])
      }
      .width(34)
      .height(34)
      .borderRadius(10)
      .backgroundColor($r('app.color.dashboard_surface_info'))
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text(desc)
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
  }

  @Builder
  private pageContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.ambientBackground()

      Scroll() {
        Column() {
          Column({ space: 20 }) {
            if (!this.isEmbeddedRoot) {
              Row() {
                Row() {
                  Image($r('app.media.tp_back'))
                    .width(18)
                    .height(18)
                }
                .width(38)
                .height(38)
                .borderRadius(19)
                .justifyContent(FlexAlign.Center)
                .backgroundColor($r('app.color.card_background'))
                .border({ width: 1, color: $r('app.color.dashboard_border') })
                .onClick(() => {
                  AppService.getNavPathStack().pop();
                })
                Blank()
              }
              .width('100%')
            }

            if (TpBreakpoint.isWide(this.windowBreakpoint)) {
              Row({ space: 28 }) {
                Column({ space: 16 }) {
                  this.heroHeader()

                  Column({ space: 12 }) {
                    this.wideFeatureItem($r('sys.symbol.dot_radiowaves_left_and_right'), '多节点实时巡检', '一键查看所有 qBittorrent 节点在线状态与速率')
                    Divider().color($r('app.color.dashboard_border_soft'))
                    this.wideFeatureItem($r('sys.symbol.magnifyingglass'), 'RSS 自动追更 & 全网搜种', '关键词规则匹配与服务端插件一键推送下载')
                    Divider().color($r('app.color.dashboard_border_soft'))
                    this.wideFeatureItem($r('sys.symbol.rectangle_split_2x1'), '折叠屏 / 平板原生双栏', '大屏自适应分栏联动，效率翻倍')
                  }
                  .width('100%')
                  .padding(16)
                  .backgroundColor($r('app.color.card_background'))
                  .border({ width: 1, color: $r('app.color.dashboard_border') })
                  .borderRadius(20)
                  .shadow({ radius: 14, color: $r('app.color.dashboard_shadow'), offsetY: 4 })
                  .opacity(this.heroOpacity)
                }
                .layoutWeight(46)
                .alignItems(HorizontalAlign.Start)

                Column({ space: 16 }) {
                  this.formCard()
                  Column({ space: 12 }) {
                    this.primaryActionButton()
                    Text('支持扫码 / 安全粘贴导入 · 兼容 qBittorrent 4.x / 5.x')
                      .fontSize(11)
                      .fontColor($r('app.color.text_hint'))
                      .textAlign(TextAlign.Center)
                      .width('100%')
                      .opacity(this.ctaOpacity)
                  }
                  .width('100%')
                }
                .layoutWeight(54)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            } else {
              this.heroHeader()

              this.formCard()

              Column({ space: 12 }) {
                this.primaryActionButton()

                Text('支持扫码 / 安全粘贴导入 · 兼容 qBittorrent 4.x / 5.x')
                  .fontSize(11)
                  .fontColor($r('app.color.text_hint'))
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .opacity(this.ctaOpacity)
              }
              .width('100%')
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: TpBreakpoint.isWide(this.windowBreakpoint) ? 980 : 560 })
          .padding({
            top: this.isEmbeddedRoot ? 56 : 44,
            bottom: 40,
            left: 20,
            right: 20
          })
        }
        .width('100%')
        .constraintSize({ minHeight: TpBreakpoint.isWide(this.windowBreakpoint) ? '100%' : 0 })
        .justifyContent(TpBreakpoint.isWide(this.windowBreakpoint) ? FlexAlign.Center : FlexAlign.Start)
        .alignItems(HorizontalAlign.Center)
      }
      .align(TpBreakpoint.isWide(this.windowBreakpoint) ? Alignment.Center : Alignment.Top)
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
