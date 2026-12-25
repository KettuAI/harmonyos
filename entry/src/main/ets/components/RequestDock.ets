// Unified bottom thumb-zone RequestDock replacing ComposerBar while a request waits,
// with liquid-glass material, multi-request pager, countdown timers, Reply instead,
// PlanDock, PublishDock, ReportDock, and standard DockActions —
// ported from Kettu for iOS RequestDock.swift, RequestChoices.swift, McpDocks.swift, and SheetParts.swift.

import {
  AnswerPause,
  askedRequestOf,
  boxAllowStep,
  botGrantLevelsUpTo,
  botTargetAccessRequestedLevel,
  decisionEntryOf,
  dockAllowStep,
  describeFileAccessPath,
  extractPlanSteps,
  inferFileAccessHomeDir,
  isDestructivePermission,
  isNewMarketListing,
  isNewMarketVersion,
  isValidPublisherHandle,
  KETTU_ALLOW_BOT_MCP_OPTION_ID,
  mcpChangeTurnsOn,
  pagerIndex,
  parseMarkdown,
  permissionAllows,
  entryCommandText,
  permissionFitsLine,
  permissionOpenKey,
  permissionRiskOf,
  targetInSight,
  targetSightKey,
  textAllowStep,
  permissionHeadline,
  planBuildOptions,
  planFeedbackOption,
  preferredPlanOptionId,
  projectMcpIsWhole,
  replyStandsBelow,
  AnswerNotShown,
  SecondTap,
} from '@kettu/kit';
import type {
  AllowStep,
  AnswerCheck,
  BotChangeEntry,
  BotGrantLevel,
  BotHostProjectMode,
  BotSshAccessDecision,
  BotTargetAccessDecision,
  ControlAskEntry,
  DecisionAnswerKind,
  DecisionEntry,
  DockEntry,
  DeviceAccessEntry,
  FileAccessEntry,
  HostRequestEntry,
  MarketPublishEntry,
  MarketPublishVisibility,
  McpChangeEntry,
  MemoryWriteEntry,
  OpenRequest,
  PermissionOption,
  PermissionRequest,
  ProblemReportEntry,
  ProjectHooksEntry,
  ProjectMcpEntry,
  RoutineChangeDecision,
  RoutineChangeEntry,
  SettingsChangeEntry,
  SshAccessDecision,
  SshAccessEntry,
  SshExecDecision,
  SshExecEntry,
  SshLeaseDurationMinutes,
  SshRolloutDecision,
  SurfaceAccessEntry,
  SurfaceAccessUploadFile,
  WorkflowSuggestionItem,
} from '@kettu/kit';
import { common } from '@kit.AbilityKit';
import type { AnswerOutcome, AppStore } from '../state/AppStore';
import type { BotActionError } from '../state/BotActionFeedback';
import {
  evaluateAnswerOutcome,
  formatRequestAnswerError,
  isNotFoundAnswerError,
} from '../state/RequestAnswerFeedback';
import { HOST_FOREGROUND_KEY, KEYBOARD_UP_KEY } from '../entryability/EntryAbility';
import { ownAnswers } from '../state/HostSessions';
import type { ThemePalette } from '../theme/Palette';
import { formatCount } from '../state/CountWords';
import type { AppLanguage } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import { botV2Strings } from '../theme/BotV2Strings';
import { formatRequestBytes, permissionOptionLabel, requestStrings } from '../theme/RequestStrings';
import { routineChangeActionHeading } from '../theme/RoutineStrings';
import { sshExecHeading, sshSessionStrings } from '../theme/SshSessionStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { ANSWER_WAIT_OPACITY, showSwitchedTitle } from './AnswerSwitch';
import { DecisionDock, submitDecisionAnswer } from './DecisionCards';
import { DiffBlock } from './DiffBlock';
import { BotGrantLevelPicker } from './BotGrantLevelPicker';
import { KettuIcon } from './KettuIcon';
import { ExpandableCode, PermissionTargetBox } from './PermissionTargetBox';
import { MarkdownText } from './MarkdownText';
import { McpChangeDock, ProjectSettingsDock } from './McpChangeCards';
import { RoutineChangeDock } from './RoutineChangeCards';
import { SshAccessDock, SshExecDock, SshRolloutDock } from './SshSessionCards';
import { TurnDots } from './TurnDots';
import { RequestCountdown } from './RequestCardParts';

interface DockActionSpec {
  id: string;
  label: string;
  icon: string;
  role: 'main' | 'decline' | 'more' | 'extra';
  dangerMain?: boolean;
  destructiveOutline?: boolean;
  tint?: string;
}

/** The action that opens a request to be read whole, never sent to the computer. */
const OPEN_TARGET: string = '__open_target__';

@Component
export struct RequestDock {
  @ObjectLink store: AppStore;
  @Prop sessionId: string = '';
  @Prop hostId: string = '';
  @Prop hostName: string = '';
  @Prop agentName: string = '';
  @Prop folder: string = '';
  @Prop @Watch('onRequestsChanged') requests: OpenRequest[] = [];
  @Prop online: boolean = true;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State activeIndex: number = 0;
  @State busy: boolean = false;
  @State dockError: string = '';
  // PlanDock state
  @State planOptionId: string = '';
  @State planKeepMode: boolean = false;
  @State planFeedback: string = '';
  /** What was opened to be read whole: a permission request, or the commands of another one. */
  @State openedKey: string = '';
  // PublishDock state
  @State pubVisibility: MarketPublishVisibility = 'public';
  @State pubHandle: string = '';
  @State pubNotes: string = '';
  // Bot target access downgrade level state
  @State botGrantLevel: BotGrantLevel = 'read';
  /** The request shown took the place of one handled elsewhere a moment ago; see `AnswerPause`. */
  @State answersWait: boolean = false;
  @State titleOpacity: number = 1;
  @StorageProp(KEYBOARD_UP_KEY) @Watch('onKeyboardChanged') keyboardUp: boolean = false;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onForegroundChanged') hostForeground: boolean = true;
  /** How these requests came to stand here; read once, when the dock comes up. */
  arrival: DockEntry = 'asked';
  private lastRequestId: string = '';
  private lastSessionId: string = '';
  private pause: AnswerPause = new AnswerPause(ownAnswers, (waits: boolean): void => {
    this.answersWait = waits;
    const req = this.current();
    if (waits && !this.pause.isOpening && !this.pause.isRevealing && req !== undefined) {
      showSwitchedTitle(this.getUIContext(), this.headlineFor(req), this.store.reduceMotion,
        (opacity: number): void => { this.titleOpacity = opacity; });
    }
  });
  private secondTap: SecondTap = new SecondTap();
  @Prop hideReplyInstead: boolean = false;
  @Prop inSheet: boolean = false;
  /** When true, omits the outer card chrome so RequestDock sits cleanly inside a parent card. */
  @Prop flat: boolean = false;
  onReplyInstead: () => void = () => {};
  /** Shows a request where it can be answered: its card in the thread, or its session from a panel. */
  onOpenRequest: (entryId: string) => void = () => {};
  /** Asked right before an answer is sent; throws to stop it. */
  check: AnswerCheck | undefined = undefined;
  onAnswered: () => void = () => {};
  onOpenDecisionCompare: (entry: DecisionEntry, selectedOptionId: string) => void = () => {};

