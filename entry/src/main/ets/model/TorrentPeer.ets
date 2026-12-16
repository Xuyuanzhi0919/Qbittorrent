export class TorrentPeer {
  id: string = '';
  ip: string = '';
  port: number = 0;
  client: string = '';
  progress: number = 0;
  dl_speed: number = 0;
  up_speed: number = 0;
  flags: string = '';
  country: string = '';
  country_code: string = '';

  private static toNumber(value: Object | undefined): number {
    if (typeof value === 'number') {
      return Number.isFinite(value) ? value : 0;
    }
    if (typeof value === 'string') {
      const parsed: number = Number(value);
      return Number.isFinite(parsed) ? parsed : 0;
    }
    return 0;
  }

  private static toString(value: Object | undefined): string {
    return typeof value === 'string' ? value as string : '';
  }

  static fromJson(json: Record<string, Object>, id: string = ''): TorrentPeer {
    const p: TorrentPeer = new TorrentPeer();
    p.id = id;
    p.applyJson(json, id);
    return p;
  }

  applyJson(json: Record<string, Object>, id?: string): void {
    if (id !== undefined && id.length > 0) {
      this.id = id;
    }
    if (json['ip'] !== undefined) {
      this.ip = TorrentPeer.toString(json['ip']);
    }
    if (json['port'] !== undefined) {
      this.port = TorrentPeer.toNumber(json['port']);
    }
    if (json['client'] !== undefined) {
      this.client = TorrentPeer.toString(json['client']);
    }
    if (json['progress'] !== undefined) {
      this.progress = TorrentPeer.toNumber(json['progress']);
    }
    if (json['dl_speed'] !== undefined) {
      this.dl_speed = TorrentPeer.toNumber(json['dl_speed']);
    }
    if (json['up_speed'] !== undefined) {
      this.up_speed = TorrentPeer.toNumber(json['up_speed']);
    }
    if (json['flags'] !== undefined) {
      this.flags = TorrentPeer.toString(json['flags']);
    }
    if (json['country'] !== undefined) {
      this.country = TorrentPeer.toString(json['country']);
    }
    if (json['country_code'] !== undefined) {
      this.country_code = TorrentPeer.toString(json['country_code']);
    }
  }

  static copyFrom(source: TorrentPeer): TorrentPeer {
    const p: TorrentPeer = new TorrentPeer();
    p.id = source.id;
    p.ip = source.ip;
    p.port = source.port;
    p.client = source.client;
    p.progress = source.progress;
    p.dl_speed = source.dl_speed;
    p.up_speed = source.up_speed;
    p.flags = source.flags;
    p.country = source.country;
    p.country_code = source.country_code;
    return p;
  }
}
