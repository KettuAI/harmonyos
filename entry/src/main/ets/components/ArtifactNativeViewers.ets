// Dedicated native ArkUI viewers for Document, Slides (8 layouts + pager + thumbnails + presenter notes),
// and Canvas (multi-sheet switcher + dot grid + pan/pinch camera + CanvasNotes overlay + Focus mode).

import { webview } from '@kit.ArkWeb';
import {
  canvasNoteColorHex,
  parseCanvasDocument,
  parseMarkdown,
  parseSlidesDeck,
  resolveCanvasNoteEndpoints,
  SLIDE_DARK_PALETTE,
  SLIDE_LIGHT_PALETTE,
  utf8Decode,
} from '@kettu/kit';
import type {
  ArtifactSummary,
  CanvasDocumentModel,
  CanvasNote,
  CanvasPageFrame,
  CanvasSheet,
  MarkdownBlock,
  MarkdownSpan,
  SlideBulletItem,
  SlideColumnItem,
  SlideItem,
  SlidePalette,
  SlidesDeck,
  SlideStatItem,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ArtifactContent, ArtifactFile } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { artifactCopy } from '../theme/ArtifactStrings';
import { MONO_FONT_FAMILY, SERIF_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { MarkdownText } from './MarkdownText';
import { TurnDots } from './TurnDots';

// MARK: - 1. Native Document Viewer (`DocumentViewer.swift`)

@Component
export struct ArtifactDocumentViewer {
  @ObjectLink store: AppStore;
  @Prop art: ArtifactSummary;
  @Prop version: number = 1;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State private loading: boolean = true;
  @State private errorText: string = '';
  @State private titleHeading: string = '';
  @State private blocks: MarkdownBlock[] = [];
  private scroller: Scroller = new Scroller();
  onScrollDelta?: (delta: number) => void;

  aboutToAppear(): void {
    void this.loadDoc();
  }

  private async loadDoc(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const targetArt: ArtifactSummary = {
        id: this.art.id,
        title: this.art.title,
        hostId: this.art.hostId,
        hostName: this.art.hostName,
        kind: this.art.kind,
        version: this.version,
        project: this.art.project,
        sessionId: this.art.sessionId,
        writing: this.art.writing,
        updatedAt: this.art.updatedAt,
      };
      const bytes = await this.store.readArtifactFile(targetArt, 'document.md');
      const source = utf8Decode(bytes);
      const parsed = parseMarkdown(source);
      if (parsed.length > 0 && parsed[0].kind === 'heading' && parsed[0].level === 1) {
        this.titleHeading = parsed[0].spans.map((s: MarkdownSpan): string => s.text).join('');
        this.blocks = parsed.slice(1);
      } else {
        this.titleHeading = this.art.title;
        this.blocks = parsed;
      }
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.loading = false;
    }
  }

  private byline(): string {
    const zh = this.language === 'zh-CN';
    return `${zh ? '文档' : 'Document'} · v${this.version}${this.art.hostName.length > 0 ? ' · ' + this.art.hostName : ''}`;
  }

  build() {
    if (this.loading) {
      Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 }); }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.palette.desk);
    } else if (this.errorText.length > 0) {
      Column({ space: 10 }) {
        Text(this.errorText).fontSize(14).fontColor(this.palette.danger);
        Button(this.language === 'zh-CN' ? '重试' : 'Retry').height(34).onClick((): void => { void this.loadDoc(); });
      }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.palette.desk);
    } else {
      Scroll(this.scroller) {
        Column() {
          Column({ space: 12 }) {
            if (this.titleHeading.length > 0) {
              Text(this.titleHeading)
                .fontSize(scaledFont(23, this.store.textSizeIndex))
                .fontFamily(SERIF_FONT_FAMILY)
                .fontWeight(600)
                .fontColor(this.palette.ink)
                .width('100%');
              Text(this.byline())
                .fontSize(12)
                .fontColor(this.palette.ink3)
                .width('100%')
                .margin({ bottom: 6 });
            }
            MarkdownText({
              blocks: this.blocks,
              palette: this.palette,
              language: this.language,
              textSizeIndex: this.store.textSizeIndex,
              isDark: this.isDark,
            });
          }
          .width('100%')
          .constraintSize({ maxWidth: 672 })
          .padding({ left: 22, right: 22, top: 26, bottom: 48 })
          .backgroundColor(this.isDark ? '#1D1E22' : '#FFFFFF')
          .borderRadius(8)
          .border({ width: 0.5, color: this.palette.line })
          .shadow({ radius: 10, color: '#1A000000', offsetX: 0, offsetY: 4 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 12, right: 12, top: 12, bottom: 90 });
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk)
      .onDidScroll((_x: number, y: number): void => {
        if (this.onScrollDelta !== undefined) this.onScrollDelta(y);
      });
    }
  }
}

