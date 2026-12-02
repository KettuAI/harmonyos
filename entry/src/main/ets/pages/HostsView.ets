// Paired computers (hosts) management page modeled after Kettu for iOS (HostsView.swift):
// Online and Offline grouped hairline cards, OS system tiles, live connection route & session
// activity, optional load bars, subtle per-host actions & detail sheet, and Add a computer.

import type { HostSignal, HostSummary, SessionSummary } from '@kettu/kit';
import { localizedRegionName, RELAY_URL } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  emptyRelaySnapshot,
  RELAY_REGION_STATE_KEY,
  RelayRegionRow,
  RelayRegionSnapshot,
} from '../state/RelayRegionStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { KettuType, MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { AccountComputersSection } from '../components/AccountComputersSection';
import { ConnectionMark } from '../components/ConnectionMark';
import { HostMarkTile, platformDisplayName } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';

interface HostRowStats {
  running: number;
  needsYou: number;
  projects: number;
  totalSessions: number;
}

function resolveSignal(host: HostSummary): HostSignal {
  if (host.signal !== undefined) {
    return host.signal;
  }
  return host.connection === 'offline' ? 'offline' : 'connected';
}

function isOfflineGroupHost(host: HostSummary): boolean {
  const signal = resolveSignal(host);
  return signal === 'offline' || signal === 'unreachable';
}

function formatSystemLine(host: HostSummary): string {
  const os = platformDisplayName(host.platform);
  const parts: string[] = [];
  if (os.length > 0) {
    parts.push(os);
  }
  if (host.version.length > 0) {
    parts.push(`Kettu ${host.version}`);
  }
  return parts.join(' · ');
}

function formatRelayName(
  host: HostSummary,
  regions: RelayRegionSnapshot,
  strings: KettuStrings,
): string {
  const rows: RelayRegionRow[] = regions.rows.concat(regions.ownRows);
  if (host.relayOrigin !== undefined && host.relayOrigin.length > 0) {
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      if (row.origin === host.relayOrigin) {
        if (row.origin === RELAY_URL && row.state !== 'own') {
          return strings.hostsRelayLabel;
        }
        const name = localizedRegionName(row.name, row.names, strings.language === 'zh-CN' ? 'zh-cn' : 'en');
        return strings.hostsRelayRegion.replace('%s', name);
      }
    }
  }
  if (host.relayRegion !== undefined && host.relayRegion.length > 0) {
    return strings.hostsRelayRegion.replace('%s', host.relayRegion);
  }
  return strings.hostsRelayLabel;
}

function computeHostStats(store: AppStore, hostId: string): HostRowStats {
  let running = 0;
  let needsYou = 0;
  let totalSessions = 0;
  const projectSet: Set<string> = new Set<string>();
  const sessions: SessionSummary[] = store.sessions;
  for (let i = 0; i < sessions.length; i++) {
    const s = sessions[i];
    if (s.hostId !== hostId || s.archivedAt !== undefined) {
      continue;
    }
    totalSessions += 1;
    if (s.phase === 'running') {
      running += 1;
    } else if (s.phase === 'needs_you') {
      needsYou += 1;
    }
    if (s.projectPath.length > 0) {
      projectSet.add(s.projectPath);
    }
  }
  const liveProjects = store.hostProjectsByHost[hostId];
  const projects = liveProjects !== undefined && liveProjects.length > 0 ? liveProjects.length : projectSet.size;
  return {
    running: running,
    needsYou: needsYou,
    projects: projects,
    totalSessions: totalSessions,
  };
}

function clampPercent(value: number): number {
  if (value < 0) {
    return 0;
  }
  if (value > 100) {
    return 100;
  }
  return Math.round(value);
}

@Component
struct CountedSectionHeader {
  @Prop title: string = '';
  @Prop count: number = 0;
  @Prop textSizeIndex: number = 2;
  @Prop palette: ThemePalette;

