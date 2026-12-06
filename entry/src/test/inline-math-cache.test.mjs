import test from 'node:test';
import assert from 'node:assert/strict';

import {
  argbHexToCssColor,
  buildInlineMathKey,
  fitInlineMathSize,
  InlineMathCache,
} from '../main/ets/state/InlineMathCache.ts';

test('argbHexToCssColor converts ArkUI #AARRGGBB and preserves #RRGGBB', () => {
  assert.equal(argbHexToCssColor('#1F1F1F'), '#1F1F1F');
  assert.equal(argbHexToCssColor('#CC000000'), 'rgba(0,0,0,0.8)');
  assert.equal(argbHexToCssColor('#E0FFFFFF'), 'rgba(255,255,255,0.878)');
  assert.equal(argbHexToCssColor('invalid'), '#1F1F1F');
});

test('fitInlineMathSize scales wide formulas proportionally and keeps normal sizes intact', () => {
  assert.deepEqual(fitInlineMathSize(42, 18, 300), { width: 42, height: 18 });
  assert.deepEqual(fitInlineMathSize(600, 40, 300), { width: 300, height: 20 });
});

test('InlineMathCache deduplicates requests, protects retained entries from LRU eviction, and disposes evicted images', () => {
  const disposed = [];
  const cache = new InlineMathCache(16, (img) => disposed.push(img));

  const pinnedKey = buildInlineMathKey('D_1', '#1F1F1F', 16, false);
  assert.equal(cache.request('D_1', '#1F1F1F', 16, false), true);
  // 重复请求同一个公式不会重复入队
  assert.equal(cache.request('D_1', '#1F1F1F', 16, false), false);
  cache.retain([pinnedKey]);

  const first = cache.nextPending();
  assert.equal(first?.key, pinnedKey);
  assert.equal(cache.nextPending(), undefined);
  cache.resolveReady(pinnedKey, 'pm-pinned', 24, 18);
  assert.equal(cache.peek(pinnedKey)?.status, 'ready');

  // 写入超过 maxKept 的离屏条目，触发 LRU 淘汰
  for (let i = 0; i < 20; i++) {
    const tex = `x_${i}`;
    cache.request(tex, '#1F1F1F', 16, false);
    const req = cache.nextPending();
    assert.ok(req !== undefined);
    cache.resolveReady(req.key, `pm-${i}`, 20, 16);
  }

  // 在屏保活的公式绝不会被淘汰释放
  assert.equal(cache.peek(pinnedKey)?.image, 'pm-pinned');
  assert.ok(!disposed.includes('pm-pinned'));
  assert.ok(disposed.length >= 4);

  // 释放保活引用并标记语法错误条目
  cache.release([pinnedKey]);
  const badKey = buildInlineMathKey('\\bad', '#1F1F1F', 16, false);
  cache.request('\\bad', '#1F1F1F', 16, false);
  const badReq = cache.nextPending();
  assert.equal(badReq?.key, badKey);
  cache.resolveFailed(badKey, 0, true);
  const badEntry = cache.peek(badKey);
  assert.equal(badEntry?.status, 'failed');
  assert.equal(badEntry?.isParseError, true);
});
