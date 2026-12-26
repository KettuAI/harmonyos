// Remote activity of a connected computer: its paired devices, relay readings and what each device
// did in the last 30 days. Pairing codes, relays and the reset are the computer's own, which refuses
// them from a phone, so the page says so instead of offering them.

import {
  sanitizeOfficialRegionLabel,
} from '@kettu/kit';
import type {
  DeviceActivityEntry,
  RemoteAccessStatusData,
  RemoteOfficialRegionItem,
  RemotePairedDevice,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { formatAppActionFailure } from '../state/ActionFeedback';
import type { BotActionError } from '../state/BotActionFeedback';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { platformDisplayName } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { showAppToast } from '../components/ToastOverlay';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct HostRemoteActivityPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State loading: boolean = true;
  @State activity: DeviceActivityEntry[] = [];
  @State regionsExpanded: boolean = false;
  @State probing: boolean = false;
  @State activityFailed: boolean = false;
  @State renamingDeviceId: string = '';
  @State renameDeviceDraft: string = '';

  aboutToAppear(): void {
    void this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    try {
      await this.store.loadHostRemoteAccess(this.hostId);
      this.activity = await this.store.fetchHostDeviceActivity(this.hostId);
      this.activityFailed = false;
    } catch {
      this.activityFailed = true;
    } finally {
      this.loading = false;
    }
  }

  private remoteStatus(): RemoteAccessStatusData | undefined {
    const _rev = this.store.remoteAccessRevision;
    void _rev;
    return this.store.remoteStatusForHost(this.hostId);
  }

  private officialStatusDotColor(): string {
    const st = this.remoteStatus()?.officialState ?? 'off';
    if (st === 'off' || st === 'disabled') return this.palette.faint;
    if (st === 'connected' || st === 'ready' || st === 'running') return this.palette.online;
    if (st === 'error' || st === 'unreachable' || st === 'failed' || st === 'refused' || st === 'retrying') {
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

  private formatTime(ts: number): string {
    if (ts <= 0) return '';
    const d = new Date(ts);
    const mo = d.getMonth() + 1;
    const da = d.getDate();
    const hh = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
    const mm = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
    return `${mo}/${da} ${hh}:${mm}`;
  }

  private activityText(entry: DeviceActivityEntry): string {
    const copy = hostAdminStrings(this.strings.language);
    const title = entry.title.length > 0 ? entry.title : copy.activityUntitled;
    switch (entry.kind) {
      case 'paired': return copy.activityPaired;
      case 'connected': return copy.activityConnected;
      case 'renamed': return copy.activityRenamed.replace('{from}', (): string => entry.from).replace('{to}', (): string => entry.to);
      case 'removed': return copy.activityRemoved;
      case 'session-created': return copy.activitySessionCreated.replace('{title}', (): string => title);
      case 'session-archived': return copy.activitySessionArchived.replace('{title}', (): string => title);
      case 'session-deleted': return copy.activitySessionDeleted.replace('{title}', (): string => title);
      case 'terminal-opened': return copy.activityTerminalOpened;
      case 'terminal-closed': return copy.activityTerminalClosed;
      default: return entry.kind;
    }
  }

  private async saveDeviceName(deviceId: string): Promise<void> {
    const name = this.renameDeviceDraft.trim();
    this.renamingDeviceId = '';
    if (name.length === 0) return;
    try {
      await this.store.renameHostPairedDevice(this.hostId, deviceId, name);
    } catch (error) {
      const reason = error instanceof Error ? error.message : '';
      showAppToast(reason.length > 0 ? reason : this.strings.raActionFailed, '', undefined, 'alert');
    }
  }

  private async runMeasureRelays(): Promise<void> {
    if (this.probing) return;
    this.probing = true;
    try {
      await this.store.measureHostRemoteRelays(this.hostId);
    } catch (error) {
      showAppToast(
        formatAppActionFailure('host_measure_relays', error as BotActionError, this.strings.language),
        '',
        undefined,
        'alert',
        4.5,
      );
    } finally {
      this.probing = false;
    }
  }

  build() {
    Column() {
      PageTitleBar({
        title: hostAdminStrings(this.strings.language).remoteActivityTitle,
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
            }.padding({ top: 32 }).justifyContent(FlexAlign.Center).width('100%');
          } else {
            Text(hostAdminStrings(this.strings.language).remoteOnComputerNote)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .lineHeight(scaledFont(18.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .padding({ left: 4, right: 4 }).width('100%');

            // Paired devices
            if ((this.remoteStatus()?.devices.length ?? 0) > 0) {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).remoteDevicesTitle)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                  .fontColor(this.palette.ink3).padding({ left: 4 });
                Column() {
                  ForEach(this.remoteStatus()?.devices ?? [], (dev: RemotePairedDevice, idx: number) => {
                    Column() {
                      if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                      Column({ space: 6 }) {
                        Row({ space: 8 }) {
                          Column().width(7).height(7).borderRadius(4)
                            .backgroundColor(dev.online ? this.palette.online : this.palette.ink3);
                          Column({ space: 3 }) {
                            Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                              Text(dev.name)
                                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                                .fontWeight(FontWeight.Medium)
                                .fontColor(this.palette.ink)
                                .margin({ right: 6, bottom: 2 });
                              if (dev.isCurrent) {
                                Text(hostAdminStrings(this.strings.language).remoteThisDevice)
                                  .fontSize(scaledFont(11, this.store.textSizeIndex)).fontColor(this.palette.control)
                                  .padding({ left: 6, right: 6, top: 1, bottom: 1 }).borderRadius(8)
                                  .backgroundColor(this.palette.controlTint)
                                  .margin({ bottom: 2 });
                              }
                            }.width('100%');
                            Text(platformDisplayName(dev.platform))
                              .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3)
                              .width('100%');
                          }.alignItems(HorizontalAlign.Start).layoutWeight(1);

                          if (this.renamingDeviceId !== dev.id) {
                            Button(hostAdminStrings(this.strings.language).remoteRenameDevice)
                              .height(28).padding({ left: 8, right: 8 }).borderRadius(10)
                              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                              .fontColor(this.palette.ink2).backgroundColor(this.palette.subtle)
                              .onClick((): void => {
                                this.renamingDeviceId = dev.id;
                                this.renameDeviceDraft = dev.name;
                              });
                          }
                        }.width('100%');

                        if (this.renamingDeviceId === dev.id) {
                          Row({ space: 6 }) {
                            TextInput({ text: this.renameDeviceDraft })
                              .height(34).borderRadius(8).backgroundColor(this.palette.subtle)
                              .fontSize(scaledFont(13, this.store.textSizeIndex)).fontColor(this.palette.ink).layoutWeight(1)
                              .onChange((v: string): void => { this.renameDeviceDraft = v; });
                            Button(hostAdminStrings(this.strings.language).save)
                              .height(34).padding({ left: 10, right: 10 }).borderRadius(8)
                              .fontSize(scaledFont(12, this.store.textSizeIndex))
                              .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                              .onClick((): void => { void this.saveDeviceName(dev.id); });
                          }.width('100%');
                        }
                      }
                      .padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%');
                    }
                  }, (dev: RemotePairedDevice): string => `${dev.id}:${dev.name}:${dev.online}:${dev.isCurrent}`);
                }
                .borderRadius(14).backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line }).width('100%');
              }.alignItems(HorizontalAlign.Start).width('100%');
            }

            // Official Kettu relay status & automatic regions + Connection tools
            Column({ space: 8 }) {
              Text(this.strings.raRelaysSection)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                .fontColor(this.palette.ink3).padding({ left: 4 });

              Column({ space: 10 }) {
                Row({ space: 10 }) {
                  Column()
                    .width(8)
                    .height(8)
                    .borderRadius(4)
                    .backgroundColor(this.officialStatusDotColor());
                  Column({ space: 2 }) {
                    Text(this.strings.raOfficialRelayTitle)
                      .fontSize(scaledFont(15, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink);
                    Text(this.strings.raOfficialAutoNote)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(2);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                }
                .width('100%');

                Row({ space: 10 }) {
                  Row({ space: 5 }) {
                    Text(this.regionsExpanded
                      ? this.strings.raRegionsCollapse
                      : this.strings.raRegionsExpand.replace('%d', String(this.remoteStatus()?.officialRegions.length ?? 0)))
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(this.palette.ink2);
                    KettuIcon({
                      icon: this.regionsExpanded ? 'chevron-up' : 'chevron-down',
                      iconSize: 13,
                      tint: this.palette.ink3,
                    });
                  }
                  .padding({ top: 4, bottom: 4 })
                  .onClick((): void => {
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
                  .onClick((): void => { void this.runMeasureRelays(); });
                }
                .width('100%');

                if (this.regionsExpanded) {
                  Column({ space: 0 }) {
                    if ((this.remoteStatus()?.officialRegions.length ?? 0) === 0) {
                      Text(this.strings.raNoRegions)
                        .fontSize(scaledFont(13, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3)
                        .padding({ top: 4, bottom: 4 })
                        .width('100%');
                    } else {
                      ForEach(this.remoteStatus()?.officialRegions ?? [], (region: RemoteOfficialRegionItem) => {
                        Row({ space: 10 }) {
                          Column()
                            .width(6)
                            .height(6)
                            .borderRadius(3)
                            .backgroundColor(this.regionDotColor(region));
                          Text(sanitizeOfficialRegionLabel(region.label, this.strings.hostsRouteOfficialBadge))
                            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                            .fontColor(this.palette.ink)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1);
                          Text(this.regionStatusLabel(region))
                            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                            .fontFamily(region.rtt !== null ? MONO_FONT_FAMILY : '')
                            .fontColor(this.palette.ink3);
                        }
                        .width('100%')
                        .padding({ top: 5, bottom: 5 });
                      }, (region: RemoteOfficialRegionItem): string => `${region.id}/${region.label}/${region.state}/${region.rtt ?? ''}`);
                    }
                  }
                  .width('100%');
                }

                Divider().color(this.palette.lineSubtle);

                Row({ space: 8 }) {
                  Button(hostAdminStrings(this.strings.language).remoteRetryDirect)
                    .height(36).borderRadius(10).layoutWeight(1).fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
                    .onClick((): void => { void this.store.retryHostRemoteDirect(this.hostId); });
                  Button(hostAdminStrings(this.strings.language).remoteRetryRelay)
                    .height(36).borderRadius(10).layoutWeight(1).fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
                    .onClick((): void => { void this.store.retryHostRemoteRelay(this.hostId); });
                }.width('100%');

                Divider().color(this.palette.lineSubtle);
                Row({ space: 10 }) {
                  KettuIcon({ icon: 'relay', iconSize: 17, tint: this.palette.ink3 });
                  Text(hostAdminStrings(this.strings.language).ownRelayOnComputer)
                    .fontSize(scaledFont(13, this.store.textSizeIndex)).fontColor(this.palette.ink3).layoutWeight(1);
                }.width('100%');
              }
              .padding(14).borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            }.alignItems(HorizontalAlign.Start).width('100%');

            // 30-day activity log
            Column({ space: 8 }) {
              Text(hostAdminStrings(this.strings.language).remoteActivityLogTitle)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                .fontColor(this.palette.ink3).padding({ left: 4 });
              Column() {
                if (this.activity.length === 0) {
                  Text(this.activityFailed
                    ? hostAdminStrings(this.strings.language).remoteActivityFailed
                    : hostAdminStrings(this.strings.language).remoteActivityEmpty)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontColor(this.palette.ink3).padding(14);
                } else {
                  ForEach(this.activity.slice(0, 30), (entry: DeviceActivityEntry, idx: number) => {
                    Column() {
                      if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                      Row({ space: 8 }) {
                        Column({ space: 2 }) {
                          Text(this.activityText(entry))
                            .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontColor(this.palette.ink);
                          Text(entry.projectPath.length > 0 ? `${entry.deviceName} · ${entry.projectPath}` : entry.deviceName)
                            .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3).maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis });
                        }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                        Text(this.formatTime(entry.at))
                          .fontSize(scaledFont(11.5, this.store.textSizeIndex)).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3);
                      }.padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%');
                    }
                  }, (entry: DeviceActivityEntry, idx: number): string => `${entry.deviceId}:${entry.at}:${entry.kind}:${idx}`);
                }
              }
              .borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            }.alignItems(HorizontalAlign.Start).width('100%');
          }
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
        .width('100%');
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
