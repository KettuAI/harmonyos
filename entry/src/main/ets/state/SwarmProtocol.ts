// Pure TS harness-agnostic Swarm collaboration models, graph edge builder, post tokenizer,
// coordinator prompt helpers, and wire RPC / event parsers.
// Ported 1:1 from Kettu for iOS SwarmTypes.swift + HostClient+Swarm.swift (`src/shared/swarm.ts`).

type WireObject = Record<string, unknown>;

function obj(v: unknown): WireObject | undefined {
  return typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as WireObject) : undefined;
}

function str(v: unknown, fallback: string = ''): string {
  return typeof v === 'string' ? v : fallback;
}

function optStr(v: unknown): string | undefined {
  return typeof v === 'string' && v.length > 0 ? v : undefined;
}

function num(v: unknown, fallback: number = 0): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : fallback;
}

function strArray(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  const out: string[] = [];
  for (let i = 0; i < v.length; i++) {
    if (typeof v[i] === 'string') out.push(v[i] as string);
  }
  return out;
}

function numArray(v: unknown): number[] {
  if (!Array.isArray(v)) return [];
  const out: number[] = [];
  for (let i = 0; i < v.length; i++) {
    if (typeof v[i] === 'number' && Number.isFinite(v[i])) out.push(Math.round(v[i] as number));
  }
  return out;
}

// MARK: - Core Swarm Types

export type SwarmMemberRole = 'coordinator' | 'worker' | 'verifier' | 'monitor';
export type SwarmMemberState = 'working' | 'waiting' | 'stopped' | 'killed';
export type SwarmWorkspaceMode = 'inherit' | 'share' | 'branch';
export type SwarmPostKind = 'brief' | 'done' | 'stall' | 'normal';
export type SwarmStatus = 'active' | 'idle' | 'done';
export type SwarmSource = 'disk' | 'acp_fallback';
export type SwarmWorkstreamStatus = 'pending' | 'active' | 'done';

export interface SwarmMember {
  name: string;
  conversationId: string;
  sessionId?: string;
  role: SwarmMemberRole;
  state: SwarmMemberState;
  quotaPaused?: boolean;
  model?: string;
  workspaceMode: SwarmWorkspaceMode;
  channels: string[];
  lastReadSeq: number;
  lastPostSeq: number;
  summary?: string;
}

export interface SwarmPost {
  seq: number;
  agent: string;
  text: string;
  time: string;
  kind: SwarmPostKind;
  channel: string;
  mentions: string[];
  refs: number[];
}

export interface SwarmWorkstream {
  id: string;
  title: string;
  goal?: string;
  members: string[];
  doneCount: number;
  totalCount: number;
  status: SwarmWorkstreamStatus;
}

export interface SwarmOverview {
  goal?: string;
  doneCount: number;
  totalCount: number;
  streams: SwarmWorkstream[];
}

export interface SwarmSnapshot {
  swarmId: string;
  title: string;
  status: SwarmStatus;
  createdAt?: string;
  source: SwarmSource;
  members: SwarmMember[];
  posts: SwarmPost[];
  channels: string[];
  overview: SwarmOverview;
}

export interface SwarmBadgeLatestPost {
  seq: number;
  agent: string;
  preview: string;
}

export interface SwarmBadgeSummary {
  title: string;
  activeCount: number;
  totalCount: number;
  postCount: number;
  waitingApprovalCount: number;
  latestPost?: SwarmBadgeLatestPost;
}

export interface SwarmMemberInfo {
  coordinatorSessionId: string;
  name: string;
  role: SwarmMemberRole;
  model?: string;
  workspaceMode: SwarmWorkspaceMode;
  killed: boolean;
  directPromptable: boolean;
}

export interface SessionSwarmState {
  snapshot: SwarmSnapshot | null;
  memberInfo: SwarmMemberInfo | null;
  coordinatorSessionId: string | null;
}

// MARK: - Derived Helpers

export function swarmActiveMembers(snapshot: SwarmSnapshot): SwarmMember[] {
  return snapshot.members.filter((m: SwarmMember): boolean => m.state === 'working');
}

