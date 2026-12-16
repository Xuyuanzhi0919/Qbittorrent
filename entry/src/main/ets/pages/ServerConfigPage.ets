import { ConnectionManager } from '../service/ConnectionManager';
import { ServerConfig } from '../model/ServerConfig';
import { AppService } from './Index';
import { Logger } from '../common/utils/Logger';
import { PreferencesStore } from '../store/PreferencesStore';

@Component
export struct ServerConfigPage {
  @Prop isEmbeddedRoot: boolean = false;
  private connectionManager: ConnectionManager = AppService.getConnectionManager();
  private store: PreferencesStore = PreferencesStore.getInstance();
  @StorageLink('isConnected') isConnected: boolean = false;
  @StorageLink('guestMode') guestMode: boolean = false;
  @State serverName: string = '';
  @State serverUrl: string = '';
  @State username: string = '';
  @State password: string = '';
  @State apiKey: string = '';
  @State savedServers: ServerConfig[] = [];
  @State rememberPassword: boolean = true;
  @State isLoading: boolean = false;
  @State errorMessage: string = '';
  @State showAlias: boolean = false;

  async aboutToAppear(): Promise<void> {
    // 先加载记住密码设置
    this.rememberPassword = await this.store.loadRememberPassword();
    this.savedServers = await this.connectionManager.refreshSavedServers();
    Logger.info('ServerConfigPage: rememberPassword=' + this.rememberPassword);

    const config = this.connectionManager.serverConfig;
    Logger.info('ServerConfigPage: config=' + (config ? 'not null' : 'null'));
    if (config !== null) {
      this.serverName = config.name;
      this.serverUrl = config.url;
      this.username = config.username;
      Logger.info('ServerConfigPage: url=' + config.url + ', username=' + config.username + ', password length=' + config.password.length);
      // 只有在用户之前选择了记住密码时才填充密码
      if (this.rememberPassword) {
        this.password = config.password;
        this.apiKey = config.apiKey;
        Logger.info('ServerConfigPage: password loaded, length=' + this.password.length + ', apiKey length=' + this.apiKey.length);
      } else {
        this.password = '';
        this.apiKey = '';
        Logger.info('ServerConfigPage: password not loaded (rememberPassword=false)');
      }
    }

  }

  private async handleConnect(): Promise<void> {
    if (this.serverUrl.trim().length === 0) {
      this.errorMessage = '请输入服务器地址';
      return;
    }
    const trimmedApiKey: string = this.apiKey.trim();
    if (trimmedApiKey.length === 0 && this.username.trim().length === 0) {
      this.errorMessage = '请输入用户名，或填写 API 密钥';
      return;
    }
    // 长度校验
    if (this.username.trim().length > 128) {
      this.errorMessage = '用户名不能超过128个字符';
      return;
    }
    if (this.password.length > 256) {
      this.errorMessage = '密码不能超过256个字符';
      return;
    }
    if (this.apiKey.length > 512) {
      this.errorMessage = 'API 密钥不能超过512个字符';
      return;
    }

    this.isLoading = true;
    this.errorMessage = '';

    Logger.info('ServerConfigPage: connecting with rememberPassword=' + this.rememberPassword);

    const result = await this.connectionManager.connect(
      this.serverUrl.trim(),
      this.username.trim(),
      this.password,
      this.rememberPassword,
      trimmedApiKey,
      this.serverName.trim()
    );

    if (result.success) {
      await AppService.getService().bootstrapAfterConnect();
      this.isConnected = true;
      this.guestMode = false;
      Logger.info('ServerConfigPage: connection successful');
      // 连接成功后返回主页
      AppStorage.setOrCreate('currentTabIndex', 0);
      AppService.getNavPathStack().clear();
    } else {
      this.isConnected = this.connectionManager.isConnected;
      this.errorMessage = result.error || '连接失败';
      Logger.error('ServerConfigPage: connection failed: ' + this.errorMessage);
    }
    this.isLoading = false;
  }

