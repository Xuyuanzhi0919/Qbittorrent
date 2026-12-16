import { QbittorrentApi } from '../network/QbittorrentApi';
import { PreferencesStore } from '../store/PreferencesStore';
import { ServerConfig } from '../model/ServerConfig';
import { ServerStatusSnapshot } from '../model/ServerStatusSnapshot';
import { SyncMainData } from '../model/SyncMainData';
import { ApiResult } from '../model/ApiResult';
import { Logger } from '../common/utils/Logger';

export class ConnectionManager {
  private api: QbittorrentApi = new QbittorrentApi();
  private store: PreferencesStore = PreferencesStore.getInstance();
  private currentConfig: ServerConfig | null = null;
  private savedServers: ServerConfig[] = [];
  private _isConnected: boolean = false;
  private reconnectPromise: Promise<boolean> | null = null;

  get isConnected(): boolean {
    return this._isConnected;
  }

  get serverConfig(): ServerConfig | null {
    return this.currentConfig;
  }

  get serverList(): ServerConfig[] {
    return this.savedServers.slice();
  }

  async loadSavedConfig(): Promise<boolean> {
    this.savedServers = await this.store.loadServerList();
    const activeId: string = await this.store.loadActiveServerId();
    if (activeId.length > 0) {
      for (const s of this.savedServers) {
        if (s.id === activeId && s.isValid()) {
          this.currentConfig = s;
          return true;
        }
      }
    }
    if (this.savedServers.length > 0) {
      this.currentConfig = this.savedServers[0];
      return true;
    }
    const config: ServerConfig | null = await this.store.loadServerConfig();
    if (config !== null && config.isValid()) {
      this.currentConfig = config;
      this.savedServers = [config];
      return true;
    }
    return false;
  }

  async refreshSavedServers(): Promise<ServerConfig[]> {
    this.savedServers = await this.store.loadServerList();
    return this.savedServers.slice();
  }

  async connect(
    url: string,
    username: string,
    password: string,
    rememberPassword: boolean = true,
    apiKey: string = '',
    name: string = ''
  ): Promise<ApiResult<string>> {
    Logger.info('Connecting to ' + url);
    if (this._isConnected) {
      const validationApi: QbittorrentApi = new QbittorrentApi(false);
      const validationResult: ApiResult<string> = await validationApi.login(url, username, password, apiKey);
      if (!validationResult.success) {
        Logger.error('Connection validation failed: ' + validationResult.error);
        return validationResult;
      }
      await validationApi.logout();
      await this.api.logout();
      this._isConnected = false;
      this.currentConfig = null;
    }
    const result: ApiResult<string> = await this.api.login(url, username, password, apiKey);
    if (result.success) {
      this._isConnected = true;
      const config: ServerConfig = new ServerConfig(url, username, password, apiKey, name);
      this.currentConfig = config;
      this.upsertServerInList(config);
      await this.store.saveServerConfig(config, rememberPassword);
      await this.store.saveServerList(this.savedServers, rememberPassword);
      await this.store.saveActiveServerId(config.id);
      await this.store.saveRememberPassword(rememberPassword);
      Logger.info('Connected successfully, rememberPassword=' + rememberPassword);
    } else {
      this._isConnected = false;
      this.currentConfig = null;
      Logger.error('Connection failed: ' + result.error);
    }
    return result;
  }

  async switchServer(serverId: string): Promise<ApiResult<string>> {
    const target: ServerConfig | undefined = this.savedServers.find((s: ServerConfig) => s.id === serverId);
    if (target === undefined) {
      return ApiResult.fail<string>('未找到目标服务器配置');
    }
    const remember: boolean = await this.store.loadRememberPassword();
    return await this.connect(target.url, target.username, target.password, remember, target.apiKey, target.name);
  }

  async deleteSavedServer(serverId: string): Promise<void> {
    this.savedServers = this.savedServers.filter((s: ServerConfig) => s.id !== serverId);
    const remember: boolean = await this.store.loadRememberPassword();
    await this.store.saveServerList(this.savedServers, remember);
    if (this.currentConfig !== null && this.currentConfig.id === serverId) {
      await this.disconnect();
    }
  }