// MARK: - 2. Native Slides Viewer (`SlidesViewer.swift` — 8 layouts + pager + thumbnails + presenter notes)

@Component
export struct ArtifactSlidesViewer {
  @ObjectLink store: AppStore;
  @Prop art: ArtifactSummary;
  @Prop version: number = 1;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @State private loading: boolean = true;
  @State private errorText: string = '';
  @State private deck: SlidesDeck | null = null;
  @State private currentIndex: number = 0;
  @State private showNotes: boolean = false;
  private swiperController: SwiperController = new SwiperController();

  aboutToAppear(): void {
    void this.loadDeck();
  }

  private copy() {
    return artifactCopy(this.language);
  }

  private async loadDeck(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const targetArt: ArtifactSummary = {
        id: this.art.id,
        title: this.art.title,
        hostId: this.art.hostId,
        hostName: this.art.hostName,
        kind: this.art.kind,
        version: this.version,
        project: this.art.project,
        sessionId: this.art.sessionId,
        writing: this.art.writing,
        updatedAt: this.art.updatedAt,
      };
      const bytes = await this.store.readArtifactFile(targetArt, 'slides.json');
      const parsed = parseSlidesDeck(utf8Decode(bytes));
      if (parsed === null || parsed.slides.length === 0) {
        this.errorText = this.language === 'zh-CN' ? '无法读取幻灯片内容' : 'Could not parse slides';
      } else {
        this.deck = parsed;
        if (this.currentIndex >= parsed.slides.length) this.currentIndex = 0;
      }
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : String(err);
    } finally {
      this.loading = false;
    }
  }

  private slidePal(): SlidePalette {
    return this.deck?.theme === 'dark' ? SLIDE_DARK_PALETTE : SLIDE_LIGHT_PALETTE;
  }

  private currentSlide(): SlideItem | undefined {
    return this.deck?.slides[this.currentIndex];
  }

  @Builder
  private SlideCard(slide: SlideItem, pal: SlidePalette, compact: boolean) {
    Column({ space: compact ? 3 : 10 }) {
      if (slide.layout === 'title' || slide.layout === 'section') {
        Column({ space: compact ? 4 : 12 }) {
          Row().width(compact ? 18 : 42).height(compact ? 2 : 4).borderRadius(2).backgroundColor(pal.accent);
          Text(slide.title ?? slide.heading ?? '')
            .fontSize(compact ? 8 : (slide.layout === 'title' ? 24 : 20))
            .fontWeight(FontWeight.Bold)
            .fontColor(pal.text)
            .maxLines(compact ? 2 : 4);
          if (slide.subtitle !== undefined && slide.subtitle.length > 0) {
            Text(slide.subtitle)
              .fontSize(compact ? 6 : 13.5)
              .fontColor(pal.muted)
              .maxLines(compact ? 2 : 4);
          }
        }
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .width('100%');
      } else if (slide.layout === 'quote') {
        Column({ space: compact ? 3 : 10 }) {
          Text(`“${slide.quote ?? ''}”`)
            .fontSize(compact ? 7 : 18)
            .fontStyle(FontStyle.Italic)
            .fontColor(pal.text)
            .textAlign(TextAlign.Center)
            .maxLines(compact ? 3 : 6);
          if (slide.attribution !== undefined && slide.attribution.length > 0) {
            Text(`— ${slide.attribution}`)
              .fontSize(compact ? 5.5 : 12)
              .fontColor(pal.muted);
          }
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .layoutWeight(1)
        .width('100%');
      } else if (slide.layout === 'stats') {
        Column({ space: compact ? 4 : 14 }) {
          if (slide.heading !== undefined) {
            Text(slide.heading).fontSize(compact ? 7 : 17).fontWeight(FontWeight.Bold).fontColor(pal.text).width('100%');
          }
          Row({ space: compact ? 4 : 12 }) {
            ForEach(slide.stats, (st: SlideStatItem, idx: number) => {
              Column({ space: compact ? 1 : 4 }) {
                Text(st.value).fontSize(compact ? 9 : 26).fontWeight(FontWeight.Bold).fontColor(pal.accent);
                if (st.label !== undefined) {
                  Text(st.label).fontSize(compact ? 5 : 11.5).fontColor(pal.muted).textAlign(TextAlign.Center);
                }
              }.layoutWeight(1).alignItems(HorizontalAlign.Center);
            }, (_st: SlideStatItem, idx: number): string => `st-${idx}`);
          }.width('100%').layoutWeight(1).alignItems(VerticalAlign.Center);
        }.layoutWeight(1).width('100%');
      } else if (slide.layout === 'two-column') {
        Column({ space: compact ? 3 : 10 }) {
          if (slide.heading !== undefined) {
            Text(slide.heading).fontSize(compact ? 7 : 17).fontWeight(FontWeight.Bold).fontColor(pal.text).width('100%');
          }
          Row({ space: compact ? 6 : 14 }) {
            ForEach(slide.columns.slice(0, 2), (col: SlideColumnItem, ci: number) => {
              Column({ space: compact ? 2 : 5 }) {
                if (col.heading !== undefined) {
                  Text(col.heading).fontSize(compact ? 6 : 13.5).fontWeight(600).fontColor(pal.text);
                }
                if (col.text !== undefined) {
                  Text(col.text).fontSize(compact ? 5.5 : 12).fontColor(pal.muted).maxLines(compact ? 3 : 8);
                }
                ForEach(col.bullets.slice(0, compact ? 3 : 8), (b: SlideBulletItem, bi: number) => {
                  Text(`• ${b.text}`).fontSize(compact ? 5 : 11.5).fontColor(pal.text).maxLines(compact ? 1 : 3);
                }, (_b: SlideBulletItem, bi: number): string => `cb-${ci}-${bi}`);
              }.layoutWeight(1).alignItems(HorizontalAlign.Start);
            }, (_c: SlideColumnItem, ci: number): string => `col-${ci}`);
          }.width('100%').layoutWeight(1).alignItems(VerticalAlign.Top);
        }.layoutWeight(1).width('100%');
      } else if (slide.layout === 'table') {
        Column({ space: compact ? 3 : 8 }) {
          if (slide.heading !== undefined) {
            Text(slide.heading).fontSize(compact ? 7 : 17).fontWeight(FontWeight.Bold).fontColor(pal.text).width('100%');
          }
          Column({ space: 0 }) {
            if (slide.headers.length > 0) {
              Row() {
                ForEach(slide.headers, (h: string, hi: number) => {
                  Text(h).fontSize(compact ? 5 : 11).fontWeight(600).fontColor(pal.text)
                    .layoutWeight(1).padding(compact ? 2 : 5).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
                }, (_h: string, hi: number): string => `th-${hi}`);
              }.width('100%').backgroundColor(pal.surface).border({ width: { bottom: 0.6 }, color: pal.line });
            }
            ForEach(slide.rows.slice(0, compact ? 4 : 10), (r: string[], ri: number) => {
              Row() {
                ForEach(r, (cell: string, ci: number) => {
                  Text(cell).fontSize(compact ? 4.5 : 10.5).fontColor(pal.text)
                    .layoutWeight(1).padding(compact ? 2 : 5).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
                }, (_c: string, ci: number): string => `td-${ri}-${ci}`);
              }.width('100%').border({ width: { bottom: 0.5 }, color: pal.line });
            }, (_r: string[], ri: number): string => `tr-${ri}`);
          }.width('100%').border({ width: 0.6, color: pal.line }).borderRadius(4);
        }.layoutWeight(1).width('100%');
      } else if (slide.layout === 'image') {
        Column({ space: compact ? 3 : 8 }) {
          if (slide.heading !== undefined) {
            Text(slide.heading).fontSize(compact ? 7 : 17).fontWeight(FontWeight.Bold).fontColor(pal.text).width('100%');
          }
          Column() {
            KettuIcon({ icon: 'artifacts', iconSize: compact ? 14 : 28, tint: pal.muted });
            Text(slide.alt ?? slide.image ?? 'Image').fontSize(compact ? 5 : 12).fontColor(pal.muted).margin({ top: 4 });
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).backgroundColor(pal.surface).borderRadius(6);
          if (slide.caption !== undefined && !compact) {
            Text(slide.caption).fontSize(11).fontColor(pal.muted).width('100%').textAlign(TextAlign.Center);
          }
        }.layoutWeight(1).width('100%');
      } else {
        // Default: bullets layout
        Column({ space: compact ? 3 : 10 }) {
          if (slide.heading !== undefined || slide.title !== undefined) {
            Text(slide.heading ?? slide.title ?? '')
              .fontSize(compact ? 7 : 18).fontWeight(FontWeight.Bold).fontColor(pal.text).width('100%')
              .maxLines(compact ? 1 : 2);
          }
          Column({ space: compact ? 2 : 6 }) {
            ForEach(slide.bullets.slice(0, compact ? 4 : 10), (b: SlideBulletItem, bi: number) => {
              Column({ space: 2 }) {
                Row({ space: compact ? 3 : 6 }) {
                  Text('•').fontSize(compact ? 6 : 13).fontColor(pal.accent);
                  Text(b.text).fontSize(compact ? 5.5 : 13).fontColor(pal.text).layoutWeight(1).maxLines(compact ? 1 : 3);
                }.width('100%').alignItems(VerticalAlign.Top);
                if (!compact) {
                  ForEach(b.subBullets, (sb: string, sbi: number) => {
                    Row({ space: 6 }) {
                      Text('◦').fontSize(11.5).fontColor(pal.accent);
                      Text(sb).fontSize(11.5).fontColor(pal.muted).layoutWeight(1);
                    }.width('100%').padding({ left: 16 });
                  }, (_sb: string, sbi: number): string => `sb-${bi}-${sbi}`);
                }
              }.width('100%');
            }, (_b: SlideBulletItem, bi: number): string => `b-${bi}`);
          }.width('100%').layoutWeight(1).alignItems(HorizontalAlign.Start);
        }.layoutWeight(1).width('100%');
      }
    }
    .width('100%')
    .aspectRatio(this.deck?.aspect === '4:3' ? 4 / 3 : 16 / 9)
    .padding(compact ? 6 : 20)
    .backgroundColor(pal.bg)
    .borderRadius(compact ? 6 : 10)
    .border({ width: 0.6, color: pal.line })
    .shadow(compact ? { radius: 0, color: '#00000000' } : { radius: 12, color: '#1F000000', offsetX: 0, offsetY: 4 });
  }

  build() {
    if (this.loading) {
      Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 }); }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.palette.desk);
    } else if (this.errorText.length > 0 || this.deck === null) {
      Column({ space: 10 }) {
        Text(this.errorText || (this.language === 'zh-CN' ? '暂无幻灯片' : 'No slides'))
          .fontSize(14).fontColor(this.palette.ink3);
      }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.palette.desk);
    } else {
      Column({ space: 12 }) {
        Swiper(this.swiperController) {
          ForEach(this.deck.slides, (slide: SlideItem, idx: number) => {
            Column() {
              this.SlideCard(slide, this.slidePal(), false);
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 14, bottom: 6 })
            .justifyContent(FlexAlign.Center);
          }, (_s: SlideItem, idx: number): string => `slide-${idx}`);
        }
        .index(this.currentIndex)
        .indicator(false)
        .loop(false)
        .layoutWeight(1)
        .width('100%')
        .onChange((idx: number): void => { this.currentIndex = idx; });

        // Slide counter + Presenter notes toggle
        Row({ space: 10 }) {
          Text(`${this.currentIndex + 1} / ${this.deck.slides.length}`)
            .fontSize(12.5).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink2);
          if ((this.currentSlide()?.notes ?? '').length > 0) {
            Button(this.copy().presenterNotes)
              .height(28).fontSize(12).fontColor(this.showNotes ? this.palette.onFill : this.palette.control)
              .backgroundColor(this.showNotes ? this.palette.control : this.palette.controlTint)
              .borderRadius(10)
              .onClick((): void => { this.showNotes = !this.showNotes; });
          }
        }.alignItems(VerticalAlign.Center);

        if (this.showNotes && (this.currentSlide()?.notes ?? '').length > 0) {
          Scroll() {
            Text(this.currentSlide()?.notes ?? '')
              .fontSize(13.5).fontColor(this.palette.ink2).width('100%').padding(12);
          }
          .constraintSize({ maxHeight: 110 })
          .width('100%')
          .margin({ left: 14, right: 14 })
          .backgroundColor(this.palette.card)
          .borderRadius(12)
          .border({ width: 0.5, color: this.palette.line });
        }

        // Horizontal thumbnail strip
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.deck.slides, (slide: SlideItem, idx: number) => {
              Stack({ alignContent: Alignment.BottomStart }) {
                Column() {
                  this.SlideCard(slide, this.slidePal(), true);
                }
                .width(92)
                .border({ width: idx === this.currentIndex ? 2 : 0.5, color: idx === this.currentIndex ? this.palette.ink : this.palette.line })
                .borderRadius(7);
                Text(`${idx + 1}`)
                  .fontSize(10).fontWeight(600).fontColor('#FFFFFF')
                  .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                  .borderRadius(4).backgroundColor('#99000000').margin(4);
              }
              .onClick((): void => {
                this.currentIndex = idx;
                this.swiperController.changeIndex(idx, true);
              });
            }, (_s: SlideItem, idx: number): string => `thumb-${idx}`);
          }
          .padding({ left: 14, right: 14, bottom: 16 });
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%');
      }
      .width('100%').height('100%').backgroundColor(this.palette.desk);
    }
  }
}

