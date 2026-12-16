export class SearchPlugin {
  name: string = '';
  fullName: string = '';
  enabled: boolean = false;
  version: string = '';

  static fromJson(json: Record<string, Object>): SearchPlugin {
    const p: SearchPlugin = new SearchPlugin();
    p.name = typeof json['name'] === 'string' ? json['name'] as string : '';
    p.fullName = typeof json['fullName'] === 'string' ? json['fullName'] as string : p.name;
    p.enabled = typeof json['enabled'] === 'boolean' ? json['enabled'] as boolean : false;
    p.version = typeof json['version'] === 'string' ? json['version'] as string : '';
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