  private upsertServerInList(config: ServerConfig): void {
    const next: ServerConfig[] = [];
    let replaced: boolean = false;
    for (const item of this.savedServers) {
      if (item.id === config.id) {
        next.push(config);
        replaced = true;
      } else {
        next.push(item);
      }
    }
    if (!replaced) {
      next.push(config);
    }
    this.savedServers = next;
  }

  async probeAllSavedServers(): Promise<ServerStatusSnapshot[]> {
    const list: ServerConfig[] = this.savedServers.slice();
    const tasks: Promise<ServerStatusSnapshot>[] = [];
    for (const srv of list) {
      tasks.push(this.probeSingleServer(srv));
    }
    return await Promise.all(tasks);
  }

  private async probeSingleServer(srv: ServerConfig): Promise<ServerStatusSnapshot> {
    const snap: ServerStatusSnapshot = new ServerStatusSnapshot(srv.id);
    const startMs: number = Date.now();
    const probeApi: QbittorrentApi = new QbittorrentApi(false);
    try {
      const loginRes: ApiResult<string> = await probeApi.login(srv.url, srv.username, srv.password, srv.apiKey);
      if (!loginRes.success) {
        snap.online = false;
        snap.errorText = loginRes.error || '认证失败';
        return snap;
      }
      const mainRes: ApiResult<SyncMainData> = await probeApi.getMainData(0);
      snap.latencyMs = Math.max(1, Date.now() - startMs);
      if (mainRes.success && mainRes.data !== null) {
        const data: SyncMainData = mainRes.data as SyncMainData;
        snap.online = true;
        if (data.server_state !== null) {
          snap.dlSpeed = data.server_state.dl_info_speed;
          snap.ulSpeed = data.server_state.up_info_speed;
          snap.freeSpaceOnDisk = data.server_state.free_space_on_disk;
        }
        const hashes: string[] = Object.keys(data.torrents);
        snap.totalCount = hashes.length;
        let active: number = 0;
        for (const h of hashes) {
          const patch: Record<string, Object> = data.torrents[h];
          const dlspeedRaw: Object | undefined = patch['dlspeed'];
          if (typeof dlspeedRaw === 'number' && (dlspeedRaw as number) > 0) {
            active++;
          }
        }
        snap.activeCount = active;
      } else {
        snap.online = true;
      }
      await probeApi.logout();
    } catch (_err) {
      snap.online = false;
      snap.errorText = '连接超时';
    }
    return snap;
  }

  async autoReconnect(): Promise<boolean> {
    if (this.reconnectPromise !== null) {
      return await this.reconnectPromise;
    }
    this.reconnectPromise = this.performAutoReconnect();
    try {
      return await this.reconnectPromise;
    } finally {
      this.reconnectPromise = null;
    }
  }

  private async performAutoReconnect(): Promise<boolean> {
    if (this.currentConfig === null) {
      return false;
    }
    const config: ServerConfig = this.currentConfig as ServerConfig;
    if (config.password.length === 0 && config.apiKey.length === 0) {
      return false;
    }
    const result: ApiResult<string> = await this.api.login(config.url, config.username, config.password, config.apiKey);
    if (result.success) {
      this._isConnected = true;
      Logger.info('Auto-reconnect successful');
      return true;
    }
    this._isConnected = false;
    Logger.error('Auto-reconnect failed');
    return false;
  }

  async disconnect(): Promise<void> {
    await this.api.logout();
    this._isConnected = false;
    this.currentConfig = null;
    Logger.info('Disconnected (config preserved)');
  }

  async disconnectAndClear(): Promise<void> {
    await this.api.logout();
    this._isConnected = false;
    this.currentConfig = null;
    await this.store.clearServerConfig();
    Logger.info('Disconnected and config cleared');
  }

  getApi(): QbittorrentApi {
    return this.api;
  }
}
