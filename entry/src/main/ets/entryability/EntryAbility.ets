// Main Stage UIAbility for Kettu for HarmonyOS.
// Registers @kit.CryptoArchitectureKit primitives, tracks system dark mode & locale,
// and forwards incoming https://kettu.sh/pair#... pairing links into AppStorage.

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { i18n } from '@kit.LocalizationKit';
import { connection } from '@kit.NetworkKit';
import { registerHarmonyCrypto } from '@kettu/kit';
import { accountSession, initializeAccount } from '../state/AccountState';
import { initializeDrafts } from '../state/DraftStore';

export const PENDING_PAIRING_LINK_KEY = 'kettu_pending_pairing_link';
export const SYSTEM_DARK_MODE_KEY = 'kettu_system_dark_mode';
export const SYSTEM_LANGUAGE_KEY = 'kettu_system_language';
export const TOP_INSET_KEY = 'kettu_top_inset';
export const BOTTOM_INSET_KEY = 'kettu_bottom_inset';
export const MAIN_WINDOW_KEY = 'kettu_main_window';
export const HOST_FOREGROUND_KEY = 'kettu_host_foreground';
export const HOST_NETWORK_KEY = 'kettu_host_network';

export default class EntryAbility extends UIAbility {
  private network: connection.NetConnection | undefined;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    registerHarmonyCrypto();
    initializeAccount(this.context.filesDir);
    initializeDrafts(this.context);
    this.observeNetwork();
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
    this.syncNetwork();
    AppStorage.setOrCreate<boolean>(HOST_FOREGROUND_KEY, true);
    void accountSession.check();
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>(HOST_FOREGROUND_KEY, false);
  }

  onDestroy(): void {
    this.network?.unregister((): void => {});
  }

  private observeNetwork(): void {
    const network = connection.createNetConnection();
    this.network = network;
    network.on('netAvailable', (): void => this.syncNetwork());
    network.on('netLost', (): void => this.syncNetwork());
    network.on('netCapabilitiesChange', (): void => this.syncNetwork());
    network.register((): void => this.syncNetwork());
  }

  private syncNetwork(): void {
    let status = '';
    try {
      const net = connection.getDefaultNetSync();
      if (net.netId > 0) {
        const bearers = connection.getNetCapabilitiesSync(net).bearerTypes;
        const cellular = bearers.length === 1 && bearers[0] === connection.NetBearType.BEARER_CELLULAR;
        status = `${net.netId}:${cellular ? 'cellular' : bearers.join(',')}`;
      }
    } catch {
      status = '';
    }
    AppStorage.setOrCreate<string>(HOST_NETWORK_KEY, status);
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
