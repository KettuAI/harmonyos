// Live Dynamic Theme Store for Kettu on HarmonyOS NEXT.
// Mirrors iOS ThemeStore.swift:
// - Syncs installed custom themes & catalog from a connected Kettu computer (`themes.*`).
// - Persists active theme selection + resolved light/dark token overrides in AppearancePrefs.
// - Applies token overrides directly into Palette.ets and bumps AppStorage THEME_REVISION_KEY
//   so reactive views re-resolve light/dark palettes immediately.

import type {
  CatalogTheme,
  HostSummary,
  InstalledTheme,
  ThemeInstallResponse,
} from '@kettu/kit';
import { KETTU_THEME_BUILTIN_ID, KETTU_THEME_MAX_BYTES } from '@kettu/kit';
import type { AppStore } from './AppStore';
import {
  APPEARANCE_KEY_CACHED_THEMES,
  APPEARANCE_KEY_READING_FONT,
  APPEARANCE_KEY_SELECTED_THEME_ID,
  APPEARANCE_KEY_THEME_OVERRIDES,
  APPEARANCE_KEY_THEME_SOURCE_HOST,
  loadStoredStringPref,
  writeAppearancePref,
} from './AppearancePrefs';
import {
  addCustomThemeJson,
  fetchHostThemes,
  fetchThemeCatalog,
  installCatalogTheme,
  parseInstalledTheme,
  removeInstalledTheme,
  replaceConflictTheme,
  ThemesRpcCaller,
} from './ThemesProtocol';
import {
  applyPaletteThemeOverrides,
  clearPaletteThemeOverrides,
  PaletteThemeOverrides,
} from '../theme/Palette';
import { normalizeReadingFontChoice, setActiveReadingFont } from '../theme/Typography';

export const THEME_REVISION_KEY: string = 'kettu.themeRevision';
export const THEME_SELECTED_ID_KEY: string = 'kettu.selectedThemeId';
export const THEME_SELECTED_NAME_KEY: string = 'kettu.selectedThemeName';
export const THEME_SOURCE_HOST_KEY: string = 'kettu.themeSourceHost';

interface StoredOverridesPayload {
  themeId: string;
  themeName: string;
  light: Record<string, string>;
  dark: Record<string, string>;
}

export class ThemeStore {
  installed: InstalledTheme[] = [];
  catalog: CatalogTheme[] = [];
  selectedId: string = KETTU_THEME_BUILTIN_ID;
  selectedName: string = 'Kettu';
  sourceHostId: string = '';
  sourceHostName: string = '';
  loading: boolean = false;
  catalogLoading: boolean = false;
  catalogOffline: boolean = false;
  error: string = '';
  private initialized: boolean = false;
  private revision: number = 0;

  /**
   * Restores cached themes, persisted theme overrides, and reading font preference at app startup.
   * Safe to call multiple times (idempotent).
   */
  initialize(): void {
    if (this.initialized) return;
    this.initialized = true;

    // Restore reading font preference
    const savedFont = loadStoredStringPref(APPEARANCE_KEY_READING_FONT, 'system');
    setActiveReadingFont(normalizeReadingFontChoice(savedFont));

    // Restore cached installed themes
    const cachedRaw = loadStoredStringPref(APPEARANCE_KEY_CACHED_THEMES, '');
    if (cachedRaw.length > 0) {
      try {
        const parsed = JSON.parse(cachedRaw) as Object[];
        if (Array.isArray(parsed)) {
          const restored: InstalledTheme[] = [];
          for (let i = 0; i < parsed.length; i++) {
            const t = parseInstalledTheme(parsed[i]);
            if (t !== undefined) restored.push(t);
          }
          this.installed = restored;
        }
      } catch {
        this.installed = [];
      }
    }

    this.sourceHostName = loadStoredStringPref(APPEARANCE_KEY_THEME_SOURCE_HOST, '');
    const savedId = loadStoredStringPref(APPEARANCE_KEY_SELECTED_THEME_ID, KETTU_THEME_BUILTIN_ID);
    this.selectedId = savedId.length > 0 ? savedId : KETTU_THEME_BUILTIN_ID;

    if (this.selectedId !== KETTU_THEME_BUILTIN_ID) {
      const overridesRaw = loadStoredStringPref(APPEARANCE_KEY_THEME_OVERRIDES, '');
      const restored = this.parseStoredOverrides(overridesRaw);
      if (restored !== null && restored.themeId === this.selectedId) {
        this.selectedName = restored.themeName;
        applyPaletteThemeOverrides(restored);
      } else {
        const match = this.findInstalled(this.selectedId);
        if (match !== undefined) {
          this.applyInstalledTheme(match, false);
        } else {
          this.selectedId = KETTU_THEME_BUILTIN_ID;
          this.selectedName = 'Kettu';
          clearPaletteThemeOverrides();
        }
      }
    } else {
      this.selectedName = 'Kettu';
      clearPaletteThemeOverrides();
    }

    this.publishState();
  }

