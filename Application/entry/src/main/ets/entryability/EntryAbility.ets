import { DisplayEntry } from '../display/DisplayEntry';
import { PopupRuntime } from '../popup/PopupRuntime';
import { ConfigurationConstant, UIAbility, Want, AbilityConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';

const HILOG_DOMAIN = 0x0000;
const TAG = '[EntryAbility]';

export default class EntryAbility extends UIAbility {
  private windowStage?: window.WindowStage;
  private desktopPopupLaunch: boolean = false;
  onCreate(want: Want) {
    this.desktopPopupLaunch = want.parameters?.desktopPopup === true;
    PopupRuntime.prepareStorage();
    if (DisplayEntry.shouldOpen(want)) PopupRuntime.showCurrent();
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (err) {
      hilog.error(HILOG_DOMAIN, TAG, 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(HILOG_DOMAIN, TAG, '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    PopupRuntime.shutdown();
    hilog.info(HILOG_DOMAIN, TAG, '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.windowStage = windowStage;
    // Main window is created, set main page for this ability
    hilog.info(HILOG_DOMAIN, TAG, '%{public}s', 'Ability onWindowStageCreate');

    let desktopPopup = false;
    try {
      const prefs = preferences.getPreferencesSync(this.context, { name: 'popup_settings' });
      desktopPopup = prefs.getSync('desktopPopupEnabled', false) === true;
    } catch (_) {}
    // Explicit launch parameter is useful for checking the transparent window
    // without changing the user's persisted setting.
    if (this.desktopPopupLaunch) desktopPopup = true;
    AppStorage.setOrCreate('desktopPopupEnabled', desktopPopup);
    const mainWindow = windowStage.getMainWindowSync();
    if (desktopPopup) {
      try { mainWindow.setWindowBackgroundColor('#00000000'); } catch (_) {}
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000', statusBarContentColor: '#FFFFFF',
        navigationBarColor: '#00000000', navigationBarContentColor: '#FFFFFF'
      }).catch(() => {});
    } else {
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#101013', statusBarContentColor: '#FFFFFF',
        navigationBarColor: '#17171B', navigationBarContentColor: '#FFFFFF'
      }).catch(() => {});
    }
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(HILOG_DOMAIN, TAG, 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(HILOG_DOMAIN, TAG, 'Succeeded in loading the content.');
      // The system can reset the window background while loading content;
      // apply the transparent color again after the page is attached.
      if (desktopPopup) { try { windowStage.getMainWindowSync().setWindowBackgroundColor('#00000000'); } catch (_) {} }
    });
  }

  onWindowStageDestroy(): void {
    this.windowStage = undefined;
    // Main window is destroyed, release UI related resources
    hilog.info(HILOG_DOMAIN, TAG, '%{public}s', 'Ability onWindowStageDestroy');
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    if (DisplayEntry.shouldOpen(want)) {
      try { this.windowStage?.getMainWindowSync().getUIContext().getRouter().back({ url: 'pages/Index' }); } catch (_) {}
      PopupRuntime.showCurrent();
      PopupRuntime.resumeForDisplay();
    }
    if (AppStorage.get<boolean>('desktopPopupEnabled') === true) {
      AppStorage.setOrCreate('desktopEnterTick', (AppStorage.get<number>('desktopEnterTick') ?? 0) + 1);
      try { this.windowStage?.getMainWindowSync().getUIContext().getRouter().back({ url: 'pages/Index' }); } catch (_) {}
    }
  }

  onForeground(): void {

    PopupRuntime.setForeground(true);
    if (AppStorage.get<boolean>('desktopPopupEnabled') === true) {
      AppStorage.setOrCreate('desktopEnterTick', (AppStorage.get<number>('desktopEnterTick') ?? 0) + 1);
      try { this.windowStage?.getMainWindowSync().getUIContext().getRouter().back({ url: 'pages/Index' }); } catch (_) {}
    }
    // Ability has brought to foreground
    hilog.info(HILOG_DOMAIN, TAG, '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    PopupRuntime.setForeground(false);
    // Ability has back to background
    hilog.info(HILOG_DOMAIN, TAG, '%{public}s', 'Ability onBackground');
  }
}
