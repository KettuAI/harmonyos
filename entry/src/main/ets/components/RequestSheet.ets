// Global swipeable RequestSheet modal pager allowing every pending request across all computers
// to be answered in-place without leaving the current screen, ported 1:1 from Kettu for iOS RequestSheet.swift.

import type { ElicitationFormValue, OpenRequest, QuestionAnswer, TaskViewSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { NeedItem, PendingSessionAskState } from '../state/RequestStore';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import { routineCopy } from '../theme/RoutineStrings';
import { stringsFor } from '../theme/Strings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { ElicitationCard } from './ElicitationCards';
import { HostIcon } from './HostIcon';
import { KettuIcon } from './KettuIcon';
import { QuestionCard } from './QuestionCard';
import { NeedSourceMark } from './RequestBar';
import { needItemSummary } from './RequestCopy';
import { RequestDock } from './RequestDock';
import { TurnDots } from './TurnDots';

function formatShortRelativeClock(ts: number, lang: AppLanguage): string {
  if (ts <= 0) return '';
  const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
  if (diffSec < 60) return lang === 'zh-CN' ? '刚刚' : 'now';
  const mins = Math.floor(diffSec / 60);
  if (mins < 60) return lang === 'zh-CN' ? `${mins} 分钟前` : `${mins}m`;
  const hrs = Math.floor(mins / 60);
  if (hrs < 24) return lang === 'zh-CN' ? `${hrs} 小时前` : `${hrs}h`;
  const days = Math.floor(hrs / 24);
  return lang === 'zh-CN' ? `${days} 天前` : `${days}d`;
}

@Component
export struct RequestSheet {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State activeIndex: number = 0;
  onDismiss: () => void = () => {};
  onOpenItem: (item: NeedItem) => void = () => {};

  aboutToAppear(): void {
    this.store.refreshPendingAsks();
  }

  private items(): NeedItem[] {
    return this.store.globalNeedItems();
  }

  private current(): NeedItem | undefined {
    const list = this.items();
    if (list.length === 0) return undefined;
    const idx = Math.max(0, Math.min(this.activeIndex, list.length - 1));
    return list[idx];
  }

  private safeIndex(): number {
    const list = this.items();
    if (list.length === 0) return 0;
    return Math.max(0, Math.min(this.activeIndex, list.length - 1));
  }

  private step(delta: number): void {
    const len = this.items().length;
    if (len <= 1) return;
    this.activeIndex = (this.safeIndex() + delta + len) % len;
  }

  private askStateFor(item: NeedItem): PendingSessionAskState | undefined {
    if (item.sessionId === undefined) return undefined;
    return this.store.pendingAsksBySession[item.sessionId];
  }

  private taskViewFor(item: NeedItem): TaskViewSummary | undefined {
    if (item.task === undefined) return undefined;
    return this.store.taskViewFor(item.hostId, item.task.id);
  }

  private dockRequestsFor(item: NeedItem): OpenRequest[] {
    const state = this.askStateFor(item);
    if (state === undefined) return [];
    return state.requests.filter((r: OpenRequest): boolean => !r.answeredInline);
  }

  private inlineRequestFor(item: NeedItem): OpenRequest | undefined {
    const state = this.askStateFor(item);
    if (state === undefined) return undefined;
    return state.requests.find((r: OpenRequest): boolean => r.answeredInline);
  }

  private handleAnswered(item: NeedItem): void {
    if (item.sessionId !== undefined) {
      this.store.markRequestAnsweredOptimistically(item.sessionId);
    }
    const remaining = this.items();
    if (remaining.length === 0) {
      this.onDismiss();
    } else if (this.activeIndex >= remaining.length) {
      this.activeIndex = remaining.length - 1;
    }
  }

  private jumpLabel(item: NeedItem): string {
    const ps = projectStrings(this.lang);
    if (item.kind === 'bot_work' && item.botName !== undefined && item.botName.length > 0) {
      return ps.openBotName.replace('{name}', item.botName);
    }
    if (item.kind === 'task') {
      return ps.openTask;
    }
    if (item.kind === 'routine_run') {
      return routineCopy(this.lang).openRun;
    }
    return ps.openSession;
  }

  private headerSubtitle(item: NeedItem): string {
    const parts: string[] = [];
    if (item.projectName.length > 0) parts.push(item.projectName);
    if (item.parentTitle !== undefined && item.parentTitle.length > 0) parts.push(item.parentTitle);
    parts.push(item.hostName);
    const clock = formatShortRelativeClock(item.askedAt, this.lang);
    if (clock.length > 0) parts.push(clock);
    return parts.join(' · ');
  }

  @Builder
  private NeedBody(item: NeedItem) {
    if (!item.hostOnline) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'wifi-off', iconSize: 16, tint: this.palette.warning });
          Text(projectStrings(this.lang).requestOfflineHost.replace('{host}', item.hostName))
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.palette.subtle);
      }
      .width('100%');
    } else if (item.kind === 'task' && item.task !== undefined) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'flowchart', iconSize: 16, tint: this.palette.att });
          Text(needItemSummary(item, undefined, this.taskViewFor(item), this.lang))
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .layoutWeight(1);
        }
        .width('100%')
        .padding(14)
        .borderRadius(14)
        .backgroundColor(this.palette.subtle);
      }
      .width('100%');
    } else if (this.dockRequestsFor(item).length > 0 && item.sessionId !== undefined) {
      RequestDock({
        store: this.store,
        sessionId: item.sessionId,
        hostId: item.hostId,
        hostName: item.hostName,
        agentName: item.session?.agentName ?? '',
        folder: item.folder,
        requests: this.dockRequestsFor(item),
        online: item.hostOnline,
        palette: this.palette,
        lang: this.lang,
        textSizeIndex: this.textSizeIndex,
        isDark: this.isDark,
        hideReplyInstead: true,
        onAnswered: (): void => this.handleAnswered(item),
      });
    } else if (this.inlineRequestFor(item) !== undefined && item.sessionId !== undefined) {
      if (this.inlineRequestFor(item)!.kind === 'questions' && this.inlineRequestFor(item)!.entry?.question !== undefined) {
        QuestionCard({
          question: this.inlineRequestFor(item)!.entry!.question!,
          agentId: item.session?.agentId ?? '',
          agentName: item.session?.agentName ?? '',
          palette: this.palette,
          strings: stringsFor(this.lang),
          textSizeIndex: this.textSizeIndex,
          online: item.hostOnline,
          isDark: this.isDark,
          onSubmit: async (requestId: string, answers: QuestionAnswer[]): Promise<void> => {
            await this.store.submitQuestion(item.sessionId!, requestId, answers);
            this.handleAnswered(item);
          },
        });
      } else if (this.inlineRequestFor(item)!.kind === 'mcp_ask' && this.inlineRequestFor(item)!.entry?.permission !== undefined) {
        ElicitationCard({
          request: this.inlineRequestFor(item)!.entry!.permission!,
          palette: this.palette,
          lang: this.lang,
          textSizeIndex: this.textSizeIndex,
          online: item.hostOnline,
          isDark: this.isDark,
          onSubmitForm: async (requestId: string, values: Record<string, ElicitationFormValue>): Promise<void> => {
            await this.store.submitElicitationForm(item.sessionId!, requestId, values);
            this.handleAnswered(item);
          },
          onRespondOption: async (requestId: string, optionId: string): Promise<void> => {
            await this.store.resolvePermission(item.sessionId!, requestId, optionId);
            this.handleAnswered(item);
          },
        });
      } else {
        Column({ space: 8 }) {
          Text(needItemSummary(item, this.askStateFor(item), undefined, this.lang))
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.palette.subtle);
        }
        .width('100%');
      }
    } else if (this.askStateFor(item)?.loading === true) {
      Row({ space: 10 }) {
        TurnDots({
          phase: 'chase',
          color: this.palette.attDot,
          dotGridSize: 14,
          reduceMotion: this.store.reduceMotion,
        });
        Text(projectStrings(this.lang).readingRequest)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink2);
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 24, bottom: 24 });
    } else {
      Column({ space: 8 }) {
        Text(needItemSummary(item, this.askStateFor(item), undefined, this.lang))
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .width('100%')
          .padding(14)
          .borderRadius(14)
          .backgroundColor(this.palette.subtle);
        if (item.sessionId !== undefined && this.askStateFor(item)?.failure !== undefined) {
          Button(projectStrings(this.lang).retry, { type: ButtonType.Normal })
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .height(36)
            .onClick((): void => {
              this.store.refreshPendingAsks([item.sessionId!]);
            });
        }
      }
      .width('100%');
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#55000000')
        .onClick((): void => this.onDismiss());

      if (this.current() === undefined) {
        Column({ space: 10 }) {
          KettuIcon({ icon: 'check', iconSize: 22, tint: this.palette.ok });
          Text(projectStrings(this.lang).allClear)
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
        }
        .width('100%')
        .padding({ top: 28, bottom: 36 })
        .backgroundColor(this.palette.card)
        .borderRadius({ topLeft: 24, topRight: 24 })
        .onAppear((): void => {
          setTimeout((): void => this.onDismiss(), 450);
        });
      } else {
        Column({ space: 0 }) {
          // Handle bar
          Column()
            .width(36)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.palette.faint)
            .margin({ top: 10, bottom: 10 });

          // Top bar: "Needs you", 1/N pager controls, close button
          Row({ space: 8 }) {
            Text(projectStrings(this.lang).needsYouTitle)
              .fontSize(scaledFont(17, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .layoutWeight(1);

            if (this.items().length > 1) {
              Row({ space: 6 }) {
                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'chevron-left', iconSize: 13, tint: this.palette.ink2 });
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => this.step(-1));

                Text(`${this.safeIndex() + 1} / ${this.items().length}`)
                  .fontSize(scaledFont(12.5, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink2);

                Stack({ alignContent: Alignment.Center }) {
                  KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.ink2 });
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => this.step(1));
              }
              .alignItems(VerticalAlign.Center);
            }

            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'close', iconSize: 15, tint: this.palette.ink2 });
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.onDismiss());
          }
          .width('100%')
          .padding({ left: 18, right: 16, bottom: 12 })
          .alignItems(VerticalAlign.Center);

          // NeedHead: source mark, title, project/host/clock subtitle
          Row({ space: 10 }) {
            NeedSourceMark({
              store: this.store,
              item: this.current()!,
              markSize: 34,
              palette: this.palette,
              isDark: this.isDark,
              showAskDot: true,
              ringColor: this.palette.card,
            });
            Column({ space: 2 }) {
              Text(this.current()!.title)
                .fontSize(scaledFont(15, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Row({ space: 5 }) {
                HostIcon({
                  platform: this.current()!.hostPlatform,
                  iconSize: 11,
                  tint: this.palette.ink3,
                });
                Text(this.headerSubtitle(this.current()!))
                  .fontSize(scaledFont(12, this.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
              }
              .width('100%')
              .alignItems(VerticalAlign.Center);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .padding({ left: 18, right: 18, bottom: 14 })
          .alignItems(VerticalAlign.Center);

          // Scrollable interactive body
          Scroll() {
            Column() {
              this.NeedBody(this.current()!);
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 12 });
          }
          .scrollBar(BarState.Off)
          .constraintSize({ maxHeight: 380 })
          .width('100%');

          // Footer jump action: "Open session" / "Open <Bot>" / "Open task"
          Row() {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                Text(this.jumpLabel(this.current()!))
                  .fontSize(scaledFont(14.5, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.ink2 });
              }
              .alignItems(VerticalAlign.Center);
            }
            .width('100%')
            .height(44)
            .borderRadius(14)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => {
              const target = this.current()!;
              this.onDismiss();
              this.onOpenItem(target);
            });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 24 })
          .border({ width: { top: 0.5 }, color: this.palette.line });
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius({ topLeft: 24, topRight: 24 })
        .border({ width: { top: 0.5 }, color: this.palette.line })
        .shadow({ radius: 28, color: '#33000000', offsetY: -6 })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 32 })
            .onActionEnd((event: GestureEvent): void => {
              if (this.items().length <= 1) return;
              if (event.offsetX < -32) this.step(1);
              else if (event.offsetX > 32) this.step(-1);
            }),
        );
      }
    }
    .width('100%')
    .height('100%');
  }
}
