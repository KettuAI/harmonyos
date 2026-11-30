// Reactive root application store coordinating hosts, sessions, threads, pairing, and preferences.

import {
  applyThreadPatch,
  ArtifactSummary,
  BotSummary,
  createDemoArtifacts,
  createDemoBots,
  createDemoHosts,
  createDemoPlanLimits,
  createDemoSessions,
  createDemoThreads,
  ConversationRow,
  ConversationRows,
  HostSummary,
  HostSignal,
  PairedHost,
  encodeBase64Url,
  HostConnectionKind,
  parsePairingLink,
  QueuedMessage,
  QuestionAnswer,
  SessionConfig,
  RELAY_URL,
  SessionSummary,
  SessionThread,
  ThreadEntry,
  ToolTimes,
  UsagePlanLimit,
} from '@kettu/kit';
import { accountSession } from './AccountState';
import { util } from '@kit.ArkTS';
import { deviceInfo } from '@kit.BasicServicesKit';
import type { LiveAgent, LiveProject, LiveSessionRequest, LiveSessionUpdate } from './LiveSessions';
import { HostSessions } from './HostSessions';
import { LiveHost } from './LiveHost';
import type { NativeHostCallbacks } from './LiveHost';
import { withSessionChanges, withThread } from './SessionUpdates';
import type { AppLanguage } from '../theme/Strings';
import { readDraft, writeDraft } from './DraftStore';
import type { HeldMessage, SessionDraft } from './DraftStore';
import type { OptimisticReceipt } from './OptimisticSend';

export type ThemePreference = 'system' | 'light' | 'dark';
export type LanguagePreference = 'system' | AppLanguage;
export type OnboardingStep = 'welcome' | 'pair';

/** Maps a system language tag (e.g. zh-Hans, en-Latn-US) to a supported app language. */
export function resolveLanguage(preference: LanguagePreference, systemLanguage: string): AppLanguage {
  if (preference !== 'system') {
    return preference;
  }
  return systemLanguage.toLowerCase().startsWith('zh') ? 'zh-CN' : 'en';
}

export interface PreparedSessionInfo {
  id: string;
  config: SessionConfig[];
}

export interface PairingFlowState {
  active: boolean;
  step: 'input' | 'connecting' | 'verifying' | 'paired' | 'error';
  verificationCode: string;
  errorMessage: string;

}

interface LiveSessionTarget {
  client: HostSessions;
  id: string;
}

interface DeferredConfig {
  value: string | boolean;
}

@Observed
export class AppStore {
  demoMode: boolean = false;
  themePreference: ThemePreference = 'system';
  languagePreference: LanguagePreference = 'system';
  // Set once the onboarding is left (paired, demo, or "Skip for now"), as Android's finishWelcome().
  onboardingFinished: boolean = false;
  onboardingStep: OnboardingStep = 'welcome';
  textSizeIndex: number = 2;
  relayUrl: string = RELAY_URL;

  hosts: HostSummary[] = [];
  sessions: SessionSummary[] = [];
  threads: Record<string, SessionThread> = {};
  planLimits: UsagePlanLimit[] = [];
  bots: BotSummary[] = [];
  artifacts: ArtifactSummary[] = [];

  selectedHostId: string | null = null;
  searchQuery: string = '';
  // The search field under the top bar, opened by the search button (Android opens a Search route).
  searchActive: boolean = false;
  // The GitHub star card on the You screen, dismissed for the rest of the run.
  starDismissed: boolean = false;
  activeSessionId: string | null = null;
  // User-chosen device name shown to paired computers; null falls back to the device model.
  chosenDeviceName: string | null = null;

  pairing: PairingFlowState = {
    active: false,
    step: 'input',
    verificationCode: '',
    errorMessage: '',
  };

  private savedHosts: Map<string, PairedHost> = new Map();
  private connections: Map<string, LiveHost> = new Map();
  private clients: Map<string, HostSessions> = new Map();
  private pendingPair: LiveHost | null = null;
  private hostGeneration: number = 0;
  private openGeneration: number = 0;
  threadError: string | null = null;
  readySession: string | null = null;
  listError: boolean = false;
  activeThread: SessionThread = { sessionId: '', entries: [], queuedMessages: [] };
  conversation: ConversationRow[] = [];
  toolTimes: ToolTimes = new ToolTimes();
  private readonly conversationBuilder: ConversationRows = new ConversationRows();
  activeSummary: SessionSummary | undefined = undefined;
  activeHost: HostSummary | undefined = undefined;
  draft: string = '';
  heldMessages: HeldMessage[] = [];
  sessionIssue: string = '';
  queuedSend: string = '';
  pageLoading: boolean = false;
  private foreground: boolean = true;
  private cellularOnly: boolean = false;
  private drafts: Map<string, SessionDraft> = new Map();
  private draftTimers: Map<string, number> = new Map();
  private heldTimer: number = -1;
  private flushing: Set<string> = new Set();
  private inFlightHeld: Set<string> = new Set();
  private queueSends: Map<string, string> = new Map();
  private configOverrides: Map<string, Map<string, DeferredConfig>> = new Map();
  private loadingPage: Set<string> = new Set();
  private sessionIssues: Map<string, string> = new Map();

  get hasWorkspace(): boolean {
    return this.demoMode || this.hosts.length > 0;
  }

  get showsOnboarding(): boolean {
    return !this.onboardingFinished && !this.hasWorkspace;
  }

