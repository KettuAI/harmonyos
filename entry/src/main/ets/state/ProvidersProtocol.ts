// Wire protocol parsers, encoders & RPC wrappers for Model Providers
// (`providers.*` & `agentProviders.listAll`), aligned 1:1 with desktop host-admin & iOS PR #222.
// One-way principle: providers manage endpoints/keys/models only; agents choose providers.

import type {
  AgentProviderBinding,
  DiscoveredConfigProvider,
  HostModelProvider,
  ProviderBalance,
  ProviderCapabilities,
  ProviderCategory,
  ProviderEndpoints,
  ProviderModel,
  ProviderPreset,
  ProviderPricing,
  ProviderSyncModelsResult,
  ProviderTestResult,
} from '../../../../../kettu_kit/src/main/ets/index';

export type ProvidersRpcCaller = (method: string, params: Object | null) => Promise<Object | null>;

type WireObject = Record<string, unknown>;

function obj(v: unknown): WireObject | undefined {
  return typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as WireObject) : undefined;
}

function str(v: unknown, fallback: string = ''): string {
  return typeof v === 'string' ? v : fallback;
}

function optStr(v: unknown): string | undefined {
  return typeof v === 'string' && v.trim().length > 0 ? v.trim() : undefined;
}

function num(v: unknown, fallback: number = 0): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : fallback;
}

function optNum(v: unknown): number | undefined {
  return typeof v === 'number' && Number.isFinite(v) ? v : undefined;
}

function bool(v: unknown, fallback: boolean = false): boolean {
  return typeof v === 'boolean' ? v : fallback;
}

function optBool(v: unknown): boolean | undefined {
  return typeof v === 'boolean' ? v : undefined;
}

function strArray(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  const out: string[] = [];
  for (let i = 0; i < v.length; i++) {
    if (typeof v[i] === 'string' && (v[i] as string).length > 0) {
      out.push(v[i] as string);
    }
  }
  return out;
}

function parseCategory(raw: unknown): ProviderCategory {
  const s = str(raw).toLowerCase();
  if (s === 'aggregator' || s === 'gateway' || s === 'proxy') return 'aggregator';
  if (s === 'local' || s === 'self-hosted' || s === 'ollama') return 'local';
  if (s === 'custom') return 'custom';
  return 'builtin';
}

export function parseProviderEndpoints(raw: unknown, fallbackBaseUrl?: string): ProviderEndpoints {
  const o = obj(raw);
  const out: ProviderEndpoints = {};
  if (o !== undefined) {
    out.anthropic = optStr(o.anthropic) ?? optStr(o.anthropicUrl);
    out.openaiChat = optStr(o.openaiChat) ?? optStr(o.openai_chat) ?? optStr(o.chat) ?? optStr(o.openai);
    out.openaiResponses = optStr(o.openaiResponses) ?? optStr(o.openai_responses) ?? optStr(o.responses);
  }
  if (out.anthropic === undefined && out.openaiChat === undefined && out.openaiResponses === undefined) {
    const fb = optStr(fallbackBaseUrl);
    if (fb !== undefined) out.openaiChat = fb;
  }
  return out;
}

function parsePricing(raw: unknown): ProviderPricing | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const input = optNum(o.input) ?? optNum(o.inputPerMillion) ?? optNum(o.prompt);
  const output = optNum(o.output) ?? optNum(o.outputPerMillion) ?? optNum(o.completion);
  const cacheRead = optNum(o.cacheRead);
  const cacheWrite = optNum(o.cacheWrite);
  if (input === undefined && output === undefined && cacheRead === undefined && cacheWrite === undefined) {
    return undefined;
  }
  return {
    input,
    output,
    cacheRead,
    cacheWrite,
    currency: optStr(o.currency),
  };
}

function parseCapabilities(raw: unknown): ProviderCapabilities | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const vision = optBool(o.vision);
  const reasoning = optBool(o.reasoning) ?? optBool(o.thinking);
  const tools = optBool(o.tools);
  const caching = optBool(o.caching) ?? optBool(o.promptCache);
  if (vision === undefined && reasoning === undefined && tools === undefined && caching === undefined) {
    return undefined;
  }
  return { vision, reasoning, tools, caching };
}

export function parseProviderModel(raw: unknown): ProviderModel | undefined {
  if (typeof raw === 'string' && raw.trim().length > 0) {
    return { id: raw.trim(), enabled: true };
  }
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id) || str(o.modelId) || str(o.name);
  if (id.length === 0) return undefined;
  return {
    id,
    name: optStr(o.name) ?? optStr(o.label),
    enabled: bool(o.enabled, true),
    contextWindow: optNum(o.contextWindow) ?? optNum(o.contextLength) ?? optNum(o.context),
    maxOutput: optNum(o.maxOutput) ?? optNum(o.maxOutputTokens),
    pricing: parsePricing(o.pricing),
    capabilities: parseCapabilities(o.capabilities),
    custom: optBool(o.custom),
  };
}