// MARK: - 3. Native Interactive Canvas Viewer (`CanvasView.swift` + `CanvasNotes.swift`)

@Component
export struct ArtifactCanvasViewer {
  @ObjectLink store: AppStore;
  @Prop art: ArtifactSummary;
  @Prop version: number = 1;
  @Prop content: ArtifactContent;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State private loading: boolean = true;
  @State private doc: CanvasDocumentModel | null = null;
  @State private activeSheetId: string = '';
  @State private selectedPageIndex: number = 0;
  @State private focusedMode: boolean = false;
  @State private zoomScale: number = 0.28;
  @State private panX: number = 16;
  @State private panY: number = 24;
  @State private focusedHtml: string = '';
  private pinchStartZoom: number = 0.28;
  private panStartX: number = 0;
  private panStartY: number = 0;
  private focusWebCtrl: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    void this.loadCanvas();
  }

  private copy() {
    return artifactCopy(this.language);
  }

  private async loadCanvas(): Promise<void> {
    this.loading = true;
    try {
      const targetArt: ArtifactSummary = {
        id: this.art.id,
        title: this.art.title,
        hostId: this.art.hostId,
        hostName: this.art.hostName,
        kind: this.art.kind,
        version: this.version,
        project: this.art.project,
        sessionId: this.art.sessionId,
        writing: this.art.writing,
        updatedAt: this.art.updatedAt,
      };
      const filePaths = this.content.files.map((f: ArtifactFile): string => f.path);
      if (filePaths.includes('canvas.json')) {
        const bytes = await this.store.readArtifactFile(targetArt, 'canvas.json');
        this.doc = parseCanvasDocument(utf8Decode(bytes), filePaths);
      } else {
        // Legacy single-HTML multi-page fallback
        this.doc = {
          sheets: [{ id: 'canvas-1', name: 'Page 1' }],
          pages: [{
            id: 'page-1',
            canvasId: 'canvas-1',
            name: this.art.title,
            file: 'index.html',
            x: 0,
            y: 0,
            width: 1280,
            height: 800,
            blank: false,
          }],
          notes: [],
        };
      }
      this.activeSheetId = this.doc?.sheets[0]?.id ?? 'canvas-1';
    } catch {
      this.doc = null;
    } finally {
      this.loading = false;
    }
  }

  private sheetPages(): CanvasPageFrame[] {
    if (this.doc === null) return [];
    return this.doc.pages.filter((p: CanvasPageFrame): boolean => p.canvasId === this.activeSheetId);
  }

  private sheetNotes(): CanvasNote[] {
    if (this.doc === null) return [];
    return this.doc.notes.filter((n: CanvasNote): boolean => n.canvasId === this.activeSheetId);
  }

  private async openFocusedFrame(idx: number): Promise<void> {
    const pages = this.sheetPages();
    if (idx < 0 || idx >= pages.length) return;
    this.selectedPageIndex = idx;
    const frame = pages[idx];
    this.focusedMode = true;
    this.focusedHtml = '';
    if (frame.blank) return;
    try {
      const targetArt: ArtifactSummary = {
        id: this.art.id,
        title: this.art.title,
        hostId: this.art.hostId,
        hostName: this.art.hostName,
        kind: this.art.kind,
        version: this.version,
        project: this.art.project,
        sessionId: this.art.sessionId,
        writing: this.art.writing,
        updatedAt: this.art.updatedAt,
      };
      if (frame.file === 'index.html') {
        this.focusedHtml = this.content.html;
      } else {
        const bytes = await this.store.readArtifactFile(targetArt, frame.file);
        this.focusedHtml = utf8Decode(bytes);
      }
    } catch {
      this.focusedHtml = '';
    }
  }

  build() {
    if (this.loading) {
      Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 }); }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.palette.desk);
    } else if (this.doc === null || this.sheetPages().length === 0) {
      Column({ space: 8 }) {
        Text(this.copy().emptyCanvas).fontSize(15).fontWeight(600).fontColor(this.palette.ink);
        Text(this.copy().emptyCanvasHint).fontSize(13).fontColor(this.palette.ink3);
      }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.palette.desk);
    } else {
      Stack({ alignContent: Alignment.BottomCenter }) {
        if (this.focusedMode) {
          Column() {
            if (this.sheetPages()[this.selectedPageIndex]?.blank) {
              Column() {
                Text(this.copy().emptyCanvas).fontSize(14).fontColor(this.palette.ink3);
              }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
            } else if (this.focusedHtml.length > 0) {
              Web({ src: 'about:blank', controller: this.focusWebCtrl, incognitoMode: true })
                .width('100%').layoutWeight(1)
                .javaScriptAccess(true).zoomAccess(true).blockNetwork(true)
                .onControllerAttached((): void => {
                  try { this.focusWebCtrl.loadData(this.focusedHtml, 'text/html', 'UTF-8'); } catch { /* ignore */ }
                });
            } else {
              Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 18 }); }
                .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
            }
          }.width('100%').height('100%').backgroundColor(this.palette.app);
        } else {
          // Multi-frame interactive pan & pinch canvas stage
          Stack({ alignContent: Alignment.TopStart }) {
            // Render frames
            ForEach(this.sheetPages(), (frame: CanvasPageFrame, idx: number) => {
              Column({ space: 3 }) {
                Text(`${idx + 1}  ${frame.name}`)
                  .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.ink2)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
                Stack({ alignContent: Alignment.Center }) {
                  Column({ space: 4 }) {
                    Text(frame.name).fontSize(12).fontWeight(600).fontColor(this.palette.ink).maxLines(1);
                    Text(`${frame.width} × ${frame.height}`).fontSize(10).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3);
                    if (frame.blank) {
                      Text(this.language === 'zh-CN' ? '待绘制' : 'Empty frame').fontSize(10).fontColor(this.palette.faint);
                    }
                  }.padding(8);
                }
                .width(Math.max(96, Math.round(frame.width * this.zoomScale)))
                .height(Math.max(64, Math.round(frame.height * this.zoomScale)))
                .backgroundColor(frame.blank ? this.palette.subtle : this.palette.card)
                .borderRadius(8)
                .border({
                  width: idx === this.selectedPageIndex ? 2 : 0.8,
                  style: frame.blank ? BorderStyle.Dashed : BorderStyle.Solid,
                  color: idx === this.selectedPageIndex ? this.palette.control : this.palette.lineStrong,
                })
                .shadow({ radius: 6, color: '#18000000', offsetX: 0, offsetY: 2 });
              }
              .position({
                x: Math.round(this.panX + frame.x * this.zoomScale),
                y: Math.round(this.panY + frame.y * this.zoomScale),
              })
              .onClick((): void => {
                if (this.selectedPageIndex === idx) {
                  void this.openFocusedFrame(idx);
                } else {
                  this.selectedPageIndex = idx;
                }
              });
            }, (f: CanvasPageFrame, idx: number): string => `${f.id}:${idx}:${Math.round(this.zoomScale * 100)}`);

            // Render CanvasNotes (sticky & text notes over canvas)
            ForEach(this.sheetNotes(), (note: CanvasNote) => {
              if (note.kind === 'sticky') {
                Column({ space: 4 }) {
                  Text(note.text ?? '')
                    .fontSize(11)
                    .fontColor(this.isDark ? '#FDEEB5' : '#4D3B00')
                    .maxLines(5);
                  if (note.by !== undefined) {
                    Text(note.by).fontSize(9.5).fontColor(this.isDark ? '#D4B86A' : '#8A6B12');
                  }
                }
                .width(Math.max(88, Math.round((note.width ?? 220) * this.zoomScale)))
                .padding(8)
                .borderRadius(8)
                .backgroundColor(this.isDark ? '#5A4812' : '#FFF0B3')
                .opacity(note.done === true ? 0.55 : 1)
                .position({
                  x: Math.round(this.panX + note.x * this.zoomScale),
                  y: Math.round(this.panY + note.y * this.zoomScale),
                });
              } else if (note.kind === 'text' && (note.text ?? '').length > 0) {
                Text(note.text ?? '')
                  .fontSize(Math.max(10, Math.round((note.size ?? 20) * this.zoomScale)))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(canvasNoteColorHex(note.color, this.isDark))
                  .position({
                    x: Math.round(this.panX + note.x * this.zoomScale),
                    y: Math.round(this.panY + note.y * this.zoomScale),
                  });
              }
            }, (n: CanvasNote): string => `${n.id}:${Math.round(this.zoomScale * 100)}`);
          }
          .width('100%').height('100%').clip(true).backgroundColor(this.palette.desk)
          .gesture(
            GestureGroup(
              GestureMode.Parallel,
              PanGesture({ fingers: 1 })
                .onActionStart((): void => {
                  this.panStartX = this.panX;
                  this.panStartY = this.panY;
                })
                .onActionUpdate((ev: GestureEvent): void => {
                  this.panX = this.panStartX + ev.offsetX;
                  this.panY = this.panStartY + ev.offsetY;
                }),
              PinchGesture({ fingers: 2 })
                .onActionStart((): void => { this.pinchStartZoom = this.zoomScale; })
                .onActionUpdate((ev: GestureEvent): void => {
                  this.zoomScale = Math.max(0.08, Math.min(1.5, this.pinchStartZoom * ev.scale));
                }),
            ),
          );
        }

        // Top multi-sheet switcher (if >1 sheet)
        if ((this.doc.sheets.length) > 1) {
          Row({ space: 6 }) {
            ForEach(this.doc.sheets, (sh: CanvasSheet) => {
              Text(sh.name)
                .fontSize(12)
                .fontWeight(this.activeSheetId === sh.id ? 600 : FontWeight.Normal)
                .fontColor(this.activeSheetId === sh.id ? this.palette.onFill : this.palette.ink2)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius(999)
                .backgroundColor(this.activeSheetId === sh.id ? this.palette.inkFill : this.palette.card)
                .onClick((): void => {
                  this.activeSheetId = sh.id;
                  this.selectedPageIndex = 0;
                  this.focusedMode = false;
                });
            }, (sh: CanvasSheet): string => sh.id);
          }
          .padding(6)
          .borderRadius(999)
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
            colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
            policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
            inactiveColor: this.palette.card,
          })
          .border({ width: 0.5, color: this.palette.line })
          .position({ x: 14, y: 12 });
        }

        // Bottom floating liquid-glass canvasBar
        Row({ space: 8 }) {
          Text(`${Math.round(this.zoomScale * 100)}%`)
            .fontSize(12).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink)
            .padding({ left: 8, right: 6 })
            .onClick((): void => {
              this.zoomScale = 0.28;
              this.panX = 16;
              this.panY = 24;
            });

          Text('‹').fontSize(16).fontColor(this.palette.ink).padding(6)
            .onClick((): void => {
              if (this.selectedPageIndex > 0) {
                const next = this.selectedPageIndex - 1;
                if (this.focusedMode) void this.openFocusedFrame(next);
                else this.selectedPageIndex = next;
              }
            });
          Text(`${this.selectedPageIndex + 1} / ${this.sheetPages().length}`)
            .fontSize(12).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink2);
          Text('›').fontSize(16).fontColor(this.palette.ink).padding(6)
            .onClick((): void => {
              if (this.selectedPageIndex < this.sheetPages().length - 1) {
                const next = this.selectedPageIndex + 1;
                if (this.focusedMode) void this.openFocusedFrame(next);
                else this.selectedPageIndex = next;
              }
            });

          Text(this.focusedMode ? this.copy().canvasMode : this.copy().focusMode)
            .fontSize(12.5).fontWeight(600)
            .fontColor(this.focusedMode ? this.palette.onFill : this.palette.ink)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(999)
            .backgroundColor(this.focusedMode ? this.palette.control : this.palette.card)
            .onClick((): void => {
              if (this.focusedMode) this.focusedMode = false;
              else void this.openFocusedFrame(this.selectedPageIndex);
            });
        }
        .padding({ left: 6, right: 6, top: 4, bottom: 4 })
        .margin({ bottom: 20 })
        .borderRadius(999)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
          colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
          inactiveColor: this.palette.card,
        })
        .border({ width: 0.5, color: this.palette.line })
        .shadow({ radius: 10, color: '#22000000', offsetX: 0, offsetY: 4 });
      }
      .width('100%').height('100%');
    }
  }
}
