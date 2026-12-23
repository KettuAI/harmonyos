// Changes to one model provider on the computer. The computer replaces a provider's models and its
// addresses as a whole, so every change is made on what it has at that moment, never on what the
// page read before, and one change waits for the one ahead of it.

import type {
  HostModelProvider,
  ProviderEndpoints,
  ProviderModel,
  ProviderSyncModelsResult,
} from '../../../../../kettu_kit/src/main/ets/index';
import {
  applyModelProviderSync,
  changedProviderModels,
  clearModelProviderKey,
  parseHostModelProvider,
  removeModelProvider,
  setModelProviderKey,
  updateModelProvider,
} from './ProvidersProtocol';
import type { ProviderModelChange, ProvidersRpcCaller, UpdateModelProviderPatch } from './ProvidersProtocol';

/**
 * Why a change was not made: the computer's provider could not be read, the provider or the model
 * is no longer there, the model to add already is, or the computer did not take the change.
 */
export type ProviderSaveProblem = 'unread' | 'provider-gone' | 'model-gone' | 'model-exists' | 'failed';

export interface ProviderSaveOutcome {
  /** What the computer has now, when it said so. */
  provider?: HostModelProvider;
  problem?: ProviderSaveProblem;
  error?: string;
}

/** What one change writes, given what the computer has; no patch when there is nothing to write. */
export interface ProviderEditPlan {
  patch?: UpdateModelProviderPatch;
  problem?: ProviderSaveProblem;
}

export type ProviderEdit = (latest: HostModelProvider) => ProviderEditPlan;

/** Changes settings the computer keeps one by one. */
export function settingEdit(patch: UpdateModelProviderPatch): ProviderEdit {
  return (): ProviderEditPlan => ({ patch });
}

/** Changes one model and leaves the others as the computer has them. */
export function modelEdit(modelId: string, change: ProviderModelChange): ProviderEdit {
  return (latest: HostModelProvider): ProviderEditPlan => {
    if (!latest.models.some((m: ProviderModel): boolean => m.id === modelId)) return { problem: 'model-gone' };
    return { patch: { models: changedProviderModels(latest.models, modelId, change) } };
  };
}

export function addModelEdit(model: ProviderModel): ProviderEdit {
  return (latest: HostModelProvider): ProviderEditPlan => {
    if (latest.models.some((m: ProviderModel): boolean => m.id === model.id)) return { problem: 'model-exists' };
    return { patch: { models: latest.models.concat([model]), addedModelIds: [model.id] } };
  };
}

/** The addresses the page has fields for, as typed. */
export interface ProviderAddressFields {
  anthropic: string;
  openaiChat: string;
  openaiResponses: string;
}

export function addressFields(endpoints: ProviderEndpoints): ProviderAddressFields {
  return {
    anthropic: endpoints.anthropic ?? '',
    openaiChat: endpoints.openaiChat ?? '',
    openaiResponses: endpoints.openaiResponses ?? '',
  };
}

/** The fields to show once the computer's addresses are `next`: what the user typed stays. */
export function rebasedAddresses(
  typed: ProviderAddressFields,
  shown: ProviderAddressFields,
  next: ProviderAddressFields,
): ProviderAddressFields {
  return {
    anthropic: typed.anthropic === shown.anthropic ? next.anthropic : typed.anthropic,
    openaiChat: typed.openaiChat === shown.openaiChat ? next.openaiChat : typed.openaiChat,
    openaiResponses: typed.openaiResponses === shown.openaiResponses ? next.openaiResponses : typed.openaiResponses,
  };
}

/** Changes the addresses that were typed over; one left empty is removed. */
export function addressEdit(typed: ProviderAddressFields, shown: ProviderAddressFields): ProviderEdit {
  return (latest: HostModelProvider): ProviderEditPlan => {
    const endpoints: ProviderEndpoints = { ...latest.endpoints };
    let changed = false;
    const pick = (text: string, before: string, current: string | undefined): string | undefined => {
      const value = text.trim();
      if (value === before.trim()) return current;
      changed = true;
      return value.length > 0 ? value : undefined;
    };
    endpoints.anthropic = pick(typed.anthropic, shown.anthropic, endpoints.anthropic);
    endpoints.openaiChat = pick(typed.openaiChat, shown.openaiChat, endpoints.openaiChat);
    endpoints.openaiResponses = pick(typed.openaiResponses, shown.openaiResponses, endpoints.openaiResponses);
    return changed ? { patch: { endpoints } } : {};
  };
}

/** A change that is not saved yet. */
export interface WaitingProviderEdit {
  providerId: string;
  edit: ProviderEdit;
}

