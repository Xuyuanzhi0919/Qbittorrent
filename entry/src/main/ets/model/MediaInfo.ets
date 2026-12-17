import { TorrentInfo } from './TorrentInfo';

export type MediaKind = 'movie' | 'series' | 'anime' | 'other';

export class ParsedMediaMeta {
  rawName: string = '';
  cleanTitle: string = '';
  groupKey: string = '';
  kind: MediaKind = 'other';
  year: number = 0;
  season: number = 0;
  episode: number = 0;
  isSeasonPack: boolean = false;
  resolution: string = '';
  hdrTag: string = '';
  audioTag: string = '';
  codecTag: string = '';
  subtitleTag: string = '';
  releaseGroup: string = '';

  getEpisodeBadge(): string {
    if (this.season > 0 && this.episode > 0) {
      const s: string = this.season < 10 ? `0${this.season}` : `${this.season}`;
      const e: string = this.episode < 10 ? `0${this.episode}` : `${this.episode}`;
      return `S${s}E${e}`;
    }
    if (this.season > 0 && this.isSeasonPack) {
      const s: string = this.season < 10 ? `0${this.season}` : `${this.season}`;
      return `S${s} 全季`;
    }
    if (this.episode > 0) {
      const e: string = this.episode < 10 ? `0${this.episode}` : `${this.episode}`;
      return `EP${e}`;
    }
    if (this.season > 0) {
      return `第 ${this.season} 季`;
    }
    return '';
  }

  getSeasonLabel(): string {
    if (this.season > 0) {
      return `第 ${this.season} 季`;
    }
    if (this.kind === 'anime') {
      return '番剧连载';
    }
    return '剧集合集';
  }

  getSpecBadges(): string[] {
    const badges: string[] = [];
    if (this.resolution.length > 0) {
      badges.push(this.resolution);
    }
    if (this.hdrTag.length > 0) {
      badges.push(this.hdrTag);
    }
    if (this.audioTag.length > 0) {
      badges.push(this.audioTag);
    } else if (this.codecTag.length > 0) {
      badges.push(this.codecTag);
    }
    if (this.subtitleTag.length > 0 && badges.length < 4) {
      badges.push(this.subtitleTag);
    }
    return badges;
  }

  getTmdbCacheKey(): string {
    if (this.kind === 'other' || this.cleanTitle.trim().length < 2) {
      return '';
    }
    const mediaType: string = this.kind === 'movie' ? 'movie' : 'tv';
    const normTitle: string = this.cleanTitle.toLowerCase().replace(/\s+/g, ' ').trim();
    const yearSuffix: string = this.kind === 'movie' && this.year > 0 ? `_${this.year}` : '';
    return `${mediaType}:${normTitle}${yearSuffix}`;
  }
}

export class TmdbMetadata {
  cacheKey: string = '';
  source: string = 'tmdb'; // 'tmdb' | 'bangumi' | 'douban' | 'tvmaze' | 'itunes'
  tmdbId: number = 0;
  mediaType: string = 'movie';
  title: string = '';
  originalTitle: string = '';
  posterPath: string = '';
  directPosterUrl: string = '';
  localPosterPath: string = '';
  voteAverage: number = 0;
  releaseYear: string = '';
  overview: string = '';
  fetchedAt: number = 0;
  notFound: boolean = false;

  getSourceBadge(): string {
    if (this.source === 'douban') {
      return '豆瓣';
    }
    if (this.source === 'bangumi') {
      return 'BGM';
    }
    if (this.source === 'tvmaze') {
      return 'TVMaze';
    }
    if (this.source === 'itunes') {
      return 'iTunes';
    }
    return 'TMDB';
  }

  toJson(): Record<string, Object> {
    const obj: Record<string, Object> = {};
    obj['cacheKey'] = this.cacheKey;
    obj['source'] = this.source;
    obj['tmdbId'] = this.tmdbId;
    obj['mediaType'] = this.mediaType;
    obj['title'] = this.title;
    obj['originalTitle'] = this.originalTitle;
    obj['posterPath'] = this.posterPath;
    obj['directPosterUrl'] = this.directPosterUrl;
    obj['localPosterPath'] = this.localPosterPath;
    obj['voteAverage'] = this.voteAverage;
    obj['releaseYear'] = this.releaseYear;
    obj['overview'] = this.overview;
    obj['fetchedAt'] = this.fetchedAt;
    obj['notFound'] = this.notFound;
    return obj;
  }