export function swarmLiveMembers(snapshot: SwarmSnapshot): SwarmMember[] {
  return snapshot.members.filter((m: SwarmMember): boolean => m.state !== 'killed');
}

export function swarmStandbyMembers(snapshot: SwarmSnapshot): SwarmMember[] {
  return snapshot.members.filter((m: SwarmMember): boolean =>
    m.role !== 'coordinator' && (m.state === 'waiting' || m.state === 'stopped'));
}

export function swarmRemovedMembers(snapshot: SwarmSnapshot): SwarmMember[] {
  return snapshot.members.filter((m: SwarmMember): boolean => m.state === 'killed');
}

export function swarmProgress(overview: SwarmOverview): number {
  if (overview.totalCount <= 0) return 0;
  return Math.min(1, Math.max(0, overview.doneCount / overview.totalCount));
}

export function swarmShowsChannels(snapshot: SwarmSnapshot): boolean {
  return snapshot.channels.length > 1;
}

export function swarmLatestPost(snapshot: SwarmSnapshot): SwarmPost | null {
  if (snapshot.posts.length === 0) return null;
  let best = snapshot.posts[0];
  for (let i = 1; i < snapshot.posts.length; i++) {
    if (snapshot.posts[i].seq > best.seq) best = snapshot.posts[i];
  }
  return best;
}

/** Single-line preview matching `formatPostPreview` in `src/shared/swarm.ts`. */
export function formatSwarmPostPreview(text: string): string {
  const collapsed = text.replace(/\s+/g, ' ').trim();
  if (collapsed.length <= 120) return collapsed;
  return collapsed.slice(0, 120).trimEnd() + '\u2026';
}

export function deriveSwarmBadgeSummary(
  snapshot: SwarmSnapshot,
  waitingApprovalCount: number = 0,
): SwarmBadgeSummary {
  const live = swarmLiveMembers(snapshot);
  let activeCount = 0;
  for (let i = 0; i < live.length; i++) {
    if (live[i].state === 'working') activeCount++;
  }
  const latest = swarmLatestPost(snapshot);
  const badge: SwarmBadgeSummary = {
    title: snapshot.title,
    activeCount,
    totalCount: live.length,
    postCount: snapshot.posts.length,
    waitingApprovalCount: Math.max(0, Math.round(waitingApprovalCount)),
  };
  if (latest !== null) {
    badge.latestPost = {
      seq: latest.seq,
      agent: latest.agent,
      preview: formatSwarmPostPreview(latest.text),
    };
  }
  return badge;
}

// MARK: - Parsers

function parseRole(raw: unknown): SwarmMemberRole {
  if (raw === 'coordinator' || raw === 'verifier' || raw === 'monitor') return raw;
  return 'worker';
}

function parseState(raw: unknown): SwarmMemberState {
  if (raw === 'working' || raw === 'stopped' || raw === 'killed') return raw;
  return 'waiting';
}

function parseWorkspaceMode(raw: unknown): SwarmWorkspaceMode {
  if (raw === 'share' || raw === 'branch') return raw;
  return 'inherit';
}

function parsePostKind(raw: unknown): SwarmPostKind {
  if (raw === 'brief' || raw === 'done' || raw === 'stall') return raw;
  return 'normal';
}

function parseStatus(raw: unknown): SwarmStatus {
  if (raw === 'active' || raw === 'done') return raw;
  return 'idle';
}

function parseWorkstreamStatus(raw: unknown): SwarmWorkstreamStatus {
  if (raw === 'active' || raw === 'done') return raw;
  return 'pending';
}

