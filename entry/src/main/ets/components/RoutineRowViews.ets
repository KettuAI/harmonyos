// Routine list row, status line, and waiting-approval card.
// 1:1 ArkUI port of Kettu for iOS Routines/RoutineRows.swift & RoutineNeeds.swift.

import { nextScheduledRuns, routineRowStatus } from '@kettu/kit';
import type { Routine, RoutineRowStatus, RoutineRunRef } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { PendingBotAsk } from '../state/BotHelpers';
import {
  routineAway,
  routineClock,
  routineRowWhen,
  routineScheduleWords,
  routineWaited,
  routineWeekday,
} from '../state/RoutineFormat';
import type { ThemePalette } from '../theme/Palette';
import { rFmt, routineStrings } from '../theme/RoutineStrings';
import type { AppLanguage } from '../theme/Strings';
import { KettuType, scaledFont } from '../theme/Typography';
import { AgentBubble } from './AgentMark';
import { KettuIcon } from './KettuIcon';

export interface WaitingRoutineNeed {
  hostId: string;
  hostName: string;
  routine: Routine;
  sessionId: string;
  fullSessionId: string;
  since?: number;
  runRef: RoutineRunRef;
}

export function buildWaitingRoutineNeeds(store: AppStore, routines: Routine[]): WaitingRoutineNeed[] {
  const out: WaitingRoutineNeed[] = [];
  for (let i = 0; i < routines.length; i++) {
    const r = routines[i];
    const st = routineRowStatus(r);
    const run = r.activeRun;
    if (st.kind !== 'waiting' || run === undefined || run.sessionId === undefined || run.sessionId.length === 0) {
      continue;
    }
    const hostName = store.hostById(r.hostId)?.name ?? r.hostId;
    out.push({
      hostId: r.hostId,
      hostName,
      routine: r,
      sessionId: run.sessionId,
      fullSessionId: `${r.hostId}/${run.sessionId}`,
      since: st.since,
      runRef: {
        hostId: r.hostId,
        sessionId: run.sessionId,
        routineId: r.id,
        routineName: r.name,
        runTime: run.trigger === 'manual' ? run.startedAt : (run.scheduledFor ?? run.startedAt),
        level: r.scope.level,
      },
    });
  }
  out.sort((a: WaitingRoutineNeed, b: WaitingRoutineNeed): number =>
    (b.since ?? b.routine.activeRun?.startedAt ?? 0) - (a.since ?? a.routine.activeRun?.startedAt ?? 0));
  return out;
}

@Component
export struct RoutineRow {
  @Prop routine: Routine;
  @Prop readOnly: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textSizeIndex: number = 2;
  @Prop nowTick: number = 0;

  onToggle: (enabled: boolean) => void = () => {};
  onOpen: () => void = () => {};
  onOpenRun: (ref: RoutineRunRef) => void = () => {};
  onRunNow: () => void = () => {};
  onDuplicate: () => void = () => {};
  onDelete: () => void = () => {};

  private isOff(): boolean {
    return !this.routine.enabled || this.routine.state === 'off' || this.routine.state === 'done';
  }

  private status(): RoutineRowStatus {
    return routineRowStatus(this.routine);
  }

  private isRunning(): boolean {
    const k = this.status().kind;
    return k === 'running' || k === 'starting' || k === 'queued';
  }

  private toggleDisabled(): boolean {
    if (this.readOnly) return true;
    if (this.routine.state === 'done') {
      const now = this.nowTick > 0 ? this.nowTick : Date.now();
      return nextScheduledRuns(this.routine.trigger.schedule, now, 1).length === 0;
    }
    return false;
  }

  private firstLine(): string {
    const idx = this.routine.prompt.search(/\r?\n/);
    return idx >= 0 ? this.routine.prompt.slice(0, idx) : this.routine.prompt;
  }

  private waitingRunRef(): RoutineRunRef | undefined {
    const st = this.status();
    const run = this.routine.activeRun;
    if (st.kind !== 'waiting' || run === undefined || run.sessionId === undefined || run.sessionId.length === 0) {
      return undefined;
    }
    return {
      hostId: this.routine.hostId,
      sessionId: run.sessionId,
      routineId: this.routine.id,
      routineName: this.routine.name,
      runTime: run.trigger === 'manual' ? run.startedAt : (run.scheduledFor ?? run.startedAt),
      level: this.routine.scope.level,
    };
  }

