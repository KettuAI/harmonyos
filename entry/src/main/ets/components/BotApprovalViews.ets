// Bot approval views & live work strip — 1:1 port of Kettu for iOS
// BotNeedsApprovalCard (BotsListView.swift), BotWorkApprovalDock & BotLiveWorkStrip (BotChatView.swift).

import {
  AnswerPause,
  dockAllowStep,
  isExternalBotSource,
  mayAllowPermission,
  pagerIndex,
  permissionOpenKey,
  targetInSight,
} from '@kettu/kit';
import type { AllowStep, AskedRequest, BotRequest, DockEntry, PermissionRequest } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { botActionFailedLead } from '../state/BotActionFeedback';
import { HOST_FOREGROUND_KEY, KEYBOARD_UP_KEY } from '../entryability/EntryAbility';
import { ownAnswers } from '../state/HostSessions';
import type { PendingBotAsk, WaitingBotWorkItem } from '../state/BotHelpers';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import { botV2Strings } from '../theme/BotV2Strings';
import { scaledFont } from '../theme/Typography';
import { ANSWER_WAIT_OPACITY, showSwitchedTitle } from './AnswerSwitch';
import { BotSourceBadge } from './BotBadges';
import { KettuIcon } from './KettuIcon';
import { PermissionTargetBox } from './PermissionTargetBox';
import { TurnDots } from './TurnDots';

/** What the card of `item` asks; `ask` is read from the computer after the item is listed. */
function askedOfBotWork(item: WaitingBotWorkItem | undefined, ask: PendingBotAsk | undefined): AskedRequest | undefined {
  if (item === undefined) return undefined;
  if (ask === undefined) return { key: item.id, answers: [], loading: true };
  return {
    key: `${item.id}\n${ask.requestId}`,
    // A change to a Bot is answered by its entry, anything else by the request's own id.
    answers: [ask.requestId, `${ask.sessionId}\n${ask.requestId}`],
  };
}

