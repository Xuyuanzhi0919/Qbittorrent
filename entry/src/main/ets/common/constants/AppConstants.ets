export class AppConstants {
  static readonly LOG_DOMAIN: number = 0x0000;
  static readonly LOG_TAG: string = 'QbittorrentApp';
  static readonly PREFS_NAME: string = 'qbittorrent_prefs';
  static readonly KEY_POLLING_INTERVAL: string = 'polling_interval';
  static readonly DEFAULT_POLLING_INTERVAL: number = 5000;
  static readonly POLLING_INTERVAL_SMART: number = 0;
  static readonly SMART_POLLING_ACTIVE_MS: number = 2000;
  static readonly SMART_POLLING_IDLE_MS: number = 6000;
  static readonly APP_LOCK_GRACE_MS: number = 30000;
  static readonly HTTP_TIMEOUT: number = 15000;
  static readonly APP_VERSION: string = '2.0.0';
  static readonly FEEDBACK_EMAIL: string = 'xuyuanzhi0919@gmail.com';

  static resolveEffectivePollingMs(configuredMs: number, isActiveTransfer: boolean): number {
    if (configuredMs === AppConstants.POLLING_INTERVAL_SMART) {
      return isActiveTransfer ? AppConstants.SMART_POLLING_ACTIVE_MS : AppConstants.SMART_POLLING_IDLE_MS;
    }
    return configuredMs >= 1000 ? configuredMs : AppConstants.DEFAULT_POLLING_INTERVAL;
  }
}