  private contextMenuItems(): MenuElement[] {
    const s = routineStrings(this.lang);
    const items: MenuElement[] = [];
    if (!this.readOnly && this.routine.activeRun === undefined) {
      items.push({ value: s.runNow, action: (): void => this.onRunNow() });
    }
    if (!this.readOnly) {
      items.push({
        value: this.routine.enabled ? s.turnOff : s.turnOn,
        action: (): void => this.onToggle(!this.routine.enabled),
      });
      items.push({ value: s.duplicate, action: (): void => this.onDuplicate() });
      items.push({ value: s.deleteEllipsis, action: (): void => this.onDelete() });
    }
    return items;
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        AgentBubble({
          agentId: this.routine.agentId,
          agentName: this.routine.agentId,
          isDark: this.isDark,
          bubbleColor: this.palette.subtle,
          ink: this.palette.ink,
          bubbleSize: 32,
        });
        if (this.isRunning()) {
          Column()
            .width(9)
            .height(9)
            .borderRadius(4.5)
            .backgroundColor(this.palette.fox)
            .border({ width: 1.5, color: this.palette.app })
            .offset({ x: 2, y: 2 });
        }
      }
      .margin({ top: 2 })
      .opacity(this.isOff() ? 0.5 : 1);

      Column({ space: 2 }) {
        Row({ space: 10 }) {
          Text(this.routine.name)
            .fontSize(scaledFont(16, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .opacity(this.isOff() ? 0.5 : 1);
          Toggle({ type: ToggleType.Switch, isOn: this.routine.enabled })
            .selectedColor(this.palette.switchOn)
            .enabled(!this.toggleDisabled())
            .onChange((val: boolean): void => {
              if (!this.toggleDisabled() && val !== this.routine.enabled) {
                this.onToggle(val);
              }
            });
        }
        .width('100%')
        .constraintSize({ minHeight: 28 })
        .alignItems(VerticalAlign.Center);

        Text(this.firstLine())
          .fontSize(scaledFont(14.5, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .opacity(this.isOff() ? 0.5 : 1);

        Row({ space: 8 }) {
          Text(routineScheduleWords(this.routine.trigger.schedule, this.lang, true))
            .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          RoutineStatusLine({
            routine: this.routine,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
            nowTick: this.nowTick,
            onOpenRun: this.waitingRunRef() !== undefined
              ? (): void => {
                const ref = this.waitingRunRef();
                if (ref !== undefined) this.onOpenRun(ref);
              }
              : undefined,
          });
        }
        .width('100%')
        .margin({ top: 3 })
        .alignItems(VerticalAlign.Center)
        .opacity(this.isOff() ? 0.5 : 1);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 20, right: 20, top: 10, bottom: 10 })
    .onClick((): void => this.onOpen())
    .bindContextMenu(this.RowContextMenu, ResponseType.LongPress);
  }

  @Builder
  private RowContextMenu() {
    Menu() {
      ForEach(this.contextMenuItems(), (item: MenuElement) => {
        MenuItem({ content: item.value })
          .onClick((): void => item.action());
      }, (item: MenuElement): string => String(item.value));
    }
  }
}

@Component
export struct RoutineStatusLine {
  @Prop routine: Routine;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop nowTick: number = 0;
  onOpenRun?: () => void = undefined;

  private st(): RoutineRowStatus {
    return routineRowStatus(this.routine);
  }

  private now(): number {
    return this.nowTick > 0 ? this.nowTick : Date.now();
  }

  build() {
    Row({ space: 5 }) {
      if (this.st().kind === 'waiting') {
        Column()
          .width(7)
          .height(7)
          .borderRadius(3.5)
          .backgroundColor(this.palette.attDot);
        Text(this.st().since !== undefined
          ? rFmt(routineStrings(this.lang).waitingSince, { time: routineClock(this.st().since!) })
          : routineStrings(this.lang).waitingForYou)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.att)
          .maxLines(1);
        if (this.onOpenRun !== undefined) {
          Text(routineStrings(this.lang).openRun)
            .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .margin({ left: 3 })
            .onClick((): void => {
              if (this.onOpenRun !== undefined) this.onOpenRun();
            });
        }
      } else if (this.st().kind === 'starting') {
        Column().width(7).height(7).borderRadius(3.5).backgroundColor(this.palette.fox);
        Text(routineStrings(this.lang).starting)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
      } else if (this.st().kind === 'queued') {
        Column().width(7).height(7).borderRadius(3.5).backgroundColor(this.palette.fox);
        Text(routineStrings(this.lang).queued)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
      } else if (this.st().kind === 'running') {
        Column().width(7).height(7).borderRadius(3.5).backgroundColor(this.palette.fox);
        Text(this.st().since !== undefined
          ? rFmt(routineStrings(this.lang).runningFor, { elapsed: routineWaited(this.st().since!, this.lang, this.now()) })
          : routineStrings(this.lang).running)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
      } else if (this.st().kind === 'failed') {
        KettuIcon({ icon: 'alert-circle', iconSize: 13, tint: this.palette.danger });
        Text(this.st().at !== undefined
          ? rFmt(routineStrings(this.lang).failedWhy, { why: routineWeekday(this.st().at!, this.lang, this.now()) })
          : routineStrings(this.lang).failed)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.danger)
          .maxLines(1);
      } else if (this.st().kind === 'paused') {
        KettuIcon({ icon: 'pause', iconSize: 13, tint: this.palette.warning });
        Text(this.st().reached === true
          ? routineStrings(this.lang).pausedReached
          : routineStrings(this.lang).pausedNear)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.warning)
          .maxLines(1);
      } else if (this.st().kind === 'next' && this.st().at !== undefined) {
        Text(routineRowWhen(this.st().at!, this.lang, this.now()))
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1);
        Text(`· ${routineAway(this.st().at!, this.lang, this.now())}`)
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.faint)
          .maxLines(1);
      } else {
        Text(this.routine.state === 'done'
          ? routineStrings(this.lang).done
          : (this.st().at !== undefined
            ? rFmt(routineStrings(this.lang).lastRan, { when: routineRowWhen(this.st().at!, this.lang, this.now()) })
            : routineStrings(this.lang).neverRun))
          .fontSize(scaledFont(KettuType.facts.size, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1);
      }
    }
    .alignItems(VerticalAlign.Center);
  }
}