@Component
export struct BotNeedsApprovalCard {
  @ObjectLink @Watch('onItemsChanged') store: AppStore;
  @Prop @Watch('onItemsChanged') items: WaitingBotWorkItem[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State selectedIndex: number = 0;
  @State busy: boolean = false;
  /** The request shown took the place of one handled elsewhere a moment ago; see `AnswerPause`. */
  @State answersWait: boolean = false;
  @State titleOpacity: number = 1;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  private shownId: string = '';
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
    if (waits && !this.pause.isOpening && !this.pause.isRevealing) {
      showSwitchedTitle(this.getUIContext(), this.currentAsk()?.headline ?? '', this.store.reduceMotion,
        (opacity: number): void => { this.titleOpacity = opacity; });
    }
  });
  @State openedKey: string = '';
  onOpenSession: (fullSessionId: string) => void = () => {};

  aboutToAppear(): void {
    this.pause.setActive(this.hostForeground);
    this.onItemsChanged();
  }

  aboutToDisappear(): void {
    this.pause.dispose();
  }

  onForegroundChanged(): void {
    this.pause.setActive(this.hostForeground);
  }

  /** Stays on the item shown while the list around it changes. */
  onItemsChanged(): void {
    this.selectedIndex = pagerIndex(
      this.items.map((it: WaitingBotWorkItem): string => it.id), this.shownId, this.selectedIndex);
    this.shownId = this.current()?.id ?? '';
    this.pause.show(askedOfBotWork(this.current(), this.currentAsk()));
  }

  private current(): WaitingBotWorkItem | undefined {
    if (this.items.length === 0) return undefined;
    const idx = this.selectedIndex >= 0 && this.selectedIndex < this.items.length ? this.selectedIndex : 0;
    return this.items[idx];
  }

  private currentAsk(): PendingBotAsk | undefined {
    const item = this.current();
    if (item === undefined || item.fullSessionId === undefined) return undefined;
    return this.store.botPendingAsks[item.fullSessionId];
  }

  private headerLine(item: WaitingBotWorkItem): string {
    return [item.botName, item.hostName, item.projectName].filter((s: string): boolean => s.length > 0).join(' · ');
  }

  private step(delta: number): void {
    if (this.items.length <= 1) return;
    this.selectedIndex = (this.selectedIndex + delta + this.items.length) % this.items.length;
    this.shownId = this.current()?.id ?? '';
    this.pause.choose();
    this.onItemsChanged();
  }

  private isOpen(permission: PermissionRequest): boolean {
    return this.openedKey === permissionOpenKey(permission);
  }

  private setOpen(open: boolean): void {
    const permission = this.currentAsk()?.permission;
    const wasOpen = permission !== undefined && this.isOpen(permission);
    this.openedKey = open && permission !== undefined ? permissionOpenKey(permission) : '';
    if (open && !wasOpen) this.pause.reveal();
  }

  /** Until the whole request can be read here, the button opens the session instead. */
  private canDirectApprove(ask: PendingBotAsk): boolean {
    if (ask.permission !== undefined &&
      !mayAllowPermission(ask.permission, this.isOpen(ask.permission) ? 'open' : 'box')) return false;
    return ask.kind === 'bot_change' || ask.kind === 'bot_target_access' || ask.approveOptionId !== undefined;
  }

  private canDirectDecline(ask: PendingBotAsk): boolean {
    return ask.kind === 'bot_change' || ask.kind === 'bot_target_access' || ask.declineOptionId !== undefined;
  }

  private approveButtonLabel(ask: PendingBotAsk): string {
    if (ask.kind === 'bot_target_access' && ask.botTargetAccess?.registerProjectOnly === true) {
      return botV2Strings(this.lang).addAsProjectAndAllow;
    }
    return ask.approveLabel ?? botStrings(this.lang).approve;
  }

  private async answer(ask: PendingBotAsk, approve: boolean, overrideOptionId?: string): Promise<void> {
    if (this.busy || this.answersWait || (approve && !this.canDirectApprove(ask))) return;
    this.busy = true;
    try {
      await this.store.runBotAction(
        `bot:approvalCard:${ask.fullSessionId}/${ask.requestId}`,
        botActionFailedLead('bot_answer_request', this.lang),
        this.lang,
        async (): Promise<void> => {
          await this.store.answerPendingBotAsk(ask, approve, overrideOptionId);
        },
      );
    } finally {
      this.busy = false;
    }
  }

  /** Differs whenever the buttons answer something else. */
  private pauseKey(): string {
    return askedOfBotWork(this.current(), this.currentAsk())?.key ?? '';
  }

  build() {
    if (this.current() !== undefined) {
      Column({ space: 10 }) {
        Row({ space: 7 }) {
          Column()
            .width(7)
            .height(7)
            .borderRadius(3.5)
            .backgroundColor(this.palette.attDot);
          Text(this.headerLine(this.current()!))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.att)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          if (isExternalBotSource(this.current()!.sourceKind)) {
            BotSourceBadge({
              kind: this.current()!.sourceKind,
              label: this.current()!.sourceLabel ?? '',
              compact: true,
              palette: this.palette,
              lang: this.lang,
              isDark: this.isDark,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
          if (this.items.length > 1) {
            Row({ space: 4 }) {
              Stack() {
                KettuIcon({ icon: 'chevron-left', iconSize: 12, tint: this.palette.ink2 });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.step(-1));
              Text(`${(this.selectedIndex % this.items.length) + 1}/${this.items.length}`)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Stack() {
                KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.ink2 });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.step(1));
            }
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Column({ space: 3 }) {
          if (this.currentAsk() !== undefined) {
            if (this.currentAsk()!.permission !== undefined) {
              Scroll() {
                PermissionTargetBox({
                  request: this.currentAsk()!.permission!,
                  open: this.isOpen(this.currentAsk()!.permission!),
                  palette: this.palette,
                  lang: this.lang,
                  textSizeIndex: this.store.textSizeIndex,
                  onOpenChange: (open: boolean): void => this.setOpen(open),
                });
              }
              .opacity(this.titleOpacity)
              .width('100%')
              .constraintSize({ maxHeight: 260 })
              .align(Alignment.Top)
              .scrollBar(BarState.Auto);
            } else {
              Text(this.currentAsk()!.headline)
                .opacity(this.titleOpacity)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            if (this.current()!.title.length > 0) {
              Text(this.current()!.title)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          } else {
            Text(this.current()!.title)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 11, right: 11, top: 9, bottom: 9 })
        .backgroundColor(this.palette.codeBlock)
        .borderRadius(12)
        .border({ width: 0.5, color: this.palette.line });

        // Built anew for each request, so a finger already down on the last one's button answers nothing.
        ForEach([this.pauseKey()], (_key: string) => {
          this.AnswerButtons();
        }, (key: string): string => key);
      }
      .width('100%')
      .padding(14)
      .backgroundColor(this.palette.card)
      .borderRadius(20)
      .border({ width: 1, color: this.palette.attRing })
      .shadow({ radius: 12, color: this.isDark ? '#33000000' : '#0D000000', offsetY: 3 });
    }
  }

  @Builder
  private AnswerButtons() {
        Row({ space: 8 }) {
          if (this.currentAsk() !== undefined && this.canDirectApprove(this.currentAsk()!)) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'check', iconSize: 14, tint: this.palette.primaryInk });
              Text(this.approveButtonLabel(this.currentAsk()!))
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .layoutWeight(1)
            .height(38)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(10)
            .enabled(!this.answersWait)
            .opacity(this.answersWait ? ANSWER_WAIT_OPACITY
              : (this.store.isHostConnected(this.current()!.targetHostId) && !this.busy ? 1 : 0.45))
            .onClick((): void => {
              const ask = this.currentAsk();
              if (ask !== undefined && this.store.isHostConnected(this.current()!.targetHostId)) {
                void this.answer(ask, true);
              }
            });
          } else if (this.current()!.fullSessionId !== undefined) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.primaryInk });
              Text(botStrings(this.lang).reviewAndApprove)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk);
            }
            .layoutWeight(1)
            .height(38)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(10)
            .onClick((): void => {
              const fid = this.current()?.fullSessionId;
              if (fid !== undefined) this.onOpenSession(fid);
            });
          }

          if (this.currentAsk() !== undefined && this.canDirectDecline(this.currentAsk()!)) {
            Row({ space: 4 }) {
              KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink });
              Text(botStrings(this.lang).deny)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
            .height(38)
            .padding({ left: 12, right: 12 })
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .enabled(!this.answersWait)
            .opacity(this.answersWait ? ANSWER_WAIT_OPACITY
              : (this.store.isHostConnected(this.current()!.targetHostId) && !this.busy ? 1 : 0.45))
            .onClick((): void => {
              const ask = this.currentAsk();
              if (ask !== undefined && this.store.isHostConnected(this.current()!.targetHostId)) {
                void this.answer(ask, false);
              }
            });
          }

          if (this.current()!.fullSessionId !== undefined) {
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'external', iconSize: 15, tint: this.palette.ink2 });
            }
            .width(38)
            .height(38)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onClick((): void => {
              const fid = this.current()?.fullSessionId;
              if (fid !== undefined) this.onOpenSession(fid);
            });
          }
        }
        .width('100%');
  }
}

