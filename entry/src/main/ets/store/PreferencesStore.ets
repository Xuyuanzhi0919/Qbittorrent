import { preferences } from '@kit.ArkData';
import { Context } from '@kit.AbilityKit';
import { AppConstants } from '../common/constants/AppConstants';
import { ServerConfig } from '../model/ServerConfig';
import { DownloadTemplate } from '../model/DownloadTemplate';
import { DownloadHistoryRecord } from '../model/DownloadHistoryRecord';
import { TmdbConfig, TmdbMetadata } from '../model/MediaInfo';
import { Logger } from '../common/utils/Logger';

export class PreferencesStore {
  private prefs: preferences.Preferences | null = null;
  private cacheDirPath: string = '';
  private static instance: PreferencesStore | null = null;
  private initPromise: Promise<void> | null = null;
  private initStarted: boolean = false;

  static getInstance(): PreferencesStore {
    if (PreferencesStore.instance === null) {
      PreferencesStore.instance = new PreferencesStore();
    }
    return PreferencesStore.instance;
  }

  async init(context: Context): Promise<void> {
    if (this.initPromise !== null) {
      return this.initPromise;
    }
    this.initStarted = true;
    this.initPromise = this.doInit(context);
    return this.initPromise;
  }

  private async doInit(context: Context): Promise<void> {
    try {
      this.cacheDirPath = context.cacheDir || '';
      this.prefs = await preferences.getPreferences(context, AppConstants.PREFS_NAME);
      Logger.info('PreferencesStore initialized');
    } catch (err) {
      Logger.error('Failed to init PreferencesStore: ' + JSON.stringify(err));
    }
  }

  getCacheDir(): string {
    return this.cacheDirPath;
  }

  async waitForInit(): Promise<void> {
    // 等待 init() 被调用
    let retryCount: number = 0;
    while (!this.initStarted && retryCount < 50) {
      await new Promise<void>(resolve => setTimeout(resolve, 100));
      retryCount++;
    }
    if (!this.initStarted) {
      Logger.error('waitForInit timeout: init() was never called');
      return;
    }
    // 等待 init 完成
    if (this.initPromise !== null) {
      await this.initPromise;
    }
  }

