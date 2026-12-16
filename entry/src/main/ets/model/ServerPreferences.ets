export class ServerPreferences {
  // RSS automation preferences
  rss_processing_enabled: boolean = false;
  rss_auto_downloading_enabled: boolean = false;
  rss_refresh_interval: number = 30;
  rss_max_articles_per_feed: number = 50;

  // Alternative speed limits scheduler
  scheduler_enabled: boolean = false;
  alt_dl_limit: number = 0;
  alt_up_limit: number = 0;
  schedule_from_hour: number = 8;
  schedule_from_min: number = 0;
  schedule_to_hour: number = 20;
  schedule_to_min: number = 0;
  scheduler_days: number = 0; // 0=每天, 1=工作日, 2=周末, 3..9=周一..周日

  // Core server storage & queue limits (foundation for future settings)
  save_path: string = '';
  max_active_downloads: number = 3;
  max_active_uploads: number = 3;
  max_active_torrents: number = 5;
  max_ratio: number = -1;
  max_seeding_time: number = -1;

  static fromJson(json: Record<string, Object>): ServerPreferences {
    const p: ServerPreferences = new ServerPreferences();
    p.rss_processing_enabled = ServerPreferences.readBoolean(json['rss_processing_enabled'], false);
    p.rss_auto_downloading_enabled = ServerPreferences.readBoolean(json['rss_auto_downloading_enabled'], false);
    p.rss_refresh_interval = ServerPreferences.readPositiveInt(json['rss_refresh_interval'], 30);
    p.rss_max_articles_per_feed = ServerPreferences.readPositiveInt(json['rss_max_articles_per_feed'], 50);

    p.scheduler_enabled = ServerPreferences.readBoolean(json['scheduler_enabled'], false);
    p.alt_dl_limit = ServerPreferences.readNonNegativeNumber(json['alt_dl_limit'], 0);
    p.alt_up_limit = ServerPreferences.readNonNegativeNumber(json['alt_up_limit'], 0);
    p.schedule_from_hour = ServerPreferences.clampInt(json['schedule_from_hour'], 0, 23, 8);
    p.schedule_from_min = ServerPreferences.clampInt(json['schedule_from_min'], 0, 59, 0);
    p.schedule_to_hour = ServerPreferences.clampInt(json['schedule_to_hour'], 0, 23, 20);
    p.schedule_to_min = ServerPreferences.clampInt(json['schedule_to_min'], 0, 59, 0);
    p.scheduler_days = ServerPreferences.clampInt(json['scheduler_days'], 0, 9, 0);

    p.save_path = typeof json['save_path'] === 'string' ? json['save_path'] as string : '';
    p.max_active_downloads = ServerPreferences.readInt(json['max_active_downloads'], 3);
    p.max_active_uploads = ServerPreferences.readInt(json['max_active_uploads'], 3);
    p.max_active_torrents = ServerPreferences.readInt(json['max_active_torrents'], 5);
    p.max_ratio = ServerPreferences.readNumber(json['max_ratio'], -1);
    p.max_seeding_time = ServerPreferences.readInt(json['max_seeding_time'], -1);
    return p;
  }

  static formatSchedulerDays(days: number): string {
    if (days === 0) {
      return '每天';
    }
    if (days === 1) {
      return '工作日';
    }
    if (days === 2) {
      return '周末';
    }
    const labels: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    const idx: number = days - 3;
    if (idx >= 0 && idx < labels.length) {
      return labels[idx];
    }
    return '每天';
  }

  private static pad2(val: number): string {
    return val < 10 ? `0${val}` : `${val}`;
  }

  getScheduleSummary(): string {
    if (!this.scheduler_enabled) {
      return '未启用定时限速';
    }
    const dayText: string = ServerPreferences.formatSchedulerDays(this.scheduler_days);
    const fromText: string = `${ServerPreferences.pad2(this.schedule_from_hour)}:${ServerPreferences.pad2(this.schedule_from_min)}`;
    const toText: string = `${ServerPreferences.pad2(this.schedule_to_hour)}:${ServerPreferences.pad2(this.schedule_to_min)}`;
    return `${dayText} ${fromText}-${toText}`;
  }

  private static readBoolean(value: Object | undefined, fallback: boolean): boolean {
    return typeof value === 'boolean' ? value as boolean : fallback;
  }

  private static readNumber(value: Object | undefined, fallback: number): number {
    if (typeof value !== 'number') {
      return fallback;
    }
    const n: number = value as number;
    return Number.isFinite(n) ? n : fallback;
  }

  private static readNonNegativeNumber(value: Object | undefined, fallback: number): number {
    const n: number = ServerPreferences.readNumber(value, fallback);
    return n >= 0 ? n : fallback;
  }

  private static readInt(value: Object | undefined, fallback: number): number {
    const n: number = ServerPreferences.readNumber(value, fallback);
    return Math.floor(n);
  }

  private static readPositiveInt(value: Object | undefined, fallback: number): number {
    const n: number = ServerPreferences.readInt(value, fallback);
    return n > 0 ? n : fallback;
  }

  private static clampInt(value: Object | undefined, min: number, max: number, fallback: number): number {
    const n: number = ServerPreferences.readInt(value, fallback);
    if (n < min) {
      return min;
    }
    if (n > max) {
      return max;
    }
    return n;
  }
}
