// Host-scoped Android wire protocol adapter. Transport and UI identity belong to the caller.
import type { SessionSummary, SessionThread, ThreadEntry, PlanStep } from '../../../../../kettu_kit/src/main/ets/model/DomainModels';

type WireObject = Record<string, unknown>;

export interface LiveSessionRequest {
  type: 'request';
  id: number;
  method: string;
  params: WireObject;
}

export interface LiveAgent {
  id: string;
  name: string;
}

export interface LiveSessionAck {
  requestId: number;
  method: string;
  sessionId?: string;
  itemId?: string | null;
}

export interface LiveSessionError {
  code: string;
  message: string;
  reason?: string;
  requestId?: number;
  method?: string;
  sessionId?: string;
}

export interface LiveSessionUpdate {
  sessions?: SessionSummary[];
  summary?: SessionSummary;
  thread?: SessionThread;
  agents?: LiveAgent[];
  removedSessionId?: string;
  ack?: LiveSessionAck;
  error?: LiveSessionError;
  resyncSessionId?: string;
}

interface PendingRequest {
  request: LiveSessionRequest;
  listEvents: WireObject[];
  removed: boolean;
}

interface WireThread {
  session: WireObject;
  entries: WireObject[];
  seq: number;
  partial: boolean;
}

function object(value: unknown): WireObject {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new Error('Expected a protocol object');
  }
  return value as WireObject;
}

function array(value: unknown): unknown[] {
  if (!Array.isArray(value)) throw new Error('Expected a protocol array');
  return value;
}

function text(value: unknown): string {
  return typeof value === 'string' ? value : '';
}

function identifier(value: unknown): string {
  const id = text(value);
  if (id.length === 0) throw new Error('Missing protocol identifier');
  return id;
}

function number(value: unknown, fallback: number = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function sequence(value: unknown): number {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < 0) {
    throw new Error('Invalid protocol sequence');
  }
  return value;
}

function contentText(value: unknown): string {
  if (value === undefined || value === null) return '';
  return array(value).map((item: unknown): string => {
    const part = object(item);
    if (part.type === 'text') return text(part.text);
    if (part.type === 'markdown') return text(part.markdown);
    return '';
  }).filter((part: string): boolean => part.length > 0).join('\n');
}

function mapEntry(raw: WireObject): ThreadEntry | null {
  const id = identifier(raw.id);
  const createdAt = number(raw.at);
  if (raw.kind === 'user') return { id, kind: 'user', createdAt, text: contentText(raw.content) };
  if (raw.kind === 'agent' || raw.kind === 'thought') {
    return { id, kind: 'assistant', createdAt, text: text(raw.markdown), streaming: raw.streaming === true };
  }
  if (raw.kind === 'tool') {
    return {
      id, kind: 'tool', createdAt,
      tool: {
        id, name: text(raw.title), summary: text(raw.description),
        status: raw.status === 'completed' ? 'done' :
          raw.status === 'failed' || raw.status === 'cancelled' ? 'error' : 'running',
        output: contentText(raw.content),
      },
    };
  }
  if (raw.kind === 'plan') {
    const planSteps = array(raw.items ?? []).map((value: unknown): PlanStep => {
      const item = object(value);
      return {
        title: text(item.content),
        status: item.status === 'completed' ? 'done' : item.status === 'in_progress' ? 'in_progress' : 'pending',
      };
    });
    return { id, kind: 'plan', createdAt, planSteps };
  }
  if (raw.kind === 'notice' || raw.kind === 'compaction') {
    const message = raw.kind === 'notice' ? [text(raw.title), text(raw.description)].filter(Boolean).join('\n') : text(raw.summary);
    return { id, kind: 'assistant', createdAt, text: message };
  }
  // shortcut: other host entry kinds stay in raw state, add domain mappings when their UI is supported.
  return null;
}

