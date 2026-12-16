export class TransferInfo {
  dl_info_speed: number = 0;
  up_info_speed: number = 0;
  dl_info_data: number = 0;
  up_info_data: number = 0;
  dl_rate_limit: number = 0;
  up_rate_limit: number = 0;
  dht_nodes: number = 0;
  connection_status: string = '';
  free_space_on_disk: number = -1;
  alltime_dl: number = 0;
  alltime_ul: number = 0;
  use_alt_speed_limits: boolean = false;

  static fromJson(json: Record<string, Object>): TransferInfo {
    const info: TransferInfo = new TransferInfo();
    info.applyJson(json);
    return info;
  }

  applyJson(json: Record<string, Object>): void {
    if (json['dl_info_speed'] !== undefined) {
      this.dl_info_speed = TransferInfo.readNumber(json['dl_info_speed']);
    }
    if (json['up_info_speed'] !== undefined) {
      this.up_info_speed = TransferInfo.readNumber(json['up_info_speed']);
    }
    if (json['dl_info_data'] !== undefined) {
      this.dl_info_data = TransferInfo.readNumber(json['dl_info_data']);
    }
    if (json['up_info_data'] !== undefined) {
      this.up_info_data = TransferInfo.readNumber(json['up_info_data']);
    }
    if (json['dl_rate_limit'] !== undefined) {
      this.dl_rate_limit = TransferInfo.readNumber(json['dl_rate_limit']);
    }
    if (json['up_rate_limit'] !== undefined) {
      this.up_rate_limit = TransferInfo.readNumber(json['up_rate_limit']);
    }
    if (json['dht_nodes'] !== undefined) {
      this.dht_nodes = TransferInfo.readNumber(json['dht_nodes']);
    }
    if (json['connection_status'] !== undefined) {
      this.connection_status = TransferInfo.readString(json['connection_status']);
    }
    if (json['free_space_on_disk'] !== undefined) {
      this.free_space_on_disk = TransferInfo.readNumber(json['free_space_on_disk']);
    }
    if (json['alltime_dl'] !== undefined) {
      this.alltime_dl = TransferInfo.readNumber(json['alltime_dl']);
    }
    if (json['alltime_ul'] !== undefined) {
      this.alltime_ul = TransferInfo.readNumber(json['alltime_ul']);
    }
    if (json['use_alt_speed_limits'] !== undefined) {
      this.use_alt_speed_limits = typeof json['use_alt_speed_limits'] === 'boolean'
        ? json['use_alt_speed_limits'] as boolean : false;
    }
  }

  static copyFrom(source: TransferInfo): TransferInfo {
    const info: TransferInfo = new TransferInfo();
    info.dl_info_speed = source.dl_info_speed;
    info.up_info_speed = source.up_info_speed;
    info.dl_info_data = source.dl_info_data;
    info.up_info_data = source.up_info_data;
    info.dl_rate_limit = source.dl_rate_limit;
    info.up_rate_limit = source.up_rate_limit;
    info.dht_nodes = source.dht_nodes;
    info.connection_status = source.connection_status;
    info.free_space_on_disk = source.free_space_on_disk;
    info.alltime_dl = source.alltime_dl;
    info.alltime_ul = source.alltime_ul;
    info.use_alt_speed_limits = source.use_alt_speed_limits;
    return info;
  }

  private static readNumber(value: Object): number {
    if (typeof value !== 'number') {
      return 0;
    }
    const numberValue: number = value as number;
    if (numberValue !== numberValue || numberValue < 0) {
      return 0;
    }
    return numberValue;
  }

  private static readString(value: Object): string {
    if (typeof value !== 'string') {
      return '';
    }
    return value as string;
  }
}