  finishOnboarding(): void {
    this.onboardingFinished = true;
  }

  get needsYouTotal(): number {
    let count = 0;
    for (let i = 0; i < this.sessions.length; i++) {
      const s = this.sessions[i];
      if (s.phase === 'needs_you' || s.pendingRequestCount > 0) {
        count += 1;
      }
    }
    return count;
  }

  enableDemoMode(): void {
    this.closeConnections();
    this.demoMode = true;
    this.selectedHostId = null;
    this.activeSessionId = null;
    this.hosts = createDemoHosts();
    this.sessions = createDemoSessions();
    this.threads = createDemoThreads();
    this.planLimits = createDemoPlanLimits();
    this.bots = createDemoBots();
    this.artifacts = createDemoArtifacts();
  }

  disableDemoMode(): void {
    this.demoMode = false;
    this.hosts = [];
    this.sessions = [];
    this.threads = {};
    this.planLimits = [];
    this.bots = [];
    this.artifacts = [];
    this.activeSessionId = null;
    this.selectedHostId = null;
    void this.restoreHosts();
  }

  findSession(sessionId: string): SessionSummary | undefined {
    for (let i = 0; i < this.sessions.length; i++) {
      if (this.sessions[i].id === sessionId) {
        return this.sessions[i];
      }
    }
    return undefined;
  }

  getThread(sessionId: string): SessionThread {
    const existing = this.threads[sessionId];
    if (existing !== undefined) {
      return existing;
    }
    return {
      sessionId,
      entries: [],
      queuedMessages: [],
    };
  }

  private installThread(id: string, thread: SessionThread): void {
    this.threads = withThread(this.threads, id, withSessionChanges(thread, { sessionId: id }));
    if (id === this.activeSessionId) this.syncActiveThread(id);
  }

  private syncActiveThread(id: string): void {
    const thread = this.getThread(id);
    if (this.activeThread.entries !== thread.entries || this.activeThread.sessionId !== id) {
      this.toolTimes.update(id, thread.entries, Date.now());
      this.conversation = this.conversationBuilder.build(thread.entries);
    }
    const overrides = this.configOverrides.get(id);
    if (overrides === undefined) {
      this.activeThread = thread;
      return;
    }
    const config = (thread.config ?? []).map((item: SessionConfig): SessionConfig => {
      const override = overrides.get(item.id);
      if (override === undefined) return item;
      if (override.value === item.value) {
        overrides.delete(item.id);
        return item;
      }
      return withSessionChanges(item, { value: override.value });
    });
    this.activeThread = withSessionChanges(thread, { config });
  }

  private syncSelection(): void {
    const id = this.activeSessionId;
    this.activeSummary = id === null ? undefined : this.findSession(id);
    this.activeHost = this.hosts.find((host: HostSummary): boolean => host.id === this.activeSummary?.hostId);
  }

  private target(sessionId: string): LiveSessionTarget | undefined {
    const session = this.findSession(sessionId);
    if (session === undefined) return undefined;
    const client = this.clients.get(session.hostId);
    return client === undefined ? undefined : { client, id: sessionId.substring(session.hostId.length + 1) };
  }

  private clearIssue(id: string): void {
    this.sessionIssues.delete(id);
    if (id === this.activeSessionId) this.sessionIssue = '';
  }

  private issue(id: string, code: string): void {
    this.sessionIssues.set(id, code);
    if (id === this.activeSessionId) this.sessionIssue = code;
  }

  private async call(sessionId: string, target: LiveSessionTarget, request: LiveSessionRequest): Promise<boolean> {
    this.clearIssue(sessionId);
    try {
      await target.client.call(request);
      return true;
    } catch {
      this.issue(sessionId, 'action');
      return false;
    }
  }

  async resolvePermission(sessionId: string, requestId: string, optionId: string, note?: string): Promise<void> {
    if (!this.demoMode) {
      const target = this.target(sessionId);
      if (target !== undefined) await this.call(sessionId, target, target.client.wire.respond(target.id, requestId, optionId, note));
      return;
    }
    const current = this.getThread(sessionId);
    const updated = applyThreadPatch(current, {
      type: 'permission.resolve',
      requestId,
      optionId,
    });
    const waiting = updated.entries.some((entry: ThreadEntry): boolean =>
      (entry.permission !== undefined && entry.permission.resolvedOptionId === undefined) ||
      (entry.question !== undefined && !entry.question.submitted));
    this.installThread(sessionId, withSessionChanges(updated, { status: waiting ? 'awaiting_permission' : 'running' }));

    this.sessions = this.sessions.map((s): SessionSummary => {
      if (s.id !== sessionId) {
        return s;
      }
      const nextCount = Math.max(0, s.pendingRequestCount - 1);
      return withSessionChanges(s, {
        pendingRequestCount: nextCount,
        phase: nextCount === 0 ? 'running' : 'needs_you',
        needsYouReason: nextCount === 0 ? undefined : s.needsYouReason,
        updatedAt: Date.now(),
      });
    });
    this.syncSelection();
  }

