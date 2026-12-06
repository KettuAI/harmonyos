// Domain models for Kettu host memory (global, project, and Bot layers),
// ported 1:1 from Kettu for iOS (MemoryTypes.swift).
// Pure ArkTS-strict TypeScript (no any/unknown, no object spread, no Node/DOM globals).

export type MemoryScopeLayer = 'global' | 'project' | 'bot';

export interface MemoryScopeGlobal {
  layer: 'global';
}

export interface MemoryScopeProject {
  layer: 'project';
  project: string;
}

export interface MemoryScopeBot {
  layer: 'bot';
  botId: string;
}

export type MemoryScope = MemoryScopeGlobal | MemoryScopeProject | MemoryScopeBot;

export function globalMemoryScope(): MemoryScopeGlobal {
  return { layer: 'global' };
}

export function projectMemoryScope(path: string): MemoryScopeProject {
  return { layer: 'project', project: path };
}

export function botMemoryScope(botId: string): MemoryScopeBot {
  return { layer: 'bot', botId };
}

export function memoryScopeProject(scope: MemoryScope): string | undefined {
  return scope.layer === 'project' ? scope.project : undefined;
}

export function memoryScopeBotId(scope: MemoryScope): string | undefined {
  return scope.layer === 'bot' ? scope.botId : undefined;
}

export interface MemorySource {
  agentId?: string;
  sessionId?: string;
}

export interface MemoryEntry {
  id: string;
  title: string;
  description: string;
  body: string;
  createdAt: number;
  updatedAt: number;
  source: MemorySource;
}

/** True when an entry was edited more than 60 seconds after its initial write. */
export function memoryEntryChangedSinceWritten(entry: MemoryEntry): boolean {
  return entry.updatedAt - entry.createdAt > 60_000;
}

export const MEMORY_DRAFT_TITLE_CHARS: number = 80;
export const MEMORY_DRAFT_DESCRIPTION_CHARS: number = 200;
export const MEMORY_DRAFT_BODY_CHARS: number = 8_000;

export interface MemoryProject {
  path: string;
  name: string;
  count: number;
}

export interface MemoryOverview {
  enabled: boolean;
  global: MemoryEntry[];
  projects: MemoryProject[];
  importable: number;
}

export interface MemoryImportEntry {
  key: string;
  title: string;
  description: string;
  aboutUser: boolean;
}

export interface MemoryImportSource {
  id: string;
  agentId: string;
  agentName: string;
  project: string;
  projectName: string;
  entries: MemoryImportEntry[];
}

export interface MemoryImportScan {
  sources: MemoryImportSource[];
}

export function memoryImportScanCount(scan: MemoryImportScan): number {
  let total = 0;
  for (let i = 0; i < scan.sources.length; i++) {
    total += scan.sources[i].entries.length;
  }
  return total;
}

export interface MemoryImportResult {
  imported: number;
  skipped: number;
  global: number;
}

export type MemoryRefusal =
  | 'memory_secret'
  | 'memory_full'
  | 'memory_changed'
  | 'memory_gone'
  | 'memory_off'
  | 'memory_not_found'
  | 'memory_conflict'
  | 'memory_invalid';

export function parseMemoryRefusal(reason: string | undefined): MemoryRefusal | undefined {
  if (reason === undefined) return undefined;
  switch (reason) {
    case 'memory_secret':
    case 'memory_full':
    case 'memory_changed':
    case 'memory_gone':
    case 'memory_off':
    case 'memory_not_found':
    case 'memory_conflict':
    case 'memory_invalid':
      return reason;
    default:
      return undefined;
  }
}
