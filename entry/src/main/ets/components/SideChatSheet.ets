// Side chat sheet ported 1:1 from Kettu for iOS (SideChatSheet.swift):
// asks questions beside the session without entering its main conversation.

import { pasteboard } from '@kit.BasicServicesKit';
import type { SideChatAgent, SideChatEntry, SideChatView } from '@kettu/kit';
import { ReplyCard, parseMarkdown } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  formatAppActionFailure,
  resolveSideChatClearOutcome,
  resolveSideChatUndoOutcome,
} from '../state/ActionFeedback';
import { ToastOverlay } from './ToastOverlay';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { agentMarkMedia } from './AgentMark';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';
import { MarkdownText } from './MarkdownText';

@Component
export struct SideChatSheet {
  @ObjectLink store: AppStore;
  @Prop sessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @State private draft: string = '';
  @State private agents: SideChatAgent[] = [];
  @State private pickedAgentId: string = '';
  @State private choseAgent: boolean = false;
  @State private cleared: boolean = false;
  @State private clearing: boolean = false;
  @State private undoingClear: boolean = false;
  @State private copiedId: string = '';
  private scroller: Scroller = new Scroller();
  private clearTimer: number = -1;
  private copyTimer: number = -1;
  onClose: () => void = () => {};
  onQuoteToComposer: (text: string) => void = () => {};

  aboutToAppear(): void {
    void this.loadSideAgents();
  }

  aboutToDisappear(): void {
    clearTimeout(this.clearTimer);
    clearTimeout(this.copyTimer);
  }

  private async loadSideAgents(): Promise<void> {
    if (this.chat()?.route !== 'none') return;
    const list = await this.store.sideAgents(this.sessionId);
    this.agents = list;
    if (this.pickedAgentId.length === 0 && list.length > 0) {
      this.pickedAgentId = list[0].agentId;
    }
  }

  private chat(): SideChatView | undefined {
    return this.store.activeThread.sessionId === this.sessionId ? this.store.activeThread.sideChat : undefined;
  }

  private entries(): SideChatEntry[] {
    return this.chat()?.entries ?? [];
  }

  private isAnswering(): boolean {
    const list = this.entries();
    return list.length > 0 && list[list.length - 1].status === 'answering';
  }

  private isOtherRoute(): boolean {
    return this.chat()?.route === 'none';
  }

  private effectiveAgentId(): string {
    if (this.isOtherRoute()) {
      return this.pickedAgentId || this.chat()?.answerAgent || '';
    }
    return this.store.activeThread.agentId || this.store.activeSummary?.agentId || '';
  }

  private agentName(id: string): string {
    const hostId = this.store.activeSummary?.hostId ?? this.sessionId.split('/')[0];
    const fromSide = this.agents.find((a: SideChatAgent): boolean => a.agentId === id);
    if (fromSide !== undefined && fromSide.name.length > 0) return fromSide.name;
    return this.store.agentNameForHost(hostId, id);
  }

  private needsAgentPick(): boolean {
    const c = this.chat();
    return this.isOtherRoute() && !this.choseAgent && this.entries().length === 0 &&
      (c?.answerAgent === undefined || c.answerAgent.length === 0);
  }

  private async sendQuestion(): Promise<void> {
    const question = this.draft.trim();
    if (question.length === 0 || this.isAnswering()) return;
    const agentArg = this.isOtherRoute() ? (this.pickedAgentId || this.chat()?.answerAgent) : undefined;
    const prevCleared = this.cleared;
    this.draft = '';
    this.cleared = false;
    const res = await this.store.sideAskResult(this.sessionId, question, undefined, agentArg);
    if (!res.ok) {
      if (this.draft.length === 0) this.draft = question;
      if (prevCleared && this.entries().length === 0) this.cleared = true;
      this.store.showToast(
        formatAppActionFailure('side_chat_ask', res.error, this.strings.language),
        '',
        undefined,
        'alert',
        4.5,
      );
      return;
    }
    setTimeout((): void => this.scroller.scrollEdge(Edge.Bottom), 60);
  }

  private async handleStop(): Promise<void> {
    const res = await this.store.sideStopResult(this.sessionId);
    if (!res.ok) {
      this.store.showToast(
        formatAppActionFailure('side_chat_stop', res.error, this.strings.language),
        '',
        undefined,
        'alert',
        4.5,
      );
    }
  }

  private async handleClear(): Promise<void> {
    if (this.isAnswering() || this.clearing || this.undoingClear) return;
    this.clearing = true;
    try {
      const res = await this.store.sideClearResult(this.sessionId, false);
      const next = resolveSideChatClearOutcome(res, this.strings.language);
      this.cleared = next.cleared;
      if (next.restartTimer) {
        clearTimeout(this.clearTimer);
        this.clearTimer = setTimeout((): void => { this.cleared = false; }, 6000);
      }
      if (next.errorMessage.length > 0) {
        this.store.showToast(next.errorMessage, '', undefined, 'alert', 4.5);
      }
    } finally {
      this.clearing = false;
    }
  }

