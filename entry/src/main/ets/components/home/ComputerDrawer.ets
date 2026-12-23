// Every computer with how it is reached, what runs and waits there and how busy it is; pulled up
// it says more. A tap shows that computer's lists in every tab. What Home's list shows and adding
// a computer stand at the top.

import { LengthMetrics } from '@kit.ArkUI';
import {
  buildHomeGroups, formatByteRate, formatDiskBytes, formatLoadPercent, formatMemoryOf, formatWatts, hostBatteryLevel, hostDiskLevel,
  hostDiskUsedShare, hostMemoryLevel, hostMemoryPercent, primaryPowerReading,
} from '@kettu/kit';
import type { HostBattery, HostLoad, HostSummary, LoadLevel } from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import { fillIn, homeWords } from '../../theme/HomeWords';
import type { HomeWords } from '../../theme/HomeWords';
import { DrawerSize, Motion, TypeSize } from '../../theme/Metrics';
import type { ThemePalette } from '../../theme/Palette';
import type { PopPlace } from '../../theme/PopPlace';
import type { AppLanguage } from '../../theme/Strings';
import { scaledFont } from '../../theme/Typography';
import { Drawer, DrawerBar } from '../Drawer';
import type { DrawerAnchor } from '../Drawer';
import { GlassGroup, GlassGroupIcon } from '../GlassParts';
import { HostIcon } from '../HostIcon';
import { ComputerDot, hostNeedsKettuUpdate, pickerConnectionText } from '../HostWay';
import { KettuIcon } from '../KettuIcon';
import { popContextOptions, PopEntry, PopMenu, popMenuOptions, popPlaceOf, popSections } from '../PopMenu';
import type { HomeLinks } from './HomeLinks';
import type { HomeSheets } from './HomeSheets';
import { homeViewMenu } from './HomeViewMenu';

const VIEW_ID: string = 'computer-drawer-view';

const BAR: number = 72;
const ALL_ROW: number = 66;
const PLAIN_ROW: number = 59;
const METER_ROW: number = 93;
const FULL_ROW: number = 133;
const BELOW: number = 46;
const METER_GAP: number = 14;

/** A share as a short bar under its name and value. */
@Component
struct LoadMeter {
  @Prop name: string = '';
  /** Empty until the first reading comes in. */
  @Prop value: string = '';
  @Prop share: number = 0;
  @Prop level: LoadLevel = 'ok';
  @Prop note: string = '';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  /** The size of the name, one for the meters that stand side by side. */
  @Prop nameSize: number = 12;

  private ink(): string {
    return this.level === 'critical' ? this.palette.danger : this.level === 'warn' ? this.palette.warning
      : this.palette.ink;
  }

  private fill(): string {
    return this.level === 'critical' ? this.palette.limitBad : this.level === 'warn' ? this.palette.limitWarn
      : this.palette.limitOk;
  }

