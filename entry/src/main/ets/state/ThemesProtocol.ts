// Wire protocol parsers & RPC wrappers for Dynamic Themes (`themes.*`),
// aligned 1:1 with desktop host-admin & iOS PR #222 (`HostClient+Themes.swift`).

import type {
  CatalogTheme,
  HostThemes,
  InstalledTheme,
  KettuThemeDefinition,
  ThemeCatalogState,
  ThemeInstallResponse,
} from '../../../../../kettu_kit/src/main/ets/index';
import { KETTU_THEME_BUILTIN_ID } from '../../../../../kettu_kit/src/main/ets/index';

export type ThemesRpcCaller = (method: string, params: Object | null) => Promise<Object | null>;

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
    if (typeof v[i] === 'string' && (v[i] as string).length > 0) out.push(v[i] as string);
  }
  return out;
}

function strMap(v: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  const raw = obj(v);
  if (raw === undefined) return out;
  const keys = Object.keys(raw);
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    if (typeof raw[k] === 'string' && (raw[k] as string).trim().length > 0) {
      out[k] = (raw[k] as string).trim();
    }
  }
  return out;
}

function extractVariantMap(o: WireObject, mode: 'light' | 'dark'): Record<string, string> {
  const direct = obj(o[mode]);
  if (direct !== undefined) {
    const nestedTokens = obj(direct.tokens) ?? obj(direct.colors) ?? direct;
    return strMap(nestedTokens);
  }
  const tokensObj = obj(o.tokens) ?? obj(o.colors) ?? obj(o.variants);
  if (tokensObj !== undefined) {
    const v = obj(tokensObj[mode]);
    if (v !== undefined) return strMap(v);
  }
  return {};
}

export function parseThemeDefinition(raw: unknown, fallbackId: string = ''): KettuThemeDefinition | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id) || fallbackId;
  if (id.length === 0) return undefined;
  return {
    id,
    name: str(o.name) || id,
    author: optStr(o.author),
    description: optStr(o.description),
    version: optStr(o.version),
    light: extractVariantMap(o, 'light'),
    dark: extractVariantMap(o, 'dark'),
  };
}

export function parseInstalledTheme(raw: unknown): InstalledTheme | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const inner = obj(o.theme) ?? obj(o.definition) ?? o;
  const id = str(o.id) || str(inner.id);
  if (id.length === 0) return undefined;
  const def = parseThemeDefinition(inner, id) ?? {
    id,
    name: str(o.name) || id,
    light: extractVariantMap(o, 'light'),
    dark: extractVariantMap(o, 'dark'),
  };
  const builtin = bool(o.builtin, id === KETTU_THEME_BUILTIN_ID);
  return {
    id,
    name: str(o.name) || def.name || id,
    author: optStr(o.author) ?? def.author,
    description: optStr(o.description) ?? def.description,
    version: optStr(o.version) ?? def.version,
    source: str(o.source) || (builtin ? 'builtin' : 'custom'),
    builtin,
    catalogId: optStr(o.catalogId),
    updateAvailable: optBool(o.updateAvailable),
    installedAt: optNum(o.installedAt),
    theme: def,
  };
}

export function parseHostThemes(raw: unknown): HostThemes {
  const o = obj(raw) ?? {};
  const arr = Array.isArray(raw) ? raw : o.themes ?? o.installed;
  const themes: InstalledTheme[] = [];
  if (Array.isArray(arr)) {
    for (let i = 0; i < arr.length; i++) {
      const t = parseInstalledTheme(arr[i]);
      if (t !== undefined) themes.push(t);
    }
  }
  return {
    activeId: optStr(o.activeId) ?? optStr(o.themeId),
    themes,
  };
}

export function parseCatalogTheme(raw: unknown): CatalogTheme | undefined {
  const o = obj(raw);
  if (o === undefined) return undefined;
  const id = str(o.id);
  if (id.length === 0) return undefined;
  const inner = obj(o.theme) ?? obj(o.preview) ?? o;
  return {
    id,
    name: str(o.name) || id,
    author: optStr(o.author),
    description: optStr(o.description),
    version: optStr(o.version),
    downloads: optNum(o.downloads),
    tags: strArray(o.tags),
    light: extractVariantMap(inner, 'light'),
    dark: extractVariantMap(inner, 'dark'),
    installed: optBool(o.installed),
    updateAvailable: optBool(o.updateAvailable),
  };
}

export function parseThemeCatalogState(raw: unknown): ThemeCatalogState {
  const o = obj(raw) ?? {};
  const arr = Array.isArray(raw) ? raw : o.themes ?? o.catalog ?? o.items;
  const themes: CatalogTheme[] = [];
  if (Array.isArray(arr)) {
    for (let i = 0; i < arr.length; i++) {
      const c = parseCatalogTheme(arr[i]);
      if (c !== undefined) themes.push(c);
    }
  }
  return {
    themes,
    updatedAt: optNum(o.updatedAt),
    offline: optBool(o.offline),
    error: optStr(o.error),
  };
}

export function parseThemeInstallResponse(raw: unknown): ThemeInstallResponse {
  const o = obj(raw) ?? {};
  const conflictToken = optStr(o.conflictToken) ?? optStr(o.token);
  const conflict = bool(o.conflict, conflictToken !== undefined && !bool(o.ok, true));
  const theme = parseInstalledTheme(o.theme ?? o.installed);
  return {
    ok: bool(o.ok, theme !== undefined && !conflict),
    theme,
    conflict,
    conflictToken,
    existingName: optStr(o.existingName) ?? optStr(o.existingTitle),
    error: optStr(o.error),
  };
}

export async function fetchHostThemes(rpc: ThemesRpcCaller): Promise<HostThemes> {
  return parseHostThemes(await rpc('themes.get', null));
}

export async function fetchThemeCatalog(
  rpc: ThemesRpcCaller,
  refresh: boolean = false,
): Promise<ThemeCatalogState> {
  const params: WireObject = { refresh };
  return parseThemeCatalogState(await rpc('themes.catalog', params as Object));
}

export async function installCatalogTheme(
  rpc: ThemesRpcCaller,
  id: string,
): Promise<ThemeInstallResponse> {
  const params: WireObject = { id };
  return parseThemeInstallResponse(await rpc('themes.installCatalog', params as Object));
}

export async function addCustomThemeJson(
  rpc: ThemesRpcCaller,
  file: string,
  text: string,
): Promise<ThemeInstallResponse> {
  const params: WireObject = { file, text };
  return parseThemeInstallResponse(await rpc('themes.add', params as Object));
}

export async function replaceConflictTheme(
  rpc: ThemesRpcCaller,
  token: string,
): Promise<ThemeInstallResponse> {
  const params: WireObject = { token };
  return parseThemeInstallResponse(await rpc('themes.replace', params as Object));
}

export async function removeInstalledTheme(rpc: ThemesRpcCaller, id: string): Promise<void> {
  const params: WireObject = { id };
  await rpc('themes.remove', params as Object);
}
