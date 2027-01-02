// The pictures on the web that a reply shows: one that came, or the frame of one that did not, with the
// reason and what can be done. `WebPictures` decides what loads by itself.

import { pasteboard } from '@kit.BasicServicesKit';
import { LengthMetrics } from '@kit.ArkUI';
import { addressParts, addressRisk, WEB_PICTURES_PER_REPLY } from '@kettu/kit';
import type { AddressParts, AddressRisk, WebPicture } from '@kettu/kit';
import { WebPictures, webPictureSite } from '../state/WebPictures';
import type { WebPictureState } from '../state/WebPictures';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont, themeCodeFontFamily } from '../theme/Typography';
import { webPictureFailure, WebPictureStrings, webPictureStrings } from '../theme/WebPictureStrings';
import { KettuIcon } from './KettuIcon';
import { askLinkConfirmation } from './LinkConfirmationSheet';
import { showAppToast } from './ToastOverlay';
import { TurnDots } from './TurnDots';

const FRAME_WIDTH_VP = 440;
const FRAME_HEIGHT_VP = 132;
const PICTURE_WIDTH_VP = 600;
const PICTURE_HEIGHT_VP = 360;
/** A quick one does not flash its frame's words. */
const QUIET_MS = 300;
/** How long a picture that left the screen stays drawn. */
const LEAVE_MS = 10_000;

/** A component, since a builder does not follow what its button may do. */
@Component
struct WebPictureButton {
  @Prop label: string = '';
  @Prop usable: boolean = true;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  onPress: () => void = () => {};

  build() {
    Button(this.label, { type: ButtonType.Normal })
      .height(36)
      .padding({ left: 14, right: 14 })
      .fontSize(scaledFont(14, this.textSizeIndex))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.palette.ink)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.lineStrong, radius: 10 })
      .enabled(this.usable)
      .opacity(this.usable ? 1 : 0.45)
      .onClick((): void => this.onPress());
  }
}

@Component
struct WebPictureView {
  @Prop picture: WebPicture;
  @Prop entryId: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  /** The width there is, until it is measured. */
  @Prop roomVp: number = 320;
  pictures?: WebPictures;
  onOpen: (picture: WebPicture, copy: string) => void = () => {};
  /** It grew, and where its top was. */
  onResized: (topBefore: number, grew: number) => void = () => {};

  @State private now: WebPictureState = { kind: 'idle' };
  @State private online: boolean = true;
  @State private held: boolean = false;
  @State private asksNothing: boolean = false;
  @State private others: number = 0;
  @State private speaks: boolean = false;
  @State private copy: string = '';
  @State private measuredVp: number = 0;
  @State private drawnWidth: number = 0;
  @State private drawnHeight: number = 0;
  @State private addressOpen: boolean = false;
  @State private addressCopied: boolean = false;
  private risk: AddressRisk | null = null;
  private seen: WebPictureState | undefined = undefined;
  private onScreen: boolean = false;
  private coming: boolean | undefined = undefined;
  private quietTimer: number = -1;
  private leaveTimer: number = -1;
  private alive: boolean = true;
  private follow: () => void = (): void => this.refresh();

  aboutToAppear(): void {
    this.risk = addressRisk(this.picture.address);
    this.pictures?.subscribe(this.follow);
    this.refresh();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.pictures?.unsubscribe(this.follow);
    clearTimeout(this.quietTimer);
    clearTimeout(this.leaveTimer);
  }

  private refresh(): void {
    const pictures = this.pictures;
    if (pictures === undefined) {
      this.now = { kind: 'unavailable' };
      return;
    }
    const address = this.picture.address;
    const state = pictures.stateOf(address);
    if (state !== this.seen) {
      this.seen = state;
      this.now = state ?? { kind: 'idle' };
      this.drawnWidth = state?.width ?? 0;
      this.drawnHeight = state?.height ?? 0;
    }
    this.online = pictures.online;
    this.asksNothing = pictures.showsRisky;
    const idle = state?.kind === 'idle';
    this.held = idle && !pictures.loadsItself(address, state?.wait);
    this.others = this.held && state?.wait === 'many' ? pictures.waitingIn(this.entryId).length : 0;
    const coming = state === undefined || state.kind === 'loading' || (idle && !this.held);
    if (coming !== this.coming) {
      this.coming = coming;
      clearTimeout(this.quietTimer);
      this.speaks = !coming;
      if (coming) this.quietTimer = setTimeout((): void => { this.speaks = true; }, QUIET_MS);
    }
    if (state?.kind !== 'saved') this.copy = '';
    else if (this.onScreen && this.copy.length === 0) void this.readCopy();
  }