  pickConnectedHost(store: AppStore, preferredHostId?: string): HostSummary | undefined {
    if (preferredHostId !== undefined && preferredHostId.length > 0 && store.isHostConnected(preferredHostId)) {
      for (let i = 0; i < store.hosts.length; i++) {
        if (store.hosts[i].id === preferredHostId) return store.hosts[i];
      }
    }
    if (store.selectedHostId !== null && store.selectedHostId.length > 0 && store.isHostConnected(store.selectedHostId)) {
      for (let i = 0; i < store.hosts.length; i++) {
        if (store.hosts[i].id === store.selectedHostId) return store.hosts[i];
      }
    }
    for (let i = 0; i < store.hosts.length; i++) {
      if (store.isHostConnected(store.hosts[i].id)) return store.hosts[i];
    }
    return undefined;
  }

  private makeRpc(store: AppStore, hostId: string): ThemesRpcCaller {
    return (method: string, params: Object | null): Promise<Object | null> =>
      store.requestHost(hostId, method, params);
  }

  async refresh(store: AppStore, preferredHostId?: string): Promise<void> {
    this.initialize();
    const host = this.pickConnectedHost(store, preferredHostId);
    if (host === undefined) {
      this.error = '';
      this.publishState();
      return;
    }
    this.loading = true;
    this.error = '';
    try {
      const result = await fetchHostThemes(this.makeRpc(store, host.id));
      const nonBuiltin: InstalledTheme[] = [];
      for (let i = 0; i < result.themes.length; i++) {
        const item = result.themes[i];
        if (!item.builtin && item.id !== KETTU_THEME_BUILTIN_ID) {
          nonBuiltin.push(item);
        }
      }
      this.installed = nonBuiltin;
      this.sourceHostId = host.id;
      this.sourceHostName = host.name;
      this.persistInstalledCache();
      writeAppearancePref(APPEARANCE_KEY_THEME_SOURCE_HOST, host.name);

      if (this.selectedId !== KETTU_THEME_BUILTIN_ID) {
        const active = this.findInstalled(this.selectedId);
        if (active !== undefined) {
          this.applyInstalledTheme(active, true);
        }
      }
    } catch (err) {
      this.error = (err as Error).message;
    } finally {
      this.loading = false;
      this.publishState();
    }
  }

  async loadCatalog(store: AppStore, forceRefresh: boolean = false): Promise<void> {
    this.initialize();
    const host = this.pickConnectedHost(store, this.sourceHostId);
    if (host === undefined) {
      this.catalogOffline = true;
      this.publishState();
      return;
    }
    this.catalogLoading = true;
    this.catalogOffline = false;
    this.error = '';
    try {
      const state = await fetchThemeCatalog(this.makeRpc(store, host.id), forceRefresh);
      this.sourceHostId = host.id;
      this.sourceHostName = host.name;
      this.catalogOffline = state.offline === true;
      if (state.error !== undefined && state.error.length > 0) {
        this.error = state.error;
      }
      this.catalog = this.mergeCatalogInstalledFlags(state.themes);
    } catch (err) {
      this.error = (err as Error).message;
    } finally {
      this.catalogLoading = false;
      this.publishState();
    }
  }

