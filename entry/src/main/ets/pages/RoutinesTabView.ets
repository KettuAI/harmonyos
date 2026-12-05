// Routines main tab view (empty state + populated On/Off sections per computer).
// 1:1 ArkUI port of Kettu for iOS Routines/RoutinesView.swift & RoutinesEmpty.swift.

import {
  ROUTINE_EXAMPLE_DEFS,
  routineNext,
  routinesOff,
  routinesOn,
} from '@kettu/kit';
import type {
  HostSummary,
  Routine,
  RoutineExampleDef,
  RoutineRunRef,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  routineAt,
  routineScheduleWords,
  routineScopeText,
} from '../state/RoutineFormat';
import type { ThemePalette } from '../theme/Palette';
import { rFmt, routineExampleCopy, routineStrings } from '../theme/RoutineStrings';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import {
  buildWaitingRoutineNeeds,
  RoutineNeedsCard,
  RoutineRow,
  WaitingRoutineNeed,
} from '../components/RoutineRowViews';

interface HostRoutineGroup {
  host: HostSummary;
  routines: Routine[];
}

@Component
export struct RoutinesTabView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop bottomSpace: number = 96;
  @Prop allHosts: boolean = false;

  @State refreshing: boolean = false;
  @State nowTick: number = Date.now();
  @State deletingRoutine: Routine | undefined = undefined;

  onOpenRoutine: (hostId: string, routineId: string) => void = () => {};
  onNewRoutine: (exampleId: string) => void = () => {};
  onOpenRun: (ref: RoutineRunRef) => void = () => {};
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};

  private scroller: Scroller = new Scroller();
  private lastScrollY: number = 0;
  private tickerId: number = -1;

  aboutToAppear(): void {
    void this.store.refreshRoutines();
    this.syncWaitingAsks();
    this.tickerId = setInterval((): void => {
      this.nowTick = Date.now();
    }, 30_000);
  }

  aboutToDisappear(): void {
    if (this.tickerId >= 0) {
      clearInterval(this.tickerId);
      this.tickerId = -1;
    }
  }

  private targetHosts(): HostSummary[] {
    if (this.allHosts) return this.store.hosts;
    const only = this.store.selectedHostId;
    if (only !== null) {
      const found = this.store.hostById(only);
      return found !== undefined ? [found] : [];
    }
    return this.store.hosts;
  }

  private loadedGroups(): HostRoutineGroup[] {
    // Reference routinesRevision so ArkUI re-evaluates on live routine events.
    const _rev = this.store.routinesRevision;
    void _rev;
    const hosts = this.targetHosts();
    const out: HostRoutineGroup[] = [];
    for (let i = 0; i < hosts.length; i++) {
      const list = this.store.routinesForHost(hosts[i].id);
      if (list !== undefined) {
        out.push({ host: hosts[i], routines: list });
      }
    }
    return out;
  }

  private allRoutines(): Routine[] {
    const groups = this.loadedGroups();
    const out: Routine[] = [];
    for (let i = 0; i < groups.length; i++) {
      for (let j = 0; j < groups[i].routines.length; j++) {
        out.push(groups[i].routines[j]);
      }
    }
    return out;
  }

  private isEmptyState(): boolean {
    const hosts = this.targetHosts();
    const connected = hosts.filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
    if (connected.length === 0) return false;
    for (let i = 0; i < connected.length; i++) {
      const list = this.store.routinesForHost(connected[i].id);
      if (list === undefined || list.length > 0) return false;
    }
    return this.allRoutines().length === 0;
  }

  private isReading(): boolean {
    return this.loadedGroups().length === 0 &&
      this.targetHosts().some((h: HostSummary): boolean => this.store.isHostConnected(h.id));
  }

  private onGroups(): HostRoutineGroup[] {
    const out: HostRoutineGroup[] = [];
    const groups = this.loadedGroups();
    for (let i = 0; i < groups.length; i++) {
      const on = routinesOn(groups[i].routines);
      if (on.length > 0) out.push({ host: groups[i].host, routines: on });
    }
    return out;
  }

  private offGroups(): HostRoutineGroup[] {
    const out: HostRoutineGroup[] = [];
    const groups = this.loadedGroups();
    for (let i = 0; i < groups.length; i++) {
      const off = routinesOff(groups[i].routines);
      if (off.length > 0) out.push({ host: groups[i].host, routines: off });
    }
    return out;
  }

  private unreadHosts(): HostSummary[] {
    const _rev = this.store.routinesRevision;
    void _rev;
    return this.targetHosts().filter((h: HostSummary): boolean => this.store.routinesForHost(h.id) === undefined);
  }

  private waitingNeeds(): WaitingRoutineNeed[] {
    return buildWaitingRoutineNeeds(this.store, this.allRoutines());
  }

  private syncWaitingAsks(): void {
    const waiting = this.allRoutines().filter((r: Routine): boolean => r.activeRun?.status === 'waiting');
    if (waiting.length > 0) {
      this.store.refreshPendingRoutineAsks(waiting);
    }
  }

  private async doRefresh(): Promise<void> {
    this.refreshing = true;
    try {
      await this.store.refreshRoutines();
      this.syncWaitingAsks();
    } finally {
      this.refreshing = false;
    }
  }

  private confirmDelete(routine: Routine): void {
    const s = routineStrings(this.strings.language);
    const title = rFmt(s.deleteConfirmTitle, { name: routine.name });
    const msg = routine.sessions === 0
      ? s.deleteNoSessions
      : rFmt(s.deleteWithSessions, { count: routine.sessions });
    this.getUIContext().showAlertDialog({
      title,
      message: msg,
      autoCancel: true,
      primaryButton: {
        value: s.cancelAction,
        action: (): void => {},
      },
      secondaryButton: {
        value: s.deleteAction,
        fontColor: this.palette.dangerStrong,
        action: (): void => {
          void this.store.deleteRoutine(routine.hostId, routine.id).catch((): void => {});
        },
      },
    });
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      Scroll(this.scroller) {
        Column({ space: 0 }) {
          if (this.isEmptyState()) {
            this.EmptyBody();
          } else {
            this.PopulatedBody();
          }
          Column().height(this.bottomSpace);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .onDidScroll((): void => {
        const y = this.scroller.currentOffset()?.yOffset ?? 0;
        const delta = y - this.lastScrollY;
        this.lastScrollY = y;
        this.onDockScroll(delta, y <= 2);
      });
    }
    .onRefreshing((): void => {
      void this.doRefresh();
    })
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }

  // MARK: Empty state (1:1 with iOS RoutinesEmpty.swift & reference screenshot)

  @Builder
  private EmptyBody() {
    Column({ space: 0 }) {
      // TabHello title + description
      Column({ space: 6 }) {
        Text(routineStrings(this.strings.language).noRoutinesYet)
          .fontSize(scaledFont(28, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .width('100%');
        Text(routineStrings(this.strings.language).emptyDescription)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .lineHeight(scaledFont(23, this.store.textSizeIndex))
          .width('100%');
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10 });

      // Inline primary CTA button ("+ 新建定时任务")
      Row({ space: 7 }) {
        KettuIcon({ icon: 'plus', iconSize: 17, tint: this.palette.primaryInk });
        Text(routineStrings(this.strings.language).newRoutine)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk);
      }
      .padding({ left: 16, right: 18, top: 11, bottom: 11 })
      .margin({ left: 20, top: 16 })
      .borderRadius(12)
      .backgroundColor(this.palette.primaryBg)
      .onClick((): void => this.onNewRoutine(''));

      // "Start from an example" section
      Text(routineStrings(this.strings.language).startFromExample)
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3)
        .margin({ left: 20, right: 20, top: 28, bottom: 10 });

      Column({ space: 0 }) {
        ForEach(ROUTINE_EXAMPLE_DEFS, (ex: RoutineExampleDef, idx: number) => {
          if (idx > 0) {
            Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 64 });
          }
          this.ExampleRow(ex);
        }, (ex: RoutineExampleDef): string => ex.id);
      }
      .width('calc(100% - 32vp)')
      .margin({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });

      // Footnote
      Text(routineStrings(this.strings.language).emptyFooter)
        .fontSize(scaledFont(11.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .lineHeight(scaledFont(17, this.store.textSizeIndex))
        .margin({ left: 18, right: 18, top: 12 });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private ExampleRow(ex: RoutineExampleDef) {
    Row({ space: 10 }) {
      // Rounded square tile matching iOS Tile(icon:)
      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: ex.icon, iconSize: 19, tint: this.palette.iconInk });
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor(this.palette.subtle)
      .border({ width: 0.5, color: this.palette.line });

      Column({ space: 2 }) {
        Text(routineExampleCopy(ex.id, this.strings.language).name)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text(`${routineScheduleWords(ex.schedule, this.strings.language, true)} · ${routineScopeText(ex.scope, this.strings.language)}`)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Text(routineStrings(this.strings.language).useExample)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .padding({ left: 11, right: 11, top: 6, bottom: 6 })
        .borderRadius(9)
        .backgroundColor(this.palette.subtle)
        .border({ width: 0.75, color: this.palette.lineStrong })
        .onClick((): void => this.onNewRoutine(ex.id));
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 11, bottom: 11 })
    .alignItems(VerticalAlign.Center);
  }

  // MARK: Populated state

  @Builder
  private PopulatedBody() {
    Column({ space: 0 }) {
      this.HelloHeader();

      if (this.waitingNeeds().length > 0) {
        Column() {
          RoutineNeedsCard({
            store: this.store,
            items: this.waitingNeeds(),
            palette: this.palette,
            lang: this.strings.language,
            onOpenRun: (ref: RoutineRunRef): void => this.onOpenRun(ref),
          });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 4 });
      }

      // On sections per computer
      ForEach(this.onGroups(), (group: HostRoutineGroup) => {
        this.HostSectionHeader(routineStrings(this.strings.language).on, group.routines.length, group.host);
        ForEach(group.routines, (routine: Routine) => {
          this.RoutineListRow(group.host, routine);
        }, (routine: Routine): string => `${routine.hostId}/${routine.id}/${routine.updatedAt}/${routine.enabled}/${routine.state}/${routine.activeRun?.status ?? ''}`);
      }, (group: HostRoutineGroup): string => `on:${group.host.id}`);

      // Off sections per computer
      ForEach(this.offGroups(), (group: HostRoutineGroup) => {
        this.HostSectionHeader(routineStrings(this.strings.language).off, group.routines.length, group.host);
        ForEach(group.routines, (routine: Routine) => {
          this.RoutineListRow(group.host, routine);
        }, (routine: Routine): string => `${routine.hostId}/${routine.id}/${routine.updatedAt}/${routine.enabled}/${routine.state}/${routine.activeRun?.status ?? ''}`);
      }, (group: HostRoutineGroup): string => `off:${group.host.id}`);

      // Unread / offline hosts
      if (this.unreadHosts().length > 0) {
        Column({ space: 8 }) {
          ForEach(this.unreadHosts(), (host: HostSummary) => {
            this.UnreadHostLine(host);
          }, (host: HostSummary): string => host.id);
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 18 });
      }

      // Action error notice if any
      if (this.store.routineActionError.length > 0) {
        Row({ space: 8 }) {
          Text(this.store.routineActionError)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.danger)
            .layoutWeight(1);
          KettuIcon({ icon: 'close', iconSize: 15, tint: this.palette.ink3 })
            .onClick((): void => { this.store.routineActionError = ''; });
        }
        .width('calc(100% - 32vp)')
        .margin({ left: 16, right: 16, top: 12 })
        .padding(10)
        .borderRadius(10)
        .backgroundColor(this.palette.dangerTint);
      }

      // Footer note
      Text(routineStrings(this.strings.language).routinesFooter)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .lineHeight(scaledFont(18.5, this.store.textSizeIndex))
        .padding({ left: 20, right: 20, top: 14 });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  private helloTitle(): string {
    const s = routineStrings(this.strings.language);
    if (this.isReading()) return s.routines;
    const onCount = routinesOn(this.allRoutines()).length;
    if (onCount === 0) return s.noRoutinesOn;
    return rFmt(s.routinesOnCount, { count: onCount });
  }

  @Builder
  private HelloHeader() {
    Column({ space: 6 }) {
      Text(this.helloTitle())
        .fontSize(scaledFont(28, this.store.textSizeIndex))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.palette.ink)
        .width('100%');

      if (this.isReading()) {
        Row({ space: 8 }) {
          LoadingProgress().width(16).height(16).color(this.palette.ink3);
          Text(routineStrings(this.strings.language).readingRoutines)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
      } else if (routineNext(routinesOn(this.allRoutines())) !== undefined &&
          routineNext(routinesOn(this.allRoutines()))!.nextRunAt !== undefined) {
        Row({ space: 5 }) {
          Text(routineStrings(this.strings.language).nextPrefix)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
          Text(routineNext(routinesOn(this.allRoutines()))!.name)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
          Text(routineAt(
            routineNext(routinesOn(this.allRoutines()))!.nextRunAt!,
            this.strings.language,
            this.nowTick,
          ))
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 10, bottom: 6 });
  }

  @Builder
  private HostSectionHeader(title: string, count: number, host: HostSummary) {
    Row({ space: 6 }) {
      Text(title)
        .fontSize(scaledFont(KettuType.section.size, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);
      Text(`${count}`)
        .fontSize(scaledFont(KettuType.section.size, this.store.textSizeIndex))
        .fontColor(this.palette.faint);
      Blank();
      Row({ space: 5 }) {
        HostIcon({ platform: host.platform, iconSize: 12, tint: this.palette.ink3 });
        Text(host.name)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .opacity(this.store.isHostConnected(host.id) ? 1 : 0.6);
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 4 });
  }

  @Builder
  private RoutineListRow(host: HostSummary, routine: Routine) {
    RoutineRow({
      routine,
      readOnly: !this.store.isHostConnected(host.id),
      palette: this.palette,
      lang: this.strings.language,
      isDark: this.isDark,
      textSizeIndex: this.store.textSizeIndex,
      nowTick: this.nowTick,
      onToggle: (enabled: boolean): void => {
        void this.store.updateRoutine(host.id, routine.id, { enabled }).catch((): void => {});
      },
      onOpen: (): void => this.onOpenRoutine(host.id, routine.id),
      onOpenRun: (ref: RoutineRunRef): void => this.onOpenRun(ref),
      onRunNow: (): void => {
        void this.store.runRoutineNow(host.id, routine).catch((): void => {});
      },
      onDuplicate: (): void => {
        const copyName = rFmt(routineStrings(this.strings.language).copySuffix, { name: routine.name });
        void this.store.duplicateRoutine(host.id, routine, copyName).catch((): void => {});
      },
      onDelete: (): void => this.confirmDelete(routine),
    });
  }

  @Builder
  private UnreadHostLine(host: HostSummary) {
    Row({ space: 7 }) {
      HostIcon({ platform: host.platform, iconSize: 13, tint: this.palette.ink3 });
      Text(this.unreadHostMessage(host))
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .layoutWeight(1);
      if (this.store.isHostConnected(host.id) && this.store.routineErrorsByHost[host.id] === undefined) {
        LoadingProgress().width(14).height(14).color(this.palette.ink3);
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }

  private unreadHostMessage(host: HostSummary): string {
    const s = routineStrings(this.strings.language);
    const err = this.store.routineErrorsByHost[host.id];
    if (err !== undefined && err.length > 0) {
      return rFmt(s.hostReadFailed, { host: host.name, error: err });
    }
    if (this.store.isHostConnected(host.id)) {
      return rFmt(s.readingOnHost, { host: host.name });
    }
    return rFmt(s.hostOfflineList, { host: host.name });
  }
}
