import { stepTime } from '@kettu/kit';
import type { AttachmentRecord, ConversationRow, QuestionAnswer, QuestionResult } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { ApprovalCard } from './ApprovalCard';
import { BotChangeCard, BotDispatchCard, BotHandoffRow } from './BotThreadCards';
import { KettuIcon } from './KettuIcon';
import { MarkdownText } from './MarkdownText';
import { QuestionCard } from './QuestionCard';
import { ThreadSubagentCard } from './SubagentViews';

@Component
export struct ThreadEntryView {
  @Prop row: ConversationRow;
  @Prop anchorId: string = '';
  @Prop @Watch('revealSearchHit') searchTarget: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @State expanded: boolean = false;
  @State canExpand: boolean = false;
  onResolvePermission: (requestId: string, optionId: string, note?: string) => Promise<void> = async () => {};
  onSubmitQuestion: (requestId: string, answers: QuestionAnswer[]) => Promise<void> = async () => {};

  aboutToAppear(): void { this.revealSearchHit(); }

  revealSearchHit(): void {
    if (this.searchTarget) this.expanded = true;
  }

  @Builder
  private Images() {
    ForEach(this.row.entries[0].images ?? [], (source: string) => {
      Image(source).constraintSize({ maxHeight: 260 }).objectFit(ImageFit.Contain).borderRadius(8);
    }, (_source: string, index: number): string => String(index));
    ForEach(this.row.entries[0].attachments ?? [], (attachment: AttachmentRecord) => {
      Text(attachment.name).fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.threadMuted);
    }, (attachment: AttachmentRecord, index: number): string => `${index}:${attachment.id}:${attachment.name}`);
  }

  @Builder
  private UserBubble() {
    Column({ space: 4 }) {
      Scroll() {
        Column({ space: 5 }) {
          MarkdownText({ blocks: this.row.markdown, user: true, palette: this.palette, language: this.strings.language,
            textSizeIndex: this.textSizeIndex });
          this.Images();
        }.alignItems(HorizontalAlign.Start).onAreaChange((_old: Area, next: Area): void => {
          this.canExpand = Number(next.height) > scaledFont(21 * 6, this.textSizeIndex);
        });
      }
      .constraintSize({ maxHeight: this.expanded ? 100000 : scaledFont(21 * 6, this.textSizeIndex) })
      .enableScrollInteraction(false).scrollBar(BarState.Off).align(Alignment.TopStart);
      if (this.canExpand) {
        Button(this.expanded ? sessionStrings(this.strings.language).showLess : sessionStrings(this.strings.language).showMore)
          .height(28).padding(0).fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.control)
          .backgroundColor(Color.Transparent).onClick((): void => { this.expanded = !this.expanded; });
      }
    }.alignItems(HorizontalAlign.Start).padding({ left: 14, right: 14, top: 9, bottom: 9 })
      .backgroundColor(this.palette.subtle).borderRadius(20);
    if (this.row.entries[0].steered === true) {
      Text(sessionStrings(this.strings.language).steered).fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.threadMuted);
    }
  }

  private stopLabel(): string {
    const entry = this.row.entries[0];
    const copy = sessionStrings(this.strings.language);
    const chinese = this.strings.language === 'zh-CN';
    const duration = stepTime(entry.durationMs ?? 0, chinese);
    if (entry.stopReason === 'end_turn' || entry.stopReason === 'completed' || entry.stopReason === '') {
      return `${copy.turnEnd} ${duration}`;
    }
    let reason = copy.stopped;
    if (entry.stopReason === 'refusal') reason = chinese ? '已拒绝' : 'Refused';
    else if (entry.stopReason === 'max_tokens') reason = chinese ? '已在 token 上限处停止' : 'Stopped at the token limit';
    else if (entry.stopReason === 'cancelled') reason = chinese ? '已取消' : 'Cancelled';
    return `${reason} · ${duration}`;
  }

  build() {
    Column({ space: 5 }) {
      if (this.row.entries[0].kind === 'user') {
        Column({ space: 4 }) { this.UserBubble(); }
          .alignItems(HorizontalAlign.End).padding({ left: 59 }).width('100%');
      } else if (this.row.entries[0].kind === 'assistant') {
        MarkdownText({ blocks: this.row.markdown, palette: this.palette, language: this.strings.language,
          textSizeIndex: this.textSizeIndex });
        if (this.row.id === this.row.entries[0].id) this.Images();
      } else if (this.row.entries[0].kind === 'permission' && this.row.entries[0].permission !== undefined) {
        ApprovalCard({ request: this.row.entries[0].permission, palette: this.palette, strings: this.strings,
          online: this.online, textSizeIndex: this.textSizeIndex,
          onRespond: (requestId: string, optionId: string, note?: string): Promise<void> =>
            this.onResolvePermission(requestId, optionId, note) });
      } else if (this.row.entries[0].kind === 'question' && this.row.entries[0].question !== undefined) {
        QuestionCard({ question: this.row.entries[0].question, palette: this.palette, strings: this.strings,
          online: this.online, textSizeIndex: this.textSizeIndex,
          onSubmit: (requestId: string, answers: QuestionAnswer[]): Promise<void> => this.onSubmitQuestion(requestId, answers) });
      } else if (this.row.entries[0].kind === 'turn_end') {
        Text(this.stopLabel()).fontColor(this.palette.threadFaint).fontSize(scaledFont(12, this.textSizeIndex));
      } else if (this.row.entries[0].kind === 'compaction') {
        Text(sessionStrings(this.strings.language).compacted).fontColor(this.palette.threadMuted)
          .fontSize(scaledFont(12, this.textSizeIndex)).padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12).backgroundColor(this.palette.subtle);
      } else if (this.row.entries[0].questionResults !== undefined) {
        ForEach(this.row.entries[0].questionResults, (result: QuestionResult) => {
          Column({ space: 4 }) {
            Text(result.question).fontColor(this.palette.ink2).fontSize(scaledFont(14, this.textSizeIndex));
            Text(result.answered ? result.answer ?? this.strings.questionSubmitted : sessionStrings(this.strings.language).skip)
              .fontColor(this.palette.threadMuted).fontSize(scaledFont(13, this.textSizeIndex));
          }.width('100%').alignItems(HorizontalAlign.Start).padding(10).borderRadius(10).backgroundColor(this.palette.subtle);
        }, (_result: QuestionResult, index: number): string => String(index));
      } else if (this.row.entries[0].kind === 'notice' || this.row.entries[0].kind === 'unsupported') {
        Text(this.row.entries[0].kind === 'notice' ? this.row.entries[0].text : sessionStrings(this.strings.language).unsupported)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.row.entries[0].severity === 'error' ? this.palette.danger :
            this.row.entries[0].severity === 'warning' ? this.palette.warning : this.palette.ink2)
          .padding(10).width('100%').borderRadius(10)
          .backgroundColor(this.row.entries[0].severity === 'error' ? this.palette.dangerTint : this.palette.subtle)
          .border({ width: this.row.entries[0].kind === 'unsupported' ? 0.5 : 0, style: BorderStyle.Dashed, color: this.palette.lineStrong });
      }
    }.id(this.anchorId).width('100%').alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct StoreThreadEntryView {
  @ObjectLink store: AppStore;
  @Prop sessionId: string = '';
  @Prop hostId: string = '';
  @Prop row: ConversationRow;
  @Prop anchorId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop online: boolean = true;
  @Prop isDark: boolean = false;
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};

  build() {
    Column({ space: 5 }) {
      if (this.row.entries[0].kind === 'bot_dispatch' && this.row.entries[0].botDispatch !== undefined) {
        BotDispatchCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botDispatch,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      } else if (this.row.entries[0].kind === 'bot_handoff' && this.row.entries[0].botHandoff !== undefined) {
        BotHandoffRow({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0].botHandoff,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onOpenBot: (hId: string, bId: string): void => this.onOpenBot(hId, bId),
        });
      } else if (this.row.entries[0].kind === 'bot_change' && this.row.entries[0].botChange !== undefined) {
        BotChangeCard({
          store: this.store,
          fullSessionId: this.sessionId,
          hostId: this.hostId,
          entry: this.row.entries[0].botChange,
          online: this.online,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
        });
      } else if (this.row.entries[0].kind === 'subagent') {
        ThreadSubagentCard({
          store: this.store,
          hostId: this.hostId,
          entry: this.row.entries[0],
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
        });
      }
    }.id(this.anchorId).width('100%').alignItems(HorizontalAlign.Start);
  }
}
