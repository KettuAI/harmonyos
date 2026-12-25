// Inline tool permission approval card and collapsed AnsweredLine,
// ported from Kettu for iOS RequestCards.swift.

import {
  AnswerPause,
  boxAllowStep,
  isDestructivePermission,
  KETTU_ALLOW_BOT_MCP_OPTION_ID,
  KETTU_ALLOW_SESSION_OPTION_ID,
  parseMarkdown,
  permissionAllows,
  permissionOpenKey,
  permissionRiskOf,
  rejectOnceFirst,
  permissionTarget,
  permissionTargetLine,
  requestVerdict,
} from '@kettu/kit';
import type { AllowStep, DiffFile, PermissionOption, PermissionRequest, PermissionRisk } from '@kettu/kit';
import { HOST_FOREGROUND_KEY } from '../entryability/EntryAbility';
import { ownAnswers } from '../state/HostSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { permissionOptionLabel, requestStrings } from '../theme/RequestStrings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { ANSWER_WAIT_OPACITY } from './AnswerSwitch';
import { DiffBlock } from './DiffBlock';
import { KettuIcon } from './KettuIcon';
import { MarkdownText } from './MarkdownText';
import { confirmAllowUnseen, PermissionTargetBox } from './PermissionTargetBox';
import {
  RequestAgentHeading,
  RequestDoneLine,
  RequestWaitingFooter,
} from './RequestCardParts';
import type { DoneLineTone } from './RequestCardParts';

interface DiffLineTotals {
  added: number;
  removed: number;
}

