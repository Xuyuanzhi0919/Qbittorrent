import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';

export class TpHaptics {
  static light(): void {
    TpHaptics.preset('haptic.effect.soft');
  }

  static medium(): void {
    TpHaptics.preset('haptic.effect.click');
  }

  private static preset(effectId: string): void {
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: effectId, count: 1 },
        { id: 0, usage: 'touch' }
      ).catch((_err: BusinessError) => {
        // Ignore on unsupported devices
      });
    } catch (_err) {
      // Ignore on emulators or devices without haptic engine
    }
  }
}
