export class ServerLogType {
  static readonly NORMAL: number = 1;
  static readonly INFO: number = 2;
  static readonly WARNING: number = 4;
  static readonly CRITICAL: number = 8;
}

export class ServerLogEntry {
  id: number = 0;
  message: string = '';
  timestamp: number = 0;
  type: number = ServerLogType.NORMAL;

  static fromJson(raw: Record<string, Object>): ServerLogEntry {
    const entry: ServerLogEntry = new ServerLogEntry();
    const idVal: Object | undefined = raw['id'];
    if (typeof idVal === 'number') {
      entry.id = idVal;
    }
    const msgVal: Object | undefined = raw['message'];
    if (typeof msgVal === 'string') {
      entry.message = msgVal;
    }
    const tsVal: Object | undefined = raw['timestamp'];
    if (typeof tsVal === 'number') {
      entry.timestamp = tsVal;
    }
    const typeVal: Object | undefined = raw['type'];
    if (typeof typeVal === 'number') {
      entry.type = typeVal;
    }
    return entry;
  }

  getLevelLabel(): string {
    if (this.type === ServerLogType.CRITICAL) {
      return '严重';
    }
    if (this.type === ServerLogType.WARNING) {
      return '警告';
    }
    if (this.type === ServerLogType.INFO) {
      return '信息';
    }
    return '常规';
  }

  isWarningOrCritical(): boolean {
    return this.type === ServerLogType.WARNING || this.type === ServerLogType.CRITICAL;
  }

  getFormattedTime(): string {
    if (this.timestamp <= 0) {
      return '';
    }
    // qBittorrent v4.x returns seconds, v5.x returns milliseconds
    const ms: number = this.timestamp > 1000000000000 ? this.timestamp : this.timestamp * 1000;
    const d: Date = new Date(ms);
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
  }
}

export class PeerLogEntry {
  id: number = 0;
  ip: string = '';
  timestamp: number = 0;
  blocked: boolean = true;
  reason: string = '';

  static fromJson(raw: Record<string, Object>): PeerLogEntry {
    const entry: PeerLogEntry = new PeerLogEntry();
    const idVal: Object | undefined = raw['id'];
    if (typeof idVal === 'number') {
      entry.id = idVal;
    }
    const ipVal: Object | undefined = raw['ip'];
    if (typeof ipVal === 'string') {
      entry.ip = ipVal;
    }
    const tsVal: Object | undefined = raw['timestamp'];
    if (typeof tsVal === 'number') {
      entry.timestamp = tsVal;
    }
    const blockedVal: Object | undefined = raw['blocked'];
    if (typeof blockedVal === 'boolean') {
      entry.blocked = blockedVal;
    }
    const reasonVal: Object | undefined = raw['reason'];
    if (typeof reasonVal === 'string') {
      entry.reason = reasonVal;
    }
    return entry;
  }

  getFormattedTime(): string {
    if (this.timestamp <= 0) {
      return '';
    }
    const ms: number = this.timestamp > 1000000000000 ? this.timestamp : this.timestamp * 1000;
    const d: Date = new Date(ms);
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }
}
