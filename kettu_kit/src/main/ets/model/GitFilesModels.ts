// 1:1 port of Kettu for iOS GitTypes.swift + GitSteps.swift + FileTypes.swift / desktop files tree helpers.

export interface GitHubRepoSlug {
  owner: string;
  repo: string;
}

export interface GitRepoRef {
  root: string;
  gitDir: string;
}

export interface GitHeadInfo {
  branch: string | null;
  oid: string | null;
  detached: boolean;
}

export interface GitTrackingInfo {
  name: string;
  ahead: number;
  behind: number;
}

export interface GitRepoChangesCount {
  staged: number;
  unstaged: number;
  untracked: number;
  conflicted: number;
  insertions: number;
  deletions: number;
}

export type GitOperationKind = 'merge' | 'rebase' | 'cherry-pick' | 'revert' | 'other';

export interface GitOperationState {
  kind: GitOperationKind;
  stepCurrent?: number;
  stepTotal?: number;
}

export interface GitCommitSummary {
  oid: string;
  subject: string;
  authoredAt: number;
  pushed: boolean;
}

export interface GitRemoteInfo {
  name: string;
  url: string;
  github: GitHubRepoSlug | null;
}

export type GitPushKind = 'remote' | 'noRemote' | 'unknownRemote' | 'localUpstream' | 'otherName';

export interface GitPushTarget {
  kind: GitPushKind;
  remote?: string;
  branch?: string;
  setUpstream?: boolean;
  github?: GitHubRepoSlug | null;
}

export interface GitRepoStatus {
  projectPath: string;
  repo: GitRepoRef | null;
  head: GitHeadInfo;
  upstream: GitTrackingInfo | null;
  base: GitTrackingInfo | null;
  changes: GitRepoChangesCount;
  operation: GitOperationState | null;
  commits: GitCommitSummary[];
  remote: GitRemoteInfo | null;
  defaultBranch: string | null;
  push: GitPushTarget | null;
  lastFetchedAt: number | null;
  updatedAt: number;
  stale: boolean;
}

export interface GitOperationResult {
  status: GitRepoStatus;
  log: string;
}

export interface GitChangedFileItem {
  path: string;
  oldPath?: string;
  status: string;
  staged: boolean;
  unstaged: boolean;
  insertions: number;
  deletions: number;
  binary: boolean;
}

export interface GitCommitDetails {
  oid: string;
  parents: string[];
  subject: string;
  body: string;
  authorName: string;
  authorEmail: string;
  authoredAt: number;
  files: GitChangedFileItem[];
}

export type GitGhState = 'not-installed' | 'signed-out' | 'ready';

export interface GitToolsInfo {
  gitFound: boolean;
  gitVersion: string | null;
  ghState: GitGhState;
  ghVersion: string | null;
  ghAccount: string | null;
}

export interface GitCheckRun {
  name: string;
  outcome: 'passed' | 'failed' | 'pending';
  url: string | null;
  startedAt: number | null;
  completedAt: number | null;
}

export interface GitPullRequestChecks {
  state: 'none' | 'pending' | 'passing' | 'failing';
  passed: number;
  failed: number;
  pending: number;
  runs: GitCheckRun[];
}

export interface GitPullRequestAuthor {
  login: string;
  name: string | null;
  bot: boolean;
}

export interface GitPullRequestFull {
  url: string;
  owner: string;
  repo: string;
  number: number;
  title: string;
  state: 'open' | 'draft' | 'merged' | 'closed' | 'other';
  head: string;
  base: string;
  checks: GitPullRequestChecks;
  review: 'approved' | 'changes_requested' | 'review_required' | 'other' | null;
  mergeable: 'clean' | 'conflicting' | 'blocked' | 'unknown';
  updatedAt: number;
  author: GitPullRequestAuthor | null;
  createdAt: number;
  mergedAt: number | null;
  closedAt: number | null;
  additions?: number;
  deletions?: number;
  changedFiles?: number;
}

export interface GitPullRequestDraft {
  title: string;
  body: string;
}

export type GitJourneyStepId = 'uncommitted' | 'local' | 'pushed' | 'pr' | 'merge';
export type GitJourneyState = 'done' | 'active' | 'warn' | 'idle';

export interface GitJourneyStep {
  id: GitJourneyStepId;
  state: GitJourneyState;
  count?: number;
  note?: string;
}