@Component
export struct BotWorkApprovalDock {
  @ObjectLink @Watch('onItemsChanged') store: AppStore;
  @Prop @Watch('onItemsChanged') items: WaitingBotWorkItem[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State selectedIndex: number = 0;
  @State busy: boolean = false;
  /** The request shown took the place of one handled elsewhere a moment ago; see `AnswerPause`. */
  @State answersWait: boolean = false;
  @State titleOpacity: number = 1;
  @StorageProp(KEYBOARD_UP_KEY) @Watch('onKeyboardChanged') keyboardUp: boolean = false;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  /** How these requests came to stand here; read once, when the dock comes up. */
  arrival: DockEntry = 'asked';
  private shownId: string = '';
  private shownBot: string = '';
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
    if (waits && !this.pause.isOpening && !this.pause.isRevealing) {
      showSwitchedTitle(this.getUIContext(), this.currentAsk()?.headline ?? '', this.store.reduceMotion,
        (opacity: number): void => { this.titleOpacity = opacity; });
    }
  });
  @State openedKey: string = '';
  onOpenSession: (fullSessionId: string) => void = () => {};
  onReplyInstead: () => void = () => {};

  aboutToAppear(): void {
    this.pause.setActive(this.hostForeground);
    this.pause.comeUp(this.arrival, this.keyboardUp);
    this.onItemsChanged();
  }

  aboutToDisappear(): void {
    this.pause.dispose();
  }

  onKeyboardChanged(): void {
    if (!this.keyboardUp) this.pause.keyboardGone();
  }

  onForegroundChanged(): void {
    this.pause.setActive(this.hostForeground);
  }

  /** Stays on the item shown while the list around it changes. */
  onItemsChanged(): void {
    const first = this.items[0];
    const bot = first === undefined ? '' : `${first.homeHostId}/${first.botId}`;
    // The chat of another Bot was opened in place of this one.
    if (this.shownBot.length > 0 && bot.length > 0 && bot !== this.shownBot) this.pause.leave();
    this.shownBot = bot;
    this.selectedIndex = pagerIndex(
      this.items.map((it: WaitingBotWorkItem): string => it.id), this.shownId, this.selectedIndex);
    this.shownId = this.current()?.id ?? '';
    this.pause.show(askedOfBotWork(this.current(), this.currentAsk()));
  }

  private current(): WaitingBotWorkItem | undefined {
    if (this.items.length === 0) return undefined;
    const idx = this.selectedIndex >= 0 && this.selectedIndex < this.items.length ? this.selectedIndex : 0;
    return this.items[idx];
  }

  private currentAsk(): PendingBotAsk | undefined {
    const item = this.current();
    if (item === undefined || item.fullSessionId === undefined) return undefined;
    return this.store.botPendingAsks[item.fullSessionId];
  }

  private headerLine(item: WaitingBotWorkItem): string {
    const parts = [botStrings(this.lang).needsApproval];
    if (item.hostName.length > 0) parts.push(item.hostName);
    if (item.projectName.length > 0) parts.push(item.projectName);
    return parts.join(' · ');
  }

  private step(delta: number): void {
    // While requests come up by themselves, a tap on the arrows was meant for the message too.
    if (this.items.length <= 1 || this.pause.comesUp) return;
    this.selectedIndex = (this.selectedIndex + delta + this.items.length) % this.items.length;
    this.shownId = this.current()?.id ?? '';
    this.pause.choose();
    this.onItemsChanged();
  }

  private isOpen(permission: PermissionRequest): boolean {
    return this.openedKey === permissionOpenKey(permission);
  }

  private setOpen(open: boolean): void {
    const permission = this.currentAsk()?.permission;
    const wasOpen = permission !== undefined && this.isOpen(permission);
    this.openedKey = open && permission !== undefined ? permissionOpenKey(permission) : '';
    if (open && !wasOpen) this.pause.reveal();
  }

  private allowStep(ask: PendingBotAsk): AllowStep {
    if (ask.permission === undefined) return 'now';
    return dockAllowStep(ask.permission, 'box', this.isOpen(ask.permission), targetInSight(permissionOpenKey(ask.permission)));
  }

  /** Without the whole request there is nothing to allow here, and the button opens the session instead. */
  private canDirectApprove(ask: PendingBotAsk): boolean {
    const step = this.allowStep(ask);
    if (step === 'elsewhere' || step === 'never') return false;
    return ask.kind === 'bot_change' || ask.kind === 'bot_target_access' || ask.approveOptionId !== undefined;
  }

  private canDirectDecline(ask: PendingBotAsk): boolean {
    return ask.kind === 'bot_change' || ask.kind === 'bot_target_access' || ask.declineOptionId !== undefined;
  }

  private approveButtonLabel(ask: PendingBotAsk): string {
    if (ask.kind === 'bot_target_access' && ask.botTargetAccess?.registerProjectOnly === true) {
      return botV2Strings(this.lang).addAsProjectAndAllow;
    }
    return ask.approveLabel ?? botStrings(this.lang).approve;
  }

  private async answer(ask: PendingBotAsk, approve: boolean, overrideOptionId?: string): Promise<void> {
    if (this.busy || this.answersWait || (approve && !this.canDirectApprove(ask))) return;
    if (approve && this.allowStep(ask) === 'open') {
      this.setOpen(true);
      return;
    }
    this.busy = true;
    try {
      await this.store.runBotAction(
        `bot:approvalDock:${ask.fullSessionId}/${ask.requestId}`,
        botActionFailedLead('bot_answer_request', this.lang),
        this.lang,
        async (): Promise<void> => {
          await this.store.answerPendingBotAsk(ask, approve, overrideOptionId);
        },
      );
    } finally {
      this.busy = false;
    }
  }

  /** Differs whenever the buttons answer something else. */
  private pauseKey(): string {
    return askedOfBotWork(this.current(), this.currentAsk())?.key ?? '';
  }

  build() {
    if (this.current() !== undefined) {
      Column({ space: 10 }) {
        Row({ space: 7 }) {
          Column()
            .width(7)
            .height(7)
            .borderRadius(3.5)
            .backgroundColor(this.palette.attDot);
          Text(this.headerLine(this.current()!))
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.att)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          if (isExternalBotSource(this.current()!.sourceKind)) {
            BotSourceBadge({
              kind: this.current()!.sourceKind,
              label: this.current()!.sourceLabel ?? '',
              compact: true,
              palette: this.palette,
              lang: this.lang,
              isDark: this.isDark,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
          if (this.items.length > 1) {
            Row({ space: 4 }) {
              Stack() {
                KettuIcon({ icon: 'chevron-left', iconSize: 12, tint: this.palette.ink2 });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.step(-1));
              Text(`${(this.selectedIndex % this.items.length) + 1}/${this.items.length}`)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Stack() {
                KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.ink2 });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.step(1));
            }
          }
        }
        .width('100%')
        .padding({ left: 4, right: 4 });

        Column({ space: 4 }) {
          if (this.currentAsk() !== undefined) {
            if (this.currentAsk()!.permission !== undefined) {
              Scroll() {
                PermissionTargetBox({
                  request: this.currentAsk()!.permission!,
                  open: this.isOpen(this.currentAsk()!.permission!),
                  palette: this.palette,
                  lang: this.lang,
                  textSizeIndex: this.store.textSizeIndex,
                  onOpenChange: (open: boolean): void => this.setOpen(open),
                });
              }
              .opacity(this.titleOpacity)
              .width('100%')
              .constraintSize({ maxHeight: 260 })
              .align(Alignment.Top)
              .scrollBar(BarState.Auto);
            } else {
              Text(this.currentAsk()!.headline)
                .opacity(this.titleOpacity)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            if (this.current()!.title.length > 0) {
              Text(this.current()!.title)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          } else {
            Text(this.current()!.title)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .backgroundColor(this.palette.codeBlock)
        .borderRadius(13)
        .border({ width: 0.5, color: this.palette.line });

        // Built anew for each request, so a finger already down on the last one's button answers nothing.
        ForEach([this.pauseKey()], (_key: string) => {
          Column({ space: 10 }) {
            this.AnswerButtons();
          }
          .width('100%')
          .enabled(!this.answersWait)
          .onAreaChange((): void => this.pause.buttonsMoved());
        }, (key: string): string => key);

        Divider().color(this.palette.lineSubtle).strokeWidth(0.5);

        Row({ space: 8 }) {
          Text(botStrings(this.lang).approvalsStayInKettu)
            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .layoutWeight(1);
          Text(botStrings(this.lang).messageBot)
            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .onClick((): void => this.onReplyInstead());
        }
        .width('100%')
        .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 14, bottom: 12 })
      .borderRadius(28)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
        policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
        colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
        inactiveColor: this.palette.tray,
      })
      .border({ width: 1, color: this.palette.attRing })
      .shadow({ radius: 14, color: this.isDark ? '#44000000' : '#14000000', offsetY: 4 });
    }
  }

  @Builder
  private AnswerButtons() {
        if (this.currentAsk() !== undefined && this.canDirectApprove(this.currentAsk()!)) {
          Row({ space: 6 }) {
            KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.primaryInk });
            Text(this.approveButtonLabel(this.currentAsk()!))
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .width('100%')
          .height(48)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(14)
          .enabled(!this.answersWait)
          .opacity(this.answersWait ? ANSWER_WAIT_OPACITY
            : (this.store.isHostConnected(this.current()!.targetHostId) && !this.busy ? 1 : 0.45))
          .onClick((): void => {
            const ask = this.currentAsk();
            if (ask !== undefined && this.store.isHostConnected(this.current()!.targetHostId)) {
              void this.answer(ask, true);
            }
          });

          if (this.currentAsk()!.botMcpOptionId !== undefined) {
            Row({ space: 6 }) {
              KettuIcon({ icon: 'mcp', iconSize: 15, tint: this.palette.control });
              Text(botV2Strings(this.lang).alwaysAllowForBot)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .width('100%')
            .height(42)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.controlTint)
            .borderRadius(12)
            .border({ width: 0.5, color: this.palette.control })
            .enabled(!this.answersWait)
            .opacity(this.answersWait ? ANSWER_WAIT_OPACITY
              : (this.store.isHostConnected(this.current()!.targetHostId) && !this.busy ? 1 : 0.45))
            .onClick((): void => {
              const ask = this.currentAsk();
              if (ask !== undefined && ask.botMcpOptionId !== undefined && this.store.isHostConnected(this.current()!.targetHostId)) {
                void this.answer(ask, true, ask.botMcpOptionId);
              }
            });
          }
        } else if (this.current()!.fullSessionId !== undefined) {
          Row({ space: 6 }) {
            KettuIcon({ icon: 'external', iconSize: 16, tint: this.palette.primaryInk });
            Text(botStrings(this.lang).reviewAndApprove)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk);
          }
          .width('100%')
          .height(48)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(14)
          .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
          .onClick((): void => {
            const fid = this.current()?.fullSessionId;
            if (fid !== undefined) this.onOpenSession(fid);
          });
        }

        Row({ space: 8 }) {
          if (this.currentAsk() !== undefined && this.canDirectDecline(this.currentAsk()!)) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink });
              Text(botStrings(this.lang).decline)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
            .layoutWeight(1)
            .height(40)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.subtle)
            .borderRadius(12)
            .enabled(!this.answersWait)
            .opacity(this.answersWait ? ANSWER_WAIT_OPACITY
              : (this.store.isHostConnected(this.current()!.targetHostId) && !this.busy ? 1 : 0.45))
            .onClick((): void => {
              const ask = this.currentAsk();
              if (ask !== undefined && this.store.isHostConnected(this.current()!.targetHostId)) {
                void this.answer(ask, false);
              }
            });
          }

          if (this.current()!.fullSessionId !== undefined) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.ink2 });
              Text(botStrings(this.lang).openSession)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink2);
            }
            .layoutWeight(1)
            .height(40)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.palette.subtle)
            .borderRadius(12)
            .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
            .onClick((): void => {
              const fid = this.current()?.fullSessionId;
              if (fid !== undefined) this.onOpenSession(fid);
            });
          }
        }
        .width('100%');
  }
}

