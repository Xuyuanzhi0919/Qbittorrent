import { FormatUtils } from '../common/utils/FormatUtils';

export class ServerStatusSnapshot {
  serverId: string = '';
  online: boolean = false;
  latencyMs: number = -1;
  dlSpeed: number = 0;
  ulSpeed: number = 0;
  freeSpaceOnDisk: number = -1;
  activeCount: number = 0;
  totalCount: number = 0;
  errorText: string = '';

  constructor(serverId: string = '') {
    this.serverId = serverId;
  }

  getSummaryLine(): string {
    if (!this.online) {
      return this.errorText.length > 0 ? `离线 · ${this.errorText}` : '离线 · 无法连接';
    }
    const dl: string = FormatUtils.formatSpeed(this.dlSpeed);
    const ul: string = FormatUtils.formatSpeed(this.ulSpeed);
    const disk: string = this.freeSpaceOnDisk >= 0 ? ` · 余 ${FormatUtils.formatFileSize(this.freeSpaceOnDisk)}` : '';
    return `↓ ${dl} · ↑ ${ul}${disk}`;
  }
}