  selectTheme(themeId: string): void {
    this.initialize();
    if (themeId.length === 0 || themeId === KETTU_THEME_BUILTIN_ID) {
      this.resetToDefault();
      return;
    }
    const found = this.findInstalled(themeId);
    if (found === undefined) {
      this.resetToDefault();
      return;
    }
    this.applyInstalledTheme(found, true);
    this.publishState();
  }

  resetToDefault(): void {
    this.initialize();
    this.selectedId = KETTU_THEME_BUILTIN_ID;
    this.selectedName = 'Kettu';
    clearPaletteThemeOverrides();
    writeAppearancePref(APPEARANCE_KEY_SELECTED_THEME_ID, KETTU_THEME_BUILTIN_ID);
    writeAppearancePref(APPEARANCE_KEY_THEME_OVERRIDES, '');
    this.publishState();
  }

  async installFromCatalog(
    store: AppStore,
    catalogId: string,
    autoApply: boolean = true,
  ): Promise<ThemeInstallResponse> {
    this.initialize();
    const host = this.pickConnectedHost(store, this.sourceHostId);
    if (host === undefined) {
      return { ok: false, error: 'No connected computer' };
    }
    const res = await installCatalogTheme(this.makeRpc(store, host.id), catalogId);
    await this.refresh(store, host.id);
    this.catalog = this.mergeCatalogInstalledFlags(this.catalog);
    if (res.ok && autoApply) {
      const targetId = res.theme !== undefined ? res.theme.id : catalogId;
      const installed = this.findInstalled(targetId);
      if (installed !== undefined) {
        this.applyInstalledTheme(installed, true);
      } else if (res.theme !== undefined) {
        this.installed.push(res.theme);
        this.persistInstalledCache();
        this.applyInstalledTheme(res.theme, true);
      }
    }
    this.publishState();
    return res;
  }

  async importCustomJson(
    store: AppStore,
    fileName: string,
    jsonText: string,
    autoApply: boolean = true,
  ): Promise<ThemeInstallResponse> {
    this.initialize();
    const trimmed = jsonText.trim();
    if (trimmed.length === 0) {
      return { ok: false, error: 'Theme JSON is empty.' };
    }
    if (trimmed.length > KETTU_THEME_MAX_BYTES) {
      return { ok: false, error: 'Theme JSON exceeds the 128 KB limit.' };
    }
    try {
      JSON.parse(trimmed);
    } catch {
      return { ok: false, error: 'Invalid JSON syntax.' };
    }
    const host = this.pickConnectedHost(store, this.sourceHostId);
    if (host === undefined) {
      return { ok: false, error: 'No connected computer' };
    }
    const cleanFile = fileName.trim().length > 0 ? fileName.trim() : 'custom-theme.json';
    const res = await addCustomThemeJson(this.makeRpc(store, host.id), cleanFile, trimmed);
    if (res.ok && !res.conflict) {
      await this.refresh(store, host.id);
      if (autoApply && res.theme !== undefined) {
        const installed = this.findInstalled(res.theme.id) ?? res.theme;
        this.applyInstalledTheme(installed, true);
      }
      this.publishState();
    }
    return res;
  }

  async confirmReplaceConflict(
    store: AppStore,
    token: string,
    autoApply: boolean = true,
  ): Promise<ThemeInstallResponse> {
    this.initialize();
    const host = this.pickConnectedHost(store, this.sourceHostId);
    if (host === undefined) {
      return { ok: false, error: 'No connected computer' };
    }
    const res = await replaceConflictTheme(this.makeRpc(store, host.id), token);
    if (res.ok) {
      await this.refresh(store, host.id);
      if (autoApply && res.theme !== undefined) {
        const installed = this.findInstalled(res.theme.id) ?? res.theme;
        this.applyInstalledTheme(installed, true);
      }
      this.publishState();
    }
    return res;
  }

