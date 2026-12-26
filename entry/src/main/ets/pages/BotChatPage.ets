// Bots A·V Chat screen — 1:1 port of Kettu for iOS BotChatView.swift (PRs #214, #222):
// - Liquid Glass NavBar with tappable chat title switcher (BotChatSwitcherSheet) and top-right
//   BotStatusCapsuleButton opening BotColumnSheet.
// - Blank chat: clean-context header, starter suggestions, initial-chat AttachmentDraft + AttachmentTray
//   (Photo library / Take photo / Choose files / long-paste >10k chars + Quick dispatch…), native Permission Mode
//   and Agent/Model/Effort pickers, and paused/offline read-only bottom bar.
// - Active chat: embeds SessionDetailPage with BotLiveWorkStrip and BotWorkApprovalDock.
// - Visibility & unread sync via store.botAppear / store.botDisappear.

import { LengthMetrics } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import {
  botActiveChannels,
  botChatById,
  botChatCeiling,
  botTotalWaitingCount,
  defaultBotAvatar,
  defaultBotChat,
  DockPlace,
  isBotChatOutsideGroup,
  isBotDefaultChat,
  isBotPermissionModeAllowed,
  modelNameOnly,
  sessionFolderOf,
  utf8Encode,
} from '@kettu/kit';
import type {
  BotAvatar,
  BotChat,
  BotChatStart,
  BotGrantLevel,
  BotPausedCall,
  BotRequest,
  BotStatus,
  BotView,
  ConfigChoice,
  HostSummary,
  ModelWords,
  NamedModelChoice,
  SessionConfig,
  SessionSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { botPauseActionKey } from '../state/BotActionFeedback';
import { formatBotCount } from '../state/BotCountText';
import { friendlyErrorWords } from '../state/ErrorWords';
import { headerButtonIconOnly, TITLE_CHARS } from '../state/BotHeaderFit';
import { firstMessageDraftId } from '../state/ComposerDrafts';
import type { DraftOptions } from '../state/ComposerDrafts';
import type { AttachmentDraft, DraftTile, UploadData } from '../state/AttachmentDraft';
import type { AttachmentSource } from '../state/AttachmentPicker';
import type { WaitingBotWorkItem } from '../state/BotHelpers';
import type { AgentStartOptions, AttachmentRecord, LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import {
  botChatDisplayTitle,
  botV2Strings,
  grantLevelTitle,
} from '../theme/BotV2Strings';
import type { BotPanelTab, BotSettingsTab, NewBotPrefill } from '../theme/BotV2Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { ChoiceMenuRows } from '../components/ChoiceMenu';
import type { ChoiceMenuItem } from '../components/ChoiceMenu';
import { AttachmentTray } from '../components/AttachmentTray';
import { BotAvatarView } from '../components/BotAvatarView';
import {
  BotArchivedChatsView,
  BotChatSwitcherSheet,
  BotColumnSheet,
  BotStatusCapsuleButton,
} from '../components/BotAVComponents';
import { botStarterSuggestions } from '../components/BotBadges';
import type { BotStarterSuggestion } from '../components/BotBadges';
import { BotLiveWorkStrip, BotWorkApprovalDock } from '../components/BotApprovalViews';
import { BotQuickDispatchSheet } from '../components/BotQuickDispatchSheet';
import { BotPausedCallsSheet } from '../components/BotV2Parts';
import { KettuIcon } from '../components/KettuIcon';
import { isFullAccessMode, modeIconOf } from '../components/ModeMenuCard';
import { TurnDots } from '../components/TurnDots';
import { SessionDetailPage } from './SessionDetailPage';
import { SurfacesPage } from './SurfacesPage';
import { BOTTOM_INSET_KEY, SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import { BackArrow } from '../components/BackStep';
import { Scrim } from '../components/Scrim';
import { ModelMenuItem, ModelNameLine } from '../components/ComposerParts';

let botChatScreenSeq: number = 0;
const LONG_PASTE_THRESHOLD: number = 10000;

@Component
export struct BotChatPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink @Watch('syncDockPlace') store: AppStore;
  @Prop hostId: string;
  @Prop @Watch('onTargetChanged') botId: string;
  @Prop @Watch('onTargetChanged') chatId: string = 'main';
  @Prop draftQuote: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop showBackButton: boolean = true;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;

  @State currentChatId: string = 'main';
  @State firstDraft: string = '';
  @State firstTiles: DraftTile[] = [];
  @State sendingFirst: boolean = false;
  @State sendError: string = '';
  /** The first message went out and no answer came: it may have arrived. */
  @State firstUnsure: boolean = false;
  @State activeSessionId: string = '';
  @State messageInstead: boolean = false;
  /** Tells an approval that came up by itself while the composer stood there from one the user opened. */
  private dockPlace: DockPlace = new DockPlace();
  private writing: boolean = false;
  @State quickDispatchOpen: boolean = false;
  @State pausedCallsOpen: boolean = false;
  @State switcherOpen: boolean = false;
  @State archivedOpen: boolean = false;
  @State columnOpen: boolean = false;
  /** How wide the header is, 0 until it was laid out. */
  @State headerWidth: number = 0;
  /** Read when measuring, so a new system text size fits the header again. */
  @StorageProp(SYSTEM_FONT_SCALE_KEY) systemFontScale: number = 1;
  /** The session whose terminals are shown over the chat; empty for none. */
  @State terminalOf: string = '';
  @State renameOpen: boolean = false;
  @State renameDraft: string = '';
  @State busyAction: boolean = false;

  // Blank-chat native start overrides (passed as BotChatStart on first message)
  @State pickedAgentId: string = '';
  @State pickedModel: string = '';
  @State pickedEffort: string = '';
  @State pickedMode: string = '';

  private screenId: string = '';
  private lastTrackedSessionId: string = '';
  private appliedDraftQuote: string = '';
  private firstBox: AttachmentDraft | null = null;
  // Where an empty chat's draft is saved until its first message goes.
  private firstDraftId: string = '';
  private readonly firstTilesChanged: () => void = (): void => {
    if (this.firstBox === null) return;
    this.firstTiles = this.firstBox.items.slice();
    this.syncFirstSend();
  };

  onBack: () => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenBotChat: (hostId: string, botId: string, chatId: string, draftQuote?: string) => void = () => {};
  onOpenPanel: (hostId: string, botId: string, tab: BotPanelTab, requestId?: string) => void = () => {};
  onOpenSettings: (hostId: string, botId: string, tab: BotSettingsTab) => void = () => {};
  onOpenNewBot: (hostId: string, prefill: NewBotPrefill) => void = () => {};
  onOpenUsage: (hostId: string) => void = () => {};

  aboutToAppear(): void {
    botChatScreenSeq += 1;
    this.screenId = `bot-chat-${botChatScreenSeq}`;
    this.currentChatId = this.chatId.length > 0 ? this.chatId : 'main';
    this.seedDefaultsFromBot();
    this.restoreFirstDraft();
    this.syncSessionAndVisibility();
    this.openDockPlace();
    void this.store.refreshAgentOptions(this.hostId);
    const items = this.waitingWorkItems();
    if (items.length > 0) this.store.refreshPendingBotAsks(items);
  }

  aboutToDisappear(): void {
    if (this.screenId.length > 0) {
      this.store.botDisappear(this.hostId, this.screenId);
    }
    this.closeFirstDraft();
  }

  onTargetChanged(): void {
    this.currentChatId = this.chatId.length > 0 ? this.chatId : 'main';
    this.resetForChatSwitch();
  }

  private resetForChatSwitch(): void {
    this.closeFirstDraft();
    this.terminalOf = '';
    this.sendError = '';
    this.messageInstead = false;
    this.activeSessionId = '';
    this.appliedDraftQuote = '';
    this.seedDefaultsFromBot();
    this.restoreFirstDraft();
    this.syncSessionAndVisibility();
    this.openDockPlace();
  }

  private openDockPlace(): void {
    this.dockPlace.open();
    this.syncDockPlace();
  }

  /** Before the change is drawn, so that the dock learns how it came up. */
  syncDockPlace(): void {
    this.dockPlace.update(this.shouldShowApprovalDock(), this.hostConnected(), this.writing);
  }

  private messageBotInstead(): void {
    this.messageInstead = true;
    this.syncDockPlace();
  }

  private firstDraftChatId(): string {
    const bot = this.liveBot();
    if (this.currentChatId !== 'main' || bot === undefined || botChatById(bot, 'main') !== undefined) return this.currentChatId;
    return defaultBotChat(bot)?.id ?? 'main';
  }

  private restoreFirstDraft(): void {
    const id = firstMessageDraftId(this.hostId, this.botId, this.firstDraftChatId());
    this.firstDraftId = id;
    const options = this.store.draftOptions(id);
    this.firstDraft = this.store.draftText(id);
    if (options !== undefined) {
      this.pickedAgentId = options.agentId ?? this.pickedAgentId;
      this.pickedModel = options.model ?? '';
      this.pickedEffort = options.effort ?? '';
      this.pickedMode = options.mode ?? '';
    }
    this.firstBox = this.store.openDraftBox(id, this.hostId, this.firstTilesChanged);
    this.firstTiles = this.firstBox.items.slice();
    this.firstUnsure = this.store.draftIsUnsure(id);
    this.store.checkPendingSend(id);
  }

  /** The store empties the draft once the computer says its message had arrived. */
  private syncFirstSend(): void {
    if (this.firstDraftId.length === 0) return;
    const unsure = this.store.draftIsUnsure(this.firstDraftId);
    if (this.firstUnsure && !unsure) this.firstDraft = this.store.draftText(this.firstDraftId);
    this.firstUnsure = unsure;
  }

  private closeFirstDraft(): void {
    if (this.firstDraftId.length > 0) this.store.closeDraftBox(this.firstDraftId, this.firstTilesChanged);
    this.firstDraftId = '';
    this.firstBox = null;
    this.firstTiles = [];
  }

  private setFirstDraft(text: string): void {
    this.firstDraft = text;
    if (this.firstDraftId.length === 0) return;
    this.store.setDraft(this.firstDraftId, text);
    this.keepFirstOptions();
    this.syncFirstSend();
  }

  private firstOptions(): DraftOptions {
    return { agentId: this.pickedAgentId, model: this.pickedModel, effort: this.pickedEffort, mode: this.pickedMode };
  }

  private keepFirstOptions(): void {
    if (this.firstDraftId.length > 0) this.store.setDraftOptions(this.firstDraftId, this.firstOptions());
  }

  private switchToChat(nextChatId: string): void {
    if (nextChatId === this.currentChatId) return;
    this.currentChatId = nextChatId;
    this.resetForChatSwitch();
  }

  private async startAndSwitchNewChat(): Promise<void> {
    if (!this.hostConnected() || this.busyAction) return;
    this.busyAction = true;
    try {
      const res = await this.store.newBotChat(this.hostId, this.botId);
      this.switchToChat(res.chatId);
    } catch (error) {
      this.store.showToast(friendlyErrorWords(error, this.lang()), '', undefined, 'alert');
    } finally {
      this.busyAction = false;
    }
  }

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private liveBot(): BotView | undefined {
    return this.store.botById(this.hostId, this.botId);
  }

  private liveChat(): BotChat | undefined {
    const bot = this.liveBot();
    if (bot === undefined) return undefined;
    if (this.currentChatId.length > 0) {
      const found = botChatById(bot, this.currentChatId);
      if (found !== undefined) return found;
    }
    return defaultBotChat(bot);
  }

  private effectiveChatId(): string {
    return this.liveChat()?.id ?? (this.currentChatId.length > 0 ? this.currentChatId : 'main');
  }

  private hostName(): string {
    return this.store.hostById(this.hostId)?.name ?? this.hostId;
  }

  private hostConnected(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private glassBorder(): string {
    return this.isDark ? '#30FFFFFF' : this.palette.line;
  }

  private glassShadow(): ShadowOptions {
    return { radius: 8, color: this.isDark ? '#38000000' : '#14000000', offsetY: 2 };
  }

  private rawSessionId(): string {
    const chat = this.liveChat();
    if (chat?.sessionId !== undefined && chat.sessionId.length > 0) return chat.sessionId;
    if (this.activeSessionId.length > 0) return this.activeSessionId;
    const bot = this.liveBot();
    if (bot !== undefined && this.currentChatId === 'main' &&
      bot.mainSessionId !== undefined && bot.mainSessionId.length > 0) {
      return bot.mainSessionId;
    }
    return '';
  }

  private resolvedFullSessionId(): string {
    const raw = this.rawSessionId();
    return raw.length > 0 ? `${this.hostId}/${raw}` : '';
  }

  private liveSessionSummary(): SessionSummary | undefined {
    const full = this.resolvedFullSessionId();
    return full.length > 0 ? this.store.findSession(full) : undefined;
  }

  /**
   * Whether the overview offers the terminals of this chat. A chat that has not started has none,
   * and a computer that keeps them from this phone, or is too old to say, does not allow them.
   */
  private canOpenTerminal(): boolean {
    return this.rawSessionId().length > 0 && this.store.hostById(this.hostId)?.terminalAllowed === true;
  }

  /** The folder a new terminal of the chat opens in. */
  private terminalFolder(): string {
    return this.store.activeSessionId === this.terminalOf
      ? sessionFolderOf(this.store.activeSummary, this.store.activeThread)
      : sessionFolderOf(this.store.findSession(this.terminalOf));
  }

  /** Adds what the terminals page refers to to the message being written, and goes back to it. */
  private referInMessage(snippet: string): void {
    const full = this.terminalOf;
    this.terminalOf = '';
    const current = this.store.draftText(full);
    this.store.setDraft(full, current.length > 0 ? `${current}\n${snippet}` : snippet);
  }

  private seedDefaultsFromBot(): void {
    const bot = this.liveBot();
    if (bot === undefined) return;
    this.pickedAgentId = bot.agentId;
    this.pickedModel = bot.model ?? '';
    this.pickedEffort = bot.effort ?? '';
    this.pickedMode = '';
  }

  private syncSessionAndVisibility(): void {
    const raw = this.rawSessionId();
    const fullId = this.resolvedFullSessionId();
    if (this.screenId.length > 0) {
      const tracked = raw.length > 0 ? raw : undefined;
      this.store.botAppear(this.hostId, this.screenId, this.botId, tracked);
      this.lastTrackedSessionId = raw;
    }
    if (fullId.length > 0) {
      if (this.store.activeSessionId !== fullId) {
        void this.store.openSession(fullId);
      }
      if (this.draftQuote.length > 0 && this.appliedDraftQuote !== this.draftQuote) {
        this.appliedDraftQuote = this.draftQuote;
        const current: string = this.store.activeSessionId === fullId ? this.store.activeDraft.text : '';
        if (!current.includes(this.draftQuote)) {
          this.store.setDraft(fullId, current.length > 0 ? `${current}\n${this.draftQuote}` : this.draftQuote);
        }
      }
    } else if (this.draftQuote.length > 0 && this.appliedDraftQuote !== this.draftQuote) {
      this.appliedDraftQuote = this.draftQuote;
      if (!this.firstDraft.includes(this.draftQuote)) {
        this.setFirstDraft(this.firstDraft.length > 0 ? `${this.firstDraft}\n${this.draftQuote}` : this.draftQuote);
      }
    }
  }

  private effectiveAgentId(): string {
    if (this.pickedAgentId.length > 0) return this.pickedAgentId;
    return this.liveBot()?.agentId ?? '';
  }

  private currentAgentOptions(): AgentStartOptions | undefined {
    const aid = this.effectiveAgentId();
    return (this.store.agentOptionsByHost[this.hostId] ?? [])
      .find((o: AgentStartOptions): boolean => o.agentId === aid);
  }

  private modeConfig(): SessionConfig | undefined {
    return this.currentAgentOptions()?.config.find((c: SessionConfig): boolean => c.category === 'mode');
  }

  private modelConfig(): SessionConfig | undefined {
    return this.currentAgentOptions()?.config.find((c: SessionConfig): boolean => c.category === 'model');
  }

  private effortConfig(): SessionConfig | undefined {
    const opt = this.currentAgentOptions();
    if (opt === undefined) return undefined;
    const activeModel = this.pickedModel.length > 0 ? this.pickedModel : String(this.modelConfig()?.value ?? '');
    if (activeModel.length > 0 && opt.noLevels !== undefined && opt.noLevels.includes(activeModel)) {
      return undefined;
    }
    return opt.config.find((c: SessionConfig): boolean => c.category === 'thought_level');
  }

  private isOutsideGroup(): boolean {
    const chat = this.liveChat();
    return chat !== undefined && isBotChatOutsideGroup(chat);
  }

  private chatCeiling(): BotGrantLevel | '' {
    const bot = this.liveBot();
    const chat = this.liveChat();
    if (bot === undefined || chat === undefined) return '';
    if (!isBotChatOutsideGroup(chat)) return '';
    return botChatCeiling(bot, chat);
  }

  private effectiveModeValue(): string {
    if (this.pickedMode.length > 0) return this.pickedMode;
    const cfg = this.modeConfig();
    if (cfg !== undefined && typeof cfg.value === 'string') return cfg.value;
    return '';
  }

  private effectiveModeName(): string {
    const cfg = this.modeConfig();
    const val = this.effectiveModeValue();
    if (cfg !== undefined) {
      const hit = cfg.choices.find((c: ConfigChoice): boolean => c.value === val);
      if (hit !== undefined) return hit.name;
    }
    return val.length > 0 ? val : botV2Strings(this.lang()).permissionMode;
  }

  private isModeChoiceLocked(choice: ConfigChoice): boolean {
    const ceiling = this.chatCeiling();
    if (ceiling === '' || ceiling === 'full') return false;
    return !isBotPermissionModeAllowed(this.effectiveAgentId(), choice.value, ceiling);
  }

  private firstModelWords(bot: BotView): ModelWords {
    const botModel = this.effectiveAgentId() === bot.agentId ? (bot.model ?? '') : '';
    const activeModel = this.pickedModel.length > 0 ? this.pickedModel : botModel;
    if (activeModel.length > 0 && this.modelConfig() !== undefined) {
      return this.store.modelWordsFor(this.hostId, this.effectiveAgentId(), activeModel);
    }
    return modelNameOnly(this.store.agentNameForHost(this.hostId, this.effectiveAgentId()));
  }

  private chatDisplayTitle(bot: BotView): string {
    const chat = this.liveChat();
    if (chat !== undefined) {
      return botChatDisplayTitle(chat, this.liveSessionSummary()?.title, this.lang());
    }
    return bot.name;
  }

  private activeWorkRequests(): BotRequest[] {
    const bot = this.liveBot();
    if (bot === undefined) return [];
    return this.store.requestsForBot(this.hostId, bot.id)
      .filter((r: BotRequest): boolean =>
        r.archivedAt === undefined && (r.status === 'running' || r.status === 'queued' || r.status === 'received'))
      .sort((a: BotRequest, b: BotRequest): number => b.updatedAt - a.updatedAt);
  }

  private activeWorkRequest(): BotRequest | undefined {
    return this.activeWorkRequests()[0];
  }

  private waitingWorkItems(): WaitingBotWorkItem[] {
    const bot = this.liveBot();
    if (bot === undefined) return [];
    return this.store.waitingBotWorkItems([bot]);
  }

  private totalWaitingCount(bot: BotView): number {
    return Math.max(botTotalWaitingCount(bot), this.store.waitingBotWorkCount(bot.id));
  }

  private shouldShowApprovalDock(): boolean {
    if (this.resolvedFullSessionId() === this.store.activeSessionId &&
      (this.store.activeThread.status === 'auth_required' || this.store.activeThread.heldOutside ||
        this.store.activeHost?.signal === 'offline')) return false;
    return this.waitingWorkItems().length > 0 && !this.messageInstead;
  }

  private openActiveWork(): void {
    const req = this.activeWorkRequest();
    if (req !== undefined && req.sessionId !== undefined && req.sessionId.length > 0) {
      const targetHostId = req.targetHostId !== null && req.targetHostId !== undefined && req.targetHostId.length > 0
        ? req.targetHostId : this.hostId;
      this.onOpenSession(`${targetHostId}/${req.sessionId}`);
      return;
    }
    this.onOpenPanel(this.hostId, this.botId, 'tasks');
  }

  private firstAttachmentsReady(): boolean {
    return this.firstBox === null || this.firstBox.ready;
  }

  private canSendFirst(): boolean {
    if (this.sendingFirst || !this.hostConnected() || this.liveBot()?.paused === true) return false;
    if (!this.firstAttachmentsReady()) return false;
    return this.firstDraft.trim().length > 0 || this.firstTiles.length > 0;
  }

  private async pickInitialAttachment(source: AttachmentSource): Promise<void> {
    if (!this.store.canUpload(this.hostId) || this.firstBox === null) return;
    const box = this.firstBox;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.store.pickDraftFiles(box, source, ctx, this.lang(), (): boolean => this.firstBox === box);
    } catch (error) {
      this.store.showToast(friendlyErrorWords(error, this.lang()), '', undefined, 'alert');
    }
  }

  private handleFirstDraftChange(next: string): void {
    const delta = next.length - this.firstDraft.length;
    if (delta >= LONG_PASTE_THRESHOLD && this.store.canUpload(this.hostId) && this.firstBox !== null && this.firstBox.room > 0) {
      const pasted = next;
      const box = this.firstBox;
      const name = box.nextName(this.lang() === 'zh-CN' ? '粘贴的文本' : 'Pasted text');
      void box.add({ key: util.generateRandomUUID(), name, pasted }, async (): Promise<UploadData> => {
        return { bytes: utf8Encode(pasted), mimeType: 'text/plain', thumb: null };
      });
      return;
    }
    this.setFirstDraft(next);
  }

  private handlePasteAsText(key: string): void {
    if (this.firstBox === null) return;
    const tile = this.firstBox.items.find((t: DraftTile): boolean => t.key === key);
    if (tile === undefined || tile.pasted === undefined) return;
    const text = tile.pasted;
    this.firstBox.remove(key);
    this.setFirstDraft(this.firstDraft.length > 0 ? `${this.firstDraft}\n${text}` : text);
  }

  private unsureWords(): string {
    const name = this.store.hosts.find((host: HostSummary): boolean => host.id === this.hostId)?.name ?? '';
    return sessionStrings(this.lang()).sendUnsure.replace('{host}', name);
  }

  private async sendFirstMessage(text: string): Promise<void> {
    const bot = this.liveBot();
    const trimmed = text.trim();
    const hasAttachments = this.firstTiles.length > 0;
    if (bot === undefined || (trimmed.length === 0 && !hasAttachments) ||
      this.sendingFirst || !this.hostConnected() || bot.paused || !this.firstAttachmentsReady()) return;

    this.sendingFirst = true;
    this.sendError = '';
    const prevDraft = this.firstDraft;
    const draftId = this.firstDraftId;
    const box = this.firstBox;
    const options = this.firstOptions();
    const item = this.store.startSend(draftId, bot.id, trimmed, box !== null ? box.records() : [], [], JSON.stringify(options));
    this.setFirstDraft('');
    const taken: DraftTile[] = box !== null ? box.take() : [];
    const records: AttachmentRecord[] = [];
    for (let i = 0; i < taken.length; i++) {
      if (taken[i].record !== undefined) {
        records.push(taken[i].record!);
      }
    }

    try {
      const start: BotChatStart = {
        agentId: this.effectiveAgentId().length > 0 ? this.effectiveAgentId() : undefined,
        model: this.pickedModel.length > 0 ? this.pickedModel : undefined,
        effort: this.pickedEffort.length > 0 && this.effortConfig() !== undefined ? this.pickedEffort : undefined,
        mode: this.pickedMode.length > 0 ? this.pickedMode : undefined,
      };
      const useMainRpc = (bot.chats === undefined || bot.chats.length === 0) && this.effectiveChatId() === 'main';
      const res = useMainRpc
        ? await this.store.sendBotMain(this.hostId, bot.id, trimmed, records, start)
        : await this.store.sendBotChat(
          this.hostId,
          bot.id,
          this.effectiveChatId(),
          trimmed,
          records,
          start,
          [],
          item.send?.requestId,
        );
      this.store.endSend(draftId, item);
      this.activeSessionId = res.sessionId;
      if (this.screenId.length > 0 && res.sessionId !== this.lastTrackedSessionId) {
        this.store.botAppear(this.hostId, this.screenId, bot.id, res.sessionId);
        this.lastTrackedSessionId = res.sessionId;
      }
      void this.store.openSession(`${this.hostId}/${res.sessionId}`);
    } catch (error) {
      // Saved under its own chat first: this one may have been left while the message was on its way.
      const kept = prevDraft.length > 0 ? prevDraft : text;
      const unsure = this.store.keepUnanswered(draftId, item, error as Error, kept, box, taken);
      if (!unsure) {
        const written = this.store.draftText(draftId);
        this.store.setDraft(draftId, written.length > 0 && kept.length > 0 ? `${kept}\n\n${written}` : kept || written);
        if (box !== null) box.putBack(taken);
      }
      this.store.setDraftOptions(draftId, options);
      this.store.flushDraft(draftId);
      if (this.firstDraftId === draftId) {
        this.firstDraft = this.store.draftText(draftId);
        this.firstUnsure = this.store.draftIsUnsure(draftId);
        this.sendError = unsure ? '' : this.store.sendFailureWords(this.hostId, error as Error, this.lang());
      }
    } finally {
      this.sendingFirst = false;
    }
  }

  private async archiveCurrentChat(): Promise<void> {
    const bot = this.liveBot();
    const chat = this.liveChat();
    if (bot === undefined || chat === undefined || !this.hostConnected() || this.busyAction) return;
    const wasDefault = isBotDefaultChat(bot, chat);
    const title = this.chatDisplayTitle(bot);
    this.busyAction = true;
    try {
      const updated = await this.store.archiveBotChat(this.hostId, bot.id, chat.id);
      const s = botV2Strings(this.lang());
      const nextDefault = defaultBotChat(updated);
      const msg = (wasDefault && nextDefault !== undefined && nextDefault.id !== chat.id)
        ? s.archivedDefaultToast
            .replace('{title}', title)
            .replace('{next}', botChatDisplayTitle(nextDefault, undefined, this.lang()))
        : s.archivedToast.replace('{title}', title);
      const lang = this.lang();
      this.store.showToast(msg, s.undo, (): void => {
        void this.store.restoreBotChatAction(this.hostId, bot.id, chat.id, lang);
      }, 'archive');
      this.onBack();
    } catch (error) {
      this.store.showToast(friendlyErrorWords(error, this.lang()), '', undefined, 'alert');
    } finally {
      this.busyAction = false;
    }
  }

  private async restoreChat(chat: BotChat): Promise<void> {
    if (!this.hostConnected() || this.busyAction) return;
    this.busyAction = true;
    try {
      await this.store.restoreBotChatAction(this.hostId, this.botId, chat.id, this.lang());
    } finally {
      this.busyAction = false;
    }
  }

  private async setCurrentAsDefault(): Promise<void> {
    const bot = this.liveBot();
    const chat = this.liveChat();
    if (bot === undefined || chat === undefined || !this.hostConnected() || this.busyAction) return;
    this.busyAction = true;
    try {
      await this.store.setBotDefaultChat(this.hostId, bot.id, chat.id);
      this.store.showToast(
        botV2Strings(this.lang()).nowDefaultChatToast.replace('{title}', this.chatDisplayTitle(bot)),
        '',
        undefined,
        'star-filled',
      );
    } catch (error) {
      this.store.showToast(friendlyErrorWords(error, this.lang()), '', undefined, 'alert');
    } finally {
      this.busyAction = false;
    }
  }

  private confirmDeleteChat(bot: BotView, chat: BotChat, goBackAfter: boolean): void {
    const s = botV2Strings(this.lang());
    const sessTitle = chat.sessionId !== undefined
      ? this.store.findSession(`${this.hostId}/${chat.sessionId}`)?.title
      : undefined;
    const title = botChatDisplayTitle(chat, sessTitle, this.lang());
    this.getUIContext().showAlertDialog({
      title: s.deleteChatTitle.replace('{title}', title),
      message: s.deleteChatBody.replace('{name}', bot.name),
      primaryButton: { value: s.cancel, action: (): void => {} },
      secondaryButton: {
        value: s.deletePermanently,
        fontColor: this.palette.dangerStrong,
        action: (): void => { void this.performDeleteChat(bot, chat, goBackAfter); },
      },
    });
  }

  private async performDeleteChat(bot: BotView, chat: BotChat, goBackAfter: boolean): Promise<void> {
    if (!this.hostConnected() || this.busyAction) return;
    const wasDefault = isBotDefaultChat(bot, chat);
    const title = botChatDisplayTitle(chat, undefined, this.lang());
    this.busyAction = true;
    try {
      const updated = await this.store.deleteBotChat(this.hostId, bot.id, chat.id);
      const s = botV2Strings(this.lang());
      const nextDefault = defaultBotChat(updated);
      const msg = (wasDefault && nextDefault !== undefined && nextDefault.id !== chat.id)
        ? s.deletedDefaultToast
            .replace('{title}', title)
            .replace('{next}', botChatDisplayTitle(nextDefault, undefined, this.lang()))
        : s.deletedToast.replace('{title}', title);
      this.store.showToast(msg, '', undefined, 'trash');
      if (goBackAfter) this.onBack();
    } catch (error) {
      this.store.showToast(friendlyErrorWords(error, this.lang()), '', undefined, 'alert');
    } finally {
      this.busyAction = false;
    }
  }

  private async submitRename(): Promise<void> {
    const chat = this.liveChat();
    const trimmed = this.renameDraft.trim();
    if (chat === null || chat === undefined || trimmed.length === 0 || !this.hostConnected() || this.busyAction) return;
    this.busyAction = true;
    try {
      await this.store.renameBotChat(this.hostId, this.botId, chat.id, trimmed);
      this.renameOpen = false;
    } catch (error) {
      this.store.showToast(friendlyErrorWords(error, this.lang()), '', undefined, 'alert');
    } finally {
      this.busyAction = false;
    }
  }

  @Builder
  private FirstPlusMenu() {
    Menu() {
      if (this.store.canUpload(this.hostId)) {
        MenuItem({ content: botV2Strings(this.lang()).photoLibraryAction })
          .enabled(this.hostConnected() && (this.firstBox?.room ?? 0) > 0)
          .onClick((): void => { void this.pickInitialAttachment('photos'); });
        MenuItem({ content: botV2Strings(this.lang()).takePhotoAction })
          .enabled(this.hostConnected() && (this.firstBox?.room ?? 0) > 0)
          .onClick((): void => { void this.pickInitialAttachment('camera'); });
        MenuItem({ content: botV2Strings(this.lang()).chooseFilesAction })
          .enabled(this.hostConnected() && (this.firstBox?.room ?? 0) > 0)
          .onClick((): void => { void this.pickInitialAttachment('files'); });
      }
      MenuItemGroup() {
        MenuItem({ content: `${botStrings(this.lang()).quickDispatch}…` })
          .enabled(this.hostConnected() && this.liveBot()?.paused !== true)
          .onClick((): void => { this.quickDispatchOpen = true; });
      }
    }
  }

  private firstModeMenuItems(): ChoiceMenuItem[] {
    const cfg = this.modeConfig();
    if (cfg === undefined) return [];
    const active = this.effectiveModeValue();
    return cfg.choices.map((choice: ConfigChoice): ChoiceMenuItem => {
      const locked = this.isModeChoiceLocked(choice);
      return {
        key: `mode-${choice.value}`,
        label: choice.name + (locked ? ' 🔒' : ''),
        selected: active === choice.value,
        enabled: !locked,
        action: (): void => {
          if (!locked) {
            this.pickedMode = choice.value;
            this.keepFirstOptions();
          }
        },
      };
    });
  }

  private firstEffortMenuItems(): ChoiceMenuItem[] {
    const cfg = this.effortConfig();
    if (cfg === undefined) return [];
    return cfg.choices.map((choice: ConfigChoice): ChoiceMenuItem => ({
      key: `eff-${choice.value}`,
      label: choice.name,
      selected: this.pickedEffort === choice.value || (this.pickedEffort.length === 0 && cfg.value === choice.value),
      action: (): void => {
        this.pickedEffort = choice.value;
        this.keepFirstOptions();
      },
    }));
  }

  @Builder
  private FirstModeMenu() {
    Menu() {
      if (this.modeConfig() !== undefined) {
        ChoiceMenuRows({ items: this.firstModeMenuItems(), lang: this.lang() });
      }
      MenuItemGroup() {
        MenuItem({
          content: this.isOutsideGroupCapped()
            ? botV2Strings(this.lang()).settingsEntriesLink
            : botV2Strings(this.lang()).settingsResourcesLink,
        })
          .onClick((): void => this.onOpenSettings(
            this.hostId,
            this.botId,
            this.isOutsideGroupCapped() ? 'triggers' : 'access',
          ));
      }
    }
  }

  @Builder
  private FirstModelMenu() {
    Menu() {
      ForEach(this.store.hostAgentsByHost[this.hostId] ?? [], (agent: LiveAgent) => {
        MenuItem(ModelMenuItem('', modelNameOnly(agent.name),
          this.effectiveAgentId() === agent.id && this.pickedModel.length === 0, this.palette))
          .onClick((): void => {
            this.pickedAgentId = agent.id;
            this.pickedModel = '';
            this.pickedEffort = '';
            this.pickedMode = '';
            this.keepFirstOptions();
          });

        ForEach(
          this.store.startModelWords(this.hostId, agent.id),
          (choice: NamedModelChoice) => {
            MenuItem(ModelMenuItem(agent.name, choice.words, this.effectiveAgentId() === agent.id && this.pickedModel === choice.value, this.palette))
              .onClick((): void => {
                this.pickedAgentId = agent.id;
                this.pickedModel = choice.value;
                const agentOpt = (this.store.agentOptionsByHost[this.hostId] ?? [])
                  .find((o: AgentStartOptions): boolean => o.agentId === agent.id);
                if (agentOpt?.noLevels?.includes(choice.value) === true) {
                  this.pickedEffort = '';
                }
                this.keepFirstOptions();
              });
          },
          (c: NamedModelChoice): string => `${agent.id}::${c.value}`,
        );
      }, (a: LiveAgent): string => a.id);

      if (this.effortConfig() !== undefined && this.effortConfig()!.choices.length > 0) {
        MenuItemGroup({ header: botV2Strings(this.lang()).effortLabel }) {
          ChoiceMenuRows({ items: this.firstEffortMenuItems(), lang: this.lang() });
        }
      }
    }
  }

  private textWidth(text: string, size: number, weight: FontWeight): number {
    const ui = this.getUIContext();
    const measured = ui.getMeasureUtils().measureTextSize({
      textContent: text,
      fontSize: scaledFont(size, this.store.textSizeIndex),
      fontWeight: weight,
      maxLines: 1,
    });
    return Math.ceil(ui.px2vp(Number(measured.width)));
  }

  /** The words or the count on the button for the Bot's tasks, and the width of the marks beside them. */
  private headerButtonWidth(bot: BotView): number {
    const s = botV2Strings(this.lang());
    const waiting = this.totalWaitingCount(bot);
    // Insets of 11 and 10, gaps of 5, and one for the border.
    if (!this.hostConnected()) return 22 + 13 + 5 + this.textWidth(s.statusOffline, 12, FontWeight.Medium);
    if (bot.paused) return 22 + 12 + 5 + this.textWidth(s.statusPaused, 12, FontWeight.Medium);
    if (waiting > 0) return 22 + 7 + 5 + this.textWidth(String(waiting), 12.5, FontWeight.Bold) + 5 + 15;
    if (bot.activeCount > 0) {
      return 22 + 11 + 5 + this.textWidth(String(bot.activeCount), 12.5, FontWeight.Medium) + 5 + 15;
    }
    return 36;
  }

  private headerButtonIconOnly(bot: BotView): boolean {
    if (this.headerWidth <= 0 || this.systemFontScale <= 0) return false;
    return headerButtonIconOnly({
      header: this.headerWidth,
      // Insets, the back arrow with its gap, the picture with its gap, the chevron with its, and the gap before the button.
      taken: 24 + (this.showBackButton ? 46 : 0) + 39 + 15 + 8,
      title: this.textWidth(this.chatDisplayTitle(bot), 15, FontWeight.Medium),
      titleRoom: this.textWidth('一'.repeat(TITLE_CHARS), 15, FontWeight.Medium),
      button: this.headerButtonWidth(bot),
    });
  }

  private currentBotName(): string {
    return this.liveBot()?.name ?? '';
  }

  private currentBotAvatar(): BotAvatar {
    return this.liveBot()?.avatar ?? defaultBotAvatar();
  }

  private currentBotPaused(): boolean {
    return this.liveBot()?.paused === true;
  }

  private currentBotPausedCalls(): BotPausedCall[] {
    return this.liveBot()?.pausedCalls ?? [];
  }

  private currentBotActiveCount(): number {
    return this.liveBot()?.activeCount ?? 0;
  }

  private currentBotStatus(): BotStatus {
    const bot = this.liveBot();
    if (bot === undefined) return 'idle';
    return this.totalWaitingCount(bot) > 0 ? 'needs_you' : bot.status;
  }

  private currentTotalWaitingCount(): number {
    const bot = this.liveBot();
    return bot !== undefined ? this.totalWaitingCount(bot) : 0;
  }

  private currentChatDisplayTitle(): string {
    const bot = this.liveBot();
    return bot !== undefined ? this.chatDisplayTitle(bot) : '';
  }

  private currentHeaderButtonIconOnly(): boolean {
    const bot = this.liveBot();
    return bot !== undefined ? this.headerButtonIconOnly(bot) : false;
  }

  private currentFirstModelWords(): ModelWords {
    const bot = this.liveBot();
    return bot !== undefined ? this.firstModelWords(bot) : modelNameOnly('');
  }

  private currentStarterSuggestions(): BotStarterSuggestion[] {
    const bot = this.liveBot();
    if (bot === undefined) return [];
    return botStarterSuggestions(bot, this.hostName(), botActiveChannels(bot, this.store.botChannels), this.lang());
  }

  @Builder
  private NavBar() {
    Row({ space: 8 }) {
      if (this.showBackButton) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(38)
            .height(38)
            .borderRadius(19)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
              policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
              colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
              inactiveColor: this.palette.card,
            });
          BackArrow({ iconSize: 18, tint: this.palette.ink, onBack: (): void => this.onBack() });
        }
        .width(38)
        .height(38)
        .borderRadius(19)
        .border({ width: 0.5, color: this.glassBorder() })
        .shadow(this.glassShadow())
        .onClick((): void => this.onBack());
      }

      // Tappable Chat Title Switcher
      Row({ space: 9 }) {
        Column() {
          BotAvatarView({
            avatar: this.currentBotAvatar(),
            avatarSize: 30,
            status: this.currentBotStatus(),
            fallbackName: this.currentBotName(),
            ground: this.palette.app,
            customImageUrl: this.store.botAvatarUrl(this.hostId, this.botId),
            palette: this.palette,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
          });
        }
        .grayscale(this.currentBotPaused() ? 0.85 : 0);

        Column({ space: 1 }) {
          Row({ space: 4 }) {
            Text(this.currentChatDisplayTitle())
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1);
            KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 }).flexShrink(0);
          }
          // With a width of its own the row shortens a long title; without, the arrow ends up under the button.
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Text(`${this.currentBotName()} · ${this.hostName()}`)
            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .onClick((): void => { this.switcherOpen = true; });

      // Top-right Liquid Glass Status Capsule -> BotColumnSheet
      BotStatusCapsuleButton({
        online: this.hostConnected(),
        paused: this.currentBotPaused(),
        waitingCount: this.currentTotalWaitingCount(),
        activeCount: this.currentBotActiveCount(),
        palette: this.palette,
        lang: this.lang(),
        isDark: this.isDark,
        textSizeIndex: this.store.textSizeIndex,
        reduceMotion: this.store.reduceMotion,
        iconOnly: this.currentHeaderButtonIconOnly(),
        onTap: (): void => { this.columnOpen = true; },
      });
    }
    .width('100%')
    .onAreaChange((_old: Area, next: Area): void => { this.headerWidth = Number(next.width); })
    .padding({ left: 12, right: 12, top: Math.max(8, this.topInset + 4), bottom: 8 })
    .backgroundColor(this.palette.app)
    .border({ width: { bottom: 0.5 }, color: this.palette.lineSubtle })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private StatusBanners() {
    if (!this.hostConnected()) {
      Row({ space: 7 }) {
        KettuIcon({ icon: 'wifi-off', iconSize: 14, tint: this.palette.warning });
        Text(botV2Strings(this.lang()).hostOfflineReadOnly.replace('{host}', this.hostName()))
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.warning)
          .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .backgroundColor(this.palette.warningTint);
    } else if (this.currentBotPaused()) {
      Row({ space: 7 }) {
        KettuIcon({ icon: 'pause', iconSize: 14, tint: this.palette.warning });
        Text(this.currentBotPausedCalls().length > 0
          ? formatBotCount(
              this.currentBotPausedCalls().length,
              botV2Strings(this.lang()).pausedChatBannerCall,
              botV2Strings(this.lang()).pausedChatBannerCalls,
            )
          : botV2Strings(this.lang()).pausedChatBannerDefault)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.warning)
          .layoutWeight(1)
          .onClick((): void => {
            if (this.currentBotPausedCalls().length > 0) this.pausedCallsOpen = true;
          });
        Text(botStrings(this.lang()).resume)
          .fontSize(scaledFont(11.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(999)
          .enabled(this.hostConnected() && !this.store.isBotActionBusy(botPauseActionKey(this.hostId, this.botId)))
          .opacity(this.hostConnected() && !this.store.isBotActionBusy(botPauseActionKey(this.hostId, this.botId)) ? 1 : 0.45)
          .onClick((): void => {
            if (this.hostConnected()) {
              void this.store.toggleBotPausedAction(this.hostId, this.botId, false, this.lang());
            }
          });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .backgroundColor(this.palette.warningTint)
      .alignItems(VerticalAlign.Center);
    }
  }

  @Builder
  private BlankChatView() {
    Column({ space: 0 }) {
      Scroll() {
        Column({ space: 0 }) {
          Blank().height(32);
          Column() {
            BotAvatarView({
              avatar: this.currentBotAvatar(),
              avatarSize: 60,
              status: this.currentBotStatus(),
              fallbackName: this.currentBotName(),
              ground: this.palette.app,
              customImageUrl: this.store.botAvatarUrl(this.hostId, this.botId),
              palette: this.palette,
              isDark: this.isDark,
              reduceMotion: this.store.reduceMotion,
            });
          }
          .grayscale(this.currentBotPaused() ? 0.85 : 0);

          Text(this.currentBotName())
            .fontSize(scaledFont(20, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .margin({ top: 12 });

          Text(botV2Strings(this.lang()).blankChatCleanContext.replace('{name}', this.currentBotName()))
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 300 })
            .margin({ top: 6 });

          Column({ space: 7 }) {
            ForEach(
              this.currentStarterSuggestions(),
              (item: BotStarterSuggestion) => {
                Row({ space: 9 }) {
                  KettuIcon({ icon: item.icon, iconSize: 15, tint: this.palette.ink3 });
                  Text(item.text)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                }
                .width('100%')
                .padding({ left: 13, right: 13, top: 11, bottom: 11 })
                .backgroundColor(this.palette.subtle)
                .borderRadius(14)
                .opacity(!this.sendingFirst && this.hostConnected() && !this.currentBotPaused() ? 1 : 0.45)
                .onClick((): void => {
                  if (!this.sendingFirst && this.hostConnected() && !this.currentBotPaused()) {
                    void this.sendFirstMessage(item.text);
                  }
                });
              },
              (item: BotStarterSuggestion): string => item.text,
            );
          }
          .width('100%')
          .padding({ left: 22, right: 22, top: 20, bottom: 20 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center);
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off);

      if (this.shouldShowApprovalDock()) {
        Column() {
          BotWorkApprovalDock({
            store: this.store,
            items: this.waitingWorkItems(),
            palette: this.palette,
            lang: this.lang(),
            isDark: this.isDark,
            arrival: this.dockPlace.entry,
            onOpenSession: (fid: string): void => this.onOpenSession(fid),
            onReplyInstead: (): void => this.messageBotInstead(),
          });
        }
        .padding({ left: 8, right: 8, bottom: 8 + this.bottomInset });
      } else {
        this.FirstComposer();
      }
    }
    .layoutWeight(1)
    .width('100%');
  }

  @Builder
  private FirstComposer() {
    Column({ space: 6 }) {
      if (this.sendError.length > 0 || this.firstUnsure) {
        Text(this.sendError.length > 0 ? this.sendError : this.unsureWords())
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.sendError.length > 0 ? this.palette.danger : this.palette.warning)
          .padding({ left: 16, right: 16 })
          .width('100%');
      }

      if (this.activeWorkRequest() !== undefined) {
        Column() {
          BotLiveWorkStrip({
            request: this.activeWorkRequest()!,
            palette: this.palette,
            lang: this.lang(),
            textSizeIndex: this.store.textSizeIndex,
            reduceMotion: this.store.reduceMotion,
            activeCount: this.activeWorkRequests().length,
            onTap: (): void => this.openActiveWork(),
          });
        }
        .padding({ left: 12, right: 12 });
      }

      if (!this.hostConnected()) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'wifi-off', iconSize: 15, tint: this.palette.warning });
          Text(botV2Strings(this.lang()).offlineBottomBarText.replace('{host}', this.hostName()))
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .margin({ left: 10, right: 10, bottom: 10 + this.bottomInset })
        .backgroundColor(this.palette.composerCard)
        .borderRadius(20)
        .border({ width: 0.5, color: this.palette.line });
      } else if (this.currentBotPaused()) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'pause', iconSize: 15, tint: this.palette.warning });
          Text(botV2Strings(this.lang()).pausedBottomBarText.replace('{name}', this.currentBotName()))
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
          Text(botStrings(this.lang()).resume)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.primaryInk)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(999)
            .enabled(this.hostConnected() && !this.store.isBotActionBusy(botPauseActionKey(this.hostId, this.botId)))
            .opacity(this.hostConnected() && !this.store.isBotActionBusy(botPauseActionKey(this.hostId, this.botId)) ? 1 : 0.45)
            .onClick((): void => {
              if (this.hostConnected()) {
                void this.store.toggleBotPausedAction(this.hostId, this.botId, false, this.lang());
              }
            });
        }
        .width('100%')
        .padding({ left: 14, right: 12, top: 10, bottom: 10 })
        .margin({ left: 10, right: 10, bottom: 10 + this.bottomInset })
        .backgroundColor(this.palette.composerCard)
        .borderRadius(20)
        .border({ width: 0.5, color: this.palette.line })
        .alignItems(VerticalAlign.Center);
      } else {
        Column({ space: 6 }) {
          if (this.firstTiles.length > 0) {
            AttachmentTray({
              items: this.firstTiles,
              palette: this.palette,
              strings: this.strings,
              textSizeIndex: this.store.textSizeIndex,
              onRemoveAttachment: (key: string): void => {
                this.firstBox?.remove(key);
              },
              onPasteAsText: (key: string): void => this.handlePasteAsText(key),
            });
          }

          TextArea({
            placeholder: botV2Strings(this.lang()).botChatPlaceholder.replace('{name}', this.currentBotName()),
            text: this.firstDraft,
          })
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(Color.Transparent)
            .padding({ left: 4, right: 4, top: 2, bottom: 2 })
            .constraintSize({ minHeight: 44, maxHeight: 120 })
            .onFocus((): void => { this.writing = true; })
            .onBlur((): void => { this.writing = false; })
            .onDisAppear((): void => { this.writing = false; })
            .onChange((v: string): void => this.handleFirstDraftChange(v));

          Row({ space: 6 }) {
            // + menu: Photos, Camera, Files, Quick dispatch…
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'plus', iconSize: 16, tint: this.palette.ink });
            }
            .width(32)
            .height(32)
            .borderRadius(16)
            .backgroundColor(this.palette.subtle)
            .bindMenu(this.FirstPlusMenu);

            // Native Permission Mode picker
            if (this.modeConfig() !== undefined && this.modeConfig()!.choices.length > 0) {
              Row({ space: 4 }) {
                KettuIcon({
                  icon: modeIconOf(this.effectiveModeValue(), this.effectiveModeName()),
                  iconSize: 15,
                  tint: isFullAccessMode(this.effectiveModeValue(), this.effectiveModeName())
                    ? this.palette.dangerStrong : this.palette.ink,
                });
                Text(this.effectiveModeName())
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(isFullAccessMode(this.effectiveModeValue(), this.effectiveModeName())
                    ? this.palette.dangerStrong : this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 88 });
                KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 });
              }
              .height(32)
              .padding({ left: 8, right: 7 })
              .borderRadius(16)
              .backgroundColor(this.palette.subtle)
              .bindMenu(this.FirstModeMenu);
            }

            Blank();

            // Agent / Model / Effort chip
            Flex({ alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(4) } }) {
              ModelNameLine({
                words: this.currentFirstModelWords(),
                textSize: scaledFont(12.5, this.store.textSizeIndex),
                nameColor: this.palette.ink2,
                originColor: this.palette.ink3,
              }).flexShrink(1);
              KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 }).flexShrink(0);
            }
            .width('auto')
            .height(32)
            .constraintSize({ maxWidth: 120 })
            .padding({ left: 9, right: 8 })
            .borderRadius(16)
            .border({ width: 0.5, color: this.palette.line })
            .bindMenu(this.FirstModelMenu);

            // Send button
            Stack({ alignContent: Alignment.Center }) {
              if (this.sendingFirst) {
                TurnDots({
                  phase: 'chase',
                  color: this.palette.onFill,
                  dotGridSize: 15,
                  reduceMotion: this.store.reduceMotion,
                });
              } else {
                KettuIcon({
                  icon: 'send-up',
                  iconSize: 16,
                  tint: this.canSendFirst() ? this.palette.onFill : this.palette.ink3,
                });
              }
            }
            .width(34)
            .height(34)
            .borderRadius(17)
            .backgroundColor(this.canSendFirst() ? this.palette.inkFill : this.palette.subtle)
            .onClick((): void => {
              if (this.canSendFirst()) {
                void this.sendFirstMessage(this.firstDraft);
              }
            });
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);
        }
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .margin({ left: 10, right: 10, bottom: 10 + this.bottomInset })
        .backgroundColor(this.palette.composerCard)
        .borderRadius(22)
        .border({ width: 0.5, color: this.palette.line });
      }
    }
    .width('100%');
  }

  private isOutsideGroupCapped(): boolean {
    const ceiling = this.chatCeiling();
    return this.isOutsideGroup() && ceiling !== '' && ceiling !== 'full';
  }

  private modeFooterNote(): string {
    const s = botV2Strings(this.lang());
    if (this.isOutsideGroupCapped()) {
      const ceiling = this.chatCeiling();
      if (ceiling !== '') {
        return s.outsideGroupModeFooter.replace('{level}', grantLevelTitle(ceiling, this.lang()));
      }
    }
    return s.botChatModeFooter;
  }

  @Builder
  private RenameModal() {
    if (this.renameOpen) {
      Stack({ alignContent: Alignment.Center }) {
        Scrim({ tint: '#55000000', onBack: (): void => { this.renameOpen = false; } });

        Column({ space: 12 }) {
          Text(botV2Strings(this.lang()).renameChat)
            .fontSize(scaledFont(16.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .width('100%');
          TextInput({
            text: this.renameDraft,
            placeholder: botV2Strings(this.lang()).chatTitlePlaceholder,
          })
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(12)
            .height(42)
            .width('100%')
            .onChange((v: string): void => { this.renameDraft = v; });
          Row({ space: 10 }) {
            Button(botV2Strings(this.lang()).cancel, { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(40)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .borderRadius(12)
              .onClick((): void => { this.renameOpen = false; });
            Button(botV2Strings(this.lang()).save, { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(40)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(12)
              .enabled(this.renameDraft.trim().length > 0 && !this.busyAction)
              .onClick((): void => { void this.submitRename(); });
          }
          .width('100%');
        }
        .width('86%')
        .padding(18)
        .backgroundColor(this.palette.card)
        .borderRadius(20)
        .border({ width: 0.5, color: this.palette.line })
        .shadow({ radius: 24, color: '#44000000', offsetY: 6 });
      }
      .width('100%')
      .height('100%');
    }
  }

  @Builder
  private QuickDispatchSheetBuilder() {
    if (this.liveBot() !== undefined) {
      BotQuickDispatchSheet({
        store: this.store,
        hostId: this.hostId,
        bot: this.liveBot()!,
        palette: this.palette,
        lang: this.lang(),
        isDark: this.isDark,
        onClose: (): void => { this.quickDispatchOpen = false; },
        onDispatched: (req: BotRequest): void => {
          const place = req.projectName.length > 0 ? req.projectName : req.targetHostName;
          const msg = req.status === 'queued'
            ? (this.lang() === 'zh-CN' ? `已排队：${place}` : `Queued for ${place}`)
            : (this.lang() === 'zh-CN' ? `已派发到 ${place}` : `Dispatched to ${place}`);
          this.store.showToast(msg, '', undefined, 'bolt');
        },
      });
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 0 }) {
        if (this.liveBot() === undefined) {
          Row() {
            if (this.showBackButton) {
              Stack({ alignContent: Alignment.Center }) {
                Column()
                  .width(38)
                  .height(38)
                  .borderRadius(19)
                  .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, {
                    policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
                    colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
                    inactiveColor: this.palette.card,
                  });
                BackArrow({ iconSize: 18, tint: this.palette.ink, onBack: (): void => this.onBack() });
              }
              .width(38)
              .height(38)
              .borderRadius(19)
              .border({ width: 0.5, color: this.glassBorder() })
              .shadow(this.glassShadow())
              .onClick((): void => this.onBack());
            }
            Blank();
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: Math.max(8, this.topInset + 4) });

          Column({ space: 8 }) {
            KettuIcon({ icon: 'bot', iconSize: 36, tint: this.palette.ink3 });
            Text(botStrings(this.lang()).botNotFound)
              .fontSize(scaledFont(17, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(botStrings(this.lang()).botNotFoundBody)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .textAlign(TextAlign.Center);
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding(24);
        } else {
          this.NavBar();
          this.StatusBanners();

          if (this.resolvedFullSessionId().length > 0) {
            Stack({ alignContent: Alignment.Bottom }) {
              Column({ space: 0 }) {
                SessionDetailPage({
                  store: this.store,
                  sessionId: this.resolvedFullSessionId(),
                  palette: this.palette,
                  strings: this.strings,
                  showBackButton: false,
                  hideHeader: true,
                  hideComposer: this.shouldShowApprovalDock(),
                  botWork: this.shouldShowApprovalDock() ? undefined : this.activeWorkRequest(),
                  botWorkCount: this.activeWorkRequests().length,
                  onOpenBotWork: (): void => this.openActiveWork(),
                  onWriting: (writing: boolean): void => { this.writing = writing; },
                  isDark: this.isDark,
                  topInset: this.topInset,
                  botChatCeiling: this.chatCeiling(),
                  modeFooterNote: this.modeFooterNote(),
                  modeFooterActionTitle: this.isOutsideGroupCapped()
                    ? botV2Strings(this.lang()).settingsEntriesLink
                    : botV2Strings(this.lang()).settingsResourcesLink,
                  onModeFooterAction: (): void => this.onOpenSettings(
                    this.hostId,
                    this.botId,
                    this.isOutsideGroupCapped() ? 'triggers' : 'access',
                  ),
                  onOpenBotMemory: (): void => this.onOpenPanel(this.hostId, this.botId, 'memory'),
                  onOpenBotTasks: (hId: string, bId: string, reqId?: string): void =>
                    this.onOpenPanel(hId, bId, 'tasks', reqId),
                  onOpenNewBot: (hId: string, prefill: NewBotPrefill): void => this.onOpenNewBot(hId, prefill),
                  onOpenSession: (fid: string): void => this.onOpenSession(fid),
                  onOpenBot: (hId: string, bId: string): void => this.onOpenBot(hId, bId),
                  onOpenBotChat: (hId: string, bId: string, cId: string, quote?: string): void =>
                    this.onOpenBotChat(hId, bId, cId, quote),
                  onOpenUsage: (hId: string): void => this.onOpenUsage(hId),
                });
              }
              .width('100%')
              .height('100%');

              if (this.shouldShowApprovalDock()) {
                Column() {
                  BotWorkApprovalDock({
                    store: this.store,
                    items: this.waitingWorkItems(),
                    palette: this.palette,
                    lang: this.lang(),
                    isDark: this.isDark,
                    arrival: this.dockPlace.entry,
                    onOpenSession: (fid: string): void => this.onOpenSession(fid),
                    onReplyInstead: (): void => this.messageBotInstead(),
                  });
                }
                .padding({ left: 8, right: 8, bottom: 8 + this.bottomInset });
              }
            }
            .layoutWeight(1)
            .width('100%')
            // The chat may get its session while this page is open, such as after a first message with no answer.
            .onAppear((): void => this.syncSessionAndVisibility());
          } else {
            this.BlankChatView();
          }
        }
      }
      .width('100%')
      .height('100%');

      if (this.switcherOpen && this.liveBot() !== undefined) {
        BotChatSwitcherSheet({
          store: this.store,
          hostId: this.hostId,
          bot: this.liveBot()!,
          currentChatId: this.effectiveChatId(),
          palette: this.palette,
          lang: this.lang(),
          isDark: this.isDark,
          onDismiss: (): void => { this.switcherOpen = false; },
          onSelectChat: (cId: string): void => this.switchToChat(cId),
          onNewChat: (): void => { void this.startAndSwitchNewChat(); },
          onOpenArchived: (): void => { this.archivedOpen = true; },
          onRenameCurrent: (): void => {
            if (this.liveBot() !== undefined) {
              this.renameDraft = this.chatDisplayTitle(this.liveBot()!);
              this.renameOpen = true;
            }
          },
          onSetDefaultCurrent: (): void => { void this.setCurrentAsDefault(); },
          onArchiveCurrent: (): void => { void this.archiveCurrentChat(); },
          onDeleteCurrent: (): void => {
            const b = this.liveBot();
            const c = this.liveChat();
            if (b !== undefined && c !== undefined) this.confirmDeleteChat(b, c, true);
          },
        });
      }

      if (this.archivedOpen && this.liveBot() !== undefined) {
        BotArchivedChatsView({
          store: this.store,
          hostId: this.hostId,
          bot: this.liveBot()!,
          palette: this.palette,
          lang: this.lang(),
          isDark: this.isDark,
          onDismiss: (): void => { this.archivedOpen = false; },
          onOpenChat: (cId: string): void => this.switchToChat(cId),
          onRestoreChat: (chat: BotChat): Promise<void> => this.restoreChat(chat),
          onDeleteChat: (chat: BotChat): void => {
            const b = this.liveBot();
            if (b !== undefined) this.confirmDeleteChat(b, chat, false);
          },
        });
      }

      if (this.columnOpen && this.liveBot() !== undefined) {
        BotColumnSheet({
          store: this.store,
          hostId: this.hostId,
          bot: this.liveBot()!,
          palette: this.palette,
          lang: this.lang(),
          isDark: this.isDark,
          showTerminal: this.canOpenTerminal(),
          onDismiss: (): void => { this.columnOpen = false; },
          onOpenTerminal: (): void => { this.terminalOf = this.resolvedFullSessionId(); },
          onOpenPanel: (tab: BotPanelTab): void => this.onOpenPanel(this.hostId, this.botId, tab),
          onOpenSettings: (tab: BotSettingsTab): void => this.onOpenSettings(this.hostId, this.botId, tab),
          onOpenSession: (fid: string): void => this.onOpenSession(fid),
          onOpenChat: (cId: string): void => this.switchToChat(cId),
          onQuickDispatch: (): void => { this.quickDispatchOpen = true; },
          onOpenPausedCalls: (): void => { this.pausedCallsOpen = true; },
        });
      }

      if (this.terminalOf.length > 0) {
        Column() {
          SurfacesPage({
            store: this.store,
            hostId: this.hostId,
            sessionId: this.terminalOf,
            projectPath: this.terminalFolder(),
            initialFocus: 'terminal',
            palette: this.palette,
            language: this.lang(),
            isDark: this.isDark,
            botChat: true,
            onClose: (): void => { this.terminalOf = ''; },
            onReferenceInConversation: (snippet: string): void => this.referInMessage(snippet),
          });
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.topInset, bottom: this.bottomInset })
        .backgroundColor(this.palette.app);
      }

      if (this.pausedCallsOpen && this.liveBot() !== undefined) {
        BotPausedCallsSheet({
          bot: this.liveBot()!,
          palette: this.palette,
          lang: this.lang(),
          textSizeIndex: this.store.textSizeIndex,
          onDismiss: (): void => { this.pausedCallsOpen = false; },
        });
      }

      this.RenameModal();
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app)
    .bindSheet($$this.quickDispatchOpen, this.QuickDispatchSheetBuilder, {
      detents: [SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      backgroundColor: this.palette.app,
    });
  }
}