  async submitQuestion(sessionId: string, requestId: string, answers: QuestionAnswer[]): Promise<void> {
    if (!this.demoMode) {
      const target = this.target(sessionId);
      if (target !== undefined) await this.call(sessionId, target, target.client.wire.answer(target.id, requestId, answers));
      return;
    }
    const question = this.getThread(sessionId).entries.find((entry: ThreadEntry): boolean => entry.question?.requestId === requestId)?.question;
    const selectedIds = answers[0]?.choices.map((index: number): string => question?.choices[index]?.id ?? '') ?? [];
    const current = this.getThread(sessionId);
    const updated = applyThreadPatch(current, {
      type: 'question.submit',
      requestId,
      selectedIds,
      customAnswer: answers[0]?.text,
    });
    const waiting = updated.entries.some((entry: ThreadEntry): boolean =>
      (entry.permission !== undefined && entry.permission.resolvedOptionId === undefined) ||
      (entry.question !== undefined && !entry.question.submitted));
    this.installThread(sessionId, withSessionChanges(updated, { status: waiting ? 'awaiting_permission' : 'ready' }));

    this.sessions = this.sessions.map((s): SessionSummary => {
      if (s.id !== sessionId) {
        return s;
      }
      const nextCount = Math.max(0, s.pendingRequestCount - 1);
      return withSessionChanges(s, {
        pendingRequestCount: nextCount,
        phase: nextCount === 0 ? 'idle' : 'needs_you',
        needsYouReason: nextCount === 0 ? undefined : s.needsYouReason,
        updatedAt: Date.now(),
      });
    });
    this.syncSelection();
  }

  private loadDraft(id: string): SessionDraft {
    const cached = this.drafts.get(id);
    if (cached !== undefined) return cached;
    let draft: SessionDraft = { text: '', held: [] };
    if (!this.demoMode) {
      try { draft = readDraft(id); } catch { this.issue(id, 'draft'); }
    }
    const uncertain = draft.held.filter((item: HeldMessage): boolean => item.sending === true);
    if (uncertain.length > 0) {
      draft = { text: uncertain.map((item: HeldMessage): string => item.text).concat([draft.text]).filter(Boolean).join('\n\n'),
        held: draft.held.filter((item: HeldMessage): boolean => item.sending !== true) };
      this.issue(id, 'delivery');
    }
    this.drafts.set(id, draft);
    return draft;
  }

  setDraft(id: string, text: string): void {
    const state = this.loadDraft(id);
    if (state.text === text) return;
    this.updateDraft(id, { text, held: state.held });
    if (this.demoMode) return;
    clearTimeout(this.draftTimers.get(id));
    this.draftTimers.set(id, setTimeout((): void => { void this.persistDraft(id); }, 1000));
  }

  private updateDraft(id: string, draft: SessionDraft): void {
    this.drafts.set(id, draft);
    if (id === this.activeSessionId) {
      this.draft = draft.text;
      this.heldMessages = draft.held;
    }
  }

  private async persistDraft(id: string): Promise<boolean> {
    clearTimeout(this.draftTimers.get(id));
    this.draftTimers.delete(id);
    try {
      if (!this.demoMode) await writeDraft(id, this.loadDraft(id));
      return true;
    } catch {
      this.issue(id, 'draft');
      return false;
    }
  }

  private putBack(id: string, text: string): void {
    const current = this.loadDraft(id).text;
    this.setDraft(id, current.length > 0 ? `${text}\n\n${current}` : text);
    void this.persistDraft(id);
  }

  private async queueHeld(sessionId: string, message: string): Promise<boolean> {
    const state = this.loadDraft(sessionId);
    const item: HeldMessage = { id: util.generateRandomUUID(), text: message };
    this.updateDraft(sessionId, { text: state.text, held: state.held.concat([item]) });
    if (!await this.persistDraft(sessionId)) {
      const current = this.loadDraft(sessionId);
      this.updateDraft(sessionId, { text: current.text, held: current.held.filter((held: HeldMessage): boolean => held.id !== item.id) });
      this.putBack(sessionId, message);
      return false;
    }
    if (this.demoMode) {
      setTimeout((): void => {
        if (!this.demoMode) return;
        this.hosts = this.hosts.map((host: HostSummary): HostSummary => host.id === this.findSession(sessionId)?.hostId
          ? withSessionChanges(host, { signal: 'connected', connection: 'direct', restoredAt: Date.now() }) : host);
        this.syncSelection();
        this.scheduleHeld(sessionId);
      }, 2000);
    }
    return true;
  }

  async removeHeld(id: string, itemId: string): Promise<void> {
    if (this.inFlightHeld.has(itemId)) return;
    const current = this.loadDraft(id);
    const removed = current.held.find((item: HeldMessage): boolean => item.id === itemId);
    if (removed === undefined) return;
    this.updateDraft(id, { text: current.text, held: current.held.filter((item: HeldMessage): boolean => item.id !== itemId) });
    if (!await this.persistDraft(id)) {
      const latest = this.loadDraft(id);
      this.updateDraft(id, { text: latest.text, held: [removed].concat(latest.held) });
    }
  }

  private scheduleHeld(id: string): void {
    if (id !== this.activeSessionId || !this.foreground || this.loadDraft(id).held.length === 0) return;
    clearTimeout(this.heldTimer);
    this.heldTimer = setTimeout((): void => { void this.flushHeld(id); }, 1000);
  }