  build() {
    Row({ space: 6 }) {
      Text(this.title)
        .fontSize(scaledFont(KettuType.section.size, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);
      Text(`${this.count}`)
        .fontSize(scaledFont(KettuType.section.size, this.textSizeIndex))
        .fontWeight(FontWeight.Regular)
        .fontColor(this.palette.faint);
    }
    .width('100%')
    .padding({ left: 14, right: 14, bottom: 7 });
  }
}

@Component
struct LoadMeterItem {
  @Prop label: string = '';
  @Prop percent: number = 0;
  @Prop fillColor: string = '#2A78D6';
  @Prop textSizeIndex: number = 2;
  @Prop palette: ThemePalette;

  build() {
    Row({ space: 6 }) {
      Text(this.label)
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .fontColor(this.palette.ink3);
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.palette.ringTrack);
        Row()
          .width(`${Math.max(4, clampPercent(this.percent))}%`)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.fillColor);
      }
      .width(38)
      .height(4)
      .clip(true);
      Text(`${clampPercent(this.percent)}%`)
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink);
    }
    .alignItems(VerticalAlign.Center);
  }
}

@Component
struct DetailInfoRowItem {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop mono: boolean = false;
  @Prop textSizeIndex: number = 2;
  @Prop palette: ThemePalette;

  build() {
    Row({ space: 12 }) {
      Text(this.label)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontColor(this.palette.ink);
      Blank();
      Text(this.value)
        .fontSize(scaledFont(14.5, this.textSizeIndex))
        .fontFamily(this.mono ? MONO_FONT_FAMILY : undefined)
        .fontColor(this.palette.ink2)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '62%' });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 });
  }
}

@Component
struct DetailFigureCellItem {
  @Prop value: number = 0;
  @Prop label: string = '';
  @Prop attention: boolean = false;
  @Prop textSizeIndex: number = 2;
  @Prop palette: ThemePalette;