export type GitNextStepKind =
  | 'conflicts'
  | 'continue'
  | 'commit'
  | 'noBranch'
  | 'publishRepo'
  | 'diverged'
  | 'pull'
  | 'blocked'
  | 'publishBranch'
  | 'push'
  | 'prMerged'
  | 'prClosed'
  | 'prFailing'
  | 'prReady'
  | 'prWaiting'
  | 'createPr'
  | 'upToDate';

export interface GitNextStep {
  kind: GitNextStepKind;
  ahead: number;
  behind: number;
  dirtyCount: number;
  conflictCount: number;
  canPush: boolean;
  setUpstream: boolean;
  continueCommand?: string;
  branch?: string;
  defaultBranch?: string;
  compareUrl?: string;
  handoffPrompt?: string;
}

export function gitDirtyCount(status: GitRepoStatus): number {
  return status.changes.staged + status.changes.unstaged + status.changes.untracked + status.changes.conflicted;
}

export function gitContinueCommand(operation: GitOperationState | null): string | undefined {
  if (operation === null) return undefined;
  if (operation.kind === 'merge') return 'git merge --continue';
  if (operation.kind === 'rebase') return 'git rebase --continue';
  if (operation.kind === 'cherry-pick') return 'git cherry-pick --continue';
  if (operation.kind === 'revert') return 'git revert --continue';
  return undefined;
}

export function gitUnpushedCount(status: GitRepoStatus): number {
  if (status.upstream !== null) return status.upstream.ahead;
  let count = 0;
  for (let i = 0; i < status.commits.length; i++) {
    if (!status.commits[i].pushed) count++;
  }
  return count;
}

export function gitBehindCount(status: GitRepoStatus): number {
  return status.upstream?.behind ?? 0;
}

export function gitPushesToDefault(status: GitRepoStatus): boolean {
  if (status.push === null || status.push.kind !== 'remote') return false;
  const targetBranch = status.push.branch ?? status.head.branch;
  return targetBranch !== null && targetBranch !== undefined &&
    status.defaultBranch !== null && targetBranch === status.defaultBranch;
}

export function gitCompareUrl(status: GitRepoStatus): string | undefined {
  const gh = status.push?.github ?? status.remote?.github ?? null;
  const head = status.head.branch;
  const base = status.defaultBranch;
  if (gh === null || head === null || head.length === 0 || base === null || base === head) return undefined;
  return `https://github.com/${gh.owner}/${gh.repo}/compare/${encodeURIComponent(base)}...${encodeURIComponent(head)}?expand=1`;
}

export function gitPrReadyToMerge(pr: GitPullRequestFull): boolean {
  return pr.state === 'open' &&
    pr.mergeable === 'clean' &&
    pr.checks.state !== 'failing' &&
    pr.checks.state !== 'pending' &&
    pr.review !== 'changes_requested' &&
    pr.review !== 'review_required';
}

/** Computes the 5-step progress journey (`Changes -> Not pushed -> Pushed -> PR -> Merge`). */
export function computeGitJourney(
  status: GitRepoStatus,
  pr: GitPullRequestFull | null,
  ghState: GitGhState,
): GitJourneyStep[] {
  const dirty = gitDirtyCount(status);
  const unpushed = gitUnpushedCount(status);
  const behind = gitBehindCount(status);
  const hasRemote = status.remote !== null;

  const step1: GitJourneyStep = {
    id: 'uncommitted',
    state: status.changes.conflicted > 0 ? 'warn' : (dirty > 0 ? 'active' : 'done'),
    count: status.changes.conflicted > 0 ? status.changes.conflicted : dirty,
  };
  const step2: GitJourneyStep = {
    id: 'local',
    state: unpushed > 0 ? 'active' : (status.commits.length > 0 ? 'done' : 'idle'),
    count: unpushed,
  };
  const step3: GitJourneyStep = {
    id: 'pushed',
    state: behind > 0 ? 'warn' : (hasRemote && status.upstream !== null ? 'done' : 'idle'),
    count: behind > 0 ? behind : undefined,
    note: !hasRemote ? 'noRemote' : (behind > 0 ? 'behind' : (status.upstream !== null ? 'published' : 'unpublished')),
  };
  const step4: GitJourneyStep = {
    id: 'pr',
    state: pr !== null
      ? (pr.checks.state === 'failing' ? 'warn' : (pr.state === 'merged' || pr.checks.state === 'passing' ? 'done' : 'active'))
      : (ghState !== 'ready' ? 'idle' : 'idle'),
    count: pr?.number,
    note: pr !== null ? pr.state : (ghState === 'not-installed' ? 'noGh' : (ghState === 'signed-out' ? 'signIn' : undefined)),
  };
  const step5: GitJourneyStep = {
    id: 'merge',
    state: pr?.state === 'merged' ? 'done' : (pr !== null && gitPrReadyToMerge(pr) ? 'active' : 'idle'),
    note: pr?.state === 'merged' ? 'merged' : (pr !== null && gitPrReadyToMerge(pr) ? 'ready' : undefined),
  };
  return [step1, step2, step3, step4, step5];
}

