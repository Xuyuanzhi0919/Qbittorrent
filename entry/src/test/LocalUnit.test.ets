import { describe, it, expect } from '@ohos/hypium';
import { FormatUtils } from '../main/ets/common/utils/FormatUtils';
import { TorrentInfo } from '../main/ets/model/TorrentInfo';
import { TransferInfo } from '../main/ets/model/TransferInfo';
import { SyncMainData } from '../main/ets/model/SyncMainData';
import { TorrentPeer } from '../main/ets/model/TorrentPeer';
import { ServerConfig } from '../main/ets/model/ServerConfig';
import { RssFeed, RssArticle, ParsedRssTitle } from '../main/ets/model/RssFeed';
import { RssRule } from '../main/ets/model/RssRule';
import { DownloadTemplate } from '../main/ets/model/DownloadTemplate';
import { WidgetDataHelper, WidgetSnapshot } from '../main/ets/widget/WidgetDataHelper';
import { SearchPlugin, SearchPluginPreset, SearchResultItem } from '../main/ets/model/SearchResult';
import { ServerPreferences } from '../main/ets/model/ServerPreferences';
import { ServerStatusSnapshot } from '../main/ets/model/ServerStatusSnapshot';
import { DownloadHistoryRecord } from '../main/ets/model/DownloadHistoryRecord';
import { AppConstants } from '../main/ets/common/constants/AppConstants';
import { AppLockService } from '../main/ets/service/AppLockService';
import { HttpClient } from '../main/ets/network/HttpClient';
import { TpLayoutMath, TpRadius } from '../main/ets/ui/tokens/TpTokens';
import { TpChartMath, PieceSummary } from '../main/ets/ui/utils/TpChartMath';
import { TpBreakpoint } from '../main/ets/ui/utils/TpBreakpoint';
import { ServerLogEntry, PeerLogEntry, ServerLogType } from '../main/ets/model/ServerLogEntry';
import { TorrentTracker } from '../main/ets/model/TorrentTracker';
import {
  TrackerDomainSummary,
  TrackerHealthHelper,
  TrackerHealthItem
} from '../main/ets/model/TrackerHealth';
import { MediaDisplayUnit, ParsedMediaMeta, TmdbConfig } from '../main/ets/model/MediaInfo';
import { MediaGroupAggregator, MediaTitleParser } from '../main/ets/common/utils/MediaTitleParser';
import { PruneCandidate, PrunePolicy, PtAssetAnalyzer, PtSiteAsset } from '../main/ets/model/PtAssetModel';
import { LiveDownloadService, LiveDownloadSnapshot } from '../main/ets/service/LiveDownloadService';
import { TpToast } from '../main/ets/ui/utils/TpToast';
import { LazyListDataSource, LiveTorrentIndex } from '../main/ets/common/utils/LazyListDataSource';