  build() {
    Column({ space: 2 }) {
      Text(`${this.value}`)
        .fontSize(scaledFont(23, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.attention && this.value > 0 ? this.palette.att : this.palette.ink);
      Text(this.label)
        .fontSize(scaledFont(12, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 });
  }
}

@Component
struct ComputerRowItem {
  @Prop host: HostSummary;
  @Prop runningCount: number = 0;
  @Prop needsYouCount: number = 0;
  @Prop projectCount: number = 0;
  @Prop totalSessionCount: number = 0;
  @Prop connectionText: string = '';
  @Prop textSizeIndex: number = 2;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onInspect: () => void = () => {};
  onRetry: () => void = () => {};
  onRequestRemove: () => void = () => {};

  private signal(): HostSignal {
    return resolveSignal(this.host);
  }

  private isAway(): boolean {
    return this.signal() === 'offline';
  }

  private isFailed(): boolean {
    return this.signal() === 'unreachable';
  }

  private isConnected(): boolean {
    return this.host.connection !== 'offline';
  }

  private savedSessionsText(): string {
    if (this.totalSessionCount === 1) {
      return this.strings.hostsSavedOne;
    }
    return this.strings.hostsSavedMany.replace('%d', `${this.totalSessionCount}`);
  }

  private memoryBarColor(percent: number): string {
    if (percent >= 90) {
      return this.palette.limitBad;
    }
    if (percent >= 75) {
      return this.palette.limitWarn;
    }
    return this.palette.violet;
  }

  @Builder
  private RowMenu() {
    Menu() {
      if (!this.isConnected()) {
        MenuItem({ content: this.strings.hostsReconnect })
          .onClick(() => {
            this.onRetry();
          });
      }
      MenuItem({ content: this.strings.hostsDetails })
        .onClick(() => {
          this.onInspect();
        });
      MenuItem({ content: this.strings.unpairHost })
        .contentFontColor(this.palette.dangerStrong)
        .onClick(() => {
          this.onRequestRemove();
        });
    }
  }

  build() {
    Row({ space: 12 }) {
      HostMarkTile({
        platform: this.host.platform,
        palette: this.palette,
        tileSize: 40,
        tileRadius: 11,
        iconSize: 20,
        dimmed: this.isAway(),
      });

      Column({ space: 0 }) {
        // Row 1: Display name + optional latency badge + subtle overflow menu
        Row({ space: 8 }) {
          Text(this.host.name)
            .fontSize(scaledFont(16.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isAway() ? this.palette.faint : this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);

          if (this.isConnected() && this.host.latencyMs !== null) {
            Text(`${this.host.latencyMs} ms`)
              .fontSize(scaledFont(11.5, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink3)
              .backgroundColor(this.palette.subtle)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(999);
          }

          Button() {
            KettuIcon({ icon: 'more', iconSize: 18, tint: this.palette.faint });
          }
          .width(28)
          .height(24)
          .backgroundColor(Color.Transparent)
          .accessibilityText(sessionStrings(this.strings.language).more)
          .bindMenu(this.RowMenu);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        // Row 2: System & Kettu version ("Windows · Kettu 0.1.43")
        if (formatSystemLine(this.host).length > 0) {
          Text(formatSystemLine(this.host))
            .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
            .fontColor(this.isAway() ? this.palette.faint : this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 1 });
        }

        // Row 3: Connection status dot + route / failure reason
        Row({ space: 7 }) {
          ConnectionMark({
            signal: this.signal(),
            palette: this.palette,
            dotSize: 8,
          });
          Text(this.connectionText)
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.isAway() ? this.palette.ink3 : this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 7 });

        // Row 4: Activity summary ("2 running · 1 needs you · 6 projects") or cached session count
        if (this.isConnected()) {
          Text() {
            if (this.runningCount > 0) {
              Span(`${this.runningCount}`)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Span(this.strings.hostsRunningSuffix)
                .fontColor(this.palette.ink2);
            }
            if (this.needsYouCount > 0) {
              if (this.runningCount > 0) {
                Span(' · ').fontColor(this.palette.ink3);
              }
              Span(`${this.needsYouCount}${this.strings.hostsNeedsYouSuffix}`)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.att);
            }
            if (this.projectCount > 0) {
              if (this.runningCount > 0 || this.needsYouCount > 0) {
                Span(' · ').fontColor(this.palette.ink3);
              }
              Span(`${this.projectCount}`)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Span(this.projectCount === 1 ? this.strings.hostsProjectOne : this.strings.hostsProjectMany)
                .fontColor(this.palette.ink2);
            } else if (this.runningCount === 0 && this.needsYouCount === 0) {
              Span(`${this.totalSessionCount}`)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Span(this.totalSessionCount === 1 ? this.strings.hostsSessionOne : this.strings.hostsSessionMany)
                .fontColor(this.palette.ink2);
            }
          }
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 3 });
        } else {
          Text(this.savedSessionsText())
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.isAway() ? this.palette.ink3 : this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 });
        }

        // Row 5: Live CPU & memory mini-bars when host load is available
        if (this.isConnected() && this.host.cpuPercent !== undefined && this.host.memoryPercent !== undefined) {
          Row({ space: 14 }) {
            LoadMeterItem({
              label: 'CPU',
              percent: this.host.cpuPercent,
              fillColor: this.palette.primaryInk,
              textSizeIndex: this.textSizeIndex,
              palette: this.palette,
            });
            LoadMeterItem({
              label: this.strings.hostsMemLabel,
              percent: this.host.memoryPercent,
              fillColor: this.memoryBarColor(this.host.memoryPercent),
              textSizeIndex: this.textSizeIndex,
              palette: this.palette,
            });
          }
          .margin({ top: 8 });
        }

        // Row 6: Compact secondary Retry button when connection failed (1:1 with iOS)
        if (this.isFailed()) {
          Row() {
            Text(this.strings.retry)
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .padding({ left: 13, right: 13, top: 6, bottom: 6 })
              .backgroundColor(this.palette.subtle)
              .borderRadius(8)
              .border({ width: 0.5, color: this.palette.line })
              .stateStyles({
                pressed: {
                  .backgroundColor(this.palette.hover)
                },
                normal: {
                  .backgroundColor(this.palette.subtle)
                },
              })
              .onClick(() => {
                this.onRetry();
              });
          }
          .margin({ top: 9 });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
      normal: {
        .backgroundColor(Color.Transparent)
      },
    })
    .onClick(() => {
      this.onInspect();
    });
  }
}