@Component
export struct ApprovalCard {
  @Prop request: PermissionRequest;
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop folder: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @Prop isDark: boolean = false;
  @Prop answersInDock: boolean = false;
  @Prop fieldAnchorPrefix: string = '';
  @State note: string = '';
  @State submitting: boolean = false;
  @State fullDiffOpen: boolean = false;
  @State expandedSettled: boolean = false;
  @State openedKey: string = '';
  @State answersWait: boolean = false;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
  });
  onRespond: (requestId: string, optionId: string, note?: string) => Promise<void> = async () => {};
  onFieldFocus: (fieldId: string) => void = () => {};
  onFieldBlur: (fieldId: string) => void = () => {};

  private noteFieldId(): string {
    return this.fieldAnchorPrefix.length > 0 ? `${this.fieldAnchorPrefix}:note` : '';
  }

  aboutToAppear(): void {
    this.pause.setActive(this.hostForeground);
  }

  aboutToDisappear(): void {
    this.pause.dispose();
  }

  onForegroundChanged(): void {
    this.pause.setActive(this.hostForeground);
  }

  private kindIcon(): string {
    switch (this.request.toolKind) {
      case 'execute': return 'terminal';
      case 'edit':
      case 'move': return 'edit';
      case 'delete': return 'trash';
      case 'read': return 'file';
      case 'fetch': return 'globe';
      case 'search': return 'search';
      default: return 'sparkles';
    }
  }

  private wantsVerb(): string {
    const s = requestStrings(this.strings.language);
    switch (this.request.toolKind) {
      case 'execute': return s.runCommand;
      case 'edit': return s.editFile;
      case 'delete': return s.deleteFile;
      case 'move': return s.moveFile;
      case 'read': return s.readFile;
      case 'fetch': return s.fetchUrl;
      default: return this.request.title.length > 0 ? this.request.title : s.runAction;
    }
  }

  private headingText(): string {
    const s = requestStrings(this.strings.language);
    const agent = this.agentName.length > 0 ? this.agentName : (this.agentId.length > 0 ? this.agentId : 'Agent');
    return s.wantsTo.replace('{agent}', agent).replace('{what}', this.wantsVerb());
  }

  /** The target on one line, for places that show it whole elsewhere or on a tap. */
  private subjectText(): string {
    return permissionTargetLine(permissionTarget(this.request, this.folder), this.strings.language === 'zh-CN');
  }

  private riskLevel(): PermissionRisk {
    return permissionRiskOf(this.request);
  }

  private isDestructive(): boolean {
    return isDestructivePermission(this.request);
  }

  private riskBadgeText(): string {
    const risk = this.riskLevel();
    const s = requestStrings(this.strings.language);
    if (risk === 'destructive') return s.destructive;
    if (risk === 'risky') return s.risky;
    return '';
  }

  private allDiffs(): DiffFile[] {
    if (this.request.diffs !== undefined && this.request.diffs.length > 0) return this.request.diffs;
    return this.request.diff !== undefined ? [this.request.diff] : [];
  }

  private diffCounts(): DiffLineTotals {
    const list = this.allDiffs();
    let added = 0;
    let removed = 0;
    for (let i = 0; i < list.length; i++) {
      added += list[i].added;
      removed += list[i].removed;
    }
    const result: DiffLineTotals = { added, removed };
    return result;
  }

  private targetOpen(): boolean {
    return this.openedKey === permissionOpenKey(this.request);
  }

  private setTargetOpen(open: boolean): void {
    const wasOpen = this.targetOpen();
    this.openedKey = open ? permissionOpenKey(this.request) : '';
    if (open && !wasOpen && this.request.resolvedOptionId === undefined) this.pause.reveal();
  }

  private allowStep(): AllowStep {
    return boxAllowStep(this.request, this.targetOpen(), true, this.folder);
  }

  /** Without its command a request is answered here only, also while the buttons at the bottom stand in for the rest. */
  private showsAnswers(): boolean {
    return !this.answersInDock || this.allowStep() === 'warn';
  }

  private orderedInlineOptions(): PermissionOption[] {
    const destructive = this.isDestructive();
    const step = this.allowStep();
    const mayAllow = step === 'now' || step === 'warn';
    const opts = this.request.options.filter((o: PermissionOption): boolean =>
      permissionAllows(o.kind) ? mayAllow && !(destructive && o.kind === 'allow_always') : true);
    const deny = rejectOnceFirst(opts).find((o: PermissionOption): boolean => !permissionAllows(o.kind));
    const always = destructive ? undefined : opts.find((o: PermissionOption): boolean => o.kind === 'allow_always');
    const once = opts.find((o: PermissionOption): boolean => o.kind === 'allow_once');
    const out: PermissionOption[] = [];
    const seen = new Set<string>();
    const add = (opt: PermissionOption | undefined): void => {
      if (opt !== undefined && !seen.has(opt.optionId)) {
        seen.add(opt.optionId);
        out.push(opt);
      }
    };
    add(deny);
    for (let i = 0; i < opts.length; i++) {
      const o = opts[i];
      if (o !== deny && o !== always && o !== once) add(o);
    }
    add(always);
    add(once);
    return out;
  }

  private isDestructiveAllowOnce(option: PermissionOption): boolean {
    return this.isDestructive() && option.kind === 'allow_once';
  }

  private optionLabel(opt: PermissionOption): string {
    return permissionOptionLabel(opt, this.strings.language);
  }

  private settledTone(): DoneLineTone {
    const verdict = requestVerdict(this.request);
    if (this.request.toolStatus === 'error' || verdict === 'denied') return 'danger';
    return verdict === 'allowed' ? 'ok' : 'muted';
  }

  private settledIcon(): string {
    const verdict = requestVerdict(this.request);
    if (verdict === 'allowed') return 'check-circle';
    return verdict === 'denied' ? 'x-circle' : 'minus-circle';
  }

  private settledText(): string {
    const s = requestStrings(this.strings.language);
    const verdict = requestVerdict(this.request);
    let prefix = s.allowed;
    if (verdict === 'cancelled') prefix = s.cancelled;
    else if (verdict === 'withdrawn') prefix = s.withdrawn;
    else if (verdict === 'denied') prefix = s.denied;
    else if (verdict === 'unknown') prefix = s.answered;
    else if (this.request.resolvedOptionId === KETTU_ALLOW_BOT_MCP_OPTION_ID) prefix = s.alwaysAllowForBot;
    else if (this.request.resolvedOptionId === KETTU_ALLOW_SESSION_OPTION_ID) prefix = s.allowForSession;
    else if (this.request.resultKind === 'allow_always') prefix = s.alwaysAllow;
    else if (this.request.resultLabel !== undefined && this.request.resultLabel.length > 0) prefix = this.request.resultLabel;
    const subj = this.subjectText();
    // A call that was denied counts as failed on the computer, but it never ran.
    const ran = verdict === 'allowed' || verdict === 'unknown';
    const tail = ran && this.request.toolStatus === 'error' ? ` · ${s.failed}` : '';
    return subj.length > 0 ? `${prefix} · ${subj}${tail}` : `${prefix}${tail}`;
  }

  private hasSettledDetails(): boolean {
    // The line above is one line long, so the whole target always stands below it.
    return true;
  }

  private async respond(option: PermissionOption): Promise<void> {
    if (this.answersWait) return;
    if (permissionAllows(option.kind)) {
      const step = this.allowStep();
      if (step === 'warn') {
        const key = permissionOpenKey(this.request);
        confirmAllowUnseen(this.getUIContext(), this.request, this.strings.language, (): void => {
          // The request may be answered or changed while the question stands.
          if (this.request.resolvedOptionId === undefined && permissionOpenKey(this.request) === key) void this.send(option);
        });
        return;
      }
      if (step !== 'now') return;
    }
    await this.send(option);
  }

  private async send(option: PermissionOption): Promise<void> {
    if (!this.online || this.submitting || this.answersWait) return;
    this.submitting = true;
    try {
      await this.onRespond(this.request.requestId, option.optionId, option.takesNote ? this.note : undefined);
    } finally {
      this.submitting = false;
    }
  }

  @Builder
  private FullDiffSheet() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(this.subjectText())
            .fontSize(scaledFont(16, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Row({ space: 6 }) {
            Text(`+${this.diffCounts().added}`)
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.added);
            Text(`-${this.diffCounts().removed}`)
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.removed);
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        Button(requestStrings(this.strings.language).close)
          .height(32)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(16)
          .onClick((): void => { this.fullDiffOpen = false; });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 12 })
      .border({ width: { bottom: 0.5 }, color: this.palette.lineSubtle });

      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.allDiffs(), (diff: DiffFile, idx: number) => {
            DiffBlock({ diff, palette: this.palette, textSizeIndex: this.textSizeIndex });
          }, (diff: DiffFile, idx: number): string => `${diff.path}:${idx}`);
        }
        .width('100%')
        .padding(14);
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.card);
  }

  build() {
    if (this.request.resolvedOptionId !== undefined) {
      Column({ space: 6 }) {
        RequestDoneLine({
          icon: this.settledIcon(),
          tone: this.settledTone(),
          text: this.settledText(),
          deviceName: this.request.answeredDevice?.name ?? '',
          expandable: this.hasSettledDetails(),
          expanded: this.expandedSettled,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onToggleExpand: (): void => { this.expandedSettled = !this.expandedSettled; },
        });

        if (this.expandedSettled) {
          Column({ space: 8 }) {
            PermissionTargetBox({
              request: this.request,
              folder: this.folder,
              open: this.targetOpen(),
              waiting: false,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.textSizeIndex,
              onOpenChange: (open: boolean): void => this.setTargetOpen(open),
            });
            if (this.request.answeredNote !== undefined && this.request.answeredNote.length > 0) {
              Text(this.request.answeredNote)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontColor(this.palette.ink2)
                .width('100%');
            }
            ForEach(this.allDiffs(), (diff: DiffFile, idx: number) => {
              DiffBlock({ diff, palette: this.palette, textSizeIndex: this.textSizeIndex });
            }, (diff: DiffFile, idx: number): string => `settled-${diff.path}:${idx}`);
            if (this.request.toolOutput !== undefined && this.request.toolOutput.length > 0) {
              MarkdownText({
                blocks: parseMarkdown(this.request.toolOutput),
                palette: this.palette,
                language: this.strings.language,
                textSizeIndex: this.textSizeIndex,
              });
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(10)
          .backgroundColor(this.palette.subtle)
          .borderRadius(12);
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else {
      Column({ space: 0 }) {
        Column({ space: 9 }) {
          RequestAgentHeading({
            agentId: this.agentId,
            agentName: this.agentName,
            title: this.headingText(),
            badgeText: this.riskBadgeText(),
            badgeDanger: true,
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
          });

          PermissionTargetBox({
            request: this.request,
            folder: this.folder,
            open: this.targetOpen(),
            inThread: true,
            palette: this.palette,
            lang: this.strings.language,
            textSizeIndex: this.textSizeIndex,
            onOpenChange: (open: boolean): void => this.setTargetOpen(open),
          });

          if (this.request.diff !== undefined) {
            Row({ space: 7 }) {
              KettuIcon({ icon: this.kindIcon(), iconSize: 15, tint: this.palette.ink3 });
              Text(`+${this.diffCounts().added}`)
                .fontSize(scaledFont(12.5, this.textSizeIndex))
                .fontColor(this.palette.added);
              Text(`-${this.diffCounts().removed}`)
                .fontSize(scaledFont(12.5, this.textSizeIndex))
                .fontColor(this.palette.removed);
            }
            .width('100%')
            .alignItems(VerticalAlign.Center);

            Column() {
              DiffBlock({ diff: this.request.diff, palette: this.palette, textSizeIndex: this.textSizeIndex });
            }
            .width('100%')
            .constraintSize({ maxHeight: 190 })
            .clip(true);

            Text(requestStrings(this.strings.language).showFullDiff)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control)
              .padding({ top: 2, bottom: 2 })
              .onClick((): void => { this.fullDiffOpen = true; });
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(12);

        if (this.showsAnswers()) {
          Divider().color(this.palette.line).strokeWidth(0.5);
          Column({ space: 8 }) {
            if (this.request.options.some((option: PermissionOption): boolean => option.takesNote === true)) {
              TextArea({ text: this.note, placeholder: sessionStrings(this.strings.language).note })
                .id(this.noteFieldId())
                .constraintSize({ minHeight: 40, maxHeight: 95 })
                .fontColor(this.palette.ink)
                .placeholderColor(this.palette.faint)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .enabled(this.online && !this.submitting)
                .onFocus((): void => {
                  const id = this.noteFieldId();
                  if (id.length > 0) this.onFieldFocus(id);
                })
                .onBlur((): void => {
                  const id = this.noteFieldId();
                  if (id.length > 0) this.onFieldBlur(id);
                })
                .onDisAppear((): void => {
                  const id = this.noteFieldId();
                  if (id.length > 0) this.onFieldBlur(id);
                })
                .onChange((text: string): void => { this.note = text; });
            }
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
              ForEach(this.orderedInlineOptions(), (option: PermissionOption) => {
                if (this.isDestructiveAllowOnce(option)) {
                  Button(this.optionLabel(option))
                    .fontSize(scaledFont(13.5, this.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.danger)
                    .backgroundColor(this.palette.card)
                    .border({ width: 0.5, color: this.palette.line })
                    .stateStyles({
                      normal: {
                        .backgroundColor(this.palette.card)
                      },
                      pressed: {
                        .backgroundColor(this.palette.dangerTint)
                      },
                    })
                    .borderRadius(10)
                    .height(36)
                    .enabled(this.online && !this.submitting && !this.answersWait)
                    .padding({ left: 13, right: 13 })
                    .margin({ right: 8, bottom: 6 })
                    .onClick((): void => { void this.respond(option); });
                } else if (option.optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID) {
                  Button() {
                    Row({ space: 5 }) {
                      KettuIcon({ icon: 'bot', iconSize: 14, tint: this.palette.control });
                      Text(this.optionLabel(option))
                        .fontSize(scaledFont(13.5, this.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.control);
                    }
                  }
                  .backgroundColor(this.palette.controlTint)
                  .border({ width: 0.5, color: this.palette.control })
                  .borderRadius(10)
                  .height(36)
                  .enabled(this.online && !this.submitting && !this.answersWait)
                  .padding({ left: 12, right: 12 })
                  .margin({ right: 8, bottom: 6 })
                  .onClick((): void => { void this.respond(option); });
                } else if (option.kind === 'reject_always') {
                  Button() {
                    Row({ space: 5 }) {
                      KettuIcon({ icon: 'minus-circle', iconSize: 14, tint: this.palette.dangerStrong });
                      Text(this.optionLabel(option))
                        .fontSize(scaledFont(13.5, this.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.dangerStrong);
                    }
                  }
                  .backgroundColor(this.palette.card)
                  .border({ width: 1, color: this.palette.dangerBorder })
                  .borderRadius(10)
                  .height(36)
                  .enabled(this.online && !this.submitting && !this.answersWait)
                  .padding({ left: 12, right: 12 })
                  .margin({ right: 8, bottom: 6 })
                  .onClick((): void => { void this.respond(option); });
                } else {
                  Button(this.optionLabel(option))
                    .fontSize(scaledFont(13.5, this.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(
                      option.tone === 'primary'
                        ? this.palette.primaryInk
                        : option.tone === 'danger'
                          ? this.palette.danger
                          : this.palette.ink
                    )
                    .backgroundColor(
                      option.tone === 'primary'
                        ? this.palette.primaryBg
                        : option.tone === 'danger'
                          ? this.palette.dangerTint
                          : this.palette.subtle
                    )
                    .borderRadius(10)
                    .height(36)
                    .enabled(this.online && !this.submitting && !this.answersWait)
                    .padding({ left: 13, right: 13 })
                    .margin({ right: 8, bottom: 6 })
                    .onClick((): void => { void this.respond(option); });
                }
              }, (option: PermissionOption): string => `${option.optionId}:${this.isDestructive() ? 1 : 0}`);

              if (this.allowStep() === 'open') {
                Button(requestStrings(this.strings.language).targetOpen)
                  .fontSize(scaledFont(13.5, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk)
                  .backgroundColor(this.palette.primaryBg)
                  .borderRadius(10)
                  .height(36)
                  .enabled(!this.answersWait)
                  .padding({ left: 13, right: 13 })
                  .margin({ right: 8, bottom: 6 })
                  .onClick((): void => {
                    if (!this.answersWait) this.setTargetOpen(true);
                  });
              }
            }
            .width('100%')
            .enabled(!this.answersWait)
            .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1);
          }
          .width('100%')
          .padding(10);
        } else {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          RequestWaitingFooter({
            palette: this.palette,
            lang: this.strings.language,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 1, color: this.isDestructive() ? this.palette.dangerBorder : this.palette.attRing })
      .bindSheet($$this.fullDiffOpen, this.FullDiffSheet, {
        height: SheetSize.LARGE,
        dragBar: true,
        showClose: false,
        backgroundColor: this.palette.card,
      });
    }
  }
}