  async removeTheme(store: AppStore, themeId: string): Promise<void> {
    this.initialize();
    if (themeId === KETTU_THEME_BUILTIN_ID) return;
    const host = this.pickConnectedHost(store, this.sourceHostId);
    if (host !== undefined) {
      await removeInstalledTheme(this.makeRpc(store, host.id), themeId);
    }
    const next: InstalledTheme[] = [];
    for (let i = 0; i < this.installed.length; i++) {
      if (this.installed[i].id !== themeId) next.push(this.installed[i]);
    }
    this.installed = next;
    this.persistInstalledCache();
    this.catalog = this.mergeCatalogInstalledFlags(this.catalog);
    if (this.selectedId === themeId) {
      this.resetToDefault();
    } else {
      this.publishState();
    }
  }

  findInstalled(themeId: string): InstalledTheme | undefined {
    for (let i = 0; i < this.installed.length; i++) {
      if (this.installed[i].id === themeId || this.installed[i].catalogId === themeId) {
        return this.installed[i];
      }
    }
    return undefined;
  }

  private applyInstalledTheme(item: InstalledTheme, persist: boolean): void {
    this.selectedId = item.id;
    this.selectedName = item.name;
    const overrides: PaletteThemeOverrides = {
      themeId: item.id,
      themeName: item.name,
      light: item.theme.light,
      dark: item.theme.dark,
    };
    applyPaletteThemeOverrides(overrides);
    if (persist) {
      writeAppearancePref(APPEARANCE_KEY_SELECTED_THEME_ID, item.id);
      writeAppearancePref(APPEARANCE_KEY_THEME_OVERRIDES, JSON.stringify(overrides));
    }
  }

  private parseStoredOverrides(raw: string): PaletteThemeOverrides | null {
    if (raw.length === 0) return null;
    try {
      const parsed = JSON.parse(raw) as StoredOverridesPayload;
      if (parsed === null || typeof parsed !== 'object' || typeof parsed.themeId !== 'string') {
        return null;
      }
      return {
        themeId: parsed.themeId,
        themeName: typeof parsed.themeName === 'string' && parsed.themeName.length > 0
          ? parsed.themeName
          : parsed.themeId,
        light: parsed.light !== undefined && typeof parsed.light === 'object' ? parsed.light : {},
        dark: parsed.dark !== undefined && typeof parsed.dark === 'object' ? parsed.dark : {},
      };
    } catch {
      return null;
    }
  }

  private persistInstalledCache(): void {
    try {
      writeAppearancePref(APPEARANCE_KEY_CACHED_THEMES, JSON.stringify(this.installed));
    } catch {
      // Cache persistence is best-effort.
    }
  }

  private mergeCatalogInstalledFlags(items: CatalogTheme[]): CatalogTheme[] {
    const out: CatalogTheme[] = [];
    for (let i = 0; i < items.length; i++) {
      const c = items[i];
      const match = this.findInstalled(c.id);
      out.push({
        id: c.id,
        name: c.name,
        author: c.author,
        description: c.description,
        version: c.version,
        downloads: c.downloads,
        tags: c.tags,
        light: c.light,
        dark: c.dark,
        installed: match !== undefined || c.installed === true,
        updateAvailable: match !== undefined
          ? (match.updateAvailable === true || (c.version !== undefined && match.version !== undefined && c.version !== match.version))
          : c.updateAvailable === true,
      });
    }
    return out;
  }

  private publishState(): void {
    this.revision += 1;
    try {
      AppStorage.setOrCreate(THEME_SELECTED_ID_KEY, this.selectedId);
      AppStorage.setOrCreate(THEME_SELECTED_NAME_KEY, this.selectedName);
      AppStorage.setOrCreate(THEME_SOURCE_HOST_KEY, this.sourceHostName);
      AppStorage.setOrCreate(THEME_REVISION_KEY, this.revision);
    } catch {
      // Ignore outside UI ability runtime.
    }
  }
}

export const themeStore: ThemeStore = new ThemeStore();
