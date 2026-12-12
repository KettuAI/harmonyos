// Workflow Suggestion cards and Inline GenUI cards (Tier-1 declarative spec & Tier-2 HTML Web),
// ported from Kettu for iOS SuggestionCard.swift, WorkflowCards.swift & GenUiCardView.swift.

import { isWorkflowSuggestionWaiting, parseGenUiStateJson, parseMarkdown } from '@kettu/kit';
import type {
  GenUiEntry,
  GenUiFooterAction,
  GenUiKvItem,
  GenUiNode,
  GenUiOption,
  GenUiStateMap,
  GenUiStateScalar,
  GenUiTabItem,
  GenUiTableColumn,
  WorkflowSuggestionItem,
  WorkflowSuggestionProgress,
  WorkflowSuggestionReply,
  WorkflowSuggestionStepPreview,
  WorkflowSuggestionTool,
} from '@kettu/kit';
import { webview } from '@kit.ArkWeb';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { requestStrings } from '../theme/RequestStrings';
import { workflowCopy } from '../theme/WorkflowStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';
import { MarkdownText } from './MarkdownText';
import {
  RequestAgentHeading,
  RequestChoiceMark,
  RequestDoneLine,
  RequestWaitingFooter,
} from './RequestCardParts';

// MARK: Workflow Suggestion Card

@Component
export struct WorkflowSuggestionCard {
  @Prop card: WorkflowSuggestionItem;
  @Prop agentName: string = '';
  @Prop online: boolean = true;
  @Prop answersInDock: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State busy: boolean = false;
  onAnswer: (cardId: string, reply: WorkflowSuggestionReply) => Promise<void> = async () => {};

