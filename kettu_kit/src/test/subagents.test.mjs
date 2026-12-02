import test from 'node:test';
import assert from 'node:assert/strict';
import {
  directSubagents,
  groupInboxSessions,
  hasRunningSubSession,
  hasWaitingSubSession,
  partitionHostSessions,
  subagentDisplayTitle,
  subSessionList,
} from '../main/ets/index.ts';
import { LiveSessions } from '../../../entry/src/main/ets/state/LiveSessions.ts';

const respond = (wire, request, result) => wire.receive({ type: 'response', id: request.id, result });
const emit = (wire, event) => wire.receive({ type: 'event', event });

test('LiveSessions hides sub-agents, routines, tasks, and child sub-sessions from top-level sessions list', () => {
  const wire = new LiveSessions('h1', 'Desk');
  const req = wire.listSessions();
  const update = respond(wire, req, [
    { id: 'main', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: 'Main chat', status: 'ready', attention: 'none', origin: 'user', createdAt: 10, updatedAt: 100 },
    { id: 'sub-1', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: null, description: 'Explore codebase', status: 'running', attention: 'none', origin: 'subagent', parentId: 'main', createdAt: 20, updatedAt: 120 },
    { id: 'sub-2', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: null, description: null, status: 'ready', attention: 'none', origin: 'subagent', parentId: 'main', createdAt: 30, updatedAt: 130 },
    { id: 'orphan-sub', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: null, status: 'ready', attention: 'none', origin: 'subagent', parentId: 'missing', createdAt: 35, updatedAt: 135 },
    { id: 'child-user', agentId: 'claude', projectPath: 'E:\\code\\harmonyos', title: 'Started child', status: 'ready', attention: 'none', origin: 'user', parentId: 'main', createdAt: 40, updatedAt: 140 },
    { id: 'routine-1', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: 'Nightly', status: 'ready', attention: 'none', origin: 'routine', createdAt: 50, updatedAt: 150 },
    { id: 'task-step', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: 'Review step', status: 'ready', attention: 'none', origin: 'task', createdAt: 60, updatedAt: 160 },
    { id: 'future-1', agentId: 'codex', projectPath: 'E:\\code\\harmonyos', title: 'Future', status: 'ready', attention: 'none', origin: 'future_origin', createdAt: 70, updatedAt: 170 },
  ]);

  assert.deepEqual(update.sessions.map(s => s.id), ['main']);
  assert.deepEqual(update.subSessions.map(s => s.id).sort(), ['child-user', 'orphan-sub', 'sub-1', 'sub-2']);

  // Sub-agents never fall back to projectName ("harmonyos") for their title.
  const sub1 = update.subSessions.find(s => s.id === 'sub-1');
  const sub2 = update.subSessions.find(s => s.id === 'sub-2');
  assert.equal(sub1.title, 'Explore codebase');
  assert.equal(sub1.parentId, 'main');
  assert.equal(sub2.title, '');
  assert.equal(subagentDisplayTitle(sub2, 'Sub-agent', 'New session'), 'Sub-agent');
});

test('archiving a parent hides its sub-agents and child sub-sessions too', () => {
  const wire = new LiveSessions('h1', 'Desk');
  const update = respond(wire, wire.listSessions(), [
    { id: 'archived-parent', agentId: 'codex', projectPath: '/p', title: 'Old', status: 'ready', origin: 'user', archivedAt: 500, updatedAt: 10 },
    { id: 'child-of-archived', agentId: 'codex', projectPath: '/p', title: null, description: 'Worker', status: 'ready', origin: 'subagent', parentId: 'archived-parent', updatedAt: 20 },
    { id: 'grandchild', agentId: 'codex', projectPath: '/p', title: 'Deep', status: 'ready', origin: 'user', parentId: 'child-of-archived', updatedAt: 30 },
    { id: 'live', agentId: 'codex', projectPath: '/p', title: 'Live', status: 'ready', origin: 'user', updatedAt: 40 },
  ]);

  assert.deepEqual(update.sessions.map(s => s.id), ['live']);
  assert.deepEqual(update.subSessions, []);
});