  private async flushHeld(id: string): Promise<void> {
    if (this.flushing.has(id) || this.activeSessionId !== id || !this.isLive(id) || !this.foreground) return;
    this.flushing.add(id);
    try {
      while (this.activeSessionId === id && this.foreground && this.isLive(id)) {
        const first = this.loadDraft(id).held[0];
        if (first === undefined) break;
        const target = this.target(id);
        this.inFlightHeld.add(first.id);
        try {
          const current = this.loadDraft(id);
          this.updateDraft(id, { text: current.text, held: current.held.map((item: HeldMessage): HeldMessage =>
            item.id === first.id ? { id: item.id, text: item.text, sending: true } : item) });
          if (!await this.persistDraft(id)) {
            const latest = this.loadDraft(id);
            this.updateDraft(id, { text: latest.text, held: latest.held.map((item: HeldMessage): HeldMessage =>
              item.id === first.id ? { id: item.id, text: item.text } : item) });
            break;
          }
          if (this.demoMode) {
            this.addDemoMessage(id, first.text, false);
          } else if (target !== undefined) {
            await target.client.call(target.client.wire.queueText(target.id, first.text));
          } else break;
          const latest = this.loadDraft(id);
          this.updateDraft(id, { text: latest.text, held: latest.held.filter((item: HeldMessage): boolean => item.id !== first.id) });
          if (!await this.persistDraft(id)) {
            this.putBack(id, first.text);
            this.issue(id, 'delivery');
            break;
          }
        } catch (error) {
          this.inFlightHeld.delete(first.id);
          if ((error as Error).message === 'offline') {
            const current = this.loadDraft(id);
            this.updateDraft(id, { text: current.text, held: current.held.map((item: HeldMessage): HeldMessage =>
              item.id === first.id ? { id: item.id, text: item.text } : item) });
            await this.persistDraft(id);
            break;
          }
          const latest = this.loadDraft(id);
          this.updateDraft(id, { text: latest.text, held: latest.held.filter((item: HeldMessage): boolean => item.id !== first.id) });
          this.putBack(id, first.text);
          this.issue(id, 'send');
        } finally {
          this.inFlightHeld.delete(first.id);
        }
      }
    } finally {
      this.flushing.delete(id);
    }
  }

  async sendMessage(sessionId: string, text: string, action: 'send' | 'now' | 'deny' = 'send'): Promise<boolean> {
    const trimmed = text.trim();
    if (trimmed.length === 0 || !this.canSend(sessionId)) {
      return false;
    }
    const target = this.target(sessionId);
    if (!this.demoMode && target === undefined && this.isLive(sessionId)) return false;
    const taken = this.loadDraft(sessionId).text;
    this.clearIssue(sessionId);
    if (taken.trim() === trimmed) this.setDraft(sessionId, '');
    if (!this.isLive(sessionId) || this.loadDraft(sessionId).held.length > 0) {
      const saved = await this.queueHeld(sessionId, trimmed);
      if (this.isLive(sessionId)) this.scheduleHeld(sessionId);
      return saved;
    }
    if (this.demoMode) {
      this.addDemoMessage(sessionId, trimmed, this.running(sessionId) && action === 'send');
      return true;
    }
    if (target === undefined) return false;
    const client = target.client;
    const wire = client.wire;
    const current = wire.thread(target.id) ?? this.getThread(sessionId);
    const running = current.status === 'running' || current.status === 'awaiting_permission' || wire.hasOptimistic(target.id);
    const reject = action === 'deny' ? current.entries.find((entry) => entry.permission !== undefined &&
      entry.permission.resolvedOptionId === undefined && entry.permission.options.some((opt) => opt.tone === 'danger'))?.permission : undefined;
    const option = reject?.options.find((opt) => opt.kind === 'reject_once') ??
      reject?.options.find((opt) => opt.kind === 'reject_always') ?? reject?.options.find((opt) => opt.tone === 'danger');
    const steered = action === 'now';
    const optimisticId = !running || steered ? `optimistic:${util.generateRandomUUID()}` : undefined;
    const receipt: OptimisticReceipt = { echoed: false };
    if (optimisticId !== undefined) {
      const thread = wire.beginOptimistic(target.id, optimisticId, trimmed, steered, Date.now(), receipt);
      if (thread !== undefined) this.installThread(sessionId, thread);
    }
    let accepted = false;
    try {
      if (reject !== undefined && option !== undefined) {
        await client.call(wire.respond(target.id, reject.requestId, option.optionId, option.takesNote ? trimmed : undefined));
        if (option.takesNote) return true;
      }
      if (running || action !== 'send') {
        const update = await client.call(wire.queueText(target.id, trimmed));
        accepted = true;
        if (action !== 'send' && update.ack?.itemId) await this.sendNow(sessionId, target, update.ack.itemId);
      } else {
        await client.call(wire.sendText(target.id, trimmed));
      }
      return true;
    } catch (error) {
      if (optimisticId !== undefined) wire.rollbackOptimistic(target.id, optimisticId);
      const thread = wire.thread(target.id);
      if (thread !== undefined) this.installThread(sessionId, thread);
      if (!receipt.echoed && !accepted) {
        if ((error as Error).message === 'offline' && this.canSend(sessionId) && !this.isLive(sessionId)) {
          return await this.queueHeld(sessionId, trimmed);
        }
        this.putBack(sessionId, taken.trim() === trimmed ? taken : trimmed);
      }
      this.issue(sessionId, 'send');
      return false;
    }
  }

