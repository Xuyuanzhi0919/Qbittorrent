import { formBindingData, formProvider } from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PreferencesStore } from '../store/PreferencesStore';
import { TransferInfo } from '../model/TransferInfo';
import { TorrentInfo } from '../model/TorrentInfo';
import { FormatUtils } from '../common/utils/FormatUtils';
import { MediaTitleParser } from '../common/utils/MediaTitleParser';
import { Logger } from '../common/utils/Logger';

export interface WidgetSnapshot {
  dlSpeedText: string;
  ulSpeedText: string;
  activeCount: number;
  totalCount: number;
  topTaskName: string;
  topTaskProgress: number;
  serverStatus: string;
  updatedTime: string;
  isWideCard?: boolean;
}

export class WidgetDataHelper {
  private static lastPushTimestamp: number = 0;

  static createDefaultSnapshot(): WidgetSnapshot {
    return {
      dlSpeedText: '0 B/s',
      ulSpeedText: '0 B/s',
      activeCount: 0,
      totalCount: 0,
      topTaskName: '点击打开 TorrentPilot',
      topTaskProgress: 0,
      serverStatus: '待同步',
      updatedTime: '--:--'
    };
  }

  static buildSnapshot(info: TransferInfo | null, torrents: TorrentInfo[]): WidgetSnapshot {
    const dlSpeed: number = info !== null ? info.dl_info_speed : 0;
    const ulSpeed: number = info !== null ? info.up_info_speed : 0;
    let activeCount: number = 0;
    let topTorrent: TorrentInfo | null = null;
    for (const t of torrents) {
      if (t.isDownloading() || t.isActive()) {
        activeCount += 1;
      }
      if (t.isDownloading()) {
        if (topTorrent === null || t.dlspeed > topTorrent.dlspeed) {
          topTorrent = t;
        }
      }
    }
    if (topTorrent === null && torrents.length > 0) {
      topTorrent = torrents[0];
    }

    const now: Date = new Date();
    const hh: string = now.getHours().toString().padStart(2, '0');
    const mm: string = now.getMinutes().toString().padStart(2, '0');
    let statusText: string = '已连接';
    if (info !== null) {
      if (info.connection_status === 'firewalled') {
        statusText = '内网在线';
      } else if (info.connection_status === 'disconnected') {
        statusText = '离线';
      }
    }

    let displayTaskName: string = '当前无下载任务';
    if (topTorrent !== null) {
      const parsed = MediaTitleParser.parse(topTorrent.name);
      displayTaskName = parsed.cleanTitle.length > 0 ? parsed.cleanTitle : topTorrent.name;
    }

    return {
      dlSpeedText: FormatUtils.formatSpeed(dlSpeed),
      ulSpeedText: FormatUtils.formatSpeed(ulSpeed),
      activeCount: activeCount,
      totalCount: torrents.length,
      topTaskName: displayTaskName,
      topTaskProgress: topTorrent !== null ? Math.round(Math.max(0, Math.min(1, topTorrent.progress)) * 100) : 0,
      serverStatus: statusText,
      updatedTime: `${hh}:${mm}`
    };
  }

  static parseSnapshot(rawJson: string): WidgetSnapshot {
    if (rawJson.length === 0) {
      return WidgetDataHelper.createDefaultSnapshot();
    }
    try {
      const parsed: Record<string, Object> = JSON.parse(rawJson) as Record<string, Object>;
      const fallback: WidgetSnapshot = WidgetDataHelper.createDefaultSnapshot();
      return {
        dlSpeedText: typeof parsed['dlSpeedText'] === 'string' ? parsed['dlSpeedText'] as string : fallback.dlSpeedText,
        ulSpeedText: typeof parsed['ulSpeedText'] === 'string' ? parsed['ulSpeedText'] as string : fallback.ulSpeedText,
        activeCount: typeof parsed['activeCount'] === 'number' ? parsed['activeCount'] as number : fallback.activeCount,
        totalCount: typeof parsed['totalCount'] === 'number' ? parsed['totalCount'] as number : fallback.totalCount,
        topTaskName: typeof parsed['topTaskName'] === 'string' ? parsed['topTaskName'] as string : fallback.topTaskName,
        topTaskProgress: typeof parsed['topTaskProgress'] === 'number' ? parsed['topTaskProgress'] as number : fallback.topTaskProgress,
        serverStatus: typeof parsed['serverStatus'] === 'string' ? parsed['serverStatus'] as string : fallback.serverStatus,
        updatedTime: typeof parsed['updatedTime'] === 'string' ? parsed['updatedTime'] as string : fallback.updatedTime
      };
    } catch (_err) {
      return WidgetDataHelper.createDefaultSnapshot();
    }
  }

  static async pushSnapshotToAllForms(snapshot: WidgetSnapshot, force: boolean = false): Promise<void> {
    const now: number = Date.now();
    if (!force && now - WidgetDataHelper.lastPushTimestamp < 2000) {
      return;
    }
    WidgetDataHelper.lastPushTimestamp = now;

    const store: PreferencesStore = PreferencesStore.getInstance();
    await store.saveWidgetSnapshot(JSON.stringify(snapshot));

    const formIds: string[] = await store.loadWidgetFormIds();
    if (formIds.length === 0) {
      return;
    }
    const wideIds: string[] = await store.loadWidgetWideFormIds();

    for (const formId of formIds) {
      try {
        const perFormSnapshot: WidgetSnapshot = {
          dlSpeedText: snapshot.dlSpeedText,
          ulSpeedText: snapshot.ulSpeedText,
          activeCount: snapshot.activeCount,
          totalCount: snapshot.totalCount,
          topTaskName: snapshot.topTaskName,
          topTaskProgress: snapshot.topTaskProgress,
          serverStatus: snapshot.serverStatus,
          updatedTime: snapshot.updatedTime,
          isWideCard: wideIds.includes(formId)
        };
        const bindingData: formBindingData.FormBindingData = formBindingData.createFormBindingData(perFormSnapshot);
        await formProvider.updateForm(formId, bindingData);
      } catch (err) {
        const bizErr = err as BusinessError;
        Logger.warn(`Widget updateForm failed for ${formId}: code=${bizErr.code}`);
      }
    }
  }
}