@Component
export struct HostsView {
  @StorageLink(RELAY_REGION_STATE_KEY) regions: RelayRegionSnapshot = emptyRelaySnapshot();
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State detailOpen: boolean = false;
  @State detailHostId: string = '';
  @State confirmRemoveId: string = '';
  @State confirmRemoveName: string = '';

  aboutToAppear(): void {
    void this.store.refreshDevices();
  }

  private onlineHosts(): HostSummary[] {
    return this.store.hosts.filter((host: HostSummary): boolean => !isOfflineGroupHost(host));
  }

  private offlineHosts(): HostSummary[] {
    return this.store.hosts.filter((host: HostSummary): boolean => isOfflineGroupHost(host));
  }

  private inspectedHost(): HostSummary | undefined {
    for (let i = 0; i < this.store.hosts.length; i++) {
      if (this.store.hosts[i].id === this.detailHostId) {
        return this.store.hosts[i];
      }
    }
    return undefined;
  }

  private openDetail(host: HostSummary): void {
    this.detailHostId = host.id;
    this.detailOpen = true;
  }

  private askRemove(host: HostSummary): void {
    this.detailOpen = false;
    this.confirmRemoveId = host.id;
    this.confirmRemoveName = host.name;
  }

  private hostKey(host: HostSummary): string {
    const stats = computeHostStats(this.store, host.id);
    return `${host.id}/${host.name}/${host.connection}/${host.signal ?? ''}/${host.connectionReason ?? ''}/${host.latencyMs ?? ''}/${host.relayOrigin ?? ''}/${host.relayRegion ?? ''}/${host.cpuPercent ?? ''}/${host.memoryPercent ?? ''}/${stats.running}/${stats.needsYou}/${stats.projects}/${stats.totalSessions}`;
  }

  private detailRouteLabel(host: HostSummary): string {
    if (host.connection === 'direct') {
      return this.strings.connectionDirect;
    }
    return this.connectionLabel(host);
  }

  @Styles
  groupCard() {
    .width('100%')
    .borderRadius(18)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .clip(true)
  }

