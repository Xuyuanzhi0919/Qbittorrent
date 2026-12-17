import { notificationManager } from '@kit.NotificationKit';
import { TorrentInfo } from '../model/TorrentInfo';
import { FormatUtils } from '../common/utils/FormatUtils';
import { MediaTitleParser } from '../common/utils/MediaTitleParser';
import { PreferencesStore } from '../store/PreferencesStore';
import { Logger } from '../common/utils/Logger';

export class LiveDownloadSnapshot {
  activeCount: number = 0;
  totalDlSpeed: number = 0;
  progressPercent: number = 0;
  title: string = '';
  subtitle: string = '';
}

export class LiveDownloadService {
  private static instance: LiveDownloadService | null = null;
  private static readonly LIVE_NOTIFICATION_ID: number = 22001;
  private static readonly MIN_UPDATE_INTERVAL_MS: number = 3000;

  private enabled: boolean = true;
  private initialized: boolean = false;
  private isShowing: boolean = false;
  private lastPublishTime: number = 0;
  private lastPublishedSignature: string = '';
  private supportsDownloadTemplate: boolean | null = null;

  static getInstance(): LiveDownloadService {
    if (LiveDownloadService.instance === null) {
      LiveDownloadService.instance = new LiveDownloadService();
    }
    return LiveDownloadService.instance;
  }

  async ensureInitialized(): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.enabled = await PreferencesStore.getInstance().loadLiveProgressEnabled();
    this.initialized = true;
  }

  isEnabled(): boolean {
    return this.enabled;
  }

  async setEnabled(next: boolean): Promise<void> {
    this.enabled = next;
    this.initialized = true;
    await PreferencesStore.getInstance().saveLiveProgressEnabled(next);
    if (!next && this.isShowing) {
      await this.dismiss();
    }
  }

  static buildSnapshot(torrents: TorrentInfo[]): LiveDownloadSnapshot | null {
    let activeCount: number = 0;
    let totalDlSpeed: number = 0;
    let leadTorrent: TorrentInfo | null = null;

    for (let i: number = 0; i < torrents.length; i++) {
      const t: TorrentInfo = torrents[i];
      if (t.isDownloading() && !t.isPaused()) {
        activeCount += 1;
        totalDlSpeed += t.dlspeed;
        if (leadTorrent === null || t.dlspeed > leadTorrent.dlspeed) {
          leadTorrent = t;
        }
      }
    }

    if (activeCount === 0 || leadTorrent === null) {
      return null;
    }

    const snap: LiveDownloadSnapshot = new LiveDownloadSnapshot();
    snap.activeCount = activeCount;
    snap.totalDlSpeed = totalDlSpeed;
    snap.progressPercent = Math.min(100, Math.max(0, Math.round(leadTorrent.progress * 100)));
    const parsed = MediaTitleParser.parse(leadTorrent.name);
    const shortName: string = parsed.cleanTitle.length > 0 ? parsed.cleanTitle : leadTorrent.name;
    snap.title = activeCount > 1
      ? `正在下载 ${activeCount} 项 · ↓ ${FormatUtils.formatSpeed(totalDlSpeed)}`
      : `${shortName}`;
    const etaPart: string = leadTorrent.eta > 0 && leadTorrent.eta < 8640000
      ? ` · 剩 ${FormatUtils.formatEta(leadTorrent.eta)}`
      : '';
    snap.subtitle = `↓ ${FormatUtils.formatSpeed(totalDlSpeed)} · ${snap.progressPercent}%${etaPart}`;
    return snap;
  }

  async syncTorrents(torrents: TorrentInfo[]): Promise<void> {
    await this.ensureInitialized();
    if (!this.enabled) {
      if (this.isShowing) {
        await this.dismiss();
      }
      return;
    }

    const snapshot: LiveDownloadSnapshot | null = LiveDownloadService.buildSnapshot(torrents);
    if (snapshot === null) {
      if (this.isShowing) {
        await this.dismiss();
      }
      return;
    }

    const now: number = Date.now();
    const signature: string = `${snapshot.activeCount}_${snapshot.progressPercent}_${Math.round(snapshot.totalDlSpeed / 102400)}`;
    if (this.isShowing && signature === this.lastPublishedSignature && now - this.lastPublishTime < LiveDownloadService.MIN_UPDATE_INTERVAL_MS * 2) {
      return;
    }
    if (this.isShowing && now - this.lastPublishTime < LiveDownloadService.MIN_UPDATE_INTERVAL_MS) {
      return;
    }

    try {
      if (this.supportsDownloadTemplate === null) {
        this.supportsDownloadTemplate = await notificationManager.isSupportTemplate('downloadTemplate');
      }
      const req: notificationManager.NotificationRequest = {
        id: LiveDownloadService.LIVE_NOTIFICATION_ID,
        notificationSlotType: notificationManager.SlotType.CONTENT_INFORMATION,
        isOngoing: true,
        isUnremovable: false,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: snapshot.title,
            text: snapshot.subtitle,
            additionalText: 'TorrentPilot'
          }
        }
      };

      if (this.supportsDownloadTemplate) {
        const templateData: Record<string, Object> = {};
        templateData['title'] = snapshot.title;
        templateData['fileName'] = snapshot.subtitle;
        templateData['progressValue'] = snapshot.progressPercent;
        templateData['progressMaxValue'] = 100;
        req.template = {
          name: 'downloadTemplate',
          data: templateData
        };
      }

      await notificationManager.publish(req);
      this.isShowing = true;
      this.lastPublishTime = now;
      this.lastPublishedSignature = signature;
    } catch (err) {
      Logger.warn(`LiveDownloadService publish failed: ${JSON.stringify(err)}`);
    }
  }

  async dismiss(): Promise<void> {
    this.isShowing = false;
    this.lastPublishedSignature = '';
    try {
      await notificationManager.cancel(LiveDownloadService.LIVE_NOTIFICATION_ID);
    } catch (_err) {
      // ignore cancel failure
    }
  }
}
