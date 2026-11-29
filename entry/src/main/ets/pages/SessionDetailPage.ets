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
  @Prop sessionId: string;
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

      // Thread timeline
      Scroll() {
        Column({ space: 14 }) {
          ForEach(
            this.store.getThread(this.sessionId).entries,
            (entry: ThreadEntry) => {
              ThreadEntryView({
                entry,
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
            },
            (entry: ThreadEntry) =>
              `${entry.id}-${entry.permission?.resolvedOptionId ?? ''}-${entry.question?.submitted ?? false}`
          );
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 20 });
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.palette.app);

      // Composer tray
      if (this.store.findSession(this.sessionId) !== undefined) {
        ComposerBar({
          session: this.store.findSession(this.sessionId)!,
          queuedCount: this.store.getThread(this.sessionId).queuedMessages.length,
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.store.textSizeIndex,
          onSend: (text: string) => {
            this.store.sendMessage(this.sessionId, text);
          },
          onUpdateControls: (effort: EffortLevel, mode: PermissionMode) => {
            this.store.updateSessionControls(this.sessionId, effort, mode);
          },
        });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