export function parseSwarmMember(raw: unknown): SwarmMember | null {
  const o = obj(raw);
  if (o === undefined) return null;
  const name = str(o.name);
  if (name.length === 0) return null;
  return {
    name,
    conversationId: str(o.conversationId),
    sessionId: optStr(o.sessionId),
    role: parseRole(o.role),
    state: parseState(o.state),
    quotaPaused: typeof o.quotaPaused === 'boolean' ? o.quotaPaused : undefined,
    model: optStr(o.model),
    workspaceMode: parseWorkspaceMode(o.workspaceMode ?? o.workspace),
    channels: strArray(o.channels),
    lastReadSeq: Math.max(0, Math.round(num(o.lastReadSeq))),
    lastPostSeq: Math.max(0, Math.round(num(o.lastPostSeq))),
    summary: optStr(o.summary),
  };
}

export function parseSwarmPost(raw: unknown): SwarmPost | null {
  const o = obj(raw);
  if (o === undefined) return null;
  const seq = Math.round(num(o.seq, -1));
  if (seq < 0) return null;
  return {
    seq,
    agent: str(o.agent),
    text: str(o.text),
    time: str(o.time),
    kind: parsePostKind(o.kind),
    channel: str(o.channel, 'general'),
    mentions: strArray(o.mentions),
    refs: numArray(o.refs),
  };
}

export function parseSwarmSnapshot(raw: unknown): SwarmSnapshot | null {
  const o = obj(raw);
  if (o === undefined) return null;
  const swarmId = str(o.swarmId) || str(o.id);
  const title = str(o.title);
  if (swarmId.length === 0 && title.length === 0 && !Array.isArray(o.members)) return null;

  const members: SwarmMember[] = [];
  if (Array.isArray(o.members)) {
    for (let i = 0; i < o.members.length; i++) {
      const m = parseSwarmMember(o.members[i]);
      if (m !== null) members.push(m);
    }
  }
  const posts: SwarmPost[] = [];
  if (Array.isArray(o.posts)) {
    for (let i = 0; i < o.posts.length; i++) {
      const p = parseSwarmPost(o.posts[i]);
      if (p !== null) posts.push(p);
    }
  }
  const ovObj = obj(o.overview);
  const rawStreams = ovObj !== undefined ? (ovObj.streams ?? ovObj.workstreams) : undefined;
  const streams: SwarmWorkstream[] = [];
  if (Array.isArray(rawStreams)) {
    for (let i = 0; i < rawStreams.length; i++) {
      const s = obj(rawStreams[i]);
      if (s === undefined) continue;
      const id = str(s.id);
      if (id.length === 0) continue;
      streams.push({
        id,
        title: str(s.title),
        goal: optStr(s.goal),
        members: strArray(s.members),
        doneCount: Math.max(0, Math.round(num(s.doneCount))),
        totalCount: Math.max(0, Math.round(num(s.totalCount))),
        status: parseWorkstreamStatus(s.status),
      });
    }
  }
  const overview: SwarmOverview = {
    goal: optStr(ovObj?.goal),
    doneCount: Math.max(0, Math.round(num(ovObj?.doneCount))),
    totalCount: Math.max(0, Math.round(num(ovObj?.totalCount))),
    streams,
  };
  return {
    swarmId,
    title,
    status: parseStatus(o.status),
    createdAt: optStr(o.createdAt),
    source: o.source === 'acp_fallback' ? 'acp_fallback' : 'disk',
    members,
    posts,
    channels: strArray(o.channels),
    overview,
  };
}

export function parseSwarmMemberInfo(raw: unknown): SwarmMemberInfo | null {
  const o = obj(raw);
  if (o === undefined) return null;
  const coordinatorSessionId = str(o.coordinatorSessionId);
  const name = str(o.name);
  if (coordinatorSessionId.length === 0 || name.length === 0) return null;
  return {
    coordinatorSessionId,
    name,
    role: parseRole(o.role),
    model: optStr(o.model),
    workspaceMode: parseWorkspaceMode(o.workspaceMode ?? o.workspace),
    killed: o.killed === true,
    directPromptable: o.directPromptable !== false,
  };
}

