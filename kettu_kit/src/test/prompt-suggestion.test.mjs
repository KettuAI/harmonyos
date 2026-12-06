import test from 'node:test';
import assert from 'node:assert/strict';
import {
  acceptedSuggestionText, canDisplaySuggestion, previewSuggestionText, PromptSuggestionState,
} from '../main/ets/index.ts';

test('previewSuggestionText collapses whitespace and acceptedSuggestionText preserves raw text', () => {
  assert.equal(previewSuggestionText('  Run\n\tthe   tests\nnow  '), 'Run the tests now');
  assert.equal(previewSuggestionText('   \n\t  '), null);
  assert.equal(acceptedSuggestionText('Run\nthe tests'), 'Run\nthe tests');
  assert.equal(acceptedSuggestionText('   '), null);
});

test('canDisplaySuggestion enforces all idle, origin, and composer ownership guards', () => {
  const base = {
    isConnected: true,
    status: 'ready',
    isActivelyRunning: false,
    origin: 'user',
  };
  assert.equal(canDisplaySuggestion(base), true);
  assert.equal(canDisplaySuggestion({ ...base, status: 'running', isActivelyRunning: false }), true); // waitingBackground
  assert.equal(canDisplaySuggestion({ ...base, isConnected: false }), false);
  assert.equal(canDisplaySuggestion({ ...base, isActivelyRunning: true }), false);
  assert.equal(canDisplaySuggestion({ ...base, status: 'starting' }), false);
  assert.equal(canDisplaySuggestion({ ...base, origin: 'subagent' }), false);
  assert.equal(canDisplaySuggestion({ ...base, hasDraftText: true }), false);
  assert.equal(canDisplaySuggestion({ ...base, isRewound: true }), false);
  assert.equal(canDisplaySuggestion({ ...base, hasLimitReached: true }), false);
  assert.equal(canDisplaySuggestion({ ...base, isPickerOpen: true }), false);
});

test('PromptSuggestionState suppresses during in-flight send, restores on failure, and hides until superseded on success', () => {
  const state = new PromptSuggestionState();
  state.observe('Run the unit tests', false);
  assert.equal(state.visible('Run the unit tests'), 'Run the unit tests');

  // Optimistic hide during failed send restores the suggestion.
  const hold1 = state.beginSend('Run the unit tests');
  assert.equal(state.visible('Run the unit tests'), null);
  state.endSend(hold1, true);
  assert.equal(state.visible('Run the unit tests'), 'Run the unit tests');

  // Successful send keeps old suggestion hidden until a new suggestion arrives.
  const hold2 = state.beginSend('Run the unit tests');
  state.endSend(hold2, false);
  assert.equal(state.visible('Run the unit tests'), null);
  state.observe('Commit the changes', false);
  assert.equal(state.visible('Commit the changes'), 'Commit the changes');

  // Explicit dismiss hides until host emits a different suggestion.
  state.dismiss('Commit the changes');
  assert.equal(state.visible('Commit the changes'), null);
  state.observe('Open a pull request', false);
  assert.equal(state.visible('Open a pull request'), 'Open a pull request');
});
