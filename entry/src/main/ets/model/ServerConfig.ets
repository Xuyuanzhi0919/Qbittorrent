export class ServerConfig {
  id: string = '';
  name: string = '';
  url: string = '';
  username: string = '';
  password: string = '';
  apiKey: string = '';

  constructor(
    url: string = '',
    username: string = '',
    password: string = '',
    apiKey: string = '',
    name: string = '',
    id: string = ''
  ) {
    this.url = url;
    this.username = username;
    this.password = password;
    this.apiKey = apiKey;
    this.name = name;
    this.id = id.length > 0 ? id : ServerConfig.buildId(url, username);
  }

  static buildId(url: string, username: string): string {
    const normalizedUrl: string = url.trim().replace(/\/+$/, '');
    return `${normalizedUrl}|${username.trim()}`;
  }

  getDisplayName(): string {
    if (this.name.trim().length > 0) {
      return this.name.trim();
    }
    const stripped: string = this.url.replace('https://', '').replace('http://', '');
    const slashIdx: number = stripped.indexOf('/');
    return slashIdx >= 0 ? stripped.substring(0, slashIdx) : (stripped.length > 0 ? stripped : '未命名服务器');
  }

  isValid(): boolean {
    return this.url.length > 0 && (this.apiKey.length > 0 || this.username.length > 0);
  }

  toJson(): Record<string, Object> {
    const map: Record<string, Object> = {};
    map['id'] = this.id.length > 0 ? this.id : ServerConfig.buildId(this.url, this.username);
    map['name'] = this.name;
    map['url'] = this.url;
    map['username'] = this.username;
    map['password'] = this.password;
    map['apiKey'] = this.apiKey;
    return map;
  }

  static fromJson(json: Record<string, Object>): ServerConfig {
    const url: Object | undefined = json['url'];
    const username: Object | undefined = json['username'];
    const password: Object | undefined = json['password'];
    const apiKey: Object | undefined = json['apiKey'];
    const name: Object | undefined = json['name'];
    const id: Object | undefined = json['id'];
    const urlStr: string = typeof url === 'string' ? url as string : '';
    const userStr: string = typeof username === 'string' ? username as string : '';
    const passStr: string = typeof password === 'string' ? password as string : '';
    const keyStr: string = typeof apiKey === 'string' ? apiKey as string : '';
    const nameStr: string = typeof name === 'string' ? name as string : '';
    const idStr: string = typeof id === 'string' ? id as string : '';
    return new ServerConfig(urlStr, userStr, passStr, keyStr, nameStr, idStr);
  }
}
