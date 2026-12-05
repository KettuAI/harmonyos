import test from 'node:test';
import assert from 'node:assert/strict';
import {
  activeSpeed, effortDial, effortOptionForModel, groupModels, isBooleanOption, modelConfigSelects, modelRating,
  modelVendorMark, showingConfigOptions, shownEffortName, splitModelName, startConfigOptions, startValues,
  switchesOf, ultracodeOn,
} from '../main/ets/index.ts';

const option = (changes = {}) => ({
  id: 'mode', category: 'mode', name: 'Mode', value: 'auto', choices: [], ...changes,
});

test('effort dial puts Default first without its qualifier and strips a uniform heading', () => {
  const dial = effortDial(option({
    id: 'effort', category: 'thought_level', name: 'Thinking', value: 'medium',
    choices: [
      { value: 'default', name: 'Default (high)' },
      { value: 'low', name: 'Thinking: low' },
      { value: 'medium', name: 'Thinking: medium' },
      { value: 'high', name: 'Thinking: high' },
    ],
  }));
  assert.deepEqual(dial.stops.map((stop) => [stop.value, stop.name]), [
    ['default', 'Default'], ['low', 'low'], ['medium', 'medium'], ['high', 'high'],
  ]);
  assert.equal(dial.stops[0].isDefault, true);
  assert.equal(dial.shown, 'medium');
  assert.equal(shownEffortName(option({
    id: 'effort', category: 'thought_level', name: 'Thinking', value: 'default',
    choices: [
      { value: 'default', name: 'Default (high)' },
      { value: 'high', name: 'high' },
    ],
  })), null);
});

test('effort dial falls back to the middle level without a default', () => {
  const dial = effortDial(option({
    choices: [
      { value: 'low', name: 'low' },
      { value: 'medium', name: 'medium' },
      { value: 'high', name: 'high' },
    ],
    value: 'unknown',
  }));
  assert.equal(dial.shown, 'medium');
});

test('speed tiers read service-tier selects before boolean fast switches', () => {
  const select = option({
    id: 'service-tier', category: 'model_config', type: 'select', value: 'fast',
    choices: [
      { value: 'standard', name: 'Standard' },
      { value: 'fast', name: 'Fast' },
      { value: 'ultrafast', name: 'Ultra Fast' },
    ],
  });
  assert.deepEqual(activeSpeed([select]), { ultrafast: false, label: 'Fast', isSelect: true });
  assert.deepEqual(activeSpeed([{ ...select, value: 'ultrafast' }]), { ultrafast: true, label: 'Ultra Fast', isSelect: true });
  assert.equal(activeSpeed([{ ...select, value: 'standard' }]), null);
  const fast = option({ id: 'fast-mode', category: 'other', type: 'boolean', value: true, name: 'Fast mode' });
  assert.deepEqual(activeSpeed([fast]), { ultrafast: false, label: 'Fast mode', isSelect: false });
  assert.equal(activeSpeed([{ ...fast, value: false }]), null);
  assert.equal(isBooleanOption(fast), true);
  assert.equal(isBooleanOption(select), false);
});

test('switches and model-config selects split the options', () => {
  const fast = option({ id: 'fast', type: 'boolean', value: false, category: 'other', name: 'Fast mode' });
  const ultra = option({ id: '__ultracode', type: 'boolean', value: true, category: 'other', name: 'Ultracode' });
  const tier = option({ id: 'service-tier', category: 'model_config', type: 'select', value: 'standard',
    choices: [{ value: 'standard', name: 'Standard' }] });
  assert.deepEqual(switchesOf([fast, ultra, tier]).map((item) => item.id), ['fast', '__ultracode']);
  assert.deepEqual(modelConfigSelects([fast, ultra, tier]).map((item) => item.id), ['service-tier']);
  assert.equal(ultracodeOn([fast, ultra]), true);
  assert.equal(ultracodeOn([fast]), false);
});

test('start values carry every shown option and picked others', () => {
  const options = [
    option({ id: 'mode', category: 'mode', value: 'auto', choices: [{ value: 'auto', name: 'Auto' }] }),
    option({ id: 'model', category: 'model', value: 'sonnet', choices: [{ value: 'sonnet', name: 'Sonnet' }] }),
    option({ id: 'effort', category: 'thought_level', value: 'medium', choices: [{ value: 'medium', name: 'medium' }] }),
    option({ id: 'fast', category: 'other', type: 'boolean', value: false }),
  ];
  const values = startValues(options, new Map([['mode', 'auto'], ['fast', true]]));
  assert.deepEqual(values, { mode: 'auto', model: 'sonnet', effort: 'medium', fast: true });
  assert.equal(startValues(options, new Map()).fast, undefined);
});

