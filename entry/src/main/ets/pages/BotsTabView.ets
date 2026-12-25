// Bots main list view — 1:1 port of Kettu for iOS BotsListView.swift.
// - Empty onboarding state with 3 overlapping origami avatars & 3 starter template rows + Create custom Bot CTA.
// - Populated state with N Bots header, BotNeedsApprovalCard, Active now / Quiet sections, compact flat rows
//   with swipe-to-pause and long-press actions, and bottom Channel plugins card.

import { botFaceKey, botSortTimestamp, buildPinMenuModel, localStartOfDayMs } from '@kettu/kit';
import type { BotChannelView, BotView, HostSummary, PinMenuModel } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { botPauseActionKey } from '../state/BotActionFeedback';
import {
  loadStoredStringPref,
  writeAppearancePref,
} from '../state/AppearancePrefs';
import type { WaitingBotWorkItem } from '../state/BotHelpers';
import type { ThemePalette } from '../theme/Palette';
import { pinStrings } from '../theme/PinStrings';
import type { KettuStrings } from '../theme/Strings';
import { botPermissionLabel, botPlural, botStrings } from '../theme/BotStrings';
import {
  botExampleDescription,
  botExampleRoleMarkdown,
  botExampleTitle,
  botV2Strings,
} from '../theme/BotV2Strings';
import type { BotSettingsTab, NewBotPrefill } from '../theme/BotV2Strings';
import { scaledFont } from '../theme/Typography';
import { BotNeedsApprovalCard } from '../components/BotApprovalViews';
import { BotAvatarView } from '../components/BotAvatarView';
import { BotMiniTag, botStarterTemplates } from '../components/BotBadges';
import type { BotStarterTemplate } from '../components/BotBadges';
import { BotChannelsGroupCard } from '../components/BotChannelCardView';
import { BotChannelConfigSheet } from '../components/BotChannelConfigSheet';
import { BotCompactRow } from '../components/BotCompactRow';
import { KettuButton } from '../components/KettuControls';
import { ChoiceMenu } from '../components/ChoiceMenu';
import type { ChoiceMenuItem } from '../components/ChoiceMenu';
import { KettuIcon } from '../components/KettuIcon';
import { PinPlaceSheet, executePinChoice } from '../components/PinPlaceSheet';
import type { PinTarget } from '../components/PinPlaceSheet';

const BOT_SORT_PREF_KEY: string = 'botsTabSortMode';
type BotListSortMode = 'status' | 'recent';

