// Liquid-glass bottom approval & action dock for Workflow Tasks,
// ported 1:1 from Kettu for iOS TaskDock.swift.
// Handles review, person, asking, blocked, stuck, and end_merge TaskNeedSummary
// items with multi-item paging.

import {
  actionableTaskNeeds,
  AnswerPause,
  rawSessionIdOf,
  shownTaskNeedIndex,
  taskNeedKey,
  workflowStepDisplayName,
} from '@kettu/kit';
import type {
  AskedRequest,
  DockEntry,
  HandedDocument,
  RoundView,
  TaskNeedSummary,
  TaskViewSummary,
  WorkflowOutcome,
  WorkflowStep,
} from '@kettu/kit';
import { HOST_FOREGROUND_KEY, KEYBOARD_UP_KEY, SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import { ownAnswers } from '../state/HostSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import {
  blockedReasonText,
  stuckReasonText,
  workflowCopy,
} from '../theme/WorkflowStrings';
import { withStep, workflowRunCopy } from '../theme/WorkflowRunStrings';
import { scaledFont } from '../theme/Typography';
import { ANSWER_WAIT_OPACITY } from './AnswerSwitch';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

@Component
export struct TaskDock {
  @Prop @Watch('onTaskViewChange') taskView: TaskViewSummary;
  @Prop hostId: string = '';
  @Prop hostOnline: boolean = true;
  @Prop busy: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textSizeIndex: number = 2;
  /** Full or raw session id when embedded inside a step session; suppresses duplicate asking needs and folds on same-session open. */
  @Prop currentSessionId: string = '';
  /** How these needs came to stand here; read once, when the dock comes up. */
  arrival: DockEntry = 'asked';
  onFold?: () => void;
  onReview?: (roundId: string, approve: boolean, note?: string) => void;
  onAnswer?: (roundId: string, outcome: string, note?: string) => void;
  onRetryStep?: (stepId: string, note?: string) => void;
  onCancelTask?: () => void;
  onOpenSession?: (sessionId: string) => void;
  onOpenDocument?: (artifactId: string, version: number, title: string, reviewRoundId?: string) => void;

