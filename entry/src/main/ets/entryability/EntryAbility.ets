// Main Stage UIAbility for Kettu for HarmonyOS.
// Registers @kit.CryptoArchitectureKit primitives, tracks system dark mode & locale,
// and forwards incoming https://kettu.sh/pair#... pairing links into AppStorage.

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { i18n } from '@kit.LocalizationKit';
import { connection } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { registerHarmonyCrypto } from '@kettu/kit';
import { accountSession, initializeAccount, refreshAccount } from '../state/AccountState';
import { initializeDeviceCache } from '../state/DeviceCacheStore';
import { initializeDrafts } from '../state/DraftStore';
import { initializeAppearancePrefs } from '../state/AppearancePrefs';
import { initializeOwnRelayDiscovery } from '../state/OwnRelayDiscoveryStore';
import { securityLock } from '../state/SecurityLockStore';
import { relayRegions } from '../state/RelayRegionStore';
import { setSystemFontScale } from '../theme/Typography';

export const PENDING_PAIRING_LINK_KEY = 'kettu_pending_pairing_link';
export const SYSTEM_DARK_MODE_KEY = 'kettu_system_dark_mode';
export const SYSTEM_LANGUAGE_KEY = 'kettu_system_language';
export const SYSTEM_FONT_SCALE_KEY = 'kettu_system_font_scale';
export const TOP_INSET_KEY = 'kettu_top_inset';
export const BOTTOM_INSET_KEY = 'kettu_bottom_inset';
export const MAIN_WINDOW_KEY = 'kettu_main_window';
export const HOST_FOREGROUND_KEY = 'kettu_host_foreground';
export const HOST_NETWORK_KEY = 'kettu_host_network';

export default class EntryAbility extends UIAbility {
  private network: connection.NetConnection | undefined;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    registerHarmonyCrypto();
    initializeDeviceCache(this.context.cacheDir);
    initializeDrafts(this.context);
    initializeAppearancePrefs(this.context);
    initializeOwnRelayDiscovery(this.context);
    securityLock.initialize(this.context);
    initializeAccount(this.context.filesDir);
    relayRegions.initialize(this.context.filesDir, this.context);
    this.observeNetwork();
    this.completeSignInFrom(want);
    this.syncColorMode(this.context.config);
    this.syncFontScale(this.context.config);
    this.syncLanguage();
    this.capturePairingUri(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.completeSignInFrom(want);
    this.capturePairingUri(want);
  }

  // Incoming links can contain credentials in any URI component.
  private completeSignInFrom(want: Want): void {
    const uri = want.uri ?? '';
    void accountSession.completeSignIn(uri).then((handled: boolean): void => {
      hilog.info(0x0000, 'Kettu', 'sign-in callback handled %{public}s', handled ? 'yes' : 'no');
    });
  }

  onForeground(): void {
    this.syncNetwork();
    AppStorage.setOrCreate<boolean>(HOST_FOREGROUND_KEY, true);
    securityLock.onForeground();
    void refreshAccount();
    relayRegions.setForeground(true);
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>(HOST_FOREGROUND_KEY, false);
    securityLock.onBackground();
    relayRegions.setForeground(false);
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
    this.syncFontScale(newConfig);
    this.syncLanguage();
  }

  // fp font sizes already scale with the system; the scale itself positions Appearance's slider
  // and compensates a pinned size. It also goes into AppStorage so the settings page redraws.
  private syncFontScale(config: Configuration): void {
    const scale = config.fontSizeScale ?? 1;
    setSystemFontScale(scale);
    AppStorage.setOrCreate<number>(SYSTEM_FONT_SCALE_KEY, scale);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Edge-to-edge like Kettu for Android: pages pad themselves with the system bar insets.
    windowStage.getMainWindow().then((win: window.Window) => {
      AppStorage.setOrCreate<window.Window>(MAIN_WINDOW_KEY, win);
      securityLock.attachWindow(win);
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