@Component
export struct BotsTabView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop bottomSpace: number = 96;
  @Prop @Watch('onCreateTrigger') createTrigger: number = 0;

  @State refreshing: boolean = false;
  @State channelOpen: boolean = false;
  @State selectedChannel: BotChannelView | undefined = undefined;
  @State sortMode: BotListSortMode = 'status';
  @State pinTarget: PinTarget | null = null;
  @State private dayStartMs: number = localStartOfDayMs(Date.now());

  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotSettings: (hostId: string, botId: string, tab: BotSettingsTab) => void = () => {};
  onNewBot: (hostId: string, prefill?: NewBotPrefill) => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenMarketplace?: (hostId: string) => void;
  onOpenHostPlugins?: (hostId: string) => void;
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  private scroller: ListScroller = new ListScroller();
  private dayTimer: number = -1;

  aboutToAppear(): void {
    const savedSort = loadStoredStringPref(BOT_SORT_PREF_KEY, 'status');
    this.sortMode = savedSort === 'recent' ? 'recent' : 'status';
    this.dayStartMs = localStartOfDayMs(Date.now());
    this.dayTimer = setInterval((): void => {
      const next = localStartOfDayMs(Date.now());
      if (next !== this.dayStartMs) this.dayStartMs = next;
    }, 30000);
    const waiting = this.waitingItems();
    if (waiting.length > 0) this.store.refreshPendingBotAsks(waiting);
  }

  aboutToDisappear(): void {
    if (this.dayTimer >= 0) {
      clearInterval(this.dayTimer);
      this.dayTimer = -1;
    }
  }

  private isBotPinned(bot: BotView): boolean {
    return this.store.botPinOf(bot.hostId, bot.id) !== null;
  }

  private botPinTarget(bot: BotView): PinTarget {
    return {
      kind: 'bot',
      hostId: bot.hostId,
      hostName: this.store.hostById(bot.hostId)?.name ?? bot.hostId,
      title: bot.name,
      botId: bot.id,
      currentScope: this.store.effectiveBotPinScope(bot.hostId, bot.id),
      outOfView: true,
    };
  }

  private openPinPlacesFor(bot: BotView): void {
    this.pinTarget = this.botPinTarget(bot);
  }

  private handleContextMenuPin(bot: BotView): void {
    const target = this.botPinTarget(bot);
    const model: PinMenuModel = buildPinMenuModel({
      kind: 'bot',
      currentScope: target.currentScope,
      showComputerPlace: this.store.showsComputerPinPlace(),
      supportsSidebarPins: this.store.hostSupportsSidebarPins(bot.hostId),
      hostName: target.hostName,
      pinnable: true,
    });
    if (model.singlePlace && (model.showUnpin || !model.options[0].disabled)) {
      void executePinChoice(
        this.store,
        target,
        model.showUnpin ? null : 'sidebar',
        this.strings.language,
        this.getUIContext(),
      );
      return;
    }
    this.pinTarget = target;
  }

  private botRowForEachKey(prefix: string, b: BotView): string {
    const pin = this.store.botPinOf(b.hostId, b.id);
    const pinSig = pin !== null ? `${pin.scope}:${pin.pinnedAt}:${pin.localOnly ? 1 : 0}` : 'none';
    const sp = this.store.hostSupportsSidebarPins(b.hostId) ? 1 : 0;
    const comp = this.store.showsComputerPinPlace() ? 1 : 0;
    return `${prefix}${b.hostId}/${b.id}:${b.updatedAt}:${b.status}:${b.needsYouCount}:${b.activeCount}:${b.paused}:${pinSig}:${sp}:${comp}:${botFaceKey(b)}:${this.dayStartMs}`;
  }

  private setSortMode(mode: BotListSortMode): void {
    this.sortMode = mode;
    writeAppearancePref(BOT_SORT_PREF_KEY, mode);
  }

  onCreateTrigger(): void {
    if (this.createTrigger > 0) {
      this.openNewBot('');
    }
  }

  private targetHosts(): HostSummary[] {
    const id = this.store.selectedHostId;
    if (id !== null) {
      const matched = this.store.hostById(id);
      if (matched !== undefined) return [matched];
    }
    return this.store.hosts;
  }

  private primaryConnectedHost(): HostSummary | undefined {
    const targets = this.targetHosts();
    return targets.find((h: HostSummary): boolean => this.store.isHostConnected(h.id)) ?? targets[0];
  }

  private orderedBots(): BotView[] {
    const allowedIds = new Set<string>(this.targetHosts().map((h: HostSummary): string => h.id));
    const list = this.store.bots.filter((b: BotView): boolean => allowedIds.has(b.hostId));
    if (this.sortMode === 'recent') {
      return list.slice().sort((a: BotView, b: BotView): number => botSortTimestamp(b) - botSortTimestamp(a));
    }
    return list;
  }

  private pinnedBots(): BotView[] {
    const list = this.orderedBots().filter((b: BotView): boolean => this.isBotPinned(b));
    return list.slice().sort((a: BotView, b: BotView): number => {
      const pa = this.store.botPinOf(a.hostId, a.id);
      const pb = this.store.botPinOf(b.hostId, b.id);
      const ta = pa?.scope === 'sidebar' ? 0 : 1;
      const tb = pb?.scope === 'sidebar' ? 0 : 1;
      if (ta !== tb) return ta - tb;
      const la = pa?.localOnly === true;
      const lb = pb?.localOnly === true;
      if (la !== lb) return la ? 1 : -1;
      if (la && lb) {
        return (pa?.localIndex ?? 0) - (pb?.localIndex ?? 0);
      }
      const atA = pa?.pinnedAt ?? 0;
      const atB = pb?.pinnedAt ?? 0;
      if (atA !== atB) return atA - atB;
      const idA = `${a.hostId}/${a.id}`;
      const idB = `${b.hostId}/${b.id}`;
      return idA < idB ? -1 : idA > idB ? 1 : 0;
    });
  }

  private unpinnedBots(): BotView[] {
    return this.orderedBots().filter((b: BotView): boolean => !this.isBotPinned(b));
  }

  private activeBots(): BotView[] {
    return this.unpinnedBots().filter((b: BotView): boolean => {
      const needs = Math.max(b.needsYouCount, this.store.waitingBotWorkCount(b.id));
      return needs > 0 || b.activeCount > 0 || b.status === 'running' || b.status === 'needs_you';
    });
  }

  private quietBots(): BotView[] {
    const activeSet = new Set<string>(this.activeBots().map((b: BotView): string => `${b.hostId}/${b.id}`));
    return this.unpinnedBots().filter((b: BotView): boolean => !activeSet.has(`${b.hostId}/${b.id}`));
  }

  private installedChannels(): BotChannelView[] {
    const allowedIds = new Set<string>(this.targetHosts().map((h: HostSummary): string => h.id));
    return this.store.botChannels.filter((c: BotChannelView): boolean => allowedIds.has(c.hostId));
  }

  private waitingItems(): WaitingBotWorkItem[] {
    return this.store.waitingBotWorkItems(this.orderedBots());
  }

  private totalWaiting(): number {
    let sum = 0;
    for (const b of this.orderedBots()) {
      sum += Math.max(b.needsYouCount, this.store.waitingBotWorkCount(b.id));
    }
    return Math.max(this.waitingItems().length, sum);
  }

  private totalRunning(): number {
    let sum = 0;
    for (const b of this.orderedBots()) sum += b.activeCount;
    return sum;
  }

  private hostsPhrase(): string {
    const names = this.targetHosts().map((h: HostSummary): string => h.name);
    if (names.length <= 2) return names.join(' & ');
    return `${names.slice(0, 2).join(', ')} +${names.length - 2}`;
  }

  private liveHostsCount(): number {
    return new Set<string>(this.activeBots().map((b: BotView): string => b.hostId)).size;
  }

  private openNewBot(templateId: string): void {
    const host = this.primaryConnectedHost();
    if (host === undefined) return;
    if (templateId.length === 0) {
      this.onNewBot(host.id);
      return;
    }
    const tpl = botStarterTemplates(this.strings.language).find((t: BotStarterTemplate): boolean => t.id === templateId);
    if (tpl === undefined) {
      this.onNewBot(host.id);
      return;
    }
    const prefill: NewBotPrefill = {
      name: botExampleTitle(tpl.id, this.strings.language),
      handle: tpl.handle,
      description: botExampleDescription(tpl.id, this.strings.language),
      avatar: tpl.avatar,
      agentId: '',
      grants: [],
      roleMarkdown: botExampleRoleMarkdown(tpl.id, this.strings.language),
      limits: tpl.limits,
      chatLevel: tpl.scope.level === 'read' ? 'read' : (tpl.scope.level === 'edit' ? 'write' : 'commands'),
    };
    this.onNewBot(host.id, prefill);
  }

  private openEditBot(bot: BotView): void {
    this.onOpenBotSettings(bot.hostId, bot.id, 'brain');
  }

  private async doRefresh(): Promise<void> {
    this.refreshing = true;
    try {
      await Promise.all(
        this.targetHosts()
          .filter((h: HostSummary): boolean => this.store.isHostConnected(h.id))
          .map((h: HostSummary): Promise<void> => this.store.refreshBots(h.id)),
      );
      const waiting = this.waitingItems();
      if (waiting.length > 0) this.store.refreshPendingBotAsks(waiting);
    } finally {
      this.refreshing = false;
    }
  }

  @Builder
  private SwipePinAction(bot: BotView) {
    Row() {
      Row({ space: 5 }) {
        KettuIcon({ icon: 'pin', iconSize: 15, tint: '#FFFFFF' });
        Text(pinStrings(this.strings.language).pinAction)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White);
      }
      .padding({ left: 16, right: 16 })
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.palette.control)
      .onClick((): void => this.openPinPlacesFor(bot));
    }
    .height('100%');
  }

  private sortMenuItems(): ChoiceMenuItem[] {
    const s = botV2Strings(this.strings.language);
    return [
      {
        key: 'sort-status',
        label: s.sortStatusPriority,
        selected: this.sortMode === 'status',
        action: (): void => this.setSortMode('status'),
      },
      {
        key: 'sort-recent',
        label: s.sortLastConversation,
        selected: this.sortMode === 'recent',
        action: (): void => this.setSortMode('recent'),
      },
    ];
  }

  @Builder
  private SortMenu() {
    ChoiceMenu({ items: this.sortMenuItems(), lang: this.strings.language });
  }

  @Builder
  private SwipePauseAction(bot: BotView) {
    Row() {
      Row({ space: 5 }) {
        KettuIcon({ icon: bot.paused ? 'play' : 'pause', iconSize: 15, tint: '#FFFFFF' });
        Text(bot.paused ? botStrings(this.strings.language).resume : botStrings(this.strings.language).pause)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White);
      }
      .padding({ left: 16, right: 16 })
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(bot.paused ? this.palette.online : this.palette.warning)
      .enabled(this.store.isHostConnected(bot.hostId) && !this.store.isBotActionBusy(botPauseActionKey(bot.hostId, bot.id)))
      .opacity(this.store.isHostConnected(bot.hostId) && !this.store.isBotActionBusy(botPauseActionKey(bot.hostId, bot.id)) ? 1 : 0.45)
      .onClick((): void => {
        if (this.store.isHostConnected(bot.hostId)) {
          void this.store.toggleBotPausedAction(bot.hostId, bot.id, !bot.paused, this.strings.language);
        }
      });
    }
    .height('100%');
  }

  @Builder
  private HelloHeader() {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text(botPlural(this.orderedBots().length, 'Bot', 'Bots', this.strings.language, '个 Bot'))
          .fontSize(scaledFont(30, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .layoutWeight(1);

        Row({ space: 4 }) {
          KettuIcon({ icon: 'sort', iconSize: 13, tint: this.palette.ink2 });
          Text(this.sortMode === 'recent'
            ? botV2Strings(this.strings.language).sortLastConversation
            : botV2Strings(this.strings.language).sortStatusPriority)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink2)
            .maxLines(1);
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(this.palette.subtle)
        .borderRadius(999)
        .bindMenu(this.SortMenu);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.totalWaiting() > 0 && this.totalRunning() > 0) {
        Row({ space: 6 }) {
          Text(`${this.totalWaiting()} ${botStrings(this.strings.language).waitingForApproval}`)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.att);
          Text('·').fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink3);
          Text(`${this.totalRunning()} ${botStrings(this.strings.language).working}`)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2);
        }
      } else if (this.totalWaiting() > 0) {
        Text(`${this.totalWaiting()} ${botStrings(this.strings.language).waitingForApproval}`)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.att);
      } else if (this.totalRunning() > 0) {
        Row({ space: 6 }) {
          Text(`${this.totalRunning()} ${botStrings(this.strings.language).working}`)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.success);
          if (this.hostsPhrase().length > 0) {
            Text(`· ${this.hostsPhrase()}`)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
        }
      } else if (this.installedChannels().filter((c: BotChannelView): boolean => c.state === 'connected').length > 0) {
        Row({ space: 6 }) {
          Text(`${this.installedChannels().filter((c: BotChannelView): boolean => c.state === 'connected').length} ${this.installedChannels().filter((c: BotChannelView): boolean => c.state === 'connected').length === 1 ? botStrings(this.strings.language).channelConnected : botStrings(this.strings.language).channelsConnected}`)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.success);
          if (this.hostsPhrase().length > 0) {
            Text(`· ${this.hostsPhrase()}`)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
        }
      } else {
        Text(this.hostsPhrase().length > 0 ? this.hostsPhrase() : botStrings(this.strings.language).readyAcrossComputers)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 20, right: 20, top: 10, bottom: 12 });
  }

  @Builder
  private EmptyOnboarding() {
    Column({ space: 0 }) {
      // 3 overlapping origami avatars (owl / fox / penguin)
      Row({ space: -12 }) {
        Column() {
          BotAvatarView({
            avatar: { kind: 'preset', preset: 'owl', palette: 'indigo' },
            avatarSize: 46,
            ground: this.palette.app,
            palette: this.palette,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
            ownerTab: 1,
          });
        }
        .opacity(0.92);

        Column() {
          BotAvatarView({
            avatar: { kind: 'preset', preset: 'fox', palette: 'fox' },
            avatarSize: 64,
            ground: this.palette.app,
            palette: this.palette,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
            ownerTab: 1,
          });
        }
        .padding(3)
        .backgroundColor(this.palette.app)
        .borderRadius(20)
        .shadow({ radius: 12, color: this.isDark ? '#44000000' : '#24000000', offsetY: 4 })
        .zIndex(2);

        Column() {
          BotAvatarView({
            avatar: { kind: 'preset', preset: 'penguin', palette: 'amber' },
            avatarSize: 46,
            ground: this.palette.app,
            palette: this.palette,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
            ownerTab: 1,
          });
        }
        .opacity(0.92);
      }
      .alignItems(VerticalAlign.Center)
      .margin({ top: 22, bottom: 16 });

      Text(botStrings(this.strings.language).meetKettuBots)
        .fontSize(scaledFont(21, this.store.textSizeIndex))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.palette.ink)
        .margin({ bottom: 6 });

      Text(botStrings(this.strings.language).meetKettuBotsBody)
        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 310 })
        .margin({ bottom: 18 });

      // Start from a template section
      Row() {
        Text(botStrings(this.strings.language).startFromTemplate)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3);
        Blank();
        Text(botStrings(this.strings.language).oneTapSetup)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.faint);
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: 8 });

      Column({ space: 0 }) {
        ForEach(botStarterTemplates(this.strings.language), (tpl: BotStarterTemplate, idx: number) => {
          if (idx > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 65 });
          Row({ space: 11 }) {
            BotAvatarView({
              avatar: tpl.avatar,
              avatarSize: 40,
              fallbackName: tpl.name,
              ground: this.palette.card,
              palette: this.palette,
              isDark: this.isDark,
              quiet: true,
              reduceMotion: this.store.reduceMotion,
            });
            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(tpl.name)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1);
                BotMiniTag({
                  text: botPermissionLabel(tpl.scope.level, this.strings.language),
                  palette: this.palette,
                  textSizeIndex: this.store.textSizeIndex,
                });
              }
              Text(tpl.description)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);

            KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.faint });
          }
          .width('100%')
          .constraintSize({ minHeight: 58 })
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .opacity(this.primaryConnectedHost() !== undefined ? 1 : 0.45)
          .onClick((): void => {
            if (this.primaryConnectedHost() !== undefined) this.openNewBot(tpl.id);
          });
        }, (t: BotStarterTemplate): string => t.id);
      }
      .backgroundColor(this.palette.card)
      .borderRadius(18)
      .border({ width: 0.5, color: this.palette.line })
      .margin({ left: 16, right: 16 });

      Column() {
        KettuButton({
          text: botStrings(this.strings.language).createCustomBot,
          icon: 'plus',
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          enabledState: this.primaryConnectedHost() !== undefined,
          onTap: (): void => this.openNewBot(''),
        });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 });

      if (this.installedChannels().length > 0) {
        this.ChannelsSection(true);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center);
  }

  @Builder
  private ChannelsSection(setupOnly: boolean) {
    Column({ space: 0 }) {
      Row({ space: 6 }) {
        Text(botStrings(this.strings.language).channelPlugins)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3);
        if (this.installedChannels().length > 0) {
          Text(`${this.installedChannels().length}`)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.faint);
        }
        Blank();
        Text(setupOnly ? botStrings(this.strings.language).connectAnytime : botStrings(this.strings.language).tapToConfigure)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.faint);
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 8 });

      if (this.installedChannels().length === 0) {
        Column({ space: 8 }) {
          Text(botStrings(this.strings.language).noChannelPlugins)
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(botStrings(this.strings.language).noChannelPluginsBody)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
          if (this.onOpenMarketplace !== undefined) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'marketplace', iconSize: 14, tint: this.palette.control });
              Text(botStrings(this.strings.language).openMarketplacePlugins)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control);
              KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.control });
            }
            .padding({ left: 11, right: 11, top: 7, bottom: 7 })
            .borderRadius(10)
            .backgroundColor(this.palette.controlTint)
            .onClick((): void => {
              const hosts = this.targetHosts();
              const hid = this.store.selectedHostId ?? hosts[0]?.id ?? this.store.hosts[0]?.id ?? '';
              if (this.onOpenMarketplace !== undefined) {
                this.onOpenMarketplace(hid);
              }
            });
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(14)
        .backgroundColor(this.palette.card)
        .borderRadius(18)
        .border({ width: 0.5, color: this.palette.line })
        .margin({ left: 16, right: 16 });
      } else {
        Column() {
          BotChannelsGroupCard({
            store: this.store,
            channels: this.installedChannels(),
            showHostName: this.targetHosts().length > 1,
            setupOnly,
            palette: this.palette,
            lang: this.strings.language,
            isDark: this.isDark,
            onSelect: (ch: BotChannelView): void => {
              this.selectedChannel = ch;
              this.channelOpen = true;
            },
          });
        }
        .padding({ left: 16, right: 16 });
      }
    }
    .width('100%');
  }

  @Builder
  private ChannelConfigSheetBuilder() {
    if (this.selectedChannel !== undefined) {
      BotChannelConfigSheet({
        store: this.store,
        channel: this.selectedChannel,
        palette: this.palette,
        lang: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => { this.channelOpen = false; },
        onOpenHostPlugins: this.onOpenHostPlugins,
      });
    }
  }

  build() {
    Stack() {
      Refresh({ refreshing: $$this.refreshing }) {
      List({ scroller: this.scroller }) {
        if (this.orderedBots().length === 0) {
          ListItem() {
            this.EmptyOnboarding();
          }
        } else {
          ListItem() {
            this.HelloHeader();
          }

          if (this.waitingItems().length > 0) {
            ListItem() {
              Column() {
                BotNeedsApprovalCard({
                  store: this.store,
                  items: this.waitingItems(),
                  palette: this.palette,
                  lang: this.strings.language,
                  isDark: this.isDark,
                  onOpenSession: (fid: string): void => this.onOpenSession(fid),
                });
              }
              .padding({ left: 16, right: 16, top: 4, bottom: 8 });
            }
          }

          if (this.pinnedBots().length > 0) {
            ListItem() {
              Row({ space: 6 }) {
                KettuIcon({ icon: 'pin', iconSize: 12, tint: this.palette.ink3 });
                Text(botV2Strings(this.strings.language).pinnedSection)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3);
                Text(`${this.pinnedBots().length}`)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
              }
              .width('100%')
              .padding({ left: 20, right: 20, top: 10, bottom: 4 })
              .alignItems(VerticalAlign.Center);
            }

            ForEach(this.pinnedBots(), (bot: BotView, idx: number) => {
              ListItem() {
                Column({ space: 0 }) {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 76, right: 20 });
                  }
                  BotCompactRow({
                    store: this.store,
                    bot,
                    showFolderIcon: true,
                    showEditActions: true,
                    isPinned: true,
                    showPinAction: true,
                    palette: this.palette,
                    strings: this.strings,
                    isDark: this.isDark,
                    ownerTab: 1,
                    dayStartMs: this.dayStartMs,
                    onOpen: (): void => this.onOpenBot(bot.hostId, bot.id),
                    onEdit: (): void => this.openEditBot(bot),
                    onEditProjects: (): void => this.onOpenBotSettings(bot.hostId, bot.id, 'access'),
                    onTogglePin: (): void => this.handleContextMenuPin(bot),
                  });
                }
              }
              .swipeAction({
                start: { builder: (): void => this.SwipePinAction(bot) },
                end: this.store.isHostConnected(bot.hostId) ? { builder: (): void => this.SwipePauseAction(bot) } : undefined,
              });
            }, (b: BotView): string => this.botRowForEachKey('pin-', b));
          }

          if (this.sortMode === 'status' && this.activeBots().length > 0) {
            ListItem() {
              Row({ space: 6 }) {
                Text(botStrings(this.strings.language).activeNow)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3);
                Text(`${this.activeBots().length}`)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
                Blank();
                Text(`${botStrings(this.strings.language).liveAcrossComputers} ${botPlural(this.liveHostsCount(), 'computer', 'computers', this.strings.language, '台电脑')}`)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
              }
              .width('100%')
              .padding({ left: 20, right: 20, top: 12, bottom: 4 });
            }

            ForEach(this.activeBots(), (bot: BotView, idx: number) => {
              ListItem() {
                Column({ space: 0 }) {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 76, right: 20 });
                  }
                  BotCompactRow({
                    store: this.store,
                    bot,
                    showFolderIcon: true,
                    showEditActions: true,
                    isPinned: false,
                    showPinAction: true,
                    palette: this.palette,
                    strings: this.strings,
                    isDark: this.isDark,
                    ownerTab: 1,
                    dayStartMs: this.dayStartMs,
                    onOpen: (): void => this.onOpenBot(bot.hostId, bot.id),
                    onEdit: (): void => this.openEditBot(bot),
                    onEditProjects: (): void => this.onOpenBotSettings(bot.hostId, bot.id, 'access'),
                    onTogglePin: (): void => this.handleContextMenuPin(bot),
                  });
                }
              }
              .swipeAction({
                start: { builder: (): void => this.SwipePinAction(bot) },
                end: this.store.isHostConnected(bot.hostId) ? { builder: (): void => this.SwipePauseAction(bot) } : undefined,
              });
            }, (b: BotView): string => this.botRowForEachKey('act-', b));

            if (this.quietBots().length > 0) {
              ListItem() {
                Row({ space: 6 }) {
                  Text(botStrings(this.strings.language).quiet)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink3);
                  Text(`${this.quietBots().length}`)
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontColor(this.palette.faint);
                }
                .width('100%')
                .padding({ left: 20, right: 20, top: 14, bottom: 4 });
              }

              ForEach(this.quietBots(), (bot: BotView, idx: number) => {
                ListItem() {
                  Column({ space: 0 }) {
                    if (idx > 0) {
                      Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 76, right: 20 });
                    }
                    BotCompactRow({
                      store: this.store,
                      bot,
                      showFolderIcon: true,
                      showEditActions: true,
                      isPinned: false,
                      showPinAction: true,
                      palette: this.palette,
                      strings: this.strings,
                      isDark: this.isDark,
                      ownerTab: 1,
                      dayStartMs: this.dayStartMs,
                      onOpen: (): void => this.onOpenBot(bot.hostId, bot.id),
                      onEdit: (): void => this.openEditBot(bot),
                      onEditProjects: (): void => this.onOpenBotSettings(bot.hostId, bot.id, 'access'),
                      onTogglePin: (): void => this.handleContextMenuPin(bot),
                    });
                  }
                }
                .swipeAction({
                  start: { builder: (): void => this.SwipePinAction(bot) },
                  end: this.store.isHostConnected(bot.hostId) ? { builder: (): void => this.SwipePauseAction(bot) } : undefined,
                });
              }, (b: BotView): string => this.botRowForEachKey('quiet-', b));
            }
          } else if (this.unpinnedBots().length > 0) {
            ListItem() {
              Row({ space: 6 }) {
                Text(botStrings(this.strings.language).yourBots)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3);
                Text(`${this.unpinnedBots().length}`)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
                Blank();
                Text(botStrings(this.strings.language).swipeToPause)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
              }
              .width('100%')
              .padding({ left: 20, right: 20, top: 10, bottom: 4 });
            }

            ForEach(this.unpinnedBots(), (bot: BotView, idx: number) => {
              ListItem() {
                Column({ space: 0 }) {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 76, right: 20 });
                  }
                  BotCompactRow({
                    store: this.store,
                    bot,
                    showFolderIcon: true,
                    showEditActions: true,
                    isPinned: false,
                    showPinAction: true,
                    palette: this.palette,
                    strings: this.strings,
                    isDark: this.isDark,
                    ownerTab: 1,
                    dayStartMs: this.dayStartMs,
                    onOpen: (): void => this.onOpenBot(bot.hostId, bot.id),
                    onEdit: (): void => this.openEditBot(bot),
                    onEditProjects: (): void => this.onOpenBotSettings(bot.hostId, bot.id, 'access'),
                    onTogglePin: (): void => this.handleContextMenuPin(bot),
                  });
                }
              }
              .swipeAction({
                start: { builder: (): void => this.SwipePinAction(bot) },
                end: this.store.isHostConnected(bot.hostId) ? { builder: (): void => this.SwipePauseAction(bot) } : undefined,
              });
            }, (b: BotView): string => this.botRowForEachKey('unp-', b));
          }

          if (this.targetHosts().length > 0) {
            ListItem() {
              this.ChannelsSection(false);
            }
          }
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentEndOffset(this.bottomSpace)
      .backgroundColor(this.palette.app)
      .onDidScroll((scrollOffset: number): void => {
        this.onDockScroll(scrollOffset, this.scroller.currentOffset().yOffset <= 1);
      })
      .onReachStart((): void => {
        this.onDockScroll(0, true);
      });
    }
      .onRefreshing((): void => {
        void this.doRefresh();
      })
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.app);

      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.channelOpen, this.ChannelConfigSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });

      if (this.pinTarget !== null) {
        PinPlaceSheet({
          store: this.store,
          target: this.pinTarget,
          palette: this.palette,
          lang: this.strings.language,
          isDark: this.isDark,
          onDismiss: (): void => { this.pinTarget = null; },
        });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