  private async readCopy(): Promise<void> {
    const copy = await this.pictures?.copyOf(this.picture.address) ?? '';
    if (this.alive && copy.length > 0 && this.seen?.kind === 'saved') this.copy = copy;
  }

  private cameOnScreen(visible: boolean): void {
    if (visible === this.onScreen) return;
    this.onScreen = visible;
    clearTimeout(this.leaveTimer);
    if (visible) {
      this.pictures?.see(this.follow, { address: this.picture.address, entryId: this.entryId });
      if (this.now.kind === 'saved' && this.copy.length === 0) void this.readCopy();
    } else {
      this.pictures?.see(this.follow);
      // A long thread holds all its rows, so what is far off is not kept drawn.
      this.leaveTimer = setTimeout((): void => { this.copy = ''; }, LEAVE_MS);
    }
  }

  private words(): WebPictureStrings {
    return webPictureStrings(this.language);
  }

  private fontOf(base: number): number {
    return scaledFont(base, this.textSizeIndex);
  }

  private room(): number {
    return this.measuredVp > 0 ? this.measuredVp : this.roomVp;
  }

  // MARK: What the frame says

  private waitsForMany(): boolean {
    return this.held && this.now.wait === 'many' && (this.risk === null || this.asksNothing);
  }

  private shownRisk(): AddressRisk | null {
    return this.held && !this.asksNothing ? this.risk : null;
  }

  private warns(): boolean {
    return this.now.kind === 'failed' || this.shownRisk()?.kind === 'secret';
  }

  private spins(): boolean {
    return !this.held && this.now.kind !== 'failed' && this.online;
  }

  private frameTitle(): string {
    const s = this.words();
    if (this.now.kind === 'failed') return s.failed;
    if (this.held) return s.notShown;
    return this.online ? s.loading : s.offline;
  }

  private frameDetail(): string {
    const s = this.words();
    if (this.now.kind === 'failed') {
      return webPictureFailure(this.language, this.now.reason ?? 'unreachable', this.now.status);
    }
    const risk = this.shownRisk();
    const site = webPictureSite(this.picture);
    if (risk?.kind === 'secret') return s.carriesKey.replace('{site}', site);
    if (risk?.kind === 'long') return s.carriesText.replace('{count}', String(risk.length)).replace('{site}', site);
    return this.waitsForMany() ? s.tooMany.replace('{count}', String(WEB_PICTURES_PER_REPLY)) : '';
  }