  static fromJson(json: Record<string, Object>): TmdbMetadata {
    const m: TmdbMetadata = new TmdbMetadata();
    m.cacheKey = typeof json['cacheKey'] === 'string' ? json['cacheKey'] as string : '';
    m.source = typeof json['source'] === 'string' ? json['source'] as string : 'tmdb';
    m.tmdbId = typeof json['tmdbId'] === 'number' ? json['tmdbId'] as number : 0;
    m.mediaType = typeof json['mediaType'] === 'string' ? json['mediaType'] as string : 'movie';
    m.title = typeof json['title'] === 'string' ? json['title'] as string : '';
    m.originalTitle = typeof json['originalTitle'] === 'string' ? json['originalTitle'] as string : '';
    m.posterPath = typeof json['posterPath'] === 'string' ? json['posterPath'] as string : '';
    m.directPosterUrl = typeof json['directPosterUrl'] === 'string' ? json['directPosterUrl'] as string : '';
    m.localPosterPath = typeof json['localPosterPath'] === 'string' ? json['localPosterPath'] as string : '';
    m.voteAverage = typeof json['voteAverage'] === 'number' ? json['voteAverage'] as number : 0;
    m.releaseYear = typeof json['releaseYear'] === 'string' ? json['releaseYear'] as string : '';
    m.overview = typeof json['overview'] === 'string' ? json['overview'] as string : '';
    m.fetchedAt = typeof json['fetchedAt'] === 'number' ? json['fetchedAt'] as number : 0;
    m.notFound = typeof json['notFound'] === 'boolean' ? json['notFound'] as boolean : false;
    return m;
  }
}

export class TmdbConfig {
  apiKey: string = '';
  apiBaseUrl: string = 'https://api.themoviedb.org/3';
  imageBaseUrl: string = 'https://image.tmdb.org/t/p/w342';
  enableBangumi: boolean = true;
  enableDouban: boolean = true;
  enableFreeFallback: boolean = true;

  isConfigured(): boolean {
    return this.apiKey.trim().length >= 16;
  }

  hasAnySourceEnabled(): boolean {
    return this.isConfigured() || this.enableBangumi || this.enableDouban || this.enableFreeFallback;
  }

  getNormalizedApiBase(): string {
    const trimmed: string = this.apiBaseUrl.trim().replace(/\/+$/, '');
    return trimmed.length > 0 ? trimmed : 'https://api.themoviedb.org/3';
  }

  getNormalizedImageBase(): string {
    const trimmed: string = this.imageBaseUrl.trim().replace(/\/+$/, '');
    return trimmed.length > 0 ? trimmed : 'https://image.tmdb.org/t/p/w342';
  }

  buildPosterUrl(posterPath: string): string {
    if (posterPath.trim().length === 0) {
      return '';
    }
    const base: string = this.getNormalizedImageBase();
    const cleanPath: string = posterPath.startsWith('/') ? posterPath : `/${posterPath}`;
    return `${base}${cleanPath}`;
  }
}

export class MediaDisplayUnit {
  unitKey: string = '';
  isSeriesGroup: boolean = false;
  primaryMeta: ParsedMediaMeta = new ParsedMediaMeta();
  torrents: TorrentInfo[] = [];
  totalSize: number = 0;
  completedCount: number = 0;
  avgProgress: number = 0;
  totalDlSpeed: number = 0;
  totalUpSpeed: number = 0;
  hasActive: boolean = false;
  allPaused: boolean = false;

  getHashes(): string[] {
    const hashes: string[] = [];
    for (let i: number = 0; i < this.torrents.length; i++) {
      hashes.push(this.torrents[i].hash);
    }
    return hashes;
  }
}
