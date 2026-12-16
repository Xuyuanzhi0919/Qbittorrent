export class TorrentFile {
  index: number = 0;
  name: string = '';
  size: number = 0;
  progress: number = 0;
  priority: number = 0;
  is_seed: boolean = false;

  static fromJson(json: Record<string, Object>): TorrentFile {
    const f: TorrentFile = new TorrentFile();
    f.index = typeof json['index'] === 'number' ? json['index'] as number : -1;
    f.name = typeof json['name'] === 'string' ? json['name'] as string : '';
    f.size = typeof json['size'] === 'number' && Number.isFinite(json['size'] as number) ? json['size'] as number : 0;
    f.progress = typeof json['progress'] === 'number' && Number.isFinite(json['progress'] as number) ? json['progress'] as number : 0;
    f.priority = typeof json['priority'] === 'number' && Number.isFinite(json['priority'] as number) ? json['priority'] as number : 0;
    f.is_seed = typeof json['is_seed'] === 'boolean' ? json['is_seed'] as boolean : false;
    return f;
  }
}
