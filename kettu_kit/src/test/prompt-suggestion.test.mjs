// When the composer may suggest the next message.

import assert from 'node:assert/strict';
import test from 'node:test';
import { canDisplaySuggestion } from '../main/ets/index.ts';

const idle = { isConnected: true, status: 'idle', isActivelyRunning: false, origin: 'user' };

test('no next message is suggested while a workflow the conversation started runs, and again once it ended', () => {
  assert.equal(canDisplaySuggestion({ ...idle, hasRunningTask: true }), false);
  assert.equal(canDisplaySuggestion({ ...idle, hasRunningTask: false }), true);
  assert.equal(canDisplaySuggestion(idle), true);
});
