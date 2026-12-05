// Wire encoders and decoders for Kettu host memory RPCs (`memory.*`),
// ported 1:1 from Kettu for iOS (MemoryTypes.swift, HostClient+Memory.swift).

import type {
  MemoryDraft,
  MemoryEntry,
  MemoryImportEntry,
  MemoryImportResult,
  MemoryImportScan,
  MemoryImportSource,
  MemoryOverview,
  MemoryProject,
  MemoryScope,
  MemorySource,
} from '../../../../../kettu_kit/src/main/ets/index';

type WireObj = Record<string, unknown>;

function asObj(value: unknown): WireObj | undefined {
  return value !== null && typeof value === 'object' && !Array.isArray(value) ? value as WireObj : undefined;
}

function asArr(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function str(value: unknown, fallback: string = ''): string {
  return typeof value === 'string' ? value : fallback;
}

function optStr(value: unknown): string | undefined {
  return typeof value === 'string' ? value : undefined;
}

function num(value: unknown, fallback: number = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function bool(value: unknown, fallback: boolean = false): boolean {
  return typeof value === 'boolean' ? value : fallback;
}

function lastPathComponent(path: string): string {
  const trimmed = path.replace(/[\\/]+$/, '');
  if (trimmed.length === 0) return path;
  const parts = trimmed.split(/[\\/]/);
  const last = parts[parts.length - 1] ?? '';
  return last.length > 0 ? last : path;
}

export function encodeMemoryScope(scope: MemoryScope): WireObj {
  if (scope.layer === 'project') {
    return { layer: 'project', project: scope.project };
  }
  if (scope.layer === 'bot') {
    return { layer: 'bot', botId: scope.botId };
  }
  return { layer: 'global' };
}

export function encodeMemoryDraft(draft: MemoryDraft): WireObj {
  return {
    title: draft.title,
    description: draft.description,
    body: draft.body,
  };
}

export function encodeMemoryImportSources(sources: MemoryImportSource[]): WireObj[] {
  const out: WireObj[] = [];
  for (let i = 0; i < sources.length; i++) {
    out.push({
      agentId: sources[i].agentId,
      project: sources[i].project,
    });
  }
  return out;
}

function parseMemorySource(value: unknown): MemorySource {
  const raw = asObj(value);
  if (raw === undefined) return {};
  return {
    agentId: optStr(raw.agentId),
    sessionId: optStr(raw.sessionId),
  };
}

export function parseMemoryEntry(value: unknown): MemoryEntry | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const id = str(raw.id);
  const title = str(raw.title);
  if (id.length === 0 || title.length === 0) return undefined;
  const updatedAt = num(raw.updatedAt, 0);
  const createdAt = typeof raw.createdAt === 'number' && Number.isFinite(raw.createdAt)
    ? raw.createdAt : updatedAt;
  return {
    id,
    title,
    description: str(raw.description),
    body: str(raw.body),
    createdAt,
    updatedAt,
    source: parseMemorySource(raw.source),
  };
}

export function parseMemoryEntries(value: unknown): MemoryEntry[] {
  const out: MemoryEntry[] = [];
  for (const item of asArr(value)) {
    const parsed = parseMemoryEntry(item);
    if (parsed !== undefined) out.push(parsed);
  }
  return out;
}

function parseMemoryProject(value: unknown): MemoryProject | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const path = str(raw.path);
  if (path.length === 0) return undefined;
  const name = str(raw.name) || lastPathComponent(path);
  return {
    path,
    name,
    count: Math.max(0, Math.round(num(raw.count, 0))),
  };
}

export function parseMemoryOverview(value: unknown): MemoryOverview {
  const raw = asObj(value);
  if (raw === undefined) {
    return { enabled: false, global: [], projects: [], importable: 0 };
  }
  const projects: MemoryProject[] = [];
  for (const item of asArr(raw.projects)) {
    const parsed = parseMemoryProject(item);
    if (parsed !== undefined) projects.push(parsed);
  }
  return {
    enabled: bool(raw.enabled, false),
    global: parseMemoryEntries(raw.global),
    projects,
    importable: Math.max(0, Math.round(num(raw.importable, 0))),
  };
}

function parseMemoryImportEntry(value: unknown): MemoryImportEntry | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const key = str(raw.key);
  const title = str(raw.title);
  if (key.length === 0 || title.length === 0) return undefined;
  return {
    key,
    title,
    description: str(raw.description),
    aboutUser: bool(raw.aboutUser, false),
  };
}

function parseMemoryImportSource(value: unknown): MemoryImportSource | undefined {
  const raw = asObj(value);
  if (raw === undefined) return undefined;
  const agentId = str(raw.agentId);
  const project = str(raw.project);
  if (agentId.length === 0 || project.length === 0) return undefined;
  const entries: MemoryImportEntry[] = [];
  for (const item of asArr(raw.entries)) {
    const parsed = parseMemoryImportEntry(item);
    if (parsed !== undefined) entries.push(parsed);
  }
  return {
    id: `${agentId}\n${project}`,
    agentId,
    agentName: str(raw.agentName) || agentId,
    project,
    projectName: str(raw.projectName) || lastPathComponent(project),
    entries,
  };
}

export function parseMemoryImportScan(value: unknown): MemoryImportScan {
  const raw = asObj(value);
  if (raw === undefined) return { sources: [] };
  const sources: MemoryImportSource[] = [];
  for (const item of asArr(raw.sources)) {
    const parsed = parseMemoryImportSource(item);
    if (parsed !== undefined) sources.push(parsed);
  }
  return { sources };
}

export function parseMemoryImportResult(value: unknown): MemoryImportResult {
  const raw = asObj(value);
  if (raw === undefined) return { imported: 0, skipped: 0, global: 0 };
  return {
    imported: Math.max(0, Math.round(num(raw.imported, 0))),
    skipped: Math.max(0, Math.round(num(raw.skipped, 0))),
    global: Math.max(0, Math.round(num(raw.global, 0))),
  };
}
