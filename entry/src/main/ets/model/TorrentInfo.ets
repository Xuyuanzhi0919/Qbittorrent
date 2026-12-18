export class TorrentInfo {
  hash: string = '';
  name: string = '';
  size: number = 0;
  progress: number = 0;
  dlspeed: number = 0;
  upspeed: number = 0;
  state: string = '';
  num_seeds: number = 0;
  num_leechs: number = 0;
  ratio: number = 0;
  eta: number = 0;
  added_on: number = 0;
  completion_on: number = 0;
  save_path: string = '';
  tags: string = '';
  category: string = '';
  uploaded: number = 0;
  downloaded: number = 0;
  amount_left: number = 0;
  dl_limit: number = 0;
  ul_limit: number = 0;
  seq_dl: boolean = false;
  f_l_piece_prio: boolean = false;
  force_start: boolean = false;
  super_seeding: boolean = false;
  max_ratio: number = -1;
  max_seeding_time: number = -1;
  ratio_limit: number = -2;
  seeding_time_limit: number = -2;
  tracker: string = '';
  seeding_time: number = 0;
  last_activity: number = 0;

  getShareLimitSummary(): string {
    const r: number = this.ratio_limit !== -2 ? this.ratio_limit : this.max_ratio;
    const t: number = this.seeding_time_limit !== -2 ? this.seeding_time_limit : this.max_seeding_time;
    const parts: string[] = [];
    if (this.ratio_limit === -2 && this.seeding_time_limit === -2 && this.max_ratio < 0 && this.max_seeding_time < 0) {
      return '跟随全局';
    }
    if (r >= 0) {
      parts.push(`分享率 ${r.toFixed(2)}`);
    } else if (r === -1) {
      parts.push('分享率不限');
    }
    if (t >= 0) {
      parts.push(t >= 60 && t % 60 === 0 ? `做种 ${Math.floor(t / 60)}h` : `做种 ${t}m`);
    } else if (t === -1) {
      parts.push('时长不限');
    }
    return parts.length > 0 ? parts.join(' · ') : '跟随全局';
  }

  isDownloading(): boolean {
    return this.state === 'downloading' || this.state === 'stalledDL' || this.state === 'metaDL' || this.state === 'forcedDL';
  }

  isCompleted(): boolean {
    return this.state === 'uploading' || this.state === 'stalledUP' || this.state === 'forcedUP' ||
      this.state === 'pausedUP' || this.state === 'stoppedUP';
  }

  isPaused(): boolean {
    return this.state === 'pausedDL' || this.state === 'pausedUP' ||
      this.state === 'stoppedDL' || this.state === 'stoppedUP';
  }

  isActive(): boolean {
    return this.dlspeed > 0 || this.upspeed > 0;
  }

  isError(): boolean {
    return this.state === 'error' || this.state === 'missingFiles';
  }

  getStateLabel(): string {
    const stateMap: Record<string, string> = {
      'downloading': '下载中',
      'stalledDL': '等待下载',
      'metaDL': '获取元数据',
      'forcedDL': '强制下载',
      'uploading': '做种中',
      'stalledUP': '等待做种',
      'forcedUP': '强制做种',
      'pausedDL': '已暂停',
      'pausedUP': '暂停做种',
      'stoppedDL': '已暂停',
      'stoppedUP': '暂停做种',
      'queuedDL': '排队下载',
      'queuedUP': '排队做种',
      'checkingDL': '校验中',
      'checkingUP': '校验做种',
      'checkingResumeData': '校验数据',
      'allocating': '分配空间',
      'moving': '移动中',
      'error': '错误',
      'missingFiles': '文件缺失',
      'unknown': '未知'
    };
    return stateMap[this.state] || this.state;
  }

  static fromJson(json: Record<string, Object>): TorrentInfo {
    const t: TorrentInfo = new TorrentInfo();
    t.applyJson(json);
    return t;
  }

  applyJson(json: Record<string, Object>): void {
    if (TorrentInfo.hasField(json, 'hash')) {
      this.hash = TorrentInfo.readString(json['hash']);
    }
    if (TorrentInfo.hasField(json, 'name')) {
      this.name = TorrentInfo.readString(json['name']);
    }
    if (TorrentInfo.hasField(json, 'size')) {
      this.size = TorrentInfo.readNumber(json['size']);
    }
    if (TorrentInfo.hasField(json, 'progress')) {
      this.progress = TorrentInfo.readNumber(json['progress']);
    }
    if (TorrentInfo.hasField(json, 'dlspeed')) {
      this.dlspeed = TorrentInfo.readNumber(json['dlspeed']);
    }
    if (TorrentInfo.hasField(json, 'upspeed')) {
      this.upspeed = TorrentInfo.readNumber(json['upspeed']);
    }
    if (TorrentInfo.hasField(json, 'state')) {
      this.state = TorrentInfo.readString(json['state']);
    }
    if (TorrentInfo.hasField(json, 'num_seeds')) {
      this.num_seeds = TorrentInfo.readNumber(json['num_seeds']);
    }
    if (TorrentInfo.hasField(json, 'num_leechs')) {
      this.num_leechs = TorrentInfo.readNumber(json['num_leechs']);
    }
    if (TorrentInfo.hasField(json, 'ratio')) {
      this.ratio = TorrentInfo.readNumber(json['ratio']);
    }
    if (TorrentInfo.hasField(json, 'eta')) {
      this.eta = TorrentInfo.readNumber(json['eta']);
    }
    if (TorrentInfo.hasField(json, 'added_on')) {
      this.added_on = TorrentInfo.readNumber(json['added_on']);
    }
    if (TorrentInfo.hasField(json, 'completion_on')) {
      this.completion_on = TorrentInfo.readNumber(json['completion_on']);
    }
    if (TorrentInfo.hasField(json, 'save_path')) {
      this.save_path = TorrentInfo.readString(json['save_path']);
    }
    if (TorrentInfo.hasField(json, 'tags')) {
      this.tags = TorrentInfo.readString(json['tags']);
    }
    if (TorrentInfo.hasField(json, 'category')) {
      this.category = TorrentInfo.readString(json['category']);
    }
    if (TorrentInfo.hasField(json, 'uploaded')) {
      this.uploaded = TorrentInfo.readNumber(json['uploaded']);
    }
    if (TorrentInfo.hasField(json, 'downloaded')) {
      this.downloaded = TorrentInfo.readNumber(json['downloaded']);
    }
    if (TorrentInfo.hasField(json, 'amount_left')) {
      this.amount_left = TorrentInfo.readNumber(json['amount_left']);
    }
    if (TorrentInfo.hasField(json, 'dl_limit')) {
      this.dl_limit = TorrentInfo.readNumberAllowNegative(json['dl_limit']);
    }
    if (TorrentInfo.hasField(json, 'ul_limit')) {
      this.ul_limit = TorrentInfo.readNumberAllowNegative(json['ul_limit']);
    }
    if (TorrentInfo.hasField(json, 'seq_dl')) {
      this.seq_dl = typeof json['seq_dl'] === 'boolean' ? json['seq_dl'] as boolean : false;
    }
    if (TorrentInfo.hasField(json, 'f_l_piece_prio')) {
      this.f_l_piece_prio = typeof json['f_l_piece_prio'] === 'boolean' ? json['f_l_piece_prio'] as boolean : false;
    }
    if (TorrentInfo.hasField(json, 'force_start')) {
      this.force_start = typeof json['force_start'] === 'boolean' ? json['force_start'] as boolean : false;
    }
    if (TorrentInfo.hasField(json, 'super_seeding')) {
      this.super_seeding = typeof json['super_seeding'] === 'boolean' ? json['super_seeding'] as boolean : false;
    }
    if (TorrentInfo.hasField(json, 'max_ratio')) {
      this.max_ratio = TorrentInfo.readNumberAllowNegative(json['max_ratio']);
    }
    if (TorrentInfo.hasField(json, 'max_seeding_time')) {
      this.max_seeding_time = TorrentInfo.readNumberAllowNegative(json['max_seeding_time']);
    }
    if (TorrentInfo.hasField(json, 'ratio_limit')) {
      this.ratio_limit = TorrentInfo.readNumberAllowNegative(json['ratio_limit']);
    }
    if (TorrentInfo.hasField(json, 'seeding_time_limit')) {
      this.seeding_time_limit = TorrentInfo.readNumberAllowNegative(json['seeding_time_limit']);
    }
    if (TorrentInfo.hasField(json, 'tracker')) {
      this.tracker = TorrentInfo.readString(json['tracker']);
    }
    if (TorrentInfo.hasField(json, 'seeding_time')) {
      this.seeding_time = TorrentInfo.readNumber(json['seeding_time']);
    }
    if (TorrentInfo.hasField(json, 'last_activity')) {
      this.last_activity = TorrentInfo.readNumber(json['last_activity']);
    }
  }

  static copyFrom(source: TorrentInfo): TorrentInfo {
    const t: TorrentInfo = new TorrentInfo();
    t.hash = source.hash;
    t.name = source.name;
    t.size = source.size;
    t.progress = source.progress;
    t.dlspeed = source.dlspeed;
    t.upspeed = source.upspeed;
    t.state = source.state;
    t.num_seeds = source.num_seeds;
    t.num_leechs = source.num_leechs;
    t.ratio = source.ratio;
    t.eta = source.eta;
    t.added_on = source.added_on;
    t.completion_on = source.completion_on;
    t.save_path = source.save_path;
    t.tags = source.tags;
    t.category = source.category;
    t.uploaded = source.uploaded;
    t.downloaded = source.downloaded;
    t.amount_left = source.amount_left;
    t.dl_limit = source.dl_limit;
    t.ul_limit = source.ul_limit;
    t.seq_dl = source.seq_dl;
    t.f_l_piece_prio = source.f_l_piece_prio;
    t.force_start = source.force_start;
    t.super_seeding = source.super_seeding;
    t.max_ratio = source.max_ratio;
    t.max_seeding_time = source.max_seeding_time;
    t.ratio_limit = source.ratio_limit;
    t.seeding_time_limit = source.seeding_time_limit;
    t.tracker = source.tracker;
    t.seeding_time = source.seeding_time;
    t.last_activity = source.last_activity;
    return t;
  }

  private static readNumber(value: Object): number {
    if (typeof value !== 'number') {
      return 0;
    }
    const numberValue: number = value as number;
    if (numberValue !== numberValue || numberValue < 0) {
      return 0;
    }
    return numberValue;
  }

  private static readNumberAllowNegative(value: Object): number {
    if (typeof value !== 'number') {
      return 0;
    }
    const numberValue: number = value as number;
    if (numberValue !== numberValue) {
      return 0;
    }
    return numberValue;
  }

  private static readString(value: Object): string {
    if (typeof value !== 'string') {
      return '';
    }
    return value as string;
  }

  private static hasField(json: Record<string, Object>, key: string): boolean {
    return json[key] !== undefined;
  }
}
