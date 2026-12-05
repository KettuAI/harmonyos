// In-session confirmation card and settled summary line for `routine_change` entries.
// 1:1 ArkUI port of Kettu for iOS Routines/RoutineChangeCards.swift.

import { ROUTINE_WORKING_RUNS } from '@kettu/kit';
import type {
  RoutineChangeAction,
  RoutineChangeCardFields,
  RoutineChangeDecision,
  RoutineChangeEntry,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  routineLevelName,
  routineMinutesText,
  routineScheduleWords,
} from '../state/RoutineFormat';
import type { ThemePalette } from '../theme/Palette';
import { rFmt, RoutineFmtVars, routineStrings } from '../theme/RoutineStrings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

type DiffField =
  | 'name'
  | 'enabled'
  | 'schedule'
  | 'project'
  | 'agent'
  | 'scope'
  | 'permissionMode'
  | 'allowSubsessions'
  | 'timeLimit';

interface DiffRow {
  field: DiffField;
  label: string;
  from?: string;
  to: string;
  danger: boolean;
}

function formatCardField(
  store: AppStore,
  hostId: string,
  field: DiffField,
  routine: RoutineChangeCardFields,
  lang: AppLanguage,
): string {
  const s = routineStrings(lang);
  switch (field) {
    case 'name': return routine.name;
    case 'enabled': return routine.enabled ? s.on : s.off;
    case 'schedule': return routineScheduleWords(routine.schedule, lang, false);
    case 'project':
      return routine.projectPath !== undefined && routine.projectPath.length > 0
        ? store.projectNameFor(hostId, routine.projectPath)
        : s.noProject;
    case 'agent': {
      const parts: string[] = [store.agentNameFor(hostId, routine.agentId)];
      if (routine.model !== undefined && routine.model.length > 0) parts.push(routine.model);
      if (routine.effort !== undefined && routine.effort.length > 0) parts.push(routine.effort);
      return parts.join(' · ');
    }
    case 'scope': {
      const level = routineLevelName(routine.scope.level, lang);
      const web = routine.scope.web ? s.usesWeb : s.noWeb;
      return `${level} · ${web}`;
    }
    case 'permissionMode': {
      if (routine.permissionMode === 'ask') return s.modeAsk;
      if (routine.permissionMode === 'accept-edits') return s.modeAcceptEdits;
      if (routine.permissionMode === 'auto') return s.modeAuto;
      if (routine.permissionMode === 'full-access') return s.modeFullAccess;
      return routine.permissionMode ?? s.followScope;
    }
    case 'allowSubsessions':
      return routine.allowSubsessions === true ? s.allowed : s.notAllowed;
    case 'timeLimit':
      return routineMinutesText(routine.timeLimitMinutes, lang);
  }
}

function fieldLabel(field: DiffField, lang: AppLanguage): string {
  const s = routineStrings(lang);
  switch (field) {
    case 'name': return s.nameLabel;
    case 'enabled': return s.stateLabel;
    case 'schedule': return s.scheduleHeader;
    case 'project': return s.projectLabel;
    case 'agent': return s.agentLabel;
    case 'scope': return s.permissionsHeader;
    case 'permissionMode': return s.sessionPermModeLabel;
    case 'allowSubsessions': return s.subsessionsLabel;
    case 'timeLimit': return s.timeLimit;
  }
}

function fieldsForAction(action: RoutineChangeAction): DiffField[] {
  if (action === 'create') {
    return ['name', 'schedule', 'project', 'agent', 'scope', 'permissionMode', 'allowSubsessions', 'timeLimit'];
  }
  if (action === 'update') {
    return ['name', 'enabled', 'schedule', 'project', 'agent', 'scope', 'permissionMode', 'allowSubsessions', 'timeLimit'];
  }
  if (action === 'delete') {
    return ['name', 'schedule', 'project', 'agent'];
  }
  return ['name', 'scope', 'permissionMode', 'allowSubsessions'];
}

export function buildRoutineChangeRows(
  store: AppStore,
  hostId: string,
  entry: RoutineChangeEntry,
  lang: AppLanguage,
): DiffRow[] {
  const fields = fieldsForAction(entry.action);
  const out: DiffRow[] = [];
  for (let i = 0; i < fields.length; i++) {
    const f = fields[i];
    if (entry.before === undefined) {
      if (f === 'permissionMode' && entry.routine.permissionMode === undefined) continue;
      if (f === 'allowSubsessions' && entry.routine.allowSubsessions !== true) continue;
    }
    const to = formatCardField(store, hostId, f, entry.routine, lang);
    const from = entry.before !== undefined ? formatCardField(store, hostId, f, entry.before, lang) : undefined;
    if (entry.before !== undefined && f !== 'name' && from === to) continue;
    out.push({
      field: f,
      label: fieldLabel(f, lang),
      from: from === to ? undefined : from,
      to,
      danger: f === 'permissionMode' && entry.routine.permissionMode === 'full-access',
    });
  }
  return out;
}