  @Builder
  private HostDetailSheet() {
    Scroll() {
      Column({ space: 18 }) {
        if (this.inspectedHost() !== undefined) {
          // Hero: large OS tile, computer name, status line, system & version
          Row({ space: 14 }) {
            HostMarkTile({
              platform: this.inspectedHost()!.platform,
              palette: this.palette,
              tileSize: 56,
              tileRadius: 15,
              iconSize: 28,
              dimmed: resolveSignal(this.inspectedHost()!) === 'offline',
              raised: true,
            });
            Column({ space: 3 }) {
              Text(this.inspectedHost()!.name)
                .fontSize(scaledFont(20, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Row({ space: 7 }) {
                ConnectionMark({
                  signal: resolveSignal(this.inspectedHost()!),
                  palette: this.palette,
                  dotSize: 8,
                });
                Text(this.connectionLabel(this.inspectedHost()!))
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
              }
              .width('100%');
              if (formatSystemLine(this.inspectedHost()!).length > 0) {
                Text(formatSystemLine(this.inspectedHost()!))
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .maxLines(1);
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .padding({ left: 4, right: 48, top: 6 });

          // 3-figure strip matching iOS HostView FigureStrip
          Row({ space: 0 }) {
            Column() {
              DetailFigureCellItem({
                value: computeHostStats(this.store, this.inspectedHost()!.id).running,
                label: this.strings.sectionRunning,
                attention: false,
                textSizeIndex: this.store.textSizeIndex,
                palette: this.palette,
              });
            }
            .layoutWeight(1);
            Divider()
              .vertical(true)
              .height(34)
              .color(this.palette.line)
              .strokeWidth(0.5);
            Column() {
              DetailFigureCellItem({
                value: computeHostStats(this.store, this.inspectedHost()!.id).needsYou,
                label: this.strings.sectionNeedsYou,
                attention: true,
                textSizeIndex: this.store.textSizeIndex,
                palette: this.palette,
              });
            }
            .layoutWeight(1);
            Divider()
              .vertical(true)
              .height(34)
              .color(this.palette.line)
              .strokeWidth(0.5);
            Column() {
              DetailFigureCellItem({
                value: computeHostStats(this.store, this.inspectedHost()!.id).totalSessions,
                label: this.strings.tabSessions,
                attention: false,
                textSizeIndex: this.store.textSizeIndex,
                palette: this.palette,
              });
            }
            .layoutWeight(1);
          }
          .groupCard();

          // System & connection details card
          Column() {
            DetailInfoRowItem({
              label: this.strings.hostsSystemLabel,
              value: platformDisplayName(this.inspectedHost()!.platform) || this.inspectedHost()!.platform,
              mono: false,
              textSizeIndex: this.store.textSizeIndex,
              palette: this.palette,
            });
            if (this.inspectedHost()!.version.length > 0) {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
              DetailInfoRowItem({
                label: this.strings.hostsVersionLabel,
                value: this.inspectedHost()!.version,
                mono: true,
                textSizeIndex: this.store.textSizeIndex,
                palette: this.palette,
              });
            }
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
            DetailInfoRowItem({
              label: this.strings.hostsRouteLabel,
              value: this.detailRouteLabel(this.inspectedHost()!),
              mono: false,
              textSizeIndex: this.store.textSizeIndex,
              palette: this.palette,
            });
            if (this.inspectedHost()!.addresses.length > 0 && this.inspectedHost()!.addresses[0].length > 0) {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
              DetailInfoRowItem({
                label: this.strings.hostsAddressLabel,
                value: this.inspectedHost()!.addresses[0],
                mono: true,
                textSizeIndex: this.store.textSizeIndex,
                palette: this.palette,
              });
            }
            if (this.inspectedHost()!.latencyMs !== null && this.inspectedHost()!.connection !== 'offline') {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
              DetailInfoRowItem({
                label: this.strings.hostsLatencyLabel,
                value: `${this.inspectedHost()!.latencyMs} ms`,
                mono: true,
                textSizeIndex: this.store.textSizeIndex,
                palette: this.palette,
              });
            }
          }
          .groupCard();

          // Reconnect action when offline
          if (this.inspectedHost()!.connection === 'offline') {
            Column() {
              Row() {
                Text(this.strings.hostsReconnect)
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control);
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 13, bottom: 13 })
              .stateStyles({
                pressed: { .backgroundColor(this.palette.hover) },
                normal: { .backgroundColor(Color.Transparent) },
              })
              .onClick(() => {
                const target = this.inspectedHost();
                if (target !== undefined) {
                  void this.store.reconnect(target.id);
                }
                this.detailOpen = false;
              });
            }
            .groupCard();
          }

          // Destructive remove card + quiet centered note (1:1 with iOS HostView)
          Column() {
            Column() {
              Row() {
                Text(this.strings.hostsRemoveFromDevice)
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.dangerStrong);
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 13, bottom: 13 })
              .stateStyles({
                pressed: { .backgroundColor(this.palette.hover) },
                normal: { .backgroundColor(Color.Transparent) },
              })
              .onClick(() => {
                const target = this.inspectedHost();
                if (target !== undefined) {
                  this.askRemove(target);
                }
              });
            }
            .groupCard();
            Text(this.strings.hostsRemoveFooter)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .lineHeight(scaledFont(17, this.store.textSizeIndex))
              .fontColor(this.palette.faint)
              .textAlign(TextAlign.Center)
              .padding({ left: 14, right: 14, top: 8 })
              .width('100%');
          }
          .width('100%');
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 28 });
    }
    .width('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  @Builder
  private RemoveConfirmDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick(() => {
          this.confirmRemoveId = '';
        });

      Column({ space: 10 }) {
        Text(this.strings.hostsRemoveConfirmTitle.replace('%s', this.confirmRemoveName))
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%');
        Text(this.strings.hostsRemoveConfirmBody)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(20, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%');
        Row({ space: 4 }) {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .borderRadius(10)
            .onClick(() => {
              this.confirmRemoveId = '';
            });
          Text(this.strings.hostsRemoveAction)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .padding({ left: 16, right: 10, top: 10, bottom: 10 })
            .borderRadius(10)
            .onClick(() => {
              const id = this.confirmRemoveId;
              this.confirmRemoveId = '';
              if (id.length > 0) {
                void this.store.removeHost(id);
              }
            });
        }
        .width('100%')
        .margin({ top: 6 });
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {
        // Swallow taps so they never dismiss the dialog via the scrim.
      });
    }
    .width('100%')
    .height('100%');
  }

  private connectionLabel(host: HostSummary): string {
    const copy = sessionStrings(this.strings.language);
    if (host.signal === 'connecting') {
      return copy.connecting;
    }
    if (host.signal === 'reconnecting') {
      return copy.reconnecting;
    }
    if (host.connection === 'offline') {
      switch (host.connectionReason) {
        case 'removed':
        case 'rejected':
          return copy.removed;
        case 'update_client':
          return copy.updateClient;
        case 'update_host':
          return copy.updateHost;
        case 'other_account':
          return copy.otherAccount;
        default:
          return host.signal === 'unreachable' ? this.strings.connStatusUnreachable : this.strings.connectionOffline;
      }
    }
    if (host.connection === 'direct') {
      if (host.addresses !== undefined && host.addresses.length > 0 && host.addresses[0].length > 0) {
        return this.strings.hostsLanHost.replace('%s', host.addresses[0]);
      }
      return this.strings.connectionDirect;
    }
    if (host.connection === 'relay') {
      return formatRelayName(host, this.regions, this.strings);
    }
    return this.strings.connectionOffline;
  }

  build() {
    Stack() {
      Column({ space: 0 }) {
        PageTitleBar({
          title: this.strings.hostsTitle,
          backLabel: this.strings.back,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          menu: {
            value: [{
              content: {
                icon: $r('sys.symbol.plus'),
                label: this.strings.addComputer,
                action: () => this.store.openPairingSheet(),
              },
            }],
          },
          onBack: () => this.onBack(),
        });

        Scroll() {
          Column({ space: 20 }) {
            // Host storage warning banner, if any
            if (this.store.hostStorageError) {
              Row({ space: 10 }) {
                KettuIcon({ icon: 'alert', iconSize: 18, tint: this.palette.dangerStrong });
                Text(this.strings.hostStorageFailed)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .lineHeight(scaledFont(19, this.store.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .layoutWeight(1);
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .backgroundColor(this.palette.dangerTint)
              .borderRadius(16)
              .border({ width: 0.5, color: this.palette.dangerBorder });
            }

            // Online section (connected, connecting, reconnecting)
            if (this.onlineHosts().length > 0) {
              Column({ space: 0 }) {
                CountedSectionHeader({
                  title: this.strings.hostsOnline,
                  count: this.onlineHosts().length,
                  textSizeIndex: this.store.textSizeIndex,
                  palette: this.palette,
                });
                Column() {
                  ForEach(this.onlineHosts(), (host: HostSummary, index: number) => {
                    if (index > 0) {
                      Divider()
                        .color(this.palette.lineSubtle)
                        .strokeWidth(0.5)
                        .margin({ left: 66 });
                    }
                    ComputerRowItem({
                      host: host,
                      runningCount: computeHostStats(this.store, host.id).running,
                      needsYouCount: computeHostStats(this.store, host.id).needsYou,
                      projectCount: computeHostStats(this.store, host.id).projects,
                      totalSessionCount: computeHostStats(this.store, host.id).totalSessions,
                      connectionText: this.connectionLabel(host),
                      textSizeIndex: this.store.textSizeIndex,
                      palette: this.palette,
                      strings: this.strings,
                      onInspect: () => {
                        this.openDetail(host);
                      },
                      onRetry: () => {
                        void this.store.reconnect(host.id);
                      },
                      onRequestRemove: () => {
                        this.askRemove(host);
                      },
                    });
                  }, (host: HostSummary) => this.hostKey(host));
                }
                .groupCard();
              }
              .width('100%');
            }

            // Offline & unreachable section
            if (this.offlineHosts().length > 0) {
              Column({ space: 0 }) {
                CountedSectionHeader({
                  title: this.strings.hostsOffline,
                  count: this.offlineHosts().length,
                  textSizeIndex: this.store.textSizeIndex,
                  palette: this.palette,
                });
                Column() {
                  ForEach(this.offlineHosts(), (host: HostSummary, index: number) => {
                    if (index > 0) {
                      Divider()
                        .color(this.palette.lineSubtle)
                        .strokeWidth(0.5)
                        .margin({ left: 66 });
                    }
                    ComputerRowItem({
                      host: host,
                      runningCount: computeHostStats(this.store, host.id).running,
                      needsYouCount: computeHostStats(this.store, host.id).needsYou,
                      projectCount: computeHostStats(this.store, host.id).projects,
                      totalSessionCount: computeHostStats(this.store, host.id).totalSessions,
                      connectionText: this.connectionLabel(host),
                      textSizeIndex: this.store.textSizeIndex,
                      palette: this.palette,
                      strings: this.strings,
                      onInspect: () => {
                        this.openDetail(host);
                      },
                      onRetry: () => {
                        void this.store.reconnect(host.id);
                      },
                      onRequestRemove: () => {
                        this.askRemove(host);
                      },
                    });
                  }, (host: HostSummary) => this.hostKey(host));
                }
                .groupCard();
              }
              .width('100%');
            }

            // Computers discovered on the signed-in Kettu account (not yet paired)
            AccountComputersSection({
              store: this.store,
              palette: this.palette,
              strings: this.strings,
            });

            // "Add a computer…" action section (1:1 with iOS HostsView)
            Column({ space: 0 }) {
              Column() {
                Row({ space: 12 }) {
                  Stack() {
                    KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette.control });
                  }
                  .width(24);
                  Text(this.strings.hostsAddRow)
                    .fontSize(scaledFont(16, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.control)
                    .maxLines(1)
                    .layoutWeight(1);
                  KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 })
                .stateStyles({
                  pressed: {
                    .backgroundColor(this.palette.hover)
                  },
                  normal: {
                    .backgroundColor(Color.Transparent)
                  },
                })
                .onClick(() => {
                  this.store.openPairingSheet();
                });
              }
              .groupCard();

              if (this.store.hosts.length === 0) {
                Text(this.strings.hostsDaemonFooter)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .lineHeight(scaledFont(18, this.store.textSizeIndex))
                  .fontColor(this.palette.faint)
                  .padding({ left: 14, right: 14, top: 8 })
                  .width('100%');
              }
            }
            .width('100%');
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 36 });
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      }
      .width('100%')
      .height('100%');

      // Dedicated sheet anchor for per-host detail sheet
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.detailOpen, this.HostDetailSheet, {
          height: SheetSize.MEDIUM,
          dragBar: true,
          backgroundColor: this.palette.desk,
          onDisappear: () => {
            this.detailOpen = false;
          },
        });

      if (this.confirmRemoveId.length > 0) {
        this.RemoveConfirmDialog();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
