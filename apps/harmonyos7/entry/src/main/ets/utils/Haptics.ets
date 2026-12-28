import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * Triggers a crisp, short tactile vibration tick for cockpit button taps
 * and speed limiter wheel step dispatches.
 * Fails silently on devices without vibrator hardware or permission.
 */
export function triggerHapticTick(durationMs: number = 14): void {
  try {
    vibrator.startVibration(
      {
        type: 'time',
        duration: durationMs
      },
      {
        id: 0,
        usage: 'physicalFeedback'
      },
      (error: BusinessError) => {
        if (error) {
          return;
        }
      }
    );
  } catch (_err) {
    // Graceful no-op when running on previewer or hardware without vibrator
  }
}