@Component
export struct RoutineChangeDockBody {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop entry: RoutineChangeEntry;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @State promptExpanded: boolean = false;

  private rows(): DiffRow[] {
    return buildRoutineChangeRows(this.store, this.hostId, this.entry, this.lang);
  }

  private promptChanged(): boolean {
    return this.entry.before !== undefined && this.entry.before.prompt !== this.entry.routine.prompt;
  }

  private showPrompt(): boolean {
    if (this.entry.action !== 'create' && !this.promptChanged()) return false;
    return this.entry.routine.prompt.length > 0 || (this.entry.before?.prompt.length ?? 0) > 0;
  }

  private promptIsLong(): boolean {
    const cur = this.entry.routine.prompt;
    const prev = this.promptChanged() ? (this.entry.before?.prompt ?? '') : '';
    return cur.length > 120 || cur.includes('\n') || prev.length > 120 || prev.includes('\n');
  }

  private footerNote(): string {
    const s = routineStrings(this.lang);
    if (this.entry.action === 'delete') {
      const n = this.entry.sessions ?? 0;
      return n > 0 ? rFmt(s.deleteWithSessions, { count: n }) : s.deleteNoSessions;
    }
    if (this.entry.action === 'run') {
      return rFmt(s.runSlotNote, { slots: ROUTINE_WORKING_RUNS });
    }
    return '';
  }