  private addDemoMessage(sessionId: string, text: string, queued: boolean): void {
    const current = this.getThread(sessionId);
    let updated: SessionThread;
    if (queued) {
      updated = applyThreadPatch(current, { type: 'queue.push', id: util.generateRandomUUID(), text });
    } else {
      updated = applyThreadPatch(current, {
        type: 'entry.add',
        entry: {
          id: `u-${util.generateRandomUUID()}`,
          kind: 'user',
          createdAt: Date.now(),
          text,
        },
      });
    }
    this.installThread(sessionId, updated);

    this.sessions = this.sessions.map((s): SessionSummary => {
      if (s.id !== sessionId) {
        return s;
      }
      return withSessionChanges(s, { updatedAt: Date.now(), unread: false });
    });
    this.syncSelection();
  }

  running(id: string): boolean {
    const status = this.getThread(id).status;
    const session = this.findSession(id);
    return status === 'running' || status === 'awaiting_permission' ||
      (status === undefined && (session?.phase === 'running' || session?.needsYouReason === 'awaiting_permission'));
  }

  isLive(id: string): boolean {
    const host = this.hosts.find((host: HostSummary): boolean => host.id === this.findSession(id)?.hostId);
    return this.signal(host) === 'connected' && (this.demoMode || this.readySession === id);
  }

  private signal(host?: HostSummary): HostSignal {
    return host?.signal ?? (host !== undefined && host.connection !== 'offline' ? 'connected' : 'offline');
  }

  canSend(id: string): boolean {
    const session = this.findSession(id);
    if (session === undefined) return false;
    const status = this.getThread(id).status;
    if (status === 'starting' || status === 'closed' || status === 'auth_required') return false;
    const signal = this.signal(this.hosts.find((host: HostSummary): boolean => host.id === session.hostId));
    return this.isLive(id) || signal === 'reconnecting' || signal === 'connecting';
  }

  async setConfig(id: string, optionId: string, value: string | boolean): Promise<void> {
    const thread = this.getThread(id);
    const option = thread.config?.find((item: SessionConfig): boolean => item.id === optionId);
    if (option === undefined || (option.idleOnly === true && this.running(id))) return;
    if (this.demoMode) {
      this.installThread(id, withSessionChanges(thread, {
        config: thread.config?.map((item: SessionConfig): SessionConfig =>
          item.id === optionId ? withSessionChanges(item, { value }) : item),
      }));
      return;
    }
    const target = this.target(id);
    if (target === undefined || !this.isLive(id)) return;
    let overrides = this.configOverrides.get(id);
    if (overrides === undefined) {
      overrides = new Map();
      this.configOverrides.set(id, overrides);
    }
    const override: DeferredConfig = { value };
    overrides.set(optionId, override);
    if (id === this.activeSessionId) this.syncActiveThread(id);
    const ok = await this.call(id, target, target.client.wire.setConfig(target.id, optionId, value));
    const clear = (): void => {
      if (overrides?.get(optionId) !== override) return;
      overrides.delete(optionId);
      if (id === this.activeSessionId) this.syncActiveThread(id);
    };
    if (ok) setTimeout(clear, 3000);
    else clear();
  }

  async sessionAction(id: string, action: 'cancel' | 'resumeQueue' | 'retry'): Promise<void> {
    if (!this.isLive(id)) return;
    const thread = this.getThread(id);
    if (this.demoMode) {
      if (action === 'cancel') {
        this.installThread(id, withSessionChanges(thread, { status: 'ready' }));
        this.sessions = this.sessions.map((session: SessionSummary): SessionSummary =>
          session.id === id ? withSessionChanges(session, { phase: 'idle', pendingRequestCount: 0 }) : session);
        this.syncSelection();
      }
      if (action === 'resumeQueue') this.installThread(id, withSessionChanges(thread, { queuePaused: false }));
      return;
    }
    const target = this.target(id);
    if (target !== undefined) await this.call(id, target, target.client.wire.sessionAction(action, target.id));
  }

  private async sendNow(id: string, target: LiveSessionTarget, itemId: string): Promise<void> {
    if (this.queueSends.has(id)) throw new Error('A queued message is already being sent');
    this.queueSends.set(id, itemId);
    if (id === this.activeSessionId) this.queuedSend = itemId;
    try {
      await target.client.call(target.client.wire.queueAction('sendNow', target.id, itemId));
    } finally {
      this.queueSends.delete(id);
      if (id === this.activeSessionId) this.queuedSend = '';
    }
  }

  async queueAction(id: string, item: QueuedMessage, action: 'sendNow' | 'edit' | 'remove'): Promise<void> {
    if (!this.isLive(id) || (action === 'edit' && item.textOnly !== true)) return;
    this.clearIssue(id);
    if (this.demoMode) {
      const thread = this.getThread(id);
      this.installThread(id, withSessionChanges(thread, { queuedMessages: thread.queuedMessages.filter((row) => row.id !== item.id) }));
      if (action === 'sendNow') this.addDemoMessage(id, item.text, false);
      if (action === 'edit') this.putBack(id, item.text);
      return;
    }
    const target = this.target(id);
    if (target === undefined) return;
    try {
      if (action === 'sendNow') await this.sendNow(id, target, item.id);
      else await target.client.call(target.client.wire.queueAction('unqueue', target.id, item.id));
      if (action === 'edit') this.putBack(id, item.text);
    } catch {
      this.issue(id, 'action');
    }
  }

