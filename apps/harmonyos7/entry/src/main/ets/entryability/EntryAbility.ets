import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'StarDeckAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to set dark color mode');
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load Index page: %{public}s', JSON.stringify(err));
        return;
      }
      windowStage.getMainWindow((winErr, win) => {
        if (winErr.code || !win) {
          return;
        }
        try {
          win.setWindowSystemBarProperties({
            statusBarColor: '#000000',
            statusBarContentColor: '#FFFFFF',
            navigationBarColor: '#000000',
            navigationBarContentColor: '#FFFFFF'
          });
        } catch (barErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to style system bars');
        }
      });
    });
  }
}