@Component
export struct BotLiveWorkStrip {
  @Prop request: BotRequest;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop reduceMotion: boolean = false;
  @Prop activeCount: number = 0;
  onTap: () => void = () => {};

  private label(): string {
    if (this.request.projectName.length > 0 && this.request.title.length > 0) {
      return `${this.request.projectName} · ${this.request.title}`;
    }
    return this.request.title.length > 0 ? this.request.title : this.request.projectName;
  }

  build() {
    Row({ space: 7 }) {
      TurnDots({
        phase: 'chase',
        color: this.palette.attDot,
        dotGridSize: 11,
        reduceMotion: this.reduceMotion,
      });
      Text(this.label())
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.att)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.activeCount > 1) {
        Text(`+${this.activeCount - 1}`)
          .fontSize(scaledFont(11, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.att)
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          .backgroundColor(this.palette.card)
          .borderRadius(999);
      }
      Row({ space: 2 }) {
        Text(botStrings(this.lang).view)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.att);
        KettuIcon({ icon: 'chevron-right', iconSize: 10.5, tint: this.palette.att });
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 7.5, bottom: 7.5 })
    .backgroundColor(this.palette.attTint)
    .borderRadius(13)
    .border({ width: 0.5, color: this.palette.attRing })
    .onClick((): void => this.onTap());
  }
}