/** Parses `sessions.snapshot` raw response for both Coordinator and Worker sessions. */
export function parseSwarmFromSessionSnapshot(raw: unknown, rawSessionId: string = ''): SessionSwarmState {
  const root = obj(raw);
  const session = obj(root?.session ?? raw);
  if (session === undefined) {
    return { snapshot: null, memberInfo: null, coordinatorSessionId: null };
  }
  const snapshot = parseSwarmSnapshot(session.swarm);
  const subagent = obj(session.subagent);
  const memberInfo = parseSwarmMemberInfo(subagent?.swarmMember ?? session.swarmMember);
  const coordinatorSessionId = memberInfo?.coordinatorSessionId ?? (snapshot !== null && rawSessionId.length > 0 ? rawSessionId : null);
  return { snapshot, memberInfo, coordinatorSessionId };
}

/** Extracts updated `SwarmSnapshot` from live `session.patch` (or `swarm.*`) host events. */
export function extractSwarmFromHostEvent(
  eventType: string,
  raw: unknown,
  watchRawSessionId: string,
): SwarmSnapshot | null {
  const o = obj(raw);
  if (o === undefined) return null;
  if (eventType === 'session.patch') {
    if (str(o.sessionId) !== watchRawSessionId) return null;
    if (!Array.isArray(o.patches)) return null;
    for (let i = o.patches.length - 1; i >= 0; i--) {
      const patch = obj(o.patches[i]);
      if (patch === undefined) continue;
      if (patch.op === 'session.update') {
        const changes = obj(patch.changes);
        if (changes === undefined || changes.swarm === undefined || changes.swarm === null) continue;
        const decoded = parseSwarmSnapshot(changes.swarm);
        if (decoded !== null) return decoded;
      } else if (patch.op === 'session') {
        const sess = obj(patch.session);
        if (sess === undefined || sess.swarm === undefined || sess.swarm === null) continue;
        const decoded = parseSwarmSnapshot(sess.swarm);
        if (decoded !== null) return decoded;
      }
    }
    return null;
  }
  if (eventType === 'swarm.changed' || eventType === 'swarm.snapshot') {
    const sid = str(o.sessionId);
    if (sid.length > 0 && sid !== watchRawSessionId) return null;
    return parseSwarmSnapshot(o.swarm ?? o.snapshot ?? o);
  }
  return null;
}

// MARK: - Directed `@mention` Collaboration Graph Builder

export interface SwarmGraphEdge {
  id: string;
  from: string;
  to: string;
  count: number;
  latestSeq: number;
}

export function buildSwarmGraphEdges(
  members: SwarmMember[],
  posts: SwarmPost[],
  upToSeq?: number,
): SwarmGraphEdge[] {
  const canonicalByLower = new Map<string, string>();
  const liveNames: string[] = [];
  for (let i = 0; i < members.length; i++) {
    const name = members[i].name;
    canonicalByLower.set(name.toLowerCase(), name);
    if (members[i].state !== 'killed') {
      liveNames.push(name);
    }
  }
  const counts = new Map<string, SwarmGraphEdge>();

  for (let i = 0; i < posts.length; i++) {
    const post = posts[i];
    if (upToSeq !== undefined && post.seq > upToSeq) continue;
    const senderLower = post.agent.toLowerCase();
    const from = canonicalByLower.get(senderLower) ?? post.agent;
    const targets: string[] = [];
    if (post.mentions.includes('all')) {
      for (let m = 0; m < liveNames.length; m++) {
        if (liveNames[m].toLowerCase() !== senderLower) targets.push(liveNames[m]);
      }
    } else {
      for (let m = 0; m < post.mentions.length; m++) {
        const lower = post.mentions[m].toLowerCase();
        if (lower.startsWith('#') || lower === senderLower) continue;
        const canonical = canonicalByLower.get(lower);
        if (canonical !== undefined) targets.push(canonical);
      }
    }
    const seen = new Set<string>();
    for (let t = 0; t < targets.length; t++) {
      const to = targets[t];
      if (seen.has(to)) continue;
      seen.add(to);
      const key = `${from}->${to}`;
      const existing = counts.get(key);
      if (existing !== undefined) {
        existing.count += 1;
        if (post.seq > existing.latestSeq) existing.latestSeq = post.seq;
      } else {
        counts.set(key, { id: key, from, to, count: 1, latestSeq: post.seq });
      }
    }
  }

  return Array.from(counts.values()).sort((a: SwarmGraphEdge, b: SwarmGraphEdge): number => {
    if (a.from !== b.from) return a.from < b.from ? -1 : 1;
    return a.to < b.to ? -1 : (a.to > b.to ? 1 : 0);
  });
}