  private frameCaption(): string {
    const address = this.picture.address.replace(/^https?:\/\//i, '');
    return this.picture.alt.length > 0 ? `${this.picture.alt} · ${address}` : address;
  }

  private showWords(): string {
    return this.others > 1 ? this.words().showOthers.replace('{count}', String(this.others)) : this.words().show;
  }

  private showHeld(): void {
    const rest = this.now.wait === 'many' ? this.pictures?.waitingIn(this.entryId) ?? [] : [];
    this.pictures?.load(this.picture.address);
    for (const address of rest) this.pictures?.load(address);
  }

  private copyText(text: string): void {
    try {
      void pasteboard.getSystemPasteboard()
        .setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text))
        .catch((): void => {});
    } catch {
      // Clipboard unavailable.
    }
  }

  // MARK: A picture that came

  private pictureWidth(): number {
    const width = this.drawnWidth > 0 && this.drawnHeight > 0 ? this.drawnWidth : 220;
    return Math.max(1, width * this.pictureScale());
  }

  private pictureHeight(): number {
    const height = this.drawnWidth > 0 && this.drawnHeight > 0 ? this.drawnHeight : 160;
    return Math.max(1, height * this.pictureScale());
  }

  private pictureScale(): number {
    const sized = this.drawnWidth > 0 && this.drawnHeight > 0;
    const most = Math.min(this.room(), PICTURE_WIDTH_VP);
    return Math.min(1, most / (sized ? this.drawnWidth : 220), PICTURE_HEIGHT_VP / (sized ? this.drawnHeight : 160));
  }

  /** What follows the name: the size gives way where not all of it fits. */
  private captionEnd(): string {
    const site = webPictureSite(this.picture);
    const before = this.picture.alt.length > 0 ? ' · ' : '';
    if (this.drawnWidth <= 0 || this.drawnHeight <= 0) return before + site;
    const all = `${before}${Math.round(this.drawnWidth)} × ${Math.round(this.drawnHeight)} · ${site}`;
    const ui = this.getUIContext();
    const size = ui.getMeasureUtils().measureTextSize({
      textContent: this.picture.alt + all, fontSize: this.fontOf(12.5), maxLines: 1,
    });
    return ui.px2vp(Number(size.width)) <= this.room() ? all : before + site;
  }

  @Builder
  private PictureMenu() {
    Menu() {
      MenuItem({ content: this.words().openLink })
        .onClick((): void => { askLinkConfirmation(this.picture.address); });
      MenuItem({ content: this.words().copyPictureAddress })
        .onClick((): void => {
          this.copyText(this.picture.address);
          showAppToast(this.words().copied, '', undefined, 'copy');
        });
    }
  }

  @Builder
  private FrameActions() {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.Center,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) },
    }) {
      if (this.now.kind === 'failed') {
        WebPictureButton({
          label: this.words().retry,
          usable: this.online,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => this.pictures?.load(this.picture.address),
        });
        WebPictureButton({
          label: this.words().openLink,
          usable: true,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => { askLinkConfirmation(this.picture.address); },
        });
      } else if (this.held) {
        WebPictureButton({
          label: this.showWords(),
          usable: this.online,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => this.showHeld(),
        });
        if (this.shownRisk() !== null || this.waitsForMany()) {
          WebPictureButton({
            label: this.words().showAlways,
            usable: this.online,
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            onPress: (): void => this.pictures?.showAll(),
          });
        }
      } else if (this.now.kind === 'loading' && this.online) {
        WebPictureButton({
          label: this.words().cancel,
          usable: true,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onPress: (): void => this.pictures?.cancel(this.picture.address),
        });
      }
    }
    .margin({ top: 12 });
  }

  @Builder
  private Frame() {
    Column({ space: 6 }) {
      Column() {
        Row({ space: 7 }) {
          if (this.warns()) KettuIcon({ icon: 'alert', iconSize: 16, tint: this.palette.warning });
          if (this.spins()) TurnDots({ phase: 'read', color: this.palette.fox, dotGridSize: 13 });
          Text(this.frameTitle())
            .fontSize(this.fontOf(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .textAlign(TextAlign.Center)
            .flexShrink(1);
        }
        .alignItems(VerticalAlign.Center);
        if (this.frameDetail().length > 0) {
          Text(this.frameDetail())
            .fontSize(this.fontOf(13))
            .lineHeight(this.fontOf(18.5))
            .fontColor(this.palette.ink2)
            .textAlign(TextAlign.Center)
            .margin({ top: 3 });
        }
        this.FrameActions();
      }
      .width('100%')
      .constraintSize({ minHeight: FRAME_HEIGHT_VP })
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, top: 18, bottom: 18 })
      .opacity(this.speaks ? 1 : 0)
      .hitTestBehavior(this.speaks ? HitTestMode.Default : HitTestMode.None)
      .animation({ duration: this.speaks ? 200 : 0 })
      .backgroundColor(Color.Transparent);
    }
    .width('100%')
    .backgroundColor(this.palette.subtle)
    .borderRadius(12)
    .border({ width: 0.5, color: this.palette.line })
    .bindContextMenu(this.PictureMenu, ResponseType.LongPress);
  }

  @Builder
  private FrameCaption() {
    Row({ space: 10 }) {
      Text(this.frameCaption())
        .fontSize(this.fontOf(12.5))
        .fontColor(this.palette.threadFaint)
        .maxLines(1)
        .wordBreak(WordBreak.BREAK_ALL)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);
      if (this.shownRisk() !== null) {
        Text(this.words().viewAddress)
          .fontSize(this.fontOf(12.5))
          .fontColor(this.palette.ink2)
          .decoration({ type: TextDecorationType.Underline, color: this.palette.lineStrong })
          .maxLines(1)
          .flexShrink(0)
          .responseRegion({ x: -8, y: -12, width: '140%', height: 42 })
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick((): void => {
            this.addressCopied = false;
            this.addressOpen = true;
          });
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }

  private markedAddress(): AddressParts {
    const risk = this.risk;
    if (risk !== null) return addressParts(this.picture.address, risk);
    return { before: this.picture.address, part: '', after: '' };
  }

  /** The whole address, with what it seems to carry written out and marked. */
  @Builder
  private AddressSheet() {
    Column({ space: 14 }) {
      Text(this.words().address)
        .fontSize(this.fontOf(17))
        .fontWeight(600)
        .fontColor(this.palette.ink);
      Scroll() {
        Text() {
          Span(this.markedAddress().before);
          Span(this.markedAddress().part)
            .fontColor(this.palette.ink)
            .textBackgroundStyle({ color: this.palette.warning.replace(/^#(?:[0-9a-f]{2})?([0-9a-f]{6})$/i, '#42$1') });
          Span(this.markedAddress().after);
        }
        .width('100%')
        .fontSize(this.fontOf(13))
        .lineHeight(this.fontOf(20))
        .fontFamily(themeCodeFontFamily())
        .fontColor(this.palette.ink2)
        .wordBreak(WordBreak.BREAK_ALL)
        .copyOption(CopyOptions.LocalDevice);
      }
      .width('100%')
      .constraintSize({ maxHeight: 420 })
      .padding(12)
      .borderRadius(12)
      .backgroundColor(this.palette.codeBlock)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.None);
      Button(this.addressCopied ? this.words().copied : this.words().copyAddress, { type: ButtonType.Normal })
        .width('100%')
        .height(44)
        .borderRadius(12)
        .fontSize(this.fontOf(15))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => {
          this.copyText(this.picture.address);
          this.addressCopied = true;
        });
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 24, bottom: 28 });
  }

  @Builder
  private Loaded() {
    Stack() {
      if (this.copy.length > 0) {
        Image(this.copy)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .autoResize(true)
          .draggable(false)
          .onComplete((event?: ImageLoadResult): void => this.learnSize(event))
          .onError((): void => this.pictures?.drop(this.picture.address));
      }
    }
    .width(this.pictureWidth())
    .height(this.pictureHeight())
    .borderRadius(12)
    .clip(true)
    .backgroundColor(this.palette.subtle)
    .accessibilityText(this.picture.alt.length > 0 ? this.picture.alt : webPictureSite(this.picture))
    .accessibilityRole(AccessibilityRoleType.IMAGE)
    .bindContextMenu(this.PictureMenu, ResponseType.LongPress)
    .onClick((): void => {
      if (this.copy.length > 0) this.onOpen(this.picture, this.copy);
    });
    Row() {
      if (this.picture.alt.length > 0) {
        Text(this.picture.alt)
          .fontSize(this.fontOf(12.5))
          .fontColor(this.palette.threadFaint)
          .maxLines(1)
          .wordBreak(WordBreak.BREAK_ALL)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
      }
      Text(this.captionEnd())
        .fontSize(this.fontOf(12.5))
        .fontColor(this.palette.threadFaint)
        .maxLines(1)
        .flexShrink(0);
    }
    .width('100%')
    .margin({ top: 6 });
  }

  /** For a format whose header does not tell. */
  private learnSize(event?: ImageLoadResult): void {
    if (event === undefined || this.drawnWidth > 0 && this.drawnHeight > 0) return;
    if (event.width > 0 && event.height > 0) {
      this.drawnWidth = event.width;
      this.drawnHeight = event.height;
    }
  }

  build() {
    Column() {
      if (this.now.kind === 'saved') {
        this.Loaded();
      } else if (this.now.kind === 'unavailable') {
        // What a computer with an older Kettu leaves of a picture.
        Text(this.picture.alt.length > 0 ? this.picture.alt : webPictureSite(this.picture))
          .fontSize(this.fontOf(16))
          .lineHeight(this.fontOf(26))
          .fontColor(this.palette.ink)
          .decoration({ type: TextDecorationType.Underline, color: this.palette.lineStrong })
          .onClick((): void => { askLinkConfirmation(this.picture.address); });
      } else {
        Column({ space: 6 }) {
          this.Frame();
          this.FrameCaption();
        }
        .width('100%')
        .constraintSize({ maxWidth: FRAME_WIDTH_VP })
        .alignItems(HorizontalAlign.Start)
        .bindSheet($$this.addressOpen, this.AddressSheet, {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: this.palette.card,
        });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onVisibleAreaChange([0], (visible: boolean, part: number): void => this.cameOnScreen(part > 0 || visible))
    .onAreaChange((before: Area, next: Area): void => {
      const room = Number(next.width);
      if (room > 0 && Math.abs(room - this.measuredVp) >= 1) this.measuredVp = room;
      const grew = Number(next.height) - Number(before.height);
      if (Number(before.height) > 0 && Math.abs(grew) >= 1) this.onResized(Number(before.globalPosition.y ?? 0), grew);
    });
  }
}

/** The pictures on the web that a passage of a reply shows, one under another. */
@Component
export struct WebPicturesView {
  @Prop shown: WebPicture[] = [];
  /** The reply they are in. */
  @Prop entryId: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop roomVp: number = 320;
  pictures?: WebPictures;
  onOpen: (picture: WebPicture, copy: string) => void = () => {};
  onResized: (topBefore: number, grew: number) => void = () => {};

  build() {
    Column({ space: 12 }) {
      ForEach(this.shown, (picture: WebPicture) => {
        WebPictureView({
          picture,
          entryId: this.entryId,
          palette: this.palette,
          language: this.language,
          textSizeIndex: this.textSizeIndex,
          roomVp: this.roomVp,
          pictures: this.pictures,
          onOpen: (opened: WebPicture, copy: string): void => this.onOpen(opened, copy),
          onResized: (topBefore: number, grew: number): void => this.onResized(topBefore, grew),
        });
      }, (picture: WebPicture, index: number): string => `${index} ${picture.address} ${picture.alt}`);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }
}
