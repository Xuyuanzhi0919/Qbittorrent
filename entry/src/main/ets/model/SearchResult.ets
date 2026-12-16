export class SearchCategory {
  id: string = 'all';
  name: string = '全部';

  constructor(id: string = 'all', name: string = '全部') {
    this.id = id;
    this.name = name;
  }
}

export class SearchPluginPreset {
  id: string = '';
  name: string = '';
  desc: string = '';
  tag: string = '';
  url: string = '';

  constructor(id: string, name: string, desc: string, tag: string, url: string) {
    this.id = id;
    this.name = name;
    this.desc = desc;
    this.tag = tag;
    this.url = url;
  }

  static getCatalog(): SearchPluginPreset[] {
    return [
      new SearchPluginPreset(
        'piratebay',
        'The Pirate Bay',
        '老牌综合资源站，涵盖影视、软件、音乐与游戏',
        '综合',
        'https://raw.githubusercontent.com/qbittorrent/search-plugins/master/nova3/engines/piratebay.py'
      ),
      new SearchPluginPreset(
        'solidtorrents',
        'SolidTorrents',
        '干净高速的综合搜索引擎，资源覆盖全面',
        '综合',
        'https://raw.githubusercontent.com/qbittorrent/search-plugins/master/nova3/engines/solidtorrents.py'
      ),
      new SearchPluginPreset(
        'limetorrents',
        'LimeTorrents',
        '热门影视、剧集与软件综合资源聚合',
        '综合',
        'https://raw.githubusercontent.com/qbittorrent/search-plugins/master/nova3/engines/limetorrents.py'
      ),
      new SearchPluginPreset(
        'torlock',
        'TorLock',
        '主打已验证种子资源，减少无效假种',
        '验证',
        'https://raw.githubusercontent.com/qbittorrent/search-plugins/master/nova3/engines/torlock.py'
      ),
      new SearchPluginPreset(
        'eztv',
        'EZTV',
        '专注美剧与英剧高清更新',
        '剧集',
        'https://raw.githubusercontent.com/qbittorrent/search-plugins/master/nova3/engines/eztv.py'
      ),
      new SearchPluginPreset(
        'yts',
        'YTS',
        '高压缩比 1080P / 4K 电影资源',
        '电影',
        'https://raw.githubusercontent.com/qbittorrent/search-plugins/master/nova3/engines/yts.py'
      ),
      new SearchPluginPreset(
        'nyaasi',
        'Nyaa.si',
        '全球最大的动漫、新番与日剧 BT 资源站',
        '动漫',
        'https://raw.githubusercontent.com/MadeOfMagicAndWires/qBit-plugins/master/engines/nyaasi.py'
      )
    ];
  }
}

export class SearchPlugin {
  name: string = '';
  fullName: string = '';
  enabled: boolean = false;
  version: string = '';
  url: string = '';
  supportedCategories: SearchCategory[] = [];

  static fromJson(json: Record<string, Object>): SearchPlugin {
    const p: SearchPlugin = new SearchPlugin();
    p.name = typeof json['name'] === 'string' ? json['name'] as string : '';
    p.fullName = typeof json['fullName'] === 'string' ? json['fullName'] as string : p.name;
    p.enabled = typeof json['enabled'] === 'boolean' ? json['enabled'] as boolean : false;
    p.version = typeof json['version'] === 'string' ? json['version'] as string : '';
    p.url = typeof json['url'] === 'string' ? json['url'] as string : '';
    const catsRaw: Object | undefined = json['supportedCategories'];
    if (Array.isArray(catsRaw)) {
      const cats: SearchCategory[] = [];
      for (const item of catsRaw as Object[]) {
        if (typeof item === 'string') {
          cats.push(new SearchCategory(item as string, item as string));
        } else if (item !== null && item !== undefined && typeof item === 'object') {
          const rec: Record<string, Object> = item as Record<string, Object>;
          const cid: string = typeof rec['id'] === 'string' ? rec['id'] as string : '';
          const cname: string = typeof rec['name'] === 'string' ? rec['name'] as string : cid;
          if (cid.length > 0) {
            cats.push(new SearchCategory(cid, cname));
          }
        }
      }
      p.supportedCategories = cats;
    }
    return p;
  }
}

export class SearchResultItem {
  fileName: string = '';
  fileUrl: string = '';
  fileSize: number = 0;
  nbSeeders: number = 0;
  nbLeechers: number = 0;
  siteUrl: string = '';
  descrLink: string = '';

  static fromJson(json: Record<string, Object>): SearchResultItem {
    const r: SearchResultItem = new SearchResultItem();
    r.fileName = typeof json['fileName'] === 'string' ? json['fileName'] as string : '';
    r.fileUrl = typeof json['fileUrl'] === 'string' ? json['fileUrl'] as string : '';
    r.fileSize = typeof json['fileSize'] === 'number' && Number.isFinite(json['fileSize'] as number) ? json['fileSize'] as number : 0;
    r.nbSeeders = typeof json['nbSeeders'] === 'number' && Number.isFinite(json['nbSeeders'] as number) ? json['nbSeeders'] as number : 0;
    r.nbLeechers = typeof json['nbLeechers'] === 'number' && Number.isFinite(json['nbLeechers'] as number) ? json['nbLeechers'] as number : 0;
    r.siteUrl = typeof json['siteUrl'] === 'string' ? json['siteUrl'] as string : '';
    r.descrLink = typeof json['descrLink'] === 'string' ? json['descrLink'] as string : '';
    return r;
  }
}

export class SearchResultsPage {
  status: string = '';
  total: number = 0;
  results: SearchResultItem[] = [];
}
