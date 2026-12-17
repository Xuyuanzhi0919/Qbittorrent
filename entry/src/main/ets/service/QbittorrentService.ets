import { ConnectionManager } from './ConnectionManager';
import { TransferInfo } from '../model/TransferInfo';
import { TorrentInfo } from '../model/TorrentInfo';
import { TorrentFile } from '../model/TorrentFile';
import { TorrentTracker } from '../model/TorrentTracker';
import { TorrentPeer } from '../model/TorrentPeer';
import { TorrentProperties } from '../model/TorrentProperties';
import { TorrentPeersSync } from '../model/TorrentPeersSync';
import { SyncMainData } from '../model/SyncMainData';
import { RssFeed } from '../model/RssFeed';
import { RssRule } from '../model/RssRule';
import { SearchPlugin, SearchResultsPage } from '../model/SearchResult';
import { ServerPreferences } from '../model/ServerPreferences';
import { ServerLogEntry, PeerLogEntry } from '../model/ServerLogEntry';
import {
  BatchTrackerResult,
  HealthScanReport,
  TorrentTrackerEntry,
  TrackerHealthHelper,
  TrackerHealthItem
} from '../model/TrackerHealth';
import { ApiResult } from '../model/ApiResult';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/constants/AppConstants';
import { notificationManager } from '@kit.NotificationKit';
import { WidgetDataHelper } from '../widget/WidgetDataHelper';
import { LiveDownloadService } from './LiveDownloadService';
import { MediaServerService } from './MediaServerService';

export class TorrentFilter {
  static readonly ALL: string = 'all';
  static readonly DOWNLOADING: string = 'downloading';
  static readonly COMPLETED: string = 'completed';
  static readonly PAUSED: string = 'paused';
  static readonly ACTIVE: string = 'active';
  static readonly INACTIVE: string = 'inactive';
}

export class QbittorrentService {
  private connectionManager: ConnectionManager;
  private pollingTimer: number = -1;
  private prevDownloadingHashes: string[] = [];
  private notifiedCompletedHashes: string[] = [];
  private mainDataRid: number = 0;
  private syncedTorrents: Record<string, TorrentInfo> = {};
  private lastSyncedTransferInfo: TransferInfo | null = null;

  constructor(connectionManager: ConnectionManager) {
    this.connectionManager = connectionManager;
  }

  private getApi() {
    return this.connectionManager.getApi();
  }

  async bootstrapAfterConnect(): Promise<void> {
    this.resetSyncCache();
    this.prevDownloadingHashes = [];
    this.notifiedCompletedHashes = [];
    if (!this.connectionManager.isConnected) {
      return;
    }
    await this.fetchSyncedTorrentList();
  }

  private async executeWithAuthRetry<T>(action: () => Promise<ApiResult<T>>): Promise<ApiResult<T>> {
    let result: ApiResult<T> = await action();
    if (!result.success && (result.statusCode === 401 || result.statusCode === 403)) {
      const reconnected: boolean = await this.connectionManager.autoReconnect();
      if (reconnected) {
        this.resetSyncCache();
        result = await action();
      }
      if (!result.success && (result.statusCode === 401 || result.statusCode === 403)) {
        AppStorage.setOrCreate('isConnected', false);
      }
    }
    return result;
  }

