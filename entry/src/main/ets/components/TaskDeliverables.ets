// What a task delivered, ported 1:1 from Kettu for iOS TaskDeliverables.swift. The conversation shows
// it inside the workflow's card (WorkflowRunCard).

import { parseGitHubPrUrl } from '@kettu/kit';
import type { TaskDeliverable } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { workflowCopy } from '../theme/WorkflowStrings';
import { KettuIcon } from './KettuIcon';

@Component
export struct TaskDeliverablesList {
  @Prop deliverables: TaskDeliverable[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  onOpenDocument?: (artifactId: string, version: number, title: string) => void;
  onOpenLink?: (url: string) => void;
  onOpenFile?: (path: string) => void;

  private iconOf(item: TaskDeliverable): string {
    if (item.kind === 'pull_request') return 'pr';
    if (item.kind === 'document') return 'doc';
    if (item.kind === 'file') return 'file';
    return 'external';
  }

  private tintOf(item: TaskDeliverable): string {
    if (item.kind === 'pull_request') return this.palette.ok;
    if (item.kind === 'document') return this.palette.control;
    return this.palette.ink2;
  }

  private titleOf(item: TaskDeliverable): string {
    if (item.kind === 'pull_request') {
      const url = item.url ?? '';
      const parsed = url.length > 0 ? parseGitHubPrUrl(url) : null;
      if (parsed !== null) return `${parsed.repo} #${parsed.number}`;
      return url.length > 0 ? url : (item.title ?? '');
    }
    return item.title ?? item.path ?? item.url ?? '';
  }

  private subtitleOf(item: TaskDeliverable): string {
    const c = workflowCopy(this.lang);
    if (item.kind === 'pull_request') return c.deliverablePullRequest;
    if (item.kind === 'document') return `${c.deliverableDocument} · v${item.version ?? 1}`;
    if (item.kind === 'file') return item.detail ?? item.path ?? '';
    return item.detail ?? item.url ?? '';
  }

  private handleTap(item: TaskDeliverable): void {
    if (item.kind === 'document' && this.onOpenDocument !== undefined && item.artifactId !== undefined) {
      this.onOpenDocument(item.artifactId, item.version ?? 1, item.title ?? '');
    } else if ((item.kind === 'pull_request' || item.kind === 'link') && this.onOpenLink !== undefined && item.url !== undefined) {
      this.onOpenLink(item.url);
    } else if (item.kind === 'file' && this.onOpenFile !== undefined && item.path !== undefined) {
      this.onOpenFile(item.path);
    }
  }

  build() {
    Column({ space: 0 }) {
      ForEach(
        this.deliverables,
        (item: TaskDeliverable, idx: number) => {
          Column() {
            if (idx > 0) {
              Divider().color(this.palette.lineSubtle).margin({ left: 40 });
            }
            Row({ space: 10 }) {
              KettuIcon({ icon: this.iconOf(item), iconSize: 16, tint: this.tintOf(item) });
              Column({ space: 2 }) {
                Text(this.titleOf(item))
                  .fontSize(scaledFont(13.5, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                Text(this.subtitleOf(item))
                  .fontSize(scaledFont(12, this.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);

              KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .alignItems(VerticalAlign.Center)
            .onClick((): void => this.handleTap(item));
          }
          .width('100%');
        },
        (item: TaskDeliverable, idx: number): string => `${idx}:${item.kind}:${this.titleOf(item)}`,
      );
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor(this.palette.card)
    .border({ width: 0.75, color: this.palette.lineSubtle })
    .clip(true);
  }
}