/** Exact priority table from iOS `GitSteps.nextStep`. */
export function computeGitNextStep(
  status: GitRepoStatus,
  pr: GitPullRequestFull | null,
  ghState: GitGhState,
): GitNextStep {
  const dirty = gitDirtyCount(status);
  const ahead = gitUnpushedCount(status);
  const behind = gitBehindCount(status);
  const pushable = status.push !== null && status.push.kind === 'remote';
  const setUpstream = status.push?.setUpstream === true;
  const continueCmd = gitContinueCommand(status.operation);
  const branch = status.head.branch ?? undefined;
  const defaultBranch = status.defaultBranch ?? undefined;
  const compareUrl = gitCompareUrl(status);

  if (status.changes.conflicted > 0) {
    return {
      kind: 'conflicts',
      ahead,
      behind,
      dirtyCount: dirty,
      conflictCount: status.changes.conflicted,
      canPush: false,
      setUpstream,
      continueCommand: continueCmd,
      branch,
      defaultBranch,
      handoffPrompt: 'Please inspect and resolve the current Git merge conflicts, then verify everything builds.',
    };
  }
  if (status.operation !== null) {
    return {
      kind: 'continue',
      ahead,
      behind,
      dirtyCount: dirty,
      conflictCount: 0,
      canPush: false,
      setUpstream,
      continueCommand: continueCmd,
      branch,
      defaultBranch,
    };
  }
  if (dirty > 0) {
    return {
      kind: 'commit',
      ahead,
      behind,
      dirtyCount: dirty,
      conflictCount: 0,
      canPush: pushable && behind === 0,
      setUpstream,
      branch,
      defaultBranch,
    };
  }
  if (status.head.detached || status.head.branch === null || status.push === null) {
    return {
      kind: 'noBranch',
      ahead,
      behind,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: false,
      setUpstream: false,
      branch,
      defaultBranch,
    };
  }
  if (status.push.kind === 'noRemote') {
    return {
      kind: 'publishRepo',
      ahead,
      behind,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: ghState === 'ready',
      setUpstream: true,
      branch,
      defaultBranch,
    };
  }
  if (ahead > 0 && behind > 0) {
    return {
      kind: 'diverged',
      ahead,
      behind,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: false,
      setUpstream,
      branch,
      defaultBranch,
      handoffPrompt: `Please rebase ${branch ?? 'this branch'} onto its upstream and resolve any conflicts.`,
    };
  }
  if (behind > 0) {
    return {
      kind: 'pull',
      ahead,
      behind,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: false,
      setUpstream,
      branch,
      defaultBranch,
    };
  }
  if (status.push.kind !== 'remote') {
    return {
      kind: 'blocked',
      ahead,
      behind,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: false,
      setUpstream: false,
      branch,
      defaultBranch,
    };
  }
  if (setUpstream && status.commits.length > 0) {
    return {
      kind: 'publishBranch',
      ahead,
      behind: 0,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: true,
      setUpstream: true,
      branch,
      defaultBranch,
    };
  }
  if (ahead > 0) {
    return {
      kind: 'push',
      ahead,
      behind: 0,
      dirtyCount: 0,
      conflictCount: 0,
      canPush: true,
      setUpstream: false,
      branch,
      defaultBranch,
      compareUrl,
    };
  }
  if (pr !== null) {
    if (pr.state === 'merged') {
      return { kind: 'prMerged', ahead: 0, behind: 0, dirtyCount: 0, conflictCount: 0, canPush: false, setUpstream: false, branch, defaultBranch };
    }
    if (pr.state === 'closed') {
      return { kind: 'prClosed', ahead: 0, behind: 0, dirtyCount: 0, conflictCount: 0, canPush: false, setUpstream: false, branch, defaultBranch };
    }
    if (pr.checks.state === 'failing') {
      return {
        kind: 'prFailing',
        ahead: 0,
        behind: 0,
        dirtyCount: 0,
        conflictCount: 0,
        canPush: false,
        setUpstream: false,
        branch,
        defaultBranch,
        handoffPrompt: `Please check the failing CI checks on PR #${pr.number} (${pr.url}) and fix them.`,
      };
    }
    if (gitPrReadyToMerge(pr)) {
      return { kind: 'prReady', ahead: 0, behind: 0, dirtyCount: 0, conflictCount: 0, canPush: false, setUpstream: false, branch, defaultBranch };
    }
    return { kind: 'prWaiting', ahead: 0, behind: 0, dirtyCount: 0, conflictCount: 0, canPush: false, setUpstream: false, branch, defaultBranch };
  }
  if (compareUrl !== undefined && ghState === 'ready') {
    return { kind: 'createPr', ahead: 0, behind: 0, dirtyCount: 0, conflictCount: 0, canPush: false, setUpstream: false, branch, defaultBranch, compareUrl };
  }
  return { kind: 'upToDate', ahead: 0, behind: 0, dirtyCount: 0, conflictCount: 0, canPush: false, setUpstream: false, branch, defaultBranch, compareUrl };
}

