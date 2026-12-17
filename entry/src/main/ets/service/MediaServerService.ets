import { http } from '@kit.NetworkKit';
import { MediaPathMapper, MediaServerConfig } from '../model/MediaServerModel';
import { PreferencesStore } from '../store/PreferencesStore';
import { Logger } from '../common/utils/Logger';

export class MediaServerActionResult {
  success: boolean = false;
  latencyMs: number = 0;
  message: string = '';
}

export class MediaServerService {
  private static instance: MediaServerService | null = null;
  private config: MediaServerConfig = new MediaServerConfig();
  private initialized: boolean = false;
  private initPromise: Promise<void> | null = null;
  private lastAutoRefreshMs: number = 0;

  static getInstance(): MediaServerService {
    if (MediaServerService.instance === null) {
      MediaServerService.instance = new MediaServerService();
    }
    return MediaServerService.instance;
  }

  async ensureInitialized(): Promise<void> {
    if (this.initialized) {
      return;
    }
    if (this.initPromise !== null) {
      return this.initPromise;
    }
    this.initPromise = this.doInit();
    await this.initPromise;
  }

  private async doInit(): Promise<void> {
    this.config = await PreferencesStore.getInstance().loadMediaServerConfig();
    this.initialized = true;
  }

  getConfig(): MediaServerConfig {
    return this.config;
  }

  async updateConfig(next: MediaServerConfig): Promise<void> {
    await this.ensureInitialized();
    this.config = next;
    await PreferencesStore.getInstance().saveMediaServerConfig(next);
  }

  buildWatchUrl(savePath: string, torrentName: string): string {
    if (this.config.hasPlayMapping()) {
      return MediaPathMapper.mapToPlayUrl(
        savePath,
        torrentName,
        this.config.nasRootPath,
        this.config.playBaseUrl
      );
    }
    if (this.config.isServerConfigured()) {
      return this.config.getNormalizedServerUrl();
    }
    return '';
  }

  async testConnection(cfg: MediaServerConfig): Promise<MediaServerActionResult> {
    const res: MediaServerActionResult = new MediaServerActionResult();
    if (!cfg.isServerConfigured()) {
      res.message = '请填写服务器地址与 API Key / Token';
      return res;
    }
    const base: string = cfg.getNormalizedServerUrl();
    const start: number = Date.now();
    const req: http.HttpRequest = http.createHttp();
    try {
      let url: string = `${base}/System/Info`;
      const headers: Record<string, string> = { 'Accept': 'application/json' };
      if (cfg.serverType === 'plex') {
        url = `${base}/identity?X-Plex-Token=${encodeURIComponent(cfg.apiKey.trim())}`;
      } else {
        headers['X-Emby-Token'] = cfg.apiKey.trim();
      }
      const response: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        connectTimeout: 6000,
        readTimeout: 6000
      });
      res.latencyMs = Date.now() - start;
      if (response.responseCode >= 200 && response.responseCode < 300) {
        res.success = true;
        res.message = `${cfg.getServerTypeLabel()} 连接成功（${res.latencyMs} ms）`;
      } else if (response.responseCode === 401 || response.responseCode === 403) {
        res.message = 'API Key / Token 无效或无管理员权限';
      } else {
        res.message = `连接失败（HTTP ${response.responseCode}）`;
      }
    } catch (_err) {
      res.latencyMs = Date.now() - start;
      res.message = '无法连接到媒体服务器，请检查地址与网络';
    } finally {
      req.destroy();
    }
    return res;
  }

  async triggerLibraryRefresh(overrideConfig?: MediaServerConfig): Promise<MediaServerActionResult> {
    await this.ensureInitialized();
    const cfg: MediaServerConfig = overrideConfig !== undefined ? overrideConfig : this.config;
    const res: MediaServerActionResult = new MediaServerActionResult();
    if (!cfg.isServerConfigured()) {
      res.message = '尚未配置媒体服务器';
      return res;
    }
    const base: string = cfg.getNormalizedServerUrl();
    const start: number = Date.now();
    const req: http.HttpRequest = http.createHttp();
    try {
      let url: string = `${base}/Library/Refresh`;
      let method: http.RequestMethod = http.RequestMethod.POST;
      const headers: Record<string, string> = { 'Accept': 'application/json' };
      if (cfg.serverType === 'plex') {
        url = `${base}/library/sections/all/refresh?X-Plex-Token=${encodeURIComponent(cfg.apiKey.trim())}`;
        method = http.RequestMethod.GET;
      } else {
        headers['X-Emby-Token'] = cfg.apiKey.trim();
      }
      const response: http.HttpResponse = await req.request(url, {
        method: method,
        header: headers,
        connectTimeout: 6000,
        readTimeout: 6000
      });
      res.latencyMs = Date.now() - start;
      if (response.responseCode >= 200 && response.responseCode < 300) {
        res.success = true;
        res.message = `已通知 ${cfg.getServerTypeLabel()} 扫描入库`;
      } else {
        res.message = `触发扫描失败（HTTP ${response.responseCode}）`;
      }
    } catch (err) {
      Logger.warn(`MediaServerService triggerLibraryRefresh failed: ${JSON.stringify(err)}`);
      res.message = '请求媒体服务器超时';
    } finally {
      req.destroy();
    }
    return res;
  }

  async triggerAutoRefreshIfEnabled(): Promise<void> {
    await this.ensureInitialized();
    if (!this.config.isServerConfigured() || !this.config.autoRefreshOnComplete) {
      return;
    }
    const now: number = Date.now();
    if (now - this.lastAutoRefreshMs < 30000) {
      return;
    }
    this.lastAutoRefreshMs = now;
    await this.triggerLibraryRefresh();
  }
}