test('model ratings follow the family table with older and long-context steps', () => {
  assert.deepEqual(modelRating({ value: 'sonnet-4', name: 'Sonnet 4' }), { speed: 4, quality: 4, cost: 3 });
  assert.deepEqual(modelRating({ value: 'astra', name: '6.2 Astra' }), { speed: 1, quality: 5, cost: 5 });
  assert.deepEqual(modelRating({ value: 'opus', name: 'Opus 5.5', group: 'Older' }), { speed: 2, quality: 4, cost: 4 });
  assert.deepEqual(modelRating({ value: 'opus', name: 'Opus 5.5 (1M context)' }), { speed: 2, quality: 5, cost: 5 });
  assert.equal(modelRating({ value: 'custom', name: 'My own model' }), null);
  // The agent's Default takes the bars of the model its description names.
  assert.deepEqual(modelRating({ value: 'default', name: 'Default', description: 'Sonnet 4' }), { speed: 4, quality: 4, cost: 3 });
});

test('vendor marks follow the model family before the agent', () => {
  assert.equal(modelVendorMark({ value: 'astra', name: '6.2 Astra' }, 'codex'), 'codex');
  assert.equal(modelVendorMark({ value: 'sonnet', name: 'Sonnet 4' }, 'codex'), 'claude-code');
  assert.equal(modelVendorMark({ value: 'sonnet', name: 'Sonnet 4' }, 'claude-code'), 'claude-code');
  assert.equal(modelVendorMark({ value: 'custom', name: 'Other' }, 'pi'), 'pi');
});

test('model names split their qualifiers into the line under them', () => {
  assert.deepEqual(splitModelName({ value: 'x', name: 'Opus 5.5 (1M context)' }), { name: 'Opus 5.5', line: '1M context' });
  assert.deepEqual(splitModelName({ value: 'x', name: 'Default (recommended)' }), { name: 'Default', line: 'Recommended' });
  assert.deepEqual(splitModelName({ value: 'x', name: 'Plain', description: 'A line' }), { name: 'Plain', line: 'A line' });
});

test('models group under their headings in the order the agent lists them', () => {
  const groups = groupModels([
    { value: 'a', name: 'A', group: 'New' },
    { value: 'b', name: 'B', group: 'Older' },
    { value: 'c', name: 'C', group: 'New' },
    { value: 'd', name: 'D' },
  ]);
  assert.deepEqual(groups.map((group) => [group.name, group.items.length]), [['New', 2], ['Older', 1], ['', 1]]);
});

test('AgentOptions.noLevels hides thought_level on unsupported models and restores it when switching back', () => {
  const modelOpt = option({
    id: 'model', category: 'model', value: 'opus',
    choices: [
      { value: 'opus', name: 'Opus' },
      { value: 'haiku', name: 'Haiku' },
      { value: 'sonnet', name: 'Sonnet' },
    ],
  });
  const defaultLevel = option({
    id: 'effort', category: 'thought_level', value: 'high',
    choices: [{ value: 'low', name: 'Low' }, { value: 'high', name: 'High' }],
  });
  const sonnetLevel = option({
    id: 'effort', category: 'thought_level', value: 'medium',
    choices: [{ value: 'low', name: 'Low' }, { value: 'medium', name: 'Medium' }],
  });

  // Switching to a model in noLevels hides thought_level instead of keeping default model's effort.
  const hidden = showingConfigOptions(
    [modelOpt, defaultLevel],
    new Map([['model', 'haiku']]),
    { sonnet: sonnetLevel },
    ['haiku'],
  );
  assert.deepEqual(hidden.map((o) => o.id), ['model']);
  assert.equal(effortOptionForModel([modelOpt, defaultLevel], { sonnet: sonnetLevel }, ['haiku'], 'haiku'), undefined);

  // Switching from a default model without thought_level to a supported model inserts its level right after model.
  const noDefaultConfig = [{ ...modelOpt, value: 'haiku' }];
  const restored = showingConfigOptions(
    noDefaultConfig,
    new Map([['model', 'sonnet'], ['effort', 'low']]),
    { sonnet: sonnetLevel },
    ['haiku'],
  );
  assert.deepEqual(restored.map((o) => [o.id, o.value]), [['model', 'sonnet'], ['effort', 'low']]);

  // startConfigOptions applies remembered values, startMode, explicit picks, and noLevels exclusions.
  const modeOpt = option({
    id: 'mode', category: 'mode', value: 'default',
    choices: [{ value: 'default', name: 'Default' }, { value: 'auto', name: 'Auto' }],
  });
  const started = startConfigOptions(
    [modeOpt, modelOpt, defaultLevel],
    new Map([['model', 'haiku']]),
    { sonnet: sonnetLevel },
    ['haiku'],
    { effort: 'low', model: 'opus' },
    'auto',
  );
  assert.deepEqual(started.map((o) => [o.id, o.value]), [['mode', 'auto'], ['model', 'haiku']]);
});
