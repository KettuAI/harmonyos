// Live streaming session thread page with inline approvals, structured questions, diffs, and composer.

import type { EffortLevel, PermissionMode, ThreadEntry } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { ComposerBar } from '../components/ComposerBar';
import { ThreadEntryView } from '../components/ThreadEntryView';

@Component
export struct SessionDetailPage {
  @ObjectLink store: AppStore;
  @Prop @Watch('resetScroll') sessionId: string;
  private scroller: Scroller = new Scroller();
  private followReplies: boolean = true;

  resetScroll(): void {
    this.followReplies = true;
  }
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop showBackButton: boolean = true;
  onBack: () => void = () => {};

  build() {
    Column({ space: 0 }) {
      // Session header
      Row({ space: 10 }) {
        if (this.showBackButton) {
          Button('‹ ' + this.strings.back)
            .height(32)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.control)
            .backgroundColor('transparent')
            .padding({ left: 4, right: 8 })
            .onClick(() => {
              this.onBack();
            });
        }

        Column({ space: 2 }) {
          Text(this.store.findSession(this.sessionId)?.title ?? 'Session')
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(
            `${this.store.findSession(this.sessionId)?.hostName ?? ''} · ${
              this.store.findSession(this.sessionId)?.projectName ?? ''
            }${
              this.store.findSession(this.sessionId)?.branch
                ? ' (' + this.store.findSession(this.sessionId)?.branch + ')'
                : ''
            }`
          )
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 10, bottom: 10 })
      .backgroundColor(this.palette.app)
      .border({ width: { bottom: 1 }, color: this.palette.lineSubtle });

      if (this.store.threadError === this.sessionId) {
        Row({ space: 10 }) {
          Text(this.strings.chatFailed).fontColor(this.palette.danger).layoutWeight(1);
          Button(this.strings.retry).onClick(() => { void this.store.retrySession(this.sessionId); });
        }.padding(12);
      }
      // Thread timeline
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          Repeat<ThreadEntry>(this.store.getThread(this.sessionId).entries)
            .each((item: RepeatItem<ThreadEntry>) => {
              ThreadEntryView({
                entry: item.item,
                palette: this.palette,
                strings: this.strings,
                textSizeIndex: this.store.textSizeIndex,
                onResolvePermission: (requestId: string, optionId: string) => {
                  this.store.resolvePermission(this.sessionId, requestId, optionId);
                },
                onSubmitQuestion: (requestId: string, selectedIds: string[]) => {
                  this.store.submitQuestion(this.sessionId, requestId, selectedIds);
                },
              });
            }).key((entry: ThreadEntry) => entry.id);
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 20 })
        .onAreaChange((_old, _next) => {
          if (this.followReplies) { this.scroller.scrollEdge(Edge.Bottom); }
        });
      }
      .align(Alignment.Top)
      .onDidScroll((_x: number, y: number) => {
        if (y < 0) { this.followReplies = false; }
      })
      .onReachEnd(() => { this.followReplies = true; })
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.palette.app);

      // Composer tray
      if (this.store.findSession(this.sessionId) !== undefined) {
        ForEach([this.sessionId], (id: string) => {
          ComposerBar({
            session: this.store.findSession(this.sessionId)!,
            queuedCount: this.store.getThread(this.sessionId).queuedMessages.length,
            palette: this.palette,
            strings: this.strings,
            textSizeIndex: this.store.textSizeIndex,
            online: this.store.canSend(this.sessionId),
            loading: !this.store.readySession && !this.store.threadError,
            demo: this.store.demoMode,
            onSend: (text: string): Promise<boolean> => this.store.sendMessage(id, text),
            onUpdateControls: (effort: EffortLevel, mode: PermissionMode) => {
              this.store.updateSessionControls(this.sessionId, effort, mode);
            },
          });
        }, (id: string) => id);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
