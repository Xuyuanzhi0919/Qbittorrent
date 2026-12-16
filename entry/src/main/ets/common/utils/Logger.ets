import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../constants/AppConstants';

export class Logger {
  static info(message: string): void {
    hilog.info(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, '%{public}s', message);
  }

  static warn(message: string): void {
    hilog.warn(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, '%{public}s', message);
  }

  static error(message: string): void {
    hilog.error(AppConstants.LOG_DOMAIN, AppConstants.LOG_TAG, '%{public}s', message);
  }
}
