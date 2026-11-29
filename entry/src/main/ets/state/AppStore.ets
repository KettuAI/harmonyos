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
  linkPairingCode,
  PairingPayload,
  parsePairingLink,
  PermissionMode,
  RELAY_URL,
  SessionSummary,
  SessionThread,
  UsagePlanLimit,
} from '@kettu/kit';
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
  step: 'input' | 'verifying' | 'paired' | 'error';
  verificationCode: string;
  errorMessage: string;
  parsedPayload: PairingPayload | null;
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
    parsedPayload: null,
  };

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
    this.demoMode = true;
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

  sendMessage(sessionId: string, text: string): void {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return;
    }
    const session = this.findSession(sessionId);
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
  }

  updateSessionControls(sessionId: string, effort: EffortLevel, permissionMode: PermissionMode): void {
    this.sessions = this.sessions.map((s): SessionSummary => {
      if (s.id !== sessionId) {
        return s;
      }
      return withSessionChanges(s, { effort, permissionMode });
    });
  }

  openPairingSheet(): void {
    this.pairing = {
      active: true,
      step: 'input',
      verificationCode: '',
      errorMessage: '',
      parsedPayload: null,
    };
  }

  closePairingSheet(): void {
    this.pairing = {
      step: this.pairing.step,
      verificationCode: this.pairing.verificationCode,
      errorMessage: this.pairing.errorMessage,
      parsedPayload: this.pairing.parsedPayload,
      active: false,
    };
  }

  async submitPairingLink(rawLink: string): Promise<boolean> {
    const parsed = parsePairingLink(rawLink);
    if (parsed === null) {
      this.pairing = {
        active: true,
        step: 'error',
        verificationCode: '',
        errorMessage: 'invalid_link',
        parsedPayload: null,
      };
      return false;
    }
    // Derive deterministic 6-digit verification code from the pairing host key preview until live socket handshake completes.
    const code = await linkPairingCode(parsed.hostKey);
    this.pairing = {
      active: true,
      step: 'verifying',
      verificationCode: code,
      errorMessage: '',
      parsedPayload: parsed,
    };
    return true;
  }

  removeHost(hostId: string): void {
    this.hosts = this.hosts.filter((h) => h.id !== hostId);
    this.sessions = this.sessions.filter((s) => s.hostId !== hostId);
    if (this.selectedHostId === hostId) {
      this.selectedHostId = null;
    }
  }
}