function parseProviderModels(raw: unknown): ProviderModel[] {
  if (!Array.isArray(raw)) return [];
  const out: ProviderModel[] = [];
  for (let i = 0; i < raw.length; i++) {
    const m = parseProviderModel(raw[i]);
    if (m !== undefined) out.push(m);
  }
  return out;
}

export function parseProviderBalance(raw: unknown): ProviderBalance | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const amount = optNum(o.amount) ?? optNum(o.balance);
  const total = optNum(o.total) ?? optNum(o.granted);
  const used = optNum(o.used);
  const remaining = optNum(o.remaining) ?? amount;
  const error = optStr(o.error);
  if (amount === undefined && remaining === undefined && total === undefined && error === undefined) {
    return undefined;
  }
  return {
    amount,
    currency: optStr(o.currency),
    total,
    used,
    remaining,
    updatedAt: optNum(o.updatedAt) ?? optNum(o.checkedAt),
    error,
  };
}

export function parseHostModelProvider(raw: unknown): HostModelProvider | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id);
  if (id.length === 0) return undefined;
  const baseUrl = optStr(o.baseUrl) ?? optStr(o.url);
  return {
    id,
    name: str(o.name) || id,
    presetId: optStr(o.presetId) ?? optStr(o.preset),
    category: parseCategory(o.category ?? o.kind),
    enabled: bool(o.enabled, true),
    hasKey: bool(o.hasKey, bool(o.apiKeySet, false)),
    keyHint: optStr(o.keyHint) ?? optStr(o.apiKeyHint) ?? optStr(o.maskedKey),
    endpoints: parseProviderEndpoints(o.endpoints, baseUrl),
    models: parseProviderModels(o.models),
    followPresetUpdates: optBool(o.followPresetUpdates),
    balance: parseProviderBalance(o.balance),
    createdAt: optNum(o.createdAt),
    updatedAt: optNum(o.updatedAt),
    note: optStr(o.note),
  };
}

export function parseHostModelProviders(raw: unknown): HostModelProvider[] {
  const arr = Array.isArray(raw) ? raw : obj(raw)?.providers;
  if (!Array.isArray(arr)) return [];
  const out: HostModelProvider[] = [];
  for (let i = 0; i < arr.length; i++) {
    const p = parseHostModelProvider(arr[i]);
    if (p !== undefined) out.push(p);
  }
  return out;
}

export function parseProviderPreset(raw: unknown): ProviderPreset | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id);
  if (id.length === 0) return undefined;
  return {
    id,
    name: str(o.name) || id,
    category: parseCategory(o.category),
    website: optStr(o.website),
    apiKeyUrl: optStr(o.apiKeyUrl),
    description: optStr(o.description),
    endpoints: parseProviderEndpoints(o.endpoints, optStr(o.baseUrl)),
    defaultModels: parseProviderModels(o.defaultModels ?? o.models),
    supportsBalance: optBool(o.supportsBalance),
    supportsModelSync: optBool(o.supportsModelSync),
    envVars: strArray(o.envVars),
  };
}

export function parseProviderPresets(raw: unknown): ProviderPreset[] {
  const arr = Array.isArray(raw) ? raw : obj(raw)?.presets;
  if (!Array.isArray(arr)) return [];
  const out: ProviderPreset[] = [];
  for (let i = 0; i < arr.length; i++) {
    const p = parseProviderPreset(arr[i]);
    if (p !== undefined) out.push(p);
  }
  return out;
}

export function parseProviderTestResult(raw: unknown): ProviderTestResult {
  const o = obj(raw) ?? {};
  return {
    ok: bool(o.ok, false),
    latencyMs: optNum(o.latencyMs) ?? optNum(o.durationMs),
    error: optStr(o.error) ?? optStr(o.message),
    model: optStr(o.model),
    endpoint: optStr(o.endpoint),
    statusCode: optNum(o.statusCode) ?? optNum(o.status),
  };
}

export function parseProviderSyncModelsResult(raw: unknown): ProviderSyncModelsResult {
  const o = obj(raw) ?? {};
  return {
    added: parseProviderModels(o.added),
    removed: strArray(o.removed),
    updated: parseProviderModels(o.updated),
    unchangedCount: Math.max(0, Math.round(num(o.unchangedCount, num(o.unchanged, 0)))),
    error: optStr(o.error),
  };
}

