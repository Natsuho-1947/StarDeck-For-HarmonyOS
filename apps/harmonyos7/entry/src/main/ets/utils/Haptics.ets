import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * Triggers a crisp tactile vibration tick verified on MateBook Fold S (2in1 / API 26).
 * Uses preset 'haptic.virtual_keyboard.soft' with usage 'touch' (short time-based
 * 'physicalFeedback' pulses are silent on Fold S), with a time-based fallback.
 */
export function triggerHapticTick(durationMs: number = 45): void {
  try {
    vibrator.startVibration(
      {
        type: 'preset',
        effectId: 'haptic.virtual_keyboard.soft',
        count: 1
      },
      {
        id: 0,
        usage: 'touch'
      },
      (error: BusinessError) => {
        if (error) {
          try {
            vibrator.startVibration(
              {
                type: 'time',
                duration: Math.max(45, durationMs)
              },
              {
                id: 0,
                usage: 'touch'
              },
              (_fallbackErr: BusinessError) => {
                // Silent ignore if fallback also unavailable
              }
            );
          } catch (_fallbackCatch) {
            // Ignore on devices without vibrator hardware
          }
        }
      }
    );
  } catch (_err) {
    // Graceful no-op when running on previewer or hardware without vibrator
  }
}
