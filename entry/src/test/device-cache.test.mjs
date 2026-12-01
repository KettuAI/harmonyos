import test from 'node:test';
import assert from 'node:assert/strict';
import { DeviceCache, formatBytes } from '../main/ets/state/DeviceCache.ts';

// In-memory CacheFileOps: a recursive file tree keyed by absolute path.
function memoryFiles() {
  const files = new Map();
  const dirs = new Set(['/']);
  const parentOf = path => path.substring(0, path.lastIndexOf('/')) || '/';
  return {
    files,
    read(path) { return files.get(path); },
    write(path, text) {
      let dir = parentOf(path);
      const parts = [];
      while (!dirs.has(dir)) { parts.push(dir); dir = parentOf(dir); }
      for (const created of parts.reverse()) dirs.add(created);
      files.set(path, text);
    },
    remove(path, recursive) {
      if (dirs.has(path)) {
        if (recursive) {
          for (const key of [...files.keys()]) if (key.startsWith(path + '/')) files.delete(key);
          for (const dir of [...dirs]) if (dir !== path && dir.startsWith(path + '/')) dirs.delete(dir);
        }
        dirs.delete(path);
      }
      files.delete(path);
    },
    list(path) {
      const out = [];
      for (const key of files.keys()) if (parentOf(key) === path) out.push(key);
      for (const dir of dirs) if (dir !== path && parentOf(dir) === path) out.push(dir);
      return out;
    },
    size(path) {
      if (files.has(path)) return files.get(path).length;
      let total = 0;
      for (const [key, text] of files) if (key === path || key.startsWith(path + '/')) total += text.length;
      return total;
    },
  };
}

const tick = () => new Promise(resolve => setTimeout(resolve, 5));

function summary(id) {
  return { id, hostId: 'host', hostName: 'Desktop', title: 'T' + id, projectName: 'p', projectPath: '/p',
    agentId: 'codex', agentName: 'Codex', model: 'm', effort: 'medium', permissionMode: 'default',
    phase: 'idle', pendingRequestCount: 0, contextPercent: 0, updatedAt: 1, unread: false };
}

function thread(sessionId, entries) {
  return { sessionId, entries, queuedMessages: [] };
}

function entry(id, text) {
  return { id, kind: 'agent', createdAt: 1, text };
}

test('lists round-trip through a debounced write', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, undefined, 1);
  t.after(() => cache.close());
  cache.saveLists('host', () => ({ savedAt: 7, sessions: [summary('a'), summary('b')] }));
  await tick();
  const cached = cache.lists('host');
  assert.equal(cached.savedAt, 7);
  assert.deepEqual(cached.sessions.map(s => s.id), ['a', 'b']);
  assert.equal(cache.size() > 0, true);
});

test('threads round-trip and drop optimistic, streaming and render marks', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, undefined, 1);
  t.after(() => cache.close());
  const live = thread('s1', [
    entry('done', 'hello'),
    { ...entry('echoed', 'live'), renderId: 'optimistic:x' },
    { ...entry('streaming', 'partial'), streaming: true },
    entry('optimistic:pending', 'unsent'),
  ]);
  live.suggestion = 'Review changes';
  cache.saveThread('host', 's1', () => ({ savedAt: 3, thread: live }));
  await tick();
  const cached = cache.thread('host', 's1');
  assert.equal(cached.thread.suggestion, undefined);
  assert.equal(live.suggestion, 'Review changes');
  assert.deepEqual(cached.thread.entries.map(e => e.id), ['done', 'echoed', 'streaming']);
  assert.equal(cached.thread.entries[1].renderId, undefined);
  assert.equal(cached.thread.entries[2].streaming, undefined);
  assert.equal(cached.thread.sessionId, 's1');
});

