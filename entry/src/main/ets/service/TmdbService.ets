import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { MediaDisplayUnit, ParsedMediaMeta, TmdbConfig, TmdbMetadata } from '../model/MediaInfo';
import { MediaTitleParser } from '../common/utils/MediaTitleParser';
import { PreferencesStore } from '../store/PreferencesStore';
import { Logger } from '../common/utils/Logger';

export class TmdbTestResult {
  success: boolean = false;
  latencyMs: number = 0;
  message: string = '';
}

export class TmdbService {
  private static instance: TmdbService | null = null;
  private static readonly HIT_TTL_MS: number = 14 * 24 * 60 * 60 * 1000;
  private static readonly MISS_TTL_MS: number = 12 * 60 * 60 * 1000;
  private static readonly DESKTOP_UA: string =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
  private static readonly BGM_UA: string = 'TorrentPilot/2.0 (HarmonyOS; qBittorrent Client)';

  private config: TmdbConfig = new TmdbConfig();
  private cache: Map<string, TmdbMetadata> = new Map<string, TmdbMetadata>();
  private verifiedLocalFiles: Set<string> = new Set<string>();
  private inFlight: Set<string> = new Set<string>();
  private initialized: boolean = false;
  private initPromise: Promise<void> | null = null;

  static getInstance(): TmdbService {
    if (TmdbService.instance === null) {
      TmdbService.instance = new TmdbService();
    }
    return TmdbService.instance;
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
    const store: PreferencesStore = PreferencesStore.getInstance();
    this.config = await store.loadTmdbConfig();
    const list: TmdbMetadata[] = await store.loadTmdbCache();
    this.cache.clear();
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].cacheKey.length > 0) {
        this.cache.set(list[i].cacheKey, list[i]);
      }
    }
    this.initialized = true;
  }

  getConfig(): TmdbConfig {
    return this.config;
  }

  isConfigured(): boolean {
    return this.config.isConfigured();
  }

  hasAnySourceEnabled(): boolean {
    return this.config.hasAnySourceEnabled();
  }

  async updateConfig(next: TmdbConfig): Promise<void> {
    await this.ensureInitialized();
    this.config = next;
    await PreferencesStore.getInstance().saveTmdbConfig(next);
  }

  getCachedHitCount(): number {
    let count: number = 0;
    this.cache.forEach((meta: TmdbMetadata) => {
      if (!meta.notFound && (meta.tmdbId > 0 || meta.title.length > 0)) {
        count += 1;
      }
    });
    return count;
  }

  async clearCache(): Promise<void> {
    await this.ensureInitialized();
    this.cache.clear();
    this.verifiedLocalFiles.clear();
    await PreferencesStore.getInstance().saveTmdbCache([]);
    // Clean local downloaded poster files
    try {
      const cacheDir: string = PreferencesStore.getInstance().getCacheDir();
      if (cacheDir.length > 0) {
        const posterDir: string = `${cacheDir}/tp_posters`;
        if (fileIo.accessSync(posterDir)) {
          const files: string[] = fileIo.listFileSync(posterDir);
          for (let i: number = 0; i < files.length; i++) {
            try {
              fileIo.unlinkSync(`${posterDir}/${files[i]}`);
            } catch (_e) {
              // ignore individual unlink error
            }
          }
        }
      }
    } catch (_err) {
      // ignore cache dir cleanup error
    }
  }

  getCachedMeta(cacheKey: string): TmdbMetadata | null {
    if (cacheKey.length === 0) {
      return null;
    }
    const existing: TmdbMetadata | undefined = this.cache.get(cacheKey);
    if (!existing || existing.notFound) {
      return null;
    }
    return existing;
  }

  buildPosterUrl(meta: TmdbMetadata | null): string {
    if (meta === null) {
      return '';
    }
    if (meta.localPosterPath.length > 0) {
      if (this.verifiedLocalFiles.has(meta.localPosterPath)) {
        return `file://${meta.localPosterPath}`;
      }
      try {
        if (fileIo.accessSync(meta.localPosterPath)) {
          this.verifiedLocalFiles.add(meta.localPosterPath);
          return `file://${meta.localPosterPath}`;
        }
      } catch (_e) {
        // fallback below
      }
    }
    if (meta.directPosterUrl.length > 0) {
      return meta.directPosterUrl;
    }
    if (meta.posterPath.length > 0) {
      return this.config.buildPosterUrl(meta.posterPath);
    }
    return '';
  }

  async prefetchWindow(
    units: MediaDisplayUnit[],
    startIndex: number,
    endIndex: number,
    onUpdated: () => void
  ): Promise<void> {
    if (units.length === 0) {
      return;
    }
    const safeStart: number = Math.max(0, startIndex - 4);
    const safeEnd: number = Math.min(units.length, Math.max(endIndex + 10, safeStart + 18));
    const windowSlice: MediaDisplayUnit[] = units.slice(safeStart, safeEnd);
    await this.prefetchUnits(windowSlice, onUpdated);
  }

  async prefetchUnits(units: MediaDisplayUnit[], onUpdated: () => void): Promise<void> {
    await this.ensureInitialized();
    if (!this.config.hasAnySourceEnabled() || units.length === 0) {
      return;
    }

    const now: number = Date.now();
    const pendingMetas: ParsedMediaMeta[] = [];
    const seenKeys: Set<string> = new Set<string>();

    for (let i: number = 0; i < units.length; i++) {
      const meta: ParsedMediaMeta = units[i].primaryMeta;
      const key: string = meta.getTmdbCacheKey();
      if (key.length === 0 || seenKeys.has(key) || this.inFlight.has(key)) {
        continue;
      }
      const cached: TmdbMetadata | undefined = this.cache.get(key);
      if (cached !== undefined) {
        const ttl: number = cached.notFound ? TmdbService.MISS_TTL_MS : TmdbService.HIT_TTL_MS;
        if (now - cached.fetchedAt < ttl) {
          continue;
        }
      }
      seenKeys.add(key);
      pendingMetas.push(meta);
    }

    if (pendingMetas.length === 0) {
      return;
    }

    const chunkSize: number = 3;
    let changed: boolean = false;
    for (let i: number = 0; i < pendingMetas.length; i += chunkSize) {
      const chunk: ParsedMediaMeta[] = pendingMetas.slice(i, i + chunkSize);
      const tasks: Promise<boolean>[] = [];
      for (let j: number = 0; j < chunk.length; j++) {
        tasks.push(this.resolveWithWaterfall(chunk[j]));
      }
      const results: boolean[] = await Promise.all(tasks);
      let batchChanged: boolean = false;
      for (let j: number = 0; j < results.length; j++) {
        if (results[j]) {
          batchChanged = true;
          changed = true;
        }
      }
      if (batchChanged) {
        onUpdated();
      }
    }

    if (changed) {
      await this.persistCache();
    }
  }

  async searchManualCandidates(keyword: string): Promise<TmdbMetadata[]> {
    await this.ensureInitialized();
    const q: string = keyword.trim();
    if (q.length === 0) {
      return [];
    }

    const tasks: Promise<TmdbMetadata[]>[] = [];
    if (this.config.isConfigured()) {
      tasks.push(this.searchTmdbList(q, 'multi', 0));
    }
    if (this.config.enableDouban) {
      tasks.push(this.searchDoubanList(q));
    }
    if (this.config.enableBangumi) {
      tasks.push(this.searchBangumiList(q, [2, 6]));
    }
    if (this.config.enableFreeFallback) {
      tasks.push(this.searchTvMazeList(q));
      tasks.push(this.searchItunesList(q));
    }

    const groups: TmdbMetadata[][] = await Promise.all(tasks);
    const merged: TmdbMetadata[] = [];
    for (let i: number = 0; i < groups.length; i++) {
      const list: TmdbMetadata[] = groups[i];
      for (let j: number = 0; j < list.length && j < 4; j++) {
        merged.push(list[j]);
      }
    }
    return merged.slice(0, 15);
  }

  async applyManualMatch(cacheKey: string, candidate: TmdbMetadata): Promise<void> {
    await this.ensureInitialized();
    if (cacheKey.length === 0) {
      return;
    }
    const saved: TmdbMetadata = TmdbMetadata.fromJson(candidate.toJson());
    saved.cacheKey = cacheKey;
    saved.fetchedAt = Date.now();
    saved.notFound = false;
    if (saved.source === 'douban' && saved.directPosterUrl.length > 0 && saved.localPosterPath.length === 0) {
      saved.localPosterPath = await this.downloadDoubanPosterToCache(saved.directPosterUrl, `manual_${saved.tmdbId}`);
    }
    this.cache.set(cacheKey, saved);
    await this.persistCache();
  }

  async testConnection(testConfig: TmdbConfig): Promise<TmdbTestResult> {
    const res: TmdbTestResult = new TmdbTestResult();
    if (!testConfig.isConfigured()) {
      res.message = '请输入有效的 TMDB API Key 或 Read Access Token';
      return res;
    }
    const start: number = Date.now();
    const endpoint: string = `${testConfig.getNormalizedApiBase()}/configuration`;
    const req: http.HttpRequest = http.createHttp();
    try {
      const isBearer: boolean = this.isBearerToken(testConfig.apiKey);
      const url: string = isBearer ? endpoint : `${endpoint}?api_key=${encodeURIComponent(testConfig.apiKey.trim())}`;
      const headers: Record<string, string> = { 'Accept': 'application/json' };
      if (isBearer) {
        headers['Authorization'] = `Bearer ${testConfig.apiKey.trim()}`;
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
        res.message = `连接成功（${res.latencyMs} ms）`;
      } else if (response.responseCode === 401) {
        res.message = 'API Key 无效或未授权（401）';
      } else {
        res.message = `服务端返回 HTTP ${response.responseCode}`;
      }
    } catch (_err) {
      res.latencyMs = Date.now() - start;
      res.message = 'TMDB 直连超时，可填写反代地址；同时豆瓣/Bangumi 免 Key 源已自动启用';
    } finally {
      req.destroy();
    }
    return res;
  }

  private async resolveWithWaterfall(meta: ParsedMediaMeta): Promise<boolean> {
    const key: string = meta.getTmdbCacheKey();
    if (key.length === 0) {
      return false;
    }
    this.inFlight.add(key);
    try {
      const candidates: string[] = MediaTitleParser.buildSearchCandidates(meta);
      if (candidates.length === 0) {
        return false;
      }

      const sourceOrder: string[] = this.getSourceOrder(meta);
      let matched: TmdbMetadata | null = null;

      for (let sIdx: number = 0; sIdx < sourceOrder.length && matched === null; sIdx++) {
        const src: string = sourceOrder[sIdx];
        for (let cIdx: number = 0; cIdx < candidates.length && matched === null; cIdx++) {
          const query: string = candidates[cIdx];
          if (src === 'tmdb') {
            matched = await this.queryTmdbFirst(query, meta);
          } else if (src === 'bangumi') {
            const types: number[] = meta.kind === 'anime' ? [2] : [6, 2];
            const list: TmdbMetadata[] = await this.searchBangumiList(query, types);
            if (list.length > 0) {
              matched = list[0];
            }
          } else if (src === 'douban') {
            const list: TmdbMetadata[] = await this.searchDoubanList(query);
            if (list.length > 0) {
              matched = list[0];
              if (matched.directPosterUrl.length > 0) {
                matched.localPosterPath = await this.downloadDoubanPosterToCache(
                  matched.directPosterUrl,
                  `db_${matched.tmdbId}`
                );
              }
            }
          } else if (src === 'tvmaze') {
            const list: TmdbMetadata[] = await this.searchTvMazeList(query);
            if (list.length > 0) {
              matched = list[0];
            }
          } else if (src === 'itunes') {
            const list: TmdbMetadata[] = await this.searchItunesList(query);
            if (list.length > 0) {
              matched = list[0];
            }
          }
        }
      }

      if (matched !== null) {
        matched.cacheKey = key;
        matched.fetchedAt = Date.now();
        matched.notFound = false;
        this.cache.set(key, matched);
        return true;
      }

      const miss: TmdbMetadata = new TmdbMetadata();
      miss.cacheKey = key;
      miss.fetchedAt = Date.now();
      miss.notFound = true;
      this.cache.set(key, miss);
      return false;
    } catch (err) {
      Logger.warn(`Metadata waterfall failed for ${meta.cleanTitle}: ${JSON.stringify(err)}`);
      return false;
    } finally {
      this.inFlight.delete(key);
    }
  }

  private getSourceOrder(meta: ParsedMediaMeta): string[] {
    const order: string[] = [];
    if (meta.kind === 'anime') {
      if (this.config.enableBangumi) {
        order.push('bangumi');
      }
      if (this.config.isConfigured()) {
        order.push('tmdb');
      }
      if (this.config.enableDouban) {
        order.push('douban');
      }
      if (this.config.enableFreeFallback) {
        order.push('tvmaze');
      }
      return order;
    }

    if (this.config.isConfigured()) {
      order.push('tmdb');
    }
    if (this.config.enableDouban) {
      order.push('douban');
    }
    if (meta.kind === 'series') {
      if (this.config.enableFreeFallback) {
        order.push('tvmaze');
      }
      if (this.config.enableBangumi) {
        order.push('bangumi');
      }
    } else {
      if (this.config.enableFreeFallback) {
        order.push('itunes');
      }
      if (this.config.enableBangumi) {
        order.push('bangumi');
      }
    }
    return order;
  }

  private async queryTmdbFirst(query: string, meta: ParsedMediaMeta): Promise<TmdbMetadata | null> {
    const primaryType: string = meta.kind === 'movie' ? 'movie' : 'tv';
    const primaryList: TmdbMetadata[] = await this.searchTmdbList(query, primaryType, meta.kind === 'movie' ? meta.year : 0);
    if (primaryList.length > 0) {
      return primaryList[0];
    }
    // Fallback to /search/multi without strict year filter
    const multiList: TmdbMetadata[] = await this.searchTmdbList(query, 'multi', 0);
    return multiList.length > 0 ? multiList[0] : null;
  }

  private async searchTmdbList(query: string, searchType: string, year: number): Promise<TmdbMetadata[]> {
    const results: TmdbMetadata[] = [];
    const req: http.HttpRequest = http.createHttp();
    try {
      const isBearer: boolean = this.isBearerToken(this.config.apiKey);
      let url: string = `${this.config.getNormalizedApiBase()}/search/${searchType}?query=${encodeURIComponent(query)}&language=zh-CN&page=1`;
      if (searchType === 'movie' && year > 0) {
        url += `&year=${year}`;
      }
      if (!isBearer) {
        url += `&api_key=${encodeURIComponent(this.config.apiKey.trim())}`;
      }
      const headers: Record<string, string> = { 'Accept': 'application/json' };
      if (isBearer) {
        headers['Authorization'] = `Bearer ${this.config.apiKey.trim()}`;
      }

      const response: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        connectTimeout: 5500,
        readTimeout: 5500
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return results;
      }
      const bodyStr: string = typeof response.result === 'string' ? response.result as string : '';
      if (bodyStr.length === 0) {
        return results;
      }
      const parsed: Record<string, Object> = JSON.parse(bodyStr) as Record<string, Object>;
      const rawList: Object | undefined = parsed['results'];
      if (!Array.isArray(rawList)) {
        return results;
      }
      const arr: Object[] = rawList as Object[];
      for (let i: number = 0; i < arr.length && results.length < 5; i++) {
        const item: Record<string, Object> = arr[i] as Record<string, Object>;
        const mt: string = searchType === 'multi'
          ? (typeof item['media_type'] === 'string' ? item['media_type'] as string : 'movie')
          : searchType;
        if (mt !== 'movie' && mt !== 'tv') {
          continue;
        }
        const entry: TmdbMetadata = new TmdbMetadata();
        entry.source = 'tmdb';
        entry.mediaType = mt;
        entry.tmdbId = typeof item['id'] === 'number' ? item['id'] as number : 0;
        const titleField: Object | undefined = mt === 'movie' ? item['title'] : item['name'];
        const origField: Object | undefined = mt === 'movie' ? item['original_title'] : item['original_name'];
        const dateField: Object | undefined = mt === 'movie' ? item['release_date'] : item['first_air_date'];
        entry.title = typeof titleField === 'string' ? titleField as string : query;
        entry.originalTitle = typeof origField === 'string' ? origField as string : '';
        entry.posterPath = typeof item['poster_path'] === 'string' ? item['poster_path'] as string : '';
        entry.voteAverage = typeof item['vote_average'] === 'number' ? item['vote_average'] as number : 0;
        entry.overview = typeof item['overview'] === 'string' ? item['overview'] as string : '';
        if (typeof dateField === 'string' && (dateField as string).length >= 4) {
          entry.releaseYear = (dateField as string).substring(0, 4);
        }
        if (entry.tmdbId > 0) {
          results.push(entry);
        }
      }
    } catch (_err) {
      // silent fallback to next source
    } finally {
      req.destroy();
    }
    return results;
  }

  private async searchBangumiList(query: string, types: number[]): Promise<TmdbMetadata[]> {
    const results: TmdbMetadata[] = [];
    const req: http.HttpRequest = http.createHttp();
    try {
      const filterObj: Record<string, Object> = {};
      filterObj['type'] = types;
      const bodyObj: Record<string, Object> = {};
      bodyObj['keyword'] = query;
      bodyObj['sort'] = 'match';
      bodyObj['filter'] = filterObj;
      const payload: string = JSON.stringify(bodyObj);
      const response: http.HttpResponse = await req.request('https://api.bgm.tv/v0/search/subjects?limit=5', {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'User-Agent': TmdbService.BGM_UA
        },
        extraData: payload,
        connectTimeout: 5500,
        readTimeout: 5500
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return results;
      }
      const bodyStr: string = typeof response.result === 'string' ? response.result as string : '';
      if (bodyStr.length === 0) {
        return results;
      }
      const parsed: Record<string, Object> = JSON.parse(bodyStr) as Record<string, Object>;
      const dataRaw: Object | undefined = parsed['data'];
      if (!Array.isArray(dataRaw)) {
        return results;
      }
      const arr: Object[] = dataRaw as Object[];
      for (let i: number = 0; i < arr.length && results.length < 5; i++) {
        const item: Record<string, Object> = arr[i] as Record<string, Object>;
        const entry: TmdbMetadata = new TmdbMetadata();
        entry.source = 'bangumi';
        entry.mediaType = 'tv';
        entry.tmdbId = typeof item['id'] === 'number' ? item['id'] as number : 0;
        const nameCn: string = typeof item['name_cn'] === 'string' ? (item['name_cn'] as string).trim() : '';
        const nameOrig: string = typeof item['name'] === 'string' ? (item['name'] as string).trim() : '';
        entry.title = nameCn.length > 0 ? nameCn : nameOrig;
        entry.originalTitle = nameOrig;
        const dateStr: string = typeof item['date'] === 'string' ? item['date'] as string : '';
        if (dateStr.length >= 4) {
          entry.releaseYear = dateStr.substring(0, 4);
        }
        const imagesRaw: Object | undefined = item['images'];
        if (imagesRaw !== undefined && imagesRaw !== null && typeof imagesRaw === 'object') {
          const imgs: Record<string, Object> = imagesRaw as Record<string, Object>;
          const large: string = typeof imgs['large'] === 'string' ? imgs['large'] as string : '';
          const commonImg: string = typeof imgs['common'] === 'string' ? imgs['common'] as string : '';
          const medium: string = typeof imgs['medium'] === 'string' ? imgs['medium'] as string : '';
          entry.directPosterUrl = large.length > 0 ? large : (commonImg.length > 0 ? commonImg : medium);
        }
        const ratingRaw: Object | undefined = item['rating'];
        if (ratingRaw !== undefined && ratingRaw !== null && typeof ratingRaw === 'object') {
          const ratingObj: Record<string, Object> = ratingRaw as Record<string, Object>;
          entry.voteAverage = typeof ratingObj['score'] === 'number' ? ratingObj['score'] as number : 0;
        }
        if (entry.title.length > 0) {
          results.push(entry);
        }
      }
    } catch (_err) {
      // silent fallback
    } finally {
      req.destroy();
    }
    return results;
  }

  private async searchDoubanList(query: string): Promise<TmdbMetadata[]> {
    const results: TmdbMetadata[] = [];
    const req: http.HttpRequest = http.createHttp();
    try {
      const url: string = `https://movie.douban.com/j/subject_suggest?q=${encodeURIComponent(query)}`;
      const response: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Accept': 'application/json',
          'Referer': 'https://movie.douban.com/',
          'User-Agent': TmdbService.DESKTOP_UA
        },
        connectTimeout: 5500,
        readTimeout: 5500
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return results;
      }
      const bodyStr: string = typeof response.result === 'string' ? response.result as string : '';
      if (bodyStr.length === 0 || !bodyStr.trim().startsWith('[')) {
        return results;
      }
      const arr: Object[] = JSON.parse(bodyStr) as Object[];
      for (let i: number = 0; i < arr.length && results.length < 5; i++) {
        const item: Record<string, Object> = arr[i] as Record<string, Object>;
        const itemType: string = typeof item['type'] === 'string' ? item['type'] as string : '';
        if (itemType !== 'movie' && itemType !== 'tv' && itemType !== '') {
          continue;
        }
        const entry: TmdbMetadata = new TmdbMetadata();
        entry.source = 'douban';
        entry.mediaType = itemType === 'tv' ? 'tv' : 'movie';
        const idStr: string = typeof item['id'] === 'string' ? item['id'] as string : '0';
        entry.tmdbId = parseInt(idStr, 10) || 0;
        entry.title = typeof item['title'] === 'string' ? (item['title'] as string).trim() : '';
        entry.originalTitle = typeof item['sub_title'] === 'string' ? (item['sub_title'] as string).trim() : '';
        entry.releaseYear = typeof item['year'] === 'string' ? (item['year'] as string).trim() : '';
        const imgUrl: string = typeof item['img'] === 'string' ? (item['img'] as string).trim() : '';
        // Upgrade Douban thumbnail s_ratio_poster -> m_ratio_poster when possible
        entry.directPosterUrl = imgUrl.replace('/s_ratio_poster/', '/m_ratio_poster/');
        if (entry.title.length > 0) {
          results.push(entry);
        }
      }
    } catch (_err) {
      // silent fallback
    } finally {
      req.destroy();
    }
    return results;
  }

  private async downloadDoubanPosterToCache(imgUrl: string, fileKey: string): Promise<string> {
    const cacheDir: string = PreferencesStore.getInstance().getCacheDir();
    if (cacheDir.length === 0 || imgUrl.length === 0) {
      return '';
    }
    const posterDir: string = `${cacheDir}/tp_posters`;
    const safeKey: string = fileKey.replace(/[^a-zA-Z0-9_-]/g, '_');
    const localPath: string = `${posterDir}/${safeKey}.jpg`;
    try {
      if (!fileIo.accessSync(posterDir)) {
        fileIo.mkdirSync(posterDir);
      }
      if (fileIo.accessSync(localPath)) {
        return localPath;
      }
    } catch (_e) {
      try {
        fileIo.mkdirSync(posterDir);
      } catch (_e2) {
        // ignore
      }
    }

    const req: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await req.request(imgUrl, {
        method: http.RequestMethod.GET,
        header: {
          'Referer': 'https://movie.douban.com/',
          'User-Agent': TmdbService.DESKTOP_UA
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 6000,
        readTimeout: 6000
      });
      if (response.responseCode >= 200 && response.responseCode < 300 && response.result instanceof ArrayBuffer) {
        const buffer: ArrayBuffer = response.result as ArrayBuffer;
        if (buffer.byteLength > 256) {
          const file: fileIo.File = fileIo.openSync(
            localPath,
            fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
          );
          try {
            fileIo.writeSync(file.fd, buffer);
          } finally {
            fileIo.closeSync(file);
          }
          return localPath;
        }
      }
    } catch (_err) {
      // ignore image download failure
    } finally {
      req.destroy();
    }
    return '';
  }

  private async searchTvMazeList(query: string): Promise<TmdbMetadata[]> {
    const results: TmdbMetadata[] = [];
    const req: http.HttpRequest = http.createHttp();
    try {
      const url: string = `https://api.tvmaze.com/search/shows?q=${encodeURIComponent(query)}`;
      const response: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Accept': 'application/json' },
        connectTimeout: 5000,
        readTimeout: 5000
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return results;
      }
      const bodyStr: string = typeof response.result === 'string' ? response.result as string : '';
      if (bodyStr.length === 0 || !bodyStr.trim().startsWith('[')) {
        return results;
      }
      const arr: Object[] = JSON.parse(bodyStr) as Object[];
      for (let i: number = 0; i < arr.length && results.length < 4; i++) {
        const wrapper: Record<string, Object> = arr[i] as Record<string, Object>;
        const showRaw: Object | undefined = wrapper['show'];
        if (showRaw === undefined || showRaw === null || typeof showRaw !== 'object') {
          continue;
        }
        const show: Record<string, Object> = showRaw as Record<string, Object>;
        const entry: TmdbMetadata = new TmdbMetadata();
        entry.source = 'tvmaze';
        entry.mediaType = 'tv';
        entry.tmdbId = typeof show['id'] === 'number' ? show['id'] as number : 0;
        entry.title = typeof show['name'] === 'string' ? show['name'] as string : '';
        const premiered: string = typeof show['premiered'] === 'string' ? show['premiered'] as string : '';
        if (premiered.length >= 4) {
          entry.releaseYear = premiered.substring(0, 4);
        }
        const imageRaw: Object | undefined = show['image'];
        if (imageRaw !== undefined && imageRaw !== null && typeof imageRaw === 'object') {
          const imgObj: Record<string, Object> = imageRaw as Record<string, Object>;
          const med: string = typeof imgObj['medium'] === 'string' ? imgObj['medium'] as string : '';
          const orig: string = typeof imgObj['original'] === 'string' ? imgObj['original'] as string : '';
          entry.directPosterUrl = med.length > 0 ? med : orig;
        }
        const ratingRaw: Object | undefined = show['rating'];
        if (ratingRaw !== undefined && ratingRaw !== null && typeof ratingRaw === 'object') {
          const ratingObj: Record<string, Object> = ratingRaw as Record<string, Object>;
          entry.voteAverage = typeof ratingObj['average'] === 'number' ? ratingObj['average'] as number : 0;
        }
        if (entry.title.length > 0) {
          results.push(entry);
        }
      }
    } catch (_err) {
      // silent fallback
    } finally {
      req.destroy();
    }
    return results;
  }

  private async searchItunesList(query: string): Promise<TmdbMetadata[]> {
    const results: TmdbMetadata[] = [];
    const req: http.HttpRequest = http.createHttp();
    try {
      const url: string = `https://itunes.apple.com/search?term=${encodeURIComponent(query)}&media=movie&limit=4`;
      const response: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Accept': 'application/json' },
        connectTimeout: 5000,
        readTimeout: 5000
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        return results;
      }
      const bodyStr: string = typeof response.result === 'string' ? response.result as string : '';
      if (bodyStr.length === 0) {
        return results;
      }
      const parsed: Record<string, Object> = JSON.parse(bodyStr) as Record<string, Object>;
      const rawList: Object | undefined = parsed['results'];
      if (!Array.isArray(rawList)) {
        return results;
      }
      const arr: Object[] = rawList as Object[];
      for (let i: number = 0; i < arr.length && results.length < 4; i++) {
        const item: Record<string, Object> = arr[i] as Record<string, Object>;
        const entry: TmdbMetadata = new TmdbMetadata();
        entry.source = 'itunes';
        entry.mediaType = 'movie';
        entry.tmdbId = typeof item['trackId'] === 'number' ? item['trackId'] as number : 0;
        entry.title = typeof item['trackName'] === 'string' ? item['trackName'] as string : '';
        const relDate: string = typeof item['releaseDate'] === 'string' ? item['releaseDate'] as string : '';
        if (relDate.length >= 4) {
          entry.releaseYear = relDate.substring(0, 4);
        }
        const art: string = typeof item['artworkUrl100'] === 'string' ? item['artworkUrl100'] as string : '';
        entry.directPosterUrl = art.replace('100x100bb', '400x600bb');
        if (entry.title.length > 0 && entry.directPosterUrl.length > 0) {
          results.push(entry);
        }
      }
    } catch (_err) {
      // silent fallback
    } finally {
      req.destroy();
    }
    return results;
  }

  private isBearerToken(key: string): boolean {
    const trimmed: string = key.trim();
    return trimmed.length > 60 || trimmed.startsWith('eyJ');
  }

  private async persistCache(): Promise<void> {
    const list: TmdbMetadata[] = [];
    this.cache.forEach((value: TmdbMetadata) => {
      list.push(value);
    });
    list.sort((a: TmdbMetadata, b: TmdbMetadata) => b.fetchedAt - a.fetchedAt);
    await PreferencesStore.getInstance().saveTmdbCache(list.slice(0, 120));
  }
}