  private enterDemoMode(): void {
    this.errorMessage = '';
    this.isConnected = false;
    this.guestMode = true;
    AppStorage.setOrCreate('currentTabIndex', 0);
    AppService.getNavPathStack().clear();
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
  private pageContent() {
      Scroll() {
      Column({ space: 20 }) {
        Column({ space: 8 }) {
          Row() {
            Image($r('app.media.tp_bolt')).width(26).height(26)
          }
          .width(56).height(56).borderRadius(18).justifyContent(FlexAlign.Center)
          .linearGradient({ angle: 110, colors: [['#0A59F7', 0], ['#3B82F6', 1]] })
          Text('TorrentPilot').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Text('连接你的 qBittorrent 服务器').fontSize(13).fontColor($r('app.color.text_secondary'))
        }
        .height(143).justifyContent(FlexAlign.Center)

        Column({ space: 14 }) {
          if (this.savedServers.length > 0) {
            Scroll() {
              Row({ space: 8 }) {
                ForEach(this.savedServers, (srv: ServerConfig) => {
                  Text(srv.getDisplayName())
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.serverUrl === srv.url && this.username === srv.username
                      ? $r('app.color.tab_active_fg') : $r('app.color.accent_color'))
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .backgroundColor(this.serverUrl === srv.url && this.username === srv.username
                      ? $r('app.color.accent_color') : $r('app.color.dashboard_surface_info'))
                    .borderRadius(999)
                    .onClick(() => {
                      this.serverName = srv.name;
                      this.serverUrl = srv.url;
                      this.username = srv.username;
                      this.password = this.rememberPassword ? srv.password : '';
                      this.apiKey = this.rememberPassword ? srv.apiKey : '';
                      this.errorMessage = '';
                    })
                }, (srv: ServerConfig) => srv.id)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }

          Column({ space: 5 }) {
            Row() {
              Text('服务器地址').fontSize(12).fontColor($r('app.color.text_secondary'))
              Blank()
              Text(this.showAlias ? '收起备注' : '备注名称').fontSize(12).fontColor($r('app.color.accent_color'))
                .onClick(() => { this.showAlias = !this.showAlias; })
            }
            .width('100%')
            TextInput({ placeholder: 'http://192.168.1.100:8080', text: this.serverUrl })
              .type(InputType.URL)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor($r('app.color.login_input_background'))
              .border({
                width: 1,
                color: $r('app.color.login_input_border')
              })
              .borderRadius(14)
              .height(43).fontSize(14)
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => {
                this.serverUrl = value;
                this.errorMessage = '';
              })
          }

          Column({ space: 5 }) {
            Text('用户名')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextInput({ placeholder: 'admin', text: this.username })
              .type(InputType.USER_NAME)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor($r('app.color.login_input_background'))
              .border({
                width: 1,
                color: $r('app.color.login_input_border')
              })
              .borderRadius(14)
              .height(43).fontSize(14)
              .padding({ left: 16, right: 16 })
              .maxLength(128)
              .onChange((value: string) => {
                this.username = value;
                this.errorMessage = '';
              })
          }

          Column({ space: 5 }) {
            Text('密码')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextInput({ placeholder: '输入密码', text: this.password })
              .type(InputType.Password)
              .showPasswordIcon(true)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor($r('app.color.login_input_background'))
              .border({
                width: 1,
                color: $r('app.color.login_input_border')
              })
              .borderRadius(14)
              .height(43).fontSize(14)
              .padding({ left: 16, right: 16 })
              .maxLength(256)
              .onChange((value: string) => {
                this.password = value;
                this.errorMessage = '';
              })
          }

          Column({ space: 5 }) {
            Text('API 密钥（qB 5.x 可选）')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextInput({ placeholder: '留空则使用账号密码登录', text: this.apiKey })
              .type(InputType.Password)
              .showPasswordIcon(true)
              .placeholderColor($r('app.color.text_hint'))
              .fontColor($r('app.color.text_primary'))
              .caretColor($r('app.color.accent_color'))
              .backgroundColor($r('app.color.login_input_background'))
              .border({
                width: 1,
                color: $r('app.color.login_input_border')
              })
              .borderRadius(14)
              .height(43).fontSize(14)
              .padding({ left: 16, right: 16 })
              .maxLength(512)
              .onChange((value: string) => {
                this.apiKey = value;
                this.errorMessage = '';
              })
          }

          if (this.showAlias) {
            Column({ space: 5 }) {
              Text('备注名称（可选）')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              TextInput({ placeholder: '例如：家里 NAS / Seedbox', text: this.serverName })
                .placeholderColor($r('app.color.text_hint'))
                .fontColor($r('app.color.text_primary'))
                .caretColor($r('app.color.accent_color'))
                .backgroundColor($r('app.color.login_input_background'))
                .border({
                  width: 1,
                  color: $r('app.color.login_input_border')
                })
                .borderRadius(16)
                .height(48)
                .padding({ left: 16, right: 16 })
                .maxLength(64)
                .onChange((value: string) => {
                  this.serverName = value;
                })
            }

          }
          Row() {
            Text('记住凭据（自动重连）').fontSize(14).fontColor($r('app.color.text_primary'))
            Blank()
            Image(this.rememberPassword ? $r('app.media.tp_knob') : $r('app.media.tp_knob_off'))
              .width(44).height(26)
          }
          .width('100%').height(32)
          .accessibilityLevel('yes').accessibilityText('记住凭据').accessibilityChecked(this.rememberPassword)
          .onClick(() => { this.rememberPassword = !this.rememberPassword; })
          if (this.errorMessage.length > 0) {
            Text(this.errorMessage).fontSize(13).fontColor($r('app.color.error_color'))
          }
        }
        .width('100%').padding(18).borderRadius(22)
        .backgroundColor($r('app.color.card_background'))
        .border({ width: 1, color: $r('app.color.dashboard_border') })

        Column({ space: 10 }) {
          Button(this.isLoading ? '正在连接…' : '连接服务器', { type: ButtonType.Normal })
            .width('100%').height(52).borderRadius(16).fontSize(15).fontWeight(FontWeight.Bold)
            .backgroundColor($r('app.color.accent_color')).fontColor(Color.White)
            .enabled(!this.isLoading).onClick(() => { this.handleConnect(); })
          Button('进入示例体验（只读）', { type: ButtonType.Normal })
            .width('100%').height(48).borderRadius(16).fontSize(14)
            .backgroundColor($r('app.color.card_background')).fontColor($r('app.color.accent_color'))
            .border({ width: 1, radius: 16, color: $r('app.color.dashboard_border') })
            .enabled(!this.isLoading).onClick(() => { this.enterDemoMode(); })
        }
      }
      .width('100%').padding({ top: 64, bottom: 40, left: 20, right: 20 })
    }
    .align(Alignment.Top).width('100%').height('100%').scrollBar(BarState.Off)
    .backgroundColor($r('app.color.page_background'))
  }
}