/** Suggests initial PR title & body from branch name and unmerged commit subjects. */
export function suggestPullRequestDraft(branch: string, commitSubjects: string[]): GitPullRequestDraft {
  if (commitSubjects.length === 1) {
    return { title: commitSubjects[0].trim(), body: '' };
  }
  const slash = branch.lastIndexOf('/');
  const leaf = slash >= 0 ? branch.slice(slash + 1) : branch;
  const cleaned = leaf.replace(/[-_]+/g, ' ').trim();
  const title = cleaned.length > 0 ? cleaned[0].toUpperCase() + cleaned.slice(1) : branch;
  const bodyLines: string[] = [];
  for (let i = commitSubjects.length - 1; i >= 0; i--) {
    const s = commitSubjects[i].trim();
    if (s.length > 0) bodyLines.push(`- ${s}`);
  }
  return { title, body: bodyLines.join('\n') };
}

/** Combines commit summary + optional body matching iOS `CommitSheet`. */
export function formatCommitMessage(summary: string, description: string): string {
  const head = summary.trim();
  const body = description.trim();
  if (body.length === 0) return head;
  return `${head}\n\n${body}`;
}

export function splitCommitMessage(full: string): { summary: string; description: string } {
  const normalized = full.replace(/\r\n?/g, '\n').trim();
  const nl = normalized.indexOf('\n');
  if (nl < 0) return { summary: normalized, description: '' };
  return {
    summary: normalized.slice(0, nl).trim(),
    description: normalized.slice(nl + 1).trim(),
  };
}

export function isValidGitHubRepoName(name: string): boolean {
  const trimmed = name.trim();
  if (trimmed.length === 0 || trimmed.length > 100 || trimmed === '.' || trimmed === '..') return false;
  return /^[A-Za-z0-9_.][A-Za-z0-9_.-]{0,99}$/.test(trimmed);
}

// MARK: - Files Tree & Path Validation Helpers

export interface FileTreeRow {
  path: string;
  name: string;
  folder: boolean;
  depth: number;
  expanded: boolean;
  hidden: boolean;
  changed: boolean;
  gitStatus?: string;
}

/** Returns parent folder of a project-relative path (`""` for root-level entries). */
export function parentFolderOf(relPath: string): string {
  const clean = relPath.replace(/\\/g, '/').replace(/\/+$/, '');
  const slash = clean.lastIndexOf('/');
  return slash > 0 ? clean.slice(0, slash) : '';
}

/** Returns all ancestor folder paths above a relative file/folder path. */
export function foldersAbove(relPath: string): string[] {
  const parts = relPath.replace(/\\/g, '/').split('/').filter((s: string): boolean => s.length > 0);
  const out: string[] = [];
  for (let i = 0; i < parts.length - 1; i++) {
    out.push(parts.slice(0, i + 1).join('/'));
  }
  return out;
}

/** Validates a relative file/folder path for `files.create` / `files.rename`. */
export function isValidProjectRelativePath(raw: string): boolean {
  const trimmed = raw.trim();
  if (trimmed.length === 0 || trimmed.includes('\0')) return false;
  if (trimmed.startsWith('/') || trimmed.startsWith('\\')) return false;
  const parts = trimmed.replace(/\\/g, '/').split('/');
  for (let i = 0; i < parts.length; i++) {
    const seg = parts[i];
    if (seg.length === 0 || seg === '.' || seg === '..' || seg === '.git') return false;
  }
  return true;
}

/**
 * Deduplicates nested paths so copying/deleting both `dir` and `dir/child.ts` only sends `dir`,
 * matching desktop `outermost()`.
 */