export default function localUnitTest() {
  describe('FormatUtilsTests', () => {
    it('formats file sizes and guards invalid numbers', 0, () => {
      expect(FormatUtils.formatFileSize(0)).assertEqual('0 B');
      expect(FormatUtils.formatFileSize(-10)).assertEqual('0 B');
      expect(FormatUtils.formatFileSize(Number.NaN)).assertEqual('0 B');
      expect(FormatUtils.formatFileSize(1024)).assertEqual('1.0 KB');
      expect(FormatUtils.formatFileSize(1024 * 1024)).assertEqual('1.0 MB');
    });

    it('formats progress, eta, ratio and duration safely', 0, () => {
      expect(FormatUtils.formatProgress(0.5)).assertEqual('50.0%');
      expect(FormatUtils.formatProgress(1.5)).assertEqual('100.0%');
      expect(FormatUtils.formatProgress(Number.NaN)).assertEqual('0.0%');
      expect(FormatUtils.formatEta(8640000)).assertEqual('∞');
      expect(FormatUtils.formatEta(-1)).assertEqual('∞');
      expect(FormatUtils.formatEta(45)).assertEqual('45秒');
      expect(FormatUtils.formatRatio(-1)).assertEqual('∞');
      expect(FormatUtils.formatDuration(-5)).assertEqual('0秒');
    });
  });

  describe('ModelTests', () => {
    it('supports qBittorrent 4.x and 5.x torrent states and incremental applyJson', 0, () => {
      const t4: TorrentInfo = new TorrentInfo();
      t4.state = 'pausedUP';
      expect(t4.isCompleted()).assertTrue();
      expect(t4.isPaused()).assertTrue();

      const t5: TorrentInfo = new TorrentInfo();
      t5.state = 'stoppedUP';
      expect(t5.isCompleted()).assertTrue();
      expect(t5.isPaused()).assertTrue();

      const torrent: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'abc123',
        'name': 'Ubuntu ISO',
        'size': 1000,
        'dlspeed': 500
      });
      torrent.applyJson({ 'dlspeed': 800 });
      expect(torrent.name).assertEqual('Ubuntu ISO');
      expect(torrent.size).assertEqual(1000);
      expect(torrent.dlspeed).assertEqual(800);
    });

    it('merges TransferInfo incremental server_state patches without zeroing fields', 0, () => {
      const info: TransferInfo = TransferInfo.fromJson({
        'dl_info_speed': 1024,
        'up_info_speed': 256,
        'dht_nodes': 320,
        'connection_status': 'connected'
      });
      info.applyJson({ 'dl_info_speed': 2048 });
      expect(info.dl_info_speed).assertEqual(2048);
      expect(info.up_info_speed).assertEqual(256);
      expect(info.dht_nodes).assertEqual(320);
      expect(info.connection_status).assertEqual('connected');
    });

    it('parses SyncMainData safely when optional fields are null or partial', 0, () => {
      const serverStatePatch: Record<string, Object> = { 'dl_info_speed': 4096 };
      const sync: SyncMainData = SyncMainData.fromJson({
        'rid': 12,
        'full_update': false,
        'server_state': serverStatePatch
      });
      expect(sync.rid).assertEqual(12);
      expect(sync.full_update).assertFalse();
      expect(sync.server_state_patch !== null).assertTrue();
    });

    it('merges TorrentPeer incremental updates without losing ip/port/client', 0, () => {
      const peer: TorrentPeer = TorrentPeer.fromJson({
        'ip': '192.168.1.50',
        'port': 51413,
        'client': 'qBittorrent/5.0',
        'dl_speed': 1000
      }, '192.168.1.50:51413');
      peer.applyJson({ 'dl_speed': 5000, 'progress': 0.75 });
      expect(peer.ip).assertEqual('192.168.1.50');
      expect(peer.port).assertEqual(51413);
      expect(peer.client).assertEqual('qBittorrent/5.0');
      expect(peer.dl_speed).assertEqual(5000);
      expect(peer.progress).assertEqual(0.75);
    });

    it('validates ServerConfig multi-server fields and parses safely', 0, () => {
      const cfg: ServerConfig = ServerConfig.fromJson({
        'url': 'http://127.0.0.1:8080/',
        'username': 'admin',
        'apiKey': 'secret',
        'name': '家庭 NAS'
      });
      expect(cfg.isValid()).assertTrue();
      expect(cfg.getDisplayName()).assertEqual('家庭 NAS');
      expect(cfg.id).assertEqual('http://127.0.0.1:8080|admin');
      expect(cfg.password).assertEqual('');

      const fallbackName: ServerConfig = new ServerConfig('http://192.168.1.50:8080', 'admin');
      expect(fallbackName.getDisplayName()).assertEqual('192.168.1.50:8080');
    });

    it('parses TorrentInfo strategy flags and TransferInfo disk/alt-speed fields', 0, () => {
      const t: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'h1',
        'seq_dl': true,
        'f_l_piece_prio': true,
        'force_start': true,
        'super_seeding': false
      });
      expect(t.seq_dl).assertTrue();
      expect(t.f_l_piece_prio).assertTrue();
      expect(t.force_start).assertTrue();
      expect(t.super_seeding).assertFalse();

      const xfer: TransferInfo = TransferInfo.fromJson({
        'free_space_on_disk': 28724928512,
        'use_alt_speed_limits': true,
        'alltime_dl': 100000
      });
      expect(xfer.free_space_on_disk).assertEqual(28724928512);
      expect(xfer.use_alt_speed_limits).assertTrue();
      expect(xfer.alltime_dl).assertEqual(100000);
    });

    it('parses nested RssFeed tree and SearchResult models', 0, () => {
      const articleObj: Record<string, Object> = {
        'id': 'a1',
        'title': 'Ubuntu 24.04 Release',
        'date': '2026-06-01',
        'torrentURL': 'magnet:?xt=urn:btih:123'
      };
      const feedObj: Record<string, Object> = {
        'url': 'https://example.com/rss.xml',
        'uid': 'u1',
        'articles': [articleObj]
      };
      const folderObj: Record<string, Object> = {
        'LinuxFeed': feedObj
      };
      const rootObj: Record<string, Object> = {
        'Folder': folderObj
      };
      const feeds: RssFeed[] = RssFeed.parseFeeds(rootObj);
      expect(feeds.length).assertEqual(1);
      expect(feeds[0].path).assertEqual('Folder\\LinuxFeed');
      expect(feeds[0].articles.length).assertEqual(1);
      expect(feeds[0].articles[0].torrentURL).assertEqual('magnet:?xt=urn:btih:123');

      const plugin: SearchPlugin = SearchPlugin.fromJson({ 'name': 'piratebay', 'fullName': 'The Pirate Bay', 'enabled': true });
      expect(plugin.enabled).assertTrue();
      expect(plugin.fullName).assertEqual('The Pirate Bay');

      const res: SearchResultItem = SearchResultItem.fromJson({
        'fileName': 'Test.iso',
        'fileUrl': 'magnet:?xt=urn:btih:abc',
        'fileSize': 1048576,
        'nbSeeders': 42,
        'nbLeechers': 5
      });
      expect(res.nbSeeders).assertEqual(42);
      expect(res.fileSize).assertEqual(1048576);
    });
  });

  describe('HttpClientCookieTests', () => {
    it('extracts exact SID cookie across header variants', 0, () => {
      expect(HttpClient.parseSidCookiePair('SID=abc123XYZ; HttpOnly; Path=/; SameSite=Strict'))
        .assertEqual('SID=abc123XYZ');
      expect(HttpClient.parseSidCookiePair('QBT_SID_8181=mQaBpC3bRYVVbuVvqZ+fdOxojipTTFQG; HttpOnly; SameSite=Lax; expires=Wed, 16-Dec-2026 05:09:19 GMT; path=/'))
        .assertEqual('QBT_SID_8181=mQaBpC3bRYVVbuVvqZ+fdOxojipTTFQG');
      expect(HttpClient.parseSidCookiePair('other=1, SID=token_456; Path=/, theme=dark'))
        .assertEqual('SID=token_456');
      expect(HttpClient.parseSidCookiePair('X-Request-Sid=noise; SID=realToken789; Path=/'))
        .assertEqual('SID=realToken789');
      expect(HttpClient.parseSidCookiePair('Path=/; HttpOnly'))
        .assertEqual('');
    });

    it('parses share limits on TorrentInfo and formats summary', 0, () => {
      const t: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'abc',
        'ratio_limit': 1.5,
        'seeding_time_limit': 1440
      });
      expect(t.ratio_limit).assertEqual(1.5);
      expect(t.seeding_time_limit).assertEqual(1440);
      expect(t.getShareLimitSummary()).assertEqual('分享率 1.50 · 做种 24h');

      const tGlobal: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'def',
        'ratio_limit': -2,
        'seeding_time_limit': -2
      });
      expect(tGlobal.getShareLimitSummary()).assertEqual('跟随全局');
    });

    it('parses and serializes RssRule across qBittorrent 4.x and 5.x formats', 0, () => {
      const tp: Record<string, Object> = {
        'category': 'anime',
        'save_path': '/downloads/anime',
        'stopped': true
      };
      const raw: Record<string, Object> = {
        'enabled': true,
        'mustContain': '1080P',
        'mustNotContain': '720P',
        'useRegex': true,
        'episodeFilter': '1x01-12;',
        'smartFilter': true,
        'affectedFeeds': ['https://example.com/rss'],
        'torrentParams': tp
      };
      const rule: RssRule = RssRule.fromJson('AnimeRule', raw);
      expect(rule.name).assertEqual('AnimeRule');
      expect(rule.assignedCategory).assertEqual('anime');
      expect(rule.savePath).assertEqual('/downloads/anime');
      expect(rule.addPaused).assertTrue();
      expect(rule.affectedFeeds.length).assertEqual(1);

      const serialized: string = rule.toRuleDefJson();
      expect(serialized.includes('"mustContain":"1080P"')).assertTrue();
      expect(serialized.includes('"category":"anime"')).assertTrue();
    });

    it('round-trips DownloadTemplate and deduplicates multi-line URLs', 0, () => {
      const tpl: DownloadTemplate = new DownloadTemplate('4K Movies');
      tpl.savePath = '/media/movies';
      tpl.category = 'movies';
      tpl.tags = '4k,hdr';
      tpl.dlLimitKbs = 5120;
      tpl.ratioLimit = 2.0;
      const restored: DownloadTemplate = DownloadTemplate.fromJson(tpl.toJson());
      expect(restored.name).assertEqual('4K Movies');
      expect(restored.dlLimitKbs).assertEqual(5120);
      expect(restored.ratioLimit).assertEqual(2.0);
      expect(restored.getSummary().includes('分类:movies')).assertTrue();

      const urls: string[] = DownloadTemplate.deduplicateUrls(
        'magnet:?xt=urn:btih:111\n\nmagnet:?xt=urn:btih:222\n  magnet:?xt=urn:btih:111  \nhttps://a.com/x.torrent'
      );
      expect(urls.length).assertEqual(3);
      expect(urls[0]).assertEqual('magnet:?xt=urn:btih:111');
      expect(urls[2]).assertEqual('https://a.com/x.torrent');
    });

    it('builds and parses WidgetSnapshot safely', 0, () => {
      const info: TransferInfo = TransferInfo.fromJson({
        'dl_info_speed': 2097152,
        'up_info_speed': 524288,
        'connection_status': 'connected'
      });
      const t1: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'h1',
        'name': 'Ubuntu 24.04 LTS',
        'state': 'downloading',
        'dlspeed': 2097152,
        'progress': 0.64
      });
      const snap: WidgetSnapshot = WidgetDataHelper.buildSnapshot(info, [t1]);
      expect(snap.activeCount).assertEqual(1);
      expect(snap.totalCount).assertEqual(1);
      expect(snap.topTaskName).assertEqual('Ubuntu 24.04 LTS');
      expect(snap.topTaskProgress).assertEqual(64);
      const reparsed: WidgetSnapshot = WidgetDataHelper.parseSnapshot(JSON.stringify(snap));
      expect(reparsed.topTaskProgress).assertEqual(64);
    });

    it('parses ServerPreferences and formats scheduler summary', 0, () => {
      const prefs: ServerPreferences = ServerPreferences.fromJson({
        'rss_processing_enabled': true,
        'rss_auto_downloading_enabled': true,
        'rss_refresh_interval': 15,
        'scheduler_enabled': true,
        'scheduler_days': 1,
        'schedule_from_hour': 9,
        'schedule_from_min': 0,
        'schedule_to_hour': 18,
        'schedule_to_min': 30,
        'alt_dl_limit': 1048576,
        'alt_up_limit': 262144,
        'save_path': '/downloads',
        'max_active_downloads': 5
      });
      expect(prefs.rss_processing_enabled).assertTrue();
      expect(prefs.rss_auto_downloading_enabled).assertTrue();
      expect(prefs.rss_refresh_interval).assertEqual(15);
      expect(prefs.save_path).assertEqual('/downloads');
      expect(prefs.max_active_downloads).assertEqual(5);
      expect(prefs.getScheduleSummary()).assertEqual('工作日 09:00-18:30');
      expect(ServerPreferences.formatSchedulerDays(2)).assertEqual('周末');
    });

    it('parses structured tags from anime/PT RSS article titles', 0, () => {
      const parsed: ParsedRssTitle = RssArticle.parseTitle(
        '[GM-Team][国漫][武动乾坤 第7季][2026][05][AVC][GB][1080P][513.95 MB]'
      );
      expect(parsed.group).assertEqual('GM-Team');
      expect(parsed.resolution).assertEqual('1080P');
      expect(parsed.language).assertEqual('简中');
      expect(parsed.codec).assertEqual('AVC');
      expect(parsed.sizeText).assertEqual('513.95 MB');
      expect(parsed.cleanTitle.includes('武动乾坤')).assertTrue();
    });

    it('parses SearchPlugin categories and exposes curated plugin presets', 0, () => {
      const catAll: Record<string, Object> = { 'id': 'all', 'name': 'All categories' };
      const catAnime: Record<string, Object> = { 'id': 'anime', 'name': 'Anime' };
      const plugin: SearchPlugin = SearchPlugin.fromJson({
        'name': 'nyaasi',
        'fullName': 'Nyaa.si',
        'enabled': true,
        'version': '2.1',
        'url': 'https://nyaa.si',
        'supportedCategories': [catAll, catAnime]
      });
      expect(plugin.url).assertEqual('https://nyaa.si');
      expect(plugin.supportedCategories.length).assertEqual(2);
      expect(plugin.supportedCategories[1].id).assertEqual('anime');

      const catalog: SearchPluginPreset[] = SearchPluginPreset.getCatalog();
      expect(catalog.length >= 5).assertTrue();
      expect(catalog[0].url.startsWith('https://')).assertTrue();
    });

    it('resolves smart adaptive polling, app lock grace period, history and server snapshots', 0, () => {
      // Smart adaptive polling
      expect(AppConstants.resolveEffectivePollingMs(AppConstants.POLLING_INTERVAL_SMART, true)).assertEqual(2000);
      expect(AppConstants.resolveEffectivePollingMs(AppConstants.POLLING_INTERVAL_SMART, false)).assertEqual(6000);
      expect(AppConstants.resolveEffectivePollingMs(5000, true)).assertEqual(5000);

      // App lock 30s grace period
      expect(AppLockService.shouldLockOnResume(false, 1000, 99999)).assertFalse();
      expect(AppLockService.shouldLockOnResume(true, 10000, 25000, 30000)).assertFalse();
      expect(AppLockService.shouldLockOnResume(true, 10000, 45000, 30000)).assertTrue();

      // ServerStatusSnapshot summary
      const onlineSnap: ServerStatusSnapshot = new ServerStatusSnapshot('s1');
      onlineSnap.online = true;
      onlineSnap.dlSpeed = 1048576;
      onlineSnap.ulSpeed = 524288;
      onlineSnap.freeSpaceOnDisk = 10737418240;
      expect(onlineSnap.getSummaryLine().includes('1.0 MB/s')).assertTrue();
      expect(onlineSnap.getSummaryLine().includes('10.00 GB')).assertTrue();

      const offlineSnap: ServerStatusSnapshot = new ServerStatusSnapshot('s2');
      offlineSnap.online = false;
      offlineSnap.errorText = '连接超时';
      expect(offlineSnap.getSummaryLine()).assertEqual('离线 · 连接超时');

      // DownloadHistoryRecord round-trip
      const rec: DownloadHistoryRecord = new DownloadHistoryRecord('k1', 'Ubuntu 24.04', 'search', 'abc123', 'magnet:?xt=urn:btih:abc123', 1765872000000);
      const restored: DownloadHistoryRecord = DownloadHistoryRecord.fromJson(rec.toJson());
      expect(restored.title).assertEqual('Ubuntu 24.04');
      expect(restored.getSourceLabel()).assertEqual('种子搜索');
      expect(restored.hash).assertEqual('abc123');
    });

    it('computes TpUI segmented control geometry and guards invalid bounds', 0, () => {
      expect(TpRadius.PILL).assertEqual(999);
      expect(TpLayoutMath.clampIndex(-2, 3)).assertEqual(0);
      expect(TpLayoutMath.clampIndex(5, 3)).assertEqual(2);
      expect(TpLayoutMath.clampIndex(1, 0)).assertEqual(0);
      expect(TpLayoutMath.computeSegmentItemWidth(308, 3, 4)).assertEqual(100);
      expect(TpLayoutMath.computeSegmentItemWidth(0, 3, 4)).assertEqual(0);
      expect(TpLayoutMath.computeSegmentOffset(308, 3, 2, 4)).assertEqual(200);
      expect(TpLayoutMath.computeSegmentOffset(308, 3, 9, 4)).assertEqual(200);
    });

    it('parses server logs, computes speed peaks, buckets piece states and classifies media files', 0, () => {
      // ServerLogEntry & PeerLogEntry
      const warnLog: ServerLogEntry = ServerLogEntry.fromJson({
        'id': 42,
        'message': 'Tracker announce timed out',
        'timestamp': 1765872000000,
        'type': ServerLogType.WARNING
      });
      expect(warnLog.getLevelLabel()).assertEqual('警告');
      expect(warnLog.isWarningOrCritical()).assertTrue();
      expect(warnLog.getFormattedTime().length > 0).assertTrue();

      const peerLog: PeerLogEntry = PeerLogEntry.fromJson({
        'id': 7,
        'ip': '192.168.1.99',
        'timestamp': 1765872000,
        'blocked': true,
        'reason': 'IP filter'
      });
      expect(peerLog.ip).assertEqual('192.168.1.99');
      expect(peerLog.blocked).assertTrue();

      // Speed trend sampling & peak
      let hist: number[] = [];
      for (let i: number = 1; i <= 60; i++) {
        hist = TpChartMath.appendSample(hist, i * 1024, 48);
      }
      expect(hist.length).assertEqual(48);
      expect(TpChartMath.computePeak(hist)).assertEqual(60 * 1024);

      // Piece heatmap down-sampling & summary
      const pieces: number[] = [2, 2, 2, 1, 0, 0, 2, 2];
      const buckets: number[] = TpChartMath.bucketPieceStates(pieces, 4);
      expect(buckets.length).assertEqual(4);
      expect(buckets[0]).assertEqual(2);
      expect(buckets[1]).assertEqual(1);
      expect(buckets[2]).assertEqual(0);
      expect(buckets[3]).assertEqual(2);

      const summary: PieceSummary = TpChartMath.summarizePieces(pieces);
      expect(summary.total).assertEqual(8);
      expect(summary.downloaded).assertEqual(5);
      expect(summary.downloading).assertEqual(1);
      expect(summary.missing).assertEqual(2);
      expect(summary.getCompletionPercent()).assertEqual(63);

      // Video & subtitle classification
      expect(TpChartMath.isVideoFile('Movie.2026.2160p.MKV')).assertTrue();
      expect(TpChartMath.isVideoFile('readme.txt')).assertFalse();
      expect(TpChartMath.isSubtitleFile('Episode01.chs.ass')).assertTrue();
      expect(TpChartMath.isSubtitleFile('cover.jpg')).assertFalse();
    });

    it('resolves responsive window breakpoints and layout predicates accurately', 0, () => {
      expect(TpBreakpoint.resolve(0)).assertEqual('sm');
      expect(TpBreakpoint.resolve(360)).assertEqual('sm');
      expect(TpBreakpoint.resolve(599)).assertEqual('sm');
      expect(TpBreakpoint.resolve(600)).assertEqual('md');
      expect(TpBreakpoint.resolve(839)).assertEqual('md');
      expect(TpBreakpoint.resolve(840)).assertEqual('lg');
      expect(TpBreakpoint.resolve(1280)).assertEqual('lg');

      expect(TpBreakpoint.isWide('sm')).assertFalse();
      expect(TpBreakpoint.isWide('md')).assertTrue();
      expect(TpBreakpoint.isWide('lg')).assertTrue();

      expect(TpBreakpoint.isTabletRail('sm')).assertFalse();
      expect(TpBreakpoint.isTabletRail('md')).assertTrue();
      expect(TpBreakpoint.isTabletRail('lg')).assertTrue();

      expect(TpBreakpoint.resolveGridColumns('sm', 1, 2, 4)).assertEqual(1);
      expect(TpBreakpoint.resolveGridColumns('md', 1, 2, 4)).assertEqual(2);
      expect(TpBreakpoint.resolveGridColumns('lg', 1, 2, 4)).assertEqual(4);
    });

    it('parses tracker URLs, classifies torrent health issues, and aggregates domains', 0, () => {
      // URL filtering & domain extraction
      expect(TrackerHealthHelper.isRealTrackerUrl('**[DHT]**')).assertFalse();
      expect(TrackerHealthHelper.isRealTrackerUrl('**[PeX]**')).assertFalse();
      expect(TrackerHealthHelper.isRealTrackerUrl('https://Tracker.Example.com:8443/announce?passkey=abc')).assertTrue();
      expect(TrackerHealthHelper.extractTrackerDomain('https://Tracker.Example.com:8443/announce?passkey=abc'))
        .assertEqual('tracker.example.com:8443');
      expect(TrackerHealthHelper.extractTrackerDomain('udp://open.stealth.si:80/announce'))
        .assertEqual('open.stealth.si:80');

      const parsedUrls: string[] = TrackerHealthHelper.parseTrackerUrls(
        'https://a.com/announce\n\n**[DHT]**\nudp://b.org:1337/announce\nhttps://a.com/announce\ninvalid-line'
      );
      expect(parsedUrls.length).assertEqual(2);
      expect(parsedUrls[0]).assertEqual('https://a.com/announce');
      expect(parsedUrls[1]).assertEqual('udp://b.org:1337/announce');

      // Health classification: trackerError
      const t1: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'h1',
        'name': 'PT.Movie.mkv',
        'state': 'stalledUP',
        'progress': 1,
        'num_seeds': 3
      });
      const trFail: TorrentTracker = TorrentTracker.fromJson({
        'url': 'https://pt.site.org/announce.php?passkey=old',
        'status': 4,
        'msg': 'Invalid passkey'
      });
      const trDht: TorrentTracker = TorrentTracker.fromJson({
        'url': '**[DHT]**',
        'status': 0
      });
      const issue1: TrackerHealthItem | null = TrackerHealthHelper.classifyTorrentHealth(t1, [trDht, trFail]);
      expect(issue1 !== null).assertTrue();
      expect(issue1!.issueType).assertEqual('trackerError');
      expect(issue1!.detailMessage).assertEqual('Invalid passkey');

      // Health classification: missingFiles takes highest priority
      const tMissing: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'h2',
        'name': 'Missing.iso',
        'state': 'missingFiles',
        'progress': 1
      });
      const issue2: TrackerHealthItem | null = TrackerHealthHelper.classifyTorrentHealth(tMissing, [trFail]);
      expect(issue2 !== null).assertTrue();
      expect(issue2!.issueType).assertEqual('missingFiles');

      // Health classification: stalledNoSeeds
      const tStalled: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'h3',
        'name': 'Rare.iso',
        'state': 'stalledDL',
        'progress': 0.2,
        'num_seeds': 0
      });
      const trOk: TorrentTracker = TorrentTracker.fromJson({
        'url': 'udp://tracker.opentrackr.org:1337/announce',
        'status': 2
      });
      const issue3: TrackerHealthItem | null = TrackerHealthHelper.classifyTorrentHealth(tStalled, [trOk]);
      expect(issue3 !== null).assertTrue();
      expect(issue3!.issueType).assertEqual('stalledNoSeeds');

      // Healthy torrent returns null
      const tHealthy: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'h4',
        'name': 'Ubuntu.iso',
        'state': 'uploading',
        'progress': 1,
        'num_seeds': 12
      });
      expect(TrackerHealthHelper.classifyTorrentHealth(tHealthy, [trOk]) === null).assertTrue();

      // Domain aggregation sorted by errorCount desc
      const domains: TrackerDomainSummary[] = TrackerHealthHelper.aggregateTrackerDomains([
        { hash: 'h1', trackers: [trDht, trFail] },
        { hash: 'h3', trackers: [trOk] },
        { hash: 'h4', trackers: [trOk] }
      ]);
      expect(domains.length).assertEqual(2);
      expect(domains[0].domain).assertEqual('pt.site.org');
      expect(domains[0].errorCount).assertEqual(1);
      expect(domains[1].domain).assertEqual('tracker.opentrackr.org:1337');
      expect(domains[1].torrentCount).assertEqual(2);
      expect(domains[1].workingCount).assertEqual(2);
    });

    it('parses movie, TV series, anime, Chinese drama, and non-media torrent names accurately', 0, () => {
      // 1. Western 4K UHD Remux movie
      const movie: ParsedMediaMeta = MediaTitleParser.parse(
        'Dune.Part.Two.2024.2160p.UHD.BluRay.REMUX.DV.HDR10+.HEVC.TrueHD.Atmos-FraMeSToR.mkv'
      );
      expect(movie.kind).assertEqual('movie');
      expect(movie.cleanTitle).assertEqual('Dune Part Two');
      expect(movie.year).assertEqual(2024);
      expect(movie.resolution).assertEqual('4K');
      expect(movie.hdrTag).assertEqual('DV');
      expect(movie.audioTag).assertEqual('Atmos');
      expect(movie.codecTag).assertEqual('HEVC');
      expect(movie.releaseGroup).assertEqual('FraMeSToR');

      // 2. Western TV series episode
      const ep: ParsedMediaMeta = MediaTitleParser.parse(
        'Severance.S02E05.2160p.ATVP.WEB-DL.DDP5.1.Atmos.DV.H.265-FLUX'
      );
      expect(ep.kind).assertEqual('series');
      expect(ep.cleanTitle).assertEqual('Severance');
      expect(ep.season).assertEqual(2);
      expect(ep.episode).assertEqual(5);
      expect(ep.getEpisodeBadge()).assertEqual('S02E05');

      // 3. Anime fansub
      const anime: ParsedMediaMeta = MediaTitleParser.parse(
        '[ANi] 葬送的芙莉莲 - 12 [1080P][Baha][WEB-DL][AAC AVC][CHT]'
      );
      expect(anime.kind).assertEqual('anime');
      expect(anime.cleanTitle).assertEqual('葬送的芙莉莲');
      expect(anime.episode).assertEqual(12);
      expect(anime.resolution).assertEqual('1080P');
      expect(anime.subtitleTag).assertEqual('繁中');
      expect(anime.releaseGroup).assertEqual('ANi');

      // 4. Chinese drama
      const cnDrama: ParsedMediaMeta = MediaTitleParser.parse('庆余年.第二季.EP08.2024.4K.HDR.国语中字');
      expect(cnDrama.kind).assertEqual('series');
      expect(cnDrama.cleanTitle).assertEqual('庆余年');
      expect(cnDrama.season).assertEqual(2);
      expect(cnDrama.episode).assertEqual(8);
      expect(cnDrama.resolution).assertEqual('4K');
      expect(cnDrama.hdrTag).assertEqual('HDR');
      expect(cnDrama.subtitleTag).assertEqual('中字');

      // 5. Non-media ISO & hex hash stay as 'other'
      const iso: ParsedMediaMeta = MediaTitleParser.parse('ubuntu-24.04-desktop-amd64.iso');
      expect(iso.kind).assertEqual('other');
      const hex: ParsedMediaMeta = MediaTitleParser.parse('6a585f6f14a819bd6fbae94dec6370e76a09d8ce');
      expect(hex.kind).assertEqual('other');
      expect(hex.getTmdbCacheKey()).assertEqual('');

      // 6. TmdbConfig URL builder & bilingual search candidate splitting
      const cfg: TmdbConfig = new TmdbConfig();
      cfg.apiKey = '1234567890abcdef1234567890abcdef';
      expect(cfg.isConfigured()).assertTrue();
      expect(cfg.hasAnySourceEnabled()).assertTrue();
      expect(cfg.buildPosterUrl('/abc.jpg')).assertEqual('https://image.tmdb.org/t/p/w342/abc.jpg');

      const bilingual: ParsedMediaMeta = MediaTitleParser.parse(
        '[喵萌奶茶屋] 葬送的芙莉莲 / Sousou no Frieren - 12 [1080P][简日双语]'
      );
      const candidates: string[] = MediaTitleParser.buildSearchCandidates(bilingual);
      expect(candidates.length >= 2).assertTrue();
      expect(candidates[0]).assertEqual('葬送的芙莉莲');
      expect(candidates[1]).assertEqual('Sousou no Frieren');
    });

    it('aggregates multi-episode series torrents into sorted group units while keeping singletons flat', 0, () => {
      const e5: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'ep5',
        'name': 'Severance.S02E05.2160p.WEB-DL.DV.H.265',
        'size': 4000,
        'progress': 0.5,
        'dlspeed': 1000,
        'state': 'downloading'
      });
      const e2: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'ep2',
        'name': 'Severance.S02E02.2160p.WEB-DL.DV.H.265',
        'size': 3000,
        'progress': 1.0,
        'dlspeed': 0,
        'state': 'uploading'
      });
      const solo: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'mov1',
        'name': 'Dune.Part.Two.2024.2160p.REMUX.DV',
        'size': 50000,
        'progress': 1.0,
        'state': 'uploading'
      });

      const units: MediaDisplayUnit[] = MediaGroupAggregator.groupTorrents([e5, solo, e2]);
      expect(units.length).assertEqual(2);
      expect(units[0].isSeriesGroup).assertTrue();
      expect(units[0].torrents.length).assertEqual(2);
      // Sorted ascending by episode number: E02 before E05
      expect(units[0].torrents[0].hash).assertEqual('ep2');
      expect(units[0].torrents[1].hash).assertEqual('ep5');
      expect(units[0].completedCount).assertEqual(1);
      expect(units[0].totalSize).assertEqual(7000);
      expect(units[0].totalDlSpeed).assertEqual(1000);
      expect(units[1].isSeriesGroup).assertFalse();
      expect(units[1].torrents[0].hash).assertEqual('mov1');
    });

    it('builds PT site assets and evaluates zero-HR smart prune candidates', 0, () => {
      const nowSec: number = 1765000000;
      const day: number = 86400;

      const pruneableBig: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'p1',
        'name': 'Old.4K.Remux.mkv',
        'size': 80 * 1024 * 1024 * 1024,
        'progress': 1,
        'state': 'stalledUP',
        'ratio': 2.5,
        'uploaded': 200 * 1024 * 1024 * 1024,
        'upspeed': 0,
        'dlspeed': 0,
        'seeding_time': 15 * day,
        'last_activity': nowSec - 6 * day,
        'tracker': 'https://pt.site-a.org/announce.php?passkey=xxx',
        'tags': 'movies'
      });

      const protectedHr: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'p2',
        'name': 'Keep.Forever.mkv',
        'size': 90 * 1024 * 1024 * 1024,
        'progress': 1,
        'state': 'stalledUP',
        'ratio': 5.0,
        'seeding_time': 30 * day,
        'last_activity': nowSec - 10 * day,
        'tracker': 'https://pt.site-a.org/announce.php?passkey=xxx',
        'tags': '保种, 4k'
      });

      const activeUploading: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'p3',
        'name': 'Hot.Seeding.mkv',
        'size': 40 * 1024 * 1024 * 1024,
        'progress': 1,
        'state': 'uploading',
        'ratio': 3.0,
        'upspeed': 2048000,
        'seeding_time': 20 * day,
        'last_activity': nowSec,
        'tracker': 'https://pt.site-b.com/announce'
      });

      const youngSeed: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'p4',
        'name': 'Fresh.Seed.mkv',
        'size': 20 * 1024 * 1024 * 1024,
        'progress': 1,
        'state': 'stalledUP',
        'ratio': 1.8,
        'seeding_time': 2 * day,
        'last_activity': nowSec - 1 * day,
        'tracker': 'https://pt.site-b.com/announce'
      });

      const all: TorrentInfo[] = [pruneableBig, protectedHr, activeUploading, youngSeed];
      const assets: PtSiteAsset[] = PtAssetAnalyzer.buildSiteAssets(all);
      expect(assets.length).assertEqual(2);
      expect(assets[0].domain).assertEqual('pt.site-a.org');
      expect(assets[0].torrentCount).assertEqual(2);
      expect(assets[1].domain).assertEqual('pt.site-b.com');
      expect(assets[1].currentUpSpeed).assertEqual(2048000);

      const policy: PrunePolicy = new PrunePolicy(); // minRatio=1.0, minSeedingDays=7, minIdleDays=3
      const candidates: PruneCandidate[] = PtAssetAnalyzer.evaluatePruneCandidates(all, policy, nowSec);
      expect(candidates.length).assertEqual(1);
      expect(candidates[0].torrent.hash).assertEqual('p1');
      expect(candidates[0].seedingDays).assertEqual(15);
      expect(candidates[0].idleDays).assertEqual(6);
      expect(PtAssetAnalyzer.computeTotalReclaimable(candidates)).assertEqual(80 * 1024 * 1024 * 1024);
    });

    it('builds LiveDownloadSnapshot for active downloads and returns null when idle', 0, () => {
      const idle: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'i1',
        'name': 'Seed.mkv',
        'progress': 1,
        'dlspeed': 0,
        'state': 'uploading'
      });
      expect(LiveDownloadService.buildSnapshot([idle]) === null).assertTrue();

      const dl1: TorrentInfo = TorrentInfo.fromJson({
        'hash': 'd1',
        'name': 'Dune.Part.Two.2024.2160p.REMUX.DV.mkv',
        'progress': 0.64,
        'dlspeed': 25 * 1024 * 1024,
        'eta': 120,
        'state': 'downloading'
      });
      const snap: LiveDownloadSnapshot | null = LiveDownloadService.buildSnapshot([idle, dl1]);
      expect(snap !== null).assertTrue();
      expect(snap!.activeCount).assertEqual(1);
      expect(snap!.progressPercent).assertEqual(64);
      expect(snap!.title).assertEqual('Dune Part Two');
    });

    it('infers TpToast semantic severity accurately across messages', 0, () => {
      expect(TpToast.inferType('保存服务端参数失败')).assertEqual('error');
      expect(TpToast.inferType('请先连接 qBittorrent 服务器')).assertEqual('warning');
      expect(TpToast.inferType('已开启备用限速（龟速模式）')).assertEqual('success');
      expect(TpToast.inferType('节点响应 42 ms')).assertEqual('info');
    });

    it('indexes torrents in O(1), diffs LazyListDataSource keys, and detects error states', 0, () => {
      const okItem: TorrentInfo = TorrentInfo.fromJson({ 'hash': 'h1', 'name': 'Movie A', 'state': 'uploading', 'upspeed': 2048 });
      const errItem: TorrentInfo = TorrentInfo.fromJson({ 'hash': 'h2', 'name': 'Movie B', 'state': 'missingFiles' });
      expect(okItem.isError()).assertFalse();
      expect(okItem.isActive()).assertTrue();
      expect(errItem.isError()).assertTrue();

      LiveTorrentIndex.rebuild([okItem, errItem]);
      expect(LiveTorrentIndex.size()).assertEqual(2);
      expect(LiveTorrentIndex.find('h2')?.name).assertEqual('Movie B');
      expect(LiveTorrentIndex.find('missing') === null).assertTrue();

      const ds: LazyListDataSource<TorrentInfo> = new LazyListDataSource<TorrentInfo>();
      const changed1: boolean = ds.replaceWithKeys([okItem, errItem], (t: TorrentInfo) => t.hash);
      expect(changed1).assertTrue();
      expect(ds.totalCount()).assertEqual(2);

      const okUpdated: TorrentInfo = TorrentInfo.fromJson({ 'hash': 'h1', 'name': 'Movie A', 'state': 'uploading', 'upspeed': 4096 });
      const changed2: boolean = ds.replaceWithKeys([okUpdated, errItem], (t: TorrentInfo) => t.hash);
      expect(changed2).assertFalse();
      expect(ds.getData(0).upspeed).assertEqual(4096);
    });
  });
}
