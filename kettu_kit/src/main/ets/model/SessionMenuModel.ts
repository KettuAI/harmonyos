// Pure ArkTS-compatible helpers for the Session bar menus, ported 1:1 from Kettu for iOS
// (SessionScreen.swift, SessionBar.swift, SessionMenuParts.swift, SessionPanel.swift, SubSessions.swift, FindBar.swift).

import type {
  ArtifactSummary,
  SessionPullRequest,
  SessionSummary,
  SessionThread,
  SessionWorktree,
  ThreadEntry,
  WorktreeInspection,
  WorktreeRemoveChoice,
} from './DomainModels';

export type SessionMenuLanguage = 'en' | 'zh-CN';

export type SessionPanelId =
  | 'files'
  | 'changes'
  | 'artifacts'
  | 'surfaces'
  | 'board'
  | 'subSessions'
  | 'requests';

export interface PanelChangesBadge {
  kind: 'none' | 'diff' | 'text';
  insertions: number;
  deletions: number;
  text: string;
}

export interface PanelSubSessionsBadge {
  waiting: number;
  running: number;
  total: number;
  text: string;
}

export interface PanelArtifactsCount {
  projectCount: number;
  sessionCount: number;
  badge: string;
}

export interface GitHubPrRef {
  owner: string;
  repo: string;
  number: number;
}

function isWindowsPath(folder: string): boolean {
  return /^[a-zA-Z]:[\\/]/.test(folder) || folder.startsWith('\\\\');
}

function quotePosix(arg: string): string {
  return /^[\w@%+=:,./-]+$/.test(arg) ? arg : `'${arg.replace(/'/g, "'\\''")}'`;
}

function quoteWindows(arg: string): string {
  return /^[\w@%+=:,./\\-]+$/.test(arg) ? arg : `"${arg.replace(/"/g, '""')}"`;
}

/** Working folder for a session: its live worktree path when set, otherwise its project path. */
export function sessionFolderOf(summary?: SessionSummary, thread?: SessionThread): string {
  if (isWorktreeLive(summary?.worktree) && summary?.worktree !== undefined) {
    return summary.worktree.path;
  }
  if (summary?.projectPath && summary.projectPath.length > 0) {
    return summary.projectPath;
  }
  return thread?.projectPath ?? '';
}

/**
 * The command that resumes the session in its harness's own CLI, run from its folder, quoted for
 * the host's shell by the path's form; null for a harness without one, or an added agent (`~`).
 * Mirrors iOS `ResumeCommand.of(_:)`.
 */
export function resumeCommandOf(summary: SessionSummary): string | null {
  const acpId = summary.acpSessionId;
  if (!acpId || acpId.length === 0 || summary.agentId.includes('~')) {
    return null;
  }
  const folder = sessionFolderOf(summary);
  if (folder.length === 0) {
    return null;
  }
  const windows = isWindowsPath(folder);
  const quotedFolder = windows ? quoteWindows(folder) : quotePosix(folder);
  const quotedId = windows ? quoteWindows(acpId) : quotePosix(acpId);
  const cd = `${windows ? 'pushd' : 'cd'} ${quotedFolder} && `;
  if (summary.agentId === 'claude-code') {
    return `${cd}claude --resume ${quotedId}`;
  }
  if (summary.agentId === 'codex') {
    return `${cd}codex resume ${quotedId}`;
  }
  return null;
}