  async saveServerConfig(config: ServerConfig, includePassword: boolean = true): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      Logger.error('saveServerConfig: prefs is null');
      return;
    }
    try {
      const json: Record<string, Object> = config.toJson();
      // 如果不需要保存密码，则清空密码字段
      if (!includePassword) {
        json['password'] = '';
        json['apiKey'] = '';
      }
      const jsonStr: string = JSON.stringify(json);
      await this.prefs.put('server_config', jsonStr);
      await this.prefs.flush();
      Logger.info('Server config saved, includePassword=' + includePassword +
        ', password length=' + (includePassword ? config.password.length : 0) +
        ', apiKey length=' + (includePassword ? config.apiKey.length : 0));
    } catch (err) {
      Logger.error('Failed to save server config: ' + JSON.stringify(err));
    }
  }

  async loadServerConfig(): Promise<ServerConfig | null> {
    await this.waitForInit();
    if (this.prefs === null) {
      Logger.error('loadServerConfig: prefs is null');
      return null;
    }
    try {
      const jsonStr: string = await this.prefs.get('server_config', '') as string;
      if (jsonStr.length === 0) {
        Logger.info('No saved server config found');
        return null;
      }
      const parsed: Record<string, Object> = JSON.parse(jsonStr) as Record<string, Object>;
      const config: ServerConfig = ServerConfig.fromJson(parsed);
      Logger.info('Server config loaded: url=' + config.url +
        ', username=' + config.username +
        ', password length=' + config.password.length +
        ', apiKey length=' + config.apiKey.length);
      return config;
    } catch (err) {
      Logger.error('Failed to load server config: ' + JSON.stringify(err));
      return null;
    }
  }

  async clearServerConfig(): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.delete('server_config');
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to clear server config: ' + JSON.stringify(err));
    }
  }

  async saveServerList(configs: ServerConfig[], includePassword: boolean = true): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      const serialized: Record<string, Object>[] = [];
      for (const cfg of configs) {
        const json: Record<string, Object> = cfg.toJson();
        if (!includePassword) {
          json['password'] = '';
          json['apiKey'] = '';
        }
        serialized.push(json);
      }
      await this.prefs.put('server_list', JSON.stringify(serialized));
      await this.prefs.flush();
      Logger.info('Server list saved: count=' + serialized.length);
    } catch (err) {
      Logger.error('Failed to save server list: ' + JSON.stringify(err));
    }
  }

  async loadServerList(): Promise<ServerConfig[]> {
    await this.waitForInit();
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get('server_list', '') as string;
      const list: ServerConfig[] = [];
      if (raw.length > 0) {
        const parsed: Object[] = JSON.parse(raw) as Object[];
        for (const item of parsed) {
          if (item !== null && item !== undefined && typeof item === 'object') {
            const cfg: ServerConfig = ServerConfig.fromJson(item as Record<string, Object>);
            if (cfg.isValid()) {
              list.push(cfg);
            }
          }
        }
      }
      if (list.length === 0) {
        const legacy: ServerConfig | null = await this.loadServerConfig();
        if (legacy !== null && legacy.isValid()) {
          list.push(legacy);
        }
      }
      return list;
    } catch (err) {
      Logger.error('Failed to load server list: ' + JSON.stringify(err));
      return [];
    }
  }

  async saveActiveServerId(serverId: string): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('active_server_id', serverId);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save active_server_id: ' + JSON.stringify(err));
    }
  }

  async loadActiveServerId(): Promise<string> {
    await this.waitForInit();
    if (this.prefs === null) {
      return '';
    }
    try {
      return await this.prefs.get('active_server_id', '') as string;
    } catch (_err) {
      return '';
    }
  }

  async savePollingInterval(intervalMs: number): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(AppConstants.KEY_POLLING_INTERVAL, intervalMs);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save polling interval: ' + JSON.stringify(err));
    }
  }

  async loadPollingInterval(): Promise<number> {
    await this.waitForInit();
    if (this.prefs === null) {
      return AppConstants.DEFAULT_POLLING_INTERVAL;
    }
    try {
      return await this.prefs.get(AppConstants.KEY_POLLING_INTERVAL, AppConstants.DEFAULT_POLLING_INTERVAL) as number;
    } catch (err) {
      return AppConstants.DEFAULT_POLLING_INTERVAL;
    }
  }

  async saveRememberPassword(remember: boolean): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      Logger.error('saveRememberPassword: prefs is null');
      return;
    }
    try {
      await this.prefs.put('remember_password', remember);
      await this.prefs.flush();
      Logger.info('remember_password saved: ' + remember);
    } catch (err) {
      Logger.error('Failed to save remember_password: ' + JSON.stringify(err));
    }
  }

  async loadRememberPassword(): Promise<boolean> {
    await this.waitForInit();
    if (this.prefs === null) {
      Logger.error('loadRememberPassword: prefs is null');
      return true; // 默认记住密码
    }
    try {
      const value: boolean = await this.prefs.get('remember_password', true) as boolean;
      Logger.info('remember_password loaded: ' + value);
      return value;
    } catch (err) {
      Logger.error('Failed to load remember_password: ' + JSON.stringify(err));
      return true;
    }
  }

  async saveDownloadTemplates(templates: DownloadTemplate[]): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      const serialized: Record<string, Object>[] = [];
      for (const tpl of templates) {
        if (tpl.name.trim().length > 0) {
          serialized.push(tpl.toJson());
        }
      }
      await this.prefs.put('download_templates', JSON.stringify(serialized));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save download_templates: ' + JSON.stringify(err));
    }
  }

  async loadDownloadTemplates(): Promise<DownloadTemplate[]> {
    await this.waitForInit();
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get('download_templates', '') as string;
      if (raw.length === 0) {
        return [];
      }
      const parsed: Object[] = JSON.parse(raw) as Object[];
      const list: DownloadTemplate[] = [];
      for (const item of parsed) {
        if (item !== null && item !== undefined && typeof item === 'object') {
          const tpl: DownloadTemplate = DownloadTemplate.fromJson(item as Record<string, Object>);
          if (tpl.name.trim().length > 0) {
            list.push(tpl);
          }
        }
      }
      return list;
    } catch (err) {
      Logger.error('Failed to load download_templates: ' + JSON.stringify(err));
      return [];
    }
  }

  async saveWidgetFormIds(formIds: string[]): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('widget_form_ids', JSON.stringify(formIds));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save widget_form_ids: ' + JSON.stringify(err));
    }
  }

  async saveWidgetWideFormIds(wideFormIds: string[]): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('widget_wide_form_ids', JSON.stringify(wideFormIds));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save widget_wide_form_ids: ' + JSON.stringify(err));
    }
  }

  async loadWidgetWideFormIds(): Promise<string[]> {
    await this.waitForInit();
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get('widget_wide_form_ids', '') as string;
      if (raw.length === 0) {
        return [];
      }
      const arr: Object = JSON.parse(raw) as Object;
      if (!Array.isArray(arr)) {
        return [];
      }
      const out: string[] = [];
      for (const item of arr as Object[]) {
        if (typeof item === 'string' && (item as string).length > 0) {
          out.push(item as string);
        }
      }
      return out;
    } catch (_err) {
      return [];
    }
  }

  async loadWidgetFormIds(): Promise<string[]> {
    await this.waitForInit();
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get('widget_form_ids', '') as string;
      if (raw.length === 0) {
        return [];
      }
      const parsed: Object[] = JSON.parse(raw) as Object[];
      const ids: string[] = [];
      for (const item of parsed) {
        if (typeof item === 'string' && (item as string).length > 0) {
          ids.push(item as string);
        }
      }
      return ids;
    } catch (_err) {
      return [];
    }
  }

  async saveWidgetSnapshot(snapshotJson: string): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('widget_snapshot', snapshotJson);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save widget_snapshot: ' + JSON.stringify(err));
    }
  }

  async loadWidgetSnapshot(): Promise<string> {
    await this.waitForInit();
    if (this.prefs === null) {
      return '';
    }
    try {
      return await this.prefs.get('widget_snapshot', '') as string;
    } catch (_err) {
      return '';
    }
  }

  async loadPushedDownloadKeys(): Promise<string[]> {
    await this.waitForInit();
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get('pushed_download_keys', '') as string;
      if (raw.length === 0) {
        return [];
      }
      const parsed: Object[] = JSON.parse(raw) as Object[];
      const keys: string[] = [];
      for (const item of parsed) {
        if (typeof item === 'string' && (item as string).length > 0) {
          keys.push(item as string);
        }
      }
      return keys;
    } catch (_err) {
      return [];
    }
  }

  async savePushedDownloadKeys(keys: string[]): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      const trimmed: string[] = keys.length > 500 ? keys.slice(keys.length - 500) : keys;
      await this.prefs.put('pushed_download_keys', JSON.stringify(trimmed));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save pushed_download_keys: ' + JSON.stringify(err));
    }
  }

  async saveAppLockEnabled(enabled: boolean): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('app_lock_enabled', enabled);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save app_lock_enabled: ' + JSON.stringify(err));
    }
  }

  async loadAppLockEnabled(): Promise<boolean> {
    await this.waitForInit();
    if (this.prefs === null) {
      return false;
    }
    try {
      return await this.prefs.get('app_lock_enabled', false) as boolean;
    } catch (_err) {
      return false;
    }
  }

  async loadDownloadHistory(): Promise<DownloadHistoryRecord[]> {
    await this.waitForInit();
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get('download_history_records', '') as string;
      if (raw.length === 0) {
        return [];
      }
      const parsed: Object[] = JSON.parse(raw) as Object[];
      const records: DownloadHistoryRecord[] = [];
      for (const item of parsed) {
        if (item !== null && item !== undefined && typeof item === 'object') {
          const rec: DownloadHistoryRecord = DownloadHistoryRecord.fromJson(item as Record<string, Object>);
          if (rec.key.length > 0 || rec.title.length > 0) {
            records.push(rec);
          }
        }
      }
      return records;
    } catch (_err) {
      return [];
    }
  }

  async appendDownloadHistory(record: DownloadHistoryRecord): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    const existing: DownloadHistoryRecord[] = await this.loadDownloadHistory();
    const filtered: DownloadHistoryRecord[] = existing.filter((r: DownloadHistoryRecord) => r.key !== record.key);
    filtered.unshift(record);
    const trimmed: DownloadHistoryRecord[] = filtered.length > 300 ? filtered.slice(0, 300) : filtered;
    await this.saveDownloadHistoryList(trimmed);
  }

  async removeDownloadHistory(record: DownloadHistoryRecord): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    const existing: DownloadHistoryRecord[] = await this.loadDownloadHistory();
    const nextHistory: DownloadHistoryRecord[] = existing.filter((r: DownloadHistoryRecord) => r.key !== record.key);
    await this.saveDownloadHistoryList(nextHistory);

    const existingKeys: string[] = await this.loadPushedDownloadKeys();
    const nextKeys: string[] = existingKeys.filter((k: string) =>
      k !== record.key &&
      (record.hash.length === 0 || k !== record.hash) &&
      (record.url.length === 0 || k !== record.url)
    );
    await this.savePushedDownloadKeys(nextKeys);
  }

  async clearDownloadHistory(): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    await this.saveDownloadHistoryList([]);
    await this.savePushedDownloadKeys([]);
  }

  private async saveDownloadHistoryList(list: DownloadHistoryRecord[]): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      const serialized: Record<string, Object>[] = [];
      for (const item of list) {
        serialized.push(item.toJson());
      }
      await this.prefs.put('download_history_records', JSON.stringify(serialized));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save download_history_records: ' + JSON.stringify(err));
    }
  }

  async saveDownloadViewMode(mode: string): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('download_view_mode', mode);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save download_view_mode: ' + JSON.stringify(err));
    }
  }

  async loadDownloadViewMode(): Promise<string> {
    await this.waitForInit();
    if (this.prefs === null) {
      return 'media';
    }
    try {
      const mode: string = await this.prefs.get('download_view_mode', 'media') as string;
      if (mode === 'classic' || mode === 'compact') {
        return mode;
      }
      return 'media';
    } catch (err) {
      return 'media';
    }
  }

  async saveLiveProgressEnabled(enabled: boolean): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put('live_progress_enabled', enabled);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save live_progress_enabled: ' + JSON.stringify(err));
    }
  }

  async loadLiveProgressEnabled(): Promise<boolean> {
    await this.waitForInit();
    if (this.prefs === null) {
      return true;
    }
    try {
      return await this.prefs.get('live_progress_enabled', true) as boolean;
    } catch (err) {
      return true;
    }
  }

  async saveThemeModeIndex(index: number): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      const normalized: number = index === 1 || index === 2 ? index : 0;
      await this.prefs.put('theme_mode_index', normalized);
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save theme_mode_index: ' + JSON.stringify(err));
    }
  }

  async loadThemeModeIndex(): Promise<number> {
    await this.waitForInit();
    if (this.prefs === null) {
      return 0;
    }
    try {
      const raw: number = await this.prefs.get('theme_mode_index', 0) as number;
      return raw === 1 || raw === 2 ? raw : 0;
    } catch (err) {
      return 0;
    }
  }

  async saveTmdbConfig(config: TmdbConfig): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      const obj: Record<string, Object> = {
        'apiKey': config.apiKey.trim(),
        'apiBaseUrl': config.apiBaseUrl.trim(),
        'imageBaseUrl': config.imageBaseUrl.trim(),
        'enableBangumi': config.enableBangumi,
        'enableDouban': config.enableDouban,
        'enableFreeFallback': config.enableFreeFallback
      };
      await this.prefs.put('tmdb_config', JSON.stringify(obj));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save tmdb_config: ' + JSON.stringify(err));
    }
  }

  async loadTmdbConfig(): Promise<TmdbConfig> {
    const config: TmdbConfig = new TmdbConfig();
    await this.waitForInit();
    if (this.prefs === null) {
      return config;
    }
    try {
      const raw: string = await this.prefs.get('tmdb_config', '') as string;
      if (raw.length === 0) {
        return config;
      }
      const parsed: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      if (typeof parsed['apiKey'] === 'string') {
        config.apiKey = parsed['apiKey'] as string;
      }
      if (typeof parsed['apiBaseUrl'] === 'string' && (parsed['apiBaseUrl'] as string).trim().length > 0) {
        config.apiBaseUrl = parsed['apiBaseUrl'] as string;
      }
      if (typeof parsed['imageBaseUrl'] === 'string' && (parsed['imageBaseUrl'] as string).trim().length > 0) {
        config.imageBaseUrl = parsed['imageBaseUrl'] as string;
      }
      if (typeof parsed['enableBangumi'] === 'boolean') {
        config.enableBangumi = parsed['enableBangumi'] as boolean;
      }
      if (typeof parsed['enableDouban'] === 'boolean') {
        config.enableDouban = parsed['enableDouban'] as boolean;
      }
      if (typeof parsed['enableFreeFallback'] === 'boolean') {
        config.enableFreeFallback = parsed['enableFreeFallback'] as boolean;
      }
    } catch (err) {
      Logger.error('Failed to load tmdb_config: ' + JSON.stringify(err));
    }
    return config;
  }

  async saveTmdbCache(entries: TmdbMetadata[]): Promise<void> {
    await this.waitForInit();
    if (this.prefs === null) {
      return;
    }
    try {
      const trimmed: TmdbMetadata[] = entries.length > 120 ? entries.slice(0, 120) : entries;
      const serialized: Record<string, Object>[] = [];
      for (let i: number = 0; i < trimmed.length; i++) {
        serialized.push(trimmed[i].toJson());
      }
      await this.prefs.put('tmdb_meta_cache', JSON.stringify(serialized));
      await this.prefs.flush();
    } catch (err) {
      Logger.error('Failed to save tmdb_meta_cache: ' + JSON.stringify(err));
    }
  }

  async loadTmdbCache(): Promise<TmdbMetadata[]> {
    const result: TmdbMetadata[] = [];
    await this.waitForInit();
    if (this.prefs === null) {
      return result;
    }
    try {
      const raw: string = await this.prefs.get('tmdb_meta_cache', '') as string;
      if (raw.length === 0) {
        return result;
      }
      const arr: Object = JSON.parse(raw) as Object;
      if (!Array.isArray(arr)) {
        return result;
      }
      const list: Object[] = arr as Object[];
      for (let i: number = 0; i < list.length; i++) {
        const item: Object = list[i];
        if (item !== null && item !== undefined && typeof item === 'object') {
          result.push(TmdbMetadata.fromJson(item as Record<string, Object>));
        }
      }
    } catch (err) {
      Logger.error('Failed to load tmdb_meta_cache: ' + JSON.stringify(err));
    }
    return result;
  }
}
