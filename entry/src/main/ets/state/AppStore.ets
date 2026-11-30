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
  EffortLevel,
  HostSummary,
  PairedHost,
  encodeBase64Url,
  HostConnectionKind,
  parsePairingLink,
  PermissionMode,
  RELAY_URL,
  SessionSummary,
  SessionThread,
  UsagePlanLimit,
} from '@kettu/kit';
import { accountSession } from './AccountState';
import { deviceInfo } from '@kit.BasicServicesKit';
import type { LiveAgent, LiveSessionUpdate } from './LiveSessions';
import { HostSessions } from './HostSessions';
import { LiveHost } from './LiveHost';
import { withSessionChanges, withThread } from './SessionUpdates';
import type { AppLanguage } from '../theme/Strings';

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

export interface PairingFlowState {
  active: boolean;
  step: 'input' | 'connecting' | 'verifying' | 'paired' | 'error';
  verificationCode: string;
  errorMessage: string;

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

  resolvePermission(sessionId: string, requestId: string, optionId: string): void {
    const current = this.getThread(sessionId);
    const updated = applyThreadPatch(current, {
      type: 'permission.resolve',
      requestId,
      optionId,
    });
    this.threads = withThread(this.threads, sessionId, updated);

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
  }

  submitQuestion(sessionId: string, requestId: string, selectedIds: string[], customAnswer?: string): void {
    const current = this.getThread(sessionId);
    const updated = applyThreadPatch(current, {
      type: 'question.submit',
      requestId,
      selectedIds,
      customAnswer,
    });
    this.threads = withThread(this.threads, sessionId, updated);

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
  }

  async sendMessage(sessionId: string, text: string): Promise<boolean> {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return false;
    }
    const session = this.findSession(sessionId);
    if (!this.demoMode) {
      if (!session || !this.canSend(sessionId)) { return false; }
      const client = this.clients.get(session.hostId);
      if (!client) { return false; }
      const rawId = sessionId.substring(session.hostId.length + 1);
      try {
        await client.call(session.phase === 'running'
          ? client.wire.queueText(rawId, trimmed) : client.wire.sendText(rawId, trimmed));
        return true;
      } catch {
        return false;
      }
    }
    const current = this.getThread(sessionId);
    let updated: SessionThread;
    if (session !== undefined && session.phase === 'running') {
      updated = applyThreadPatch(current, { type: 'queue.push', text: trimmed });
    } else {
      updated = applyThreadPatch(current, {
        type: 'entry.add',
        entry: {
          id: `u-${Date.now()}`,
          kind: 'user',
          createdAt: Date.now(),
          text: trimmed,
        },
      });
    }
    this.threads = withThread(this.threads, sessionId, updated);