  async loadOlder(id: string): Promise<void> {
    const target = this.target(id);
    const before = this.getThread(id).older;
    if (target === undefined || before === undefined || !this.isLive(id) || this.loadingPage.has(id)) return;
    this.loadingPage.add(id);
    if (id === this.activeSessionId) this.pageLoading = true;
    try {
      await this.call(id, target, target.client.wire.page(target.id, before));
    } finally {
      this.loadingPage.delete(id);
      if (id === this.activeSessionId) this.pageLoading = false;
    }
  }

  setForeground(foreground: boolean): void {
    this.foreground = foreground;
    for (const link of this.connections.values()) link.setForeground(foreground);
    const active = this.activeSessionId;
    if (active === null) return;
    if (foreground) this.scheduleHeld(active);
    else if (this.draftTimers.has(active)) void this.persistDraft(active);
  }

  networkChanged(cellularOnly: boolean): void {
    this.cellularOnly = cellularOnly;
    for (const link of this.connections.values()) link.networkChanged(cellularOnly);
  }

  closeConnections(): void {
    this.hostGeneration++;
    this.closePairingSheet();
    this.closeSession();
    for (const client of this.clients.values()) { client.close(); }
    this.clients.clear();
    for (const link of this.connections.values()) { link.disconnect(); }
    this.connections.clear();
    this.listError = false;
  }

  private receiveUpdate(hostId: string, update: LiveSessionUpdate): void {
    if (update.sessions) {
      this.sessions = this.sessions.filter((s: SessionSummary) => s.hostId !== hostId)
        .concat(update.sessions.map((s: SessionSummary) =>
          withSessionChanges(s, { id: hostId + '/' + s.id })));
      this.syncSelection();
    }
    const thread = update.thread;
    if (thread) {
      const id = hostId + '/' + thread.sessionId;
      this.installThread(id, thread);
    }
    if (update.removedSessionId && this.activeSessionId === hostId + '/' + update.removedSessionId) {
      this.closeSession();
    }
    if (update.resyncSessionId && !update.error?.requestId &&
        this.activeSessionId === hostId + '/' + update.resyncSessionId && this.readySession === this.activeSessionId) {
      this.readySession = null;
      void this.loadSession(this.activeSessionId, true);
    }
  }

  closeSession(): void {
    this.openGeneration++;
    const id = this.activeSessionId;
    this.activeSessionId = null;
    this.readySession = null;
    this.threadError = null;
    this.sessionIssue = '';
    this.activeThread = { sessionId: '', entries: [], queuedMessages: [] };
    this.conversation = [];
    this.toolTimes.update('', [], Date.now());
    this.syncSelection();
    this.draft = '';
    this.heldMessages = [];
    this.queuedSend = '';
    this.pageLoading = false;
    clearTimeout(this.heldTimer);
    if (id === null) { return; }
    if (this.draftTimers.has(id)) void this.persistDraft(id);
    const hostId = id.split('/')[0];
    const client = this.clients.get(hostId);
    if (client) {
      void client.call(client.wire.unwatchSession(id.substring(hostId.length + 1))).catch(() => {});
      void client.call(client.wire.show([])).catch(() => {});
    }
  }

  async openSession(id: string): Promise<void> {
    if (this.activeSessionId === id) return;
    this.closeSession();
    this.activeSessionId = id;
    this.syncSelection();
    this.syncActiveThread(id);
    this.updateDraft(id, this.loadDraft(id));
    this.sessionIssue = this.sessionIssues.get(id) ?? '';
    this.queuedSend = this.queueSends.get(id) ?? '';
    this.pageLoading = this.loadingPage.has(id);
    this.scheduleHeld(id);
    if (this.demoMode) { return; }
    if (this.signal(this.activeHost) === 'connected') await this.loadSession(id);
  }

  private async loadSession(id: string, snapshotOnly: boolean = false): Promise<void> {
    if (this.activeSessionId !== id) return;
    this.threadError = null;
    const generation = this.openGeneration;
    const target = this.target(id);
    if (target === undefined) {
      this.threadError = id;
      return;
    }
    const client = target.client;
    try {
      const requests = snapshotOnly ? [client.wire.snapshotSession(target.id)] : client.wire.openSession(target.id);
      await Promise.all(requests.map((request) => client.call(request)));
      if (generation === this.openGeneration && this.activeSessionId === id) {
        this.readySession = id;
        if (!snapshotOnly) void client.call(client.wire.show([target.id])).catch((): void => {});
        this.scheduleHeld(id);
      }
    } catch {
      if (generation === this.openGeneration && this.signal(this.activeHost) === 'connected') this.threadError = id;
    }
  }

  async retrySession(id: string): Promise<void> {
    const session = this.findSession(id);
    if (session !== undefined && this.signal(this.activeHost) !== 'connected') {
      await this.reconnect(session.hostId);
      return;
    }
    if (!this.demoMode) await this.loadSession(id);
  }

  async availableAgents(hostId: string): Promise<LiveAgent[]> {
    const client = this.clients.get(hostId);
    if (!client) { throw new Error('Host is offline'); }
    return (await client.call(client.wire.listAgents())).agents ?? [];
  }

  // The projects registered on a host, as New session's project menu lists them. Hosts before
  // projects.list answer unknown_method: an empty list rather than a failure.
  async listProjects(hostId: string): Promise<LiveProject[]> {
    const client = this.clients.get(hostId);
    if (!client) { throw new Error('Host is offline'); }
    try {
      return (await client.call(client.wire.listProjects())).projects ?? [];
    } catch (error) {
      if ((error as Error).message.includes('unknown_method')) { return []; }
      throw error instanceof Error ? error : new Error('Host request failed');
    }
  }

