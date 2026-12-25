// Native quick-dispatch sheet for launching a scoped Bot work session on the Home Host
// or any authorized paired remote computer — 1:1 port of Kettu for iOS BotQuickDispatchSheet.swift.

import { LengthMetrics } from '@kit.ArkUI';
import {
  authorizedBotTargets,
  botPermissionCapInfo,
  botTargetId,
  compactBotPath,
  derivedBotTaskTitle,
  modelNameOnly,
  normalizeBotHostId,
  normalizeBotProjectPath,
  unassignedRemoteBotHosts,
} from '@kettu/kit';
import type {
  BotDispatchParams,
  BotHostAgent,
  BotHostProject,
  BotHostTarget,
  BotPermissionCapInfo,
  BotRequest,
  BotView,
  ModelWords,
  NamedModelChoice,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { botPauseActionKey } from '../state/BotActionFeedback';
import { friendlyErrorWords } from '../state/ErrorWords';
import type { LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import {
  botPermissionDetail,
  botPermissionTitle,
  botPlural,
  botStrings,
} from '../theme/BotStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { BotAvatarView } from './BotAvatarView';
import { BotMiniTag } from './BotBadges';
import { BotEditorSheet } from './BotEditorSheet';
import { BotProjectsSheet } from './BotProjectsSheet';
import { ModelMenuItem, ModelNameLine } from './ComposerParts';
import { KettuButton } from './KettuControls';
import { ChoiceMenu } from './ChoiceMenu';
import type { ChoiceMenuItem } from './ChoiceMenu';
import { KettuIcon } from './KettuIcon';
import { ToastOverlay } from './ToastOverlay';

@Component
export struct BotQuickDispatchSheet {
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop bot: BotView;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State selectedHostKey: string = '__self__';
  @State selectedProjectPath: string = '';
  @State taskTitle: string = '';
  @State taskPrompt: string = '';
  @State customAgentId: string = '';
  @State customModel: string = '';
  @State useWorktree: boolean = false;
  @State refreshingTargets: boolean = false;
  @State projectsSheetOpen: boolean = false;
  @State editorSheetOpen: boolean = false;
  @State submitting: boolean = false;
  @State retrying: boolean = false;
  @State errorMessage: string = '';
  @State failedRequest: BotRequest | undefined = undefined;
  @State queuedOfflineRequest: BotRequest | undefined = undefined;
  onClose: () => void = () => {};
  onDispatched: (request: BotRequest) => void = () => {};

  aboutToAppear(): void {
    this.syncDefaultSelection(false);
    void this.loadInitialTargets();
  }

  private async loadInitialTargets(): Promise<void> {
    if (!this.store.isHostConnected(this.hostId)) return;
    this.refreshingTargets = true;
    await this.store.refreshBotTargets(this.hostId);
    this.refreshingTargets = false;
    this.syncDefaultSelection(true);
  }

  private liveBot(): BotView {
    return this.store.botById(this.hostId, this.bot.id) ?? this.bot;
  }

  private homeHostName(): string {
    return this.store.hostById(this.hostId)?.name ?? this.hostId;
  }

  private capInfo(): BotPermissionCapInfo {
    return botPermissionCapInfo(this.liveBot());
  }

  private allTargets(): BotHostTarget[] {
    const h = this.store.hostById(this.hostId);
    return h !== undefined ? this.store.discoveredTargetsForHost(h) : [];
  }

  private authorizedTargets(): BotHostTarget[] {
    return authorizedBotTargets(this.liveBot(), this.allTargets(), this.hostId);
  }

  private unassignedRemotes(): BotHostTarget[] {
    return unassignedRemoteBotHosts(this.liveBot(), this.allTargets(), this.hostId);
  }

  private authorizedRemotes(): BotHostTarget[] {
    return this.authorizedTargets().filter((t: BotHostTarget): boolean => !t.isSelf);
  }

  private selectedHost(): BotHostTarget | undefined {
    const list = this.authorizedTargets();
    return list.find((t: BotHostTarget): boolean => botTargetId(t) === this.selectedHostKey) ?? list[0];
  }

  private availableProjects(): BotHostProject[] {
    return this.selectedHost()?.projects ?? [];
  }

  private selectedProject(): BotHostProject | undefined {
    const list = this.availableProjects();
    return list.find((p: BotHostProject): boolean => p.path === this.selectedProjectPath) ?? list[0];
  }

  private hasAnyAuthorizedProject(): boolean {
    return this.authorizedTargets().some((t: BotHostTarget): boolean => t.projects.length > 0);
  }

  private targetIsOffline(): boolean {
    const sh = this.selectedHost();
    return sh !== undefined && !sh.isSelf && !sh.online;
  }

  private effectiveTitle(): string {
    return derivedBotTaskTitle(this.taskTitle, this.taskPrompt);
  }

  private canSubmit(): boolean {
    return this.store.isHostConnected(this.hostId) &&
      this.capInfo().canDispatch &&
      this.selectedHost() !== undefined &&
      this.selectedProject() !== undefined &&
      this.taskPrompt.trim().length > 0 &&
      this.effectiveTitle().length > 0 &&
      !this.submitting &&
      !this.retrying;
  }

  private targetAgents(): BotHostAgent[] {
    const sh = this.selectedHost();
    if (sh === undefined) return [];
    if (sh.agents.length > 0) {
      const ready = sh.agents.filter((a: BotHostAgent): boolean => a.ready);
      return ready.length > 0 ? ready : sh.agents;
    }
    const lookupHostId = sh.isSelf ? this.hostId : (sh.hostId ?? this.hostId);
    const list: LiveAgent[] = this.store.hostAgentsByHost[lookupHostId] ?? [];
    return list.map((a: LiveAgent): BotHostAgent => ({ id: a.id, name: a.name, ready: true, mcp: true }));
  }

  private resolvedModelHostId(): string {
    const sh = this.selectedHost();
    if (sh === undefined || sh.isSelf) return this.hostId;
    return sh.hostId ?? this.hostId;
  }

  private selectionWords(): ModelWords {
    const bot = this.liveBot();
    if (this.customAgentId.length === 0) {
      return bot.model !== undefined && bot.model.length > 0
        ? this.store.modelWordsFor(this.resolvedModelHostId(), bot.agentId, bot.model)
        : modelNameOnly(this.store.agentNameForHost(this.hostId, bot.agentId));
    }
    if (this.customModel.length > 0) {
      return this.store.modelWordsFor(this.resolvedModelHostId(), this.customAgentId, this.customModel);
    }
    return modelNameOnly(this.pickedAgentName());
  }

  private pickedAgentName(): string {
    return this.targetAgents().find((agent: BotHostAgent): boolean => agent.id === this.customAgentId)?.name ??
      this.store.agentNameForHost(this.resolvedModelHostId(), this.customAgentId);
  }

  private syncDefaultSelection(preserveCurrent: boolean): void {
    const auth = this.authorizedTargets();
    if (auth.length === 0) {
      this.selectedHostKey = '__self__';
      this.selectedProjectPath = '';
      return;
    }
    if (preserveCurrent) {
      const current = auth.find((t: BotHostTarget): boolean => botTargetId(t) === this.selectedHostKey);
      if (current !== undefined) {
        if (!current.projects.some((p: BotHostProject): boolean => p.path === this.selectedProjectPath)) {
          this.selectedProjectPath = current.projects[0]?.path ?? '';
        }
        return;
      }
    }
    const lb = this.liveBot();
    if (lb.targets.length > 0) {
      const firstRef = lb.targets[0];
      const refHostKey = normalizeBotHostId(firstRef.hostId, this.hostId) ?? '__self__';
      const matchedHost = auth.find((t: BotHostTarget): boolean => botTargetId(t) === refHostKey);
      if (matchedHost !== undefined) {
        const normRef = normalizeBotProjectPath(firstRef.projectPath, matchedHost.platform);
        const matchedProj = matchedHost.projects.find((p: BotHostProject): boolean =>
          normalizeBotProjectPath(p.path, matchedHost.platform) === normRef);
        if (matchedProj !== undefined) {
          this.selectedHostKey = botTargetId(matchedHost);
          this.selectedProjectPath = matchedProj.path;
          return;
        }
      }
    }
    const firstWithProjects = auth.find((t: BotHostTarget): boolean => t.projects.length > 0) ?? auth[0];
    this.selectedHostKey = botTargetId(firstWithProjects);
    this.selectedProjectPath = firstWithProjects.projects[0]?.path ?? '';
  }

  private selectHost(target: BotHostTarget): void {
    this.selectedHostKey = botTargetId(target);
    if (!target.projects.some((p: BotHostProject): boolean => p.path === this.selectedProjectPath)) {
      this.selectedProjectPath = target.projects[0]?.path ?? '';
    }
    this.customAgentId = '';
    this.customModel = '';
    this.errorMessage = '';
    this.failedRequest = undefined;
  }

  private computerChipSubtitle(target: BotHostTarget): string {
    const s = botStrings(this.lang);
    if (!target.online) return s.offline;
    if (target.load !== undefined && target.load.workingSessions > 0) {
      return `${target.load.workingSessions} ${s.working}`;
    }
    return botPlural(target.projects.length, 'project', 'projects', this.lang, '个项目');
  }

  private ceilingColor(): string {
    const lvl = this.capInfo().level;
    if (lvl === 'read') return this.palette.info;
    if (lvl === 'edit') return this.palette.primaryInk;
    return this.palette.att;
  }

  private ceilingBg(): string {
    const lvl = this.capInfo().level;
    if (lvl === 'read') return this.palette.infoTint;
    if (lvl === 'edit') return this.palette.primaryBg;
    return this.palette.attTint;
  }

  private handleDispatchResult(request: BotRequest): void {
    if (request.status === 'waiting_host') {
      this.failedRequest = undefined;
      this.errorMessage = '';
      this.queuedOfflineRequest = request;
    } else if (request.status === 'failed') {
      this.queuedOfflineRequest = undefined;
      this.failedRequest = request;
      const reason = (request.error ?? '').trim();
      this.errorMessage = reason.length > 0
        ? friendlyErrorWords(reason, this.lang, botStrings(this.lang).dispatchFailedFallback)
        : botStrings(this.lang).dispatchFailedFallback;
    } else {
      this.onDispatched(request);
      this.onClose();
    }
  }

  private async submit(): Promise<void> {
    const sh = this.selectedHost();
    const sp = this.selectedProject();
    if (sh === undefined || sp === undefined) return;
    const title = this.effectiveTitle();
    const prompt = this.taskPrompt.trim();
    if (title.length === 0 || prompt.length === 0) return;

    const params: BotDispatchParams = {
      botId: this.liveBot().id,
      targetHostId: sh.isSelf ? null : sh.hostId,
      projectPath: sp.path,
      title,
      prompt,
      agentId: this.customAgentId.length > 0 ? this.customAgentId : undefined,
      hasModel: this.customAgentId.length > 0,
      model: this.customAgentId.length > 0 ? (this.customModel.length > 0 ? this.customModel : null) : undefined,
      worktree: this.useWorktree,
    };

    this.submitting = true;
    this.errorMessage = '';
    this.failedRequest = undefined;
    this.queuedOfflineRequest = undefined;
    try {
      const req = await this.store.dispatchBot(this.hostId, params);
      this.handleDispatchResult(req);
    } catch (error) {
      this.errorMessage = friendlyErrorWords(error, this.lang);
    } finally {
      this.submitting = false;
    }
  }

  private async retryRequest(request: BotRequest): Promise<void> {
    this.retrying = true;
    this.errorMessage = '';
    try {
      const updated = await this.store.retryBotRequest(this.hostId, request.id);
      this.handleDispatchResult(updated);
    } catch (error) {
      this.errorMessage = friendlyErrorWords(error, this.lang);
    } finally {
      this.retrying = false;
    }
  }

  private projectPickerMenuItems(): ChoiceMenuItem[] {
    const activePath = this.selectedProject()?.path;
    return this.availableProjects().map((p: BotHostProject): ChoiceMenuItem => ({
      key: `proj-${p.path}`,
      label: p.name,
      selected: p.path === activePath,
      action: (): void => { this.selectedProjectPath = p.path; },
    }));
  }

  @Builder
  private ProjectPickerMenu() {
    ChoiceMenu({ items: this.projectPickerMenuItems(), lang: this.lang });
  }

  @Builder
  private AgentPickerMenu() {
    Menu() {
      MenuItem(ModelMenuItem('', modelNameOnly(botStrings(this.lang).useBotDefault),
        this.customAgentId.length === 0, this.palette))
        .onClick((): void => {
          this.customAgentId = '';
          this.customModel = '';
        });
      ForEach(this.targetAgents(), (agent: BotHostAgent) => {
        MenuItem(ModelMenuItem('', modelNameOnly(`${agent.name} (${botStrings(this.lang).agentDefault})`),
          this.customAgentId === agent.id && this.customModel.length === 0, this.palette))
          .onClick((): void => {
            this.customAgentId = agent.id;
            this.customModel = '';
          });
        ForEach(this.store.startModelWords(this.resolvedModelHostId(), agent.id), (c: NamedModelChoice) => {
          MenuItem(ModelMenuItem(agent.name, c.words, this.customAgentId === agent.id && this.customModel === c.value, this.palette))
            .onClick((): void => {
              this.customAgentId = agent.id;
              this.customModel = c.value;
            });
        }, (c: NamedModelChoice): string => `${agent.id}::${c.value}`);
      }, (a: BotHostAgent): string => a.id);
    }
  }

  @Builder
  private ProjectsSheetBuilder() {
    BotProjectsSheet({
      store: this.store,
      hostId: this.hostId,
      bot: this.liveBot(),
      allowMention: false,
      palette: this.palette,
      lang: this.lang,
      isDark: this.isDark,
      onClose: (): void => {
        this.projectsSheetOpen = false;
        void this.loadInitialTargets();
      },
    });
  }

  @Builder
  private EditorSheetBuilder() {
    BotEditorSheet({
      store: this.store,
      initialHostId: this.hostId,
      editingBot: this.liveBot(),
      palette: this.palette,
      lang: this.lang,
      isDark: this.isDark,
      onClose: (): void => { this.editorSheetOpen = false; },
    });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column({ space: 0 }) {
        // Header
      Row({ space: 11 }) {
        BotAvatarView({
          avatar: this.liveBot().avatar,
          avatarSize: 38,
          status: this.liveBot().needsYouCount > 0 ? 'needs_you' : this.liveBot().status,
          fallbackName: this.liveBot().name,
          ground: this.palette.desk,
          customImageUrl: this.store.botAvatarUrl(this.hostId, this.liveBot().id),
          palette: this.palette,
          isDark: this.isDark,
          reduceMotion: this.store.reduceMotion,
        });

        Column({ space: 1.5 }) {
          Text(botStrings(this.lang).quickDispatch)
            .fontSize(scaledFont(17, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(`${this.liveBot().name}${this.liveBot().handle.length > 0 ? ` · @${this.liveBot().handle}` : ''} · ${this.homeHostName()}`)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink2 });
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => this.onClose());
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 16, bottom: 12 });

      Scroll() {
        Column({ space: 0 }) {
          // Blocker banner (paused or daily limit)
          if (this.capInfo().dispatchBlocker !== null) {
            Row({ space: 10 }) {
              KettuIcon({
                icon: this.capInfo().dispatchBlocker!.kind === 'paused' ? 'pause' : 'alert',
                iconSize: 15,
                tint: this.palette.warning,
              });
              Column({ space: 2 }) {
                Text(this.capInfo().dispatchBlocker!.kind === 'paused'
                  ? botStrings(this.lang).botIsPaused : botStrings(this.lang).dailyLimitReached)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(this.capInfo().dispatchBlocker!.kind === 'paused'
                  ? botStrings(this.lang).botIsPausedBody
                  : botStrings(this.lang).dailyLimitReachedBody
                    .replace('{used}', `${this.capInfo().todayCount}`)
                    .replace('{limit}', `${this.capInfo().dispatchBlocker!.limit ?? this.capInfo().maxDaily ?? 0}`))
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);

              if (this.capInfo().dispatchBlocker!.kind === 'paused') {
                Text(botStrings(this.lang).resume)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .backgroundColor(this.palette.primaryBg)
                  .borderRadius(9)
                  .enabled(this.store.isHostConnected(this.hostId) &&
                    !this.store.isBotActionBusy(botPauseActionKey(this.hostId, this.liveBot().id)))
                  .opacity(this.store.isHostConnected(this.hostId) &&
                    !this.store.isBotActionBusy(botPauseActionKey(this.hostId, this.liveBot().id)) ? 1 : 0.45)
                  .onClick((): void => {
                    if (this.store.isHostConnected(this.hostId)) {
                      void this.store.toggleBotPausedAction(this.hostId, this.liveBot().id, false, this.lang);
                    }
                  });
              }
            }
            .width('calc(100% - 32vp)')
            .padding({ left: 13, right: 13, top: 11, bottom: 11 })
            .backgroundColor(this.palette.warningTint)
            .borderRadius(15)
            .margin({ left: 16, right: 16, top: 4 });
          }

          // Queued offline result card
          if (this.queuedOfflineRequest !== undefined) {
            Column({ space: 8 }) {
              Row({ space: 7 }) {
                KettuIcon({ icon: 'wifi-off', iconSize: 14, tint: this.palette.warning });
                Text(botStrings(this.lang).queuedUntilOnline.replace('{host}',
                  this.queuedOfflineRequest.targetHostName.length > 0
                    ? this.queuedOfflineRequest.targetHostName : this.homeHostName()))
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.warning);
              }
              Text(this.queuedOfflineRequest.summary ?? (this.lang === 'zh-CN'
                ? `已保存在 ${this.homeHostName()}，目标电脑上线后即可派发。`
                : `Saved locally on ${this.homeHostName()}. Dispatch once the computer is back online.`))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2);
              Row({ space: 8 }) {
                Text(this.retrying ? '...' : botStrings(this.lang).retryNow)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .backgroundColor(this.palette.card)
                  .borderRadius(9)
                  .onClick((): void => {
                    if (!this.retrying && this.queuedOfflineRequest !== undefined) {
                      void this.retryRequest(this.queuedOfflineRequest);
                    }
                  });
                Text(botStrings(this.lang).done)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .onClick((): void => this.onClose());
              }
            }
            .width('calc(100% - 32vp)')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 13, right: 13, top: 11, bottom: 11 })
            .backgroundColor(this.palette.warningTint)
            .borderRadius(15)
            .margin({ left: 16, right: 16, top: 10 });
          }

          // Section 1: Target computer & project
          Row() {
            Text(botStrings(this.lang).targetComputerAndProject)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);
            Blank();
            Text(botStrings(this.lang).manage)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .onClick((): void => { this.projectsSheetOpen = true; });
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 14, bottom: 6 });

          if (!this.hasAnyAuthorizedProject()) {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'folder', iconSize: 16, tint: this.palette.ink3 });
                Text(this.refreshingTargets
                  ? botStrings(this.lang).loadingAuthorizedProjects
                  : botStrings(this.lang).noAuthorizedProjects)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
              }
              Text(botStrings(this.lang).noAuthorizedProjectsBody)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Text(botStrings(this.lang).manageAuthorizedProjects)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(9)
                .onClick((): void => { this.projectsSheetOpen = true; });
            }
            .width('calc(100% - 32vp)')
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(18)
            .border({ width: 0.5, color: this.palette.line })
            .margin({ left: 16, right: 16 });
          } else {
            Column({ space: 0 }) {
              // Computer chips (Flex wrap so taps always work reliably)
              Column({ space: 8 }) {
                Row() {
                  Text(botStrings(this.lang).computer)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink3);
                  Blank();
                  if (this.selectedHost() !== undefined) {
                    Row({ space: 5 }) {
                      Column()
                        .width(6)
                        .height(6)
                        .borderRadius(3)
                        .backgroundColor(this.selectedHost()!.online ? this.palette.online : this.palette.warning);
                      Text(this.selectedHost()!.online
                        ? botStrings(this.lang).online : botStrings(this.lang).offlineQueuesLocally)
                        .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.selectedHost()!.online ? this.palette.success : this.palette.warning);
                    }
                  }
                }
                .width('100%');

                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.authorizedTargets(), (target: BotHostTarget) => {
                    Row({ space: 7 }) {
                      KettuIcon({
                        icon: target.platform.toLowerCase().includes('linux') ? 'server' : 'computer',
                        iconSize: 13.5,
                        tint: botTargetId(target) === botTargetId(this.selectedHost()!) ? this.palette.primaryInk : this.palette.ink2,
                      });
                      Column({ space: 1 }) {
                        Row({ space: 4 }) {
                          Text(target.name)
                            .fontSize(scaledFont(13, this.store.textSizeIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(botTargetId(target) === botTargetId(this.selectedHost()!) ? this.palette.primaryInk : this.palette.ink)
                            .maxLines(1);
                          if (target.isSelf) {
                            BotMiniTag({
                              text: botStrings(this.lang).homeBadge,
                              palette: this.palette,
                              textSizeIndex: this.store.textSizeIndex,
                            });
                          }
                        }
                        Row({ space: 4 }) {
                          Column()
                            .width(5.5)
                            .height(5.5)
                            .borderRadius(3)
                            .backgroundColor(target.online ? this.palette.online : this.palette.warning);
                          Text(this.computerChipSubtitle(target))
                            .fontSize(scaledFont(11, this.store.textSizeIndex))
                            .fontColor(target.online ? this.palette.ink3 : this.palette.warning)
                            .maxLines(1);
                        }
                      }
                      .alignItems(HorizontalAlign.Start);
                    }
                    .padding({ left: 11, right: 11, top: 8, bottom: 8 })
                    .backgroundColor(botTargetId(target) === botTargetId(this.selectedHost()!)
                      ? this.palette.controlTint : this.palette.subtle)
                    .borderRadius(12)
                    .border({
                      width: botTargetId(target) === botTargetId(this.selectedHost()!) ? 1.5 : 0.5,
                      color: botTargetId(target) === botTargetId(this.selectedHost()!) ? this.palette.control : this.palette.line,
                    })
                    .margin({ right: 8, bottom: 8 })
                    .onClick((): void => this.selectHost(target));
                  }, (t: BotHostTarget): string => botTargetId(t));
                }
                .width('100%');
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 6 });

              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

              // Project row
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  Text(botStrings(this.lang).project)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink3);
                  if (this.selectedProject() !== undefined) {
                    Text(this.selectedProject()!.name)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                    Text(compactBotPath(this.selectedProject()!.path))
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                  } else {
                    Text(botStrings(this.lang).noProjectsAuthorized)
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start);

                if (this.availableProjects().length > 1) {
                  Row({ space: 4 }) {
                    Text(botStrings(this.lang).change)
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.primaryInk);
                    KettuIcon({ icon: 'up-down', iconSize: 11, tint: this.palette.primaryInk });
                  }
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .backgroundColor(this.palette.primaryBg)
                  .borderRadius(9)
                  .bindMenu(this.ProjectPickerMenu);
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 });
            }
            .backgroundColor(this.palette.card)
            .borderRadius(18)
            .border({ width: 0.5, color: this.palette.line })
            .margin({ left: 16, right: 16 });

            if (this.targetIsOffline() && this.selectedHost() !== undefined) {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'wifi-off', iconSize: 13.5, tint: this.palette.warning });
                Text(this.lang === 'zh-CN'
                  ? `${this.selectedHost()!.name} 当前离线。任务将暂存在 ${this.homeHostName()}，上线后自动或手动派发。`
                  : `${this.selectedHost()!.name} is offline. This dispatch will queue locally on ${this.homeHostName()} until it comes back online.`)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.warning)
                  .layoutWeight(1);
              }
              .width('calc(100% - 32vp)')
              .padding({ left: 12, right: 12, top: 9, bottom: 9 })
              .backgroundColor(this.palette.warningTint)
              .borderRadius(13)
              .margin({ left: 16, right: 16, top: 8 });
            }

            if (this.authorizedRemotes().length === 0) {
              Row({ space: 8 }) {
                Text(this.unassignedRemotes().length > 0
                  ? botStrings(this.lang).pairedRemoteNotAuthorized.replace('{names}',
                    this.unassignedRemotes().slice(0, 2).map((h: BotHostTarget): string => h.name).join(', '))
                  : botStrings(this.lang).noRemoteAuthorized)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .layoutWeight(1);
                Text(botStrings(this.lang).authorize)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk)
                  .onClick((): void => { this.projectsSheetOpen = true; });
              }
              .width('100%')
              .padding({ left: 20, right: 20, top: 8 });
            }
          }

          // Section 2: Permission ceiling
          Row() {
            Text(botStrings(this.lang).permissionCeiling)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);
            Blank();
            Text(botStrings(this.lang).editBot)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .opacity(this.store.isHostConnected(this.hostId) ? 1 : 0.45)
              .onClick((): void => {
                if (this.store.isHostConnected(this.hostId)) this.editorSheetOpen = true;
              });
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 14, bottom: 6 });

          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'shield-check', iconSize: 15, tint: this.ceilingColor() });
              }
              .width(28)
              .height(28)
              .borderRadius(8)
              .backgroundColor(this.ceilingBg());

              Column({ space: 1.5 }) {
                Text(botPermissionTitle(this.capInfo().level, this.lang))
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(botPermissionDetail(this.capInfo().level, this.lang))
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);
            }
            .width('100%');

            Flex({ wrap: FlexWrap.Wrap }) {
              Row() {
                BotMiniTag({
                  text: this.capInfo().webAllowed ? botStrings(this.lang).webAccessOn : botStrings(this.lang).webAccessOff,
                  palette: this.palette,
                  textSizeIndex: this.store.textSizeIndex,
                });
              }.margin({ right: 6, bottom: 6 });
              // 仅在用户主动设置了对应可选防跑飞限额时才展示限额标签
              if (this.capInfo().maxConcurrent !== null) {
                Row() {
                  BotMiniTag({
                    text: this.lang === 'zh-CN'
                      ? `最多 ${this.capInfo().maxConcurrent} 并发`
                      : `Max ${this.capInfo().maxConcurrent} concurrent`,
                    palette: this.palette,
                    textSizeIndex: this.store.textSizeIndex,
                  });
                }.margin({ right: 6, bottom: 6 });
              }
              if (this.capInfo().maxDaily !== null) {
                Row() {
                  BotMiniTag({
                    text: this.lang === 'zh-CN'
                      ? `今日 ${this.capInfo().todayCount}/${this.capInfo().maxDaily}`
                      : `${this.capInfo().todayCount}/${this.capInfo().maxDaily} today`,
                    palette: this.palette,
                    textSizeIndex: this.store.textSizeIndex,
                  });
                }.margin({ right: 6, bottom: 6 });
              }
              if (this.capInfo().timeLimitMinutes !== null) {
                Row() {
                  BotMiniTag({
                    text: this.lang === 'zh-CN'
                      ? `限时 ${this.capInfo().timeLimitMinutes} 分钟`
                      : `${this.capInfo().timeLimitMinutes}m limit`,
                    palette: this.palette,
                    textSizeIndex: this.store.textSizeIndex,
                  });
                }.margin({ bottom: 6 });
              }
            }
            .width('100%');

            Text(botStrings(this.lang).approvalsStayInKettu)
              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
              .fontColor(this.palette.faint);
          }
          .width('calc(100% - 32vp)')
          .alignItems(HorizontalAlign.Start)
          .padding(14)
          .backgroundColor(this.palette.card)
          .borderRadius(18)
          .border({ width: 0.5, color: this.palette.line })
          .margin({ left: 16, right: 16 });

          // Section 3: Task & instructions
          Text(botStrings(this.lang).task)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .padding({ left: 20, right: 20, top: 14, bottom: 6 })
            .width('100%');

          Column({ space: 0 }) {
            Column({ space: 4 }) {
              Text(botStrings(this.lang).taskTitleOptional)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              TextInput({ placeholder: botStrings(this.lang).taskTitlePlaceholder, text: this.taskTitle })
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .placeholderColor(this.palette.faint)
                .backgroundColor(Color.Transparent)
                .padding({ left: 2, right: 2, top: 2, bottom: 2 })
                .onChange((v: string): void => { this.taskTitle = v; });
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 });

            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

            Column({ space: 4 }) {
              Text(botStrings(this.lang).instructions)
                .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              TextArea({ placeholder: botStrings(this.lang).instructionsPlaceholder, text: this.taskPrompt })
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .placeholderColor(this.palette.faint)
                .backgroundColor(Color.Transparent)
                .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                .constraintSize({ minHeight: 72, maxHeight: 160 })
                .onChange((v: string): void => { this.taskPrompt = v; });
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 });
          }
          .width('calc(100% - 32vp)')
          .backgroundColor(this.palette.card)
          .borderRadius(18)
          .border({ width: 0.5, color: this.palette.line })
          .margin({ left: 16, right: 16 });

          // Section 4: Options
          Text(botStrings(this.lang).options)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .padding({ left: 20, right: 20, top: 14, bottom: 6 })
            .width('100%');

          Column({ space: 0 }) {
            Flex({ alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(8) } }) {
              Text(botStrings(this.lang).agentAndModel)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .flexGrow(1)
                .flexShrink(0);
              ModelNameLine({
                agentName: this.customModel.length > 0 ? this.pickedAgentName() : '',
                words: this.selectionWords(),
                note: this.customAgentId.length > 0 ? '' : (this.lang === 'zh-CN' ? 'Bot 默认' : 'Bot default'),
                textSize: scaledFont(13.5, this.store.textSizeIndex),
                nameColor: this.palette.ink2,
                originColor: this.palette.ink3,
              }).flexShrink(1);
              KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint }).flexShrink(0);
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 14, right: 14, top: 11, bottom: 11 })
            .bindMenu(this.AgentPickerMenu);

            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(botStrings(this.lang).isolateWorktree)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink);
                Text(botStrings(this.lang).isolateWorktreeBody)
                  .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);

              Toggle({ type: ToggleType.Switch, isOn: this.useWorktree })
                .selectedColor(this.palette.switchOn)
                .onChange((isOn: boolean): void => { this.useWorktree = isOn; });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 11, bottom: 11 });
          }
          .width('calc(100% - 32vp)')
          .backgroundColor(this.palette.card)
          .borderRadius(18)
          .border({ width: 0.5, color: this.palette.line })
          .margin({ left: 16, right: 16 });

          if (this.errorMessage.length > 0) {
            Column({ space: 8 }) {
              Row({ space: 7 }) {
                KettuIcon({ icon: 'alert', iconSize: 14, tint: this.palette.dangerStrong });
                Text(this.errorMessage)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .layoutWeight(1);
              }
              Text(this.retrying || this.submitting ? '...' : botStrings(this.lang).retry)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.palette.card)
                .borderRadius(9)
                .onClick((): void => {
                  if (this.failedRequest !== undefined) void this.retryRequest(this.failedRequest);
                  else if (this.canSubmit()) void this.submit();
                });
            }
            .width('calc(100% - 32vp)')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 13, right: 13, top: 11, bottom: 11 })
            .backgroundColor(this.palette.dangerTint)
            .borderRadius(15)
            .border({ width: 0.75, color: this.palette.dangerBorder })
            .margin({ left: 16, right: 16, top: 14 });
          }
        }
        .padding({ bottom: 24 });
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off);

      Divider().color(this.palette.line).strokeWidth(0.5);
      Column() {
        if (this.queuedOfflineRequest !== undefined) {
          KettuButton({
            text: botStrings(this.lang).done,
            palette: this.palette,
            textSizeIndex: this.store.textSizeIndex,
            onTap: (): void => this.onClose(),
          });
        } else {
          KettuButton({
            text: this.submitting ? '...' : (this.targetIsOffline()
              ? botStrings(this.lang).queueOffline
              : botStrings(this.lang).dispatchWorkSession),
            icon: this.targetIsOffline() ? 'clock' : 'bolt',
            palette: this.palette,
            textSizeIndex: this.store.textSizeIndex,
            enabledState: this.canSubmit(),
            onTap: (): void => { void this.submit(); },
          });
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 18 });

      // Separate zero-size sheet anchors: ArkUI overwrites earlier .bindSheet() calls on the same node.
      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.projectsSheetOpen, this.ProjectsSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });
      Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.editorSheetOpen, this.EditorSheetBuilder, {
          height: SheetSize.LARGE, dragBar: true, showClose: false, backgroundColor: this.palette.desk,
        });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);

      ToastOverlay({
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        bottomOffset: 84,
        language: this.lang,
      });
    }
    .width('100%')
    .height('100%');
  }
}