  private async handleUndoClear(): Promise<void> {
    if (this.undoingClear) return;
    this.undoingClear = true;
    clearTimeout(this.clearTimer);
    try {
      const res = await this.store.sideClearResult(this.sessionId, true);
      const next = resolveSideChatUndoOutcome(res, this.strings.language);
      this.cleared = next.cleared;
      if (next.errorMessage.length > 0) {
        this.store.showToast(next.errorMessage, '', undefined, 'alert', 4.5);
      }
    } finally {
      this.undoingClear = false;
    }
  }

  private copyAnswer(entry: SideChatEntry): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, ReplyCard.plain(entry.answer));
      void pasteboard.getSystemPasteboard().setData(data);
      this.copiedId = entry.id;
      clearTimeout(this.copyTimer);
      this.copyTimer = setTimeout((): void => { this.copiedId = ''; }, 1600);
    } catch { /* ignore */ }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column({ space: 0 }) {
      // Header
      Row({ space: 10 }) {
        KettuIcon({ icon: 'side-chat', iconSize: 20, tint: this.palette.control });
        Column({ space: 1 }) {
          Text(sessionStrings(this.strings.language).sideChat)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(this.isOtherRoute()
            ? sessionStrings(this.strings.language).sideChatOtherSub
            : sessionStrings(this.strings.language).sideChatSub)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);

        if (this.cleared) {
          Button(sessionStrings(this.strings.language).sideChatUndo)
            .height(30)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(15)
            .padding({ left: 12, right: 12 })
            .enabled(!this.undoingClear)
            .opacity(this.undoingClear ? 0.5 : 1)
            .onClick((): void => { void this.handleUndoClear(); });
        } else if (this.entries().length > 0) {
          Button(sessionStrings(this.strings.language).sideChatClear)
            .height(30)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .backgroundColor(this.palette.subtle)
            .borderRadius(15)
            .padding({ left: 12, right: 12 })
            .enabled(!this.isAnswering() && !this.clearing)
            .opacity(this.isAnswering() || this.clearing ? 0.45 : 1)
            .onClick((): void => { void this.handleClear(); });
        }

        Row() {
          KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink3 });
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .borderRadius(16)
        .backgroundColor(this.palette.subtle)
        .accessibilityText(sessionStrings(this.strings.language).closeLabel)
        .onClick((): void => this.onClose());
      }
      .width('100%')
      .padding({ left: 18, right: 14, top: 18, bottom: 12 })
      .alignItems(VerticalAlign.Center);

      if (this.needsAgentPick()) {
        this.AgentPickerBody();
      } else {
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            if (this.entries().length === 0) {
              this.IntroBody();
            } else {
              ForEach(this.entries(), (entry: SideChatEntry) => {
                this.SideEntryView(entry);
              }, (entry: SideChatEntry): string => `${entry.id}:${entry.status}:${entry.answer.length}`);
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 18, right: 18, top: 4, bottom: 14 });
        }
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .width('100%');

        // Bottom input bar
        Row({ space: 8 }) {
          TextInput({
            text: this.draft,
            placeholder: this.entries().length === 0
              ? sessionStrings(this.strings.language).sideChatAskPlaceholder
              : sessionStrings(this.strings.language).sideChatFollowUpPlaceholder,
          })
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(Color.Transparent)
            .layoutWeight(1)
            .height(38)
            .enterKeyType(EnterKeyType.Send)
            .onChange((val: string): void => { this.draft = val; })
            .onSubmit((): void => { void this.sendQuestion(); });

          if (this.isAnswering()) {
            Row() {
              KettuIcon({ icon: 'stop', iconSize: 16, tint: this.palette.onFill });
            }
            .width(32)
            .height(32)
            .justifyContent(FlexAlign.Center)
            .borderRadius(16)
            .backgroundColor(this.palette.inkFill)
            .onClick((): void => { void this.handleStop(); });
          } else {
            Row() {
              KettuIcon({ icon: 'send-up', iconSize: 16, tint: this.draft.trim().length > 0 ? this.palette.onFill : this.palette.faint });
            }
            .width(32)
            .height(32)
            .justifyContent(FlexAlign.Center)
            .borderRadius(16)
            .backgroundColor(this.draft.trim().length > 0 ? this.palette.inkFill : this.palette.selected)
            .onClick((): void => { void this.sendQuestion(); });
          }
        }
        .width('100%')
        .padding({ left: 14, right: 8, top: 5, bottom: 5 })
        .margin({ left: 14, right: 14, top: 6, bottom: 16 })
        .borderRadius(22)
        .backgroundColor(this.palette.subtle)
        .border({ width: 0.5, color: this.palette.line });
      }
    }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.card);

      ToastOverlay({
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        bottomOffset: 76,
        language: this.strings.language,
      });
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private IntroBody() {
    Column({ space: 10 }) {
      Text(sessionStrings(this.strings.language).sideChatIntroTitle.replace(
        '{agent}', this.agentName(this.effectiveAgentId())))
        .fontSize(scaledFont(15, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink);
      this.BulletRow('eye', sessionStrings(this.strings.language).sideChatBullet1);
      this.BulletRow('pause', sessionStrings(this.strings.language).sideChatBullet2);
      this.BulletRow('wrench', sessionStrings(this.strings.language).sideChatBullet3);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 4 });
  }

  @Builder
  private BulletRow(icon: string, copy: string) {
    Row({ space: 10 }) {
      KettuIcon({ icon, iconSize: 15, tint: this.palette.ink3 }).margin({ top: 2 });
      Text(copy)
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .layoutWeight(1);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top);
  }

  @Builder
  private AgentPickerBody() {
    Column({ space: 12 }) {
      Text(sessionStrings(this.strings.language).sideChatUnsupportedTitle.replace(
        '{agent}', this.agentName(this.store.activeSummary?.agentId ?? '')))
        .fontSize(scaledFont(15, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink);
      Text(sessionStrings(this.strings.language).sideChatUnsupportedBody.replace(
        '{host}', this.store.activeHost?.name ?? this.store.activeSummary?.hostName ?? ''))
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.palette.ink2);
      if (this.agents.length === 0) {
        Text(sessionStrings(this.strings.language).sideChatNoOtherAgent)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      } else {
        Column({ space: 6 }) {
          Text(sessionStrings(this.strings.language).sideChatAnswerWith)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
          ForEach(this.agents, (agent: SideChatAgent) => {
            Row({ space: 10 }) {
              if (agentMarkMedia(agent.agentId, this.isDark) !== null) {
                Image(agentMarkMedia(agent.agentId, this.isDark) as Resource)
                  .width(18)
                  .height(18)
                  .objectFit(ImageFit.Contain);
              }
              Text(agent.name)
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              if (this.pickedAgentId === agent.agentId) {
                KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.control });
              }
            }
            .width('100%')
            .constraintSize({ minHeight: 44 })
            .padding({ left: 12, right: 12 })
            .borderRadius(12)
            .backgroundColor(this.pickedAgentId === agent.agentId ? this.palette.selected : this.palette.subtle)
            .onClick((): void => { this.pickedAgentId = agent.agentId; });
          }, (agent: SideChatAgent): string => agent.agentId);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        Blank();
        Button(sessionStrings(this.strings.language).sideChatAskWith.replace(
          '{agent}', this.agentName(this.pickedAgentId || this.agents[0].agentId)))
          .width('100%')
          .height(44)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.onFill)
          .backgroundColor(this.palette.inkFill)
          .borderRadius(14)
          .onClick((): void => {
            if (this.pickedAgentId.length === 0 && this.agents.length > 0) {
              this.pickedAgentId = this.agents[0].agentId;
            }
            this.choseAgent = true;
          });
      }
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 18, right: 18, top: 4, bottom: 20 });
  }

  @Builder
  private SideEntryView(entry: SideChatEntry) {
    Column({ space: 8 }) {
      // User question bubble (right aligned)
      Row() {
        Blank();
        Column({ space: 4 }) {
          if (entry.quote !== undefined && entry.quote.length > 0) {
            Text(entry.quote)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 7 })
              .border({ width: { left: 2 }, color: this.palette.lineStrong });
          }
          Text(entry.question)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink);
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor(this.palette.subtle)
        .constraintSize({ maxWidth: '86%' });
      }
      .width('100%');

      // Answer body
      if (entry.answer.length > 0) {
        MarkdownText({
          blocks: parseMarkdown(entry.answer, { streaming: entry.status === 'answering' }),
          palette: this.palette,
          language: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark,
          streaming: entry.status === 'answering',
        });
      }

      if (entry.status === 'answering') {
        Row({ space: 8 }) {
          TurnDots({ phase: 'think', color: this.palette.ink3, dotGridSize: 16 });
          Text(sessionStrings(this.strings.language).sideChatAnswering)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .alignItems(VerticalAlign.Center);
      } else if (entry.status === 'failed') {
        Text(entry.error || sessionStrings(this.strings.language).sideChatAnswerFailed)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.dangerStrong);
      } else if (entry.status === 'stopped') {
        Text(sessionStrings(this.strings.language).stopped)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }

      if (entry.status !== 'answering' && entry.answer.trim().length > 0) {
        Row({ space: 14 }) {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'quote', iconSize: 14, tint: this.palette.ink3 });
            Text(sessionStrings(this.strings.language).sideChatQuoteInComposer)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .padding({ top: 4, bottom: 4 })
          .onClick((): void => {
            this.onQuoteToComposer(entry.answer.trim());
            this.onClose();
          });

          Row({ space: 5 }) {
            KettuIcon({ icon: this.copiedId === entry.id ? 'check' : 'copy', iconSize: 14, tint: this.palette.ink3 });
            Text(this.copiedId === entry.id
              ? sessionStrings(this.strings.language).sideChatCopied
              : sessionStrings(this.strings.language).sideChatCopy)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .padding({ top: 4, bottom: 4 })
          .onClick((): void => this.copyAnswer(entry));
        }
        .width('100%');
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }
}
