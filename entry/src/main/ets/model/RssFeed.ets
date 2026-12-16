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
