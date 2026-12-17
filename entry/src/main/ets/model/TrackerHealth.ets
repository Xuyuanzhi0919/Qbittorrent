import { TorrentInfo } from './TorrentInfo';
import { TorrentTracker } from './TorrentTracker';

export type TorrentHealthIssueType = 'missingFiles' | 'error' | 'trackerError' | 'stalledNoSeeds';

export class TrackerHealthItem {
  hash: string = '';
  name: string = '';
  state: string = '';
  progress: number = 0;
  size: number = 0;
  numSeeds: number = 0;
  numLeechs: number = 0;
  issueType: TorrentHealthIssueType = 'trackerError';
  issueLabel: string = '';
  detailMessage: string = '';
  failedTrackers: string[] = [];
  workingTrackerCount: number = 0;
}

export class TrackerDomainSummary {
  domain: string = '';
  sampleUrl: string = '';
  torrentCount: number = 0;
  workingCount: number = 0;
  errorCount: number = 0;
  hashes: string[] = [];
}

export class BatchTrackerResult {
  total: number = 0;
  succeeded: number = 0;
  failed: number = 0;
  skipped: number = 0;
}

export class HealthScanReport {
  scannedCount: number = 0;
  healthyCount: number = 0;
  issues: TrackerHealthItem[] = [];
  domains: TrackerDomainSummary[] = [];
}

export interface TorrentTrackerEntry {
  hash: string;
  trackers: TorrentTracker[];
}

export class TrackerHealthHelper {
  static isRealTrackerUrl(url: string): boolean {
    const trimmed: string = url.trim();
    if (trimmed.length === 0) {
      return false;
    }
    if (trimmed.startsWith('**[') && trimmed.endsWith(']**')) {
      return false;
    }
    return trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('udp://') ||
      trimmed.startsWith('wss://') ||
      trimmed.startsWith('ws://');
  }

  static extractTrackerDomain(url: string): string {
    const trimmed: string = url.trim();
    const schemeIdx: number = trimmed.indexOf('://');
    if (schemeIdx < 0) {
      return trimmed;
    }
    const rest: string = trimmed.substring(schemeIdx + 3);
    const slashIdx: number = rest.indexOf('/');
    const queryIdx: number = rest.indexOf('?');
    let endIdx: number = rest.length;
    if (slashIdx >= 0 && slashIdx < endIdx) {
      endIdx = slashIdx;
    }
    if (queryIdx >= 0 && queryIdx < endIdx) {
      endIdx = queryIdx;
    }
    const hostPort: string = rest.substring(0, endIdx).trim();
    if (hostPort.length === 0) {
      return trimmed;
    }
    // Strip userinfo if present (user:pass@host)
    const atIdx: number = hostPort.lastIndexOf('@');
    const cleanHostPort: string = atIdx >= 0 ? hostPort.substring(atIdx + 1) : hostPort;
    return cleanHostPort.toLowerCase();
  }

  static parseTrackerUrls(raw: string): string[] {
    const lines: string[] = raw.split(/\r?\n/);
    const seen: Set<string> = new Set<string>();
    const result: string[] = [];
    for (let i: number = 0; i < lines.length; i++) {
      const candidate: string = lines[i].trim();
      if (candidate.length === 0) {
        continue;
      }
      if (!TrackerHealthHelper.isRealTrackerUrl(candidate)) {
        continue;
      }
      if (!seen.has(candidate)) {
        seen.add(candidate);
        result.push(candidate);
      }
    }
    return result;
  }