/** The computer's providers with the changes that still wait, as the page shows them. */
export function withWaitingEdits(
  providers: HostModelProvider[],
  waiting: WaitingProviderEdit[],
): HostModelProvider[] {
  return providers.map((provider: HostModelProvider): HostModelProvider => {
    let shown = provider;
    for (const item of waiting) {
      if (item.providerId !== provider.id) continue;
      const patch = item.edit(shown).patch;
      if (patch === undefined) continue;
      shown = {
        ...shown,
        enabled: patch.enabled ?? shown.enabled,
        followPresetUpdates: patch.followPresetUpdates ?? shown.followPresetUpdates,
        endpoints: patch.endpoints ?? shown.endpoints,
        models: patch.models ?? shown.models,
      };
    }
    return shown;
  });
}

/** Runs one piece of work at a time, in the order asked; one that fails does not stop the next. */
export class ProviderSaveQueue {
  private last: Promise<void> = Promise.resolve();

  run<T>(work: () => Promise<T>): Promise<T> {
    const result = this.last.then(work);
    this.last = result.then((): void => {}, (): void => {});
    return result;
  }
}

const queues = new Map<string, ProviderSaveQueue>();

/** The computer's queue, shared by every page, as one can be left and opened again during a save. */
export function providerSaveQueue(hostId: string): ProviderSaveQueue {
  let queue = queues.get(hostId);
  if (queue === undefined) {
    queue = new ProviderSaveQueue();
    queues.set(hostId, queue);
  }
  return queue;
}

/**
 * The provider as the computer has it now, or undefined when it has it no longer. Throws when the
 * answer does not tell, or holds a model that cannot be read: saving the rest would remove it.
 */
export async function readProviderNow(
  rpc: ProvidersRpcCaller,
  providerId: string,
): Promise<HostModelProvider | undefined> {
  const raw: unknown = await rpc('providers.list', null);
  if (!Array.isArray(raw)) throw new Error('The computer did not list its providers.');
  for (const item of raw) {
    const entry = item as Record<string, unknown> | null;
    if (entry?.id !== providerId) continue;
    const provider = parseHostModelProvider(entry);
    if (provider === undefined || !Array.isArray(entry.models) || entry.models.length !== provider.models.length) {
      throw new Error('The computer sent a provider this app cannot read.');
    }
    return provider;
  }
  return undefined;
}

/** Reads the provider, has `write` change it, and answers with what the computer has after that. */
async function changeProvider(
  rpc: ProvidersRpcCaller,
  providerId: string,
  write: (latest: HostModelProvider) => Promise<ProviderSaveOutcome>,
): Promise<ProviderSaveOutcome> {
  let latest: HostModelProvider | undefined;
  try {
    latest = await readProviderNow(rpc, providerId);
  } catch (err) {
    return { problem: 'unread', error: (err as Error).message };
  }
  if (latest === undefined) return { problem: 'provider-gone' };
  let outcome: ProviderSaveOutcome;
  try {
    outcome = await write(latest);
  } catch (err) {
    outcome = { problem: 'failed', error: (err as Error).message };
  }
  if (outcome.provider !== undefined) return outcome;
  // It may have been removed meanwhile, or have taken a change whose answer was lost.
  try {
    const now = await readProviderNow(rpc, providerId);
    return now === undefined ? { problem: 'provider-gone' } : { ...outcome, provider: now };
  } catch {
    return outcome;
  }
}

export function saveProviderEdit(
  rpc: ProvidersRpcCaller,
  providerId: string,
  edit: ProviderEdit,
): Promise<ProviderSaveOutcome> {
  return changeProvider(rpc, providerId, async (latest: HostModelProvider): Promise<ProviderSaveOutcome> => {
    const plan = edit(latest);
    if (plan.patch === undefined) return { provider: latest, problem: plan.problem };
    return { provider: await updateModelProvider(rpc, providerId, plan.patch) };
  });
}

/** Saves a new key, or removes the one saved when it is null. */
export function saveProviderKey(
  rpc: ProvidersRpcCaller,
  providerId: string,
  apiKey: string | null,
): Promise<ProviderSaveOutcome> {
  return changeProvider(rpc, providerId, async (): Promise<ProviderSaveOutcome> => ({
    provider: apiKey === null
      ? await clearModelProviderKey(rpc, providerId)
      : await setModelProviderKey(rpc, providerId, apiKey),
  }));
}

/** Adds and removes the models a sync found. The computer does that on the models it has then. */
export function saveProviderSync(
  rpc: ProvidersRpcCaller,
  providerId: string,
  diff: ProviderSyncModelsResult,
): Promise<ProviderSaveOutcome> {
  return changeProvider(rpc, providerId, async (): Promise<ProviderSaveOutcome> => ({
    provider: await applyModelProviderSync(rpc, providerId, diff.added, diff.removed),
  }));
}

/** Removes the provider; `provider-gone` is what is wanted here. */
export function removeProviderNow(rpc: ProvidersRpcCaller, providerId: string): Promise<ProviderSaveOutcome> {
  return changeProvider(rpc, providerId, async (): Promise<ProviderSaveOutcome> => {
    await removeModelProvider(rpc, providerId);
    return {};
  });
}
