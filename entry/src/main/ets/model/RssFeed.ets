export class ParsedRssTitle {
  cleanTitle: string = '';
  group: string = '';
  resolution: string = '';
  language: string = '';
  codec: string = '';
  sizeText: string = '';
}

export class RssArticle {
  id: string = '';
  title: string = '';
  date: string = '';
  torrentURL: string = '';
  link: string = '';
  isRead: boolean = false;

  static fromJson(json: Record<string, Object>): RssArticle {
    const a: RssArticle = new RssArticle();
    a.id = typeof json['id'] === 'string' ? json['id'] as string : '';
    a.title = typeof json['title'] === 'string' ? json['title'] as string : '';
    a.date = typeof json['date'] === 'string' ? json['date'] as string : '';
    a.torrentURL = typeof json['torrentURL'] === 'string' ? json['torrentURL'] as string : '';
    a.link = typeof json['link'] === 'string' ? json['link'] as string : '';
    a.isRead = typeof json['isRead'] === 'boolean' ? json['isRead'] as boolean : false;
    return a;
  }

  static parseTitle(rawTitle: string): ParsedRssTitle {
    const parsed: ParsedRssTitle = new ParsedRssTitle();
    const raw: string = rawTitle.trim();
    if (raw.length === 0) {
      return parsed;
    }

    // Extract fansub/release group from leading [Group] or 【Group】
    const groupMatch: RegExpMatchArray | null = raw.match(/^(?:\[([^\]]{1,24})\]|【([^】]{1,24})】)/);
    if (groupMatch !== null) {
      const g: string = (groupMatch[1] || groupMatch[2] || '').trim();
      if (g.length > 0) {
        parsed.group = g;
      }
    }

    // Extract resolution
    const resMatch: RegExpMatchArray | null = raw.match(/\b(2160p|4K|1080p|720p|1920x1080|3840x2160)\b/i);
    if (resMatch !== null) {
      const r: string = resMatch[1].toUpperCase();
      parsed.resolution = r === '1920X1080' ? '1080P' : (r === '3840X2160' ? '4K' : r);
    }

    // Extract subtitle/language
    const langMatch: RegExpMatchArray | null = raw.match(/(简日双语|繁日双语|简繁内封|简繁|简日|繁日|简中|繁中|双语|中文字幕|国语|\bCHS\b|\bCHT\b|\bGB\b|\bBIG5\b)/i);
    if (langMatch !== null) {
      const l: string = langMatch[1].toUpperCase();
      parsed.language = l === 'GB' || l === 'CHS' ? '简中' : (l === 'BIG5' || l === 'CHT' ? '繁中' : langMatch[1]);
    }

    // Extract codec / source
    const codecMatch: RegExpMatchArray | null = raw.match(/\b(AV1|HEVC|x265|H\.?265|AVC|x264|BDRip|WEB-DL)\b/i);
    if (codecMatch !== null) {
      parsed.codec = codecMatch[1].toUpperCase();
    }

    // Extract size if embedded
    const sizeMatch: RegExpMatchArray | null = raw.match(/(\d+(?:\.\d+)?\s*(?:GB|MB|TB))/i);
    if (sizeMatch !== null) {
      parsed.sizeText = sizeMatch[1].replace(/\s+/g, ' ').toUpperCase();
    }

    // Build clean human-readable title by stripping leading group & technical bracket tokens
    let cleaned: string = raw.replace(/^(?:\[[^\]]{1,24}\]|【[^】]{1,24}】)\s*/, '');
    cleaned = cleaned.replace(/\[(?:1080p|720p|2160p|4K|AVC|HEVC|AV1|x265|x264|AAC|MP4|MKV|GB|BIG5|CHS|CHT|WEB-DL|BDRip|Baha|简中|繁中|简日|繁日|简繁|国漫|10-bit|[^\]]*(?:MB|GB|TB))\]/gi, ' ');
    cleaned = cleaned.replace(/[\[\]【】]/g, ' ');
    // Convert dot-separated release names (e.g. You.Can.See.Everything.2026.1080p) into readable spaces
    const dotCount: number = (cleaned.match(/\./g) || []).length;
    if (dotCount >= 3) {
      cleaned = cleaned.replace(/\./g, ' ');
    }
    cleaned = cleaned.replace(/\s+/g, ' ').trim();
    parsed.cleanTitle = cleaned.length >= 2 ? cleaned : raw;
    return parsed;
  }
}

export class RssFeed {
  path: string = '';
  name: string = '';
  url: string = '';
  uid: string = '';
  isLoading: boolean = false;
  hasError: boolean = false;
  articles: RssArticle[] = [];

  static parseFeeds(root: Record<string, Object>, parentPath: string = ''): RssFeed[] {
    const feeds: RssFeed[] = [];
    const keys: string[] = Object.keys(root);
    for (const key of keys) {
      const value: Object = root[key];
      if (value === null || value === undefined || typeof value !== 'object' || Array.isArray(value)) {
        continue;
      }
      const record: Record<string, Object> = value as Record<string, Object>;
      const fullPath: string = parentPath.length > 0 ? `${parentPath}\\${key}` : key;
      if (typeof record['url'] === 'string') {
        const feed: RssFeed = new RssFeed();
        feed.path = fullPath;
        feed.name = key;
        feed.url = record['url'] as string;
        feed.uid = typeof record['uid'] === 'string' ? record['uid'] as string : '';
        feed.isLoading = typeof record['isLoading'] === 'boolean' ? record['isLoading'] as boolean : false;
        feed.hasError = typeof record['hasError'] === 'boolean' ? record['hasError'] as boolean : false;
        const articlesRaw: Object | undefined = record['articles'];
        if (Array.isArray(articlesRaw)) {
          for (const item of articlesRaw as Object[]) {
            if (item !== null && item !== undefined && typeof item === 'object') {
              feed.articles.push(RssArticle.fromJson(item as Record<string, Object>));
            }
          }
        }
        feeds.push(feed);
      } else {
        const nested: RssFeed[] = RssFeed.parseFeeds(record, fullPath);
        for (const f of nested) {
          feeds.push(f);
        }
      }
    }
    return feeds;
  }
}
