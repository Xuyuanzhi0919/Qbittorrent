export class DownloadTemplate {
  id: string = '';
  name: string = '';
  savePath: string = '';
  category: string = '';
  tags: string = '';
  dlLimitKbs: number = 0;
  upLimitKbs: number = 0;
  ratioLimit: number = -2;
  seedingTimeLimit: number = -2;
  startPaused: boolean = false;

  constructor(name: string = '') {
    this.id = `tpl_${Date.now()}_${Math.floor(Math.random() * 10000)}`;
    this.name = name;
  }

  getSummary(): string {
    const parts: string[] = [];
    if (this.category.length > 0) {
      parts.push(`分类:${this.category}`);
    }
    if (this.tags.length > 0) {
      parts.push(`标签:${this.tags}`);
    }
    if (this.dlLimitKbs > 0) {
      parts.push(`↓${this.dlLimitKbs}KB/s`);
    }
    if (this.upLimitKbs > 0) {
      parts.push(`↑${this.upLimitKbs}KB/s`);
    }
    if (this.ratioLimit >= 0) {
      parts.push(`分享率${this.ratioLimit}`);
    }
    if (this.savePath.length > 0) {
      parts.push(this.savePath);
    }
    return parts.length > 0 ? parts.join(' · ') : '默认参数';
  }

  toJson(): Record<string, Object> {
    return {
      'id': this.id,
      'name': this.name,
      'savePath': this.savePath,
      'category': this.category,
      'tags': this.tags,
      'dlLimitKbs': this.dlLimitKbs,
      'upLimitKbs': this.upLimitKbs,
      'ratioLimit': this.ratioLimit,
      'seedingTimeLimit': this.seedingTimeLimit,
      'startPaused': this.startPaused
    };
  }

  static fromJson(json: Record<string, Object>): DownloadTemplate {
    const tpl: DownloadTemplate = new DownloadTemplate();
    if (typeof json['id'] === 'string' && (json['id'] as string).length > 0) {
      tpl.id = json['id'] as string;
    }
    if (typeof json['name'] === 'string') {
      tpl.name = json['name'] as string;
    }
    if (typeof json['savePath'] === 'string') {
      tpl.savePath = json['savePath'] as string;
    }
    if (typeof json['category'] === 'string') {
      tpl.category = json['category'] as string;
    }
    if (typeof json['tags'] === 'string') {
      tpl.tags = json['tags'] as string;
    }
    if (typeof json['dlLimitKbs'] === 'number') {
      tpl.dlLimitKbs = Math.max(0, json['dlLimitKbs'] as number);
    }
    if (typeof json['upLimitKbs'] === 'number') {
      tpl.upLimitKbs = Math.max(0, json['upLimitKbs'] as number);
    }
    if (typeof json['ratioLimit'] === 'number') {
      tpl.ratioLimit = json['ratioLimit'] as number;
    }
    if (typeof json['seedingTimeLimit'] === 'number') {
      tpl.seedingTimeLimit = json['seedingTimeLimit'] as number;
    }
    if (typeof json['startPaused'] === 'boolean') {
      tpl.startPaused = json['startPaused'] as boolean;
    }
    return tpl;
  }

  static deduplicateUrls(rawText: string): string[] {
    const lines: string[] = rawText.split(/\r?\n/);
    const seen: Record<string, boolean> = {};
    const result: string[] = [];
    for (const line of lines) {
      const cleaned: string = line.trim();
      if (cleaned.length === 0) {
        continue;
      }
      if (!seen[cleaned]) {
        seen[cleaned] = true;
        result.push(cleaned);
      }
    }
    return result;
  }
}
