// Appearance preferences (color mode, language, text size, reduced motion) persisted in one
// preferences file, following the DraftStore pattern: initialized from EntryAbility, read once
// at startup, written on every change.

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFS_NAME: string = 'kettu-appearance';

export const APPEARANCE_KEY_THEME: string = 'theme';
export const APPEARANCE_KEY_LANGUAGE: string = 'language';
export const APPEARANCE_KEY_TEXT_SIZE_INDEX: string = 'textSizeIndex';
export const APPEARANCE_KEY_TEXT_SIZE_FOLLOWS_SYSTEM: string = 'textSizeFollowsSystem';
export const APPEARANCE_KEY_REDUCE_MOTION: string = 'reduceMotion';
export const APPEARANCE_KEY_HOME_FOLDS: string = 'homeFolds';
export const APPEARANCE_KEY_PLAN_LIMIT_DISPLAY: string = 'planLimitDisplayMode';
export const APPEARANCE_KEY_RETURN_TO_SEND: string = 'returnToSend';
export const APPEARANCE_KEY_RUNNING_SEND_MODE: string = 'runningSendMode';
export const APPEARANCE_KEY_STAR_RECORD: string = 'githubStar';
export const APPEARANCE_KEY_HOST_FILTER: string = 'hostFilter';
export const APPEARANCE_KEY_HOME_BOT_ORDER: string = 'homeBotOrder';

export interface AppearancePreferences {
  theme: string;
  language: string;
  textSizeIndex: number;
  textSizeFollowsSystem: boolean;
  reduceMotion: boolean;
  planLimitDisplayMode: string;
  returnToSend: boolean;
  runningSendMode: string;
}

const DEFAULT_PREFS: AppearancePreferences = {
  theme: 'system',
  language: 'system',
  textSizeIndex: 2,
  textSizeFollowsSystem: true,
  reduceMotion: false,
  planLimitDisplayMode: 'used',
  returnToSend: false,
  runningSendMode: 'queue',
};

let storage: preferences.Preferences | undefined;

export function initializeAppearancePrefs(context: common.Context): void {
  try {
    storage = preferences.getPreferencesSync(context, { name: PREFS_NAME });
  } catch {
    storage = undefined;
  }
}

export function loadAppearancePrefs(): AppearancePreferences {
  if (storage === undefined) {
    return DEFAULT_PREFS;
  }
  return {
    theme: readString(APPEARANCE_KEY_THEME, DEFAULT_PREFS.theme),
    language: readString(APPEARANCE_KEY_LANGUAGE, DEFAULT_PREFS.language),
    textSizeIndex: readNumber(APPEARANCE_KEY_TEXT_SIZE_INDEX, DEFAULT_PREFS.textSizeIndex),
    textSizeFollowsSystem: readBoolean(APPEARANCE_KEY_TEXT_SIZE_FOLLOWS_SYSTEM, DEFAULT_PREFS.textSizeFollowsSystem),
    reduceMotion: readBoolean(APPEARANCE_KEY_REDUCE_MOTION, DEFAULT_PREFS.reduceMotion),
    planLimitDisplayMode: readString(APPEARANCE_KEY_PLAN_LIMIT_DISPLAY, DEFAULT_PREFS.planLimitDisplayMode),
    returnToSend: readBoolean(APPEARANCE_KEY_RETURN_TO_SEND, DEFAULT_PREFS.returnToSend),
    runningSendMode: readString(APPEARANCE_KEY_RUNNING_SEND_MODE, DEFAULT_PREFS.runningSendMode),
  };
}

export function loadStoredStringPref(key: string, fallback: string = ''): string {
  return readString(key, fallback);
}

export function writeAppearancePref(key: string, value: string | number | boolean): void {
  if (storage === undefined) {
    return;
  }
  try {
    storage.putSync(key, value);
    void storage.flush().catch((): void => {});
  } catch {
    // A lost appearance write only costs the change across a restart.
  }
}

interface SavedFoldChoice {
  key: string;
  open: boolean;
}

const MAX_SAVED_FOLDS: number = 400;

export function loadHomeFolds(): Record<string, boolean> {
  const raw = readString(APPEARANCE_KEY_HOME_FOLDS, '');
  if (raw.length === 0) return {};
  try {
    const parsed = JSON.parse(raw) as SavedFoldChoice[];
    if (!Array.isArray(parsed)) return {};
    const out: Record<string, boolean> = {};
    for (let i = 0; i < parsed.length; i++) {
      const item = parsed[i];
      if (item !== null && typeof item === 'object' && typeof item.key === 'string' && typeof item.open === 'boolean') {
        out[item.key] = item.open;
      }
    }
    return out;
  } catch {
    return {};
  }
}

export function writeHomeFolds(order: string[], map: Record<string, boolean>): void {
  const start = order.length > MAX_SAVED_FOLDS ? order.length - MAX_SAVED_FOLDS : 0;
  const list: SavedFoldChoice[] = [];
  for (let i = start; i < order.length; i++) {
    const key = order[i];
    const open = map[key];
    if (typeof open === 'boolean') {
      list.push({ key, open });
    }
  }
  writeAppearancePref(APPEARANCE_KEY_HOME_FOLDS, JSON.stringify(list));
}

function readString(key: string, fallback: string): string {
  const value = storage?.getSync(key, fallback);
  return typeof value === 'string' ? value : fallback;
}

function readNumber(key: string, fallback: number): number {
  const value = storage?.getSync(key, fallback);
  return typeof value === 'number' ? value : fallback;
}

function readBoolean(key: string, fallback: boolean): boolean {
  const value = storage?.getSync(key, fallback);
  return typeof value === 'boolean' ? value : fallback;
}