/** Parses `https://github.com/{owner}/{repo}/pull/{number}` links for legacy single-PR summaries. */
export function parseGitHubPrUrl(url: string): GitHubPrRef | null {
  const match = /^https?:\/\/(?:www\.)?github\.com\/([^/\s]+)\/([^/\s]+)\/pull\/(\d+)(?:[/?#].*)?$/i.exec(url.trim());
  if (match === null) {
    return null;
  }
  const number = Number(match[3]);
  if (!Number.isSafeInteger(number) || number <= 0) {
    return null;
  }
  return { owner: match[1], repo: match[2], number };
}

/** Pull requests listed in the title menu: `summary.prs` when present, else `summary.pr`. */
export function menuPullRequestsOf(summary?: SessionSummary): SessionPullRequest[] {
  if (summary === undefined) {
    return [];
  }
  if (summary.prs !== undefined && summary.prs.length > 0) {
    return summary.prs;
  }
  if (summary.pr !== undefined) {
    const found = parseGitHubPrUrl(summary.pr.url);
    if (found !== null) {
      return [{
        url: summary.pr.url,
        owner: found.owner,
        repo: found.repo,
        number: summary.pr.number,
        state: summary.pr.state,
        failing: false,
      }];
    }
  }
  return [];
}

/** True when a worktree was created by Kettu and is still live on disk (not removed/gone). */
export function isWorktreeLive(worktree?: SessionWorktree): boolean {
  if (worktree === undefined) {
    return false;
  }
  return worktree.path.length > 0 && worktree.state !== 'removed' && worktree.state !== 'gone';
}

/** True when the title menu should offer "Remove worktree…". Mirrors iOS `SessionWorktree.canRemove`. */
export function canRemoveWorktree(worktree?: SessionWorktree): boolean {
  if (!isWorktreeLive(worktree) || worktree === undefined) {
    return false;
  }
  return worktree.state === 'ready' || worktree.state === 'setup-failed' || worktree.state === 'missing';
}

/** Mirrors iOS `WorktreeInspection.choice`. */
export function worktreeRemoveChoice(inspected: WorktreeInspection): WorktreeRemoveChoice {
  const clean = inspected.uncommitted === 0 && (inspected.unpushed === 0 || inspected.merged);
  if (!clean) {
    return 'atStake';
  }
  return inspected.merged && inspected.branchExists ? 'branch' : 'worktree';
}

/** Raw session ID without `<hostId>/` prefix. */
export function rawSessionIdOf(fullOrRawId: string, hostId?: string): string {
  if (hostId && hostId.length > 0 && fullOrRawId.startsWith(hostId + '/')) {
    return fullOrRawId.substring(hostId.length + 1);
  }
  const slash = fullOrRawId.indexOf('/');
  return slash > 0 ? fullOrRawId.substring(slash + 1) : fullOrRawId;
}

/** True when a session is actively running or starting. */
export function isSessionRunning(summary: SessionSummary): boolean {
  if (summary.status !== undefined) {
    return summary.status === 'running' || summary.status === 'awaiting_permission' || summary.status === 'starting';
  }
  return summary.phase === 'running' || summary.needsYouReason === 'awaiting_permission';
}

/** True when a session waits for a user approval/answer. */
export function sessionNeedsAnswer(summary: SessionSummary): boolean {
  return summary.attention === 'permission' || summary.pendingRequestCount > 0 || summary.phase === 'needs_you';
}

/** Direct unarchived sub-agents of `sessionId`, oldest first. Mirrors `HostModel.subagents(of:)`. */
export function directSubagentsOf(sessions: ReadonlyArray<SessionSummary>, sessionId: string): SessionSummary[] {
  const rawParent = rawSessionIdOf(sessionId);
  const out: SessionSummary[] = [];
  for (let i = 0; i < sessions.length; i++) {
    const s = sessions[i];
    if (s.archivedAt !== undefined || s.origin !== 'subagent') {
      continue;
    }
    if (s.parentId !== undefined && rawSessionIdOf(s.parentId, s.hostId) === rawParent) {
      out.push(s);
    }
  }
  out.sort((a: SessionSummary, b: SessionSummary): number => {
    const ca = a.createdAt ?? a.updatedAt;
    const cb = b.createdAt ?? b.updatedAt;
    if (ca !== cb) return ca - cb;
    return a.id.localeCompare(b.id);
  });
  return out;
}

/**
 * Unarchived sessions hanging under `sessionId`: sub-sessions at any depth (including under sub-agents)
 * and direct sub-agents, oldest first. Mirrors iOS `HostModel.subSessionList(of:)`.
 */
export function subSessionListOf(sessions: ReadonlyArray<SessionSummary>, sessionId: string): SessionSummary[] {
  const rootRaw = rawSessionIdOf(sessionId);
  const children = new Map<string, SessionSummary[]>();
  for (let i = 0; i < sessions.length; i++) {
    const s = sessions[i];
    if (s.archivedAt !== undefined || !s.parentId) {
      continue;
    }
    const pKey = rawSessionIdOf(s.parentId, s.hostId);
    const list = children.get(pKey);
    if (list !== undefined) {
      list.push(s);
    } else {
      children.set(pKey, [s]);
    }
  }
  const seen = new Set<string>([rootRaw]);
  const below = (rawId: string): SessionSummary[] => {
    const kids = children.get(rawId) ?? [];
    const acc: SessionSummary[] = [];
    for (let i = 0; i < kids.length; i++) {
      const child = kids[i];
      const childRaw = rawSessionIdOf(child.id, child.hostId);
      if (seen.has(childRaw)) {
        continue;
      }
      seen.add(childRaw);
      if (child.origin !== 'subagent') {
        acc.push(child);
      }
      const nested = below(childRaw);
      for (let j = 0; j < nested.length; j++) {
        acc.push(nested[j]);
      }
    }
    return acc;
  };
  const result = below(rootRaw);
  const direct = children.get(rootRaw) ?? [];
  for (let i = 0; i < direct.length; i++) {
    if (direct[i].origin === 'subagent') {
      result.push(direct[i]);
    }
  }
  result.sort((a: SessionSummary, b: SessionSummary): number => {
    const ca = a.createdAt ?? a.updatedAt;
    const cb = b.createdAt ?? b.updatedAt;
    if (ca !== cb) return ca - cb;
    return a.id.localeCompare(b.id);
  });
  return result;
}

/** Trailing value for the Changes row in the `...` panel menu. Mirrors iOS `panelValue(.changes)`. */
export function panelChangesDisplay(
  changedFiles: number | null,
  insertions: number,
  deletions: number,
  language: SessionMenuLanguage,
): PanelChangesBadge {
  if (changedFiles === null) {
    return { kind: 'none', insertions: 0, deletions: 0, text: '' };
  }
  if (insertions + deletions > 0) {
    return { kind: 'diff', insertions, deletions, text: `+${insertions} −${deletions}` };
  }
  if (changedFiles === 0) {
    return { kind: 'text', insertions: 0, deletions: 0, text: language === 'zh-CN' ? '没有改动' : 'No changes' };
  }
  return { kind: 'text', insertions: 0, deletions: 0, text: String(changedFiles) };
}

/** Trailing value for the Sub-sessions row in the `...` panel menu. Mirrors iOS `SubSessionsPanelValue`. */
export function panelSubSessionsDisplay(
  subSessions: ReadonlyArray<SessionSummary>,
  language: SessionMenuLanguage,
): PanelSubSessionsBadge {
  let waiting = 0;
  let running = 0;
  for (let i = 0; i < subSessions.length; i++) {
    const s = subSessions[i];
    if (sessionNeedsAnswer(s)) {
      waiting++;
    } else if (isSessionRunning(s)) {
      running++;
    }
  }
  const total = subSessions.length;
  if (waiting > 0) {
    return {
      waiting,
      running,
      total,
      text: language === 'zh-CN' ? `${waiting} 个等你处理` : `${waiting} needs you`,
    };
  }
  if (running > 0) {
    return {
      waiting,
      running,
      total,
      text: language === 'zh-CN' ? `${running} 个运行中` : `${running} running`,
    };
  }
  if (total > 0) {
    return {
      waiting,
      running,
      total,
      text: language === 'zh-CN' ? `${total} 个已完成` : `${total} done`,
    };
  }
  return { waiting: 0, running: 0, total: 0, text: '' };
}

/** Artifact counts for the session's project & session itself. Mirrors iOS `PanelSummary.readArtifacts`. */
export function panelArtifactsCount(
  artifacts: ReadonlyArray<ArtifactSummary>,
  hostId: string,
  projectPath: string,
  rawSessionId: string,
): PanelArtifactsCount {
  if (!hostId || !projectPath) {
    return { projectCount: 0, sessionCount: 0, badge: '' };
  }
  let projectCount = 0;
  let sessionCount = 0;
  for (let i = 0; i < artifacts.length; i++) {
    const art = artifacts[i];
    if (art.hostId !== hostId || art.project !== projectPath) {
      continue;
    }
    projectCount++;
    if (art.sessionId === rawSessionId) {
      sessionCount++;
    }
  }
  const shown = sessionCount > 0 ? sessionCount : projectCount;
  return { projectCount, sessionCount, badge: shown > 0 ? String(shown) : '' };
}

/** Count of running sub-agents plus running background tasks for the Board row badge. */
export function panelBoardRunningCount(
  sessions: ReadonlyArray<SessionSummary>,
  sessionId: string,
  thread?: SessionThread,
): number {
  const agents = directSubagentsOf(sessions, sessionId);
  let count = 0;
  for (let i = 0; i < agents.length; i++) {
    if (!sessionNeedsAnswer(agents[i]) && isSessionRunning(agents[i])) {
      count++;
    }
  }
  const bg = thread?.background ?? [];
  for (let i = 0; i < bg.length; i++) {
    if (bg[i].status === 'running') {
      count++;
    }
  }
  return count;
}

/** True when the last thread entry is an error notice. Mirrors iOS `SessionScreen.endsInError`. */
export function threadEndsInError(entries: ReadonlyArray<ThreadEntry>): boolean {
  if (entries.length === 0) {
    return false;
  }
  const last = entries[entries.length - 1];
  return last.kind === 'notice' && last.severity === 'error';
}

/** True when Retry should be shown in the title menu. Mirrors iOS `SessionScreen.canRetry`. */
export function canRetrySession(thread: SessionThread, connected: boolean): boolean {
  if (!connected) {
    return false;
  }
  const status = thread.status;
  if (status === 'running' || status === 'awaiting_permission') {
    return false;
  }
  return status === 'failed' || (thread.error !== undefined && thread.error.length > 0) || threadEndsInError(thread.entries);
}

/** Local loaded-thread fallback search for Find in session. Mirrors iOS `SessionFinder.loaded`. */
export function findInLoadedEntries(entries: ReadonlyArray<ThreadEntry>, query: string): string[] {
  const trimmed = query.trim().toLowerCase();
  if (trimmed.length < 2) {
    return [];
  }
  const words = trimmed.split(/\s+/).filter((w: string): boolean => w.length > 0);
  if (words.length === 0) {
    return [];
  }
  const matches: string[] = [];
  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    if (entry.kind !== 'user' && entry.kind !== 'assistant') {
      continue;
    }
    const lower = (entry.text ?? '').toLowerCase();
    let allFound = true;
    for (let j = 0; j < words.length; j++) {
      if (!lower.includes(words[j])) {
        allFound = false;
        break;
      }
    }
    if (allFound) {
      matches.push(entry.id);
    }
  }
  return matches;
}

/** GitHub pull request state icon key matching iOS `PullRequestLook.icon`. */
export function pullRequestIcon(state?: string): string {
  switch (state) {
    case 'merged': return 'merge';
    case 'closed': return 'pr-closed';
    case 'draft': return 'pr-draft';
    default: return 'pr';
  }
}

/** GitHub pull request state color matching iOS `Palette.ghOpen/ghMerged/ghClosed/ghDraft`. */
export function pullRequestColor(state: string | undefined, isDark: boolean): string {
  switch (state) {
    case 'merged': return isDark ? '#A371F7' : '#8250DF';
    case 'closed': return isDark ? '#F85149' : '#CF222E';
    case 'draft': return isDark ? '#8B949E' : '#6E7781';
    default: return isDark ? '#3FB950' : '#1A7F37';
  }
}

/** GitHub pull request state display label. */
export function pullRequestStateLabel(state: string | undefined, language: SessionMenuLanguage): string {
  if (language === 'zh-CN') {
    switch (state) {
      case 'merged': return '已合并';
      case 'closed': return '已关闭';
      case 'draft': return '草稿';
      default: return '开放';
    }
  }
  switch (state) {
    case 'merged': return 'merged';
    case 'closed': return 'closed';
    case 'draft': return 'draft';
    default: return 'open';
  }
}
