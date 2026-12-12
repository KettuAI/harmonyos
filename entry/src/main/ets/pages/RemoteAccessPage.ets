// Remote access management subpage for a connected computer (Frame 8, 3-platform unified IA):
// - Host remote access status & toggle (or read-only always-on daemon indicator) + computer name edit
// - Official Kettu relay toggle with D2 read-only automatic regions (zero hostname/IP leaks) & Probe
// - Own relay toggle, status, cert-pinned badge, key tail & Retry
// - D3 offline-device warning dialog when disabling either relay while both are enabled & devices are offline
// - Local network direct status & paired devices list with revoke confirmation

import {
  DiscoveredLoopbackPort,
  evaluateRelayDisableWarning,
  evaluateRemoteDisconnectGuard,
  HostDiscoverableStatus,
  HostSettings,
  HostSettingsRemote,
  HostSettingsRemotePatch,
  HostSummary,
  RelayDisableTarget,
  RelayDisableWarning,
  RemoteAccessSettingsData,
  RemoteAccessStatusData,
  RemoteDisconnectAction,
  RemoteDisconnectContext,
  RemoteDisconnectGuard,
  RemoteOfficialRegionItem,
  RemotePairedDevice,
  RemoteSettingsPatch,
  resolveHostDiscoverableStatus,
  UserForwardsStatus,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { HostCallError } from '../state/HostSessions';
import { parseDiscoveredPorts, parseUserForwardsStatus } from '../state/RemoteFilesSyncProtocol';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { HostMarkTile, platformDisplayName } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

function friendlyDeviceOs(platform: string, kind: string): string {
  const clean = platformDisplayName(platform);
  if (clean.length > 0) {
    return clean;
  }
  const lower = kind.trim().toLowerCase();
  if (lower === 'ios') return 'iOS';
  if (lower === 'android') return 'Android';
  if (lower === 'harmonyos') return 'HarmonyOS';
  if (lower === 'desktop') return 'Desktop';
  return platform.trim() || kind.trim();
}

function isPolicyReadOnlyError(error: Object): boolean {
  if (error instanceof HostCallError) {
    const code = error.code.toLowerCase();
    const msg = error.message.toLowerCase();
    return code === 'forbidden' || code === 'read_only' || msg.includes('read-only') || msg.includes('read only') ||
      msg.includes('forbidden') || msg.includes('cannot be changed remotely');
  }
  if (error instanceof Error) {
    const msg = error.message.toLowerCase();
    return msg.includes('read-only') || msg.includes('read only') || msg.includes('forbidden');
  }
  return false;
}

@Component
export struct RemoteAccessPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State loading: boolean = false;
  @State probing: boolean = false;
  @State retryingOwn: boolean = false;
  @State savingToggle: boolean = false;
  @State regionsExpanded: boolean = false;
  @State errorNotice: string = '';
  @State infoNotice: string = '';
  @State editingHostName: boolean = false;
  @State hostNameDraft: string = '';
  @State savingHostName: boolean = false;
  @State pendingDisableWarning: RelayDisableWarning | null = null;
  @State pendingDisconnectGuard: RemoteDisconnectGuard | null = null;
  @State pendingDisconnectAction: RemoteDisconnectAction | null = null;
  @State pendingPortValue: number | null = null;
  @State directPortDraft: string = '';
  @State directPortError: string = '';
  @State forwardsStatus: UserForwardsStatus | null = null;
  @State scannedPorts: DiscoveredLoopbackPort[] = [];
  @State scanningPorts: boolean = false;
  @State revokeTarget: RemotePairedDevice | null = null;
  @State revoking: boolean = false;

  aboutToAppear(): void {
    void this.refresh();
  }

  private host(): HostSummary | undefined {
    return this.store.hosts.find((row: HostSummary): boolean => row.id === this.hostId);
  }

  private status(): RemoteAccessStatusData | undefined {
    // Reference remoteAccessRevision so ArkUI V1 tracks push updates cleanly.
    const _rev = this.store.remoteAccessRevision;
    void _rev;
    return this.store.remoteStatusForHost(this.hostId);
  }

  private settings(): RemoteAccessSettingsData | undefined {
    const _rev = this.store.remoteAccessRevision;
    void _rev;
    return this.store.remoteSettingsForHost(this.hostId);
  }

  private displayHostName(): string {
    const settingsName = this.settings()?.name ?? '';
    if (settingsName.length > 0) return settingsName;
    const statusName = this.status()?.hostName ?? '';
    if (statusName.length > 0) return statusName;
    return this.host()?.name ?? this.strings.raTitle;
  }

  private isRemoteEnabled(): boolean {
    const cfg = this.settings();
    if (cfg !== undefined) return cfg.enabled;
    const st = this.status()?.state ?? 'running';
    return st !== 'stopped' && st !== 'off';
  }

  private isOfficialEnabled(): boolean {
    const cfg = this.settings();
    if (cfg !== undefined) return cfg.officialRelay;
    const st = this.status()?.officialState ?? 'off';
    return st !== 'off' && st !== 'disabled';
  }

  private isOwnConfigured(): boolean {
    const cfg = this.settings();
    if (cfg !== undefined && cfg.ownRelayConfigured) return true;
    return this.status()?.ownRelay.configured === true;
  }

  private isOwnEnabled(): boolean {
    const cfg = this.settings();
    if (cfg !== undefined) return cfg.ownRelayEnabled;
    return this.status()?.ownRelay.enabled === true;
  }

  /** 计算远端主机可发现性（discoverable）的只读状态及对应说明模式。 */
  private discoverableStatus(): HostDiscoverableStatus {
    return resolveHostDiscoverableStatus(
      this.isRemoteEnabled(),
      this.settings()?.discoverable ?? true,
      this.isOfficialEnabled(),
      this.isOwnConfigured(),
      this.isOwnEnabled(),
    );
  }

  private discoverableValueLabel(): string {
    const st = this.discoverableStatus();
    if (!st.active) return this.strings.raDiscoverableInactive;
    return st.enabled ? this.strings.raDiscoverableOn : this.strings.raDiscoverableOff;
  }

  private discoverableValueColor(): string {
    const st = this.discoverableStatus();
    return st.active && st.enabled ? this.palette.success : this.palette.ink3;
  }

  private discoverableNote(): string {
    const st = this.discoverableStatus();
    if (st.mode === 'both') return this.strings.raDiscoverableBothNote;
    if (st.mode === 'official') return this.strings.raDiscoverableOfficialNote;
    if (st.mode === 'own') return this.strings.raDiscoverableOwnNote;
    if (st.mode === 'off') return this.strings.raDiscoverableOffNote;
    return this.strings.raDiscoverableDisabledNote;
  }

  private hostSettings(): HostSettings | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return this.store.hostSettingsByHost[this.hostId];
  }

  private remoteSettingsFull(): HostSettingsRemote | undefined {
    return this.hostSettings()?.remote;
  }

  private activeRouteKind(): string {
    const h = this.host();
    if (h === undefined) return 'unknown';
    if (h.connection === 'direct') return 'direct';
    if (h.connection === 'relay') {
      return h.relayIsOwn === true ? 'own-relay' : 'relay';
    }
    return 'unknown';
  }

  private disconnectContext(): RemoteDisconnectContext {
    return {
      activeRoute: this.activeRouteKind(),
      relayEnabled: this.isOfficialEnabled(),
      ownRelayEnabled: this.isOwnConfigured() && this.isOwnEnabled(),
      directEnabled: this.remoteSettingsFull()?.direct ?? true,
    };
  }

  private guardReasonBody(guard: RemoteDisconnectGuard): string {
    const copy = providersThemesStrings(this.strings.language);
    switch (guard.reasonKey) {
      case 'disable_remote': return copy.remoteGuardDisableRemote;
      case 'disable_active_relay': return copy.remoteGuardDisableRelay;
      case 'disable_active_own_relay': return copy.remoteGuardDisableOwnRelay;
      case 'disable_active_direct': return copy.remoteGuardDisableDirect;
      case 'change_active_port': return copy.remoteGuardChangePort;
      case 'reset_remote': return copy.remoteGuardReset;
      case 'remove_this_device': return copy.remoteGuardRemoveThisDevice;
      default: return copy.remoteGuardTitle;
    }
  }

  private requestGuardedAction(action: RemoteDisconnectAction, portValue: number | null = null): void {
    const guard = evaluateRemoteDisconnectGuard(action, this.disconnectContext());
    if (guard.requiresConfirm) {
      this.pendingDisconnectGuard = guard;
      this.pendingDisconnectAction = action;
      this.pendingPortValue = portValue;
      return;
    }
    void this.executeGuardedAction(action, portValue);
  }

  private async executeGuardedAction(action: RemoteDisconnectAction, portValue: number | null): Promise<void> {
    if (action === 'disable_remote') {
      const p: RemoteSettingsPatch = { enabled: false };
      await this.applyRemotePatch(p);
      return;
    }
    if (action === 'disable_official_relay') {
      const p: RemoteSettingsPatch = { relay: false };
      await this.applyRemotePatch(p);
      return;
    }
    if (action === 'disable_own_relay') {
      const p: RemoteSettingsPatch = { ownRelayEnabled: false };
      await this.applyRemotePatch(p);
      return;
    }
    if (action === 'disable_direct') {
      await this.applyHostRemotePatch({ direct: false });
      return;
    }
    if (action === 'change_direct_port' && portValue !== null) {
      await this.applyHostRemotePatch({ directPort: portValue });
      return;
    }
    if (action === 'reset_remote') {
      this.savingToggle = true;
      try {
        await this.store.requestHost(this.hostId, 'remote.reset', null);
        this.onBack();
      } catch (error) {
        this.errorNotice = error instanceof Error && error.message.length > 0
          ? error.message
          : this.strings.raActionFailed;
      } finally {
        this.savingToggle = false;
      }
    }
  }

  private async applyHostRemotePatch(patch: HostSettingsRemotePatch): Promise<void> {
    this.savingToggle = true;
    this.errorNotice = '';
    this.infoNotice = '';
    try {
      await this.store.updateHostSettingsPatch(this.hostId, { remote: patch });
      await this.refresh();
    } catch (error) {
      if (isPolicyReadOnlyError(error as Object)) {
        this.infoNotice = this.strings.raHostReadOnlyNote;
      } else {
        this.errorNotice = error instanceof Error && error.message.length > 0
          ? error.message
          : this.strings.raActionFailed;
      }
    } finally {
      this.savingToggle = false;
    }
  }

  private async scanLoopbackPorts(): Promise<void> {
    if (this.scanningPorts) return;
    this.scanningPorts = true;
    try {
      const raw = await this.store.requestHost(this.hostId, 'forwards.listPorts', null);
      this.scannedPorts = parseDiscoveredPorts(raw);
    } catch {
      this.scannedPorts = [];
    } finally {
      this.scanningPorts = false;
    }
  }

  private async disconnectAllForwards(): Promise<void> {
    try {
      await this.store.requestHost(this.hostId, 'forwards.disconnectAll', null);
      await this.refresh();
    } catch {
      this.errorNotice = this.strings.raActionFailed;
    }
  }

  private async refresh(): Promise<void> {
    if (this.loading) return;
    this.loading = true;
    this.errorNotice = '';
    try {
      await this.store.loadHostRemoteAccess(this.hostId);
      await this.store.loadHostAdminCore(this.hostId).catch((): void => {});
      const portVal = this.remoteSettingsFull()?.directPort ?? 0;
      this.directPortDraft = portVal > 0 ? String(portVal) : '';
      try {
        const fwdRaw = await this.store.requestHost(this.hostId, 'forwards.status', null);
        this.forwardsStatus = parseUserForwardsStatus(fwdRaw);
      } catch {
        // Optional RPC on older hosts.
      }
    } catch {
      this.errorNotice = this.strings.raLoadFailed;
    } finally {
      this.loading = false;
    }
  }

  private async applyRemotePatch(patch: RemoteSettingsPatch): Promise<void> {
    this.savingToggle = true;
    this.errorNotice = '';
    this.infoNotice = '';
    try {
      await this.store.updateHostRemoteSettings(this.hostId, patch);
    } catch (error) {
      if (isPolicyReadOnlyError(error as Object)) {
        this.infoNotice = this.strings.raHostReadOnlyNote;
      } else {
        this.errorNotice = error instanceof Error && error.message.length > 0
          ? error.message
          : this.strings.raActionFailed;
      }
      await this.store.loadHostRemoteAccess(this.hostId).catch((): void => {});
    } finally {
      this.savingToggle = false;
    }
  }

  private handleRelayToggle(target: RelayDisableTarget, nextOn: boolean): void {
    if (this.savingToggle) return;
    if (nextOn) {
      const patch: RemoteSettingsPatch = target === 'official'
        ? { relay: true }
        : { ownRelayEnabled: true };
      void this.applyRemotePatch(patch);
      return;
    }
    const warning = evaluateRelayDisableWarning({
      officialEnabled: this.isOfficialEnabled(),
      ownEnabled: this.isOwnEnabled(),
      target,
      devices: this.status()?.devices ?? [],
    });
    if (warning.kind !== 'none') {
      this.pendingDisableWarning = warning;
      return;
    }
    const guardAction: RemoteDisconnectAction = target === 'official'
      ? 'disable_official_relay'
      : 'disable_own_relay';
    this.requestGuardedAction(guardAction);
  }

  private confirmRelayDisable(): void {
    const warning = this.pendingDisableWarning;
    this.pendingDisableWarning = null;
    if (warning === null || warning.target === undefined) {
      return;
    }
    const patch: RemoteSettingsPatch = warning.target === 'official'
      ? { relay: false }
      : { ownRelayEnabled: false };
    void this.applyRemotePatch(patch);
  }

  private async handleProbeOfficial(): Promise<void> {
    if (this.probing) return;
    this.probing = true;
    this.errorNotice = '';
    try {
      await this.store.measureHostRemoteRelays(this.hostId);
    } catch {
      this.errorNotice = this.strings.raActionFailed;
    } finally {
      this.probing = false;
    }
  }

  private async handleRetryOwn(): Promise<void> {
    if (this.retryingOwn) return;
    this.retryingOwn = true;
    this.errorNotice = '';
    try {
      await this.store.retryHostRemoteRelay(this.hostId);
    } catch {
      this.errorNotice = this.strings.raActionFailed;
    } finally {
      this.retryingOwn = false;
    }
  }

  private async saveHostName(): Promise<void> {
    const trimmed = this.hostNameDraft.trim();
    if (trimmed.length === 0 || this.savingHostName) return;
    this.savingHostName = true;
    this.errorNotice = '';
    try {
      const namePatch: RemoteSettingsPatch = { name: trimmed };
      await this.store.updateHostRemoteSettings(this.hostId, namePatch);
      this.editingHostName = false;
    } catch (error) {
      this.errorNotice = error instanceof Error && error.message.length > 0
        ? error.message
        : this.strings.raActionFailed;
    } finally {
      this.savingHostName = false;
    }
  }

  private async confirmRevokeDevice(): Promise<void> {
    const target = this.revokeTarget;
    if (target === null || this.revoking) return;
    this.revoking = true;
    this.errorNotice = '';
    try {
      const removedSelf = await this.store.removeHostPairedDevice(this.hostId, target.id);
      this.revokeTarget = null;
      if (removedSelf) {
        await this.store.removeHost(this.hostId);
        this.onBack();
      }
    } catch (error) {
      this.revokeTarget = null;
      this.errorNotice = error instanceof Error && error.message.length > 0
        ? error.message
        : this.strings.raActionFailed;
    } finally {
      this.revoking = false;
    }
  }

  private warningTitle(warning: RelayDisableWarning): string {
    return warning.kind === 'offline_dual_relay'
      ? this.strings.raOfflineWarnTitle
      : this.strings.raNoRelayWarnTitle;
  }

  private warningBody(warning: RelayDisableWarning): string {
    if (warning.kind === 'offline_dual_relay') {
      const sep = this.strings.language === 'zh-CN' ? '、' : ', ';
      const names = warning.offlineDevices.slice(0, 3).map((d: RemotePairedDevice): string => d.name).join(sep);
      const template = warning.target === 'own'
        ? this.strings.raOfflineWarnOwnBody
        : this.strings.raOfflineWarnOfficialBody;
      return template
        .replace('{count}', String(warning.offlineDevices.length))
        .replace('{names}', names);
    }
    return this.strings.raNoRelayWarnBody.replace('{count}', String(warning.deviceCount));
  }

  private officialStatusDotColor(): string {
    const st = this.status()?.officialState ?? 'off';
    if (!this.isOfficialEnabled()) return this.palette.faint;
    if (st === 'connected' || st === 'ready' || st === 'running') return this.palette.online;
    if (st === 'error' || st === 'unreachable' || st === 'failed' || st === 'refused' || st === 'retrying') {
      return this.palette.danger;
    }
    return this.palette.warning;
  }

  private ownStatusDotColor(): string {
    const own = this.status()?.ownRelay;
    if (!this.isOwnConfigured() || !this.isOwnEnabled()) return this.palette.faint;
    if (own?.state === 'connected' || own?.state === 'ready' || own?.state === 'running') return this.palette.online;
    if (own?.state === 'error' || own?.state === 'unreachable' || own?.state === 'failed' ||
      own?.state === 'refused' || own?.state === 'retrying' ||
      (own?.error !== undefined && own.error.length > 0)) {
      return this.palette.danger;
    }
    return this.palette.warning;
  }

  private regionDotColor(region: RemoteOfficialRegionItem): string {
    if (region.active) return this.palette.online;
    if (region.state === 'connecting' || region.state === 'conflict') return this.palette.warning;
    if (region.state === 'retrying' || region.state === 'refused' ||
      region.state === 'error' || region.state === 'unreachable' || region.state === 'failed') {
      return this.palette.danger;
    }
    return this.palette.faint;
  }

  private regionStatusLabel(region: RemoteOfficialRegionItem): string {
    let base = this.strings.raRegionStandby;
    if (region.active) {
      base = this.strings.raRegionOnline;
    } else if (region.state === 'connecting' || region.state === 'conflict') {
      base = this.strings.connReconnecting;
    } else if (region.state === 'retrying' || region.state === 'refused' ||
      region.state === 'error' || region.state === 'unreachable' || region.state === 'failed') {
      base = this.strings.connStatusUnreachable;
    }
    return region.rtt !== null ? `${base} · ${region.rtt} ms` : base;
  }

  @Styles
  groupCard() {
    .width('100%')
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .clip(true)
  }

  @Builder
  private SectionTitle(label: string) {
    Text(label)
      .fontSize(scaledFont(KettuType.section.size, this.store.textSizeIndex))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.palette.ink3)
      .padding({ left: 10, right: 10, bottom: 6 })
      .width('100%');
  }

  build() {
    Stack() {
      Column({ space: 0 }) {
        PageTitleBar({
          title: this.strings.raTitle,
          backLabel: this.strings.back,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          menu: {
            value: [{
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: this.strings.acctRefresh,
                action: () => {
                  void this.refresh();
                },
              },
            }],
          },
          onBack: () => this.onBack(),
        });

        Scroll() {
          Column({ space: 18 }) {
            // Host header summary card
            if (this.host() !== undefined) {
              Row({ space: 12 }) {
                HostMarkTile({
                  platform: this.host()!.platform,
                  palette: this.palette,
                  tileSize: 44,
                  tileRadius: 12,
                  iconSize: 22,
                  raised: true,
                });
                Column({ space: 2 }) {
                  Text(this.displayHostName())
                    .fontSize(scaledFont(17, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text(this.status()?.isDaemon === true ? this.strings.raAlwaysOn :
                    (this.isRemoteEnabled() ? this.strings.raStatusRunning : this.strings.raStatusStopped))
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontColor(this.isRemoteEnabled() ? this.palette.success : this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);

                if (this.loading || this.savingToggle) {
                  TurnDots({
                    color: this.palette.control,
                    dotGridSize: 16,
                    reduceMotion: this.store.reduceMotion,
                  });
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 })
              .groupCard();
            }

            if (this.infoNotice.length > 0) {
              Row({ space: 9 }) {
                KettuIcon({ icon: 'info', iconSize: 16, tint: this.palette.control });
                Text(this.infoNotice)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .lineHeight(scaledFont(18.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .layoutWeight(1);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .backgroundColor(this.palette.controlTint)
              .borderRadius(14);
            }

            if (this.errorNotice.length > 0) {
              Row({ space: 9 }) {
                KettuIcon({ icon: 'alert', iconSize: 16, tint: this.palette.dangerStrong });
                Text(this.errorNotice)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .lineHeight(scaledFont(18.5, this.store.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .layoutWeight(1);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .backgroundColor(this.palette.dangerTint)
              .borderRadius(14)
              .border({ width: 0.5, color: this.palette.dangerBorder });
            }

            // Host status & name section
            Column({ space: 0 }) {
              this.SectionTitle(this.strings.raStatusSection);
              Column() {
                Row({ space: 12 }) {
                  Text(this.strings.raEnabledTitle)
                    .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .layoutWeight(1);
                  if (this.status()?.isDaemon === true) {
                    Text(this.strings.raAlwaysOn)
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  } else {
                    Toggle({ type: ToggleType.Switch, isOn: this.isRemoteEnabled() })
                      .selectedColor(this.palette.switchOn)
                      .enabled(!this.savingToggle)
                      .onChange((on: boolean) => {
                        if (on !== this.isRemoteEnabled()) {
                          if (!on) {
                            this.requestGuardedAction('disable_remote');
                          } else {
                            const enabledPatch: RemoteSettingsPatch = { enabled: true };
                            void this.applyRemotePatch(enabledPatch);
                          }
                        }
                      });
                  }
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 12, bottom: 12 });

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

                Row({ space: 12 }) {
                  Text(this.strings.raHostNameLabel)
                    .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink);
                  Blank();
                  Text(this.displayHostName())
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '55%' });
                  KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 })
                .stateStyles({
                  pressed: { .backgroundColor(this.palette.hover) },
                  normal: { .backgroundColor(Color.Transparent) },
                })
                .onClick(() => {
                  this.hostNameDraft = this.displayHostName();
                  this.editingHostName = true;
                });
              }
              .groupCard();
            }
            .width('100%');

            // Relays section: Official Kettu relay (D2 read-only automatic regions) + Own relay
            Column({ space: 0 }) {
              this.SectionTitle(this.strings.raRelaysSection);
              Column({ space: 0 }) {
                // Official relay row
                Row({ space: 12 }) {
                  Column()
                    .width(8)
                    .height(8)
                    .borderRadius(4)
                    .backgroundColor(this.officialStatusDotColor());
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text(this.strings.raOfficialRelayTitle)
                        .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink);
                      if (this.activeRouteKind() === 'relay') {
                        Text(providersThemesStrings(this.strings.language).remoteUsedByThisDevice)
                          .fontSize(scaledFont(10.5, this.store.textSizeIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.control)
                          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                          .borderRadius(999)
                          .backgroundColor(this.palette.primaryBg);
                      }
                    }
                    Text(this.strings.raOfficialAutoNote)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(2);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);

                  Toggle({ type: ToggleType.Switch, isOn: this.isOfficialEnabled() })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      if (on !== this.isOfficialEnabled()) {
                        this.handleRelayToggle('official', on);
                      }
                    });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 10 });

                // Read-only automatic official regions toolbar: expand toggle + Probe action (TurnDots)
                if (this.isOfficialEnabled()) {
                  Row({ space: 10 }) {
                    Row({ space: 5 }) {
                      Text(this.regionsExpanded
                        ? this.strings.raRegionsCollapse
                        : this.strings.raRegionsExpand.replace('%d', String(this.status()?.officialRegions.length ?? 0)))
                        .fontSize(scaledFont(13, this.store.textSizeIndex))
                        .fontColor(this.palette.ink2);
                      KettuIcon({
                        icon: this.regionsExpanded ? 'chevron-up' : 'chevron-down',
                        iconSize: 13,
                        tint: this.palette.ink3,
                      });
                    }
                    .padding({ top: 4, bottom: 4 })
                    .onClick(() => {
                      this.regionsExpanded = !this.regionsExpanded;
                    });

                    Blank();

                    Row({ space: 5 }) {
                      if (this.probing) {
                        TurnDots({
                          color: this.palette.control,
                          dotGridSize: 12,
                          reduceMotion: this.store.reduceMotion,
                        });
                      } else {
                        KettuIcon({ icon: 'refresh', iconSize: 13, tint: this.palette.control });
                      }
                      Text(this.probing ? this.strings.raProbing : this.strings.raProbeSpeed)
                        .fontSize(scaledFont(13, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.probing ? this.palette.disabled : this.palette.control);
                    }
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                    .backgroundColor(this.palette.subtle)
                    .borderRadius(999)
                    .enabled(!this.probing)
                    .onClick(() => {
                      void this.handleProbeOfficial();
                    });
                  }
                  .width('100%')
                  .padding({ left: 34, right: 14, top: 2, bottom: 12 });

                  if (this.regionsExpanded) {
                    Column({ space: 0 }) {
                      if ((this.status()?.officialRegions.length ?? 0) === 0) {
                        Text(this.strings.raNoRegions)
                          .fontSize(scaledFont(13, this.store.textSizeIndex))
                          .fontColor(this.palette.ink3)
                          .padding({ left: 34, right: 14, top: 4, bottom: 12 })
                          .width('100%');
                      } else {
                        ForEach(this.status()?.officialRegions ?? [], (region: RemoteOfficialRegionItem) => {
                          Row({ space: 10 }) {
                            Column()
                              .width(6)
                              .height(6)
                              .borderRadius(3)
                              .backgroundColor(this.regionDotColor(region));
                            Text(region.label)
                              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                              .fontColor(this.palette.ink)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                              .layoutWeight(1);
                            Text(this.regionStatusLabel(region))
                              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                              .fontFamily(region.rtt !== null ? MONO_FONT_FAMILY : undefined)
                              .fontColor(this.palette.ink3);
                          }
                          .width('100%')
                          .padding({ left: 34, right: 14, top: 6, bottom: 6 });
                        }, (region: RemoteOfficialRegionItem) => `${region.id}/${region.label}/${region.state}/${region.rtt ?? ''}`);
                      }
                    }
                    .width('100%')
                    .padding({ bottom: 6 });
                  }
                }

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

                // Own relay row
                Column({ space: 8 }) {
                  Row({ space: 12 }) {
                    Column()
                      .width(8)
                      .height(8)
                      .borderRadius(4)
                      .backgroundColor(this.ownStatusDotColor());
                    Column({ space: 2 }) {
                      Row({ space: 6 }) {
                        Text(this.strings.raOwnRelayTitle)
                          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink);
                        if (this.activeRouteKind() === 'own-relay') {
                          Text(providersThemesStrings(this.strings.language).remoteUsedByThisDevice)
                            .fontSize(scaledFont(10.5, this.store.textSizeIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.palette.control)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(999)
                            .backgroundColor(this.palette.primaryBg);
                        }
                        if (this.status()?.ownRelay.pinned === true) {
                          Text(this.strings.raOwnCertPinned)
                            .fontSize(scaledFont(11, this.store.textSizeIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.palette.success)
                            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                            .backgroundColor(this.palette.successTint)
                            .borderRadius(999);
                        }
                      }
                      .alignItems(VerticalAlign.Center);

                      Text(this.isOwnConfigured()
                        ? ((this.status()?.ownRelay.label ?? '') +
                          (this.status()?.ownRelay.rtt !== null && this.status()?.ownRelay.rtt !== undefined
                            ? ` · ${this.status()!.ownRelay.rtt} ms` : ''))
                        : this.strings.raOwnNotConfigured)
                        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                        .fontFamily(this.isOwnConfigured() ? MONO_FONT_FAMILY : undefined)
                        .fontColor(this.palette.ink3)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis });
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1);

                    if (this.isOwnConfigured()) {
                      Toggle({ type: ToggleType.Switch, isOn: this.isOwnEnabled() })
                        .selectedColor(this.palette.switchOn)
                        .enabled(!this.savingToggle)
                        .onChange((on: boolean) => {
                          if (on !== this.isOwnEnabled()) {
                            this.handleRelayToggle('own', on);
                          }
                        });
                    }
                  }
                  .width('100%');

                  if (this.isOwnConfigured() && (this.status()?.ownRelay.keyTail.length ?? 0) > 0) {
                    Row({ space: 8 }) {
                      Text(this.strings.raOwnKeyLabel)
                        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3);
                      Text(`krk_••••${this.status()!.ownRelay.keyTail}`)
                        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                        .fontFamily(MONO_FONT_FAMILY)
                        .fontColor(this.palette.ink2);
                      Blank();
                      if (this.isOwnEnabled()) {
                        Row({ space: 5 }) {
                          if (this.retryingOwn) {
                            TurnDots({
                              color: this.palette.control,
                              dotGridSize: 11,
                              reduceMotion: this.store.reduceMotion,
                            });
                          }
                          Text(this.strings.raRetryRelay)
                            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.retryingOwn ? this.palette.disabled : this.palette.control);
                        }
                        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                        .backgroundColor(this.palette.subtle)
                        .borderRadius(8)
                        .enabled(!this.retryingOwn)
                        .onClick(() => {
                          void this.handleRetryOwn();
                        });
                      }
                    }
                    .width('100%')
                    .padding({ left: 20 });
                  }
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 });

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

                // Read-only discoverable indicator (can only be changed locally on the host computer)
                Column({ space: 4 }) {
                  Row({ space: 12 }) {
                    Column()
                      .width(8)
                      .height(8)
                      .borderRadius(4)
                      .backgroundColor(
                        this.discoverableStatus().active && this.discoverableStatus().enabled
                          ? this.palette.online
                          : this.palette.faint,
                      );
                    Text(this.strings.raDiscoverableLabel)
                      .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .layoutWeight(1);
                    Text(this.discoverableValueLabel())
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.discoverableValueColor());
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center);

                  Text(this.discoverableNote())
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .lineHeight(scaledFont(18, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .padding({ left: 20 })
                    .width('100%');
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 });

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

                Row({ space: 12 }) {
                  Column({ space: 2 }) {
                    Text(providersThemesStrings(this.strings.language).remoteAllowTerminal)
                      .fontSize(scaledFont(15, this.store.textSizeIndex))
                      .fontColor(this.palette.ink);
                    Text(providersThemesStrings(this.strings.language).remoteAllowTerminalSub)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                  Toggle({ type: ToggleType.Switch, isOn: this.remoteSettingsFull()?.terminal !== false })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      if (on !== (this.remoteSettingsFull()?.terminal !== false)) {
                        void this.applyHostRemotePatch({ terminal: on });
                      }
                    });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 12, bottom: 12 });

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

                Row({ space: 12 }) {
                  Column({ space: 2 }) {
                    Text(providersThemesStrings(this.strings.language).remotePreventSleep)
                      .fontSize(scaledFont(15, this.store.textSizeIndex))
                      .fontColor(this.palette.ink);
                    Text(providersThemesStrings(this.strings.language).remotePreventSleepSub)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                  Toggle({ type: ToggleType.Switch, isOn: this.remoteSettingsFull()?.preventSleep === true })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      if (on !== (this.remoteSettingsFull()?.preventSleep === true)) {
                        void this.applyHostRemotePatch({ preventSleep: on });
                      }
                    });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 12, bottom: 12 });
              }
              .groupCard();
            }
            .width('100%');

            // Owner-editable Local network direct connections section (D2)
            Column({ space: 0 }) {
              this.SectionTitle(providersThemesStrings(this.strings.language).remoteDirectSection);
              Column({ space: 10 }) {
                Row({ space: 10 }) {
                  Row({ space: 6 }) {
                    Text(providersThemesStrings(this.strings.language).remoteDirectToggle)
                      .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink);
                    if (this.activeRouteKind() === 'direct') {
                      Text(providersThemesStrings(this.strings.language).remoteUsedByThisDevice)
                        .fontSize(scaledFont(10.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.control)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(999)
                        .backgroundColor(this.palette.primaryBg);
                    }
                  }
                  .layoutWeight(1);

                  Toggle({ type: ToggleType.Switch, isOn: this.remoteSettingsFull()?.direct !== false })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      const cur = this.remoteSettingsFull()?.direct !== false;
                      if (on !== cur) {
                        if (!on) this.requestGuardedAction('disable_direct');
                        else void this.applyHostRemotePatch({ direct: true });
                      }
                    });
                }
                .width('100%');

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5);

                Row({ space: 10 }) {
                  Text(providersThemesStrings(this.strings.language).remoteLanWebToggle)
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .layoutWeight(1);
                  Toggle({ type: ToggleType.Switch, isOn: this.remoteSettingsFull()?.lan === true })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      if (on !== (this.remoteSettingsFull()?.lan === true)) {
                        void this.applyHostRemotePatch({ lan: on });
                      }
                    });
                }
                .width('100%');

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5);

                // Editable TCP Port (1024-65535 or 0 auto) with disconnect guard when direct
                Column({ space: 6 }) {
                  Text(providersThemesStrings(this.strings.language).remoteDirectPortLabel)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .width('100%');
                  Row({ space: 8 }) {
                    TextInput({ text: this.directPortDraft, placeholder: '0 (auto)' })
                      .type(InputType.Number)
                      .height(38)
                      .layoutWeight(1)
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink)
                      .backgroundColor(this.palette.subtle)
                      .borderRadius(10)
                      .onChange((v: string) => {
                        this.directPortDraft = v;
                        this.directPortError = '';
                      });
                    Button(providersThemesStrings(this.strings.language).save)
                      .height(38)
                      .padding({ left: 14, right: 14 })
                      .borderRadius(10)
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor('#FFFFFF')
                      .backgroundColor(this.palette.control)
                      .onClick(() => {
                        const raw = this.directPortDraft.trim();
                        const numVal = raw.length === 0 ? 0 : Number(raw);
                        if (!Number.isFinite(numVal) || (numVal !== 0 && (numVal < 1024 || numVal > 65535))) {
                          this.directPortError = providersThemesStrings(this.strings.language).remoteDirectPortInvalid;
                          return;
                        }
                        this.directPortError = '';
                        this.requestGuardedAction('change_direct_port', Math.round(numVal));
                      });
                  }
                  .width('100%');
                  if (this.directPortError.length > 0) {
                    Text(this.directPortError)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.danger)
                      .width('100%');
                  }
                }
                .width('100%');

                if ((this.status()?.directAddresses.length ?? 0) > 0) {
                  Text(this.status()!.directAddresses.join(' · '))
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink3)
                    .width('100%');
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 })
              .groupCard();
            }
            .width('100%');

            // Port Tunnels & File Inbox owner-editable section (D2)
            Column({ space: 0 }) {
              this.SectionTitle(providersThemesStrings(this.strings.language).remoteForwardsSection);
              Column({ space: 10 }) {
                Row() {
                  Text(providersThemesStrings(this.strings.language).remoteAllowForwards)
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .layoutWeight(1);
                  Toggle({
                    type: ToggleType.Switch,
                    isOn: this.remoteSettingsFull()?.allowUserForwards ?? this.forwardsStatus?.allowUserForwards ?? true,
                  })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      void this.applyHostRemotePatch({ allowUserForwards: on });
                    });
                }
                .width('100%');

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5);

                Row() {
                  Text(providersThemesStrings(this.strings.language).remoteAllowLanForwards)
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .layoutWeight(1);
                  Toggle({
                    type: ToggleType.Switch,
                    isOn: this.remoteSettingsFull()?.allowLanForwards ?? this.forwardsStatus?.allowLanForwards ?? false,
                  })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      void this.applyHostRemotePatch({ allowLanForwards: on });
                    });
                }
                .width('100%');

                Divider().color(this.palette.lineSubtle).strokeWidth(0.5);

                Row() {
                  Text(providersThemesStrings(this.strings.language).remoteInboxRequireConfirm)
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .layoutWeight(1);
                  Toggle({
                    type: ToggleType.Switch,
                    isOn: this.remoteSettingsFull()?.inbox?.requireConfirm === true,
                  })
                    .selectedColor(this.palette.switchOn)
                    .enabled(!this.savingToggle)
                    .onChange((on: boolean) => {
                      void this.applyHostRemotePatch({ inboxRequireConfirm: on });
                    });
                }
                .width('100%');

                Row({ space: 8 }) {
                  Button() {
                    if (this.scanningPorts) {
                      TurnDots({ phase: 'search', color: this.palette.control, dotGridSize: 13 });
                    } else {
                      Text(providersThemesStrings(this.strings.language).remoteScanPorts)
                        .fontSize(scaledFont(13, this.store.textSizeIndex))
                        .fontColor(this.palette.control);
                    }
                  }
                  .height(34)
                  .padding({ left: 12, right: 12 })
                  .borderRadius(999)
                  .backgroundColor(this.palette.primaryBg)
                  .onClick(() => { void this.scanLoopbackPorts(); });

                  if ((this.forwardsStatus?.active.length ?? 0) > 0) {
                    Button(providersThemesStrings(this.strings.language).remoteDisconnectAll)
                      .height(34)
                      .padding({ left: 12, right: 12 })
                      .borderRadius(999)
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(this.palette.danger)
                      .backgroundColor(this.palette.dangerTint)
                      .onClick(() => { void this.disconnectAllForwards(); });
                  }
                }
                .width('100%');

                if (this.scannedPorts.length > 0) {
                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(this.scannedPorts, (p: DiscoveredLoopbackPort) => {
                      Text(`${p.host}:${p.port}${p.label !== undefined ? ` (${p.label})` : ''}`)
                        .fontSize(scaledFont(12, this.store.textSizeIndex))
                        .fontFamily(MONO_FONT_FAMILY)
                        .fontColor(this.palette.ink2)
                        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                        .borderRadius(8)
                        .backgroundColor(this.palette.subtle)
                        .margin({ right: 6, bottom: 6 });
                    }, (p: DiscoveredLoopbackPort) => `${p.host}:${p.port}`);
                  }
                  .width('100%');
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 })
              .groupCard();
            }
            .width('100%');

            // Paired devices section
            Column({ space: 0 }) {
              this.SectionTitle(this.strings.raDevicesSection);
              Column() {
                if ((this.status()?.devices.length ?? 0) === 0) {
                  Text(this.strings.raNoDevices)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
                    .width('100%');
                } else {
                  ForEach(this.status()?.devices ?? [], (device: RemotePairedDevice, index: number) => {
                    if (index > 0) {
                      Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
                    }
                    Row({ space: 12 }) {
                      Stack() {
                        KettuIcon({
                          icon: device.kind === 'desktop' ? 'computer' : 'phone',
                          iconSize: 19,
                          tint: device.online ? this.palette.iconInk : this.palette.faint,
                        });
                      }
                      .width(24);

                      Column({ space: 2 }) {
                        Row({ space: 6 }) {
                          Text(device.name)
                            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.palette.ink)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .flexShrink(1);
                          if (device.isCurrent) {
                            Text(this.strings.raDeviceThis)
                              .fontSize(scaledFont(11, this.store.textSizeIndex))
                              .fontWeight(FontWeight.Medium)
                              .fontColor(this.palette.primaryInk)
                              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                              .backgroundColor(this.palette.primaryBg)
                              .borderRadius(999);
                          }
                        }
                        .alignItems(VerticalAlign.Center);

                        Row({ space: 6 }) {
                          Column()
                            .width(7)
                            .height(7)
                            .borderRadius(4)
                            .backgroundColor(device.online ? this.palette.online : this.palette.faint);
                          Text(friendlyDeviceOs(device.platform, device.kind).length > 0
                            ? `${device.online ? this.strings.raDeviceOnline : this.strings.raDeviceOffline} · ${friendlyDeviceOs(device.platform, device.kind)}`
                            : (device.online ? this.strings.raDeviceOnline : this.strings.raDeviceOffline))
                            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                            .fontColor(this.palette.ink3)
                            .maxLines(1);
                        }
                        .alignItems(VerticalAlign.Center);
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);

                      Text(this.strings.raDeviceRevoke)
                        .fontSize(scaledFont(13, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.dangerStrong)
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .backgroundColor(this.palette.dangerTint)
                        .borderRadius(8)
                        .onClick(() => {
                          this.revokeTarget = device;
                        });
                    }
                    .width('100%')
                    .padding({ left: 14, right: 14, top: 12, bottom: 12 });
                  }, (device: RemotePairedDevice) => `${device.id}/${device.name}/${device.online}/${device.isCurrent}`);
                }
              }
              .groupCard();

              Text(this.strings.hostOneWayNote.replace(/\{host\}/g, this.displayHostName()))
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .lineHeight(scaledFont(17, this.store.textSizeIndex))
                .fontColor(this.palette.faint)
                .textAlign(TextAlign.Center)
                .padding({ left: 12, right: 12, top: 10 })
                .width('100%');
            }
            .width('100%');

            // Destructive Reset Remote Access (guarded with D2 disconnect safety confirmation)
            Button(providersThemesStrings(this.strings.language).remoteResetBtn)
              .width('100%')
              .height(44)
              .borderRadius(14)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.dangerStrong)
              .backgroundColor(this.palette.dangerTint)
              .border({ width: 0.5, color: this.palette.dangerBorder })
              .onClick(() => {
                this.requestGuardedAction('reset_remote');
              });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 36 + this.bottomInset });
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      }
      .width('100%')
      .height('100%');

      if (this.pendingDisableWarning !== null) {
        this.RelayDisableWarningDialog(this.pendingDisableWarning);
      }

      if (this.pendingDisconnectGuard !== null && this.pendingDisconnectAction !== null) {
        this.DisconnectGuardDialog(this.pendingDisconnectGuard, this.pendingDisconnectAction);
      }

      if (this.revokeTarget !== null) {
        this.RevokeConfirmDialog(this.revokeTarget);
      }

      if (this.editingHostName) {
        this.RenameHostDialog();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }

  @Builder
  private DisconnectGuardDialog(guard: RemoteDisconnectGuard, action: RemoteDisconnectAction) {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          this.pendingDisconnectGuard = null;
          this.pendingDisconnectAction = null;
          this.pendingPortValue = null;
        });

      Column({ space: 12 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'alert', iconSize: 20, tint: guard.severe ? this.palette.dangerStrong : this.palette.warning });
          Text(providersThemesStrings(this.strings.language).remoteGuardTitle)
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink)
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Text(this.guardReasonBody(guard))
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(20, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');

        Row({ space: 6 }) {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 14, right: 14, top: 9, bottom: 9 })
            .borderRadius(10)
            .onClick(() => {
              this.pendingDisconnectGuard = null;
              this.pendingDisconnectAction = null;
              this.pendingPortValue = null;
            });
          Text(providersThemesStrings(this.strings.language).remoteGuardConfirmBtn)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .padding({ left: 14, right: 10, top: 9, bottom: 9 })
            .borderRadius(10)
            .onClick(() => {
              const chosen = action;
              const portVal = this.pendingPortValue;
              this.pendingDisconnectGuard = null;
              this.pendingDisconnectAction = null;
              this.pendingPortValue = null;
              void this.executeGuardedAction(chosen, portVal);
            });
        }
        .width('100%');
      }
      .width('88%')
      .constraintSize({ maxWidth: 360 })
      .padding({ left: 20, right: 20, top: 20, bottom: 14 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {});
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private RelayDisableWarningDialog(warning: RelayDisableWarning) {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          this.pendingDisableWarning = null;
        });

      Column({ space: 12 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'alert', iconSize: 20, tint: this.palette.warning });
          Text(this.warningTitle(warning))
            .fontSize(scaledFont(17.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink)
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Text(this.warningBody(warning))
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(20, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');

        Row({ space: 6 }) {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 14, right: 14, top: 9, bottom: 9 })
            .borderRadius(10)
            .onClick(() => {
              this.pendingDisableWarning = null;
            });
          Text(this.strings.raWarnContinue)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .padding({ left: 14, right: 10, top: 9, bottom: 9 })
            .borderRadius(10)
            .onClick(() => {
              this.confirmRelayDisable();
            });
        }
        .width('100%');
      }
      .width('88%')
      .constraintSize({ maxWidth: 360 })
      .padding({ left: 20, right: 20, top: 20, bottom: 14 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {});
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private RevokeConfirmDialog(device: RemotePairedDevice) {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          if (!this.revoking) this.revokeTarget = null;
        });

      Column({ space: 10 }) {
        Text(this.strings.raRevokeConfirmTitle.replace('%s', device.name))
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .width('100%');
        Text(device.isCurrent ? this.strings.raRevokeSelfBody : this.strings.raRevokeConfirmBody)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(20, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');
        Row({ space: 6 }) {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 14, right: 14, top: 9, bottom: 9 })
            .enabled(!this.revoking)
            .onClick(() => {
              this.revokeTarget = null;
            });
          Row({ space: 6 }) {
            if (this.revoking) {
              TurnDots({
                color: this.palette.dangerStrong,
                dotGridSize: 12,
                reduceMotion: this.store.reduceMotion,
              });
            }
            Text(this.strings.raDeviceRevoke)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.dangerStrong);
          }
          .padding({ left: 14, right: 10, top: 9, bottom: 9 })
          .enabled(!this.revoking)
          .onClick(() => {
            void this.confirmRevokeDevice();
          });
        }
        .width('100%');
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 14 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {});
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private RenameHostDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          if (!this.savingHostName) this.editingHostName = false;
        });

      Column({ space: 12 }) {
        Text(this.strings.raHostNameEditTitle)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .width('100%');
        TextInput({ text: this.hostNameDraft })
          .height(44)
          .maxLength(64)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .enabled(!this.savingHostName)
          .onChange((val: string) => {
            this.hostNameDraft = val;
          });
        Row({ space: 6 }) {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 14, right: 14, top: 9, bottom: 9 })
            .enabled(!this.savingHostName)
            .onClick(() => {
              this.editingHostName = false;
            });
          Row({ space: 6 }) {
            if (this.savingHostName) {
              TurnDots({
                color: this.palette.control,
                dotGridSize: 12,
                reduceMotion: this.store.reduceMotion,
              });
            }
            Text(this.strings.actionSave)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.hostNameDraft.trim().length > 0 ? this.palette.control : this.palette.disabled);
          }
          .padding({ left: 14, right: 10, top: 9, bottom: 9 })
          .enabled(!this.savingHostName && this.hostNameDraft.trim().length > 0)
          .onClick(() => {
            void this.saveHostName();
          });
        }
        .width('100%');
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 14 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {});
    }
    .width('100%')
    .height('100%');
  }
}