export function parseDiscoveredConfigProviders(raw: unknown): DiscoveredConfigProvider[] {
  const arr = Array.isArray(raw) ? raw : obj(raw)?.providers ?? obj(raw)?.discovered;
  if (!Array.isArray(arr)) return [];
  const out: DiscoveredConfigProvider[] = [];
  for (let i = 0; i < arr.length; i++) {
    const o = obj(arr[i]);
    if (o === undefined) continue;
    const id = str(o.id) || `discovered-${i}`;
    out.push({
      id,
      name: str(o.name) || id,
      source: str(o.source) || str(o.file) || 'config',
      endpoint: optStr(o.endpoint) ?? optStr(o.baseUrl),
      hasKey: bool(o.hasKey, bool(o.apiKeySet, false)),
      keyHint: optStr(o.keyHint),
      presetId: optStr(o.presetId),
      models: strArray(o.models),
      alreadyImported: optBool(o.alreadyImported),
    });
  }
  return out;
}

export function parseAgentProviderBindings(raw: unknown): AgentProviderBinding[] {
  const out: AgentProviderBinding[] = [];
  if (Array.isArray(raw)) {
    for (let i = 0; i < raw.length; i++) {
      const o = obj(raw[i]);
      if (o === undefined) continue;
      const agentId = str(o.agentId) || str(o.id);
      if (agentId.length === 0) continue;
      const ids = strArray(o.providerIds);
      const defId = optStr(o.defaultProviderId) ?? optStr(o.providerId);
      if (defId !== undefined && !ids.includes(defId)) ids.push(defId);
      out.push({
        agentId,
        agentName: str(o.agentName) || str(o.name) || agentId,
        providerIds: ids,
        defaultProviderId: defId,
      });
    }
    return out;
  }
  const map = obj(raw);
  if (map === undefined) return out;
  const inner = obj(map.agents) ?? obj(map.bindings) ?? map;
  const keys = Object.keys(inner);
  for (let i = 0; i < keys.length; i++) {
    const agentId = keys[i];
    const entry = obj(inner[agentId]);
    if (entry === undefined) continue;
    const ids = strArray(entry.providerIds ?? entry.providers);
    const defId = optStr(entry.defaultProviderId) ?? optStr(entry.providerId);
    if (defId !== undefined && !ids.includes(defId)) ids.push(defId);
    out.push({
      agentId,
      agentName: str(entry.agentName) || str(entry.name) || agentId,
      providerIds: ids,
      defaultProviderId: defId,
    });
  }
  return out;
}

export interface CreateModelProviderInput {
  name: string;
  presetId?: string;
  category?: ProviderCategory;
  apiKey?: string;
  endpoints: ProviderEndpoints;
  models: ProviderModel[];
  followPresetUpdates?: boolean;
}

export interface UpdateModelProviderPatch {
  name?: string;
  enabled?: boolean;
  endpoints?: ProviderEndpoints;
  models?: ProviderModel[];
  followPresetUpdates?: boolean;
  note?: string;
}

function encodeEndpoints(ep: ProviderEndpoints): WireObject {
  const out: WireObject = {};
  if (ep.anthropic !== undefined) out.anthropic = ep.anthropic;
  if (ep.openaiChat !== undefined) out.openaiChat = ep.openaiChat;
  if (ep.openaiResponses !== undefined) out.openaiResponses = ep.openaiResponses;
  return out;
}

function encodeModels(models: ProviderModel[]): WireObject[] {
  const out: WireObject[] = [];
  for (let i = 0; i < models.length; i++) {
    const m = models[i];
    const item: WireObject = { id: m.id, enabled: m.enabled };
    if (m.name !== undefined) item.name = m.name;
    if (m.contextWindow !== undefined) item.contextWindow = m.contextWindow;
    if (m.maxOutput !== undefined) item.maxOutput = m.maxOutput;
    if (m.custom !== undefined) item.custom = m.custom;
    out.push(item);
  }
  return out;
}

export function encodeCreateProviderInput(input: CreateModelProviderInput): WireObject {
  const out: WireObject = {
    name: input.name,
    endpoints: encodeEndpoints(input.endpoints),
    models: encodeModels(input.models),
  };
  if (input.presetId !== undefined) out.presetId = input.presetId;
  if (input.category !== undefined) out.category = input.category;
  if (input.apiKey !== undefined && input.apiKey.length > 0) out.apiKey = input.apiKey;
  if (input.followPresetUpdates !== undefined) out.followPresetUpdates = input.followPresetUpdates;
  return out;
}