  build() {
    Column({ space: 4 }) {
      Row({ space: 4 }) {
        Text(this.name)
          .fontSize(this.nameSize)
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        if (this.value.length > 0) {
          Text(this.value)
            .fontSize(scaledFont(TypeSize.small, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.ink())
            .maxLines(1);
        } else {
          Row().width(24).height(10).borderRadius(3).backgroundColor(this.palette.subtle);
        }
      }
      .width('100%');
      Stack({ alignContent: Alignment.Start }) {
        Row().width('100%').height(4).borderRadius(2).backgroundColor(this.palette.ringTrack);
        if (this.value.length > 0) {
          Row()
            .width(`${Math.min(100, Math.max(5, this.share * 100))}%`)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.fill())
            .animation({ duration: Motion.fold, curve: Curve.EaseOut });
        }
      }
      .width('100%');
      if (this.note.length > 0) {
        Text(this.note)
          // Large text gets a little smaller here rather than losing the unit at its end.
          .minFontSize(scaledFont(11, this.textSizeIndex) * 0.7)
          .maxFontSize(scaledFont(11, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .width('100%');
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start);
  }
}

/** A word or a number of the line under the meters. */
@Component
struct LoadFact {
  @Prop text: string = '';
  @Prop quiet: boolean = false;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;

  build() {
    Text(this.text)
      .fontSize(scaledFont(TypeSize.small, this.textSizeIndex))
      .fontColor(this.quiet ? this.palette.ink3 : this.palette.ink)
      .maxLines(1);
  }
}

@Component
export struct ComputerDrawer {
  @ObjectLink store: AppStore;
  @Prop @Watch('onOpen') open: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop anchor: DrawerAnchor | undefined = undefined;
  links: HomeLinks | undefined = undefined;
  sheets: HomeSheets | undefined = undefined;
  onPutAway: () => void = () => {};
  onPick: (hostId: string | null) => void = () => {};
  /** The room the meters have, once laid out. */
  @State private metersWidth: number = 0;
  @State private pulledUp: boolean = false;
  @State private viewPlace: PopPlace | undefined = undefined;
  /** The computers under the title bar, once laid out. */
  @State private cardsHeight: number = 0;
  private watched: string[] = [];

  aboutToAppear(): void {
    if (this.open) this.onOpen();
  }

  aboutToDisappear(): void {
    this.stopWatching();
  }

  onOpen(): void {
    this.stopWatching();
    if (!this.open) return;
    this.store.refreshPendingAsks();
    this.watched = this.store.hosts.filter((h: HostSummary): boolean => this.measured(h))
      .map((h: HostSummary): string => h.id);
    this.watched.forEach((id: string): void => this.store.startWatchingHostLoad(id));
  }

  private stopWatching(): void {
    this.watched.forEach((id: string): void => this.store.stopWatchingHostLoad(id));
    this.watched = [];
  }

  private w(): HomeWords {
    return homeWords(this.lang);
  }

  private font(size: number): number {
    return scaledFont(size, this.store.textSizeIndex);
  }

  private several(): boolean {
    return this.store.hosts.length > 1;
  }

  private full(): boolean {
    return this.pulledUp || !this.several() || this.anchor !== undefined;
  }

  private measured(host: HostSummary): boolean {
    return this.store.isHostConnected(host.id) && this.store.isHostLoadSupported(host.id);
  }

  private picked(): string {
    const id = this.store.selectedHostId;
    return id !== null && this.store.hostById(id) !== undefined ? id : '';
  }

  // Half shows every computer's meters, or as many as fit; pulled up it says more about each.
  private rows(full: boolean): number {
    if (!this.several()) return 0;
    const measured = this.store.hosts.filter((h: HostSummary): boolean => this.measured(h)).length;
    const plain = (this.store.hosts.length - measured) * PLAIN_ROW;
    const rows = BAR + ALL_ROW + measured * (full ? FULL_ROW : METER_ROW) + plain + BELOW;
    return full ? rows : Math.min(rows, 480);
  }

  // A card ends right under its computers. Pulled up, larger text can need more than the estimate.
  private tall(): number {
    if (!this.full() || !this.several() || this.cardsHeight <= 0) return this.rows(true);
    const laid = BAR + this.cardsHeight;
    return this.anchor !== undefined ? laid : Math.max(laid, this.rows(true));
  }

  private needs(hostId: string): number {
    return hostId.length === 0 ? this.store.globalNeedItems().length : this.store.globalNeedItems([hostId]).length;
  }

  private running(hostId: string): number {
    return buildHomeGroups(this.store.sessions.concat(this.store.subSessions), this.store.tasks,
      this.store.taskSessions, hostId).running.length;
  }

  private load(hostId: string): HostLoad | undefined {
    return this.store.hostLoadState(hostId)?.load ?? undefined;
  }

  private way(host: HostSummary): string {
    const way = pickerConnectionText(host, this.store.hostOfflineSince[host.id], this.lang, Date.now(),
      this.store.isHostRestartingForUpdate(host.id));
    const running = this.running(host.id);
    return running > 0 ? `${way} · ${fillIn(this.w().runningCount, running)}` : way;
  }

  private leave(act: () => void): void {
    this.onPutAway();
    act();
  }

  private pick(hostId: string | null): void {
    this.leave((): void => this.onPick(hostId));
  }

  private hostMenu(host: HostSummary): PopEntry[] {
    const index = this.store.hosts.findIndex((h: HostSummary): boolean => h.id === host.id);
    const order: PopEntry[] = [];
    if (index > 0) {
      order.push(PopEntry.row(this.w().moveUp, 'arrow-up', (): void => this.store.moveHosts(index, index - 1)));
    }
    if (index >= 0 && index < this.store.hosts.length - 1) {
      order.push(PopEntry.row(this.w().moveDown, 'arrow-down', (): void => this.store.moveHosts(index, index + 1)));
    }
    return popSections([order, [PopEntry.row(fillIn(this.w().open, host.name), 'laptop',
      (): void => this.leave((): void => this.links!.openHost(host.id)))]]);
  }

  @Builder
  private HostMenu(host: HostSummary) {
    PopMenu({
      entries: (): PopEntry[] => this.hostMenu(host), palette: this.palette, isDark: this.isDark,
      textSizeIndex: this.store.textSizeIndex,
    });
  }

  @Builder
  private ViewMenu() {
    PopMenu({
      entries: (): PopEntry[] => homeViewMenu(this.store, this.w(), this.links!, this.sheets!, this.onPutAway),
      palette: this.palette, isDark: this.isDark, textSizeIndex: this.store.textSizeIndex,
      room: this.viewPlace?.room ?? 0,
    });
  }

  @Builder
  private Trail() {
    GlassGroup({
      palette: this.palette, isDark: this.isDark, content: (): void => {
        this.TrailIcons();
      },
    });
  }

  @Builder
  private TrailIcons() {
    Row() {
      GlassGroupIcon({ icon: 'sliders', label: this.w().viewOptions, palette: this.palette });
    }
    .id(VIEW_ID)
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) this.viewPlace = popPlaceOf(this.getUIContext(), VIEW_ID);
    })
    .bindMenu(this.ViewMenu, popMenuOptions(this.palette, this.viewPlace));
    Row() {
      GlassGroupIcon({ icon: 'plus', label: this.w().addComputer, palette: this.palette });
    }
    .onClick((): void => this.leave((): void => this.links!.addComputer()));
  }

