import { TorrentInfo } from './TorrentInfo';
import { TrackerHealthHelper } from './TrackerHealth';

export class PtSiteAsset {
  domain: string = '';
  torrentCount: number = 0;
  seedingCount: number = 0;
  errorCount: number = 0;
  totalSize: number = 0;
  totalUploaded: number = 0;
  currentUpSpeed: number = 0;
  avgRatio: number = 0;
  hashes: string[] = [];
}

export class PrunePolicy {
  minRatio: number = 1.0;
  minSeedingDays: number = 7;
  minIdleDays: number = 3;
  protectedTags: string[] = ['keep', '保种', 'hr', 'h&r', 'forever'];
  onlyCompleted: boolean = true;
}

export class PruneCandidate {
  torrent: TorrentInfo = new TorrentInfo();
  siteDomain: string = '';
  seedingDays: number = 0;
  idleDays: number = 0;
  reclaimableBytes: number = 0;
  safetyReason: string = '';
}

export class PtAssetAnalyzer {
  static readonly LOW_DISK_THRESHOLD_BYTES: number = 50 * 1024 * 1024 * 1024; // 50 GB

  static resolveSiteDomain(torrent: TorrentInfo): string {
    if (torrent.tracker.trim().length > 0 && TrackerHealthHelper.isRealTrackerUrl(torrent.tracker)) {
      return TrackerHealthHelper.extractTrackerDomain(torrent.tracker);
    }
    return 'DHT / 无 Tracker';
  }

  static buildSiteAssets(torrents: TorrentInfo[]): PtSiteAsset[] {
    const map: Map<string, PtSiteAsset> = new Map<string, PtSiteAsset>();
    const ratioSumMap: Map<string, number> = new Map<string, number>();

    for (let i: number = 0; i < torrents.length; i++) {
      const t: TorrentInfo = torrents[i];
      const domain: string = PtAssetAnalyzer.resolveSiteDomain(t);
      let asset: PtSiteAsset | undefined = map.get(domain);
      if (!asset) {
        asset = new PtSiteAsset();
        asset.domain = domain;
        map.set(domain, asset);
        ratioSumMap.set(domain, 0);
      }
      asset.torrentCount += 1;
      asset.totalSize += t.size;
      asset.totalUploaded += t.uploaded;
      asset.currentUpSpeed += t.upspeed;
      asset.hashes.push(t.hash);
      if (t.isCompleted() && !t.isPaused()) {
        asset.seedingCount += 1;
      }
      if (t.state === 'error' || t.state === 'missingFiles') {
        asset.errorCount += 1;
      }
      ratioSumMap.set(domain, (ratioSumMap.get(domain) || 0) + Math.max(0, t.ratio));
    }

    const list: PtSiteAsset[] = [];
    map.forEach((asset: PtSiteAsset, domain: string) => {
      const ratioSum: number = ratioSumMap.get(domain) || 0;
      asset.avgRatio = asset.torrentCount > 0 ? ratioSum / asset.torrentCount : 0;
      list.push(asset);
    });

    list.sort((a: PtSiteAsset, b: PtSiteAsset) => {
      if (b.totalSize !== a.totalSize) {
        return b.totalSize - a.totalSize;
      }
      return b.torrentCount - a.torrentCount;
    });
    return list;
  }

  static hasProtectedTag(torrent: TorrentInfo, protectedTags: string[]): boolean {
    if (torrent.tags.trim().length === 0 || protectedTags.length === 0) {
      return false;
    }
    const rawTags: string[] = torrent.tags.split(',');
    for (let i: number = 0; i < rawTags.length; i++) {
      const tagLower: string = rawTags[i].trim().toLowerCase();
      if (tagLower.length === 0) {
        continue;
      }
      for (let j: number = 0; j < protectedTags.length; j++) {
        if (tagLower === protectedTags[j].trim().toLowerCase()) {
          return true;
        }
      }
    }
    return false;
  }

  static evaluatePruneCandidates(
    torrents: TorrentInfo[],
    policy: PrunePolicy,
    nowSec: number = Math.floor(Date.now() / 1000)
  ): PruneCandidate[] {
    const candidates: PruneCandidate[] = [];
    const secPerDay: number = 86400;

    for (let i: number = 0; i < torrents.length; i++) {
      const t: TorrentInfo = torrents[i];
      if (policy.onlyCompleted && !(t.isCompleted() || t.progress >= 1)) {
        continue;
      }
      // Never suggest pruning actively transferring torrents
      if (t.dlspeed > 0 || t.upspeed > 0) {
        continue;
      }
      if (PtAssetAnalyzer.hasProtectedTag(t, policy.protectedTags)) {
        continue;
      }
      if (t.ratio < policy.minRatio) {
        continue;
      }

      // Compute seeding days (prefer server seeding_time, fallback to completion_on / added_on)
      let seedingSec: number = t.seeding_time;
      if (seedingSec <= 0 && t.completion_on > 0 && nowSec > t.completion_on) {
        seedingSec = nowSec - t.completion_on;
      } else if (seedingSec <= 0 && t.added_on > 0 && nowSec > t.added_on) {
        seedingSec = nowSec - t.added_on;
      }
      const seedingDays: number = Math.floor(seedingSec / secPerDay);
      if (seedingDays < policy.minSeedingDays) {
        continue;
      }

      // Compute idle days since last activity
      let idleDays: number = 0;
      if (t.last_activity > 0 && nowSec > t.last_activity) {
        idleDays = Math.floor((nowSec - t.last_activity) / secPerDay);
      } else if (t.completion_on > 0 && nowSec > t.completion_on) {
        idleDays = Math.floor((nowSec - t.completion_on) / secPerDay);
      } else {
        idleDays = seedingDays;
      }
      if (idleDays < policy.minIdleDays) {
        continue;
      }

      const item: PruneCandidate = new PruneCandidate();
      item.torrent = t;
      item.siteDomain = PtAssetAnalyzer.resolveSiteDomain(t);
      item.seedingDays = seedingDays;
      item.idleDays = idleDays;
      item.reclaimableBytes = t.size;
      item.safetyReason = `分享率 ${t.ratio.toFixed(2)} · 已保种 ${seedingDays} 天 · 闲置 ${idleDays} 天`;
      candidates.push(item);
    }

    candidates.sort((a: PruneCandidate, b: PruneCandidate) => b.reclaimableBytes - a.reclaimableBytes);
    return candidates;
  }

  static computeTotalReclaimable(candidates: PruneCandidate[]): number {
    let total: number = 0;
    for (let i: number = 0; i < candidates.length; i++) {
      total += candidates[i].reclaimableBytes;
    }
    return total;
  }
}
