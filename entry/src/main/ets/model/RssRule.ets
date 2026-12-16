export class RssRule {
  name: string = '';
  enabled: boolean = true;
  mustContain: string = '';
  mustNotContain: string = '';
  useRegex: boolean = false;
  episodeFilter: string = '';
  smartFilter: boolean = false;
  affectedFeeds: string[] = [];
  assignedCategory: string = '';
  savePath: string = '';
  addPaused: boolean = false;

  static fromJson(name: string, json: Record<string, Object>): RssRule {
    const rule: RssRule = new RssRule();
    rule.name = name;
    if (typeof json['enabled'] === 'boolean') {
      rule.enabled = json['enabled'] as boolean;
    }
    if (typeof json['mustContain'] === 'string') {
      rule.mustContain = json['mustContain'] as string;
    }
    if (typeof json['mustNotContain'] === 'string') {
      rule.mustNotContain = json['mustNotContain'] as string;
    }
    if (typeof json['useRegex'] === 'boolean') {
      rule.useRegex = json['useRegex'] as boolean;
    }
    if (typeof json['episodeFilter'] === 'string') {
      rule.episodeFilter = json['episodeFilter'] as string;
    }
    if (typeof json['smartFilter'] === 'boolean') {
      rule.smartFilter = json['smartFilter'] as boolean;
    }
    const feedsRaw: Object | undefined = json['affectedFeeds'];
    if (Array.isArray(feedsRaw)) {
      const list: string[] = [];
      for (const item of feedsRaw as Object[]) {
        if (typeof item === 'string' && (item as string).length > 0) {
          list.push(item as string);
        }
      }
      rule.affectedFeeds = list;
    }

    // qBittorrent 4.x uses top-level assignedCategory/savePath/addPaused;
    // qBittorrent 5.x also nests them inside torrentParams
    if (typeof json['assignedCategory'] === 'string') {
      rule.assignedCategory = json['assignedCategory'] as string;
    }
    if (typeof json['savePath'] === 'string') {
      rule.savePath = json['savePath'] as string;
    }
    if (typeof json['addPaused'] === 'boolean') {
      rule.addPaused = json['addPaused'] as boolean;
    }
    const tpRaw: Object | undefined = json['torrentParams'];
    if (tpRaw !== undefined && tpRaw !== null && typeof tpRaw === 'object') {
      const tp: Record<string, Object> = tpRaw as Record<string, Object>;
      if (rule.assignedCategory.length === 0 && typeof tp['category'] === 'string') {
        rule.assignedCategory = tp['category'] as string;
      }
      if (rule.savePath.length === 0 && typeof tp['save_path'] === 'string') {
        rule.savePath = tp['save_path'] as string;
      }
      if (typeof tp['stopped'] === 'boolean') {
        rule.addPaused = tp['stopped'] as boolean;
      }
    }
    return rule;
  }

  toRuleDefJson(): string {
    const torrentParams: Record<string, Object> = {};
    if (this.assignedCategory.trim().length > 0) {
      torrentParams['category'] = this.assignedCategory.trim();
    }
    if (this.savePath.trim().length > 0) {
      torrentParams['save_path'] = this.savePath.trim();
    }
    torrentParams['stopped'] = this.addPaused;

    const payload: Record<string, Object> = {
      'enabled': this.enabled,
      'mustContain': this.mustContain,
      'mustNotContain': this.mustNotContain,
      'useRegex': this.useRegex,
      'episodeFilter': this.episodeFilter,
      'smartFilter': this.smartFilter,
      'affectedFeeds': this.affectedFeeds,
      'assignedCategory': this.assignedCategory.trim(),
      'savePath': this.savePath.trim(),
      'addPaused': this.addPaused,
      'torrentParams': torrentParams
    };
    return JSON.stringify(payload);
  }
}