export function outermostPaths(paths: string[]): string[] {
  const normalized = Array.from(new Set(paths.map((p: string): string => p.replace(/\\/g, '/').replace(/\/+$/, ''))))
    .filter((p: string): boolean => p.length > 0)
    .sort((a: string, b: string): number => a.length - b.length);
  const out: string[] = [];
  for (let i = 0; i < normalized.length; i++) {
    const candidate = normalized[i];
    let covered = false;
    for (let j = 0; j < out.length; j++) {
      if (candidate === out[j] || candidate.startsWith(out[j] + '/')) {
        covered = true;
        break;
      }
    }
    if (!covered) out.push(candidate);
  }
  return out;
}

function isHiddenPath(relPath: string): boolean {
  const parts = relPath.split('/');
  for (let i = 0; i < parts.length; i++) {
    if (parts[i].startsWith('.')) return true;
  }
  return false;
}

/**
 * Builds a flat visible folder-first tree of project files respecting expanded folders,
 * hidden-file filter, changes-only filter, and optional fuzzy name query.
 */
export function buildFileTreeRows(
  paths: string[],
  expandedFolders: Set<string>,
  showHidden: boolean,
  changesByPath: Map<string, string>,
  changesOnly: boolean,
  filterQuery: string,
): FileTreeRow[] {
  const q = filterQuery.trim().toLowerCase();
  const filtered: string[] = [];
  for (let i = 0; i < paths.length; i++) {
    const p = paths[i].replace(/\\/g, '/');
    if (!showHidden && isHiddenPath(p)) continue;
    if (changesOnly && !changesByPath.has(p)) continue;
    if (q.length > 0 && !p.toLowerCase().includes(q)) continue;
    filtered.push(p);
  }
  if (q.length > 0) {
    // Flat match list when searching
    return filtered.slice(0, 250).map((p: string): FileTreeRow => {
      const slash = p.lastIndexOf('/');
      return {
        path: p,
        name: slash >= 0 ? p.slice(slash + 1) : p,
        folder: false,
        depth: 0,
        expanded: false,
        hidden: isHiddenPath(p),
        changed: changesByPath.has(p),
        gitStatus: changesByPath.get(p),
      };
    });
  }

  const folderSet = new Set<string>();
  const changedFolders = new Set<string>();
  const childrenByParent = new Map<string, { folders: string[]; files: string[] }>();

  const ensureBucket = (parent: string): { folders: string[]; files: string[] } => {
    let b = childrenByParent.get(parent);
    if (b === undefined) {
      b = { folders: [], files: [] };
      childrenByParent.set(parent, b);
    }
    return b;
  };

  for (let i = 0; i < filtered.length; i++) {
    const p = filtered[i];
    const isChanged = changesByPath.has(p);
    const ancestors = foldersAbove(p);
    for (let a = 0; a < ancestors.length; a++) {
      const dir = ancestors[a];
      if (!folderSet.has(dir)) {
        folderSet.add(dir);
        ensureBucket(parentFolderOf(dir)).folders.push(dir);
      }
      if (isChanged) changedFolders.add(dir);
    }
    ensureBucket(parentFolderOf(p)).files.push(p);
  }

  const rows: FileTreeRow[] = [];
  const walk = (parent: string, depth: number): void => {
    const bucket = childrenByParent.get(parent);
    if (bucket === undefined) return;
    bucket.folders.sort((a: string, b: string): number => a.localeCompare(b));
    bucket.files.sort((a: string, b: string): number => a.localeCompare(b));
    for (let i = 0; i < bucket.folders.length; i++) {
      const dir = bucket.folders[i];
      const slash = dir.lastIndexOf('/');
      const isExpanded = expandedFolders.has(dir) || changesOnly;
      rows.push({
        path: dir,
        name: slash >= 0 ? dir.slice(slash + 1) : dir,
        folder: true,
        depth,
        expanded: isExpanded,
        hidden: isHiddenPath(dir),
        changed: changedFolders.has(dir),
      });
      if (isExpanded) walk(dir, depth + 1);
    }
    for (let i = 0; i < bucket.files.length; i++) {
      const file = bucket.files[i];
      const slash = file.lastIndexOf('/');
      rows.push({
        path: file,
        name: slash >= 0 ? file.slice(slash + 1) : file,
        folder: false,
        depth,
        expanded: false,
        hidden: isHiddenPath(file),
        changed: changesByPath.has(file),
        gitStatus: changesByPath.get(file),
      });
    }
  };
  walk('', 0);
  return rows;
}