  private async submit(reply: WorkflowSuggestionReply): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onAnswer(this.card.id, reply); } finally { this.busy = false; }
  }

  private settledText(): string {
    const s = requestStrings(this.lang);
    const name = this.card.title ?? this.card.workflowName;
    if (this.card.answer.kind === 'started') return s.workflowStartedLine.replace('{name}', name);
    if (this.card.answer.kind === 'saved') return s.workflowSavedLine.replace('{name}', name);
    if (this.card.answer.kind === 'not_saved') return s.workflowNotSavedLine;
    return s.workflowDeclinedLine;
  }

  private progressItems(): WorkflowSuggestionProgress[] {
    return this.card.answer.items ?? [];
  }

  build() {
    if (!isWorkflowSuggestionWaiting(this.card)) {
      RequestDoneLine({
        icon: this.card.answer.kind === 'started' || this.card.answer.kind === 'saved' ? 'check-circle' : 'x-circle',
        tone: this.card.answer.kind === 'started' || this.card.answer.kind === 'saved' ? 'ok' : 'muted',
        text: this.settledText(),
        deviceName: this.card.device?.name ?? '',
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
      });
    } else {
      Column({ space: 0 }) {
        Column({ space: 9 }) {
          RequestAgentHeading({
            icon: 'flowchart',
            title: (this.card.purpose === 'save'
              ? requestStrings(this.lang).workflowSuggestSaveTitle
              : requestStrings(this.lang).workflowSuggestStartTitle)
              .replace('{name}', this.card.title ?? this.card.workflowName),
            badgeText: this.card.steps.length > 0
              ? requestStrings(this.lang).workflowStepsCount.replace('{n}', String(this.card.steps.length))
              : '',
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
          });

          if (this.card.purpose === 'save' && this.agentName.length > 0) {
            Text(workflowCopy(this.lang).writtenByAgent.replace('{agent}', this.agentName))
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%');
          }

          if (this.card.task.length > 0) {
            Text(this.card.task)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .maxLines(4)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
          }

          // Step preview pills (Flex wrap)
          if (this.card.steps.length > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.card.steps, (st: WorkflowSuggestionStepPreview, idx: number) => {
                Row({ space: 4 }) {
                  Text(`${idx + 1}.`)
                    .fontSize(scaledFont(11.5, this.textSizeIndex))
                    .fontColor(this.palette.ink3);
                  Text(st.title)
                    .fontSize(scaledFont(12, this.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .maxLines(1);
                }
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor(this.palette.subtle)
                .borderRadius(8);
              }, (st: WorkflowSuggestionStepPreview, idx: number): string => `${st.id}-${idx}`);
            }
            .width('100%');
          }

          // Required tools
          if (this.card.tools.length > 0) {
            Column({ space: 4 }) {
              Text(requestStrings(this.lang).workflowToolsLabel)
                .fontSize(scaledFont(11.5, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.card.tools, (t: WorkflowSuggestionTool) => {
                  Row({ space: 4 }) {
                    KettuIcon({ icon: t.kind === 'mcp' ? 'mcp' : 'sparkles', iconSize: 12, tint: this.palette.ink2 });
                    Text(t.title)
                      .fontSize(scaledFont(12, this.textSizeIndex))
                      .fontColor(this.palette.ink2);
                  }
                  .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                  .margin({ right: 6, bottom: 5 })
                  .backgroundColor(this.palette.subtle)
                  .borderRadius(8);
                }, (t: WorkflowSuggestionTool): string => `${t.kind}:${t.ref}`);
              }
              .width('100%');
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start);
          }

          // Start progress items when starting / failed
          if (this.progressItems().length > 0) {
            Column({ space: 5 }) {
              ForEach(this.progressItems(), (p: WorkflowSuggestionProgress, idx: number) => {
                Row({ space: 6 }) {
                  if (p.state === 'running') {
                    TurnDots({ phase: 'chase', color: this.palette.control, dotGridSize: 13 });
                  } else {
                    KettuIcon({
                      icon: p.state === 'done' ? 'check-circle' : (p.state === 'failed' ? 'x-circle' : 'circle'),
                      iconSize: 13,
                      tint: p.state === 'done' ? this.palette.ok
                        : (p.state === 'failed' ? this.palette.dangerStrong : this.palette.ink3),
                    });
                  }
                  Column({ space: 1 }) {
                    Text(p.title)
                      .fontSize(scaledFont(12.5, this.textSizeIndex))
                      .fontColor(this.palette.ink);
                    if (p.error !== undefined && p.error.length > 0) {
                      Text(p.error)
                        .fontSize(scaledFont(11.5, this.textSizeIndex))
                        .fontColor(this.palette.danger);
                    }
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start);
                }
                .width('100%');
              }, (_p: WorkflowSuggestionProgress, idx: number): string => `wfp-${idx}`);
            }
            .width('100%')
            .padding(10)
            .backgroundColor(this.palette.subtle)
            .borderRadius(11);
          }
        }
        .width('100%')
        .padding(12);

        if (!this.answersInDock) {
          Divider().color(this.palette.line).strokeWidth(0.5);
          if (this.card.answer.kind === 'starting') {
            Row({ space: 8 }) {
              TurnDots({ phase: 'chase', color: this.palette.control, dotGridSize: 14 });
              Text(requestStrings(this.lang).workflowStarting)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontColor(this.palette.ink2);
            }
            .width('100%')
            .padding(12);
          } else {
            Row({ space: 8 }) {
              Button(this.card.purpose === 'save'
                ? requestStrings(this.lang).workflowDontSaveAction
                : requestStrings(this.lang).workflowDoHereAction)
                .layoutWeight(1)
                .height(38)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontColor(this.palette.ink2)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .enabled(this.online && !this.busy)
                .onClick((): void => {
                  void this.submit(this.card.purpose === 'save' ? 'not_save' : 'decline');
                });
              Button(this.card.purpose === 'save'
                ? requestStrings(this.lang).workflowSaveAction
                : (this.card.answer.kind === 'failed'
                  ? requestStrings(this.lang).workflowRetryAction
                  : requestStrings(this.lang).workflowStartAction))
                .layoutWeight(1)
                .height(38)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(10)
                .enabled(this.online && !this.busy)
                .onClick((): void => {
                  void this.submit(this.card.purpose === 'save' ? 'save' : 'start');
                });
            }
            .width('100%')
            .padding(10);
          }
        } else {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          RequestWaitingFooter({
            text: this.card.answer.kind === 'starting' ? requestStrings(this.lang).workflowStarting : '',
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 0.5, color: this.palette.line });
    }
  }
}

// MARK: Inline GenUI Card (Tier-1 Spec + Tier-2 Sandboxed HTML Web)

const GENUI_CSP = "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; font-src data:; base-uri 'none'; form-action 'none'";

@Component
export struct GenUiCard {
  @Prop @Watch('syncFromEntry') entry: GenUiEntry;
  @Prop online: boolean = true;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State stateJson: string = '{}';
  @State activeTabByNode: Record<string, number> = {};
  @State busy: boolean = false;
  @State promotedId: string = '';
  private saveTimer: number = -1;
  private webController: webview.WebviewController = new webview.WebviewController();
  onSaveState: (entryId: string, state: GenUiStateMap) => Promise<void> = async () => {};
  onSubmitAction: (entryId: string, action: string, state: GenUiStateMap, label?: string, summary?: string) => Promise<void> = async () => {};
  onDismiss: (entryId: string) => Promise<void> = async () => {};
  onPromote: (entryId: string) => Promise<string | undefined> = async () => undefined;

  aboutToAppear(): void {
    this.stateJson = this.entry.stateJson;
    this.promotedId = this.entry.artifactId ?? '';
  }

  aboutToDisappear(): void {
    clearTimeout(this.saveTimer);
  }

  syncFromEntry(): void {
    if (this.entry.status !== 'waiting' && this.entry.status !== 'active') {
      this.stateJson = this.entry.stateJson;
    }
    if (this.entry.artifactId !== undefined && this.entry.artifactId.length > 0) {
      this.promotedId = this.entry.artifactId;
    }
  }

  private stateMap(): GenUiStateMap {
    return parseGenUiStateJson(this.stateJson);
  }

  private readString(key?: string, fallback: string = ''): string {
    if (key === undefined || key.length === 0) return fallback;
    const val: GenUiStateScalar | undefined = this.stateMap()[key];
    if (val === undefined || val === null) return fallback;
    return String(val);
  }

  private readBool(key?: string): boolean {
    if (key === undefined || key.length === 0) return false;
    return this.stateMap()[key] === true;
  }

  private readNumber(key?: string, fallback: number = 0): number {
    if (key === undefined || key.length === 0) return fallback;
    const val: GenUiStateScalar | undefined = this.stateMap()[key];
    return typeof val === 'number' && Number.isFinite(val) ? val : fallback;
  }

  private readList(key?: string): string[] {
    if (key === undefined || key.length === 0) return [];
    const val: GenUiStateScalar | undefined = this.stateMap()[key];
    if (!Array.isArray(val)) return [];
    const out: string[] = [];
    for (let i = 0; i < val.length; i++) {
      if (typeof val[i] === 'string') out.push(val[i]);
    }
    return out;
  }

  private writeKey(key: string, value: GenUiStateScalar): void {
    const next = this.stateMap();
    next[key] = value;
    this.stateJson = JSON.stringify(next);
    clearTimeout(this.saveTimer);
    if (this.online && (this.entry.status === 'waiting' || this.entry.status === 'active')) {
      this.saveTimer = setTimeout((): void => {
        void this.onSaveState(this.entry.id, parseGenUiStateJson(this.stateJson));
      }, 350);
    }
  }

  private isSettled(): boolean {
    return this.entry.status === 'submitted' || this.entry.status === 'dismissed' || this.entry.status === 'expired';
  }

  private async triggerSubmit(action: string, label?: string, summary?: string): Promise<void> {
    if (!this.online || this.busy || this.isSettled()) return;
    this.busy = true;
    clearTimeout(this.saveTimer);
    try {
      await this.onSubmitAction(this.entry.id, action, this.stateMap(), label, summary);
    } finally {
      this.busy = false;
    }
  }

  private async triggerDismiss(): Promise<void> {
    if (!this.online || this.busy || this.isSettled()) return;
    this.busy = true;
    try { await this.onDismiss(this.entry.id); } finally { this.busy = false; }
  }

  private async triggerPromote(): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try {
      const id = await this.onPromote(this.entry.id);
      if (id !== undefined && id.length > 0) this.promotedId = id;
    } finally {
      this.busy = false;
    }
  }

  private resetState(): void {
    if (this.isSettled()) return;
    this.stateJson = this.entry.initialStateJson;
    void this.onSaveState(this.entry.id, parseGenUiStateJson(this.stateJson));
  }

  private settledLineText(): string {
    const s = requestStrings(this.lang);
    if (this.entry.status === 'dismissed') return `${this.entry.title} · ${s.genUiDismissed}`;
    if (this.entry.status === 'expired') return `${this.entry.title} · ${s.genUiExpired}`;
    const summary = this.entry.submission?.summary ?? this.entry.submission?.label ?? '';
    return summary.length > 0 ? `${this.entry.title} · ${summary}` : `${this.entry.title} · ${s.genUiSubmitted}`;
  }

  private htmlHeight(): number {
    const raw = this.entry.height ?? 300;
    return Math.max(160, Math.min(540, raw));
  }

  @Builder
  private SpecNode(node: GenUiNode, pathKey: string) {
    if (node.type === 'stack' || node.type === 'vstack' || node.type === 'column' || node.type === 'section') {
      Column({ space: node.gap ?? 8 }) {
        if (node.title !== undefined && node.title.length > 0) {
          Text(node.title)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .width('100%');
        }
        ForEach(node.children ?? [], (child: GenUiNode, idx: number) => {
          this.SpecNode(child, `${pathKey}.${idx}`);
        }, (_c: GenUiNode, idx: number): string => `${pathKey}.${idx}`);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else if (node.type === 'row' || node.type === 'hstack') {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(node.children ?? [], (child: GenUiNode, idx: number) => {
          Column() {
            this.SpecNode(child, `${pathKey}.r${idx}`);
          }
          .margin({ right: node.gap ?? 8, bottom: 6 });
        }, (_c: GenUiNode, idx: number): string => `${pathKey}.r${idx}`);
      }
      .width('100%');
    } else if (node.type === 'card' || node.type === 'box') {
      Column({ space: 8 }) {
        if (node.title !== undefined && node.title.length > 0) {
          Text(node.title)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
        }
        ForEach(node.children ?? [], (child: GenUiNode, idx: number) => {
          this.SpecNode(child, `${pathKey}.c${idx}`);
        }, (_c: GenUiNode, idx: number): string => `${pathKey}.c${idx}`);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(10)
      .backgroundColor(this.palette.subtle)
      .borderRadius(11);
    } else if (node.type === 'heading' || node.type === 'title') {
      Text(node.text ?? node.title ?? '')
        .fontSize(scaledFont(15.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .width('100%');
    } else if (node.type === 'text' || node.type === 'paragraph') {
      Text(node.text ?? '')
        .fontSize(scaledFont(13.5, this.textSizeIndex))
        .fontColor(node.tone === 'muted' ? this.palette.ink3 : this.palette.ink2)
        .width('100%');
    } else if (node.type === 'markdown') {
      MarkdownText({
        blocks: parseMarkdown(node.text ?? ''),
        palette: this.palette,
        language: this.lang,
        textSizeIndex: this.textSizeIndex,
      });
    } else if (node.type === 'badge' || node.type === 'pill') {
      Text(node.label ?? node.text ?? '')
        .fontSize(scaledFont(11.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(node.tone === 'danger' ? this.palette.dangerStrong
          : (node.tone === 'success' ? this.palette.success : this.palette.ink2))
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .backgroundColor(node.tone === 'danger' ? this.palette.dangerTint
          : (node.tone === 'success' ? this.palette.successTint : this.palette.subtle))
        .borderRadius(999);
    } else if (node.type === 'divider') {
      Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
    } else if (node.type === 'metric' || node.type === 'stat') {
      Column({ space: 2 }) {
        if (node.label !== undefined) {
          Text(node.label)
            .fontSize(scaledFont(11.5, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        Text(node.bind !== undefined ? this.readString(node.bind, node.value ?? '') : (node.value ?? node.text ?? ''))
          .fontSize(scaledFont(18, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink);
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor(this.palette.subtle)
      .borderRadius(10);
    } else if (node.type === 'progress') {
      Column({ space: 4 }) {
        if (node.label !== undefined) {
          Text(node.label)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.ink2);
        }
        Progress({
          value: Math.max(0, Math.min(100, node.bind !== undefined ? this.readNumber(node.bind, 0) : (node.progress ?? 0))),
          total: node.max ?? 100,
          type: ProgressType.Linear,
        })
          .width('100%')
          .color(this.palette.control)
          .backgroundColor(this.palette.track);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else if (node.type === 'callout' || node.type === 'alert') {
      Column({ space: 3 }) {
        if (node.title !== undefined && node.title.length > 0) {
          Text(node.title)
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(node.tone === 'danger' ? this.palette.danger
              : (node.tone === 'warning' ? this.palette.warning : this.palette.ink));
        }
        if ((node.text ?? node.description ?? '').length > 0) {
          Text(node.text ?? node.description ?? '')
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.ink2);
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(10)
      .backgroundColor(node.tone === 'danger' ? this.palette.dangerTint
        : (node.tone === 'warning' ? this.palette.warningTint : this.palette.subtle))
      .borderRadius(10);
    } else if (node.type === 'code') {
      Text(node.code ?? node.text ?? '')
        .fontSize(scaledFont(12, this.textSizeIndex))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink)
        .padding(10)
        .backgroundColor(this.palette.codeBlock)
        .borderRadius(10)
        .width('100%');
    } else if (node.type === 'kv' && (node.kvItems?.length ?? 0) > 0) {
      Column({ space: 5 }) {
        ForEach(node.kvItems ?? [], (kv: GenUiKvItem, idx: number) => {
          Row({ space: 8 }) {
            Text(kv.label)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width(96);
            Text(kv.value)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontFamily(kv.mono === true ? MONO_FONT_FAMILY : '')
              .fontColor(this.palette.ink)
              .layoutWeight(1);
          }
          .width('100%');
        }, (_kv: GenUiKvItem, idx: number): string => `${pathKey}.kv${idx}`);
      }
      .width('100%')
      .padding(10)
      .backgroundColor(this.palette.subtle)
      .borderRadius(10);
    } else if (node.type === 'table' && (node.tableColumns?.length ?? 0) > 0) {
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          ForEach(node.tableColumns ?? [], (col: GenUiTableColumn) => {
            Text(col.label)
              .fontSize(scaledFont(11.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .layoutWeight(1)
              .maxLines(1);
          }, (col: GenUiTableColumn): string => `${pathKey}.th.${col.key}`);
        }
        .width('100%')
        .padding({ bottom: 4 })
        .border({ width: { bottom: 0.5 }, color: this.palette.line });

        ForEach(node.tableRows ?? [], (r: Record<string, string>, rIdx: number) => {
          Row({ space: 6 }) {
            ForEach(node.tableColumns ?? [], (col: GenUiTableColumn) => {
              Text(r[col.key] ?? '')
                .fontSize(scaledFont(12, this.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1)
                .maxLines(2);
            }, (col: GenUiTableColumn): string => `${pathKey}.tr${rIdx}.${col.key}`);
          }
          .width('100%')
          .padding({ top: 3, bottom: 3 });
        }, (_r: Record<string, string>, rIdx: number): string => `${pathKey}.tr${rIdx}`);
      }
      .width('100%')
      .padding(10)
      .backgroundColor(this.palette.subtle)
      .borderRadius(10);
    } else if (node.type === 'input' || node.type === 'text_input' || node.type === 'number_input') {
      Column({ space: 4 }) {
        if (node.label !== undefined && node.label.length > 0) {
          Text(node.label)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink2);
        }
        TextInput({
          text: this.readString(node.bind, node.value ?? ''),
          placeholder: node.placeholder ?? '',
        })
          .type(node.type === 'number_input' ? InputType.NUMBER_DECIMAL : InputType.Normal)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .enabled(this.online && !this.isSettled() && node.disabled !== true)
          .onChange((val: string): void => {
            if (node.bind !== undefined) {
              if (node.type === 'number_input') {
                const n = Number(val);
                this.writeKey(node.bind, Number.isFinite(n) && val.trim().length > 0 ? n : val);
              } else {
                this.writeKey(node.bind, val);
              }
            }
          });
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else if (node.type === 'textarea') {
      Column({ space: 4 }) {
        if (node.label !== undefined && node.label.length > 0) {
          Text(node.label)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink2);
        }
        TextArea({
          text: this.readString(node.bind, node.value ?? ''),
          placeholder: node.placeholder ?? '',
        })
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .constraintSize({ minHeight: 56, maxHeight: 140 })
          .enabled(this.online && !this.isSettled() && node.disabled !== true)
          .onChange((val: string): void => {
            if (node.bind !== undefined) this.writeKey(node.bind, val);
          });
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else if (node.type === 'toggle' || node.type === 'switch' || node.type === 'checkbox') {
      Row({ space: 8 }) {
        Text(node.label ?? node.text ?? '')
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Toggle({ type: ToggleType.Switch, isOn: this.readBool(node.bind) })
          .selectedColor(this.palette.switchOn)
          .enabled(this.online && !this.isSettled() && node.disabled !== true)
          .onChange((isOn: boolean): void => {
            if (node.bind !== undefined) this.writeKey(node.bind, isOn);
          });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
    } else if ((node.type === 'select' || node.type === 'radio' || node.type === 'segmented' || node.type === 'multiselect') &&
      (node.options?.length ?? 0) > 0) {
      Column({ space: 5 }) {
        if (node.label !== undefined && node.label.length > 0) {
          Text(node.label)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink2);
        }
        ForEach(node.options ?? [], (opt: GenUiOption) => {
          Row({ space: 8 }) {
            RequestChoiceMark({
              multi: node.type === 'multiselect',
              checked: node.type === 'multiselect'
                ? this.readList(node.bind).includes(opt.value)
                : this.readString(node.bind) === opt.value,
              palette: this.palette,
            });
            Column({ space: 1 }) {
              Text(opt.label)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontColor(this.palette.ink);
              if (opt.description !== undefined && opt.description.length > 0) {
                Text(opt.description)
                  .fontSize(scaledFont(11.5, this.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);
          }
          .width('100%')
          .padding({ left: 8, right: 8, top: 7, bottom: 7 })
          .borderRadius(9)
          .backgroundColor((node.type === 'multiselect'
            ? this.readList(node.bind).includes(opt.value)
            : this.readString(node.bind) === opt.value)
            ? this.palette.controlTint : Color.Transparent)
          .onClick((): void => {
            if (!this.online || this.isSettled() || node.disabled === true || node.bind === undefined) return;
            if (node.type === 'multiselect') {
              const cur = this.readList(node.bind);
              const next = cur.includes(opt.value)
                ? cur.filter((v: string): boolean => v !== opt.value)
                : cur.concat([opt.value]);
              this.writeKey(node.bind, next);
            } else {
              this.writeKey(node.bind, opt.value);
            }
          });
        }, (opt: GenUiOption): string => `${pathKey}.opt.${opt.value}`);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else if (node.type === 'slider') {
      Column({ space: 4 }) {
        Row() {
          Text(node.label ?? '')
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
          Text(String(this.readNumber(node.bind, node.min ?? 0)))
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink);
        }
        .width('100%');
        Slider({
          value: this.readNumber(node.bind, node.min ?? 0),
          min: node.min ?? 0,
          max: node.max ?? 100,
          step: node.step ?? 1,
        })
          .selectedColor(this.palette.control)
          .enabled(this.online && !this.isSettled() && node.disabled !== true)
          .onChange((val: number): void => {
            if (node.bind !== undefined) this.writeKey(node.bind, val);
          });
      }
      .width('100%');
    } else if (node.type === 'tabs' && (node.tabs?.length ?? 0) > 0) {
      Column({ space: 8 }) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(node.tabs ?? [], (tab: GenUiTabItem, idx: number) => {
            Text(tab.label)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontWeight((this.activeTabByNode[pathKey] ?? 0) === idx ? FontWeight.Medium : FontWeight.Normal)
              .fontColor((this.activeTabByNode[pathKey] ?? 0) === idx ? this.palette.control : this.palette.ink2)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .margin({ right: 6, bottom: 6 })
              .backgroundColor((this.activeTabByNode[pathKey] ?? 0) === idx ? this.palette.controlTint : this.palette.subtle)
              .borderRadius(9)
              .onClick((): void => {
                const next: Record<string, number> = {};
                const keys = Object.keys(this.activeTabByNode);
                for (let k = 0; k < keys.length; k++) next[keys[k]] = this.activeTabByNode[keys[k]];
                next[pathKey] = idx;
                this.activeTabByNode = next;
              });
          }, (tab: GenUiTabItem, idx: number): string => `${pathKey}.t${tab.id}-${idx}`);
        }
        .width('100%');

        ForEach((node.tabs ?? [])[this.activeTabByNode[pathKey] ?? 0]?.children ?? [], (child: GenUiNode, idx: number) => {
          this.SpecNode(child, `${pathKey}.tb${this.activeTabByNode[pathKey] ?? 0}.${idx}`);
        }, (_c: GenUiNode, idx: number): string => `${pathKey}.tb${this.activeTabByNode[pathKey] ?? 0}.${idx}`);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    } else if (node.type === 'button') {
      Button(node.label ?? node.text ?? requestStrings(this.lang).genUiSubmitAction)
        .height(36)
        .fontSize(scaledFont(13.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(node.variant === 'danger' ? this.palette.danger
          : (node.variant === 'secondary' ? this.palette.ink : this.palette.primaryInk))
        .backgroundColor(node.variant === 'danger' ? this.palette.dangerTint
          : (node.variant === 'secondary' ? this.palette.subtle : this.palette.primaryBg))
        .borderRadius(10)
        .padding({ left: 14, right: 14 })
        .enabled(this.online && !this.busy && !this.isSettled() && node.disabled !== true)
        .onClick((): void => {
          void this.triggerSubmit(node.action ?? 'submit', node.label ?? node.text);
        });
    } else {
      Row({ space: 8 }) {
        KettuIcon({ icon: 'info', iconSize: 14, tint: this.palette.ink3 });
        Text(requestStrings(this.lang).genUiUnsupportedBlock.replace('{type}', node.type || 'unknown'))
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .borderRadius(10)
      .border({ width: 0.75, style: BorderStyle.Dashed, color: this.palette.line });
    }
  }

  build() {
    if (this.isSettled()) {
      RequestDoneLine({
        icon: this.entry.status === 'submitted' ? 'check-circle' : 'x-circle',
        tone: this.entry.status === 'submitted' ? 'ok' : 'muted',
        text: this.settledLineText(),
        deviceName: this.entry.device?.name ?? '',
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
      });
    } else {
      Column({ space: 0 }) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            RequestAgentHeading({
              icon: 'sliders',
              title: this.entry.title,
              badgeText: this.entry.status === 'waiting' && this.entry.interaction === 'blocking'
                ? requestStrings(this.lang).genUiWaitingForInput
                : '',
              palette: this.palette,
              textSizeIndex: this.textSizeIndex,
              isDark: this.isDark,
            });
          }

          if (this.entry.specSubtitle !== undefined && this.entry.specSubtitle.length > 0) {
            Text(this.entry.specSubtitle)
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%');
          }

          if (this.entry.mode === 'html' && this.entry.html !== undefined && this.entry.html.length > 0) {
            Web({ src: 'about:blank', controller: this.webController })
              .width('100%')
              .height(this.htmlHeight())
              .borderRadius(11)
              .javaScriptAccess(true)
              .domStorageAccess(false)
              .fileAccess(false)
              .onControllerAttached((): void => {
                try {
                  this.webController.loadData(this.entry.html ?? '', 'text/html', 'UTF-8', 'https://genui.invalid/', '');
                } catch { /* ignore */ }
              })
              .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse => {
                const url = event.request.getRequestUrl();
                if (url === 'about:blank' || url.startsWith('https://genui.invalid/')) {
                  const res = new WebResourceResponse();
                  res.setResponseHeader([{ headerKey: 'Content-Security-Policy', headerValue: GENUI_CSP }]);
                  res.setResponseEncoding('utf-8');
                  res.setResponseMimeType('text/html');
                  res.setResponseCode(200);
                  res.setReasonMessage('OK');
                  res.setResponseData(this.entry.html ?? '');
                  return res;
                }
                const blocked = new WebResourceResponse();
                blocked.setResponseCode(403);
                blocked.setReasonMessage('Blocked');
                blocked.setResponseData('');
                return blocked;
              });
          } else if (this.entry.specBody !== undefined && this.entry.specBody.length > 0) {
            ForEach(this.entry.specBody, (node: GenUiNode, idx: number) => {
              this.SpecNode(node, `root.${idx}`);
            }, (_n: GenUiNode, idx: number): string => `root.${idx}`);
          } else if (this.entry.fallbackMarkdown !== undefined && this.entry.fallbackMarkdown.length > 0) {
            MarkdownText({
              blocks: parseMarkdown(this.entry.fallbackMarkdown),
              palette: this.palette,
              language: this.lang,
              textSizeIndex: this.textSizeIndex,
            });
          }

          if (this.entry.specFooterHint !== undefined && this.entry.specFooterHint.length > 0) {
            Text(this.entry.specFooterHint)
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%');
          }
        }
        .width('100%')
        .padding(12);

        Divider().color(this.palette.line).strokeWidth(0.5);

        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          Row({ space: 6 }) {
            if (this.entry.interaction === 'blocking') {
              Button(requestStrings(this.lang).genUiDismiss)
                .height(34)
                .fontSize(scaledFont(12.5, this.textSizeIndex))
                .fontColor(this.palette.ink2)
                .backgroundColor(this.palette.subtle)
                .borderRadius(9)
                .padding({ left: 10, right: 10 })
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.triggerDismiss(); });
            }
            if (this.entry.mode === 'spec') {
              Button(requestStrings(this.lang).genUiReset)
                .height(34)
                .fontSize(scaledFont(12.5, this.textSizeIndex))
                .fontColor(this.palette.ink2)
                .backgroundColor(this.palette.subtle)
                .borderRadius(9)
                .padding({ left: 10, right: 10 })
                .enabled(!this.busy)
                .onClick((): void => this.resetState());
            } else if (this.promotedId.length === 0) {
              Button(requestStrings(this.lang).genUiPromote)
                .height(34)
                .fontSize(scaledFont(12.5, this.textSizeIndex))
                .fontColor(this.palette.ink2)
                .backgroundColor(this.palette.subtle)
                .borderRadius(9)
                .padding({ left: 10, right: 10 })
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.triggerPromote(); });
            } else {
              Text(requestStrings(this.lang).genUiPromoted)
                .fontSize(scaledFont(12, this.textSizeIndex))
                .fontColor(this.palette.ok)
                .padding({ left: 6, top: 8 });
            }
          }
          .margin({ bottom: 4 });

          Row({ space: 6 }) {
            if ((this.entry.specFooterActions?.length ?? 0) > 0) {
              ForEach(this.entry.specFooterActions ?? [], (act: GenUiFooterAction, idx: number) => {
                Button(act.label)
                  .height(34)
                  .fontSize(scaledFont(13, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(act.variant === 'danger' ? this.palette.danger
                    : (act.variant === 'secondary' ? this.palette.ink : this.palette.primaryInk))
                  .backgroundColor(act.variant === 'danger' ? this.palette.dangerTint
                    : (act.variant === 'secondary' ? this.palette.subtle : this.palette.primaryBg))
                  .borderRadius(9)
                  .padding({ left: 12, right: 12 })
                  .enabled(this.online && !this.busy)
                  .onClick((): void => { void this.triggerSubmit(act.action, act.label, act.summary); });
              }, (act: GenUiFooterAction, idx: number): string => `${act.id ?? act.action}-${idx}`);
            } else if (this.entry.interaction === 'blocking') {
              Button(requestStrings(this.lang).genUiSubmitAction)
                .height(34)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(9)
                .padding({ left: 14, right: 14 })
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.triggerSubmit('submit', requestStrings(this.lang).genUiSubmitAction); });
            }
          }
          .margin({ bottom: 4 });
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 });
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({
        width: this.entry.interaction === 'blocking' ? 1 : 0.5,
        color: this.entry.interaction === 'blocking' ? this.palette.attRing : this.palette.line,
      });
    }
  }
}