  async fetchTransferInfo(): Promise<TransferInfo | null> {
    if (!this.connectionManager.isConnected) {
      return null;
    }
    const result: ApiResult<TransferInfo> = await this.executeWithAuthRetry<TransferInfo>(
      () => this.getApi().getTransferInfo()
    );
    if (result.success) {
      return result.data;
    }
    hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `fetchTransferInfo failed: ${result.error}`);
    return null;
  }

  async fetchTorrentList(filter?: string, sort?: string, hashes?: string): Promise<TorrentInfo[]> {
    if (!this.connectionManager.isConnected) {
      this.prevDownloadingHashes = [];
      this.resetSyncCache();
      return [];
    }
    const isUnfiltered: boolean = (filter === undefined || filter.length === 0) &&
      (hashes === undefined || hashes.length === 0);
    if (isUnfiltered) {
      const synced: TorrentInfo[] | null = await this.fetchSyncedTorrentList();
      if (synced !== null) {
        const sortedSynced: TorrentInfo[] = this.sortTorrents(synced, sort);
        this.checkAndNotifyCompletions(sortedSynced);
        return sortedSynced;
      }
    }
    const normalizedFilter: string | undefined = filter !== undefined && filter.length > 0 ? filter : undefined;
    const normalizedHashes: string | undefined = hashes !== undefined && hashes.length > 0 ? hashes : undefined;
    const result: ApiResult<TorrentInfo[]> = await this.executeWithAuthRetry<TorrentInfo[]>(
      () => this.getApi().getTorrentList(normalizedFilter, sort, undefined, normalizedHashes)
    );
    if (result.success) {
      const torrents: TorrentInfo[] = result.data as TorrentInfo[];
      if (isUnfiltered && sort === undefined) {
        this.rebuildSyncCache(torrents);
      }
      if (isUnfiltered) {
        this.checkAndNotifyCompletions(torrents);
      }
      return torrents;
    }
    hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `fetchTorrentList failed: ${result.error}`);
    return [];
  }

  async fetchSyncedTorrentList(): Promise<TorrentInfo[] | null> {
    if (!this.connectionManager.isConnected) {
      this.resetSyncCache();
      return [];
    }
    const result: ApiResult<SyncMainData> = await this.executeWithAuthRetry<SyncMainData>(
      () => this.getApi().getMainData(this.mainDataRid)
    );
    if (!result.success || result.data === null) {
      hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `sync/maindata failed: ${result.error}`);
      return null;
    }

    const data: SyncMainData = result.data as SyncMainData;
    this.mainDataRid = data.rid;
    if (data.full_update) {
      this.syncedTorrents = {};
      this.lastSyncedTransferInfo = null;
    }
    if (data.server_state_patch !== null) {
      if (this.lastSyncedTransferInfo === null) {
        this.lastSyncedTransferInfo = TransferInfo.fromJson(data.server_state_patch);
      } else {
        this.lastSyncedTransferInfo.applyJson(data.server_state_patch);
      }
    } else if (data.server_state !== null) {
      this.lastSyncedTransferInfo = TransferInfo.copyFrom(data.server_state);
    }

    const torrentHashes: string[] = Object.keys(data.torrents);
    for (const hash of torrentHashes) {
      const patch: Record<string, Object> = data.torrents[hash];
      let torrent: TorrentInfo | undefined = this.syncedTorrents[hash];
      if (torrent === undefined) {
        torrent = new TorrentInfo();
        torrent.hash = hash;
      }
      torrent.applyJson(patch);
      if (torrent.hash.length === 0) {
        torrent.hash = hash;
      }
      this.syncedTorrents[hash] = torrent;
    }

    for (const hash of data.torrents_removed) {
      this.removeSyncedTorrent(hash);
    }

    return this.getSyncedTorrentArray();
  }

  getLastSyncedTransferInfo(): TransferInfo | null {
    return this.lastSyncedTransferInfo !== null ? TransferInfo.copyFrom(this.lastSyncedTransferInfo) : null;
  }

  private checkAndNotifyCompletions(torrents: TorrentInfo[]): void {
    const currentDownloading: string[] = [];
    for (const t of torrents) {
      if (t.isDownloading()) {
        currentDownloading.push(t.hash);
      }
    }

    for (const hash of this.prevDownloadingHashes) {
      if (this.notifiedCompletedHashes.includes(hash)) {
        continue;
      }
      let found: TorrentInfo | undefined = undefined;
      for (const t of torrents) {
        if (t.hash === hash) {
          found = t;
          break;
        }
      }
      if (found !== undefined && found.isCompleted()) {
        this.publishCompletionNotification(found);
        this.notifiedCompletedHashes.push(hash);
        if (this.notifiedCompletedHashes.length > 200) {
          this.notifiedCompletedHashes.shift();
        }
      }
    }

    this.prevDownloadingHashes = currentDownloading;
    WidgetDataHelper.pushSnapshotToAllForms(
      WidgetDataHelper.buildSnapshot(this.lastSyncedTransferInfo, torrents)
    );
    LiveDownloadService.getInstance().syncTorrents(torrents);
  }

  private async publishCompletionNotification(torrent: TorrentInfo): Promise<void> {
    let notifId: number = 0;
    for (let i: number = 0; i < torrent.hash.length; i++) {
      notifId = (notifId * 31 + torrent.hash.charCodeAt(i)) % 2000000000;
    }
    notifId = notifId + 1;

    const basicContent: notificationManager.NotificationBasicContent = {
      title: '下载完成',
      text: torrent.name,
    };
    const content: notificationManager.NotificationContent = {
      notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
      normal: basicContent,
    };
    const request: notificationManager.NotificationRequest = {
      id: notifId,
      content: content,
    };
    try {
      await notificationManager.publish(request);
      hilog.info(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `Notification sent: ${torrent.name}`);
    } catch (err) {
      hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `Notification failed: ${JSON.stringify(err)}`);
    }
    MediaServerService.getInstance().triggerAutoRefreshIfEnabled();
  }

  async fetchTorrent(hash: string): Promise<TorrentInfo | null> {
    const torrents: TorrentInfo[] = await this.fetchTorrentList(undefined, undefined, hash);
    if (torrents.length > 0) {
      return torrents[0];
    }
    return null;
  }

  async fetchTorrentProperties(hash: string): Promise<TorrentProperties | null> {
    if (!this.connectionManager.isConnected) {
      return null;
    }
    const result: ApiResult<TorrentProperties> = await this.getApi().getTorrentProperties(hash);
    if (result.success) {
      return result.data;
    }
    return null;
  }

  async fetchTorrentFiles(hash: string): Promise<TorrentFile[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<TorrentFile[]> = await this.getApi().getTorrentFiles(hash);
    if (result.success) {
      return result.data as TorrentFile[];
    }
    return [];
  }

  async fetchTorrentTrackers(hash: string): Promise<TorrentTracker[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<TorrentTracker[]> = await this.getApi().getTorrentTrackers(hash);
    if (result.success) {
      return result.data as TorrentTracker[];
    }
    return [];
  }

  async fetchTorrentPeers(hash: string, rid: number = 0): Promise<TorrentPeersSync | null> {
    if (!this.connectionManager.isConnected) {
      return null;
    }
    const result: ApiResult<TorrentPeersSync> = await this.getApi().getTorrentPeers(hash, rid);
    if (result.success) {
      return result.data;
    }
    return null;
  }

  async addTorrent(
    urls: string,
    savePath?: string,
    category?: string,
    tags?: string,
    paused?: boolean,
    dlLimit?: number,
    upLimit?: number,
    ratioLimit?: number,
    seedingTimeLimit?: number
  ): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().addTorrent(urls, savePath, category, tags, paused, dlLimit, upLimit, ratioLimit, seedingTimeLimit)
    );
    return result.success;
  }

  async pauseTorrents(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().pauseTorrents(hashes);
    return result.success;
  }

  async resumeTorrents(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().resumeTorrents(hashes);
    return result.success;
  }

  async reannounceTorrents(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().reannounceTorrents(hashes);
    return result.success;
  }

  async recheckTorrents(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().recheckTorrents(hashes);
    return result.success;
  }

  async deleteTorrents(hashes: string[], deleteFiles: boolean): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().deleteTorrents(hashes, deleteFiles);
    return result.success;
  }

  async setGlobalDownloadLimit(limitBps: number): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setGlobalDownloadLimit(limitBps);
    return result.success;
  }

  async setGlobalUploadLimit(limitBps: number): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().setGlobalUploadLimit(limitBps)
    );
    return result.success;
  }

  async fetchSpeedLimitsMode(): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<boolean> = await this.executeWithAuthRetry<boolean>(
      () => this.getApi().getSpeedLimitsMode()
    );
    return result.success && result.data === true;
  }

  async toggleSpeedLimitsMode(): Promise<boolean> {
    const result: ApiResult<string> = await this.toggleSpeedLimitsModeWithResult();
    return result.success;
  }

  async toggleSpeedLimitsModeWithResult(): Promise<ApiResult<string>> {
    if (!this.connectionManager.isConnected) {
      return ApiResult.fail<string>('未连接到服务器');
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().toggleSpeedLimitsMode()
    );
    if (!result.success) {
      hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG,
        `toggleSpeedLimitsMode failed: status=${result.statusCode}, error=${result.error}`);
    }
    return result;
  }

  async setFilePriority(hash: string, fileId: number, priority: number): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setFilePriority(hash, fileId, priority);
    return result.success;
  }

  async setDownloadLimit(hash: string, limitBps: number): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setDownloadLimit(hash, limitBps);
    return result.success;
  }

  async setUploadLimit(hash: string, limitBps: number): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setUploadLimit(hash, limitBps);
    return result.success;
  }

  async setShareLimits(hashes: string[], ratioLimit: number, seedingTimeLimit: number): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setShareLimits(hashes, ratioLimit, seedingTimeLimit);
    return result.success;
  }

  async setLocation(hashes: string[], location: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setLocation(hashes, location);
    return result.success;
  }

  async renameTorrent(hash: string, name: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().renameTorrent(hash, name);
    return result.success;
  }

  async fetchCategories(): Promise<string[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<string[]> = await this.getApi().getCategories();
    if (result.success) {
      return result.data as string[];
    }
    return [];
  }

  async createCategory(name: string, savePath: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().createCategory(name, savePath);
    return result.success;
  }

  async removeCategories(names: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().removeCategories(names);
    return result.success;
  }

  async setTorrentCategory(hashes: string[], category: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().setTorrentCategory(hashes, category);
    return result.success;
  }

  async fetchTags(): Promise<string[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<string[]> = await this.getApi().getTags();
    if (result.success) {
      return result.data as string[];
    }
    return [];
  }

  async createTags(tags: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().createTags(tags);
    return result.success;
  }

  async deleteTags(tags: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().deleteTags(tags);
    return result.success;
  }

  async addTags(hashes: string[], tags: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().addTags(hashes, tags);
    return result.success;
  }

  async removeTags(hashes: string[], tags: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().removeTags(hashes, tags);
    return result.success;
  }

  async addTorrentFile(filePath: string, fileName: string, savePath?: string, category?: string, tags?: string, paused?: boolean): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.getApi().addTorrentFile(filePath, fileName, savePath, category, tags, paused);
    return result.success;
  }

  async getVersion(): Promise<string> {
    if (!this.connectionManager.isConnected) {
      return '';
    }
    const result: ApiResult<string> = await this.getApi().getVersion();
    if (result.success) {
      return result.data as string;
    }
    return '';
  }

  async getWebApiVersion(): Promise<string> {
    if (!this.connectionManager.isConnected) {
      return '';
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().getWebApiVersion());
    if (result.success) {
      return result.data as string;
    }
    return '';
  }

  async addTrackers(hash: string, urls: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().addTrackers(hash, urls));
    return result.success;
  }

  async editTracker(hash: string, origUrl: string, newUrl: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().editTracker(hash, origUrl, newUrl));
    return result.success;
  }

  async removeTrackers(hash: string, urls: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().removeTrackers(hash, urls));
    return result.success;
  }

  async batchAddTrackers(hashes: string[], urls: string[]): Promise<BatchTrackerResult> {
    const summary: BatchTrackerResult = new BatchTrackerResult();
    summary.total = hashes.length;
    if (!this.connectionManager.isConnected || hashes.length === 0 || urls.length === 0) {
      summary.failed = hashes.length;
      return summary;
    }
    const chunkSize: number = 4;
    for (let i: number = 0; i < hashes.length; i += chunkSize) {
      const chunk: string[] = hashes.slice(i, i + chunkSize);
      const tasks: Promise<boolean>[] = [];
      for (let j: number = 0; j < chunk.length; j++) {
        tasks.push(this.addTrackers(chunk[j], urls));
      }
      const results: boolean[] = await Promise.all(tasks);
      for (let j: number = 0; j < results.length; j++) {
        if (results[j]) {
          summary.succeeded += 1;
        } else {
          summary.failed += 1;
        }
      }
    }
    return summary;
  }

  async batchReplaceTracker(hashes: string[], findText: string, replaceText: string): Promise<BatchTrackerResult> {
    const summary: BatchTrackerResult = new BatchTrackerResult();
    summary.total = hashes.length;
    const keyword: string = findText.trim();
    if (!this.connectionManager.isConnected || hashes.length === 0 || keyword.length === 0) {
      summary.failed = hashes.length;
      return summary;
    }
    const chunkSize: number = 4;
    for (let i: number = 0; i < hashes.length; i += chunkSize) {
      const chunk: string[] = hashes.slice(i, i + chunkSize);
      const tasks: Promise<number>[] = [];
      for (let j: number = 0; j < chunk.length; j++) {
        tasks.push(this.replaceTrackerForTorrent(chunk[j], keyword, replaceText.trim()));
      }
      const results: number[] = await Promise.all(tasks);
      for (let j: number = 0; j < results.length; j++) {
        if (results[j] === 1) {
          summary.succeeded += 1;
        } else if (results[j] === 0) {
          summary.skipped += 1;
        } else {
          summary.failed += 1;
        }
      }
    }
    return summary;
  }

  private async replaceTrackerForTorrent(hash: string, keyword: string, replacement: string): Promise<number> {
    const trackers: TorrentTracker[] = await this.fetchTorrentTrackers(hash);
    let matchedCount: number = 0;
    let editedCount: number = 0;
    for (let i: number = 0; i < trackers.length; i++) {
      const tr: TorrentTracker = trackers[i];
      if (!TrackerHealthHelper.isRealTrackerUrl(tr.url)) {
        continue;
      }
      if (tr.url.includes(keyword)) {
        matchedCount += 1;
        const newUrl: string = tr.url.split(keyword).join(replacement);
        if (newUrl.length > 0 && newUrl !== tr.url) {
          const ok: boolean = await this.editTracker(hash, tr.url, newUrl);
          if (ok) {
            editedCount += 1;
          }
        }
      }
    }
    if (matchedCount === 0) {
      return 0;
    }
    return editedCount > 0 ? 1 : -1;
  }

  async batchRemoveTrackers(hashes: string[], matchText: string): Promise<BatchTrackerResult> {
    const summary: BatchTrackerResult = new BatchTrackerResult();
    summary.total = hashes.length;
    const keyword: string = matchText.trim();
    if (!this.connectionManager.isConnected || hashes.length === 0 || keyword.length === 0) {
      summary.failed = hashes.length;
      return summary;
    }
    const chunkSize: number = 4;
    for (let i: number = 0; i < hashes.length; i += chunkSize) {
      const chunk: string[] = hashes.slice(i, i + chunkSize);
      const tasks: Promise<number>[] = [];
      for (let j: number = 0; j < chunk.length; j++) {
        tasks.push(this.removeMatchingTrackersForTorrent(chunk[j], keyword));
      }
      const results: number[] = await Promise.all(tasks);
      for (let j: number = 0; j < results.length; j++) {
        if (results[j] === 1) {
          summary.succeeded += 1;
        } else if (results[j] === 0) {
          summary.skipped += 1;
        } else {
          summary.failed += 1;
        }
      }
    }
    return summary;
  }

  private async removeMatchingTrackersForTorrent(hash: string, keyword: string): Promise<number> {
    const trackers: TorrentTracker[] = await this.fetchTorrentTrackers(hash);
    const toRemove: string[] = [];
    for (let i: number = 0; i < trackers.length; i++) {
      const tr: TorrentTracker = trackers[i];
      if (!TrackerHealthHelper.isRealTrackerUrl(tr.url)) {
        continue;
      }
      if (tr.url.includes(keyword)) {
        toRemove.push(tr.url);
      }
    }
    if (toRemove.length === 0) {
      return 0;
    }
    const ok: boolean = await this.removeTrackers(hash, toRemove);
    return ok ? 1 : -1;
  }

  async scanTorrentHealth(
    torrents: TorrentInfo[],
    onProgress?: (done: number, total: number) => void
  ): Promise<HealthScanReport> {
    const report: HealthScanReport = new HealthScanReport();
    report.scannedCount = torrents.length;
    if (!this.connectionManager.isConnected || torrents.length === 0) {
      return report;
    }

    const entries: TorrentTrackerEntry[] = [];
    const issues: TrackerHealthItem[] = [];
    let completed: number = 0;
    const chunkSize: number = 5;

    for (let i: number = 0; i < torrents.length; i += chunkSize) {
      const chunk: TorrentInfo[] = torrents.slice(i, i + chunkSize);
      const tasks: Promise<TorrentTracker[]>[] = [];
      for (let j: number = 0; j < chunk.length; j++) {
        tasks.push(this.fetchTorrentTrackers(chunk[j].hash));
      }
      const trackerLists: TorrentTracker[][] = await Promise.all(tasks);
      for (let j: number = 0; j < chunk.length; j++) {
        const torrent: TorrentInfo = chunk[j];
        const trackers: TorrentTracker[] = trackerLists[j];
        entries.push({ hash: torrent.hash, trackers: trackers });
        const issue: TrackerHealthItem | null = TrackerHealthHelper.classifyTorrentHealth(torrent, trackers);
        if (issue !== null) {
          issues.push(issue);
        }
        completed += 1;
      }
      if (onProgress) {
        onProgress(completed, torrents.length);
      }
    }

    report.issues = issues;
    report.healthyCount = Math.max(0, torrents.length - issues.length);
    report.domains = TrackerHealthHelper.aggregateTrackerDomains(entries);
    return report;
  }

  async toggleSequentialDownload(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().toggleSequentialDownload(hashes));
    return result.success;
  }

  async toggleFirstLastPiecePrio(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().toggleFirstLastPiecePrio(hashes));
    return result.success;
  }

  async setForceStart(hashes: string[], value: boolean): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().setForceStart(hashes, value));
    return result.success;
  }

  async setSuperSeeding(hashes: string[], value: boolean): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().setSuperSeeding(hashes, value));
    return result.success;
  }

  async topPriority(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().topPriority(hashes));
    return result.success;
  }

  async bottomPriority(hashes: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().bottomPriority(hashes));
    return result.success;
  }

  async fetchRssFeeds(withData: boolean = true): Promise<RssFeed[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<RssFeed[]> = await this.executeWithAuthRetry<RssFeed[]>(() => this.getApi().getRssFeeds(withData));
    return result.success && result.data !== null ? result.data : [];
  }

  async addRssFeed(url: string, path: string = ''): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().addRssFeed(url, path));
    return result.success;
  }

  async removeRssItem(path: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().removeRssItem(path));
    return result.success;
  }

  async refreshRssItem(path: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().refreshRssItem(path));
    return result.success;
  }

  async fetchSearchPlugins(): Promise<SearchPlugin[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<SearchPlugin[]> = await this.executeWithAuthRetry<SearchPlugin[]>(() => this.getApi().getSearchPlugins());
    return result.success && result.data !== null ? result.data : [];
  }

  async startSearch(pattern: string, plugins: string = 'enabled', category: string = 'all'): Promise<number> {
    if (!this.connectionManager.isConnected) {
      return -1;
    }
    const result: ApiResult<number> = await this.executeWithAuthRetry<number>(
      () => this.getApi().startSearch(pattern, plugins, category)
    );
    return result.success && result.data !== null ? result.data : -1;
  }

  async installSearchPlugins(sources: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected || sources.length === 0) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().installSearchPlugins(sources)
    );
    return result.success;
  }

  async uninstallSearchPlugins(names: string[]): Promise<boolean> {
    if (!this.connectionManager.isConnected || names.length === 0) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().uninstallSearchPlugins(names)
    );
    return result.success;
  }

  async enableSearchPlugins(names: string[], enable: boolean): Promise<boolean> {
    if (!this.connectionManager.isConnected || names.length === 0) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().enableSearchPlugins(names, enable)
    );
    return result.success;
  }

  async updateSearchPlugins(): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().updateSearchPlugins()
    );
    return result.success;
  }

  async fetchSearchResults(searchId: number, limit: number = 60, offset: number = 0): Promise<SearchResultsPage | null> {
    if (!this.connectionManager.isConnected) {
      return null;
    }
    const result: ApiResult<SearchResultsPage> = await this.executeWithAuthRetry<SearchResultsPage>(
      () => this.getApi().getSearchResults(searchId, limit, offset)
    );
    return result.success ? result.data : null;
  }

  async stopSearch(searchId: number): Promise<void> {
    if (!this.connectionManager.isConnected) {
      return;
    }
    await this.executeWithAuthRetry<string>(() => this.getApi().stopSearch(searchId));
  }

  async deleteSearch(searchId: number): Promise<void> {
    if (!this.connectionManager.isConnected) {
      return;
    }
    await this.executeWithAuthRetry<string>(() => this.getApi().deleteSearch(searchId));
  }

  async fetchRssRules(): Promise<RssRule[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<RssRule[]> = await this.executeWithAuthRetry<RssRule[]>(() => this.getApi().getRssRules());
    return result.success && result.data !== null ? result.data : [];
  }

  async setRssRule(rule: RssRule): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().setRssRule(rule));
    return result.success;
  }

  async removeRssRule(ruleName: string): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(() => this.getApi().removeRssRule(ruleName));
    return result.success;
  }

  async fetchRssMatchingArticles(ruleName: string): Promise<string[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<string[]> = await this.executeWithAuthRetry<string[]>(
      () => this.getApi().getRssMatchingArticles(ruleName)
    );
    return result.success && result.data !== null ? result.data : [];
  }

  startPolling(intervalMs: number, callback: () => void): void {
    this.stopPolling();
    this.pollingTimer = setInterval(callback, intervalMs);
  }

  stopPolling(): void {
    if (this.pollingTimer !== -1) {
      clearInterval(this.pollingTimer);
      this.pollingTimer = -1;
    }
  }

  private rebuildSyncCache(torrents: TorrentInfo[]): void {
    this.syncedTorrents = {};
    for (const torrent of torrents) {
      if (torrent.hash.length > 0) {
        this.syncedTorrents[torrent.hash] = TorrentInfo.copyFrom(torrent);
      }
    }
  }

  private getSyncedTorrentArray(): TorrentInfo[] {
    const torrents: TorrentInfo[] = [];
    const hashes: string[] = Object.keys(this.syncedTorrents);
    for (const hash of hashes) {
      torrents.push(TorrentInfo.copyFrom(this.syncedTorrents[hash]));
    }
    return torrents;
  }

  private sortTorrents(torrents: TorrentInfo[], sort?: string): TorrentInfo[] {
    if (sort === undefined || sort.length === 0) {
      return torrents;
    }
    const sorted: TorrentInfo[] = torrents.slice();
    sorted.sort((a: TorrentInfo, b: TorrentInfo) => {
      const left: number = this.getTorrentSortValue(a, sort);
      const right: number = this.getTorrentSortValue(b, sort);
      return right - left;
    });
    return sorted;
  }

  private getTorrentSortValue(torrent: TorrentInfo, sort: string): number {
    if (sort === 'dlspeed') {
      return torrent.dlspeed;
    }
    if (sort === 'added_on') {
      return torrent.added_on;
    }
    if (sort === 'eta') {
      return torrent.eta > 0 ? 8640000 - Math.min(torrent.eta, 8640000) : 0;
    }
    if (sort === 'size') {
      return torrent.size;
    }
    if (sort === 'upspeed') {
      return torrent.upspeed;
    }
    if (sort === 'ratio') {
      return torrent.ratio;
    }
    if (sort === 'progress') {
      return torrent.progress;
    }
    return 0;
  }

  async fetchServerPreferences(): Promise<ServerPreferences | null> {
    if (!this.connectionManager.isConnected) {
      return null;
    }
    const result: ApiResult<ServerPreferences> = await this.executeWithAuthRetry<ServerPreferences>(
      () => this.getApi().getAppPreferences()
    );
    if (result.success) {
      return result.data;
    }
    hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, `fetchServerPreferences failed: ${result.error}`);
    return null;
  }

  async updateServerPreferences(patch: Record<string, Object>): Promise<boolean> {
    if (!this.connectionManager.isConnected) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().setAppPreferences(patch)
    );
    return result.success;
  }

  async fetchTorrentPieceStates(hash: string): Promise<number[]> {
    if (!this.connectionManager.isConnected || hash.length === 0) {
      return [];
    }
    const result: ApiResult<number[]> = await this.executeWithAuthRetry<number[]>(
      () => this.getApi().getTorrentPieceStates(hash)
    );
    return result.success && result.data !== null ? result.data : [];
  }

  async setFilesPriority(hash: string, fileIds: number[], priority: number): Promise<boolean> {
    if (!this.connectionManager.isConnected || hash.length === 0 || fileIds.length === 0) {
      return false;
    }
    const result: ApiResult<string> = await this.executeWithAuthRetry<string>(
      () => this.getApi().setFilesPriority(hash, fileIds, priority)
    );
    return result.success;
  }

  async fetchMainLog(
    normal: boolean = true,
    info: boolean = true,
    warning: boolean = true,
    critical: boolean = true,
    lastKnownId: number = -1
  ): Promise<ServerLogEntry[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<ServerLogEntry[]> = await this.executeWithAuthRetry<ServerLogEntry[]>(
      () => this.getApi().getMainLog(normal, info, warning, critical, lastKnownId)
    );
    return result.success && result.data !== null ? result.data : [];
  }

  async fetchPeerLog(lastKnownId: number = -1): Promise<PeerLogEntry[]> {
    if (!this.connectionManager.isConnected) {
      return [];
    }
    const result: ApiResult<PeerLogEntry[]> = await this.executeWithAuthRetry<PeerLogEntry[]>(
      () => this.getApi().getPeerLog(lastKnownId)
    );
    return result.success && result.data !== null ? result.data : [];
  }

  resetSyncCache(): void {
    this.mainDataRid = 0;
    this.syncedTorrents = {};
    this.lastSyncedTransferInfo = null;
  }

  private removeSyncedTorrent(removedHash: string): void {
    const next: Record<string, TorrentInfo> = {};
    const hashes: string[] = Object.keys(this.syncedTorrents);
    for (const hash of hashes) {
      if (hash !== removedHash) {
        next[hash] = this.syncedTorrents[hash];
      }
    }
    this.syncedTorrents = next;
  }
}
