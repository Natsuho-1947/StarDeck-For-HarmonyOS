import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'CitizenMFDAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to set dark color mode');
    }
  }

  private updateAvoidArea(win: window.Window): void {
    try {
      const uiCtx = win.getUIContext();
      const sysArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const topVp: number = Math.round(uiCtx.px2vp(sysArea.topRect.height));
      const bottomVp: number = Math.round(uiCtx.px2vp(Math.max(sysArea.bottomRect.height, navArea.bottomRect.height)));
      AppStorage.setOrCreate('safeTopVp', topVp);
      AppStorage.setOrCreate('safeBottomVp', bottomVp);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to read avoid area');
    }
  }

  private updateTitleButtonArea(win: window.Window, providedRect?: window.TitleButtonRect): void {
    try {
      // TitleButtonRect fields (right, top, width, height) are already in vp
      const rect: window.TitleButtonRect = providedRect ?? win.getTitleButtonRect();
      hilog.info(DOMAIN, TAG, 'TitleButtonRect: right=%{public}d top=%{public}d width=%{public}d height=%{public}d',
        rect.right, rect.top, rect.width, rect.height);
      const rightOffsetVp: number = rect.right > 0 ? rect.right : 0;
      const topOffsetVp: number = rect.top > 0 ? rect.top : 0;
      const hasButtons: boolean = rect.width > 0 && rect.height > 0;
      const rightReserveVp: number = hasButtons ? Math.round(rightOffsetVp + rect.width) : 0;
      const bottomReserveVp: number = hasButtons ? Math.round(topOffsetVp + rect.height) : 0;
      AppStorage.setOrCreate('titleBtnRightVp', rightReserveVp);
      AppStorage.setOrCreate('titleBtnBottomVp', bottomReserveVp);
    } catch (err) {
      AppStorage.setOrCreate('titleBtnRightVp', 0);
      AppStorage.setOrCreate('titleBtnBottomVp', 0);
      hilog.warn(DOMAIN, TAG, 'getTitleButtonRect unavailable on this device');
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
        // Enable immersive full-screen layout on tablet & 2in1
        try {
          win.setWindowLayoutFullScreen(true);
        } catch (fsErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to enable fullscreen layout');
        }
        // Keep display awake while cockpit dashboard is in the foreground (no extra permission required)
        try {
          win.setWindowKeepScreenOn(true);
        } catch (keepErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to set keep screen on');
        }
        // Hide native system title bar decor on 2in1 / PC freeform windows
        try {
          win.setWindowDecorVisible(false);
        } catch (decorErr) {
          hilog.warn(DOMAIN, TAG, 'setWindowDecorVisible unavailable on this device');
        }
        // Transparent dark-friendly system bars
        try {
          win.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            statusBarContentColor: '#E6FAFF',
            navigationBarColor: '#00000000',
            navigationBarContentColor: '#E6FAFF'
          });
        } catch (barErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to style system bars');
        }
        // Sync top/bottom safe area so content never collides with status bar or indicator
        this.updateAvoidArea(win);
        try {
          win.on('avoidAreaChange', () => {
            this.updateAvoidArea(win);
            this.updateTitleButtonArea(win);
          });
        } catch (listenErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to listen avoidAreaChange');
        }
        // Reserve top-right system window control buttons (min / max / close) on 2in1 / freeform windows
        this.updateTitleButtonArea(win);
        try {
          win.on('windowTitleButtonRectChange', (rect: window.TitleButtonRect) => {
            this.updateTitleButtonArea(win, rect);
          });
        } catch (btnListenErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to listen windowTitleButtonRectChange');
        }
      });
    });
  }
}