test('subagent and session_started thread entries preserve child sessionId and kind', () => {
  const wire = new LiveSessions('h1', 'Desk');
  const reqs = wire.openSession('main');
  respond(wire, reqs[0], null);
  const opened = respond(wire, reqs[1], {
    session: { id: 'main', agentId: 'codex', projectPath: '/p', title: 'Main', status: 'ready', origin: 'user', updatedAt: 10 },
    entries: [
      { id: 'e1', kind: 'subagent', sessionId: 'sub-1', title: 'Inspect build', at: 11 },
      { id: 'e2', kind: 'session_started', sessionId: 'child-1', title: 'Fix tests', at: 12 },
    ],
    seq: 0,
  });

  assert.deepEqual(opened.thread.entries[0].subagent, {
    sessionId: 'sub-1',
    startedSession: false,
    title: 'Inspect build',
  });
  assert.deepEqual(opened.thread.entries[1].subagent, {
    sessionId: 'child-1',
    startedSession: true,
    title: 'Fix tests',
  });

  // Opening a sub-agent thread surfaces origin, parentId, and subagent.canCancel without leaking into top-level sessions.
  const subReqs = wire.openSession('sub-1');
  respond(wire, subReqs[0], null);
  const subOpened = respond(wire, subReqs[1], {
    session: {
      id: 'sub-1', agentId: 'codex', projectPath: '/p', title: null, status: 'running',
      origin: 'subagent', parentId: 'main', subagent: { description: 'Inspect build', canCancel: false, stateKnown: true },
      updatedAt: 15,
    },
    entries: [],
    seq: 0,
  });
  assert.equal(subOpened.thread.origin, 'subagent');
  assert.equal(subOpened.thread.parentId, 'main');
  assert.equal(subOpened.thread.subagentCanCancel, false);
  assert.equal(subOpened.thread.subagentDescription, 'Inspect build');
  assert.deepEqual(subOpened.sessions.map(s => s.id), ['main']);
  assert.deepEqual(subOpened.subSessions.map(s => s.id), ['sub-1']);
});

test('subSessionList, directSubagents, and groupInboxSessions aggregate descendant activity accurately', () => {
  const base = (id, changes = {}) => ({
    id, hostId: 'h1', hostName: 'Desk', title: id, projectName: 'harmonyos', projectPath: '/h',
    agentId: 'codex', agentName: 'Codex', model: 'gpt', effort: 'medium', permissionMode: 'default',
    phase: 'idle', pendingRequestCount: 0, contextPercent: 0, createdAt: 1, updatedAt: 10, unread: false,
    origin: 'user',
    ...changes,
  });

  const all = [
    base('p1', { title: 'Parent 1', updatedAt: 100 }),
    base('p2', { title: 'Parent 2', updatedAt: 90 }),
    base('p3', { title: 'Parent 3', updatedAt: 80 }),
    base('sa1', { title: 'Search', origin: 'subagent', parentId: 'p1', phase: 'running', status: 'running', createdAt: 10 }),
    base('sa2', { title: 'Approve cmd', origin: 'subagent', parentId: 'p2', phase: 'needs_you', pendingRequestCount: 1, createdAt: 5 }),
    base('nested-child', { title: 'Deep child', origin: 'user', parentId: 'sa1', phase: 'idle', createdAt: 20 }),
    base('nested-sa', { title: 'Grandchild subagent', origin: 'subagent', parentId: 'nested-child', phase: 'running', createdAt: 25 }),
  ];

  const parts = partitionHostSessions(all);
  assert.deepEqual(parts.topLevel.map(s => s.id), ['p1', 'p2', 'p3']);
  assert.deepEqual(directSubagents('p1', parts.subSessions).map(s => s.id), ['sa1']);
  // subSessionList includes p1's direct sub-agents plus user children at any depth (even under sub-agents), not grandchild sub-agents.
  assert.deepEqual(subSessionList('p1', parts.subSessions).map(s => s.id), ['sa1', 'nested-child']);
  assert.equal(hasRunningSubSession('p1', parts.subSessions), true);
  assert.equal(hasWaitingSubSession('p2', parts.subSessions), true);
  assert.equal(hasRunningSubSession('p3', parts.subSessions), false);

  // groupInboxSessions lifts p2 to needsYou and p1 to running, while filtering out any sub-agents defensively.
  const grouped = groupInboxSessions(all, null, '', parts.subSessions);
  assert.deepEqual(grouped.needsYou.map(s => s.id), ['p2']);
  assert.deepEqual(grouped.running.map(s => s.id), ['p1']);
  assert.deepEqual(grouped.recent.map(s => s.id), ['p3']);

  // Live session.summary event updating a sub-agent never promotes it to top-level sessions.
  const wire = new LiveSessions('h1', 'Desk');
  emit(wire, { type: 'session.summary', summary: { id: 'p1', agentId: 'codex', projectPath: '/h', title: 'Main', status: 'ready', origin: 'user', updatedAt: 1 } });
  const subEvt = emit(wire, { type: 'session.summary', summary: { id: 'sa1', agentId: 'codex', projectPath: '/h', title: null, status: 'running', origin: 'subagent', parentId: 'p1', updatedAt: 2 } });
  assert.deepEqual(subEvt.sessions.map(s => s.id), ['p1']);
  assert.deepEqual(subEvt.subSessions.map(s => s.id), ['sa1']);
});
