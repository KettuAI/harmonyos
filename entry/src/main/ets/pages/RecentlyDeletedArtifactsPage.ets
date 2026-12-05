// Dedicated Recently Deleted Artifacts page matching Kettu for iOS RecentlyDeletedView.swift:
// 30-day countdown badges, faded kind tiles, Restore button, and opening trash-mode ArtifactViewerPage.

import { artifactDaysLeftInTrash } from '@kettu/kit';
import type { ArtifactSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { artifactCopy } from '../theme/ArtifactStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from '../components/KettuIcon';
import { ArtifactViewerPage } from './ArtifactViewerPage';

@Component
export struct RecentlyDeletedArtifactsPage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State private selected: ArtifactSummary | null = null;
  @State private viewerOpen: boolean = false;
  onBack: () => void = () => {};

  private copy() {
    return artifactCopy(this.language);
  }

  private zh(): boolean {
    return this.language === 'zh-CN';
  }

  private items(): ArtifactSummary[] {
    return this.store.deletedArtifacts.filter((a: ArtifactSummary): boolean =>
      this.store.selectedHostId === null || this.store.selectedHostId === a.hostId);
  }

  private kindColor(kind: string): string {
    if (kind === 'document') return this.isDark ? '#7FA9F2' : '#2F6BD1';
    if (kind === 'slides') return this.isDark ? '#F2A066' : '#C65A14';
    if (kind === 'canvas') return this.isDark ? '#A88BEB' : '#7653C9';
    return this.isDark ? '#6CC0D2' : '#2D6E7E';
  }

  private kindLabel(kind: string): string {
    if (kind === 'document') return this.zh() ? '文档' : 'Document';
    if (kind === 'slides') return this.zh() ? '幻灯片' : 'Slides';
    if (kind === 'canvas') return this.zh() ? '画布' : 'Canvas';
    return this.zh() ? '页面' : 'Page';
  }

  @Builder
  private ViewerSheetBuilder() {
    if (this.selected !== null) {
      ArtifactViewerPage({
        store: this.store,
        art: this.selected,
        inTrash: true,
        palette: this.palette,
        language: this.language,
        isDark: this.isDark,
        onClose: (): void => { this.viewerOpen = false; },
      });
    }
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Row() { KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink }); }
          .width(36).height(36).borderRadius(18).backgroundColor(this.palette.subtle)
          .justifyContent(FlexAlign.Center).onClick((): void => this.onBack());
        Column({ space: 2 }) {
          Text(this.copy().recentlyDeleted)
            .fontSize(scaledFont(17, this.store.textSizeIndex)).fontWeight(600).fontColor(this.palette.ink);
          Text(this.zh() ? `${this.items().length} 个产物` : `${this.items().length} artifacts`)
            .fontSize(12).fontColor(this.palette.ink3);
        }.alignItems(HorizontalAlign.Start).layoutWeight(1);
      }.width('100%').padding({ left: 14, right: 14, top: 14, bottom: 12 });

      Divider().color(this.palette.lineSubtle);

      Scroll() {
        Column({ space: 10 }) {
          ForEach(this.items(), (art: ArtifactSummary) => {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'artifacts', iconSize: 18, tint: '#FFFFFF' });
              }
              .width(40).height(40).borderRadius(11)
              .backgroundColor(this.kindColor(art.kind)).opacity(0.55);

              Column({ space: 2 }) {
                Text(art.title)
                  .fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.ink3)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
                Text(`${this.kindLabel(art.kind)} · v${art.version} · ${artifactDaysLeftInTrash(art.deletedAt)} ${this.zh() ? '天后清除' : 'days left'}`)
                  .fontSize(12)
                  .fontColor(artifactDaysLeftInTrash(art.deletedAt) <= 3 ? this.palette.warning : this.palette.ink3);
              }.alignItems(HorizontalAlign.Start).layoutWeight(1);

              Button(this.copy().restore)
                .height(30).fontSize(12.5).fontColor(this.palette.ink)
                .backgroundColor(this.palette.card).borderRadius(10)
                .onClick((): void => {
                  void this.store.changeArtifact(art, 'undelete').then((): void => {
                    this.store.showToast(this.zh() ? '已恢复产物' : 'Artifact restored');
                  });
                });
            }
            .width('100%').padding(12).borderRadius(14).backgroundColor(this.palette.subtle)
            .alignItems(VerticalAlign.Center)
            .onClick((): void => {
              this.selected = art;
              this.viewerOpen = true;
            });
          }, (a: ArtifactSummary): string => `${a.hostId}/${a.id}:${a.version}`);

          Text(this.copy().trashFooter)
            .fontSize(12.5).fontColor(this.palette.ink3).padding({ top: 8, left: 4, right: 4 }).width('100%');
        }.padding(16);
      }.layoutWeight(1).width('100%');
    }
    .width('100%').height('100%').backgroundColor(this.palette.app)
    .bindSheet($$this.viewerOpen, this.ViewerSheetBuilder, { height: SheetSize.LARGE, showClose: false });
  }
}
