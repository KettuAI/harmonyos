// Bot coordinator main chat screen — 1:1 port of Kettu for iOS BotChatView.swift.
// - Top bar: 32vp origami avatar, name, live subtitle tapping into Workbench, plus Workbench badge & More menu.
// - Empty state: 64vp origami avatar, description, paused pill, 3 starter suggestions, and first-message composer
//   with Quick dispatch chip, Harness/Model picker, and Managed projects tray item.
// - Active state: embeds SessionDetailPage with Bot header, BotLiveWorkStrip, and BotWorkApprovalDock.

import {
  botActiveChannels,
} from '@kettu/kit';
import type {
  BotRequest,
  BotView,
  ConfigChoice,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { WaitingBotWorkItem } from '../state/BotHelpers';
import type { AgentStartOptions, LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import { scaledFont } from '../theme/Typography';
import { BotAvatarView } from '../components/BotAvatarView';
import {
  botHeaderSubtitle,
  botProjectsChipLabel,
  botStarterSuggestions,
} from '../components/BotBadges';
import type { BotStarterSuggestion } from '../components/BotBadges';
import { BotLiveWorkStrip, BotWorkApprovalDock } from '../components/BotApprovalViews';
import { BotEditorSheet } from '../components/BotEditorSheet';
import { BotProjectsSheet } from '../components/BotProjectsSheet';
import { BotQuickDispatchSheet } from '../components/BotQuickDispatchSheet';
import { BotWorkbenchSheet } from '../components/BotWorkbenchSheet';
import type { BotWorkbenchTab } from '../components/BotWorkbenchSheet';
import { KettuIcon } from '../components/KettuIcon';
import { TurnDots } from '../components/TurnDots';
import { SessionDetailPage } from './SessionDetailPage';

@Component
export struct BotChatPage {
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop @Watch('onBotChanged') botId: string;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop showBackButton: boolean = true;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;

  @State workbenchOpen: boolean = false;
  @State workbenchTab: BotWorkbenchTab = 'work';
  @State quickDispatchOpen: boolean = false;
  @State projectsOpen: boolean = false;
  @State editorOpen: boolean = false;
  @State messageInstead: boolean = false;
  @State firstDraft: string = '';
  @State sendingFirst: boolean = false;
  @State sendError: string = '';
  @State activeSessionId: string = '';

  onBack: () => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onOpenUsage: (hostId: string) => void = () => {};

  aboutToAppear(): void {
    this.syncMainSession();
    void this.store.refreshAgentOptions(this.hostId);
    const items = this.waitingWorkItems();
    if (items.length > 0) this.store.refreshPendingBotAsks(items);
  }

  onBotChanged(): void {
    this.firstDraft = '';
    this.sendError = '';
    this.messageInstead = false;
    this.activeSessionId = '';
    this.syncMainSession();
  }

  private liveBot(): BotView | undefined {
    return this.store.botById(this.hostId, this.botId);
  }

  private hostName(): string {
    return this.store.hostById(this.hostId)?.name ?? this.hostId;
  }

  private hostConnected(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private resolvedMainSessionId(): string {
    const raw = this.liveBot()?.mainSessionId ?? this.activeSessionId;
    return raw.length > 0 ? `${this.hostId}/${raw}` : '';
  }

  private syncMainSession(): void {
    const fullId = this.resolvedMainSessionId();
    if (fullId.length > 0 && this.store.activeSessionId !== fullId) {
      void this.store.openSession(fullId);
    }
  }

  private activeWorkRequest(): BotRequest | undefined {
    const bot = this.liveBot();
    if (bot === undefined) return undefined;
    return this.store.requestsForBot(this.hostId, bot.id)
      .filter((r: BotRequest): boolean =>
        r.archivedAt === undefined && (r.status === 'running' || r.status === 'queued' || r.status === 'received'))
      .sort((a: BotRequest, b: BotRequest): number => b.updatedAt - a.updatedAt)[0];
  }

  private waitingWorkItems(): WaitingBotWorkItem[] {
    const bot = this.liveBot();
    if (bot === undefined) return [];
    return this.store.waitingBotWorkItems([bot]);
  }

  private shouldShowApprovalDock(): boolean {
    if (this.resolvedMainSessionId() === this.store.activeSessionId &&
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
    this.workbenchTab = 'work';
    this.workbenchOpen = true;
  }

  private insertProjectMention(projectName: string): void {
    const token = `@${projectName} `;
    const fullId = this.resolvedMainSessionId();
    if (fullId.length > 0) {
      const current = this.store.activeDraft.text;
      const sep = current.length === 0 || current.endsWith(' ') || current.endsWith('\n') ? '' : ' ';
      this.store.setDraft(fullId, current + sep + token);
    } else {
      const sep = this.firstDraft.length === 0 || this.firstDraft.endsWith(' ') || this.firstDraft.endsWith('\n') ? '' : ' ';
      this.firstDraft = this.firstDraft + sep + token;
    }
  }

  private async sendFirstMessage(text: string): Promise<void> {
    const bot = this.liveBot();
    const trimmed = text.trim();
    if (bot === undefined || trimmed.length === 0 || this.sendingFirst || !this.hostConnected()) return;
    this.sendingFirst = true;
    this.sendError = '';
    this.firstDraft = '';
    try {
      const res = await this.store.sendBotMain(this.hostId, bot.id, trimmed);
      this.activeSessionId = res.sessionId;
      void this.store.openSession(`${this.hostId}/${res.sessionId}`);
    } catch (error) {
      this.firstDraft = text;
      this.sendError = (error as Error).message;
    } finally {
      this.sendingFirst = false;
    }
  }

  private firstModelLabel(bot: BotView): string {
    if (bot.model !== undefined && bot.model.length > 0) {
      const opt = (this.store.agentOptionsByHost[this.hostId] ?? [])
        .find((o: AgentStartOptions): boolean => o.agentId === bot.agentId);
      const choice = opt?.config.find((c): boolean => c.category === 'model')
        ?.choices.find((c: ConfigChoice): boolean => c.value === bot.model);
      return choice !== undefined ? choice.name : bot.model;
    }
    return this.store.agentNameForHost(this.hostId, bot.agentId);
  }

  @Builder
  private BotMoreMenu() {
    Menu() {
      MenuItem({ content: botStrings(this.strings.language).quickDispatch })
        .enabled(this.hostConnected())
        .onClick((): void => { this.quickDispatchOpen = true; });
      MenuItem({ content: botStrings(this.strings.language).workbench })
        .onClick((): void => {
          this.workbenchTab = 'work';
          this.workbenchOpen = true;
        });
      MenuItem({ content: botStrings(this.strings.language).managedProjects })
        .onClick((): void => { this.projectsOpen = true; });
      MenuItem({ content: botStrings(this.strings.language).editBot })
        .enabled(this.hostConnected())
        .onClick((): void => { this.editorOpen = true; });
      MenuItem({
        content: this.liveBot()?.paused === true
          ? botStrings(this.strings.language).resumeBot
          : botStrings(this.strings.language).pauseBot,
      })
        .enabled(this.hostConnected())
        .onClick((): void => {
          const b = this.liveBot();
          if (b !== undefined) void this.store.setBotPaused(this.hostId, b.id, !b.paused).catch(() => {});
        });
      MenuItem({ content: botStrings(this.strings.language).archiveCompletedWork })
        .enabled(this.hostConnected())
        .onClick((): void => {
          const b = this.liveBot();
          if (b !== undefined) void this.store.archiveDoneBotRequests(this.hostId, b.id).catch(() => {});
        });
    }
  }

  @Builder
  private FirstPlusMenu() {
    Menu() {
      MenuItem({ content: botStrings(this.strings.language).quickDispatch })
        .onClick((): void => { this.quickDispatchOpen = true; });
      MenuItem({ content: botStrings(this.strings.language).managedProjects })
        .onClick((): void => { this.projectsOpen = true; });
      MenuItem({ content: botStrings(this.strings.language).botWorkspace })
        .onClick((): void => {
          this.workbenchTab = 'files';
          this.workbenchOpen = true;
        });
      MenuItem({ content: botStrings(this.strings.language).editBot })
        .onClick((): void => { this.editorOpen = true; });
    }
  }

  @Builder
  private FirstModelMenu() {
    Menu() {
      ForEach(this.store.hostAgentsByHost[this.hostId] ?? [], (agent: LiveAgent) => {
        MenuItem({ content: (this.liveBot()?.agentId === agent.id && (this.liveBot()?.model?.length ?? 0) === 0 ? '✓ ' : '') + agent.name })
          .onClick((): void => {
            const b = this.liveBot();
            if (b !== undefined) {
              void this.store.updateBot(this.hostId, b.id, { agentId: agent.id, clearModel: true, clearEffort: true }).catch(() => {});
            }
          });
        ForEach(
          ((this.store.agentOptionsByHost[this.hostId] ?? [])
            .find((o: AgentStartOptions): boolean => o.agentId === agent.id)
            ?.config.find((c): boolean => c.category === 'model')?.choices) ?? [],
          (choice: ConfigChoice) => {
            MenuItem({ content: (this.liveBot()?.agentId === agent.id && this.liveBot()?.model === choice.value ? '✓ ' : '') + `${agent.name} · ${choice.name}` })
              .onClick((): void => {
                const b = this.liveBot();
                if (b !== undefined) {
                  const agentOpt = (this.store.agentOptionsByHost[this.hostId] ?? [])
                    .find((o: AgentStartOptions): boolean => o.agentId === agent.id);
                  const hidesEffort = agentOpt?.noLevels?.includes(choice.value) === true;
                  void this.store.updateBot(this.hostId, b.id, {
                    agentId: agent.id,
                    model: choice.value,
                    clearEffort: hidesEffort ? true : undefined,
                  }).catch(() => {});
                }
              });
          },
          (c: ConfigChoice): string => `${agent.id}::${c.value}`,
        );
      }, (a: LiveAgent): string => a.id);
    }
  }

  @Builder
  private NavBar(bot: BotView) {
    Row({ space: 8 }) {
      if (this.showBackButton) {
        Button() {
          KettuIcon({ icon: 'back', iconSize: 22, tint: this.palette.ink });
        }
        .type(ButtonType.Circle)
        .width(40)
        .height(40)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => this.onBack());
      }

      // BotNavTitleView: 32vp avatar + name + subtitle tapping into Workbench
      Row({ space: 9 }) {
        BotAvatarView({
          avatar: bot.avatar,
          avatarSize: 32,
          status: bot.needsYouCount > 0 ? 'needs_you' : bot.status,
          fallbackName: bot.name,
          ground: this.palette.app,
          customImageUrl: this.store.botAvatars[`${this.hostId}/${bot.id}`] ?? '',
          palette: this.palette,
          isDark: this.isDark,
          reduceMotion: this.store.reduceMotion,
        });
        Column({ space: 1 }) {
          Text(bot.name)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(botHeaderSubtitle(bot, this.hostName(), this.waitingWorkItems().length, this.strings.language).text)
            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
            .fontColor(botHeaderSubtitle(bot, this.hostName(), this.waitingWorkItems().length, this.strings.language).attention
              ? this.palette.att : this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .onClick((): void => {
        this.workbenchTab = 'work';
        this.workbenchOpen = true;
      });

      // Workbench button with badge
      Stack({ alignContent: Alignment.TopEnd }) {
        Button() {
          KettuIcon({ icon: 'panel', iconSize: 18, tint: this.palette.ink });
        }
        .type(ButtonType.Circle)
        .width(38)
        .height(38)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => {
          this.workbenchTab = 'work';
          this.workbenchOpen = true;
        });

        if (Math.max(bot.activeCount, this.waitingWorkItems().length) > 0) {
          Text(`${Math.max(bot.activeCount, this.waitingWorkItems().length)}`)
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .padding({ left: 4, right: 4 })
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .textAlign(TextAlign.Center)
            .backgroundColor(bot.needsYouCount > 0 ? this.palette.dangerStrong : this.palette.fox)
            .borderRadius(999)
            .offset({ x: 3, y: -3 });
        }
      }

      // More menu
      Button() {
        KettuIcon({ icon: 'more', iconSize: 18, tint: this.palette.ink });
      }
      .type(ButtonType.Circle)
      .width(38)
      .height(38)
      .backgroundColor(this.palette.subtle)
      .bindMenu(this.BotMoreMenu);
    }
    .width('100%')
    .height(54)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.palette.app)
    .border({ width: { bottom: 0.5 }, color: this.palette.lineSubtle });
  }

  @Builder
  private EmptyMainChat(bot: BotView) {
    Column({ space: 0 }) {
      Scroll() {
        Column({ space: 0 }) {
          Blank().height(42);
          BotAvatarView({
            avatar: bot.avatar,
            avatarSize: 64,
            status: bot.needsYouCount > 0 ? 'needs_you' : bot.status,
            fallbackName: bot.name,
            ground: this.palette.app,
            customImageUrl: this.store.botAvatars[`${this.hostId}/${bot.id}`] ?? '',
            palette: this.palette,
            isDark: this.isDark,
            reduceMotion: this.store.reduceMotion,
          });

          Text(bot.name)
            .fontSize(scaledFont(21, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .margin({ top: 14 });

          if (bot.description.length > 0) {
            Text(bot.description)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .textAlign(TextAlign.Center)
              .constraintSize({ maxWidth: 305 })
              .margin({ top: 6 });
          }

          if (bot.paused) {
            Row({ space: 6 }) {
              KettuIcon({ icon: 'pause', iconSize: 13, tint: this.palette.ink3 });
              Text(botStrings(this.strings.language).pausedBanner)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .backgroundColor(this.palette.subtle)
            .borderRadius(999)
            .margin({ top: 12 });
          }

          // 3 starter suggestions
          Column({ space: 7 }) {
            ForEach(
              botStarterSuggestions(bot, this.hostName(), botActiveChannels(bot, this.store.botChannels), this.strings.language),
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
                .opacity(!this.sendingFirst && this.hostConnected() ? 1 : 0.45)
                .onClick((): void => {
                  if (!this.sendingFirst && this.hostConnected()) {
                    void this.sendFirstMessage(item.text);
                  }
                });
              },
              (item: BotStarterSuggestion): string => item.text,
            );
          }
          .width('100%')
          .padding({ left: 24, right: 24, top: 20, bottom: 24 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center);
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off);

      // Bottom area: approval dock or first-message composer
      if (this.shouldShowApprovalDock()) {
        Column() {
          BotWorkApprovalDock({
            store: this.store,
            items: this.waitingWorkItems(),
            palette: this.palette,
            lang: this.strings.language,
            isDark: this.isDark,
            onOpenSession: (fid: string): void => this.onOpenSession(fid),
            onReplyInstead: (): void => { this.messageInstead = true; },
          });
        }
        .padding({ left: 8, right: 8, bottom: 8 });
      } else {
        this.FirstComposer(bot);
      }
    }
    .layoutWeight(1)
    .width('100%');
  }

  @Builder
  private FirstComposer(bot: BotView) {
    Column({ space: 6 }) {
      if (this.sendError.length > 0) {
        Text(this.sendError)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.palette.danger)
          .padding({ left: 18, right: 18 })
          .width('100%');
      }

      if (this.activeWorkRequest() !== undefined) {
        Column() {
          BotLiveWorkStrip({
            request: this.activeWorkRequest()!,
            palette: this.palette,
            lang: this.strings.language,
            textSizeIndex: this.store.textSizeIndex,
            onTap: (): void => this.openActiveWork(),
          });
        }
        .padding({ left: 12, right: 12 });
      }

      Column({ space: 0 }) {
        Column({ space: 10 }) {
          if (this.hostConnected()) {
            TextArea({
              placeholder: botStrings(this.strings.language).messagePlaceholder.replace('{name}',
                bot.handle.length > 0 ? `${bot.name} (@${bot.handle})` : bot.name),
              text: this.firstDraft,
            })
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(Color.Transparent)
              .padding({ left: 4, right: 4, top: 2, bottom: 2 })
              .constraintSize({ minHeight: 42, maxHeight: 120 })
              .onChange((v: string): void => { this.firstDraft = v; });
          } else {
            Text(botStrings(this.strings.language).youCanSendWhenBack.replace('{host}', this.hostName()))
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontColor(this.palette.faint)
              .padding({ left: 4, right: 4, top: 8, bottom: 8 })
              .width('100%');
          }

          Row({ space: 6 }) {
            // Plus actions menu
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'plus', iconSize: 18, tint: this.palette.ink });
            }
            .width(34)
            .height(34)
            .borderRadius(17)
            .backgroundColor(this.palette.subtle)
            .opacity(this.hostConnected() ? 1 : 0.38)
            .bindMenu(this.FirstPlusMenu);

            // Quick dispatch chip
            Row({ space: 5 }) {
              KettuIcon({ icon: 'bolt', iconSize: 14, tint: this.palette.ink });
              Text(botStrings(this.strings.language).dispatch)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
            .height(34)
            .padding({ left: 10, right: 10 })
            .backgroundColor(this.palette.subtle)
            .borderRadius(17)
            .opacity(this.hostConnected() ? 1 : 0.38)
            .onClick((): void => {
              if (this.hostConnected()) this.quickDispatchOpen = true;
            });

            Blank();

            // Model chip
            Row({ space: 4 }) {
              Text(this.firstModelLabel(bot))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 });
            }
            .height(34)
            .constraintSize({ maxWidth: 130 })
            .padding({ left: 10, right: 8 })
            .borderRadius(17)
            .border({ width: 0.5, color: this.palette.line })
            .opacity(this.hostConnected() ? 1 : 0.38)
            .bindMenu(this.FirstModelMenu);

            // Send button
            Stack({ alignContent: Alignment.Center }) {
              if (this.sendingFirst) {
                TurnDots({ phase: 'chase', color: this.palette.onFill, dotGridSize: 16, reduceMotion: this.store.reduceMotion });
              } else {
                KettuIcon({
                  icon: 'send-up',
                  iconSize: 16,
                  tint: (this.firstDraft.trim().length > 0 && this.hostConnected()) ? this.palette.onFill : this.palette.ink3,
                });
              }
            }
            .width(34)
            .height(34)
            .borderRadius(17)
            .backgroundColor((this.firstDraft.trim().length > 0 && this.hostConnected()) ? this.palette.inkFill : this.palette.subtle)
            .onClick((): void => {
              if (this.firstDraft.trim().length > 0 && !this.sendingFirst && this.hostConnected()) {
                void this.sendFirstMessage(this.firstDraft);
              }
            });
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);
        }
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .backgroundColor(this.palette.composerCard)
        .borderRadius(22)
        .border({ width: 0.5, color: this.palette.line });

        // Tray row: Host + Managed projects button
        Row({ space: 10 }) {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'computer', iconSize: 13, tint: this.palette.ink3 });
            Text(this.hostName())
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }

          Row({ space: 5 }) {
            KettuIcon({ icon: 'folder', iconSize: 13, tint: this.palette.folder });
            Text(botProjectsChipLabel(bot, this.strings.language))
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .maxLines(1);
            KettuIcon({ icon: 'chevron-down', iconSize: 10, tint: this.palette.ink3 });
          }
          .opacity(this.hostConnected() ? 1 : 0.45)
          .onClick((): void => {
            if (this.hostConnected()) this.projectsOpen = true;
          });

          Blank();
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 7, bottom: 7 });
      }
      .padding({ left: 8, right: 8, top: 4, bottom: 6 })
      .backgroundColor(this.palette.tray)
      .borderRadius({ topLeft: 24, topRight: 24 });
    }
    .width('100%');
  }

  @Builder
  private WorkbenchSheetBuilder() {
    if (this.liveBot() !== undefined) {
      BotWorkbenchSheet({
        store: this.store,
        hostId: this.hostId,
        bot: this.liveBot()!,
        initialTab: this.workbenchTab,
        palette: this.palette,
        strings: this.strings,
        isDark: this.isDark,
        onClose: (): void => { this.workbenchOpen = false; },
        onOpenSession: (fid: string): void => this.onOpenSession(fid),
        onDeleted: (): void => this.onBack(),
        onResetMain: (updated: BotView): void => {
          this.activeSessionId = updated.mainSessionId ?? '';
          if (this.activeSessionId.length > 0) {
            void this.store.openSession(`${this.hostId}/${this.activeSessionId}`);
          } else {
            this.store.closeSession();
          }
        },
      });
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
        lang: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => { this.quickDispatchOpen = false; },
        onDispatched: (req: BotRequest): void => {
          const place = req.projectName.length > 0 ? req.projectName : req.targetHostName;
          const msg = req.status === 'queued'
            ? (this.strings.language === 'zh-CN' ? `已排队：${place}` : `Queued for ${place}`)
            : (this.strings.language === 'zh-CN' ? `已派发到 ${place}` : `Dispatched to ${place}`);
          this.getUIContext().getPromptAction().showToast({ message: msg });
        },
      });
    }
  }

  @Builder
  private ProjectsSheetBuilder() {
    if (this.liveBot() !== undefined) {
      BotProjectsSheet({
        store: this.store,
        hostId: this.hostId,
        bot: this.liveBot()!,
        allowMention: true,
        palette: this.palette,
        lang: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => { this.projectsOpen = false; },
        onMentionProject: (projectName: string): void => this.insertProjectMention(projectName),
      });
    }
  }

  @Builder
  private EditorSheetBuilder() {
    if (this.liveBot() !== undefined) {
      BotEditorSheet({
        store: this.store,
        initialHostId: this.hostId,
        editingBot: this.liveBot()!,
        palette: this.palette,
        lang: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => { this.editorOpen = false; },
      });
    }
  }

  build() {
    Column({ space: 0 }) {
      if (this.liveBot() === undefined) {
        Row() {
          if (this.showBackButton) {
            Button() {
              KettuIcon({ icon: 'back', iconSize: 22, tint: this.palette.ink });
            }
            .type(ButtonType.Circle)
            .width(40)
            .height(40)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.onBack());
          }
          Blank();
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8 });

        Column({ space: 8 }) {
          KettuIcon({ icon: 'bot', iconSize: 36, tint: this.palette.ink3 });
          Text(botStrings(this.strings.language).botNotFound)
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(botStrings(this.strings.language).botNotFoundBody)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .textAlign(TextAlign.Center);
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else {
        this.NavBar(this.liveBot()!);

        if (this.resolvedMainSessionId().length > 0) {
          Stack({ alignContent: Alignment.Bottom }) {
            Column({ space: 0 }) {
              SessionDetailPage({
                store: this.store,
                sessionId: this.resolvedMainSessionId(),
                palette: this.palette,
                strings: this.strings,
                showBackButton: false,
                hideHeader: true,
                hideComposer: this.shouldShowApprovalDock(),
                isDark: this.isDark,
                topInset: this.topInset,
                onOpenSession: (fid: string): void => this.onOpenSession(fid),
                onOpenBot: (hId: string, bId: string): void => this.onOpenBot(hId, bId),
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
                  lang: this.strings.language,
                  isDark: this.isDark,
                  onOpenSession: (fid: string): void => this.onOpenSession(fid),
                  onReplyInstead: (): void => { this.messageInstead = true; },
                });
              }
              .padding({ left: 8, right: 8, bottom: 8 });
            } else if (this.activeWorkRequest() !== undefined) {
              Column() {
                BotLiveWorkStrip({
                  request: this.activeWorkRequest()!,
                  palette: this.palette,
                  lang: this.strings.language,
                  textSizeIndex: this.store.textSizeIndex,
                  onTap: (): void => this.openActiveWork(),
                });
              }
              .padding({ left: 12, right: 12, bottom: 132 })
              .hitTestBehavior(HitTestMode.Transparent);
            }
          }
          .layoutWeight(1)
          .width('100%');
        } else {
          this.EmptyMainChat(this.liveBot()!);
        }
      }

      // Separate zero-size sheet anchors: ArkUI overwrites earlier .bindSheet() calls on the same node.
      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.workbenchOpen, this.WorkbenchSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });
      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.quickDispatchOpen, this.QuickDispatchSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });
      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.projectsOpen, this.ProjectsSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });
      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.editorOpen, this.EditorSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