function mapThread(raw: WireThread): SessionThread {
  const entries: ThreadEntry[] = [];
  for (const entry of raw.entries) {
    const mapped = mapEntry(entry);
    if (mapped !== null) entries.push(mapped);
  }
  const queuedMessages = array(raw.session.queue ?? []).map((item: unknown): string => contentText(object(item).content));
  return { sessionId: identifier(raw.session.id), entries, queuedMessages };
}

function appendOutput(entry: WireObject, delta: string): WireObject {
  if (entry.kind !== 'tool') throw new Error('Output patch requires a tool entry');
  const content = array(entry.content ?? []).map(object);
  const last = content[content.length - 1];
  let previous = '';
  if (last?.type === 'markdown') {
    previous = text(last.markdown);
    const fence = previous.match(/^(`{3,})\n([\s\S]*)\n\1$/);
    if (fence !== null) previous = fence[2];
    if (last.trailingNewline === true) previous += '\n';
    content.pop();
  }
  let output = previous + delta;
  if (output.length > 65536) output = '…\n' + output.slice(-65536);
  let ticks = '```';
  while (output.includes(ticks)) ticks += '`';
  const markdown = ticks + '\n' + output.replace(/\n$/, '') + '\n' + ticks;
  content.push({ type: 'markdown', markdown, trailingNewline: output.endsWith('\n') });
  return { ...entry, content };
}

function applyBatch(current: WireThread, batch: WireObject): WireThread {
  const seq = sequence(batch.seq);
  if (seq <= current.seq) return current;
  const first = sequence(batch.from ?? seq);
  if (first !== current.seq + 1 || first > seq) throw new Error('Session patch sequence gap');
  let session = current.session;
  let entries = current.entries.slice();
  for (const value of array(batch.patches ?? [])) {
    const patch = object(value);
    if (patch.op === 'session.update') {
      session = { ...session, ...object(patch.changes) };
    } else if (patch.op === 'thread.reset') {
      entries = [];
    } else if (patch.op === 'entry.add') {
      const entry = object(patch.entry);
      const id = identifier(entry.id);
      const index = entries.findIndex((candidate: WireObject): boolean => candidate.id === id);
      if (index < 0) entries.push(entry);
      else entries[index] = entry;
    } else {
      const id = identifier(patch.id);
      const index = entries.findIndex((entry: WireObject): boolean => entry.id === id);
      if (patch.op === 'thread.truncate') {
        if (index < 0) throw new Error('Truncation entry is outside the loaded thread');
        entries = entries.slice(0, index);
      } else if (patch.op === 'entry.appendText' || patch.op === 'entry.appendOutput' || patch.op === 'entry.update') {
        if (index < 0) {
          if (current.partial) continue;
          throw new Error('Patch references an unknown entry');
        }
        const entry = entries[index];
        if (patch.op === 'entry.update') {
          entries[index] = { ...entry, ...object(patch.changes) };
        } else {
          if (typeof patch.text !== 'string') throw new Error('Missing patch text');
          if (patch.op === 'entry.appendOutput') entries[index] = appendOutput(entry, patch.text);
          else if (entry.kind === 'compaction') entries[index] = { ...entry, summary: text(entry.summary) + patch.text };
          else if (entry.kind === 'agent' || entry.kind === 'thought') entries[index] = { ...entry, markdown: text(entry.markdown) + patch.text };
          else throw new Error('Text patch requires a text entry');
        }
      } else throw new Error('Unsupported session patch');
    }
  }
  if (session.id !== current.session.id) throw new Error('Session identity changed in a patch');
  return { session, entries, seq, partial: current.partial };
}

export class LiveSessions {
  private readonly hostId: string;
  private readonly hostName: string;
  private nextId: number = 1;
  private pending: Map<number, PendingRequest> = new Map();
  private summaries: Map<string, WireObject> = new Map();
  private threads: Map<string, WireThread> = new Map();
  private buffered: Map<string, WireObject[]> = new Map();
  private agentNames: Map<string, string> = new Map();
  private latestListId: number = 0;

  constructor(hostId: string, hostName: string) {
    this.hostId = hostId;
    this.hostName = hostName;
  }

  private request(method: string, params: WireObject = {}): LiveSessionRequest {
    const request: LiveSessionRequest = { type: 'request', id: this.nextId++, method, params };
    this.pending.set(request.id, { request, listEvents: [], removed: false });
    return request;
  }

  // Summary/removal events are sent by the host connection without a separate subscribe RPC.
  listSessions(): LiveSessionRequest { return this.request('sessions.list'); }

  listAgents(): LiveSessionRequest { return this.request('agents.list'); }

  createSession(agentId: string, projectPath: string | null): LiveSessionRequest {
    return this.request('sessions.create', { agentId: identifier(agentId), projectPath, options: {} });
  }

  // Send these in order, as Android's watchAndOpen does, to avoid losing the first patch.
  openSession(sessionId: string): LiveSessionRequest[] {
    identifier(sessionId);
    this.buffered.set(sessionId, []);
    return [this.request('sessions.watch', { sessionId }), this.request('sessions.open', { sessionId })];
  }

  snapshotSession(sessionId: string): LiveSessionRequest {
    identifier(sessionId);
    if (!this.buffered.has(sessionId)) this.buffered.set(sessionId, []);
    return this.request('sessions.snapshot', { sessionId });
  }

  unwatchSession(sessionId: string): LiveSessionRequest {
    identifier(sessionId);
    this.buffered.delete(sessionId);
    return this.request('sessions.unwatch', { sessionId });
  }

  sendText(sessionId: string, message: string): LiveSessionRequest {
    return this.textRequest('sessions.prompt', sessionId, message);
  }

  queueText(sessionId: string, message: string): LiveSessionRequest {
    return this.textRequest('sessions.queue', sessionId, message);
  }

  private textRequest(method: string, sessionId: string, message: string): LiveSessionRequest {
    identifier(sessionId);
    if (message.trim().length === 0) throw new Error('Message text is empty');
    return this.request(method, { sessionId, content: [{ type: 'text', text: message }] });
  }

  // Clear pending requests on transport loss. Request IDs stay monotonic to reject late replies.
  reset(): void {
    this.pending.clear();
    this.summaries.clear();
    this.threads.clear();
    this.buffered.clear();
    this.agentNames.clear();
  }

  failRequest(requestId: number, message: string): LiveSessionUpdate | null {
    const pending = this.pending.get(requestId);
    if (pending === undefined) return null;
    this.pending.delete(requestId);
    const request = pending.request;
    this.releaseBuffer(request);
    return { error: { requestId, method: request.method, sessionId: text(request.params.sessionId) || undefined, code: 'transport', message } };
  }

  private releaseBuffer(request: LiveSessionRequest): void {
    if (request.method !== 'sessions.open' && request.method !== 'sessions.snapshot') return;
    const sessionId = text(request.params.sessionId);
    for (const pending of this.pending.values()) {
      if (pending.request.params.sessionId === sessionId &&
        (pending.request.method === 'sessions.open' || pending.request.method === 'sessions.snapshot')) return;
    }
    this.buffered.delete(sessionId);
  }

  // Accept decoded JSON or JSON text. null means the message belongs to another handler.
  receive(message: unknown): LiveSessionUpdate | null {
    let request: LiveSessionRequest | undefined;
    let sessionId: string | undefined;
    let resyncSessionId: string | undefined;
    try {
      const raw = object(typeof message === 'string' ? JSON.parse(message) : message);
      if (raw.type === 'response' || raw.type === 'error') {
        const id = sequence(raw.id);
        const pending = this.pending.get(id);
        if (pending === undefined) return null;
        request = pending.request;
        sessionId = text(request.params.sessionId) || undefined;
        this.pending.delete(id);
        if (raw.type === 'error') {
          this.releaseBuffer(request);
          const error = object(raw.error);
          const data = error.data === undefined || error.data === null ? {} : object(error.data);
          return { error: { requestId: id, method: request.method, sessionId,
            code: text(error.code) || 'internal', message: text(error.message) || 'Host request failed', reason: text(data.reason) || undefined } };
        }
        if (pending.removed) return { ack: { requestId: id, method: request.method, sessionId } };
        if (request.method === 'sessions.open' || request.method === 'sessions.snapshot') resyncSessionId = sessionId;
        const update = this.response(pending, raw.result);
        const ack: LiveSessionAck = { requestId: id, method: request.method, sessionId };
        if (request.method === 'sessions.queue') {
          ack.itemId = raw.result === null || raw.result === undefined ? null : text(object(raw.result).itemId) || null;
        }
        update.ack = ack;
        return update;
      }
      const event = raw.type === 'event' ? object(raw.event) : raw;
      if (event.type === 'session.summary' || event.type === 'session.removed') {
        this.applyListEvent(this.summaries, event);
        for (const pending of this.pending.values()) {
          if (pending.request.method === 'sessions.list') pending.listEvents.push(event);
          if (event.type === 'session.removed' && pending.request.params.sessionId === event.sessionId) pending.removed = true;
        }
        if (event.type === 'session.removed') {
          const removedSessionId = identifier(event.sessionId);
          this.threads.delete(removedSessionId);
          this.buffered.delete(removedSessionId);
          return { sessions: this.sessionList(), removedSessionId };
        }
        const summary = object(event.summary);
        const current = this.threads.get(identifier(summary.id));
        if (current !== undefined) {
          this.threads.set(identifier(summary.id), { ...current, session: { ...current.session, ...summary } });
        }
        return { sessions: this.sessionList(), summary: this.mapSummary(object(event.summary)) };
      }
      if (event.type === 'session.patches') {
        const batch = object(event.batch);
        sessionId = identifier(batch.sessionId);
        resyncSessionId = sessionId;
        const waiting = this.buffered.get(sessionId);
        if (waiting !== undefined) {
          waiting.push(batch);
          return {};
        }
        const current = this.threads.get(sessionId);
        if (current === undefined) return {};
        const next = applyBatch(current, batch);
        return this.publishThread(sessionId, next);
      }
      return null;
    } catch (cause) {
      if (request !== undefined) this.releaseBuffer(request);
      const error: LiveSessionError = {
        code: 'invalid_message', message: cause instanceof Error ? cause.message : 'Invalid session message',
        requestId: request?.id, method: request?.method, sessionId,
      };
      return { error, resyncSessionId };
    }
  }

  private response(pending: PendingRequest, result: unknown): LiveSessionUpdate {
    const request = pending.request;
    if (request.method === 'sessions.list') {
      if (request.id < this.latestListId) return {};
      let summaries: Map<string, WireObject>;
      let changed: unknown[];
      if (Array.isArray(result)) {
        summaries = new Map();
        changed = result;
      } else {
        const delta = object(result);
        if (typeof delta.full !== 'boolean') throw new Error('Invalid session list result');
        sequence(delta.revision);
        summaries = delta.full ? new Map() : new Map(this.summaries);
        changed = array(delta.changed ?? []);
        for (const id of array(delta.removed ?? [])) summaries.delete(identifier(id));
      }
      for (const value of changed) {
        const summary = object(value);
        this.mapSummary(summary);
        summaries.set(identifier(summary.id), summary);
      }
      for (const event of pending.listEvents) this.applyListEvent(summaries, event);
      this.summaries = summaries;
      this.latestListId = request.id;
      return { sessions: this.sessionList() };
    }
    if (request.method === 'agents.list') {
      const agents: LiveAgent[] = [];
      const names: Map<string, string> = new Map();
      for (const value of array(result)) {
        const agent = object(value);
        const id = identifier(agent.id);
        const name = text(agent.name) || id;
        names.set(id, name);
        const pkg = agent.package === undefined || agent.package === null ? {} : object(agent.package);
        const missing = ['not-installed', 'node-missing', 'node-outdated'].includes(text(agent.state));
        if (!missing && agent.registered !== false && agent.disabled !== true && agent.hidden !== true &&
          (pkg.installed !== false || (agent.cli !== undefined && agent.cli !== null))) agents.push({ id, name });
      }
      this.agentNames = names;
      return { agents, sessions: this.sessionList() };
    }
    if (request.method === 'sessions.create') {
      const raw = object(result);
      const summary = this.mapSummary(raw);
      this.summaries.set(summary.id, raw);
      for (const pending of this.pending.values()) {
        if (pending.request.method === 'sessions.list') pending.listEvents.push({ type: 'session.summary', summary: raw });
      }
      return { summary, sessions: this.sessionList() };
    }
    if (request.method === 'sessions.open' || request.method === 'sessions.snapshot') {
      const raw = object(result);
      const sessionId = identifier(request.params.sessionId);
      const session = object(raw.session);
      if (session.id !== sessionId) throw new Error('Snapshot session does not match request');
      let thread: WireThread = { session, entries: array(raw.entries ?? []).map(object), seq: sequence(raw.seq), partial: raw.older !== undefined && raw.older !== null };
      for (const batch of this.buffered.get(sessionId) ?? []) thread = applyBatch(thread, batch);
      const current = this.threads.get(sessionId);
      if (current !== undefined && current.seq > thread.seq) {
        this.releaseBuffer(request);
        return {};
      }
      const update = this.publishThread(sessionId, thread);
      this.buffered.delete(sessionId);
      return update;
    }
    return {};
  }

  private publishThread(sessionId: string, raw: WireThread): LiveSessionUpdate {
    const thread = mapThread(raw);
    const merged: WireObject = { ...this.summaries.get(sessionId), ...raw.session };
    const summary = this.mapSummary(merged);
    this.threads.set(sessionId, raw);
    this.summaries.set(sessionId, merged);
    return { thread, summary, sessions: this.sessionList() };
  }

  private applyListEvent(summaries: Map<string, WireObject>, event: WireObject): void {
    if (event.type === 'session.removed') summaries.delete(identifier(event.sessionId));
    else {
      const summary = object(event.summary);
      this.mapSummary(summary);
      summaries.set(identifier(summary.id), summary);
    }
  }

  private sessionList(): SessionSummary[] {
    const sessions: SessionSummary[] = [];
    for (const summary of this.summaries.values()) {
      if (summary.archivedAt != null || summary.prepared != null || summary.origin === 'bot_main' || summary.origin === 'bot_work') continue;
      sessions.push(this.mapSummary(summary));
    }
    return sessions;
  }

  private mapSummary(raw: WireObject): SessionSummary {
    const id = identifier(raw.id);
    const agentId = identifier(raw.agentId);
    const projectPath = text(raw.projectPath);
    const projectName = projectPath.replace(/[\\/]+$/, '').split(/[\\/]/).pop() || '';
    const pendingRequestCount = number(raw.permissionCount);
    const status = text(raw.status);
    const needsYou = pendingRequestCount > 0 || raw.attention === 'permission' || status === 'awaiting_permission' || status === 'auth_required';
    const usage = raw.usage === undefined || raw.usage === null ? {} : object(raw.usage);
    const limit = number(usage.size);
    return {
      id, hostId: this.hostId, hostName: this.hostName,
      title: text(raw.title) || projectName || agentId, projectName, projectPath,
      branch: text(raw.branch) || undefined, agentId, agentName: this.agentNames.get(agentId) ?? agentId,
      model: text(raw.model), effort: 'medium', permissionMode: 'default',
      phase: needsYou ? 'needs_you' : status === 'failed' || raw.attention === 'error' ? 'error' : status === 'running' || status === 'starting' ? 'running' : 'idle',
      needsYouReason: needsYou ? status : undefined, pendingRequestCount,
      contextPercent: limit > 0 ? Math.min(100, Math.max(0, number(usage.used) * 100 / limit)) : 0,
      updatedAt: number(raw.updatedAt), unread: raw.attention === 'unread', pinned: raw.pinnedAt != null,
    };
  }
}
