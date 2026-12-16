import { userAuth } from '@kit.UserAuthenticationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/utils/Logger';
import { AppConstants } from '../common/constants/AppConstants';

export class AppLockService {
  private static buildChallenge(): Uint8Array {
    const arr: Uint8Array = new Uint8Array(16);
    const now: number = Date.now();
    for (let i: number = 0; i < 16; i++) {
      arr[i] = ((now >> (i % 8)) + i * 31) & 0xFF;
    }
    return arr;
  }

  static isDeviceAuthAvailable(): boolean {
    const types: userAuth.UserAuthType[] = [
      userAuth.UserAuthType.FACE,
      userAuth.UserAuthType.FINGERPRINT,
      userAuth.UserAuthType.PIN
    ];
    for (const t of types) {
      try {
        userAuth.getAvailableStatus(t, userAuth.AuthTrustLevel.ATL1);
        return true;
      } catch (_err) {
        // Try next auth type
      }
    }
    return false;
  }

  static shouldLockOnResume(
    lockEnabled: boolean,
    lastBackgroundTime: number,
    nowTime: number = Date.now(),
    graceMs: number = AppConstants.APP_LOCK_GRACE_MS
  ): boolean {
    if (!lockEnabled || lastBackgroundTime <= 0) {
      return false;
    }
    return (nowTime - lastBackgroundTime) >= graceMs;
  }

  static authenticate(title: string = '验证身份以解锁 TorrentPilot'): Promise<boolean> {
    return new Promise<boolean>((resolve: (ok: boolean) => void) => {
      try {
        const authParam: userAuth.AuthParam = {
          challenge: AppLockService.buildChallenge(),
          authType: [
            userAuth.UserAuthType.FACE,
            userAuth.UserAuthType.FINGERPRINT,
            userAuth.UserAuthType.PIN
          ],
          authTrustLevel: userAuth.AuthTrustLevel.ATL1
        };
        const widgetParam: userAuth.WidgetParam = {
          title: title
        };
        const authInstance: userAuth.UserAuthInstance = userAuth.getUserAuthInstance(authParam, widgetParam);
        authInstance.on('result', {
          onResult(result: userAuth.UserAuthResult) {
            try {
              authInstance.off('result');
            } catch (_e) {
              // Ignore off error
            }
            const passed: boolean = result.result === userAuth.UserAuthResultCode.SUCCESS;
            resolve(passed);
          }
        });
        authInstance.start();
      } catch (err) {
        const bizErr = err as BusinessError;
        Logger.warn(`AppLockService authenticate unavailable: code=${bizErr.code}`);
        resolve(false);
      }
    });
  }
}