  // Opens the prepared session New session's menus read their options from. Hosts before
  // sessions.prepare answer unknown_method: no config, and the session starts without one.
  async prepareSession(hostId: string, agentId: string, path: string | null,
    options: Record<string, string | boolean> = {}): Promise<PreparedSessionInfo | null> {
    const client = this.clients.get(hostId);
    if (!client) { throw new Error('Host is offline'); }
    try {
      const response = await client.call(client.wire.prepareSession(agentId, path, options));
      if (response.preparedSessionId === undefined) { return null; }
      return { id: response.preparedSessionId, config: response.preparedConfig ?? [] };
    } catch (error) {
      if ((error as Error).message.includes('unknown_method')) { return null; }
      throw error instanceof Error ? error : new Error('Host request failed');
    }
  }

  // Sets one option of the prepared session, so its menus follow what was picked.
  async setPreparedConfig(hostId: string, sessionId: string, optionId: string, value: string | boolean): Promise<void> {
    const client = this.clients.get(hostId);
    if (!client) { return; }
    try { await client.call(client.wire.setConfig(sessionId, optionId, value)); } catch { /* A hint, not a command. */ }
  }

  // Removes the prepared session New session's page leaves unused; one already started is left.
  async discardSession(hostId: string, sessionId: string): Promise<void> {
    const client = this.clients.get(hostId);
    if (!client) { return; }
    try { await client.call(client.wire.discardSession(sessionId)); } catch { /* The host drops it with the connection. */ }
  }

  async createSession(hostId: string, agentId: string, path: string | null,
    options: Record<string, string | boolean> = {}, promptText?: string, preparedId?: string): Promise<string> {
    const client = this.clients.get(hostId);
    if (!client) { throw new Error('Host is offline'); }
    const response = await client.call(client.wire.createSession(agentId, path, options, promptText, preparedId));
    if (!response.summary) { throw new Error('Missing session'); }
    return hostId + '/' + response.summary.id;
  }

  async refreshSessions(): Promise<void> {
    this.listError = false;
    await this.restoreHosts();
    await Promise.all(this.hosts.filter((host: HostSummary): boolean => this.signal(host) === 'connected')
      .map(async (host: HostSummary): Promise<void> => {
        const client = this.clients.get(host.id);
        if (client === undefined) return;
        try { await client.call(client.wire.listSessions()); }
        catch { this.listError = true; }
    }));
  }

  openPairingSheet(): void {
    this.closePairingSheet();
    this.pairing = { active: true, step: 'input', verificationCode: '', errorMessage: '' };
  }

  closePairingSheet(): void {
    const link = this.pendingPair;
    this.pendingPair = null;
    link?.disconnect();
    this.pairing = { active: false, step: 'input', verificationCode: '', errorMessage: '' };
  }
  private hostSummary(host: PairedHost, connection: HostConnectionKind, signal: HostSignal, reason?: string): HostSummary {
    const previous = this.hosts.find((row: HostSummary): boolean => row.id === host.id);
    return {
      id: host.id, name: host.name, version: host.version,
      platform: host.platform === 'darwin' ? 'darwin' : host.platform === 'win32' ? 'win32' : 'linux',
      connection, signal, connectionReason: reason, latencyMs: null, addresses: host.addresses.map((address) => address.host),
      activeSessions: 0, needsYouCount: 0, pairedAt: previous?.pairedAt ?? Date.now(),
      restoredAt: signal === 'connected' && previous?.signal === 'reconnecting' ? Date.now() : previous?.restoredAt,
    };
  }

  private showHost(host: PairedHost, signal: HostSignal, reason?: string): void {
    const next = this.hostSummary(host, signal === 'connected' ? host.route : 'offline', signal, reason);
    if (this.hosts.some((row: HostSummary): boolean => row.id === host.id)) {
      this.hosts = this.hosts.map((row: HostSummary): HostSummary => row.id === host.id ? next : row);
    } else {
      this.hosts = this.hosts.concat([next]);
    }
    this.syncSelection();
  }

  private newLink(id: string): LiveHost {
    const model = deviceInfo.marketName || deviceInfo.productModel || 'HarmonyOS';
    const callbacks: NativeHostCallbacks = {
      onReceive: (raw: string): void => {
        if (this.connections.get(id) !== link) return;
        const value = JSON.parse(raw) as Record<string, Object>;
        const active = this.activeSessionId;
        if (value['type'] === 'resync' && active?.startsWith(id + '/') && this.readySession === active) {
          this.readySession = null;
          void this.loadSession(active, true);
        } else {
          this.clients.get(id)?.receive(raw);
        }
      },
      onDisconnect: (): void => {
        if (this.connections.get(id) !== link) { return; }
        this.connections.delete(id);
        this.clients.get(id)?.close();
        this.clients.delete(id);
        const host = this.savedHosts.get(id);
        if (host && !this.demoMode) { this.showHost(host, 'unreachable'); }
        if (this.activeSessionId?.startsWith(id + '/')) this.readySession = null;
      },
      onState: (signal: HostSignal, reason?: string): void => {
        if (this.connections.get(id) !== link || this.demoMode || signal === 'connected') return;
        const host = this.savedHosts.get(id);
        if (host === undefined) return;
        this.showHost(host, signal, reason);
        if (this.activeSessionId?.startsWith(id + '/')) this.threadError = null;
      },
      onConnected: (host: PairedHost, resumed: boolean, deviceId: string): void => {
        if (this.connections.get(id) === link) this.connected(host, resumed, deviceId);
      },
      onVerificationCode: (code: string): void => {
        if (this.pendingPair === link) {
          this.pairing = { active: true, step: 'verifying', verificationCode: code, errorMessage: '' };
        }
      },
    };
    const link: LiveHost = new LiveHost({
      appVersion: '0.0.1', osVersion: deviceInfo.osFullName || 'HarmonyOS',
      device: { name: this.chosenDeviceName || model, model },
      account: accountSession.state.reading?.account.id,
      getRelayToken: async (): Promise<string | null> => (await accountSession.relayToken())?.token ?? null,
    }, callbacks);
    link.setForeground(this.foreground);
    link.networkChanged(this.cellularOnly);
    return link;
  }

