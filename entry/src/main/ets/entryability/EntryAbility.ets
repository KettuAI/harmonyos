// Main Stage UIAbility for Kettu for HarmonyOS.
// Registers @kit.CryptoArchitectureKit primitives, tracks system dark mode & locale,
// and forwards incoming https://kettu.sh/pair#... pairing links into AppStorage.

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { i18n } from '@kit.LocalizationKit';
import { registerHarmonyCrypto } from '@kettu/kit';
import { accountSession, initializeAccount } from '../state/AccountState';

export const PENDING_PAIRING_LINK_KEY = 'kettu_pending_pairing_link';
export const SYSTEM_DARK_MODE_KEY = 'kettu_system_dark_mode';
export const SYSTEM_LANGUAGE_KEY = 'kettu_system_language';
export const TOP_INSET_KEY = 'kettu_top_inset';
export const BOTTOM_INSET_KEY = 'kettu_bottom_inset';
export const MAIN_WINDOW_KEY = 'kettu_main_window';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    registerHarmonyCrypto();
    initializeAccount(this.context.filesDir);
    void accountSession.completeSignIn(want.uri ?? '');
    this.syncColorMode(this.context.config);
    this.syncLanguage();
    this.capturePairingUri(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    void accountSession.completeSignIn(want.uri ?? '');
    this.capturePairingUri(want);
  }

  onForeground(): void {
    void accountSession.check();
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.syncColorMode(newConfig);
    this.syncLanguage();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Edge-to-edge like Kettu for Android: pages pad themselves with the system bar insets.
    windowStage.getMainWindow().then((win: window.Window) => {
      AppStorage.setOrCreate<window.Window>(MAIN_WINDOW_KEY, win);
      void win.setWindowLayoutFullScreen(true).catch(() => {});
      this.syncInsets(win);
      win.on('avoidAreaChange', () => {
        this.syncInsets(win);
      });
    }).catch(() => {});
    windowStage.loadContent('pages/Index', (err) => {
      if (err && err.code) {
        return;
      }
    });
  }

  private syncInsets(win: window.Window): void {
    try {
      const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const density = Math.max(1, display.getDefaultDisplaySync().densityPixels);
      AppStorage.setOrCreate<number>(TOP_INSET_KEY, system.topRect.height / density);
      AppStorage.setOrCreate<number>(BOTTOM_INSET_KEY, Math.max(nav.bottomRect.height, system.bottomRect.height) / density);
    } catch {
      // Keep the previous insets when the window is gone.
    }
  }

  private syncLanguage(): void {
    try {
      AppStorage.setOrCreate<string>(SYSTEM_LANGUAGE_KEY, i18n.System.getSystemLanguage());
    } catch {
      AppStorage.setOrCreate<string>(SYSTEM_LANGUAGE_KEY, 'zh-Hans');
    }
  }

  private syncColorMode(config: Configuration): void {
    const isDark = config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate<boolean>(SYSTEM_DARK_MODE_KEY, isDark);
  }

  private capturePairingUri(want: Want): void {
    if (want.uri && want.uri.includes('/pair#')) {
      AppStorage.setOrCreate<string>(PENDING_PAIRING_LINK_KEY, want.uri);
    }
  }
}