  build() {
    Column({ space: 6 }) {
      ForEach(this.rows(), (row: DiffRow) => {
        Row({ space: 8 }) {
          Text(row.label)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .width(86);
          if (row.from !== undefined) {
            Text(`${row.from} → ${row.to}`)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(row.danger ? this.palette.dangerStrong : this.palette.ink)
              .layoutWeight(1);
          } else {
            Text(row.to)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(row.field === 'name' ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(row.danger ? this.palette.dangerStrong : this.palette.ink)
              .layoutWeight(1);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Top);
      }, (row: DiffRow): string => row.field);

      if (this.showPrompt()) {
        Row({ space: 8 }) {
          Text(routineStrings(this.lang).promptHeader)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .width(86);
          Column({ space: 4 }) {
            if (this.promptChanged() && (this.entry.before?.prompt.length ?? 0) > 0) {
              Text(this.entry.before!.prompt)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .decoration({ type: TextDecorationType.LineThrough, color: this.palette.ink3 })
                .maxLines(this.promptExpanded ? 99 : 3)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            if (this.entry.routine.prompt.length > 0) {
              Text(this.entry.routine.prompt)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .maxLines(this.promptExpanded ? 99 : 3)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            if (this.promptIsLong()) {
              Text(this.promptExpanded ? routineStrings(this.lang).showLess : routineStrings(this.lang).showAll)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control)
                .onClick((): void => {
                  this.promptExpanded = !this.promptExpanded;
                });
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .alignItems(VerticalAlign.Top);
      }

      if (this.footerNote().length > 0) {
        Text(this.footerNote())
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .margin({ top: 2 })
          .width('100%');
      }
    }
    .width('100%')
    .padding(10)
    .borderRadius(12)
    .backgroundColor(this.palette.subtle);
  }
}

@Component
export struct RoutineChangeEntryView {
  @ObjectLink store: AppStore;
  @Prop sessionId: string = '';
  @Prop hostId: string = '';
  @Prop hostName: string = '';
  @Prop agentName: string = '';
  @Prop entry: RoutineChangeEntry;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop answersInDock: boolean = true;
  @State busy: boolean = false;

  onOpenRoutine: (hostId: string, routineId: string) => void = () => {};

  private titleText(): string {
    const s = routineStrings(this.lang);
    if (this.entry.action === 'create') return s.changeCreateTitle;
    if (this.entry.action === 'update') return s.changeUpdateTitle;
    if (this.entry.action === 'delete') return s.changeDeleteTitle;
    return s.changeRunTitle;
  }

  private whoText(): string {
    const s = routineStrings(this.lang);
    const vars: RoutineFmtVars = { agent: this.agentName, computer: this.hostName };
    if (this.entry.action === 'create') return rFmt(s.changeCreateWho, vars);
    if (this.entry.action === 'update') return rFmt(s.changeUpdateWho, vars);
    if (this.entry.action === 'delete') return rFmt(s.changeDeleteWho, vars);
    return rFmt(s.changeRunWho, vars);
  }

  private confirmLabel(): string {
    const s = routineStrings(this.lang);
    if (this.entry.action === 'create') return s.createAction;
    if (this.entry.action === 'update') return s.changeAction;
    if (this.entry.action === 'delete') return s.deleteAction;
    return s.runAction;
  }

  private settledLineText(): string {
    const s = routineStrings(this.lang);
    const out = this.entry.outcome;
    const name = this.entry.routine.name;
    let phrase: string;
    if (out?.kind === 'done') {
      if (this.entry.action === 'create') phrase = rFmt(s.settledCreated, { name });
      else if (this.entry.action === 'update') phrase = rFmt(s.settledUpdated, { name });
      else if (this.entry.action === 'delete') phrase = rFmt(s.settledDeleted, { name });
      else phrase = rFmt(s.settledRun, { name });
    } else {
      if (this.entry.action === 'create') phrase = rFmt(s.settledNotCreated, { name });
      else if (this.entry.action === 'update') phrase = rFmt(s.settledNotUpdated, { name });
      else if (this.entry.action === 'delete') phrase = rFmt(s.settledNotDeleted, { name });
      else phrase = rFmt(s.settledNotRun, { name });
    }
    if (out?.kind === 'expired') return `${phrase} · ${s.noteExpired}`;
    if (out?.kind === 'ended') return `${phrase} · ${s.noteEnded}`;
    if (out?.kind === 'failed' && (out.message?.length ?? 0) > 0) return `${phrase} · ${out.message!}`;
    return phrase;
  }

  private openRoutineId(): string {
    if (this.entry.outcome?.kind === 'done' && this.entry.action !== 'delete') {
      return this.entry.outcome.routineId ?? this.entry.routineId ?? '';
    }
    return '';
  }

  private async submit(decision: RoutineChangeDecision): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      await this.store.answerRoutineChange(this.sessionId, this.entry.id, decision);
    } catch { /* ignore */ }
    this.busy = false;
  }

  build() {
    if (this.entry.outcome !== undefined) {
      // Settled single-line summary (RoutineChangeLine)
      Row({ space: 7 }) {
        KettuIcon({
          icon: this.entry.outcome.kind === 'done' ? 'check-circle' : 'x-circle',
          iconSize: 14,
          tint: this.entry.outcome.kind === 'done'
            ? this.palette.ok
            : (this.entry.outcome.kind === 'failed' ? this.palette.dangerStrong : this.palette.threadFaint),
        });
        Text(this.settledLineText())
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.threadMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        if (this.openRoutineId().length > 0) {
          Row({ space: 3 }) {
            Text(routineStrings(this.lang).openAction)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control);
            KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.control });
          }
          .onClick((): void => this.onOpenRoutine(this.hostId, this.openRoutineId()));
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 24 })
      .padding({ top: 4, bottom: 4 });
    } else {
      // Waiting confirmation card (RoutineChangeCard)
      Column({ space: 10 }) {
        Row({ space: 9 }) {
          KettuIcon({
            icon: 'routines',
            iconSize: 19,
            tint: this.entry.action === 'delete' ? this.palette.dangerStrong : this.palette.ink2,
          })
            .margin({ top: 2 });
          Column({ space: 2 }) {
            Text(this.titleText())
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(this.whoText())
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.threadMuted);
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .alignItems(VerticalAlign.Top);

        if (this.entry.routineId !== undefined && this.entry.routineId.length > 0) {
          Row({ space: 4 }) {
            Text(routineStrings(this.lang).viewInRoutines)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control);
            KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.control });
          }
          .onClick((): void => this.onOpenRoutine(this.hostId, this.entry.routineId!));
        }

        if (!this.answersInDock) {
          RoutineChangeDockBody({
            store: this.store,
            hostId: this.hostId,
            entry: this.entry,
            palette: this.palette,
            lang: this.lang,
          });
          Row({ space: 8 }) {
            Button(routineStrings(this.lang).dontAction)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .height(38)
              .layoutWeight(1)
              .enabled(!this.busy && this.store.isHostConnected(this.hostId))
              .onClick((): void => { void this.submit('decline'); });
            Button(this.confirmLabel())
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.entry.action === 'delete' ? this.palette.dangerStrong : this.palette.primaryInk)
              .backgroundColor(this.entry.action === 'delete' ? this.palette.dangerTint : this.palette.primaryBg)
              .borderRadius(10)
              .height(38)
              .layoutWeight(1)
              .enabled(!this.busy && this.store.isHostConnected(this.hostId))
              .onClick((): void => { void this.submit('confirm'); });
          }
          .width('100%');
        }
      }
      .width('100%')
      .padding(14)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 1, color: this.palette.attRing });
    }
  }
}