/** Waiting-runs card (mirroring NeedsYouCard for RoutineNeeds on RoutinesView & RoutinePage). */
@Component
export struct RoutineNeedsCard {
  @ObjectLink store: AppStore;
  @Prop items: WaitingRoutineNeed[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @State selectedIndex: number = 0;
  @State busy: boolean = false;

  onOpenRun: (ref: RoutineRunRef) => void = () => {};

  private current(): WaitingRoutineNeed | undefined {
    if (this.items.length === 0) return undefined;
    const idx = this.selectedIndex >= 0 && this.selectedIndex < this.items.length ? this.selectedIndex : 0;
    return this.items[idx];
  }

  private currentAsk(): PendingBotAsk | undefined {
    const item = this.current();
    if (item === undefined) return undefined;
    return this.store.botPendingAsks[item.fullSessionId];
  }

  private step(delta: number): void {
    if (this.items.length <= 1) return;
    this.selectedIndex = (this.selectedIndex + delta + this.items.length) % this.items.length;
  }

  private async answer(ask: PendingBotAsk, approve: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      await this.store.answerPendingBotAsk(ask, approve);
    } catch { /* ignore */ }
    this.busy = false;
  }

  build() {
    if (this.current() !== undefined) {
      Column({ space: 10 }) {
        Row({ space: 7 }) {
          Column()
            .width(7)
            .height(7)
            .borderRadius(3.5)
            .backgroundColor(this.palette.attDot);
          Text(`${this.current()!.routine.name} · ${this.current()!.hostName}`)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.att)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          if (this.items.length > 1) {
            Row({ space: 4 }) {
              Stack() {
                KettuIcon({ icon: 'chevron-left', iconSize: 12, tint: this.palette.ink2 });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.step(-1));
              Text(`${(this.selectedIndex % this.items.length) + 1}/${this.items.length}`)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Stack() {
                KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.ink2 });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.step(1));
            }
          }
        }
        .width('100%')
        .onClick((): void => this.onOpenRun(this.current()!.runRef));

        Text(this.currentAsk()?.headline ?? routineStrings(this.lang).waitingForYou)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .onClick((): void => this.onOpenRun(this.current()!.runRef));

        Row({ space: 8 }) {
          if (this.currentAsk() !== undefined && this.currentAsk()!.approveOptionId !== undefined) {
            Button(routineStrings(this.lang).declineAction)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .borderRadius(9)
              .height(34)
              .layoutWeight(1)
              .enabled(!this.busy)
              .onClick((): void => {
                const ask = this.currentAsk();
                if (ask !== undefined) void this.answer(ask, false);
              });
            Button(routineStrings(this.lang).approveAction)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(9)
              .height(34)
              .layoutWeight(1)
              .enabled(!this.busy)
              .onClick((): void => {
                const ask = this.currentAsk();
                if (ask !== undefined) void this.answer(ask, true);
              });
          } else {
            Button(routineStrings(this.lang).openRun)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(9)
              .height(34)
              .layoutWeight(1)
              .onClick((): void => this.onOpenRun(this.current()!.runRef));
          }
        }
        .width('100%');
      }
      .width('100%')
      .padding(14)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 1, color: this.palette.attRing });
    }
  }
}