test('a second save replaces the thread copy instead of orphaning it', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, undefined, 1);
  t.after(() => cache.close());
  cache.saveThread('host', 's1', () => ({ savedAt: 3, thread: thread('s1', [entry('one', 'old')]) }));
  await tick();
  cache.saveThread('host', 's1', () => ({ savedAt: 5, thread: thread('s1', [entry('two', 'new')]) }));
  await tick();
  const jsons = files.list('/cache').length === 0 ? [] :
    files.list(files.list('/cache')[0] + '/threads');
  assert.equal(jsons.length, 1);
  assert.deepEqual(cache.thread('host', 's1').thread.entries.map(e => e.id), ['two']);
});

test('threads are evicted past the per-host limit, oldest saved first', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, { threadsPerHost: 2, entriesPerThread: 500, bytesPerThread: 512 * 1024 }, 1);
  t.after(() => cache.close());
  for (const [name, at] of [['old', 1], ['mid', 2], ['new', 3]]) {
    cache.saveThread('host', name, () => ({ savedAt: at, thread: thread(name, [entry(name, name)]) }));
    cache.flush();
  }
  assert.equal(cache.thread('host', 'old'), undefined);
  assert.notEqual(cache.thread('host', 'mid'), undefined);
  assert.notEqual(cache.thread('host', 'new'), undefined);
});

test('threads over the byte budget keep only their newest entries', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, { threadsPerHost: 10, entriesPerThread: 500, bytesPerThread: 200 }, 1);
  t.after(() => cache.close());
  const entries = [];
  for (let i = 0; i < 20; i++) entries.push(entry('e' + i, 'x'.repeat(40)));
  cache.saveThread('host', 'big', () => ({ savedAt: 1, thread: thread('big', entries) }));
  cache.flush();
  const cached = cache.thread('host', 'big');
  assert.equal(cached.thread.entries.length < 20, true);
  assert.equal(cached.thread.entries[cached.thread.entries.length - 1].id, 'e19');
  // Entries in a row from the end: no hole in a saved thread.
  const ids = cached.thread.entries.map(e => Number(e.id.slice(1)));
  for (let i = 1; i < ids.length; i++) assert.equal(ids[i], ids[i - 1] + 1);
});

test('remove drops one host and its pending writes, never the others', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, undefined, 1);
  t.after(() => cache.close());
  cache.saveLists('a', () => ({ savedAt: 1, sessions: [summary('x')] }));
  cache.saveLists('b', () => ({ savedAt: 1, sessions: [summary('y')] }));
  cache.flush();
  cache.remove('a');
  assert.equal(cache.lists('a'), undefined);
  assert.notEqual(cache.lists('b'), undefined);
  // A write saved before the removal does not land after it.
  cache.saveLists('a', () => ({ savedAt: 2, sessions: [summary('z')] }));
  cache.remove('a');
  cache.flush();
  assert.equal(cache.lists('a'), undefined);
});

test('removeAll clears everything and invalidates pending writes', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, undefined, 1);
  t.after(() => cache.close());
  cache.saveLists('host', () => ({ savedAt: 1, sessions: [summary('x')] }));
  cache.flush();
  cache.saveLists('host', () => ({ savedAt: 2, sessions: [summary('x')] }));
  cache.removeAll();
  assert.equal(cache.size(), 0);
  assert.equal(cache.lists('host'), undefined);
  await tick();
  assert.equal(cache.lists('host'), undefined);
});

test('corrupt cache files read as misses', async t => {
  const files = memoryFiles();
  const cache = new DeviceCache('/cache', files, undefined, 1);
  t.after(() => cache.close());
  cache.saveLists('host', () => ({ savedAt: 1, sessions: [summary('x')] }));
  cache.flush();
  for (const key of [...files.files.keys()]) files.files.set(key, '{broken');
  assert.equal(cache.lists('host'), undefined);
});

test('formatBytes matches the iOS byte count style', () => {
  assert.equal(formatBytes(0), '0 B');
  assert.equal(formatBytes(4000), '4 kB');
  assert.equal(formatBytes(2800000), '2.8 MB');
  assert.equal(formatBytes(11700000), '11.7 MB');
  assert.equal(formatBytes(14500000), '14.5 MB');
  assert.equal(formatBytes(1500000000), '1.5 GB');
});