  @Builder
  private Needs(hostId: string, on: boolean) {
    Row({ space: 8 }) {
      if (this.needs(hostId) > 0) {
        Text(fillIn(this.w().needYou, this.needs(hostId)))
          .fontSize(this.font(TypeSize.detail))
          .fontColor(this.palette.att)
          .maxLines(1);
      }
      if (on) {
        KettuIcon({ icon: 'check', iconSize: 17, tint: this.palette.control });
      }
    }
    .flexShrink(0);
  }

  @Builder
  private All() {
    Row({ space: 12 }) {
      Row() {
        KettuIcon({ icon: 'layers', iconSize: 19, tint: this.palette.ink });
      }
      .width(20)
      .justifyContent(FlexAlign.Center);
      Column({ space: 1 }) {
        Text(this.w().allComputers)
          .fontSize(this.font(TypeSize.row))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
        Text(fillIn(this.w().onlineOf, this.store.hosts.filter((h: HostSummary): boolean =>
          this.store.isHostConnected(h.id)).length, this.store.hosts.length))
          .fontSize(this.font(TypeSize.facts))
          .fontColor(this.palette.ink3)
          .maxLines(1);
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      this.Needs('', this.picked().length === 0);
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 9, bottom: 9 })
    .accessibilitySelected(this.picked().length === 0)
    .stateStyles({ pressed: this.pressedStyle, normal: this.normalStyle })
    .onClick((): void => this.pick(null));
  }

  @Styles
  pressedStyle() {
    .backgroundColor(this.palette.hover)
  }

  @Styles
  normalStyle() {
    .backgroundColor(Color.Transparent)
  }

  private batteryIcon(battery: HostBattery): string {
    if (battery.charging) return 'battery-charging';
    const percent = battery.percent ?? 100;
    return percent <= 10 ? 'battery-empty' : percent <= 40 ? 'battery-low' : 'battery-full';
  }

  private batteryText(battery: HostBattery): string {
    const parts: string[] = [];
    if (battery.percent !== undefined) parts.push(`${Math.round(battery.percent)}%`);
    if (this.full() && battery.onBattery && battery.minutesLeft !== undefined && battery.minutesLeft > 0) {
      const hours = Math.floor(battery.minutesLeft / 60);
      const minutes = Math.round(battery.minutesLeft % 60);
      const zh = this.lang === 'zh-CN';
      const time = hours > 0 ? (zh ? `${hours} 小时 ${minutes} 分钟` : `${hours}h ${minutes}m`)
        : (zh ? `${minutes} 分钟` : `${minutes} min`);
      parts.push(fillIn(this.w().timeLeft, time));
    }
    return parts.join(' · ');
  }

  private batteryInk(battery: HostBattery): string {
    const level = hostBatteryLevel(battery);
    return level === 'critical' ? this.palette.danger : level === 'warn' ? this.palette.warning : this.palette.ink3;
  }

  @Builder
  private Battery(battery: HostBattery) {
    Row({ space: 4 }) {
      KettuIcon({ icon: this.batteryIcon(battery), iconSize: 14, tint: this.batteryInk(battery) });
      Text(this.batteryText(battery))
        .fontSize(this.font(TypeSize.facts))
        .fontColor(this.batteryInk(battery))
        .maxLines(1);
    }
    .flexShrink(0);
  }

