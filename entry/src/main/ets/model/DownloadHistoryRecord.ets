export class DownloadHistoryRecord {
  key: string = '';
  title: string = '';
  source: string = 'rss'; // 'rss' | 'search' | 'manual'
  hash: string = '';
  url: string = '';
  timestamp: number = 0;

  constructor(
    key: string = '',
    title: string = '',
    source: string = 'rss',
    hash: string = '',
    url: string = '',
    timestamp: number = 0
  ) {
    this.key = key;
    this.title = title;
    this.source = source;
    this.hash = hash;
    this.url = url;
    this.timestamp = timestamp > 0 ? timestamp : Date.now();
  }

  static fromJson(json: Record<string, Object>): DownloadHistoryRecord {
    const r: DownloadHistoryRecord = new DownloadHistoryRecord();
    r.key = typeof json['key'] === 'string' ? json['key'] as string : '';
    r.title = typeof json['title'] === 'string' ? json['title'] as string : '';
    r.source = typeof json['source'] === 'string' ? json['source'] as string : 'rss';
    r.hash = typeof json['hash'] === 'string' ? json['hash'] as string : '';
    r.url = typeof json['url'] === 'string' ? json['url'] as string : '';
    r.timestamp = typeof json['timestamp'] === 'number' && Number.isFinite(json['timestamp'] as number)
      ? json['timestamp'] as number : 0;
    return r;
  }

  toJson(): Record<string, Object> {
    return {
      'key': this.key,
      'title': this.title,
      'source': this.source,
      'hash': this.hash,
      'url': this.url,
      'timestamp': this.timestamp
    };
  }

  getSourceLabel(): string {
    if (this.source === 'search') {
      return '种子搜索';
    }
    if (this.source === 'manual') {
      return '手动添加';
    }
    return 'RSS 订阅';
  }

  getFormattedTime(): string {
    if (this.timestamp <= 0) {
      return '历史记录';
    }
    const d: Date = new Date(this.timestamp);
    const mm: string = (d.getMonth() + 1) < 10 ? `0${d.getMonth() + 1}` : `${d.getMonth() + 1}`;
    const dd: string = d.getDate() < 10 ? `0${d.getDate()}` : `${d.getDate()}`;
    const hh: string = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
    const mi: string = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
    return `${mm}-${dd} ${hh}:${mi}`;
  }
}