export function encodeUpdateProviderPatch(patch: UpdateModelProviderPatch): WireObject {
  const out: WireObject = {};
  if (patch.name !== undefined) out.name = patch.name;
  if (patch.enabled !== undefined) out.enabled = patch.enabled;
  if (patch.endpoints !== undefined) out.endpoints = encodeEndpoints(patch.endpoints);
  if (patch.models !== undefined) out.models = encodeModels(patch.models);
  if (patch.followPresetUpdates !== undefined) out.followPresetUpdates = patch.followPresetUpdates;
  if (patch.note !== undefined) out.note = patch.note;
  return out;
}

export async function listModelProviders(rpc: ProvidersRpcCaller): Promise<HostModelProvider[]> {
  return parseHostModelProviders(await rpc('providers.list', null));
}

export async function getModelProvider(
  rpc: ProvidersRpcCaller,
  id: string,
): Promise<HostModelProvider | undefined> {
  const params: WireObject = { id };
  const res = await rpc('providers.get', params as Object);
  return parseHostModelProvider(obj(res)?.provider ?? res);
}

export async function listProviderPresets(rpc: ProvidersRpcCaller): Promise<ProviderPreset[]> {
  return parseProviderPresets(await rpc('providers.presets', null));
}

export async function createModelProvider(
  rpc: ProvidersRpcCaller,
  input: CreateModelProviderInput,
): Promise<HostModelProvider | undefined> {
  const payload = encodeCreateProviderInput(input);
  const res = await rpc('providers.create', payload as Object);
  return parseHostModelProvider(obj(res)?.provider ?? res);
}

export async function updateModelProvider(
  rpc: ProvidersRpcCaller,
  id: string,
  patch: UpdateModelProviderPatch,
): Promise<HostModelProvider | undefined> {
  const params: WireObject = { id, patch: encodeUpdateProviderPatch(patch) };
  const res = await rpc('providers.update', params as Object);
  return parseHostModelProvider(obj(res)?.provider ?? res);
}

export async function setModelProviderKey(
  rpc: ProvidersRpcCaller,
  id: string,
  apiKey: string,
): Promise<void> {
  const params: WireObject = { id, apiKey };
  await rpc('providers.setKey', params as Object);
}

export async function clearModelProviderKey(rpc: ProvidersRpcCaller, id: string): Promise<void> {
  const params: WireObject = { id };
  await rpc('providers.clearKey', params as Object);
}

export async function removeModelProvider(rpc: ProvidersRpcCaller, id: string): Promise<void> {
  const params: WireObject = { id };
  await rpc('providers.remove', params as Object);
}

export async function testModelProvider(
  rpc: ProvidersRpcCaller,
  id: string,
  modelId?: string,
): Promise<ProviderTestResult> {
  const params: WireObject = { id };
  if (modelId !== undefined && modelId.length > 0) params.modelId = modelId;
  return parseProviderTestResult(await rpc('providers.test', params as Object));
}

export async function refreshModelProviderBalance(
  rpc: ProvidersRpcCaller,
  id: string,
): Promise<ProviderBalance | undefined> {
  const params: WireObject = { id };
  const res = await rpc('providers.refreshBalance', params as Object);
  return parseProviderBalance(obj(res)?.balance ?? res);
}

export async function syncModelProviderModels(
  rpc: ProvidersRpcCaller,
  id: string,
): Promise<ProviderSyncModelsResult> {
  const params: WireObject = { id };
  return parseProviderSyncModelsResult(await rpc('providers.syncModels', params as Object));
}

export async function applyModelProviderSync(
  rpc: ProvidersRpcCaller,
  id: string,
  addIds: string[],
  removeIds: string[],
): Promise<HostModelProvider | undefined> {
  const params: WireObject = { id, addIds, removeIds };
  const res = await rpc('providers.applyModelSync', params as Object);
  return parseHostModelProvider(obj(res)?.provider ?? res);
}

export async function discoverConfigProviders(rpc: ProvidersRpcCaller): Promise<DiscoveredConfigProvider[]> {
  return parseDiscoveredConfigProviders(await rpc('providers.discover', null));
}

export async function importDiscoveredProviders(
  rpc: ProvidersRpcCaller,
  ids: string[],
): Promise<HostModelProvider[]> {
  const params: WireObject = { ids };
  return parseHostModelProviders(await rpc('providers.import', params as Object));
}

export async function listAgentProviderBindings(rpc: ProvidersRpcCaller): Promise<AgentProviderBinding[]> {
  return parseAgentProviderBindings(await rpc('agentProviders.listAll', null));
}