  private textWidth(text: string, weight: FontWeight): number {
    return this.getUIContext().px2vp(Number(this.getUIContext().getMeasureUtils().measureTextSize({
      textContent: text, fontSize: this.font(TypeSize.small), fontWeight: weight, maxLines: 1,
    }).width));
  }

  /** The size at which the longest of the three names fits, so all three have the same. */
  private meterNameSize(hostId: string): number {
    const size = this.font(TypeSize.small);
    const load = this.load(hostId);
    if (this.metersWidth <= 0 || load === undefined) return size;
    const names = ['CPU', this.w().memory, this.w().disk];
    const values = [formatLoadPercent(load.cpu.percent), formatLoadPercent(hostMemoryPercent(load.memory)),
      load.disk !== undefined ? formatDiskBytes(load.disk.free) : '–'];
    let share = 1;
    for (let i = 0; i < names.length; i++) {
      const room = (this.metersWidth - 2 * METER_GAP) / 3 - 5 - this.textWidth(values[i], FontWeight.Medium);
      share = Math.min(share, room / this.textWidth(names[i], FontWeight.Normal));
    }
    return Math.max(8, Math.floor(size * share * 10) / 10);
  }

  @Builder
  private Meters(hostId: string) {
    Row({ space: METER_GAP }) {
      LoadMeter({
        name: 'CPU',
        value: this.load(hostId) !== undefined ? formatLoadPercent(this.load(hostId)!.cpu.percent) : '',
        share: (this.load(hostId)?.cpu.percent ?? 0) / 100,
        note: this.full() && this.load(hostId) !== undefined
          ? fillIn(this.w().cores, this.load(hostId)!.cpu.cores) : '',
        palette: this.palette, textSizeIndex: this.store.textSizeIndex, nameSize: this.meterNameSize(hostId),
      });
      LoadMeter({
        name: this.w().memory,
        value: this.load(hostId) !== undefined ? formatLoadPercent(hostMemoryPercent(this.load(hostId)!.memory)) : '',
        share: this.load(hostId) !== undefined ? hostMemoryPercent(this.load(hostId)!.memory) / 100 : 0,
        level: this.load(hostId) !== undefined ? hostMemoryLevel(this.load(hostId)!.memory) : 'ok',
        note: this.full() && this.load(hostId) !== undefined
          ? formatMemoryOf(this.load(hostId)!.memory, this.lang === 'zh-CN') : '',
        palette: this.palette, textSizeIndex: this.store.textSizeIndex, nameSize: this.meterNameSize(hostId),
      });
      LoadMeter({
        name: this.w().disk,
        value: this.load(hostId) === undefined ? ''
          : this.load(hostId)!.disk !== undefined ? formatDiskBytes(this.load(hostId)!.disk!.free) : '–',
        share: this.load(hostId)?.disk !== undefined ? hostDiskUsedShare(this.load(hostId)!.disk!) : 0,
        level: this.load(hostId)?.disk !== undefined ? hostDiskLevel(this.load(hostId)!.disk!) : 'ok',
        note: this.full() && this.load(hostId)?.disk !== undefined
          ? fillIn(this.w().freeOf, formatDiskBytes(this.load(hostId)!.disk!.total)) : '',
        palette: this.palette, textSizeIndex: this.store.textSizeIndex, nameSize: this.meterNameSize(hostId),
      });
    }
    .width('100%')
    .onSizeChange((_old: SizeOptions, next: SizeOptions): void => {
      if (typeof next.width === 'number') this.metersWidth = next.width;
    })
    .alignItems(VerticalAlign.Top)
    .margin({ top: 9 });
    if (this.full() && (this.load(hostId)?.network !== undefined ||
      primaryPowerReading(this.load(hostId)?.power) !== undefined)) {
      // At the largest text the two do not fit side by side; the power then has a line of its own.
      Flex({
        wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(3) },
      }) {
        if (this.load(hostId)?.network !== undefined) {
          Row({ space: 8 }) {
            LoadFact({
              text: this.w().network, quiet: true, palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
            LoadFact({
              text: `↓ ${formatByteRate(this.load(hostId)!.network!.receivePerSecond)}`, quiet: false, palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
            LoadFact({
              text: `↑ ${formatByteRate(this.load(hostId)!.network!.sendPerSecond)}`, quiet: false, palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
          .flexShrink(0);
        }
        if (primaryPowerReading(this.load(hostId)?.power) !== undefined) {
          Row({ space: 8 }) {
            LoadFact({
              text: this.w().power, quiet: true, palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
            LoadFact({
              text: formatWatts(primaryPowerReading(this.load(hostId)?.power)!.watts), quiet: false, palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
          .flexShrink(0);
        }
      }
      .width('100%')
      .margin({ top: 9 });
    }
  }

  @Builder
  private Computer(host: HostSummary) {
    Row({ space: 12 }) {
      Row() {
        HostIcon({ platform: host.platform, iconSize: 20, tint: this.palette.ink });
      }
      .width(20)
      .justifyContent(FlexAlign.Center)
      .margin({ top: 1 });
      Column() {
        Row({ space: 8 }) {
          Text(host.name)
            .fontSize(this.font(TypeSize.row))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .layoutWeight(1);
          this.Needs(host.id, this.several() && this.picked() === host.id);
        }
        .width('100%');
        Row({ space: 6 }) {
          ComputerDot({ host, palette: this.palette, dotSize: 7 });
          Text(this.way(host))
            .fontSize(this.font(TypeSize.facts))
            .fontColor(hostNeedsKettuUpdate(host) ? this.palette.warning : this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .layoutWeight(1);
          if (this.load(host.id)?.battery !== undefined) {
            this.Battery(this.load(host.id)!.battery!);
          }
        }
        .width('100%');
        if (this.measured(host)) {
          this.Meters(host.id);
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .opacity(host.signal === 'offline' ? 0.5 : 1)
    .accessibilityGroup(true)
    .accessibilitySelected(this.several() && this.picked() === host.id)
    .stateStyles({ pressed: this.pressedStyle, normal: this.normalStyle })
    .onClick((): void => this.pick(host.id))
    .bindContextMenu(this.HostMenu(host), ResponseType.LongPress, popContextOptions(this.palette));
  }

  private hostKey(host: HostSummary): string {
    return [host.id, host.name, host.platform, host.signal ?? '', host.connection, host.connectionReason ?? '',
      host.relayOrigin ?? '', host.relayRegion ?? '', host.relayIsOwn === true ? 'own' : ''].join('\u0001');
  }

  @Builder
  private Body() {
    Column() {
      DrawerBar({
        title: this.w().computers, closeLabel: this.w().close, palette: this.palette, isDark: this.isDark,
        textSizeIndex: this.store.textSizeIndex, onClose: (): void => this.onPutAway(),
        trail: (): void => {
          this.Trail();
        },
      });
      if (this.several()) {
        Scroll() {
          this.Cards();
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false })
        .enableScrollInteraction(this.full());
      } else {
        this.Cards();
      }
    }
    .width('100%')
    .height(this.several() ? '100%' : undefined);
  }

  @Builder
  private Cards() {
    Column({ space: 10 }) {
      if (this.several()) {
        Column() {
          this.All();
        }
        .width('100%')
        .borderRadius(DrawerSize.groupRadius)
        .clip(true)
        .backgroundColor(this.palette.card);
      }
      Column() {
        ForEach(this.store.hosts, (host: HostSummary, index: number) => {
          if (index > 0) {
            Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 48 });
          }
          this.Computer(host);
        }, (host: HostSummary, index: number): string => `${index === 0 ? 'first' : ''}${this.hostKey(host)}`);
      }
      .width('100%')
      .borderRadius(DrawerSize.groupRadius)
      .clip(true)
      .backgroundColor(this.palette.card);
      if (!this.several()) {
        Text(this.w().addAnother)
          .fontSize(this.font(TypeSize.facts))
          .fontColor(this.palette.ink3)
          .width('100%')
          .padding({ left: 16, right: 16 });
        Row({ space: 12 }) {
          Row() {
            KettuIcon({ icon: 'plus', iconSize: 18, tint: this.palette.control });
          }
          .width(20)
          .justifyContent(FlexAlign.Center);
          Text(this.w().addComputer)
            .fontSize(this.font(TypeSize.row))
            .fontColor(this.palette.control);
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .padding({ left: 16, right: 16 })
        .borderRadius(DrawerSize.groupRadius)
        .backgroundColor(this.palette.card)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => this.leave((): void => this.links!.addComputer()));
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 12 })
    .onSizeChange((_old: SizeOptions, next: SizeOptions): void => {
      if (typeof next.height === 'number') this.cardsHeight = next.height;
    });
  }

  build() {
    Drawer({
      open: this.open, half: this.rows(false), tall: this.tall(), pulledUp: this.pulledUp,
      anchor: this.anchor, palette: this.palette, isDark: this.isDark, reduceMotion: this.store.reduceMotion,
      closeLabel: this.w().close, onPutAway: (): void => this.onPutAway(),
      content: (): void => {
        this.Body();
      },
    });
  }
}