  static classifyTorrentHealth(torrent: TorrentInfo, trackers: TorrentTracker[]): TrackerHealthItem | null {
    const realTrackers: TorrentTracker[] = [];
    const failedTrackers: string[] = [];
    let workingCount: number = 0;
    let firstErrorMsg: string = '';

    for (let i: number = 0; i < trackers.length; i++) {
      const tr: TorrentTracker = trackers[i];
      if (!TrackerHealthHelper.isRealTrackerUrl(tr.url)) {
        continue;
      }
      realTrackers.push(tr);
      if (tr.status === 2) {
        workingCount += 1;
      } else if (tr.status === 4) {
        failedTrackers.push(tr.url);
        if (firstErrorMsg.length === 0 && tr.msg.trim().length > 0) {
          firstErrorMsg = tr.msg.trim();
        }
      }
    }

    if (torrent.state === 'missingFiles') {
      const item: TrackerHealthItem = TrackerHealthHelper.createBaseItem(torrent, failedTrackers, workingCount);
      item.issueType = 'missingFiles';
      item.issueLabel = '文件缺失';
      item.detailMessage = '本地存储路径下找不到对应文件，建议检查挂载盘或执行强制校验';
      return item;
    }

    if (torrent.state === 'error') {
      const item: TrackerHealthItem = TrackerHealthHelper.createBaseItem(torrent, failedTrackers, workingCount);
      item.issueType = 'error';
      item.issueLabel = '任务错误';
      item.detailMessage = firstErrorMsg.length > 0 ? firstErrorMsg : '客户端报告任务错误，建议重新校验或检查磁盘权限';
      return item;
    }

    if (realTrackers.length > 0 && failedTrackers.length > 0 && workingCount === 0) {
      const item: TrackerHealthItem = TrackerHealthHelper.createBaseItem(torrent, failedTrackers, workingCount);
      item.issueType = 'trackerError';
      item.issueLabel = 'Tracker 异常';
      item.detailMessage = firstErrorMsg.length > 0
        ? firstErrorMsg
        : `${failedTrackers.length}/${realTrackers.length} 个 Tracker 未工作`;
      return item;
    }

    if ((torrent.state === 'stalledDL' || torrent.state === 'metaDL') && torrent.num_seeds === 0 && torrent.progress < 1) {
      const item: TrackerHealthItem = TrackerHealthHelper.createBaseItem(torrent, failedTrackers, workingCount);
      item.issueType = 'stalledNoSeeds';
      item.issueLabel = '无种停滞';
      item.detailMessage = failedTrackers.length > 0 && firstErrorMsg.length > 0
        ? `当前无可用做种者 · ${firstErrorMsg}`
        : '当前无可用做种者，可尝试重新汇报或补充公共 Tracker';
      return item;
    }

    return null;
  }

  static aggregateTrackerDomains(entries: TorrentTrackerEntry[]): TrackerDomainSummary[] {
    const map: Map<string, TrackerDomainSummary> = new Map<string, TrackerDomainSummary>();
    for (let i: number = 0; i < entries.length; i++) {
      const entry: TorrentTrackerEntry = entries[i];
      const torrentDomains: Set<string> = new Set<string>();
      for (let j: number = 0; j < entry.trackers.length; j++) {
        const tr: TorrentTracker = entry.trackers[j];
        if (!TrackerHealthHelper.isRealTrackerUrl(tr.url)) {
          continue;
        }
        const domain: string = TrackerHealthHelper.extractTrackerDomain(tr.url);
        let summary: TrackerDomainSummary | undefined = map.get(domain);
        if (!summary) {
          summary = new TrackerDomainSummary();
          summary.domain = domain;
          summary.sampleUrl = tr.url;
          map.set(domain, summary);
        }
        if (!torrentDomains.has(domain)) {
          torrentDomains.add(domain);
          summary.torrentCount += 1;
          summary.hashes.push(entry.hash);
        }
        if (tr.status === 2) {
          summary.workingCount += 1;
        } else if (tr.status === 4) {
          summary.errorCount += 1;
        }
      }
    }

    const list: TrackerDomainSummary[] = [];
    map.forEach((value: TrackerDomainSummary) => {
      list.push(value);
    });
    list.sort((a: TrackerDomainSummary, b: TrackerDomainSummary) => {
      if (b.errorCount !== a.errorCount) {
        return b.errorCount - a.errorCount;
      }
      if (b.torrentCount !== a.torrentCount) {
        return b.torrentCount - a.torrentCount;
      }
      return a.domain.localeCompare(b.domain);
    });
    return list;
  }

  private static createBaseItem(
    torrent: TorrentInfo,
    failedTrackers: string[],
    workingCount: number
  ): TrackerHealthItem {
    const item: TrackerHealthItem = new TrackerHealthItem();
    item.hash = torrent.hash;
    item.name = torrent.name;
    item.state = torrent.state;
    item.progress = torrent.progress;
    item.size = torrent.size;
    item.numSeeds = torrent.num_seeds;
    item.numLeechs = torrent.num_leechs;
    item.failedTrackers = failedTrackers;
    item.workingTrackerCount = workingCount;
    return item;
  }
}
