// Host Computer Use Read-Only State Page (1:1 port of ComputerUsePage.swift, iOS PR #89):
// - Read-only enabled / pause-on-use / stop-shortcut OS keycap chips
// - Platform status: macOS Accessibility & Screen Recording, Windows note, Linux X11/Wayland
// - Cua Driver missing warning card
// - Always-allowed apps list
// - Active session emergency controls (Hand back control / Stop Computer Use)
// - Graceful states for headless daemon hosts and older hosts without computer.status

import {
  computerUseShortcutKeys,
  defaultHostComputerUseSettings,
  detectComputerHostOS,
  resolveComputerUsePlatformDisplay,
  resolveComputerUseSupport,
} from '@kettu/kit';
import type {
  ComputerHostOS,
  ComputerPermission,
  ComputerUseAllowedApp,
  ComputerUsePlatformDisplay,
  ComputerUsePlatformDisplayLinux,
  ComputerUsePlatformDisplayMacOS,
  ComputerUseStatus,
  ComputerUseSupport,
  HostComputerUseSettings,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { HostCallError } from '../state/HostSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { showAppToast } from '../components/ToastOverlay';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct ComputerUsePage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State loading: boolean = true;
  @State olderHost: boolean = false;
  @State busyControl: boolean = false;

  aboutToAppear(): void {
    void this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.olderHost = false;
    try {
      await this.store.loadHostAdminCore(this.hostId);
      const sup = this.support();
      if (sup === 'supported') {
        await this.store.refreshHostComputerUse(this.hostId);
      }
    } catch (err) {
      if (err instanceof HostCallError && err.code === 'unknown_method') {
        this.olderHost = true;
      }
    } finally {
      this.loading = false;
    }
  }

  private hostOS(): ComputerHostOS | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    const details = this.store.hostDetailsByHost[this.hostId];
    const host = this.store.hostById(this.hostId);
    return detectComputerHostOS(details?.system ?? host?.platform ?? '');
  }

  private support(): ComputerUseSupport {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    if (this.olderHost) return 'older';
    const details = this.store.hostDetailsByHost[this.hostId];
    if (details === undefined) return 'loading';
    if (details.kind === 'daemon' && details.computerUse !== true) return 'unsupported';
    return resolveComputerUseSupport(true, details.computerUse);
  }

  private cuaSettings(): HostComputerUseSettings {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return this.store.hostSettingsByHost[this.hostId]?.computerUse ?? defaultHostComputerUseSettings();
  }

  private cuaStatus(): ComputerUseStatus | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return this.store.hostComputerUseByHost[this.hostId];
  }

  private platformDisplay(): ComputerUsePlatformDisplay {
    return resolveComputerUsePlatformDisplay(this.hostOS(), this.cuaStatus());
  }

  private permLabel(perm: ComputerPermission): string {
    const s = hostAdminStrings(this.strings.language);
    if (perm === 'granted') return s.computerUsePermGranted;
    if (perm === 'denied') return s.computerUsePermDenied;
    if (perm === 'not-determined') return s.computerUsePermPending;
    return s.computerUsePermUnknown;
  }

  private permColor(perm: ComputerPermission): string {
    if (perm === 'granted') return this.palette.success;
    if (perm === 'denied') return this.palette.dangerStrong;
    return this.palette.warning;
  }

  private linuxText(disp: ComputerUsePlatformDisplayLinux): string {
    const s = hostAdminStrings(this.strings.language);
    if (disp.linuxKind === 'x11') return s.computerUseLinuxX11;
    if (disp.linuxKind === 'waylandGNOME') return s.computerUseLinuxWaylandGnome;
    if (disp.linuxKind === 'waylandKDE') return s.computerUseLinuxWaylandKde;
    if (disp.linuxKind === 'waylandOther') return disp.desktop ? `${s.computerUseLinuxWaylandOther} (${disp.desktop})` : s.computerUseLinuxWaylandOther;
    return s.computerUseLinuxNoDisplay;
  }

  private async triggerHandBack(): Promise<void> {
    if (this.busyControl) return;
    this.busyControl = true;
    try {
      await this.store.computerHandBack(this.hostId);
      showAppToast(hostAdminStrings(this.strings.language).computerUseHandBack, '', undefined, 'check-circle');
    } catch {
      // Ignore if no active session.
    } finally {
      this.busyControl = false;
    }
  }

  private async triggerStop(): Promise<void> {
    if (this.busyControl) return;
    this.busyControl = true;
    try {
      await this.store.computerStop(this.hostId);
      showAppToast(hostAdminStrings(this.strings.language).computerUseEmergencyStop, '', undefined, 'stop-circle');
    } catch {
      // Ignore if no active session.
    } finally {
      this.busyControl = false;
    }
  }

  @Builder
  private KeycapRow(keys: string[]) {
    Row({ space: 4 }) {
      ForEach(keys, (k: string, idx: number) => {
        Text(k)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontFamily(MONO_FONT_FAMILY)
          .fontWeight(600)
          .fontColor(this.palette.ink)
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(6)
          .backgroundColor(this.palette.subtle)
          .border({ width: 0.75, color: this.palette.lineStrong });
      }, (k: string, idx: number): string => `${idx}:${k}`);
    }
  }

  build() {
    Column() {
      PageTitleBar({
        title: hostAdminStrings(this.strings.language).computerUseTitle,
        backLabel: hostAdminStrings(this.strings.language).back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onBack: (): void => this.onBack(),
      });

      Scroll() {
        Column({ space: 16 }) {
          if (this.loading) {
            Row() {
              TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 });
            }
            .padding({ top: 40 })
            .justifyContent(FlexAlign.Center)
            .width('100%');
          } else if (this.support() === 'unsupported') {
            Row({ space: 10 }) {
              KettuIcon({ icon: 'server', iconSize: 18, tint: this.palette.ink3 });
              Text(hostAdminStrings(this.strings.language).computerUseUnsupportedDaemon)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1);
            }
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .width('100%');
          } else if (this.support() === 'older') {
            Row({ space: 10 }) {
              KettuIcon({ icon: 'info', iconSize: 18, tint: this.palette.ink3 });
              Text(hostAdminStrings(this.strings.language).computerUseOlderHost)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1);
            }
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .width('100%');
          } else {
            // Driver missing warning
            if (this.cuaStatus() !== undefined && !this.cuaStatus()!.driver) {
              Row({ space: 10 }) {
                KettuIcon({ icon: 'alert', iconSize: 18, tint: this.palette.warning });
                Column({ space: 3 }) {
                  Text(hostAdminStrings(this.strings.language).computerUseDriverMissingTitle)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontWeight(600)
                    .fontColor(this.palette.ink);
                  Text(hostAdminStrings(this.strings.language).computerUseDriverMissingBody)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
              }
              .padding(14)
              .borderRadius(14)
              .backgroundColor(this.palette.warningTint)
              .border({ width: 0.5, color: this.palette.warning })
              .width('100%');
            }

            // Read-only settings summary card
            Column() {
              Row() {
                Text(hostAdminStrings(this.strings.language).computerUseEnabledRow)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                Text(this.cuaSettings().enabled
                  ? hostAdminStrings(this.strings.language).enabled
                  : hostAdminStrings(this.strings.language).disabled)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.cuaSettings().enabled ? this.palette.success : this.palette.ink3);
              }
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .width('100%');

              Divider().color(this.palette.lineSubtle).margin({ left: 14 });

              Row() {
                Text(hostAdminStrings(this.strings.language).computerUsePauseOnUseRow)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                Text(this.cuaSettings().pauseOnUse
                  ? hostAdminStrings(this.strings.language).on
                  : hostAdminStrings(this.strings.language).off)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2);
              }
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .width('100%');

              Divider().color(this.palette.lineSubtle).margin({ left: 14 });

              Row({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).computerUseStopShortcutRow)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                this.KeycapRow(computerUseShortcutKeys(this.cuaSettings().stopShortcut, this.hostOS()));
              }
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .width('100%');
            }
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .width('100%');

            Text(hostAdminStrings(this.strings.language).computerUseReadOnlyFootnote)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .padding({ left: 4, right: 4 })
              .width('100%');

            // Platform permissions card
            if (this.platformDisplay().kind === 'macOS') {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).computerUsePermissionsTitle)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.ink3)
                  .padding({ left: 4 });

                Column() {
                  Row() {
                    Text(hostAdminStrings(this.strings.language).computerUseAccessibility)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontColor(this.palette.ink).layoutWeight(1);
                    Text(this.permLabel((this.platformDisplay() as ComputerUsePlatformDisplayMacOS).accessibility))
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontWeight(600)
                      .fontColor(this.permColor((this.platformDisplay() as ComputerUsePlatformDisplayMacOS).accessibility));
                  }
                  .padding({ left: 14, right: 14, top: 12, bottom: 12 }).width('100%');

                  Divider().color(this.palette.lineSubtle).margin({ left: 14 });

                  Row() {
                    Text(hostAdminStrings(this.strings.language).computerUseScreenRecording)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontColor(this.palette.ink).layoutWeight(1);
                    Text(this.permLabel((this.platformDisplay() as ComputerUsePlatformDisplayMacOS).screenRecording))
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontWeight(600)
                      .fontColor(this.permColor((this.platformDisplay() as ComputerUsePlatformDisplayMacOS).screenRecording));
                  }
                  .padding({ left: 14, right: 14, top: 12, bottom: 12 }).width('100%');
                }
                .borderRadius(14).backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line }).width('100%');
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%');
            } else if (this.platformDisplay().kind === 'windows') {
              Column({ space: 6 }) {
                Text(hostAdminStrings(this.strings.language).computerUseWindowsTitle)
                  .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(600).fontColor(this.palette.ink);
                Text(hostAdminStrings(this.strings.language).computerUseWindowsNote)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontColor(this.palette.ink2);
              }
              .alignItems(HorizontalAlign.Start)
              .padding(14).borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            } else if (this.platformDisplay().kind === 'linux') {
              Column({ space: 6 }) {
                Text(hostAdminStrings(this.strings.language).computerUseLinuxTitle)
                  .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(600).fontColor(this.palette.ink);
                Text(this.linuxText(this.platformDisplay() as ComputerUsePlatformDisplayLinux))
                  .fontSize(scaledFont(13, this.store.textSizeIndex)).fontColor(this.palette.ink2);
              }
              .alignItems(HorizontalAlign.Start)
              .padding(14).borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            }

            // Always-allowed apps
            Column({ space: 8 }) {
              Text(hostAdminStrings(this.strings.language).computerUseAllowedAppsTitle)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(600)
                .fontColor(this.palette.ink3)
                .padding({ left: 4 });

              Column() {
                if (this.cuaSettings().allowedApps.length === 0) {
                  Text(hostAdminStrings(this.strings.language).computerUseNoAllowedApps)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .padding(14);
                } else {
                  ForEach(this.cuaSettings().allowedApps, (app: ComputerUseAllowedApp, idx: number) => {
                    Column() {
                      if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                      Row({ space: 10 }) {
                        KettuIcon({ icon: 'apps', iconSize: 16, tint: this.palette.ink2 });
                        Text(app.name)
                          .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                          .fontColor(this.palette.ink)
                          .layoutWeight(1);
                      }
                      .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                      .width('100%');
                    }
                  }, (app: ComputerUseAllowedApp): string => app.id);
                }
              }
              .borderRadius(14)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .width('100%');
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%');

            // Active session emergency controls
            if (this.cuaSettings().enabled) {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).computerUseControlsTitle)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.ink3)
                  .padding({ left: 4 });

                Row({ space: 10 }) {
                  Button(hostAdminStrings(this.strings.language).computerUseHandBack)
                    .height(42).borderRadius(12).layoutWeight(1)
                    .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink).backgroundColor(this.palette.card)
                    .border({ width: 0.5, color: this.palette.line })
                    .enabled(!this.busyControl)
                    .onClick((): void => { void this.triggerHandBack(); });

                  Button(hostAdminStrings(this.strings.language).computerUseEmergencyStop)
                    .height(42).borderRadius(12).layoutWeight(1)
                    .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(600)
                    .fontColor('#FFFFFF').backgroundColor(this.palette.dangerStrong)
                    .enabled(!this.busyControl)
                    .onClick((): void => { void this.triggerStop(); });
                }
                .width('100%');
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%');
            }
          }
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
        .width('100%');
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