  aboutToAppear(): void {
    this.lastSessionId = this.sessionId;
    this.syncActiveRequestState();
    this.pause.setActive(this.hostForeground);
    if (!this.inSheet) {
      this.pause.comeUp(this.arrival, this.keyboardUp);
      this.pauseIfMoved();
    }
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

  private waitsAfterOwnAnswer(req: OpenRequest): boolean {
    return req.kind === 'decision' || req.kind === 'bot_work_request' || req.kind === 'bot_delivery' ||
      req.kind === 'bot_change' || req.kind === 'bot_target_access' || req.kind === 'bot_ssh_access' ||
      req.kind === 'bot_channel_reply';
  }

  private pauseIfMoved(): void {
    if (this.inSheet) return;
    const req = this.current();
    this.pause.show(req === undefined ? undefined : askedRequestOf(this.sessionId, req, this.waitsAfterOwnAnswer(req)));
  }

  onRequestsChanged(): void {
    if (this.requests.length === 0) {
      this.activeIndex = 0;
      this.lastRequestId = '';
      this.pauseIfMoved();
      return;
    }
    if (this.sessionId !== this.lastSessionId) {
      this.lastSessionId = this.sessionId;
      if (!this.inSheet) this.pause.leave();
    }
    this.activeIndex = pagerIndex(
      this.requests.map((r: OpenRequest): string => r.id), this.lastRequestId, this.activeIndex);
    this.syncActiveRequestState();
    this.pauseIfMoved();
  }

  private current(): OpenRequest | undefined {
    if (this.requests.length === 0) return undefined;
    const idx = Math.max(0, Math.min(this.activeIndex, this.requests.length - 1));
    return this.requests[idx];
  }

  private syncActiveRequestState(): void {
    const req = this.current();
    if (req === undefined || req.id === this.lastRequestId) return;
    this.lastRequestId = req.id;
    this.secondTap.show(req.id, Date.now());
    this.dockError = '';
    this.planKeepMode = false;
    this.openedKey = '';
    this.planFeedback = '';
    if (req.kind === 'plan' && req.entry?.permission !== undefined) {
      this.planOptionId = preferredPlanOptionId(req.entry.permission.options);
    }
    if (req.kind === 'publish' && req.entry?.marketPublish !== undefined) {
      const pub = req.entry.marketPublish;
      this.pubVisibility = pub.visibility;
      this.pubHandle = pub.suggestedPublisher ?? '';
      this.pubNotes = pub.notes ?? '';
    }
    if (req.kind === 'bot_target_access' && req.entry?.botTargetAccess !== undefined) {
      this.botGrantLevel = botTargetAccessRequestedLevel(req.entry.botTargetAccess);
    }
  }

  private targetKey(): string {
    const req = this.current();
    if (req === undefined) return '';
    const perm = req.kind === 'permission' ? req.entry?.permission : undefined;
    return `${req.id}\n${perm !== undefined ? permissionOpenKey(perm) : entryCommandText(req.entry)}`;
  }

  private targetOpen(): boolean {
    return this.openedKey.length > 0 && this.openedKey === this.targetKey();
  }

  private setTargetOpen(open: boolean): void {
    const wasOpen = this.targetOpen();
    this.openedKey = open ? this.targetKey() : '';
    if (open && !wasOpen) this.pause.reveal();
  }

  /** What an answer that allows does now. A panel has no card beside it that could be in sight. */
  private allowStep(req: OpenRequest): AllowStep {
    const perm = req.kind === 'permission' ? req.entry?.permission : undefined;
    const open = this.targetOpen();
    const inSight = !this.inSheet && targetInSight(targetSightKey(req.entry));
    if (perm === undefined) return textAllowStep(entryCommandText(req.entry), open, inSight);
    return this.inSheet
      ? boxAllowStep(perm, open, false, this.folder)
      : dockAllowStep(perm, 'line', open, inSight, this.folder);
  }

  private isRefusal(req: OpenRequest, actionId: string): boolean {
    if (req.kind === 'permission') {
      const opt = req.entry?.permission?.options.find((o: PermissionOption): boolean => o.optionId === actionId);
      return opt !== undefined && !permissionAllows(opt.kind);
    }
    return actionId === 'skip' || actionId === 'decline' || actionId === 'deny';
  }

  /**
   * The actions of a request. At the bottom of a session the ones that allow always stand there, and a tap opens
   * what cannot be read. They give way to one that opens the request in a panel, and where it cannot be allowed.
   */
  private standardActions(req: OpenRequest): DockActionSpec[] {
    const actions = this.allActions(req);
    const step = this.allowStep(req);
    if (step === 'now' || (step === 'open' && !this.inSheet)) return actions;
    const left = actions.filter((a: DockActionSpec): boolean => this.isRefusal(req, a.id));
    const s = requestStrings(this.lang);
    if (step === 'elsewhere') {
      left.unshift({ id: OPEN_TARGET, label: s.open, icon: 'eye', role: 'main' });
    } else if (!this.targetOpen() && (step === 'open' || !this.inSheet)) {
      left.unshift({ id: OPEN_TARGET, label: s.targetOpen, icon: 'eye', role: 'main' });
    }
    return left;
  }

  private stepPage(delta: number): void {
    // While requests come up by themselves, a tap on the arrows was meant for the message too.
    if (this.requests.length <= 1 || this.pause.comesUp) return;
    const len = this.requests.length;
    this.activeIndex = (this.activeIndex + delta + len) % len;
    this.syncActiveRequestState();
    this.secondTap.choose(this.lastRequestId);
    this.pause.choose();
    this.pauseIfMoved();
  }

  private iconFor(req: OpenRequest): string {
    switch (req.kind) {
      case 'permission': {
        const k = req.entry?.permission?.toolKind;
        if (k === 'execute') return 'terminal';
        if (k === 'edit' || k === 'move') return 'edit';
        if (k === 'delete') return 'trash';
        if (k === 'read') return 'file';
        if (k === 'fetch') return 'globe';
        return 'sparkles';
      }
      case 'plan': return 'plan';
      case 'mcp_ask': return 'mcp';
      case 'settings': return 'settings';
      case 'surface': {
        const se = req.entry?.surfaceAccess;
        if (se?.browserUpload !== undefined) return 'upload';
        return se?.surface === 'terminal' ? 'terminal' : 'browser';
      }
      case 'file_access': return 'shield';
      case 'device': return 'phone';
      case 'project_mcp': return req.entry?.projectMcp !== undefined && projectMcpIsWhole(req.entry.projectMcp) ? 'folder' : 'mcp';
      case 'mcp_change': return 'mcp';
      case 'bot_change': return 'bot';
      case 'bot_target_access': return 'folder';
      case 'bot_ssh_access': return 'terminal';
      case 'ssh_access': return 'server';
      case 'ssh_exec': return 'terminal';
      case 'ssh_rollout': return req.entry?.sshExec?.canaryResult?.status === 'ok' ? 'check-circle' : 'alert';
      case 'bot_channel_reply': return 'bot';
      case 'bot_work_request': return 'bot';
      case 'bot_delivery': return 'branch';
      case 'project_hooks': return 'terminal';
      case 'memory': return 'brain';
      case 'control': {
        const surf = req.entry?.controlAsk?.surface;
        if (surf === 'browser') return 'browser';
        if (surf === 'device') return 'phone';
        if (surf === 'terminal') return 'terminal';
        return 'laptop';
      }
      case 'host_request': {
        const sub = req.entry?.hostRequest?.subjectKind;
        if (sub === 'site') return 'globe';
        if (sub === 'app') return 'browser';
        return 'laptop';
      }
      case 'publish': return 'marketplace';
      case 'report': return 'bug';
      case 'suggestion': return 'flowchart';
      case 'routine_change': return req.entry?.routineChange?.action === 'delete' ? 'trash' : 'routines';
      case 'decision': return 'layers';
      default: return 'sparkles';
    }
  }

  private headlineFor(req: OpenRequest): string {
    const s = requestStrings(this.lang);
    const bs = botStrings(this.lang);
    switch (req.kind) {
      case 'permission': {
        const perm: PermissionRequest | undefined = req.entry?.permission;
        if (perm === undefined) return '';
        return permissionHeadline(perm, this.folder, this.lang === 'zh-CN');
      }
      case 'plan': {
        const md = req.entry?.permission?.plan?.markdown ?? '';
        const steps = extractPlanSteps(md).length;
        return steps > 0 ? `${s.planReady} · ${s.planSteps.replace('{n}', String(steps))}` : s.planReady;
      }
      case 'mcp_ask': {
        const srv = req.entry?.permission?.elicitation?.server ?? req.entry?.permission?.title ?? 'MCP';
        return s.asksForInput.replace('{server}', srv);
      }
      case 'settings': {
        const e: SettingsChangeEntry | undefined = req.entry?.settingsChange;
        return s.settingsChangeTitle.replace('{n}', String(e?.items.length ?? 0)).replace('{host}', this.hostName);
      }
      case 'surface': {
        const e: SurfaceAccessEntry | undefined = req.entry?.surfaceAccess;
        if (e === undefined) return '';
        if (e.browserUpload !== undefined) {
          const m = e.browserUpload.url.match(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/([^/?#]+)/);
          const host = m !== null ? m[1] : (e.browserUpload.url || e.targetName);
          return formatCount(e.browserUpload.files.length, s.browserUploadTitleOne, s.browserUploadTitle)
            .replace('{host}', host);
        }
        if (e.browserTarget === true) {
          return s.browserTargetTitle.replace('{name}', e.targetName);
        }
        if (e.surface === 'terminal' && e.rename !== undefined && e.rename.length > 0) {
          return s.surfaceRenameTitle.replace('{old}', e.targetName).replace('{name}', e.rename);
        }
        return (e.surface === 'terminal' ? s.useTerminalTitle : s.useTabTitle).replace('{name}', e.targetName);
      }
      case 'file_access': {
        const e: FileAccessEntry | undefined = req.entry?.fileAccess;
        if (e === undefined) return s.fileAccessToolTitle;
        const agent = this.agentName.length > 0 ? this.agentName : 'Agent';
        if (e.access === 'write') {
          if (e.hasDirectory === true) return s.fileAccessTitleEditFolder.replace('{agent}', agent);
          if (e.paths.length > 1) {
            return s.fileAccessTitleEditFiles.replace('{agent}', agent).replace('{count}', String(e.paths.length));
          }
          return s.fileAccessTitleEditFile.replace('{agent}', agent);
        }
        if (e.hasDirectory === true) return s.fileAccessTitleReadFolder.replace('{agent}', agent);
        if (e.paths.length > 1) {
          return s.fileAccessTitleReadFiles.replace('{agent}', agent).replace('{count}', String(e.paths.length));
        }
        return s.fileAccessTitleReadFile.replace('{agent}', agent);
      }
      case 'device': {
        const e: DeviceAccessEntry | undefined = req.entry?.deviceAccess;
        return this.lang === 'zh-CN' ? `使用 ${e?.deviceName ?? ''}` : `Use ${e?.deviceName ?? ''}`;
      }
      case 'project_mcp': {
        const e: ProjectMcpEntry | undefined = req.entry?.projectMcp;
        if (e === undefined) return '';
        return projectMcpIsWhole(e) ? s.projectSettingsTitle : s.projectMcpTitle.replace('{n}', String(e.servers.length));
      }
      case 'mcp_change': {
        const e: McpChangeEntry | undefined = req.entry?.mcpChange;
        if (e === undefined) return '';
        if (e.action === 'add' && e.server !== undefined) {
          return s.mcpAddTitle.replace('{name}', e.server.title).replace('{host}', this.hostName);
        }
        const what = e.items.length === 1 ? e.items[0].title : String(e.items.length);
        return (mcpChangeTurnsOn(e) ? s.mcpSwitchOnTitle : s.mcpSwitchOffTitle).replace('{what}', what);
      }
      case 'bot_change': {
        const e: BotChangeEntry | undefined = req.entry?.botChange;
        if (e === undefined) return '';
        const verb = e.action === 'create' ? bs.createBotCard
          : (e.action === 'update' ? bs.updateBotCard : (e.action === 'delete' ? bs.deleteBotCard : bs.updateBotRoleCard));
        return `${verb} · ${e.bot.name}`;
      }
      case 'bot_target_access': {
        const e = req.entry?.botTargetAccess;
        if (e === undefined) return '';
        const target = e.requestedProjectName ?? e.hostName;
        if (e.registerProjectOnly === true) {
          return botV2Strings(this.lang).wantsRegisterProject
            .replace('{bot}', e.botName)
            .replace('{target}', target);
        }
        return this.lang === 'zh-CN' ? `放行 ${e.botName} 访问 ${target}` : `Allow ${e.botName} access to ${target}`;
      }
      case 'bot_ssh_access': {
        const e = req.entry?.botSshAccess;
        if (e === undefined) return '';
        return this.lang === 'zh-CN' ? `放行 ${e.botName} 连接 ${e.alias}` : `Allow ${e.botName} SSH to ${e.alias}`;
      }
      case 'ssh_access': {
        const e: SshAccessEntry | undefined = req.entry?.sshAccess;
        if (e === undefined) return '';
        const ss = sshSessionStrings(this.lang);
        const agent = this.agentName.length > 0 ? this.agentName : 'Agent';
        return ss.accessTitle.replace('{agent}', agent);
      }
      case 'ssh_exec': {
        const e: SshExecEntry | undefined = req.entry?.sshExec;
        if (e === undefined) return '';
        return sshExecHeading(e.targets.length, this.lang);
      }
      case 'ssh_rollout': {
        const e: SshExecEntry | undefined = req.entry?.sshExec;
        if (e === undefined) return '';
        const ss = sshSessionStrings(this.lang);
        const alias = e.canaryResult?.alias || e.canaryTargetAlias || (e.targets[0]?.alias ?? '');
        const passed = e.canaryResult?.status === 'ok';
        return (passed ? ss.canaryPassedTitle : ss.canaryFailedTitle).replace('{alias}', alias);
      }
      case 'bot_channel_reply': {
        const e = req.entry?.botChannelReply;
        if (e === undefined) return '';
        const dest = e.chatTitle ?? e.channelTitle;
        return this.lang === 'zh-CN' ? `审核发往 ${dest} 的回复` : `Review reply to ${dest}`;
      }
      case 'bot_work_request': {
        const e = req.entry?.botWorkRequest;
        if (e === undefined) return '';
        return e.toolTitle.length > 0 ? e.toolTitle : e.workSessionTitle;
      }
      case 'bot_delivery': {
        const e = req.entry?.botDelivery;
        if (e === undefined) return '';
        return e.title.length > 0 ? e.title : (this.lang === 'zh-CN' ? '代码改动待交付' : 'Changes ready to deliver');
      }
      case 'project_hooks': {
        const e: ProjectHooksEntry | undefined = req.entry?.projectHooks;
        return s.projectHooksTitle.replace('{n}', String(e?.hooks.length ?? 0));
      }
      case 'memory': {
        const e: MemoryWriteEntry | undefined = req.entry?.memoryWrite;
        if (e === undefined) return '';
        const title = e.draft?.title || e.title;
        if (e.action === 'update') return s.memoryUpdateTitle.replace('{title}', title);
        if (e.action === 'forget') return s.memoryForgetTitle.replace('{title}', title);
        return s.memoryRememberTitle.replace('{title}', title);
      }
      case 'control': {
        const e: ControlAskEntry | undefined = req.entry?.controlAsk;
        if (e === undefined) return '';
        const base = e.step === 'sign_in' ? s.controlSignIn
          : (e.step === 'code' ? s.controlCode : (e.step === 'check' ? s.controlCheck : s.controlOther));
        return e.target !== undefined && e.target.length > 0 ? `${base} · ${e.target}` : base;
      }
      case 'host_request': {
        const e: HostRequestEntry | undefined = req.entry?.hostRequest;
        if (e === undefined) return '';
        if (e.subjectKind === 'site') return s.openSiteTitle.replace('{origin}', e.origin ?? '');
        if (e.subjectKind === 'app') return s.useAppTitle.replace('{app}', e.appName ?? '').replace('{host}', this.hostName);
        return s.computerSetupTitle.replace('{host}', this.hostName);
      }
      case 'publish': {
        const e: MarketPublishEntry | undefined = req.entry?.marketPublish;
        if (e === undefined) return '';
        if (e.action === 'unlist') return s.unlistTitle.replace('{name}', e.item.name);
        if (e.action === 'delete') return s.publishDeleteTitle.replace('{name}', e.item.name);
        return s.publishNewTitle.replace('{name}', e.item.name);
      }
      case 'report': {
        const e: ProblemReportEntry | undefined = req.entry?.problemReport;
        return s.reportTitle.replace('{title}', e?.title ?? '');
      }
      case 'suggestion': {
        const card: WorkflowSuggestionItem | undefined = req.suggestion;
        return card?.title ?? card?.workflowName ?? '';
      }
      case 'routine_change': {
        const e: RoutineChangeEntry | undefined = req.entry?.routineChange;
        if (e === undefined) return '';
        const verb = routineChangeActionHeading(e.action, this.lang);
        return e.routine.name.length > 0 ? `${verb} · ${e.routine.name}` : verb;
      }
      case 'decision': {
        const dec = req.entry !== undefined ? decisionEntryOf(req.entry) : undefined;
        return dec !== undefined && dec.title.length > 0
          ? dec.title
          : (this.lang === 'zh-CN' ? '请你决定' : 'Choose an option');
      }
      default: return '';
    }
  }

  private allActions(req: OpenRequest): DockActionSpec[] {
    const s = requestStrings(this.lang);
    const bs = botStrings(this.lang);
    const bv2 = botV2Strings(this.lang);
    const main = (id: string, label: string, dangerMain: boolean = false): DockActionSpec =>
      ({ id, label, icon: 'check', role: 'main', dangerMain });
    const decline = (id: string, label: string): DockActionSpec =>
      ({ id, label, icon: 'close', role: 'decline', tint: this.palette.dangerStrong });
    const more = (id: string, label: string): DockActionSpec =>
      ({ id, label, icon: 'check-double', role: 'more', tint: this.palette.ok });

    switch (req.kind) {
      case 'permission': {
        const perm = req.entry?.permission;
        const destructive = perm !== undefined && isDestructivePermission(perm);
        const rawOpts = perm?.options ?? [];
        const opts = destructive
          ? rawOpts.filter((o: PermissionOption): boolean => o.kind !== 'allow_always')
          : rawOpts;
        const denyOpt = opts.find((o: PermissionOption): boolean => o.kind === 'reject_once') ??
          opts.find((o: PermissionOption): boolean => !permissionAllows(o.kind));
        const onceOpt = opts.find((o: PermissionOption): boolean => o.kind === 'allow_once');
        const botMcpOpt = destructive
          ? undefined
          : opts.find((o: PermissionOption): boolean => o.optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID);
        const alwaysOpt = destructive
          ? undefined
          : opts.find((o: PermissionOption): boolean =>
              o.kind === 'allow_always' && o.optionId !== KETTU_ALLOW_BOT_MCP_OPTION_ID) ?? botMcpOpt;
        const shown = new Set<string>();
        const out: DockActionSpec[] = [];
        const first = onceOpt ?? alwaysOpt;
        if (first !== undefined) {
          shown.add(first.optionId);
          out.push({
            id: first.optionId,
            label: permissionOptionLabel(first, this.lang),
            icon: first.optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID ? 'bot' : 'check',
            role: 'main',
            destructiveOutline: destructive && first === onceOpt,
          });
        }
        if (denyOpt !== undefined) {
          shown.add(denyOpt.optionId);
          out.push(decline(denyOpt.optionId, denyOpt.kind === 'reject_always' ? s.alwaysDeny : s.deny));
        }
        if (alwaysOpt !== undefined && onceOpt !== undefined && !shown.has(alwaysOpt.optionId)) {
          shown.add(alwaysOpt.optionId);
          out.push({
            id: alwaysOpt.optionId,
            label: permissionOptionLabel(alwaysOpt, this.lang),
            icon: alwaysOpt.optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID ? 'bot' : 'check-double',
            role: 'more',
            tint: alwaysOpt.optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID ? this.palette.control : this.palette.ok,
          });
        }
        if (botMcpOpt !== undefined && !shown.has(botMcpOpt.optionId)) {
          shown.add(botMcpOpt.optionId);
          out.push({
            id: botMcpOpt.optionId,
            label: permissionOptionLabel(botMcpOpt, this.lang),
            icon: 'bot',
            role: 'extra',
            tint: this.palette.control,
          });
        }
        for (let i = 0; i < opts.length; i++) {
          if (!shown.has(opts[i].optionId)) {
            out.push({
              id: opts[i].optionId,
              label: permissionOptionLabel(opts[i], this.lang),
              icon: opts[i].optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID
                ? 'bot'
                : (permissionAllows(opts[i].kind) ? 'check' : (opts[i].kind === 'reject_always' ? 'minus-circle' : 'close')),
              role: 'extra',
              tint: opts[i].optionId === KETTU_ALLOW_BOT_MCP_OPTION_ID ? this.palette.control : this.palette.ink3,
            });
          }
        }
        return out;
      }
      case 'mcp_ask': {
        const opts = req.entry?.permission?.options ?? [];
        const allowOpt = opts.find((o: PermissionOption): boolean => permissionAllows(o.kind));
        const denyOpt = opts.find((o: PermissionOption): boolean => !permissionAllows(o.kind));
        const out: DockActionSpec[] = [];
        if (allowOpt !== undefined) out.push({ id: allowOpt.optionId, label: s.openPage, icon: 'external', role: 'main' });
        if (denyOpt !== undefined) out.push(decline(denyOpt.optionId, s.decline));
        return out;
      }
      case 'settings': return [main('change', s.settingsChangeAction), decline('keep', s.settingsKeepAction)];
      case 'surface': {
        const se = req.entry?.surfaceAccess;
        if (se?.browserUpload !== undefined) {
          return [main('allow', s.browserUploadAllow), decline('deny', s.dontAllow)];
        }
        if (se !== undefined && se.surface === 'terminal' && se.rename !== undefined && se.rename.length > 0) {
          return [main('allow', s.surfaceRenameAction), decline('deny', s.surfaceKeepNameAction)];
        }
        return [main('allow', s.allowForSession), decline('deny', s.dontAllow)];
      }
      case 'file_access': {
        return [{ id: 'decline', label: s.notNow, icon: 'close', role: 'decline', tint: this.palette.ink3 }];
      }
      case 'device': return [main('session', s.allowForSession), decline('deny', s.dontAllow), more('always', s.alwaysAllow)];
      case 'project_mcp': return [main('use', s.useAction), decline('skip', s.dontUseAction), more('all', s.useAllAction)];
      case 'mcp_change': {
        const e = req.entry?.mcpChange;
        const act = e?.action === 'add' ? s.mcpAddAction
          : (e !== undefined && mcpChangeTurnsOn(e) ? s.mcpTurnOnAction : s.mcpTurnOffAction);
        return [main('confirm', act), decline('decline', s.dontAction)];
      }
      case 'bot_change': {
        const e = req.entry?.botChange;
        const act = e?.action === 'create' ? bs.createAction
          : (e?.action === 'update' ? bs.updateAction : (e?.action === 'delete' ? bs.deleteAction : bs.saveRoleAction));
        return [main('confirm', act, e?.action === 'delete'), decline('decline', bs.dontAction)];
      }
      case 'bot_target_access': {
        const e = req.entry?.botTargetAccess;
        if (e?.registerProjectOnly === true) {
          return [
            { id: 'allow_permanent_register', label: bv2.addAsProjectAndAllow, icon: 'folder', role: 'main' },
            decline('decline', s.deny),
          ];
        }
        const canPromoteProject = e !== undefined &&
          e.requestedFolder === true &&
          e.hostId === null &&
          e.requestedProjectPath !== undefined &&
          e.requestedProjectPath.length > 0;
        const actions: DockActionSpec[] = [
          main('allow_once', s.allowOnce),
          decline('decline', s.deny),
          more('allow_permanent', canPromoteProject ? bv2.allowFolderPermanent : s.alwaysAllow),
        ];
        if (canPromoteProject) {
          actions.push({
            id: 'allow_permanent_register',
            label: bv2.addAsProjectAndAllow,
            icon: 'folder',
            role: 'extra',
            tint: this.palette.control,
          });
        }
        return actions;
      }
      case 'bot_ssh_access':
        return [
          main('allow_once', s.allowOnce),
          decline('decline', s.deny),
          more('allow_permanent', s.alwaysAllow),
        ];
      case 'project_hooks': return [main('use', s.runHooks), decline('skip', s.dontRunHooks), more('all', s.alwaysRunHooks)];
      case 'memory': {
        const e = req.entry?.memoryWrite;
        const allowLabel = e?.action === 'update' ? s.updateAction : (e?.action === 'forget' ? s.forgetAction : s.rememberAction);
        const denyLabel = e?.action === 'forget' ? s.keepAction : s.dontAction;
        return [main('remember', allowLabel), decline('skip', denyLabel)];
      }
      case 'control': return [
        main('done', s.done),
        { id: 'skipped', label: s.skip, icon: 'skip', role: 'decline', tint: this.palette.ink3 },
      ];
      case 'host_request': {
        const sub = req.entry?.hostRequest?.subjectKind;
        if (sub === 'computer_setup') {
          return [{ id: 'decline', label: s.notNow, icon: 'close', role: 'decline', tint: this.palette.ink3 }];
        }
        return [
          main('session', s.allowForSession),
          decline('deny', s.dontAllow),
          more(sub === 'site' ? 'project' : 'always', s.alwaysAllow),
        ];
      }
      case 'suggestion': {
        const card = req.suggestion;
        if (card === undefined || card.answer.kind === 'starting') return [];
        if (card.purpose === 'save') {
          return [main('save', s.workflowSaveAction), decline('not_save', s.workflowDontSaveAction)];
        }
        return [
          main('start', card.answer.kind === 'failed' ? s.workflowRetryAction : s.workflowStartAction),
          decline('decline', s.workflowDoHereAction),
        ];
      }
      default: return [];
    }
  }

  /** Every answer below is sent in the same step as this check. */
  private confirmShown(req: OpenRequest): void {
    if (this.check !== undefined) this.check(req.id);
    if (this.secondTap.drops(req.id, Date.now())) throw new AnswerNotShown('');
  }

  /** Accepts an answer only when the computer took it or it was already answered elsewhere. */
  private acceptAnswerOutcome(outcome: AnswerOutcome | void | undefined): boolean {
    const decision = evaluateAnswerOutcome(outcome, this.lang);
    if (decision.leaveRequest) return true;
    this.store.clearActionIssue(this.sessionId);
    this.dockError = decision.message;
    return false;
  }

  /** Handles a thrown answer error, returning true only when the request was already gone. */
  private handleAnswerThrown(err: Object | null | undefined): boolean {
    if (err instanceof AnswerNotShown) return false;
    if (isNotFoundAnswerError(err)) {
      this.store.showToast(this.store.requestsGoneText());
      return true;
    }
    this.store.clearActionIssue(this.sessionId);
    this.dockError = formatRequestAnswerError(err as BotActionError, this.lang);
    return false;
  }

  private async runAction(req: OpenRequest, actionId: string): Promise<void> {
    if (this.answersWait) return;
    if (actionId === OPEN_TARGET || (!this.isRefusal(req, actionId) && this.allowStep(req) !== 'now')) {
      if (this.allowStep(req) === 'elsewhere') this.onOpenRequest(req.entry?.id ?? req.id);
      else this.setTargetOpen(true);
      return;
    }
    if (!this.online || this.busy) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      let outcome: AnswerOutcome | undefined = undefined;
      let sent = false;
      switch (req.kind) {
        case 'permission': {
          const perm = req.entry?.permission;
          if (perm !== undefined) {
            outcome = await this.store.resolvePermission(this.sessionId, perm.requestId, actionId);
            sent = true;
          }
          break;
        }
        case 'mcp_ask': {
          const perm = req.entry?.permission;
          if (perm !== undefined) {
            const opt = perm.options.find((o: PermissionOption): boolean => o.optionId === actionId);
            if (opt !== undefined && permissionAllows(opt.kind) && (perm.elicitation?.url?.length ?? 0) > 0) {
              try {
                const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
                void ctx.openLink(perm.elicitation!.url!, { appLinkingOnly: false }).catch(() => {});
              } catch { /* ignore */ }
            }
            outcome = await this.store.resolvePermission(this.sessionId, perm.requestId, actionId);
            sent = true;
          }
          break;
        }
        case 'settings':
          outcome = await this.store.answerSettingsChange(this.sessionId, req.entryId, actionId === 'change' ? 'change' : 'keep');
          sent = true;
          break;
        case 'surface':
          outcome = await this.store.answerSurfaceAccess(this.sessionId, req.entryId, actionId === 'allow' ? 'allow' : 'deny');
          sent = true;
          break;
        case 'file_access':
          outcome = await this.store.declineFileAccess(this.sessionId, req.entryId);
          sent = true;
          break;
        case 'device':
          outcome = await this.store.answerDeviceAccess(
            this.sessionId, req.entryId, actionId === 'always' ? 'always' : (actionId === 'deny' ? 'deny' : 'session'));
          sent = true;
          break;
        case 'project_mcp':
          outcome = await this.store.answerProjectMcp(
            this.sessionId, req.entryId, actionId === 'all' ? 'all' : (actionId === 'skip' ? 'skip' : 'use'));
          sent = true;
          break;
        case 'mcp_change':
          outcome = await this.store.answerMcpChange(this.sessionId, req.entryId, actionId === 'confirm' ? 'confirm' : 'decline');
          sent = true;
          break;
        case 'bot_change':
          await this.store.answerBotChange(
            this.sessionId, req.entryId, actionId === 'confirm' ? 'confirm' : 'decline', req.entry?.botChange?.bot.keepSessions);
          sent = true;
          break;
        case 'bot_target_access': {
          const e = req.entry?.botTargetAccess;
          const registerProject = actionId === 'allow_permanent_register' ? true : undefined;
          const decision: BotTargetAccessDecision =
            (actionId === 'allow_permanent' || actionId === 'allow_permanent_register')
              ? 'allow_permanent'
              : (actionId === 'allow_once' ? 'allow_once' : 'decline');
          const paths: string[] | undefined = decision === 'decline'
            ? undefined
            : (e?.requestedProjectPath !== undefined ? [e.requestedProjectPath] : undefined);
          const projectMode: BotHostProjectMode | undefined = decision === 'decline'
            ? undefined
            : (paths !== undefined ? 'selected_projects' : 'all_projects');
          await this.store.answerBotTargetAccess(
            this.sessionId,
            req.entryId,
            decision,
            projectMode,
            paths,
            decision === 'decline' ? undefined : this.botGrantLevel,
            registerProject,
          );
          sent = true;
          break;
        }
        case 'bot_ssh_access': {
          const e = req.entry?.botSshAccess;
          const decision: BotSshAccessDecision = actionId === 'allow_permanent' ? 'allow_permanent'
            : (actionId === 'allow_once' ? 'allow_once' : 'decline');
          await this.store.answerBotSshAccess(this.sessionId, req.entryId, decision, e?.level);
          sent = true;
          break;
        }
        case 'project_hooks':
          outcome = await this.store.answerProjectHooks(
            this.sessionId, req.entryId, actionId === 'all' ? 'all' : (actionId === 'skip' ? 'skip' : 'use'));
          sent = true;
          break;
        case 'memory':
          outcome = await this.store.answerMemory(this.sessionId, req.entryId, actionId === 'remember');
          sent = true;
          break;
        case 'control':
          outcome = await this.store.answerControlAsk(this.sessionId, req.entryId, actionId === 'done' ? 'done' : 'skipped');
          sent = true;
          break;
        case 'host_request': {
          const sub = req.entry?.hostRequest?.subjectKind;
          if (sub === 'site') {
            outcome = await this.store.answerBrowserOrigin(
              this.sessionId, req.entryId, actionId === 'project' ? 'project' : (actionId === 'deny' ? 'deny' : 'session'));
          } else if (sub === 'app') {
            outcome = await this.store.answerComputerApp(
              this.sessionId, req.entryId, actionId === 'always' ? 'always' : (actionId === 'deny' ? 'deny' : 'session'));
          } else {
            outcome = await this.store.declineComputerSetup(this.sessionId, req.entryId);
          }
          sent = true;
          break;
        }
        case 'suggestion':
          if (req.suggestion !== undefined) {
            outcome = await this.store.answerWorkflowSuggestion(
              this.sessionId,
              req.suggestion.id,
              actionId === 'start' ? 'start'
                : (actionId === 'save' ? 'save' : (actionId === 'not_save' ? 'not_save' : 'decline')),
            );
            sent = true;
          }
          break;
        case 'routine_change':
          await this.store.answerRoutineChange(
            this.sessionId,
            req.entryId,
            actionId === 'confirm' ? 'confirm' : 'decline',
          );
          sent = true;
          break;
        default: break;
      }
      if (sent && this.acceptAnswerOutcome(outcome)) {
        this.onAnswered();
      }
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitPlanBuild(req: OpenRequest): Promise<void> {
    const perm = req.entry?.permission;
    if (!this.online || this.busy || this.answersWait || perm === undefined) return;
    const optionId = this.planOptionId.length > 0 ? this.planOptionId : preferredPlanOptionId(perm.options);
    if (optionId.length === 0) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      const outcome = await this.store.resolvePermission(this.sessionId, perm.requestId, optionId);
      if (this.acceptAnswerOutcome(outcome)) {
        this.onAnswered();
      }
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally { this.busy = false; }
  }

  private async submitPlanFeedback(req: OpenRequest): Promise<void> {
    const perm = req.entry?.permission;
    const fb = perm !== undefined ? planFeedbackOption(perm.options) : undefined;
    const trimmed = this.planFeedback.trim();
    if (!this.online || this.busy || this.answersWait || perm === undefined || fb === undefined || trimmed.length === 0) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      const outcome = await this.store.resolvePermission(this.sessionId, perm.requestId, fb.optionId, trimmed);
      if (this.acceptAnswerOutcome(outcome)) {
        this.planKeepMode = false;
        this.planFeedback = '';
        this.onAnswered();
      }
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.planKeepMode = false;
        this.planFeedback = '';
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitPublish(req: OpenRequest, decision: 'confirm' | 'later'): Promise<void> {
    const pub = req.entry?.marketPublish;
    if (!this.online || this.busy || this.answersWait || pub === undefined) return;
    const needsHandle = pub.action === 'publish' && (pub.suggestedPublisher?.length ?? 0) > 0;
    if (decision === 'confirm' && needsHandle && !isValidPublisherHandle(this.pubHandle)) {
      this.dockError = requestStrings(this.lang).publisherHandleInvalid;
      return;
    }
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      const vis = isNewMarketListing(pub) ? this.pubVisibility : undefined;
      const notes = isNewMarketVersion(pub) ? this.pubNotes : undefined;
      const handle = needsHandle ? this.pubHandle.trim().replace(/^@/, '') : undefined;
      await this.store.answerPublish(this.sessionId, pub.id, decision, vis, notes, handle);
      this.onAnswered();
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitReport(req: OpenRequest, send: boolean): Promise<void> {
    const rep = req.entry?.problemReport;
    if (!this.online || this.busy || this.answersWait || rep === undefined) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      if (send) {
        await this.store.submitProblemReport(this.sessionId, rep.id, rep.details || rep.title, rep.error);
        this.onAnswered();
      } else {
        const outcome = await this.store.answerReportOutcome(this.sessionId, rep.id, { kind: 'skipped' });
        if (this.acceptAnswerOutcome(outcome)) {
          this.onAnswered();
        }
      }
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitSshAccess(
    req: OpenRequest,
    decision: SshAccessDecision,
    durationMinutes?: SshLeaseDurationMinutes,
  ): Promise<void> {
    if (!this.online || this.busy || this.answersWait) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      await this.store.answerSshAccess(this.sessionId, req.entryId, decision, durationMinutes);
      this.onAnswered();
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitSshExec(
    req: OpenRequest,
    decision: SshExecDecision,
    canary?: boolean,
    canaryAlias?: string,
  ): Promise<void> {
    if (!this.online || this.busy || this.answersWait) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      await this.store.answerSshExec(this.sessionId, req.entryId, decision, canary, canaryAlias);
      this.onAnswered();
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitSshRollout(req: OpenRequest, decision: SshRolloutDecision): Promise<void> {
    if (!this.online || this.busy || this.answersWait) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      await this.store.answerSshRollout(this.sessionId, req.entryId, decision);
      this.onAnswered();
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private async submitDecision(
    req: OpenRequest,
    kind: DecisionAnswerKind,
    optionId?: string,
    note?: string,
  ): Promise<void> {
    if (!this.online || this.busy || this.answersWait) return;
    this.busy = true;
    this.dockError = '';
    try {
      this.confirmShown(req);
      await submitDecisionAnswer(this.store, this.hostId, this.sessionId, req.entryId, kind, optionId, note);
      this.onAnswered();
    } catch (err) {
      if (this.handleAnswerThrown(err as Object)) {
        this.onAnswered();
      }
    } finally {
      this.busy = false;
    }
  }

  private currentDecisionEntry(): DecisionEntry | undefined {
    const req = this.current();
    if (req === undefined || req.kind !== 'decision' || req.entry === undefined) return undefined;
    return decisionEntryOf(req.entry);
  }

  private botTargetGrantLevels(): BotGrantLevel[] {
    const e = this.current()?.entry?.botTargetAccess;
    if (e === undefined) return [];
    return botGrantLevelsUpTo(botTargetAccessRequestedLevel(e));
  }

  private secondaryActions(req: OpenRequest): DockActionSpec[] {
    return this.standardActions(req).filter((a: DockActionSpec): boolean => a.role === 'decline' || a.role === 'more');
  }

  private extraActions(req: OpenRequest): DockActionSpec[] {
    return this.standardActions(req).filter((a: DockActionSpec): boolean => a.role === 'extra');
  }

  private permissionRiskTag(req: OpenRequest): string {
    if (req.kind !== 'permission') return '';
    const perm = req.entry?.permission;
    if (perm === undefined) return '';
    const risk = permissionRiskOf(perm);
    if (risk === 'destructive') return requestStrings(this.lang).destructive;
    if (risk === 'risky') return requestStrings(this.lang).risky;
    return '';
  }

  private showsPermissionLine(): boolean {
    const req = this.current();
    return !this.inSheet && req !== undefined && req.kind === 'permission' && req.entry?.permission !== undefined;
  }

  /** A permission request short enough to stand whole in the line above the buttons, which then wraps. */
  private lineFits(): boolean {
    const perm = this.current()?.entry?.permission;
    return this.showsPermissionLine() && perm !== undefined && permissionFitsLine(perm, this.folder);
  }

  private replyBelow(): boolean {
    return replyStandsBelow(this.requests.length, (this.current()?.expiresAt ?? 0) > 0, this.lineFits(), this.textSizeIndex);
  }

  private mainAction(req: OpenRequest): DockActionSpec | undefined {
    return this.standardActions(req).find((a: DockActionSpec): boolean => a.role === 'main');
  }

  @Builder
  private SheetPermissionPreview() {
    // Read here and not handed over: a builder keeps the values it was first called with.
    Column({ space: 8 }) {
      PermissionTargetBox({
        request: this.current()!.entry!.permission!,
        folder: this.folder,
        open: this.targetOpen(),
        palette: this.palette,
        lang: this.lang,
        textSizeIndex: this.textSizeIndex,
        onOpenChange: (open: boolean): void => this.setTargetOpen(open),
      });
      if (this.current()!.entry!.permission!.diff !== undefined) {
        Row({ space: 6 }) {
          Text(`+${this.current()!.entry!.permission!.diff!.added}`)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.added);
          Text(`-${this.current()!.entry!.permission!.diff!.removed}`)
            .fontSize(scaledFont(12, this.textSizeIndex))
            .fontColor(this.palette.removed);
        }
        .width('100%');

        Scroll() {
          DiffBlock({ diff: this.current()!.entry!.permission!.diff!, palette: this.palette, textSizeIndex: this.textSizeIndex });
        }
        .width('100%')
        .constraintSize({ maxHeight: 150 })
        .align(Alignment.Top)
        .scrollBar(BarState.On);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private DockBody() {
    Column({ space: 10 }) {
      // DockHead: icon + 1-line headline + risk tag + pager/countdown/reply-instead
      Row({ space: 8 }) {
        KettuIcon({ icon: this.iconFor(this.current()!), iconSize: 16, tint: this.palette.ink });
        Text(this.headlineFor(this.current()!))
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(this.lineFits() ? 20 : 1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .opacity(this.titleOpacity)
          .onClick((): void => { if (this.showsPermissionLine()) this.setTargetOpen(!this.targetOpen()); });

        if (this.showsPermissionLine()) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: this.targetOpen() ? 'chevron-down' : 'chevron-up', iconSize: 13, tint: this.palette.ink2 });
          }
          .width(26)
          .height(26)
          .onClick((): void => { this.setTargetOpen(!this.targetOpen()); });
        }

        if (this.permissionRiskTag(this.current()!).length > 0) {
          Text(this.permissionRiskTag(this.current()!))
            .fontSize(scaledFont(11.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor(this.palette.dangerTint)
            .borderRadius(999);
        }

        if (this.requests.length > 1) {
          Row({ space: 4 }) {
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'chevron-left', iconSize: 13, tint: this.palette.ink2 });
            }
            .width(26)
            .height(26)
            .borderRadius(13)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.stepPage(-1));

            Text(requestStrings(this.lang).requestOf
              .replace('{index}', String(Math.min(this.activeIndex + 1, this.requests.length)))
              .replace('{total}', String(this.requests.length)))
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.ink2);

            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.ink2 });
            }
            .width(26)
            .height(26)
            .borderRadius(13)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.stepPage(1));
          }
          .alignItems(VerticalAlign.Center);
        } else if ((this.current()!.expiresAt ?? 0) > 0) {
          RequestCountdown({
            expiresAt: this.current()!.expiresAt ?? 0,
            clockOffset: this.store.onPhoneClock(this.hostId, 0),
            closes: this.current()!.closesOnExpire,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        } else if (!this.hideReplyInstead && !this.replyBelow()) {
          Row({ space: 4 }) {
            KettuIcon({ icon: 'keyboard', iconSize: 14, tint: this.palette.ink2 });
            Text(requestStrings(this.lang).replyInstead)
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontColor(this.palette.ink2);
          }
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .borderRadius(999)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => this.onReplyInstead());
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.showsPermissionLine() && this.targetOpen()) {
        Scroll() {
          PermissionTargetBox({
            request: this.current()!.entry!.permission!,
            folder: this.folder,
            open: true,
            onOpenChange: (open: boolean): void => this.setTargetOpen(open),
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
        .width('100%')
        .constraintSize({ maxHeight: 240 })
        .align(Alignment.Top)
        .scrollBar(BarState.Auto);
      }

      if (this.inSheet && this.current()!.kind === 'permission' && this.current()!.entry?.permission !== undefined) {
        this.SheetPermissionPreview();
      }

      if (this.inSheet && this.current()!.kind === 'plan' &&
        (this.current()!.entry?.permission?.plan?.markdown?.length ?? 0) > 0) {
        Scroll() {
          MarkdownText({
            blocks: parseMarkdown(this.current()!.entry!.permission!.plan!.markdown),
            palette: this.palette,
            language: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
        .width('100%')
        .constraintSize({ maxHeight: 160 })
        .scrollBar(BarState.Off)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor(this.palette.planPaper)
        .borderRadius(11)
        .border({ width: 0.5, color: this.palette.lineSubtle });
      }

        if (this.current()!.kind === 'memory' && this.current()!.entry?.memoryWrite?.layer === 'global') {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'globe', iconSize: 12, tint: this.palette.ink2 });
            Text(botV2Strings(this.lang).globalMemoryAlwaysAsks)
              .fontSize(scaledFont(11.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink2);
          }
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.palette.subtle)
          .borderRadius(999)
          .alignSelf(ItemAlign.Start);
        }

        if (this.dockError.length > 0) {
          Text(this.dockError)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.danger)
            .width('100%');
        }

        // Built anew for each request, so a finger already down on the last one's button answers nothing.
        ForEach([this.current()!.id], (_id: string) => {
          this.DockAnswers();
        }, (id: string): string => id);

        // Secondary Reply instead pill when pager or countdown took the top-right slot
        if (!this.hideReplyInstead && this.replyBelow()) {
          Row({ space: 5 }) {
            KettuIcon({ icon: 'keyboard', iconSize: 13, tint: this.palette.ink3 });
            Text(requestStrings(this.lang).replyInstead)
              .fontSize(scaledFont(12, this.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .padding({ top: 2, bottom: 2 })
          .onClick((): void => this.onReplyInstead());
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center);
  }

  /** Everything that answers the request shown. */
  @Builder
  private DockAnswers() {
      Column({ space: 10 }) {
        // Body & Actions by kind
        if (this.current()!.kind === 'plan' && this.current()!.entry?.permission !== undefined) {
          if (this.planKeepMode) {
            TextArea({
              text: this.planFeedback,
              placeholder: requestStrings(this.lang).keepPlanningPlaceholder,
            })
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.card)
              .borderRadius(11)
              .border({ width: 0.5, color: this.palette.line })
              .constraintSize({ minHeight: 48, maxHeight: 110 })
              .onChange((val: string): void => { this.planFeedback = val; });

            Row({ space: 8 }) {
              Button(requestStrings(this.lang).cancel)
                .layoutWeight(1)
                .height(40)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontColor(this.palette.ink2)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line })
                .borderRadius(12)
                .onClick((): void => { this.planKeepMode = false; });

              Button(requestStrings(this.lang).sendFeedback)
                .layoutWeight(2)
                .height(40)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(12)
                .enabled(this.online && !this.busy && this.planFeedback.trim().length > 0)
                .onClick((): void => { void this.submitPlanFeedback(this.current()!); });
            }
            .width('100%');
          } else {
            if (planBuildOptions(this.current()!.entry!.permission!.options).length > 1) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(planBuildOptions(this.current()!.entry!.permission!.options), (opt: PermissionOption) => {
                  Text(opt.label)
                    .fontSize(scaledFont(12.5, this.textSizeIndex))
                    .fontWeight(this.planOptionId === opt.optionId ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.planOptionId === opt.optionId ? this.palette.control : this.palette.ink2)
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .margin({ right: 6, bottom: 6 })
                    .backgroundColor(this.planOptionId === opt.optionId ? this.palette.controlTint : this.palette.card)
                    .border({
                      width: 0.75,
                      color: this.planOptionId === opt.optionId ? this.palette.control : this.palette.line,
                    })
                    .borderRadius(10)
                    .onClick((): void => { this.planOptionId = opt.optionId; });
                }, (opt: PermissionOption): string => `${opt.optionId}-${opt.label}`);
              }
              .width('100%');
            }

            Button(requestStrings(this.lang).startBuilding)
              .width('100%')
              .height(44)
              .fontSize(scaledFont(14.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(13)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submitPlanBuild(this.current()!); });

            if (planFeedbackOption(this.current()!.entry!.permission!.options) !== undefined) {
              Button(requestStrings(this.lang).keepPlanning)
                .width('100%')
                .height(38)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line })
                .borderRadius(12)
                .enabled(this.online && !this.busy)
                .onClick((): void => { this.planKeepMode = true; });
            }
          }
        } else if (this.current()!.kind === 'publish' && this.current()!.entry?.marketPublish !== undefined) {
          Column({ space: 8 }) {
            if (isNewMarketListing(this.current()!.entry!.marketPublish!)) {
              Row({ space: 4 }) {
                ForEach(['public', 'unlisted', 'private'] as MarketPublishVisibility[], (vis: MarketPublishVisibility) => {
                  Text(vis === 'public'
                    ? requestStrings(this.lang).visPublic
                    : (vis === 'unlisted' ? requestStrings(this.lang).visUnlisted : requestStrings(this.lang).visPrivate))
                    .layoutWeight(1)
                    .textAlign(TextAlign.Center)
                    .fontSize(scaledFont(12, this.textSizeIndex))
                    .fontWeight(this.pubVisibility === vis ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.pubVisibility === vis ? this.palette.ink : this.palette.ink3)
                    .padding({ top: 5, bottom: 5 })
                    .backgroundColor(this.pubVisibility === vis ? this.palette.card : Color.Transparent)
                    .borderRadius(8)
                    .onClick((): void => { this.pubVisibility = vis; });
                }, (vis: MarketPublishVisibility): string => vis);
              }
              .width('100%')
              .padding(3)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10);
            }

            if (this.current()!.entry!.marketPublish!.action === 'publish' &&
              (this.current()!.entry!.marketPublish!.suggestedPublisher?.length ?? 0) > 0) {
              Row({ space: 4 }) {
                Text('@')
                  .fontSize(scaledFont(13.5, this.textSizeIndex))
                  .fontColor(this.palette.ink3);
                TextInput({ text: this.pubHandle, placeholder: 'handle' })
                  .fontSize(scaledFont(13.5, this.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .backgroundColor(Color.Transparent)
                  .layoutWeight(1)
                  .onChange((v: string): void => {
                    this.pubHandle = v;
                    this.dockError = '';
                  });
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 2, bottom: 2 })
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .borderRadius(10);
            }

            if (isNewMarketVersion(this.current()!.entry!.marketPublish!)) {
              TextInput({
                text: this.pubNotes,
                placeholder: requestStrings(this.lang).releaseNotesPlaceholder,
              })
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line })
                .borderRadius(10)
                .onChange((v: string): void => { this.pubNotes = v; });
            }

            Button(this.current()!.entry!.marketPublish!.action === 'unlist'
              ? requestStrings(this.lang).unlistAction
              : (this.current()!.entry!.marketPublish!.action === 'delete'
                ? requestStrings(this.lang).publishDeleteAction
                : requestStrings(this.lang).publishAction))
              .width('100%')
              .height(44)
              .fontSize(scaledFont(14.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.current()!.entry!.marketPublish!.action === 'unlist' ||
                this.current()!.entry!.marketPublish!.action === 'delete'
                ? this.palette.dangerStrong : this.palette.primaryInk)
              .backgroundColor(this.current()!.entry!.marketPublish!.action === 'unlist' ||
                this.current()!.entry!.marketPublish!.action === 'delete'
                ? this.palette.dangerTint : this.palette.primaryBg)
              .borderRadius(13)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submitPublish(this.current()!, 'confirm'); });

            Button(requestStrings(this.lang).notNow)
              .width('100%')
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .borderRadius(12)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submitPublish(this.current()!, 'later'); });
          }
          .width('100%');
        } else if (this.current()!.kind === 'report') {
          Column({ space: 7 }) {
            Button(this.busy ? requestStrings(this.lang).sendingReport : requestStrings(this.lang).sendToKettu)
              .width('100%')
              .height(44)
              .fontSize(scaledFont(14.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(13)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submitReport(this.current()!, true); });

            Button(requestStrings(this.lang).dontSend)
              .width('100%')
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.danger)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .borderRadius(12)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submitReport(this.current()!, false); });
          }
          .width('100%');
        } else if (this.current()!.kind === 'routine_change' && this.current()!.entry?.routineChange !== undefined) {
          RoutineChangeDock({
            store: this.store,
            sessionId: this.sessionId,
            hostId: this.hostId,
            entry: this.current()!.entry!.routineChange!,
            palette: this.palette,
            lang: this.lang,
            busy: this.busy,
            onDecision: (decision: RoutineChangeDecision): void => {
              void this.runAction(this.current()!, decision);
            },
          });
        } else if (this.current()!.kind === 'ssh_access' && this.current()!.entry?.sshAccess !== undefined) {
          SshAccessDock({
            entry: this.current()!.entry!.sshAccess!,
            online: this.online,
            busy: this.busy,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
            onSubmit: (decision: SshAccessDecision, durationMinutes?: SshLeaseDurationMinutes): void => {
              void this.submitSshAccess(this.current()!, decision, durationMinutes);
            },
          });
        } else if (this.current()!.kind === 'ssh_exec' && this.current()!.entry?.sshExec !== undefined) {
          SshExecDock({
            entry: this.current()!.entry!.sshExec!,
            inSheet: this.inSheet,
            online: this.online,
            busy: this.busy,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
            onReveal: (): void => this.pause.reveal(),
            onSubmit: (decision: SshExecDecision, canary?: boolean, canaryAlias?: string): void => {
              void this.submitSshExec(this.current()!, decision, canary, canaryAlias);
            },
          });
        } else if (this.current()!.kind === 'decision' && this.currentDecisionEntry() !== undefined) {
          DecisionDock({
            store: this.store,
            hostId: this.hostId,
            fullSessionId: this.sessionId,
            entry: this.currentDecisionEntry()!,
            online: this.online,
            busy: this.busy,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
            onOpenCompare: (decEntry: DecisionEntry, selectedOptionId: string): void => {
              this.onOpenDecisionCompare(decEntry, selectedOptionId);
            },
            onSubmitDecision: (kind: DecisionAnswerKind, optionId?: string, note?: string): void => {
              void this.submitDecision(this.current()!, kind, optionId, note);
            },
          });
        } else if (this.current()!.kind === 'ssh_rollout' && this.current()!.entry?.sshExec !== undefined) {
          SshRolloutDock({
            entry: this.current()!.entry!.sshExec!,
            inSheet: this.inSheet,
            online: this.online,
            busy: this.busy,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
            onReveal: (): void => this.pause.reveal(),
            onSubmit: (decision: SshRolloutDecision): void => {
              void this.submitSshRollout(this.current()!, decision);
            },
          });
        } else {
          if (this.current()!.kind === 'file_access' && this.current()!.entry?.fileAccess !== undefined) {
            Column({ space: 6 }) {
              if (this.current()!.entry!.fileAccess!.paths.length > 0) {
                ForEach(this.current()!.entry!.fileAccess!.paths.slice(0, 3), (p: string, idx: number) => {
                  Row({ space: 6 }) {
                    KettuIcon({
                      icon: this.current()!.entry!.fileAccess!.hasDirectory === true ? 'folder' : 'file',
                      iconSize: 13,
                      tint: this.palette.ink3,
                    });
                    Text(describeFileAccessPath(
                      p,
                      inferFileAccessHomeDir(this.current()!.entry!.fileAccess!.paths),
                      this.current()!.entry!.fileAccess!.hasDirectory,
                    ).name)
                      .fontSize(scaledFont(12.5, this.textSizeIndex))
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontColor(this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1);
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center);
                }, (p: string, idx: number): string => `fa-dock-${idx}-${p}`);
              }
              Row({ space: 6 }) {
                KettuIcon({ icon: 'computer', iconSize: 13, tint: this.palette.control });
                Text(requestStrings(this.lang).fileAccessAway
                  .replace('{host}', this.hostName.length > 0 ? this.hostName : requestStrings(this.lang).fileAccessThisMac))
                  .fontSize(scaledFont(12.5, this.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control)
                  .layoutWeight(1);
              }
              .width('100%')
              .padding({ left: 9, right: 9, top: 7, bottom: 7 })
              .borderRadius(10)
              .backgroundColor(this.palette.controlTint)
              .alignItems(VerticalAlign.Center);
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start);
          } else if (this.current()!.kind === 'surface' &&
            this.current()!.entry?.surfaceAccess?.browserUpload !== undefined &&
            this.current()!.entry!.surfaceAccess!.browserUpload!.files.length > 0) {
            Column({ space: 4 }) {
              ForEach(this.current()!.entry!.surfaceAccess!.browserUpload!.files.slice(0, 3), (f: SurfaceAccessUploadFile, idx: number) => {
                Row({ space: 6 }) {
                  KettuIcon({ icon: 'file', iconSize: 13, tint: this.palette.ink3 });
                  Text(f.name)
                    .fontSize(scaledFont(12.5, this.textSizeIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                  if (f.size !== undefined && f.size >= 0) {
                    Text(formatRequestBytes(f.size))
                      .fontSize(scaledFont(11.5, this.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center);
              }, (f: SurfaceAccessUploadFile, idx: number): string => `bu-dock-${idx}-${f.name}-${f.size ?? ''}`);
            }
            .width('100%')
            .padding(8)
            .borderRadius(10)
            .backgroundColor(this.palette.subtle);
          } else if (this.current()!.kind === 'project_hooks' && this.current()!.entry?.projectHooks !== undefined) {
            Scroll() {
              ExpandableCode({
                content: entryCommandText(this.current()!.entry),
                open: this.targetOpen(),
                palette: this.palette,
                lang: this.lang,
                textSizeIndex: this.textSizeIndex,
                onOpenChange: (open: boolean): void => this.setTargetOpen(open),
              });
            }
            .width('100%')
            .constraintSize({ maxHeight: 200 })
            .align(Alignment.Top)
            .scrollBar(BarState.Auto)
            .padding(10)
            .backgroundColor(this.palette.codeBlock)
            .borderRadius(11);
          } else if (this.current()!.kind === 'mcp_change' && this.current()!.entry?.mcpChange !== undefined) {
            McpChangeDock({
              entry: this.current()!.entry!.mcpChange!,
              open: this.targetOpen(),
              onOpenChange: (open: boolean): void => this.setTargetOpen(open),
              palette: this.palette,
              lang: this.lang,
              textSizeIndex: this.textSizeIndex,
            });
          } else if (this.current()!.kind === 'project_mcp' && this.current()!.entry?.projectMcp !== undefined) {
            ProjectSettingsDock({
              entry: this.current()!.entry!.projectMcp!,
              open: this.targetOpen(),
              onOpenChange: (open: boolean): void => this.setTargetOpen(open),
              palette: this.palette,
              lang: this.lang,
              textSizeIndex: this.textSizeIndex,
            });
          } else if (this.current()!.kind === 'bot_target_access' && this.botTargetGrantLevels().length > 1) {
            Column({ space: 5 }) {
              Text(requestStrings(this.lang).botGrantLevelLabel)
                .fontSize(scaledFont(11.5, this.textSizeIndex))
                .fontColor(this.palette.ink3)
                .alignSelf(ItemAlign.Start);
              BotGrantLevelPicker({
                levels: this.botTargetGrantLevels(),
                selected: this.botGrantLevel,
                palette: this.palette,
                lang: this.lang,
                textSizeIndex: this.textSizeIndex,
                tray: true,
                radius: 8,
                gap: 4,
                baseFontSize: 12,
                vPadding: 5,
                hPadding: 4,
                useFullTitle: true,
                onSelect: (lvl: BotGrantLevel): void => { this.botGrantLevel = lvl; },
              });
            }
            .width('100%');
          }

          // Standard DockActions (primary bar + secondary row + extra options)
          if (this.current()!.kind === 'suggestion' && this.current()!.suggestion?.answer.kind === 'starting') {
            Row({ space: 8 }) {
              TurnDots({ phase: 'chase', color: this.palette.control, dotGridSize: 16 });
              Text(requestStrings(this.lang).workflowStarting)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontColor(this.palette.ink2);
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 6, bottom: 6 });
          } else {
            Column({ space: 7 }) {
              if (this.mainAction(this.current()!) !== undefined) {
                if (this.mainAction(this.current()!)!.destructiveOutline === true) {
                  Button() {
                    Row({ space: 6 }) {
                      KettuIcon({
                        icon: this.mainAction(this.current()!)!.icon,
                        iconSize: 16,
                        tint: this.palette.danger,
                      });
                      Text(this.mainAction(this.current()!)!.label)
                        .fontSize(scaledFont(14.5, this.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.danger)
                        .maxLines(1);
                    }
                  }
                  .width('100%')
                  .height(44)
                  .backgroundColor(this.palette.card)
                  .border({ width: 0.5, color: this.palette.line })
                  .stateStyles({
                    normal: {
                      .backgroundColor(this.palette.card)
                    },
                    pressed: {
                      .backgroundColor(this.palette.dangerTint)
                    },
                  })
                  .borderRadius(13)
                  .enabled(this.online && !this.busy)
                  .onClick((): void => { void this.runAction(this.current()!, this.mainAction(this.current()!)!.id); });
                } else {
                  Button() {
                    Row({ space: 6 }) {
                      KettuIcon({
                        icon: this.mainAction(this.current()!)!.icon,
                        iconSize: 16,
                        tint: this.mainAction(this.current()!)!.dangerMain === true
                          ? this.palette.dangerStrong : this.palette.primaryInk,
                      });
                      Text(this.mainAction(this.current()!)!.label)
                        .fontSize(scaledFont(14.5, this.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.mainAction(this.current()!)!.dangerMain === true
                          ? this.palette.dangerStrong : this.palette.primaryInk)
                        .maxLines(1);
                    }
                  }
                  .width('100%')
                  .height(44)
                  .backgroundColor(this.mainAction(this.current()!)!.dangerMain === true
                    ? this.palette.dangerTint : this.palette.primaryBg)
                  .borderRadius(13)
                  .enabled(this.online && !this.busy)
                  .onClick((): void => { void this.runAction(this.current()!, this.mainAction(this.current()!)!.id); });
                }
              }

              if (this.secondaryActions(this.current()!).length > 0) {
                Row({ space: 7 }) {
                  ForEach(this.secondaryActions(this.current()!), (act: DockActionSpec) => {
                    Button() {
                      Row({ space: 5 }) {
                        KettuIcon({ icon: act.icon, iconSize: 15, tint: act.tint ?? this.palette.ink2 });
                        Text(act.label)
                          .fontSize(scaledFont(13.5, this.textSizeIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });
                      }
                    }
                    .layoutWeight(1)
                    .height(38)
                    .backgroundColor(this.palette.card)
                    .border({ width: 0.5, color: this.palette.line })
                    .borderRadius(12)
                    .enabled(this.online && !this.busy)
                    .onClick((): void => { void this.runAction(this.current()!, act.id); });
                  }, (act: DockActionSpec): string => `${this.current()!.id}-${act.id}`);
                }
                .width('100%');
              }

              ForEach(this.extraActions(this.current()!), (act: DockActionSpec) => {
                Button() {
                  Row({ space: 6 }) {
                    if (act.icon.length > 0) {
                      KettuIcon({
                        icon: act.icon,
                        iconSize: 14,
                        tint: act.tint ?? this.palette.ink2,
                      });
                    }
                    Text(act.label)
                      .fontSize(scaledFont(13, this.textSizeIndex))
                      .fontWeight(act.id === KETTU_ALLOW_BOT_MCP_OPTION_ID || act.id === 'allow_permanent_register'
                        ? FontWeight.Medium : FontWeight.Normal)
                      .fontColor(act.id === KETTU_ALLOW_BOT_MCP_OPTION_ID || act.id === 'allow_permanent_register'
                        ? this.palette.control : this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                  }
                }
                .width('100%')
                .height(36)
                .backgroundColor(act.id === KETTU_ALLOW_BOT_MCP_OPTION_ID || act.id === 'allow_permanent_register'
                  ? this.palette.controlTint : this.palette.card)
                .border({
                  width: 0.5,
                  color: act.id === KETTU_ALLOW_BOT_MCP_OPTION_ID || act.id === 'allow_permanent_register'
                    ? this.palette.control : this.palette.line,
                })
                .borderRadius(11)
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.runAction(this.current()!, act.id); });
              }, (act: DockActionSpec): string => `${this.current()!.id}-ex-${act.id}`);
            }
            .width('100%');
          }
        }
      }
      .width('100%')
      .enabled(!this.answersWait)
      .opacity(this.answersWait ? ANSWER_WAIT_OPACITY : 1)
      .onAreaChange((): void => this.pause.buttonsMoved());
  }

  build() {
    if (this.current() !== undefined) {
      if (this.flat) {
        Column() {
          this.DockBody();
        }
        .width('100%');
      } else if (this.inSheet) {
        Column() {
          this.DockBody();
        }
        .width('100%')
        .padding({ left: 13, right: 13, top: 12, bottom: 12 })
        .borderRadius(18)
        .backgroundColor(this.palette.card)
        .border({
          width: 0.5,
          color: this.palette.line,
        });
      } else {
        Column() {
          this.DockBody();
        }
        .width('100%')
        .padding({ left: 13, right: 13, top: 12, bottom: 12 })
        .borderRadius(22)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
          policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
          colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          inactiveColor: this.palette.tray,
        })
        .border({
          width: this.current()!.calm ? 0.5 : 1,
          color: this.current()!.calm ? this.palette.line : this.palette.attRing,
        })
        .shadow({ radius: 14, color: this.isDark ? '#44000000' : '#1A000000', offsetY: 4 })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 24 })
            .onActionEnd((event: GestureEvent): void => {
              if (this.requests.length <= 1) return;
              if (event.offsetX < -24) this.stepPage(1);
              else if (event.offsetX > 24) this.stepPage(-1);
            }),
        );
      }
    }
  }
}
