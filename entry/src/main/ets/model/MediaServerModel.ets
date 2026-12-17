export type MediaServerType = 'emby' | 'jellyfin' | 'plex';

export class MediaServerConfig {
  serverType: MediaServerType = 'emby';
  serverUrl: string = '';
  apiKey: string = '';
  autoRefreshOnComplete: boolean = true;
  nasRootPath: string = '';
  playBaseUrl: string = '';

  isServerConfigured(): boolean {
    return this.serverUrl.trim().length > 0 && this.apiKey.trim().length > 0;
  }

  hasPlayMapping(): boolean {
    return this.playBaseUrl.trim().length > 0;
  }

  getNormalizedServerUrl(): string {
    return this.serverUrl.trim().replace(/\/+$/, '');
  }

  getServerTypeLabel(): string {
    if (this.serverType === 'jellyfin') {
      return 'Jellyfin';
    }
    if (this.serverType === 'plex') {
      return 'Plex';
    }
    return 'Emby';
  }

  toJson(): Record<string, Object> {
    const obj: Record<string, Object> = {};
    obj['serverType'] = this.serverType;
    obj['serverUrl'] = this.serverUrl.trim();
    obj['apiKey'] = this.apiKey.trim();
    obj['autoRefreshOnComplete'] = this.autoRefreshOnComplete;
    obj['nasRootPath'] = this.nasRootPath.trim();
    obj['playBaseUrl'] = this.playBaseUrl.trim();
    return obj;
  }

  static fromJson(json: Record<string, Object>): MediaServerConfig {
    const cfg: MediaServerConfig = new MediaServerConfig();
    const rawType: string = typeof json['serverType'] === 'string' ? json['serverType'] as string : 'emby';
    if (rawType === 'jellyfin' || rawType === 'plex' || rawType === 'emby') {
      cfg.serverType = rawType;
    }
    if (typeof json['serverUrl'] === 'string') {
      cfg.serverUrl = json['serverUrl'] as string;
    }
    if (typeof json['apiKey'] === 'string') {
      cfg.apiKey = json['apiKey'] as string;
    }
    if (typeof json['autoRefreshOnComplete'] === 'boolean') {
      cfg.autoRefreshOnComplete = json['autoRefreshOnComplete'] as boolean;
    }
    if (typeof json['nasRootPath'] === 'string') {
      cfg.nasRootPath = json['nasRootPath'] as string;
    }
    if (typeof json['playBaseUrl'] === 'string') {
      cfg.playBaseUrl = json['playBaseUrl'] as string;
    }
    return cfg;
  }
}

export class MediaPathMapper {
  static mapToPlayUrl(savePath: string, torrentName: string, nasRootPath: string, playBaseUrl: string): string {
    const base: string = playBaseUrl.trim().replace(/\/+$/, '');
    if (base.length === 0) {
      return '';
    }
    const normSave: string = savePath.replace(/\\/g, '/').replace(/\/+$/, '');
    const normRoot: string = nasRootPath.trim().replace(/\\/g, '/').replace(/\/+$/, '');
    let relPath: string = '';

    if (normRoot.length > 0 && normSave.toLowerCase().startsWith(normRoot.toLowerCase())) {
      relPath = normSave.substring(normRoot.length).replace(/^\/+/, '');
    }

    const segments: string[] = [];
    if (relPath.length > 0) {
      const parts: string[] = relPath.split('/');
      for (let i: number = 0; i < parts.length; i++) {
        if (parts[i].trim().length > 0) {
          segments.push(encodeURIComponent(parts[i].trim()));
        }
      }
    }
    if (torrentName.trim().length > 0) {
      segments.push(encodeURIComponent(torrentName.trim()));
    }
    return segments.length > 0 ? `${base}/${segments.join('/')}` : base;
  }
}
