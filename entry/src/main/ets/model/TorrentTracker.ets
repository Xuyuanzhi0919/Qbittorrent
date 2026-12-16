export class TorrentTracker {
  url: string = '';
  status: number = 0;
  tier: number = 0;
  num_peers: number = 0;
  num_seeds: number = 0;
  num_leeches: number = 0;
  num_downloaded: number = 0;
  msg: string = '';

  getStatusLabel(): string {
    if (this.status === 0) {
      return '禁用';
    }
    if (this.status === 1) {
      return '未联系';
    }
    if (this.status === 2) {
      return '工作中';
    }
    if (this.status === 3) {
      return '更新中';
    }
    if (this.status === 4) {
      return '未工作';
    }
    return '未知';
  }

  static fromJson(json: Record<string, Object>): TorrentTracker {
    const t: TorrentTracker = new TorrentTracker();
    t.url = typeof json['url'] === 'string' ? json['url'] as string : '';
    t.status = typeof json['status'] === 'number' && Number.isFinite(json['status'] as number) ? json['status'] as number : 0;
    t.tier = typeof json['tier'] === 'number' && Number.isFinite(json['tier'] as number) ? json['tier'] as number : 0;
    t.num_peers = typeof json['num_peers'] === 'number' && Number.isFinite(json['num_peers'] as number) ? json['num_peers'] as number : 0;
    t.num_seeds = typeof json['num_seeds'] === 'number' && Number.isFinite(json['num_seeds'] as number) ? json['num_seeds'] as number : 0;
    t.num_leeches = typeof json['num_leeches'] === 'number' && Number.isFinite(json['num_leeches'] as number) ? json['num_leeches'] as number : 0;
    t.num_downloaded = typeof json['num_downloaded'] === 'number' && Number.isFinite(json['num_downloaded'] as number) ? json['num_downloaded'] as number : 0;
    t.msg = typeof json['msg'] === 'string' ? json['msg'] as string : '';
    return t;
  }
}