    this.sessions = this.sessions.map((s): SessionSummary => {
      if (s.id !== sessionId) {
        return s;
      }
      return withSessionChanges(s, { updatedAt: Date.now(), unread: false });
    });
    return true;
  }

  updateSessionControls(sessionId: string, effort: EffortLevel, permissionMode: PermissionMode): void {
    this.sessions = this.sessions.map((s): SessionSummary => {
      if (s.id !== sessionId) {
        return s;
      }
      return withSessionChanges(s, { effort, permissionMode });
    });
  }

  canSend(id: string): boolean {
    return this.demoMode || (this.readySession === id && this.threadError !== id);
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
    }
    const thread = update.thread;
    if (thread) {
      const id = hostId + '/' + thread.sessionId;
      this.threads = withThread(this.threads, id, withSessionChanges(thread, { sessionId: id }));
    }
    if (update.removedSessionId && this.activeSessionId === hostId + '/' + update.removedSessionId) {
      this.closeSession();
    }
    if (update.resyncSessionId && !update.error?.requestId &&
        this.activeSessionId === hostId + '/' + update.resyncSessionId && this.threadError !== this.activeSessionId) {
      this.threadError = this.activeSessionId;
      this.openSession(this.activeSessionId);
    }
  }

  closeSession(): void {
    this.openGeneration++;
    const id = this.activeSessionId;
    this.activeSessionId = null;
    this.readySession = null;
    this.threadError = null;
    if (id === null) { return; }
    const hostId = id.split('/')[0];
    const client = this.clients.get(hostId);
    if (client) {
      void client.call(client.wire.unwatchSession(id.substring(hostId.length + 1))).catch(() => {});
    }
  }

  async openSession(id: string): Promise<void> {
    this.closeSession();
    this.activeSessionId = id;
    if (this.demoMode) { return; }
    const generation = this.openGeneration;
    const session = this.findSession(id);
    const client = session ? this.clients.get(session.hostId) : undefined;
    if (!session || !client) {
      this.threadError = id;
      return;
    }
    try {
      const requests = client.wire.openSession(id.substring(session.hostId.length + 1));
      await Promise.all(requests.map((request) => client.call(request)));
      if (generation === this.openGeneration) { this.readySession = id; }
    } catch {
      if (generation === this.openGeneration) { this.threadError = id; }
    }
  }

  async retrySession(id: string): Promise<void> {
    const session = this.findSession(id);
    if (session && !this.clients.has(session.hostId)) {
      await this.reconnect(session.hostId);
      return;
    }
    await this.openSession(id);
  }

  async availableAgents(hostId: string): Promise<LiveAgent[]> {
    const client = this.clients.get(hostId);
    if (!client) { throw new Error('Host is offline'); }
    return (await client.call(client.wire.listAgents())).agents ?? [];
  }

  async createSession(hostId: string, agentId: string, path: string | null): Promise<string> {
    const client = this.clients.get(hostId);
    if (!client) { throw new Error('Host is offline'); }
    const response = await client.call(client.wire.createSession(agentId, path));
    if (!response.summary) { throw new Error('Missing session'); }
    return hostId + '/' + response.summary.id;
  }

  async refreshSessions(): Promise<void> {
    this.listError = false;
    await this.restoreHosts();
    await Promise.all(Array.from(this.clients.values()).map(async (client: HostSessions) => {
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
  private hostSummary(host: PairedHost, connection: HostConnectionKind): HostSummary {
    return {
      id: host.id, name: host.name, version: host.version,
      platform: host.platform === 'darwin' ? 'darwin' : host.platform === 'win32' ? 'win32' : 'linux',
      connection, latencyMs: null, addresses: host.addresses.map((address) => address.host),
      activeSessions: 0, needsYouCount: 0, pairedAt: Date.now(),
    };
  }

  private showHost(host: PairedHost, route: HostConnectionKind): void {
    this.hosts = this.hosts.filter((h: HostSummary) => h.id !== host.id).concat([this.hostSummary(host, route)]);
  }

  private newLink(id: string): LiveHost {
    const model = deviceInfo.marketName || deviceInfo.productModel || 'HarmonyOS';
    const link: LiveHost = new LiveHost({
      appVersion: '0.0.1', osVersion: deviceInfo.osFullName || 'HarmonyOS',
      device: { name: this.chosenDeviceName || model, model },
      account: accountSession.state.reading?.account.id,
      getRelayToken: async (): Promise<string | null> => (await accountSession.relayToken())?.token ?? null,
    }, {
      onReceive: (raw: string): void => {
        if (this.connections.get(id) === link) { this.clients.get(id)?.receive(raw); }
      },
      onDisconnect: (): void => {
        if (this.connections.get(id) !== link) { return; }
        this.connections.delete(id);
        this.clients.get(id)?.close();
        this.clients.delete(id);
        const host = this.savedHosts.get(id);
        if (host && !this.demoMode) { this.showHost(host, 'offline'); }
        if (this.activeSessionId?.startsWith(id + '/')) {
          this.readySession = null;
          this.threadError = this.activeSessionId;
        }
      },
      onVerificationCode: (code: string): void => {
        if (this.pendingPair === link) {
          this.pairing = { active: true, step: 'verifying', verificationCode: code, errorMessage: '' };
        }
      },
    });
    return link;
  }

  private activate(host: PairedHost, link: LiveHost): void {
    this.clients.get(host.id)?.close();
    const old = this.connections.get(host.id);
    if (old !== link) { old?.disconnect(); }
    this.connections.set(host.id, link);
    this.savedHosts.set(host.id, host);
    const client = new HostSessions(host.id, host.name, (raw: string) => link.send(raw),
      (update: LiveSessionUpdate): void => this.receiveUpdate(host.id, update));
    this.clients.set(host.id, client);
    this.showHost(host, host.route);
    void client.call(client.wire.listSessions()).then(() => {
      const active = this.activeSessionId;
      if (active && active.startsWith(host.id + '/')) { void this.openSession(active); }
    }).catch(() => {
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
        this.showHost(host, 'offline');
        void this.reconnect(host.id);
      }
    } catch { this.listError = true; }
  }

  async reconnect(id: string): Promise<void> {
    const host = this.savedHosts.get(id);
    if (this.demoMode || !host || this.connections.has(id)) { return; }
    const link = this.newLink(id);
    this.connections.set(id, link);
    try {
      const connected = await link.connect(host);
      if (this.connections.get(id) === link) { this.activate(connected, link); }
    } catch {
      if (this.connections.get(id) === link) { this.connections.delete(id); }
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
      this.activate(host, link);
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
    if (this.selectedHostId === hostId) {
      this.selectedHostId = null;
    }
  }
}