  /** The step the page was opened for: what waits there comes up first. */
  @Prop focusStepId: string = '';
  /** Key of the need on screen, kept until that need no longer waits. */
  @State shownKey: string = '';
  @State noteText: string = '';
  /** Newly shown or switched task dock buttons wait a moment before taking taps; see `AnswerPause`. */
  @State answersWait: boolean = false;
  @State private dockWidth: number = 0;
  @StorageProp(KEYBOARD_UP_KEY) @Watch('onKeyboardChanged') keyboardUp: boolean = false;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  @StorageProp(SYSTEM_FONT_SCALE_KEY) systemFontScale: number = 1;
  private lastTaskId: string = '';
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
  });

  aboutToAppear(): void {
    this.lastTaskId = `${this.hostId}/${this.taskView.summary.id}`;
    const asked = this.focusStepId.length === 0 ? undefined
      : this.items().find((need: TaskNeedSummary): boolean => need.stepId === this.focusStepId);
    if (asked !== undefined) this.shownKey = taskNeedKey(asked);
    this.pause.setActive(this.hostForeground);
    this.pause.comeUp(this.arrival, this.keyboardUp);
    this.onTaskViewChange();
  }

  aboutToDisappear(): void {
    this.pause.dispose();
  }

  onKeyboardChanged(): void {
    if (!this.keyboardUp) this.pause.keyboardGone();
  }

  onForegroundChanged(): void {
    this.pause.setActive(this.hostForeground);
  }

  onTaskViewChange(): void {
    const taskKey = `${this.hostId}/${this.taskView.summary.id}`;
    if (this.lastTaskId.length > 0 && taskKey !== this.lastTaskId) {
      this.lastTaskId = taskKey;
      this.pause.leave();
    }
    this.showAt(this.shownIndex());
    this.pauseIfMoved();
  }

  private askedNow(): AskedRequest | undefined {
    const list = this.items();
    if (list.length === 0) return undefined;
    const item = list[this.shownIndex()];
    // Answering one step on a task page never skips the pause for the next step.
    return { key: `${this.hostId}/${this.taskView.summary.id}\n${taskNeedKey(item)}`, answers: [] };
  }

  private pauseIfMoved(): void {
    this.pause.show(this.askedNow());
  }

  private stepByHand(delta: number): void {
    const list = this.items();
    if (list.length <= 1 || this.pause.comesUp) return;
    this.pause.choose();
    this.showAt((this.shownIndex() + delta + list.length) % list.length);
    this.pauseIfMoved();
  }

  private showAt(index: number): void {
    const list = this.items();
    if (index < 0 || index >= list.length) return;
    const key = taskNeedKey(list[index]);
    if (key === this.shownKey) return;
    this.shownKey = key;
    // A note belongs to the step it was written for.
    this.noteText = '';
  }

  private shownIndex(): number {
    return shownTaskNeedIndex(this.items(), this.shownKey);
  }

  private items(): TaskNeedSummary[] {
    const actionable = actionableTaskNeeds(this.taskView);
    if (this.currentSessionId.length === 0) return actionable;
    const rawCurrent = rawSessionIdOf(this.currentSessionId);
    return actionable.filter((n: TaskNeedSummary): boolean => {
      if (n.kind === 'asking' && n.sessionId !== undefined && rawSessionIdOf(n.sessionId) === rawCurrent) {
        return false;
      }
      return true;
    });
  }

  private headerTitleOf(item: TaskNeedSummary): string {
    const title = this.stepTitleOf(item.stepId);
    if (item.kind === 'stuck') {
      return workflowCopy(this.lang).stuckHeading.replace('{step}', title);
    }
    if (this.questionOf(item).length > 0) return withStep(workflowRunCopy(this.lang).waitingForReply, title);
    return title;
  }

  /** What the step asks; empty for a request of its session, and from older computers. */
  private questionOf(item: TaskNeedSummary): string {
    return item.kind === 'asking' ? (item.question ?? '').trim() : '';
  }

  private stuckSessionId(item: TaskNeedSummary): string {
    const fromRound = this.roundOf(item.roundId)?.sessionId;
    if (fromRound !== undefined && fromRound.length > 0) return fromRound;
    if (item.sessionId !== undefined && item.sessionId.length > 0) return item.sessionId;
    if (item.stepId !== undefined) {
      const steps = this.taskView.summary.steps;
      for (let i = 0; i < steps.length; i++) {
        if (steps[i].id === item.stepId && steps[i].sessionId !== undefined && steps[i].sessionId!.length > 0) {
          return steps[i].sessionId!;
        }
      }
    }
    return '';
  }

  private openOrFoldSession(rawSessionId: string): void {
    if (this.currentSessionId.length > 0 &&
      rawSessionIdOf(rawSessionId) === rawSessionIdOf(this.currentSessionId) &&
      this.onFold !== undefined) {
      this.onFold();
      return;
    }
    if (this.onOpenSession !== undefined) {
      this.onOpenSession(this.fullSessionId(rawSessionId));
    }
  }

  private fitsSecondaryPair(firstLabel: string, secondLabel: string): boolean {
    if (this.dockWidth <= 0 || this.systemFontScale <= 0) return true;
    const ui = this.getUIContext();
    const avail = this.dockWidth - 28;
    const half = (avail - 8) / 2;
    const font = scaledFont(14, this.textSizeIndex);
    const w1 = Math.ceil(ui.px2vp(Number(ui.getMeasureUtils().measureTextSize({
      textContent: firstLabel,
      fontSize: font,
      fontWeight: FontWeight.Medium,
      maxLines: 1,
    }).width))) + 16 + 6 + 24 + 2;
    const w2 = Math.ceil(ui.px2vp(Number(ui.getMeasureUtils().measureTextSize({
      textContent: secondLabel,
      fontSize: font,
      fontWeight: FontWeight.Medium,
      maxLines: 1,
    }).width))) + 16 + 6 + 24 + 2;
    return w1 <= half && w2 <= half;
  }

  /** The need on screen as a list of one, or empty when nothing waits. */
  private shownNeeds(): TaskNeedSummary[] {
    const list = this.items();
    if (list.length === 0) return [];
    return [list[this.shownIndex()]];
  }

  private stepOf(stepId: string | undefined): WorkflowStep | undefined {
    if (stepId === undefined || stepId.length === 0) return undefined;
    const steps = this.taskView.fullWorkflow?.steps ?? [];
    for (let i = 0; i < steps.length; i++) {
      if (steps[i].id === stepId) return steps[i];
    }
    return undefined;
  }

  private roundOf(roundId: string | undefined): RoundView | undefined {
    if (roundId === undefined || roundId.length === 0) return undefined;
    const rounds = this.taskView.fullRounds ?? [];
    for (let i = 0; i < rounds.length; i++) {
      if (rounds[i].id === roundId) return rounds[i];
    }
    return undefined;
  }

  private stepTitleOf(stepId: string | undefined): string {
    if (stepId === undefined || stepId.length === 0) return workflowCopy(this.lang).endMergeOpen;
    if (this.taskView.fullWorkflow !== undefined) {
      return workflowStepDisplayName(this.taskView.fullWorkflow, stepId, this.lang);
    }
    const brief = this.taskView.workflow?.steps ?? [];
    for (let i = 0; i < brief.length; i++) {
      if (brief[i].id === stepId) return brief[i].name;
    }
    return stepId;
  }

  private reviewDocFor(item: TaskNeedSummary): HandedDocument | undefined {
    return this.roundOf(item.roundId)?.document;
  }

  private outcomesForStep(stepId: string | undefined): WorkflowOutcome[] {
    return this.stepOf(stepId)?.outcomes ?? [];
  }

  private iconFor(item: TaskNeedSummary): string {
    if (item.kind === 'review') return 'doc';
    if (item.kind === 'person') return 'hand';
    if (item.kind === 'asking') return 'chat-question';
    if (item.kind === 'blocked' || item.kind === 'stuck') return 'alert-circle';
    return 'merge';
  }

  private tintFor(item: TaskNeedSummary): string {
    if (item.kind === 'blocked' || item.kind === 'stuck') return this.palette.danger;
    return this.palette.fox;
  }

  private fullSessionId(raw: string): string {
    return raw.includes('/') ? raw : `${this.hostId}/${raw}`;
  }

  private clearNote(): string | undefined {
    const trimmed = this.noteText.trim();
    this.noteText = '';
    return trimmed.length > 0 ? trimmed : undefined;
  }

  build() {
    if (this.items().length > 0) {
      Column() {
        // Keyed, because a @Builder parameter passed by value does not refresh when the need changes.
        ForEach(
          this.shownNeeds(),
          (item: TaskNeedSummary) => {
            this.DockContent(item);
          },
          (item: TaskNeedSummary): string => JSON.stringify(item),
        );
      }
      .width('100%')
      .borderRadius(18)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
        policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
        colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
        inactiveColor: this.palette.card,
      })
      .border({ width: 0.75, color: this.isDark ? '#30FFFFFF' : this.palette.attRing })
      .shadow({ radius: 14, color: this.isDark ? '#44000000' : '#1A000000', offsetY: 4 })
      .clip(true)
      .onAreaChange((_old: Area, next: Area): void => {
        const w = Number(next.width);
        if (w > 0 && Math.abs(w - this.dockWidth) >= 1) this.dockWidth = w;
      });
    }
  }

  @Builder
  private StopWorkflowSecondaryButton() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 6 }) {
        KettuIcon({ icon: 'stop-circle', iconSize: 15, tint: this.palette.ink });
        Text(workflowCopy(this.lang).stuckCancel)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.palette.subtle)
    .border({ width: 0.5, color: this.palette.line, radius: 12 })
    .borderRadius(12)
    .enabled(this.hostOnline && !this.busy && !this.answersWait)
    .opacity(this.hostOnline && !this.busy ? 1 : 0.45)
    .accessibilityText(workflowCopy(this.lang).stuckCancel)
    .onClick((): void => {
      if (this.answersWait) return;
      if (this.onCancelTask !== undefined) this.onCancelTask();
    });
  }

  @Builder
  private OpenStuckSessionButton(rawSessionId: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 6 }) {
        KettuIcon({ icon: 'external', iconSize: 15, tint: this.palette.ink });
        Text(workflowCopy(this.lang).stuckOpenSession)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.palette.subtle)
    .border({ width: 0.5, color: this.palette.line, radius: 12 })
    .borderRadius(12)
    .accessibilityText(workflowCopy(this.lang).stuckOpenSession)
    .onClick((): void => this.openOrFoldSession(rawSessionId));
  }

  @Builder
  private DockContent(item: TaskNeedSummary) {
    Column({ space: 10 }) {
      // Header + pager
      Row({ space: 8 }) {
        KettuIcon({ icon: this.iconFor(item), iconSize: 16, tint: this.tintFor(item) })
          .accessibilityLevel('no');
        Text(this.headerTitleOf(item))
          .fontSize(scaledFont(14.5, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        if (this.items().length > 1) {
          Row({ space: 6 }) {
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'chevron-left', iconSize: 14, tint: this.palette.ink2 });
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => {
              this.stepByHand(-1);
            });

            Text(`${this.shownIndex() + 1}/${this.items().length}`)
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);

            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.ink2 });
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => {
              this.stepByHand(1);
            });
          }
          .alignItems(VerticalAlign.Center);
        }

        if (this.onFold !== undefined) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'chevron-down', iconSize: 15, tint: this.palette.ink3 });
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(this.palette.subtle)
          .accessibilityText(workflowCopy(this.lang).stuckReplyInstead)
          .onClick((): void => {
            if (this.onFold !== undefined) this.onFold();
          });
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      // Kind-specific body & actions
      if (item.kind === 'review') {
        if (this.reviewDocFor(item) !== undefined) {
          Row({ space: 10 }) {
            KettuIcon({ icon: 'doc', iconSize: 17, tint: this.palette.ink2 });
            Column({ space: 2 }) {
              Text(this.reviewDocFor(item)!.title)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Row({ space: 0 }) {
                Text(workflowCopy(this.lang).reviewVersionOnly
                  .replace('{v}', String(this.reviewDocFor(item)!.version)))
                  .fontSize(12)
                  .fontColor(this.palette.ink3);
                if (this.reviewDocFor(item)!.version > 1) {
                  Text(' · ')
                    .fontSize(12)
                    .fontColor(this.palette.ink3);
                  Text(this.lang === 'zh-CN'
                    ? `与第 ${this.reviewDocFor(item)!.version - 1} 版对比`
                    : `Compare with version ${this.reviewDocFor(item)!.version - 1}`)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.control)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
              }
              .alignItems(VerticalAlign.Center);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
            KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.ink3 });
          }
          .width('100%')
          .padding({ left: 11, right: 10, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor(this.palette.subtle)
          .border({ width: 0.5, color: this.palette.lineSubtle })
          .alignItems(VerticalAlign.Center)
          .onClick((): void => {
            const doc = this.reviewDocFor(item);
            if (this.onOpenDocument !== undefined && doc !== undefined) {
              this.onOpenDocument(doc.artifactId, doc.version, doc.title, item.roundId);
            }
          });
        }

        TextInput({ text: this.noteText, placeholder: workflowCopy(this.lang).reviewNotePlaceholder })
          .fontSize(13.5)
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .onChange((val: string): void => { this.noteText = val; });

        Row({ space: 8 }) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'reply', iconSize: 14, tint: this.palette.ink });
              Text(workflowCopy(this.lang).reviewSendBack)
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
          }
          .height(38)
          .layoutWeight(1)
          .borderRadius(11)
          .backgroundColor(this.palette.subtle)
          .enabled(this.hostOnline && !this.busy && !this.answersWait && item.roundId !== undefined)
          .onClick((): void => {
            if (this.answersWait) return;
            if (this.onReview !== undefined && item.roundId !== undefined) {
              this.onReview(item.roundId, false, this.clearNote());
            }
          });

          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              if (this.busy) {
                TurnDots({ phase: 'chase', color: '#FFFFFF', dotGridSize: 12 });
              } else {
                KettuIcon({ icon: 'check', iconSize: 14, tint: '#FFFFFF' });
              }
              Text(workflowCopy(this.lang).reviewApprove)
                .fontSize(13.5)
                .fontWeight(600)
                .fontColor('#FFFFFF');
            }
          }
          .height(38)
          .layoutWeight(1.3)
          .borderRadius(11)
          .backgroundColor(this.palette.control)
          .enabled(this.hostOnline && !this.busy && !this.answersWait && item.roundId !== undefined)
          .onClick((): void => {
            if (this.answersWait) return;
            if (this.onReview !== undefined && item.roundId !== undefined) {
              this.onReview(item.roundId, true, this.clearNote());
            }
          });
        }
        .width('100%')
        .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
        .onAreaChange((): void => this.pause.buttonsMoved());
      } else if (item.kind === 'person') {
        if ((this.stepOf(item.stepId)?.prompt ?? '').length > 0) {
          Text(this.stepOf(item.stepId)!.prompt)
            .fontSize(13)
            .lineHeight(18)
            .fontColor(this.palette.ink2)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }

        TextInput({ text: this.noteText, placeholder: workflowCopy(this.lang).personNotePlaceholder })
          .fontSize(13.5)
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .onChange((val: string): void => { this.noteText = val; });

        if (this.outcomesForStep(item.stepId).length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(
              this.outcomesForStep(item.stepId),
              (oc: WorkflowOutcome, idx: number) => {
                Button({ type: ButtonType.Normal }) {
                  Text(oc.name)
                    .fontSize(13.5)
                    .fontWeight(idx === 0 ? 600 : 500)
                    .fontColor(idx === 0 ? '#FFFFFF' : this.palette.ink);
                }
                .height(36)
                .padding({ left: 14, right: 14 })
                .margin({ right: 8, bottom: 6 })
                .borderRadius(10)
                .backgroundColor(idx === 0 ? this.palette.control : this.palette.subtle)
                .enabled(this.hostOnline && !this.busy && !this.answersWait && item.roundId !== undefined)
                .onClick((): void => {
                  if (this.answersWait) return;
                  if (this.onAnswer !== undefined && item.roundId !== undefined) {
                    this.onAnswer(item.roundId, oc.name, this.clearNote());
                  }
                });
              },
              (oc: WorkflowOutcome): string => oc.name,
            );
          }
          .width('100%')
          .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
          .onAreaChange((): void => this.pause.buttonsMoved());
        } else {
          Button({ type: ButtonType.Normal }) {
            Text(workflowCopy(this.lang).personRespond)
              .fontSize(13.5)
              .fontWeight(600)
              .fontColor('#FFFFFF');
          }
          .height(38)
          .width('100%')
          .borderRadius(11)
          .backgroundColor(this.palette.control)
          .enabled(this.hostOnline && !this.busy && !this.answersWait && item.roundId !== undefined)
          .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
          .onAreaChange((): void => this.pause.buttonsMoved())
          .onClick((): void => {
            if (this.answersWait) return;
            if (this.onAnswer !== undefined && item.roundId !== undefined) {
              this.onAnswer(item.roundId, 'done', this.clearNote());
            }
          });
        }
      } else if (item.kind === 'asking') {
        if (this.questionOf(item).length > 0) {
          Text(this.questionOf(item))
            .fontSize(scaledFont(14.5, this.textSizeIndex))
            .lineHeight(scaledFont(21, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(8)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .copyOption(CopyOptions.LocalDevice)
            .width('100%');
        } else {
          Text(workflowCopy(this.lang).askingDetail)
            .fontSize(12.5)
            .fontColor(this.palette.ink2);
        }
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            KettuIcon({ icon: 'arrow-right', iconSize: 14, tint: '#FFFFFF' });
            Text(this.questionOf(item).length > 0
              ? workflowRunCopy(this.lang).openSessionToReply : workflowCopy(this.lang).askingOpenSession)
              .fontSize(13.5)
              .fontWeight(600)
              .fontColor('#FFFFFF');
          }
        }
        .height(38)
        .width('100%')
        .borderRadius(11)
        .backgroundColor(this.palette.fox)
        .enabled(item.sessionId !== undefined && item.sessionId.length > 0)
        .onClick((): void => {
          if (this.onOpenSession !== undefined && item.sessionId !== undefined && item.sessionId.length > 0) {
            this.onOpenSession(this.fullSessionId(item.sessionId));
          }
        });
      } else if (item.kind === 'blocked') {
        Text(item.blockedReason !== undefined
          ? blockedReasonText(item.blockedReason, this.lang)
          : (item.detail ?? workflowCopy(this.lang).stuckDetail))
          .fontSize(scaledFont(13, this.textSizeIndex))
          .lineHeight(scaledFont(18.5, this.textSizeIndex))
          .fontColor(this.palette.danger);

        TextInput({ text: this.noteText, placeholder: workflowCopy(this.lang).blockedNotePlaceholder })
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .onChange((val: string): void => { this.noteText = val; });

        Column({ space: 8 }) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              KettuIcon({ icon: 'refresh', iconSize: 15, tint: this.palette.primaryInk });
              Text(workflowCopy(this.lang).blockedRetry)
                .fontSize(scaledFont(14, this.textSizeIndex))
                .fontWeight(600)
                .fontColor(this.palette.primaryInk);
            }
          }
          .constraintSize({ minHeight: 44 })
          .width('100%')
          .borderRadius(12)
          .backgroundColor(this.palette.primaryBg)
          .enabled(this.hostOnline && !this.busy && !this.answersWait && item.stepId !== undefined)
          .opacity(this.hostOnline && !this.busy ? 1 : 0.45)
          .onClick((): void => {
            if (this.answersWait) return;
            if (this.onRetryStep !== undefined && item.stepId !== undefined) {
              this.onRetryStep(item.stepId, this.clearNote());
            }
          });

          if (this.onCancelTask !== undefined) {
            this.StopWorkflowSecondaryButton();
          }
        }
        .width('100%')
        .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
        .onAreaChange((): void => this.pause.buttonsMoved());
      } else if (item.kind === 'stuck') {
        Text(stuckReasonText(item.stuckReason, item.detail, this.lang))
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .lineHeight(scaledFont(19, this.textSizeIndex))
          .fontColor(this.palette.ink2);

        TextInput({ text: this.noteText, placeholder: workflowCopy(this.lang).stuckNotePlaceholder })
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .onChange((val: string): void => { this.noteText = val; });

        Column({ space: 8 }) {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              if (this.busy) {
                TurnDots({ phase: 'chase', color: this.palette.primaryInk, dotGridSize: 12 });
              } else {
                KettuIcon({ icon: 'refresh', iconSize: 16, tint: this.palette.primaryInk });
              }
              Text(workflowCopy(this.lang).stuckRetry)
                .fontSize(scaledFont(14.5, this.textSizeIndex))
                .fontWeight(600)
                .fontColor(this.palette.primaryInk);
            }
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center);
          }
          .width('100%')
          .constraintSize({ minHeight: 46 })
          .borderRadius(12)
          .backgroundColor(this.palette.primaryBg)
          .enabled(this.hostOnline && !this.busy && !this.answersWait && item.stepId !== undefined)
          .opacity(this.hostOnline && !this.busy ? 1 : 0.45)
          .accessibilityText(workflowCopy(this.lang).stuckRetry)
          .onClick((): void => {
            if (this.answersWait) return;
            if (this.onRetryStep !== undefined && item.stepId !== undefined) {
              this.onRetryStep(item.stepId, this.clearNote());
            }
          });

          if (this.stuckSessionId(item).length > 0 && (this.onOpenSession !== undefined || this.onFold !== undefined)) {
            if (this.fitsSecondaryPair(workflowCopy(this.lang).stuckOpenSession, workflowCopy(this.lang).stuckCancel)) {
              Row({ space: 8 }) {
                Column() {
                  this.OpenStuckSessionButton(this.stuckSessionId(item));
                }
                .layoutWeight(1);
                Column() {
                  this.StopWorkflowSecondaryButton();
                }
                .layoutWeight(1);
              }
              .width('100%');
            } else {
              Column({ space: 8 }) {
                this.OpenStuckSessionButton(this.stuckSessionId(item));
                this.StopWorkflowSecondaryButton();
              }
              .width('100%');
            }
          } else if (this.onCancelTask !== undefined) {
            this.StopWorkflowSecondaryButton();
          }
        }
        .width('100%')
        .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
        .onAreaChange((): void => this.pause.buttonsMoved());
      } else {
        Text(item.error ?? workflowCopy(this.lang).endMergeDetail)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink2);
        Column({ space: 8 }) {
          Button({ type: ButtonType.Normal }) {
            Text(workflowCopy(this.lang).endMergeOpen)
              .fontSize(scaledFont(14, this.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.primaryInk);
          }
          .constraintSize({ minHeight: 44 })
          .width('100%')
          .borderRadius(12)
          .backgroundColor(this.palette.primaryBg)
          .enabled(item.sessionId !== undefined && item.sessionId.length > 0)
          .onClick((): void => {
            if (this.onOpenSession !== undefined && item.sessionId !== undefined && item.sessionId.length > 0) {
              this.onOpenSession(this.fullSessionId(item.sessionId));
            }
          });
          if (this.onCancelTask !== undefined) {
            this.StopWorkflowSecondaryButton();
          }
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding(14)
    .alignItems(HorizontalAlign.Start);
  }
}
