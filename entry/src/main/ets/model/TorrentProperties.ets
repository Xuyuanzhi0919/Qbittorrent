export class TorrentProperties {
  save_path: string = '';
  creation_date: number = 0;
  piece_size: number = 0;
  comment: string = '';
  total_wasted: number = 0;
  total_uploaded: number = 0;
  total_uploaded_session: number = 0;
  total_downloaded: number = 0;
  total_downloaded_session: number = 0;
  up_limit: number = 0;
  dl_limit: number = 0;
  time_elapsed: number = 0;
  seeding_time: number = 0;
  nb_connections: number = 0;
  nb_connections_limit: number = 0;
  share_ratio: number = 0;
  addition_date: number = 0;
  completion_date: number = 0;
  created_by: string = '';
  dl_speed_avg: number = 0;
  dl_speed: number = 0;
  eta: number = 0;
  last_seen: number = 0;
  peers: number = 0;
  peers_total: number = 0;
  pieces_have: number = 0;
  pieces_num: number = 0;
  reannounce: number = 0;
  seeds: number = 0;
  seeds_total: number = 0;
  total_size: number = 0;
  up_speed_avg: number = 0;
  up_speed: number = 0;
  isPrivate: boolean = false;

  private static readString(value: Object | undefined): string {
    return typeof value === 'string' ? value as string : '';
  }

  private static readNumber(value: Object | undefined): number {
    if (typeof value !== 'number') {
      return 0;
    }
    const num: number = value as number;
    return Number.isFinite(num) ? num : 0;
  }

  private static readBoolean(value: Object | undefined): boolean {
    return typeof value === 'boolean' ? value as boolean : false;
  }

  static fromJson(json: Record<string, Object>): TorrentProperties {
    const p: TorrentProperties = new TorrentProperties();
    p.save_path = TorrentProperties.readString(json['save_path']);
    p.creation_date = TorrentProperties.readNumber(json['creation_date']);
    p.piece_size = TorrentProperties.readNumber(json['piece_size']);
    p.comment = TorrentProperties.readString(json['comment']);
    p.total_wasted = TorrentProperties.readNumber(json['total_wasted']);
    p.total_uploaded = TorrentProperties.readNumber(json['total_uploaded']);
    p.total_uploaded_session = TorrentProperties.readNumber(json['total_uploaded_session']);
    p.total_downloaded = TorrentProperties.readNumber(json['total_downloaded']);
    p.total_downloaded_session = TorrentProperties.readNumber(json['total_downloaded_session']);
    p.up_limit = TorrentProperties.readNumber(json['up_limit']);
    p.dl_limit = TorrentProperties.readNumber(json['dl_limit']);
    p.time_elapsed = TorrentProperties.readNumber(json['time_elapsed']);
    p.seeding_time = TorrentProperties.readNumber(json['seeding_time']);
    p.nb_connections = TorrentProperties.readNumber(json['nb_connections']);
    p.nb_connections_limit = TorrentProperties.readNumber(json['nb_connections_limit']);
    p.share_ratio = TorrentProperties.readNumber(json['share_ratio']);
    p.addition_date = TorrentProperties.readNumber(json['addition_date']);
    p.completion_date = TorrentProperties.readNumber(json['completion_date']);
    p.created_by = TorrentProperties.readString(json['created_by']);
    p.dl_speed_avg = TorrentProperties.readNumber(json['dl_speed_avg']);
    p.dl_speed = TorrentProperties.readNumber(json['dl_speed']);
    p.eta = TorrentProperties.readNumber(json['eta']);
    p.last_seen = TorrentProperties.readNumber(json['last_seen']);
    p.peers = TorrentProperties.readNumber(json['peers']);
    p.peers_total = TorrentProperties.readNumber(json['peers_total']);
    p.pieces_have = TorrentProperties.readNumber(json['pieces_have']);
    p.pieces_num = TorrentProperties.readNumber(json['pieces_num']);
    p.reannounce = TorrentProperties.readNumber(json['reannounce']);
    p.seeds = TorrentProperties.readNumber(json['seeds']);
    p.seeds_total = TorrentProperties.readNumber(json['seeds_total']);
    p.total_size = TorrentProperties.readNumber(json['total_size']);
    p.up_speed_avg = TorrentProperties.readNumber(json['up_speed_avg']);
    p.up_speed = TorrentProperties.readNumber(json['up_speed']);
    p.isPrivate = TorrentProperties.readBoolean(json['isPrivate']);
    return p;
  }
}