  private connected(host: PairedHost, resumed: boolean, deviceId: string): void {
    const client = this.clients.get(host.id);
    if (client === undefined) return;
    this.savedHosts.set(host.id, host);
    client.wire.identify(host.name, deviceId, resumed);
    this.showHost(host, 'connected');
    const active = this.activeSessionId;
    if (active?.startsWith(host.id + '/')) {
      if (!resumed || this.readySession !== active) {
        this.openGeneration++;
        this.readySession = null;
        void this.loadSession(active);
      } else {
        this.scheduleHeld(active);
      }
    }
    if (resumed) return;
    void client.call(client.wire.listSessions()).catch(() => {
      if (this.clients.get(host.id) === client) { this.listError = true; }
    });
  }

  async restoreHosts(): Promise<void> {
    const generation = this.hostGeneration;
    try {
      const hosts = await LiveHost.loadPairedHosts();
      if (this.demoMode || generation !== this.hostGeneration) { return; }
      for (const host of hosts) {
        if (this.connections.has(host.id)) { continue; }
        this.savedHosts.set(host.id, host);
        this.showHost(host, 'connecting');
        void this.reconnect(host.id);
      }
    } catch { this.listError = true; }
  }

  async reconnect(id: string): Promise<void> {
    const host = this.savedHosts.get(id);
    if (this.demoMode || !host) { return; }
    const existing = this.connections.get(id);
    if (existing !== undefined) {
      existing.retry();
      return;
    }
    const link = this.newLink(id);
    this.connections.set(id, link);
    this.clients.set(id, new HostSessions(id, host.name, (raw: string): Promise<void> => link.send(raw),
      (update: LiveSessionUpdate): void => this.receiveUpdate(id, update)));
    try {
      await link.connect(host);
    } catch {
      if (this.connections.get(id) === link) {
        this.connections.delete(id);
        this.clients.get(id)?.close();
        this.clients.delete(id);
        link.disconnect();
        this.showHost(host, 'unreachable');
      }
    }
  }

  async submitPairingLink(rawLink: string): Promise<boolean> {
    this.closePairingSheet();
    const parsed = parsePairingLink(rawLink.trim());
    if (!parsed) {
      this.pairing = { active: true, step: 'error', verificationCode: '', errorMessage: 'invalid_link' };
      return false;
    }
    const id = encodeBase64Url(parsed.hostKey);
    const link = this.newLink(id);
    this.pendingPair = link;
    this.pairing = { active: true, step: 'connecting', verificationCode: '', errorMessage: '' };
    try {
      const host = await link.pair(rawLink.trim());
      if (this.pendingPair !== link) { return false; }
      this.pendingPair = null;
      if (this.demoMode) { this.disableDemoMode(); }
      const existing = this.connections.get(host.id);
      this.connections.delete(host.id);
      existing?.disconnect();
      this.clients.get(host.id)?.close();
      this.clients.delete(host.id);
      link.disconnect();
      this.savedHosts.set(host.id, host);
      this.showHost(host, 'connecting');
      await this.reconnect(host.id);
      this.finishOnboarding();
      this.closePairingSheet();
      return true;
    } catch {
      if (this.pendingPair === link) {
        this.pendingPair = null;
        this.pairing = { active: true, step: 'error', verificationCode: '', errorMessage: 'connection' };
      }
      return false;
    }
  }

  confirmPairing(): void {
    this.pendingPair?.confirmPairing(true);
    this.pairing = { active: true, step: 'connecting', verificationCode: '', errorMessage: '' };
  }

  async removeHost(hostId: string): Promise<void> {
    if (!this.demoMode) {
      try { await LiveHost.forgetHost(hostId); } catch {
        this.listError = true;
        return;
      }
      this.savedHosts.delete(hostId);
      const link = this.connections.get(hostId);
      this.connections.delete(hostId);
      this.clients.get(hostId)?.close();
      this.clients.delete(hostId);
      link?.disconnect();
      const retained: Record<string, SessionThread> = {};
      for (const id of Object.keys(this.threads)) {
        if (!id.startsWith(hostId + '/')) { retained[id] = this.threads[id]; }
      }
      this.threads = retained;
      if (this.activeSessionId?.startsWith(hostId + '/')) { this.closeSession(); }
    }
    this.hosts = this.hosts.filter((h) => h.id !== hostId);
    this.sessions = this.sessions.filter((s) => s.hostId !== hostId);
    this.syncSelection();
    if (this.selectedHostId === hostId) {
      this.selectedHostId = null;
    }
  }
}