// MARK: - Post Tokenizer (`@member`, `#seq`, inline code)

export type SwarmPostTokenKind = 'text' | 'mention' | 'ref' | 'code';

export interface SwarmPostToken {
  kind: SwarmPostTokenKind;
  text: string;
  refSeq?: number;
}

function isIdentCharCode(code: number): boolean {
  return (code >= 65 && code <= 90) || (code >= 97 && code <= 122) ||
    (code >= 48 && code <= 57) || code === 95 || code === 45; // A-Z a-z 0-9 _ -
}

function isWordOrEmailCharCode(code: number): boolean {
  return isIdentCharCode(code) || code === 46 || code === 37 || code === 43; // . % +
}

function isRefPrefixBlockedCode(code: number): boolean {
  return isIdentCharCode(code) || code === 38 || code === 35 || code === 47 || code === 64; // & # / @
}

export function tokenizeSwarmPost(text: string): SwarmPostToken[] {
  const tokens: SwarmPostToken[] = [];
  let buffer = '';
  let i = 0;

  const flush = (): void => {
    if (buffer.length > 0) {
      tokens.push({ kind: 'text', text: buffer });
      buffer = '';
    }
  };

  while (i < text.length) {
    const ch = text[i];
    // Inline code span
    if (ch === '`') {
      let j = i + 1;
      while (j < text.length && text[j] !== '`' && text[j] !== '\n') j++;
      if (j < text.length && text[j] === '`' && j > i + 1) {
        flush();
        tokens.push({ kind: 'code', text: text.slice(i + 1, j) });
        i = j + 1;
        continue;
      }
    }
    // @mention
    if (ch === '@' && (i === 0 || !isWordOrEmailCharCode(text.charCodeAt(i - 1)))) {
      let j = i + 1;
      if (j < text.length && text[j] === '#') j++;
      const startWord = j;
      while (j < text.length && isIdentCharCode(text.charCodeAt(j))) j++;
      if (j > startWord && (j >= text.length || text[j] !== '/')) {
        flush();
        tokens.push({ kind: 'mention', text: text.slice(i + 1, j) });
        i = j;
        continue;
      }
    }
    // #seq
    if (ch === '#' && (i === 0 || !isRefPrefixBlockedCode(text.charCodeAt(i - 1)))) {
      let j = i + 1;
      if (j < text.length && text.charCodeAt(j) >= 49 && text.charCodeAt(j) <= 57) {
        while (j < text.length && text.charCodeAt(j) >= 48 && text.charCodeAt(j) <= 57) j++;
        if (j >= text.length || !isIdentCharCode(text.charCodeAt(j))) {
          const seq = Number(text.slice(i + 1, j));
          if (Number.isSafeInteger(seq) && seq > 0) {
            flush();
            tokens.push({ kind: 'ref', text: `#${seq}`, refSeq: seq });
            i = j;
            continue;
          }
        }
      }
    }
    buffer += ch;
    i++;
  }
  flush();
  return tokens;
}

// MARK: - Coordinator Composer Prefills & Direct Message Wire Params

export function swarmSwitchModelPrompt(memberName: string): string {
  return `Switch @${memberName} to another model and let me know which models are available.`;
}

export function swarmRemoveMemberPrompt(memberName: string): string {
  return `Remove @${memberName} from the swarm once any unfinished work is landed, and clean up its workspace.`;
}

export function buildSessionsSnapshotParams(rawSessionId: string): Object {
  return { sessionId: rawSessionId };
}

export function buildSwarmDirectMessageParams(rawMemberSessionId: string, text: string): Object {
  return {
    sessionId: rawMemberSessionId,
    content: [{ type: 'text', text: text.trim() }],
  };
}
