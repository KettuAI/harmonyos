// Format 1 and format 2 Kettu theme package parsing, validation, token/radius/font/background/sound
// resolution, single-mode color mode pinning, and offline cache serialization.
// Strict ArkTS compatible: pure TypeScript with zero Node.js or DOM globals, no `any`, no object spread.

import { utf8Decode, utf8Encode } from '../crypto/BaseEncoding';
import {
  TERMINAL_ANSI_COLORS,
  TERMINAL_BG,
  TERMINAL_CARET,
  TERMINAL_FG,
  TERMINAL_SELECTION,
} from './TerminalModels';

export const KETTU_THEME_BUILTIN_ID: string = 'kettu';
export const THEME_FORMAT: number = 2;
export const THEME_FORMAT_V1: number = 1;
export const KETTU_THEME_MAX_BYTES: number = 256 * 1024;
export const THEME_PACKAGE_MAX_BYTES: number = 25 * 1024 * 1024;
export const THEME_PACKAGE_MAX_FILES: number = 500;

export const THEME_MAX_CSS_BYTES: number = 512 * 1024;
export const THEME_MAX_IMAGE_BYTES: number = 5 * 1024 * 1024;
export const THEME_MAX_SVG_BYTES: number = 512 * 1024;
export const THEME_MAX_VIDEO_BYTES: number = 15 * 1024 * 1024;
export const THEME_MAX_FONT_BYTES: number = 4 * 1024 * 1024;
export const THEME_MAX_AUDIO_BYTES: number = 2 * 1024 * 1024;
export const THEME_MAX_CODE_BYTES: number = 512 * 1024;

export type ThemeMode = 'light' | 'dark';
export type ThemeAssetKind = 'image' | 'svg' | 'video' | 'font' | 'audio' | 'code';
export type ThemeFontRole = 'ui' | 'prose' | 'code';
export type ThemeBackgroundRegion = 'window' | 'sidebar' | 'thread' | 'composer';
export type ThemeBackgroundFit = 'cover' | 'contain' | 'fill' | 'tile';
export type NotificationSoundScenario = 'approval' | 'turnEnded' | 'bot' | 'subtask' | 'error';
export type ThemeColorModePreference = 'system' | 'light' | 'dark';

export const THEME_MODES: ReadonlyArray<ThemeMode> = ['light', 'dark'];
export const THEME_BACKGROUND_REGIONS: ReadonlyArray<ThemeBackgroundRegion> = [
  'window',
  'sidebar',
  'thread',
  'composer',
];
export const THEME_BACKGROUND_FITS: ReadonlyArray<ThemeBackgroundFit> = [
  'cover',
  'contain',
  'fill',
  'tile',
];
export const NOTIFICATION_SOUND_SCENARIOS: ReadonlyArray<NotificationSoundScenario> = [
  'approval',
  'turnEnded',
  'bot',
  'subtask',
  'error',
];

/** Official Kettu color tokens (never includes Kettu fox brand mark or primary agent brand marks). */
export const THEME_TOKENS: ReadonlyArray<string> = [
  'bg-app',
  'bg-sidebar',
  'bg-surface',
  'bg-subtle',
  'bg-code-inline',
  'bg-code-block',
  'bg-hover',
  'bg-selected',
  'bg-raised',
  'queue-back',
  'border-default',
  'border-subtle',
  'border-strong',
  'text-primary',
  'text-secondary',
  'text-tertiary',
  'text-placeholder',
  'text-disabled',
  'icon-default',
  'attention',
  'attention-dot',
  'danger',
  'success',
  'merged',
  'info',
  'warning',
  'link',
  'link-hover',
  'danger-tint',
  'danger-border',
  'success-tint',
  'info-tint',
  'warning-tint',
  'info-tint-hover',
  'focus',
  'selection',
  'edit-ring',
  'edit-selection',
  'primary-from',
  'primary-to',
  'primary-hover-from',
  'primary-hover-to',
  'primary-ring',
  'primary-highlight',
  'primary-foreground',
  'switch-on',
  'switch-thumb',
  'track',
  'control-on',
  'send',
  'scrollbar-thumb',
  'scrim',
  'viewer-scrim',
  'toast',
  'toast-foreground',
  'toast-success',
  'toast-warning',
  'toast-info',
  'toast-muted',
  'tooltip-bg',
  'tooltip-fg',
  'tooltip-border',
  'mark',
  'checker',
  'agent-opencode',
  'agent-pi',
  'agent-other',
  'heat-hue',
  'heat-0',
  'context-1',
  'context-2',
  'context-3',
  'context-4',
  'context-5',
  'context-6',
  'context-7',
  'limit-ok',
  'limit-warn',
  'limit-bad',
  'usage-green',
  'usage-blue',
  'usage-orange',
  'usage-red',
  'syntax-keyword',
  'syntax-string',
  'syntax-number',
  'syntax-function',
  'syntax-type',
  'syntax-comment',
  'diff-add',
  'diff-add-word',
  'diff-del',
  'diff-del-word',
  'code-success',
  'code-danger',
  'code-inline',
  'terminal-background',
  'terminal-foreground',
  'terminal-cursor',
  'terminal-selection',
  'ansi-black',
  'ansi-red',
  'ansi-green',
  'ansi-yellow',
  'ansi-blue',
  'ansi-magenta',
  'ansi-cyan',
  'ansi-white',
  'ansi-bright-black',
  'ansi-bright-red',
  'ansi-bright-green',
  'ansi-bright-yellow',
  'ansi-bright-blue',
  'ansi-bright-magenta',
  'ansi-bright-cyan',
  'ansi-bright-white',
  'message-user-bg',
  'message-user-fg',
  'message-user-border',
  'message-agent-bg',
  'message-agent-fg',
  'message-agent-border',
  'link-underline-color',
  'link-underline-hover-color',
  'link-icon-bg',
  'code-block-header-bg',
  'code-block-header-fg',
  'code-block-border',
  'composer-bg',
  'composer-tray-bg',
  'composer-border',
  'composer-fg',
  'composer-send-bg',
  'composer-send-fg',
  'sidebar-item-fg',
  'sidebar-item-hover-bg',
  'sidebar-item-hover-fg',
  'sidebar-item-active-bg',
  'sidebar-item-active-fg',
  'sidebar-group-fg',
  'tab-track-bg',
  'tab-bg',
  'tab-fg',
  'tab-hover-bg',
  'tab-hover-fg',
  'tab-active-bg',
  'tab-active-fg',
  'tab-indicator',
  'button-secondary-bg',
  'button-secondary-fg',
  'button-secondary-hover-bg',
  'button-outline-bg',
  'button-outline-fg',
  'button-outline-border',
  'button-ghost-fg',
  'button-ghost-hover-bg',
  'button-destructive-bg',
  'button-destructive-fg',
  'switch-off',
  'scrollbar-thumb-hover',
  'scrollbar-track',
  'subagent-bg',
  'subagent-border',
  'subagent-done',
  'subagent-done-bg',
  'subagent-done-border',
  'subagent-stopped',
  'subagent-stopped-bg',
  'subagent-stopped-border',
  'subagent-failed',
  'subagent-failed-bg',
  'subagent-failed-border',
  'status-dot-running',
  'status-dot-active',
  'status-dot-waiting',
  'status-dot-done',
  'status-dot-error',
  'status-dot-warning',
  'status-dot-idle',
  'status-dot-live',
  'status-dot-unread',
];

const THEME_TOKEN_SET: Set<string> = new Set<string>(THEME_TOKENS);

/** Background tokens that also accept safe CSS gradients in format 2 themes. */
export const THEME_BACKGROUND_TOKENS: ReadonlyArray<string> = [
  'bg-app',
  'bg-sidebar',
  'bg-surface',
  'bg-subtle',
  'bg-code-inline',
  'bg-code-block',
  'bg-hover',
  'bg-selected',
  'bg-raised',
  'queue-back',
  'tooltip-bg',
  'toast',
  'scrim',
  'viewer-scrim',
];

const THEME_BACKGROUND_TOKEN_SET: Set<string> = new Set<string>(THEME_BACKGROUND_TOKENS);

/** Tokens included in Marketplace theme summaries for swatch rendering without downloading. */
export const PREVIEW_TOKENS: ReadonlyArray<string> = [
  'bg-app',
  'bg-sidebar',
  'bg-surface',
  'bg-subtle',
  'bg-selected',
  'border-default',
  'border-subtle',
  'border-strong',
  'primary-from',
  'primary-to',
];

export const THEME_BUNDLED_UI_FONTS: ReadonlyArray<string> = [
  'system',
  'inter',
  'source-serif-4',
  'jetbrains-mono',
];
export const THEME_BUNDLED_CODE_FONTS: ReadonlyArray<string> = [
  'system',
  'jetbrains-mono',
];

const WINDOW_MATERIALS_SET: Set<string> = new Set<string>([
  'none',
  'acrylic',
  'mica',
  'vibrancy',
  'sidebar',
  'under-window',
  'hud',
]);

const BACKGROUND_REGIONS_SET: Set<string> = new Set<string>(THEME_BACKGROUND_REGIONS);
const BACKGROUND_FITS_SET: Set<string> = new Set<string>(THEME_BACKGROUND_FITS);
const SOUND_SCENARIOS_SET: Set<string> = new Set<string>(NOTIFICATION_SOUND_SCENARIOS);
const FONT_STYLES_SET: Set<string> = new Set<string>(['normal', 'italic', 'oblique']);

export interface ThemeTokenSpec {
  kind: 'length' | 'number' | 'enum' | 'shadow';
  min?: number;
  max?: number;
  values?: ReadonlyArray<string>;
}

const MOTION_EASINGS: ReadonlyArray<string> = [
  'cubic-bezier(0.2, 0.8, 0.2, 1)',
  'cubic-bezier(0.22, 1, 0.36, 1)',
  'cubic-bezier(0.16, 1, 0.3, 1)',
  'cubic-bezier(0.165, 0.84, 0.44, 1)',
  'cubic-bezier(0.4, 0, 0.2, 1)',
  'ease',
  'ease-out',
  'ease-in-out',
  'linear',
];

/** Non-color theme value token bounds aligned with v0.1.67 theme-tokens. */
export const THEME_VALUE_TOKEN_SPECS: Record<string, ThemeTokenSpec> = {
  radius: { kind: 'length', min: 0, max: 24 },
  'radius-xs': { kind: 'length', min: 0, max: 12 },
  'radius-sm': { kind: 'length', min: 0, max: 16 },
  'radius-md': { kind: 'length', min: 0, max: 18 },
  'radius-lg': { kind: 'length', min: 0, max: 24 },
  'radius-tile': { kind: 'length', min: 0, max: 24 },
  'radius-xl': { kind: 'length', min: 0, max: 28 },
  'radius-2xl': { kind: 'length', min: 0, max: 32 },
  'radius-card': { kind: 'length', min: 0, max: 32 },
  'radius-modal': { kind: 'length', min: 0, max: 32 },
  'radius-dialog': { kind: 'length', min: 0, max: 32 },
  'radius-segments': { kind: 'length', min: 0, max: 24 },
  'radius-segment': { kind: 'length', min: 0, max: 20 },
  'radius-pill': { kind: 'length', min: 0, max: 9999 },
  hairline: { kind: 'length', min: 0, max: 3 },
  'border-width': { kind: 'length', min: 0, max: 4 },
  'border-width-strong': { kind: 'length', min: 0, max: 4 },
  'border-width-focus': { kind: 'length', min: 0, max: 4 },
  'elevation-card': { kind: 'shadow' },
  'elevation-control': { kind: 'shadow' },
  'elevation-control-hover': { kind: 'shadow' },
  'elevation-raised': { kind: 'shadow' },
  'elevation-float': { kind: 'shadow' },
  'elevation-popover': { kind: 'shadow' },
  'elevation-dialog': { kind: 'shadow' },
  'elevation-toast': { kind: 'shadow' },
  'elevation-primary': { kind: 'shadow' },
  'elevation-thumb': { kind: 'shadow' },
  'elevation-sunk': { kind: 'shadow' },
  'elevation-sheet': { kind: 'shadow' },
  'elevation-tray-pop': { kind: 'shadow' },
  'elevation-attention': { kind: 'shadow' },
  'blur-surface': { kind: 'length', min: 0, max: 40 },
  'blur-sidebar': { kind: 'length', min: 0, max: 40 },
  'blur-overlay': { kind: 'length', min: 0, max: 40 },
  'blur-subtle': { kind: 'length', min: 0, max: 40 },
  'blur-medium': { kind: 'length', min: 0, max: 40 },
  'blur-strong': { kind: 'length', min: 0, max: 40 },
  'type-scale-display': { kind: 'number', min: 0.75, max: 1.5 },
  'type-scale-heading': { kind: 'number', min: 0.8, max: 1.4 },
  'type-scale-small': { kind: 'number', min: 0.8, max: 1.2 },
  'type-scale-caption': { kind: 'number', min: 0.8, max: 1.25 },
  'type-ratio-h1': { kind: 'number', min: 1.05, max: 2.2 },
  'type-ratio-h2': { kind: 'number', min: 1, max: 1.8 },
  'type-ratio-h3': { kind: 'number', min: 0.95, max: 1.5 },
  'type-ratio-prose-muted': { kind: 'number', min: 0.75, max: 1 },
  'line-height-ui': { kind: 'number', min: 1.15, max: 1.8 },
  'line-height-prose': { kind: 'number', min: 1.25, max: 2.1 },
  'line-height-code': { kind: 'number', min: 1.15, max: 1.9 },
  'letter-spacing-ui': { kind: 'number', min: -0.05, max: 0.15 },
  'letter-spacing-heading': { kind: 'number', min: -0.06, max: 0.15 },
  'letter-spacing-code': { kind: 'number', min: -0.04, max: 0.12 },
  'font-weight-body': { kind: 'number', min: 300, max: 600 },
  'font-weight-medium': { kind: 'number', min: 400, max: 700 },
  'font-weight-heading': { kind: 'number', min: 400, max: 800 },
  'density-scale': { kind: 'number', min: 0.75, max: 1.35 },
  'sidebar-item-height': { kind: 'length', min: 24, max: 44 },
  'sidebar-item-padding-x': { kind: 'length', min: 4, max: 20 },
  'sidebar-item-gap': { kind: 'length', min: 0, max: 12 },
  'thread-gap': { kind: 'length', min: 4, max: 32 },
  'thread-padding-x': { kind: 'length', min: 8, max: 48 },
  'card-padding': { kind: 'length', min: 6, max: 32 },
  'control-height': { kind: 'length', min: 24, max: 44 },
  'control-height-sm': { kind: 'length', min: 20, max: 36 },
  'motion-scale': { kind: 'number', min: 0, max: 3 },
  'motion-easing': { kind: 'enum', values: MOTION_EASINGS },
  'motion-none': { kind: 'enum', values: ['off', 'on'] },
  'message-user-radius': { kind: 'length', min: 0, max: 32 },
  'message-user-padding-x': { kind: 'length', min: 0, max: 32 },
  'message-user-padding-y': { kind: 'length', min: 0, max: 24 },
  'message-user-border-width': { kind: 'length', min: 0, max: 4 },
  'message-user-shadow': { kind: 'shadow' },
  'message-agent-radius': { kind: 'length', min: 0, max: 32 },
  'message-agent-padding-x': { kind: 'length', min: 0, max: 32 },
  'message-agent-padding-y': { kind: 'length', min: 0, max: 24 },
  'message-agent-border-width': { kind: 'length', min: 0, max: 4 },
  'message-agent-shadow': { kind: 'shadow' },
  'link-weight': { kind: 'number', min: 300, max: 700 },
  'link-underline': { kind: 'enum', values: ['always', 'hover', 'none'] },
  'link-underline-width': { kind: 'length', min: 0, max: 4 },
  'link-underline-offset': { kind: 'length', min: 0, max: 8 },
  'link-icon-radius': { kind: 'length', min: 0, max: 12 },
  'code-block-radius': { kind: 'length', min: 0, max: 24 },
  'code-block-border-width': { kind: 'length', min: 0, max: 4 },
  'code-block-header-height': { kind: 'length', min: 24, max: 48 },
  'code-block-shadow': { kind: 'shadow' },
  'composer-radius': { kind: 'length', min: 0, max: 32 },
  'composer-border-width': { kind: 'length', min: 0, max: 4 },
  'composer-shadow': { kind: 'shadow' },
  'sidebar-item-radius': { kind: 'length', min: 0, max: 20 },
  'tab-height': { kind: 'length', min: 22, max: 44 },
  'tab-radius': { kind: 'length', min: 0, max: 20 },
  'tab-active-shadow': { kind: 'shadow' },
  'button-radius': { kind: 'length', min: 0, max: 24 },
  'button-radius-sm': { kind: 'length', min: 0, max: 20 },
  'button-font-weight': { kind: 'number', min: 300, max: 700 },
  'button-shadow': { kind: 'shadow' },
  'switch-width': { kind: 'length', min: 24, max: 48 },
  'switch-height': { kind: 'length', min: 14, max: 28 },
  'switch-radius': { kind: 'length', min: 0, max: 9999 },
  'switch-thumb-radius': { kind: 'length', min: 0, max: 9999 },
  'switch-thumb-shadow': { kind: 'shadow' },
  'scrollbar-size': { kind: 'length', min: 4, max: 18 },
  'scrollbar-inset': { kind: 'length', min: 0, max: 6 },
  'scrollbar-radius': { kind: 'length', min: 0, max: 9999 },
  'scrollbar-width': { kind: 'enum', values: ['thin', 'auto', 'none'] },
  'subagent-radius': { kind: 'length', min: 0, max: 24 },
  'subagent-shadow': { kind: 'shadow' },
  'status-dot-size': { kind: 'length', min: 4, max: 14 },
  'status-dot-radius': { kind: 'length', min: 0, max: 9999 },
  'status-dot-halo': { kind: 'length', min: 0, max: 8 },
  'terminal-cursor-style': { kind: 'enum', values: ['bar', 'block', 'underline'] },
};

export interface ThemeColorRGBA {
  r: number;
  g: number;
  b: number;
  a: number;
}

export interface ThemeFontFace {
  family: string;
  src: string;
  weight?: string;
  style?: 'normal' | 'italic' | 'oblique';
}

export interface ThemeFonts {
  ui?: string;
  prose?: string;
  code?: string;
  heading?: string;
  faces?: ThemeFontFace[];
}

export interface ThemeBackground {
  src: string;
  fit?: ThemeBackgroundFit;
  position?: string;
  overlay?: string;
  overlayOpacity?: number;
  blur?: number;
  opacity?: number;
}

export interface ThemeBackgrounds {
  window?: ThemeBackground;
  sidebar?: ThemeBackground;
  thread?: ThemeBackground;
  composer?: ThemeBackground;
}

export interface ThemeWindowStyle {
  material?: string;
  opacity?: number;
}

export interface ThemeIcons {
  app?: string;
  tray?: string;
  ui?: Record<string, string>;
  files?: Record<string, string>;
  folders?: Record<string, string>;
}

export type ThemeValueTokenMap = Record<string, number | string>;
export type ThemeSounds = Record<string, string>;

export interface ThemeVariant {
  colors: Record<string, string>;
  tokens?: ThemeValueTokenMap;
  code?: string;
  backgrounds?: ThemeBackgrounds;
  window?: ThemeWindowStyle;
  icons?: ThemeIcons;
}

export interface ThemeManifest {
  format: 1 | 2;
  name: string;
  author?: string;
  version?: string;
  license?: string;
  description?: string;
  preview?: string;
  fonts?: ThemeFonts;
  tokens?: ThemeValueTokenMap;
  backgrounds?: ThemeBackgrounds;
  window?: ThemeWindowStyle;
  icons?: ThemeIcons;
  sounds?: ThemeSounds;
  light?: ThemeVariant;
  dark?: ThemeVariant;
}

export interface ThemeMarketplaceSource {
  listingId: string;
  version: string;
  handle?: string;
  official?: boolean;
}

export interface ThemePluginSource {
  id: string;
  title: string;
}

export interface ThemeFileError {
  code: string;
  path?: string;
  variant?: ThemeMode;
  asset?: string;
  rule?: string;
  file?: string;
  line?: number;
}

export interface ThemeLoadFailure {
  code: 'missing' | 'unreadable' | 'invalid';
  error?: ThemeFileError;
}

export interface FailedThemeEntry {
  id: string;
  failure: ThemeLoadFailure;
  marketplace?: ThemeMarketplaceSource;
}

export interface FailedPluginTheme {
  id: string;
  plugin: ThemePluginSource;
  failure: ThemeLoadFailure;
}

export interface KettuThemeDefinition {
  id: string;
  name: string;
  author?: string;
  description?: string;
  version?: string;
  license?: string;
  format?: 1 | 2;
  preview?: string;
  fonts?: ThemeFonts;
  tokens?: ThemeValueTokenMap;
  backgrounds?: ThemeBackgrounds;
  window?: ThemeWindowStyle;
  icons?: ThemeIcons;
  sounds?: ThemeSounds;
  light: Record<string, string>;
  dark: Record<string, string>;
  lightVariant?: ThemeVariant;
  darkVariant?: ThemeVariant;
  hasLight?: boolean;
  hasDark?: boolean;
}

export interface InstalledTheme {
  id: string;
  name: string;
  author?: string;
  description?: string;
  version?: string;
  source: string;
  builtin: boolean;
  catalogId?: string;
  updateAvailable?: boolean;
  installedAt?: number;
  theme: KettuThemeDefinition;
  manifest?: ThemeManifest;
  ignored?: string[];
  marketplace?: ThemeMarketplaceSource;
  plugin?: ThemePluginSource;
  hasCss?: boolean;
  assets?: string[];
}

export interface HostThemes {
  activeId?: string;
  themes: InstalledTheme[];
  installed: InstalledTheme[];
  failed: FailedThemeEntry[];
  failedPlugins: FailedPluginTheme[];
}

export interface CatalogTheme {
  id: string;
  name: string;
  author?: string;
  description?: string;
  version?: string;
  downloads?: number;
  tags: string[];
  light: Record<string, string>;
  dark: Record<string, string>;
  installed?: boolean;
  updateAvailable?: boolean;
}

export interface ThemeCatalogState {
  themes: CatalogTheme[];
  updatedAt?: number;
  offline?: boolean;
  error?: string;
}

export interface ThemeInstallResponse {
  ok: boolean;
  status?: 'installed' | 'conflict' | 'failed' | 'cancelled';
  id?: string;
  ignored?: string[];
  show?: boolean;
  theme?: InstalledTheme;
  conflict?: boolean;
  conflictToken?: string;
  existingName?: string;
  error?: string;
  file?: string;
  fileError?: ThemeFileError;
  marketplaceErrorCode?: string;
}

export interface ThemeAssetPayload {
  mimeType: string;
  dataBase64: string;
}

export interface ThemeAssetRef {
  asset: string;
  kinds: ThemeAssetKind[];
  path: string;
  line: number;
}

export interface ThemePackageFile {
  path: string;
  data: Uint8Array;
}

export interface CheckedThemePackage {
  theme: ThemeManifest;
  ignored: string[];
  format: 1 | 2;
  manifestText: string;
  cssText: string | null;
  assets: Record<string, ThemeAssetKind>;
  files: ThemePackageFile[];
}

export interface ThemeFileParseOk {
  ok: true;
  theme: ThemeManifest;
  ignored: string[];
  assetRefs: ThemeAssetRef[];
}

export interface ThemeFileParseFail {
  ok: false;
  error: ThemeFileError;
}

export type ThemeFileParseResult = ThemeFileParseOk | ThemeFileParseFail;

export interface ThemePackageValidationOk {
  ok: true;
  pkg: CheckedThemePackage;
}

export interface ThemePackageValidationFail {
  ok: false;
  error: ThemeFileError;
}

export type ThemePackageValidationResult = ThemePackageValidationOk | ThemePackageValidationFail;

export interface ThemeFallbackRule {
  token: string;
  fallback: string;
}

/** Ordered token inheritance table aligned with Kettu v0.1.67 themes.ts. */
export const KETTU_THEME_FALLBACKS: ThemeFallbackRule[] = [
  { token: 'primary-to', fallback: 'primary-from' },
  { token: 'primary-hover-from', fallback: 'primary-from' },
  { token: 'primary-hover-to', fallback: 'primary-to' },
  { token: 'primary-foreground', fallback: 'bg-surface' },
  { token: 'bg-raised', fallback: 'bg-surface' },
  { token: 'track', fallback: 'border-default' },
  { token: 'control-on', fallback: 'attention' },
  { token: 'switch-on', fallback: 'control-on' },
  { token: 'send', fallback: 'control-on' },
  { token: 'code-success', fallback: 'success' },
  { token: 'code-danger', fallback: 'danger' },
  { token: 'code-inline', fallback: 'text-primary' },
  { token: 'message-user-bg', fallback: 'bg-hover' },
  { token: 'message-user-fg', fallback: 'text-primary' },
  { token: 'message-agent-fg', fallback: 'text-primary' },
  { token: 'link-underline-color', fallback: 'border-strong' },
  { token: 'link-underline-hover-color', fallback: 'link-hover' },
  { token: 'code-block-header-fg', fallback: 'text-secondary' },
  { token: 'composer-bg', fallback: 'bg-surface' },
  { token: 'composer-tray-bg', fallback: 'bg-subtle' },
  { token: 'composer-border', fallback: 'border-subtle' },
  { token: 'composer-fg', fallback: 'text-primary' },
  { token: 'composer-send-bg', fallback: 'primary-from' },
  { token: 'composer-send-fg', fallback: 'primary-foreground' },
  { token: 'sidebar-item-fg', fallback: 'text-secondary' },
  { token: 'sidebar-item-hover-bg', fallback: 'bg-hover' },
  { token: 'sidebar-item-hover-fg', fallback: 'text-primary' },
  { token: 'sidebar-item-active-bg', fallback: 'bg-selected' },
  { token: 'sidebar-item-active-fg', fallback: 'text-primary' },
  { token: 'sidebar-group-fg', fallback: 'text-disabled' },
  { token: 'tab-track-bg', fallback: 'bg-hover' },
  { token: 'tab-fg', fallback: 'text-secondary' },
  { token: 'tab-hover-bg', fallback: 'bg-hover' },
  { token: 'tab-hover-fg', fallback: 'text-primary' },
  { token: 'tab-active-bg', fallback: 'bg-app' },
  { token: 'tab-active-fg', fallback: 'text-primary' },
  { token: 'tab-indicator', fallback: 'text-primary' },
  { token: 'button-secondary-bg', fallback: 'bg-subtle' },
  { token: 'button-secondary-fg', fallback: 'text-primary' },
  { token: 'button-secondary-hover-bg', fallback: 'bg-hover' },
  { token: 'button-outline-bg', fallback: 'bg-surface' },
  { token: 'button-outline-fg', fallback: 'text-primary' },
  { token: 'button-outline-border', fallback: 'border-default' },
  { token: 'button-ghost-fg', fallback: 'text-secondary' },
  { token: 'button-ghost-hover-bg', fallback: 'bg-hover' },
  { token: 'button-destructive-bg', fallback: 'danger' },
  { token: 'button-destructive-fg', fallback: 'bg-surface' },
  { token: 'switch-off', fallback: 'track' },
  { token: 'scrollbar-thumb-hover', fallback: 'scrollbar-thumb' },
  { token: 'subagent-bg', fallback: 'bg-surface' },
  { token: 'subagent-border', fallback: 'border-subtle' },
  { token: 'subagent-done', fallback: 'success' },
  { token: 'subagent-done-border', fallback: 'border-subtle' },
  { token: 'subagent-stopped', fallback: 'text-tertiary' },
  { token: 'subagent-stopped-border', fallback: 'border-subtle' },
  { token: 'subagent-failed', fallback: 'danger' },
  { token: 'subagent-failed-border', fallback: 'border-subtle' },
  { token: 'status-dot-running', fallback: 'control-on' },
  { token: 'status-dot-active', fallback: 'send' },
  { token: 'status-dot-waiting', fallback: 'attention-dot' },
  { token: 'status-dot-done', fallback: 'success' },
  { token: 'status-dot-error', fallback: 'danger' },
  { token: 'status-dot-warning', fallback: 'warning' },
  { token: 'status-dot-idle', fallback: 'border-strong' },
  { token: 'status-dot-live', fallback: 'success' },
  { token: 'status-dot-unread', fallback: 'control-on' },
];

export interface ResolvedThemeRadii {
  hasCustomRadius: boolean;
  card: number;
  banner: number;
  control: number;
  pill: number;
  codeBlock: number;
  composerCard: number;
  composerTray: number;
  messageUser: number;
  tile: number;
  modal: number;
}

export const BUILTIN_THEME_RADII: ResolvedThemeRadii = {
  hasCustomRadius: false,
  card: 18,
  banner: 14,
  control: 12,
  pill: 999,
  codeBlock: 12,
  composerCard: 18,
  composerTray: 24,
  messageUser: 18,
  tile: 11,
  modal: 20,
};

export interface ResolvedThemeFontChoice {
  kind: 'builtin' | 'system' | 'bundled' | 'custom';
  familyName: string;
  assetPaths: string[];
}

export interface ResolvedThemeFonts {
  ui: ResolvedThemeFontChoice;
  prose: ResolvedThemeFontChoice;
  code: ResolvedThemeFontChoice;
  heading: ResolvedThemeFontChoice;
}

export interface ResolvedThemeBackground {
  assetPath: string;
  fit: ThemeBackgroundFit;
  position: string;
  opacity: number;
  blur: number;
  overlay: ThemeColorRGBA | null;
  overlayOpacity: number;
  staticOnly: boolean;
}

export interface ResolvedThemeBackgrounds {
  window?: ResolvedThemeBackground;
  sidebar?: ResolvedThemeBackground;
  thread?: ResolvedThemeBackground;
  composer?: ResolvedThemeBackground;
}

export interface ResolvedThemeTerminalPalette {
  background: string;
  foreground: string;
  cursor: string;
  selection: string;
  ansi: string[];
}

export interface ResolvedThemeSyntaxPalette {
  keyword: string;
  string: string;
  number: string;
  functionName: string;
  type: string;
  comment: string;
}

export interface ResolvedTheme {
  themeId: string;
  pinnedMode: ThemeMode | null;
  colors: Record<string, ThemeColorRGBA>;
  radii: ResolvedThemeRadii;
  fonts: ResolvedThemeFonts;
  backgrounds: ResolvedThemeBackgrounds;
  sounds: Record<string, string>;
  ignoredDesktopParts: string[];
}

export interface ThemeColorModePolicy {
  userPreference: ThemeColorModePreference;
  pinnedMode: ThemeMode | null;
  effectiveOverride: ThemeMode | null;
  isPinned: boolean;
}

export interface ThemeSelectionRecord {
  selectedId: string;
  sourceHostId?: string;
  sourceHostName?: string;
  updatedAt: number;
}

export interface ThemeAssetClassification {
  ok: boolean;
  kind?: ThemeAssetKind;
  ext?: string;
  code?: 'disallowed-file' | 'invalid-font';
}

const WINDOWS_RESERVED: Set<string> = new Set<string>([
  'con', 'prn', 'aux', 'nul',
  'com1', 'com2', 'com3', 'com4', 'com5', 'com6', 'com7', 'com8', 'com9',
  'lpt1', 'lpt2', 'lpt3', 'lpt4', 'lpt5', 'lpt6', 'lpt7', 'lpt8', 'lpt9',
]);

const IMAGE_EXTENSIONS: Set<string> = new Set<string>(['.png', '.jpg', '.jpeg', '.webp', '.gif', '.avif']);
const VIDEO_EXTENSIONS: Set<string> = new Set<string>(['.mp4', '.webm']);
const FONT_EXTENSIONS: Set<string> = new Set<string>(['.woff2', '.ttf', '.otf']);
const HARMONY_FONT_EXTENSIONS: Set<string> = new Set<string>(['.ttf', '.otf']);
const DISALLOWED_FONT_EXTENSIONS: Set<string> = new Set<string>(['.woff', '.eot', '.ttc', '.dfont']);
const AUDIO_EXTENSIONS: Set<string> = new Set<string>(['.wav', '.mp3', '.ogg', '.m4a', '.flac']);

const POSITION_KEYWORDS: Set<string> = new Set<string>([
  'center', 'top', 'bottom', 'left', 'right',
  'top left', 'top right', 'bottom left', 'bottom right',
  'left top', 'right top', 'left bottom', 'right bottom',
]);

const TOP_KEYS_V1: Set<string> = new Set<string>([
  'kettuTheme', 'name', 'author', 'version', 'fonts', 'light', 'dark',
]);
const TOP_KEYS_V2: Set<string> = new Set<string>([
  'kettuTheme', 'name', 'author', 'version', 'license', 'description', 'preview',
  'fonts', 'tokens', 'backgrounds', 'window', 'icons', 'sounds', 'light', 'dark',
]);
const VARIANT_KEYS_V1: Set<string> = new Set<string>(['colors', 'code']);
const VARIANT_KEYS_V2: Set<string> = new Set<string>([
  'colors', 'tokens', 'code', 'backgrounds', 'window', 'icons',
]);
const BG_KEYS: Set<string> = new Set<string>([
  'src', 'fit', 'position', 'overlay', 'overlayOpacity', 'blur', 'opacity',
]);
const WINDOW_KEYS: Set<string> = new Set<string>(['material', 'opacity']);
const ICON_KEYS: Set<string> = new Set<string>(['app', 'tray', 'ui', 'files', 'folders']);
const FONT_FACE_KEYS: Set<string> = new Set<string>(['family', 'src', 'weight', 'style']);

const MAX_NAME: number = 64;
const MAX_AUTHOR: number = 100;
const MAX_VERSION: number = 32;
const MAX_LICENSE: number = 64;
const MAX_DESCRIPTION: number = 280;
const MAX_COLOR: number = 100;
const MAX_GRADIENT: number = 512;
const MAX_SHADOW: number = 512;
const MAX_SLUG: number = 48;
const MAX_IGNORED: number = 50;
const MAX_FONT_FACES: number = 16;
const MAX_ICON_MAP: number = 256;

const SEMVER_RE: RegExp = /^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$/;
const THEME_ID_RE: RegExp = /^[a-z0-9][a-z0-9-]{0,63}$/;
const CODE_THEME_RE: RegExp = /^[a-z0-9-]{1,64}$/;
const FONT_FAMILY_RE: RegExp = /^[A-Za-z0-9][A-Za-z0-9 _-]{0,63}$/;
const ICON_KEY_RE: RegExp = /^[A-Za-z0-9._-]{1,64}$/;
const PX_LENGTH_RE: RegExp = /^([+-]?(?:\d+(?:\.\d*)?|\.\d+))px$/i;
const POSITION_PERCENT_RE: RegExp = /^([+-]?(?:\d+(?:\.\d*)?|\.\d+))%\s+([+-]?(?:\d+(?:\.\d*)?|\.\d+))%$/;
const URL_SCHEME_RE: RegExp = /^[a-zA-Z][a-zA-Z0-9+.-]*:/;

// ---------------------------------------------------------------------------
// Path, ID, and asset validation helpers
// ---------------------------------------------------------------------------

export function isThemeToken(name: string): boolean {
  return THEME_TOKEN_SET.has(name);
}

export function isThemeBackgroundToken(name: string): boolean {
  return THEME_BACKGROUND_TOKEN_SET.has(name);
}

export function isValidThemeId(id: string): boolean {
  return THEME_ID_RE.test(id);
}

export function themeSlug(name: string): string {
  const lower = name.toLowerCase();
  let out = '';
  let lastDash = false;
  for (let i = 0; i < lower.length; i++) {
    const code = lower.charCodeAt(i);
    const isAlphaNum = (code >= 97 && code <= 122) || (code >= 48 && code <= 57);
    if (isAlphaNum) {
      out += lower.charAt(i);
      lastDash = false;
    } else if (out.length > 0 && !lastDash) {
      out += '-';
      lastDash = true;
    }
  }
  while (out.endsWith('-')) out = out.slice(0, out.length - 1);
  if (out.length > MAX_SLUG) {
    out = out.slice(0, MAX_SLUG);
    while (out.endsWith('-')) out = out.slice(0, out.length - 1);
  }
  return out;
}

function hasControlChar(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if (c <= 0x1f || c === 0x7f) return true;
  }
  return false;
}

export function safeThemePackagePath(file: string): boolean {
  if (file.length === 0 || file.length > 512) return false;
  if (hasControlChar(file)) return false;
  for (let i = 0; i < file.length; i++) {
    const ch = file.charAt(i);
    if (ch === '\\' || ch === ':' || ch === '*' || ch === '?' || ch === '"' || ch === '<' || ch === '>' || ch === '|') {
      return false;
    }
  }
  const parts = file.split('/');
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part.length === 0 || part === '.' || part === '..') return false;
    if (part.endsWith('.') || part.endsWith(' ')) return false;
    const dot = part.indexOf('.');
    const stem = (dot >= 0 ? part.slice(0, dot) : part).toLowerCase();
    if (WINDOWS_RESERVED.has(stem)) return false;
  }
  return true;
}

export function normalizeThemeAssetPath(raw: string): string | null {
  const trimmed = raw.trim();
  if (trimmed.length === 0) return null;
  if (URL_SCHEME_RE.test(trimmed)) return null;
  if (trimmed.startsWith('//') || trimmed.startsWith('/') || trimmed.startsWith('\\')) return null;
  if (trimmed.includes('?') || trimmed.includes('#') || trimmed.includes('\\')) return null;
  const withoutDot = trimmed.startsWith('./') ? trimmed.slice(2) : trimmed;
  if (!withoutDot.startsWith('assets/')) return null;
  return safeThemePackagePath(withoutDot) ? withoutDot : null;
}

export function themeAssetExtension(filePath: string): string {
  const slash = filePath.lastIndexOf('/');
  const name = slash >= 0 ? filePath.slice(slash + 1) : filePath;
  const dot = name.lastIndexOf('.');
  return dot > 0 ? name.slice(dot).toLowerCase() : '';
}

export function classifyThemeAsset(filePath: string): ThemeAssetClassification {
  const ext = themeAssetExtension(filePath);
  if (DISALLOWED_FONT_EXTENSIONS.has(ext)) {
    return { ok: false, code: 'invalid-font' };
  }
  if (IMAGE_EXTENSIONS.has(ext)) return { ok: true, kind: 'image', ext };
  if (ext === '.svg') return { ok: true, kind: 'svg', ext };
  if (VIDEO_EXTENSIONS.has(ext)) return { ok: true, kind: 'video', ext };
  if (FONT_EXTENSIONS.has(ext)) return { ok: true, kind: 'font', ext };
  if (AUDIO_EXTENSIONS.has(ext)) return { ok: true, kind: 'audio', ext };
  if (ext === '.json') return { ok: true, kind: 'code', ext };
  return { ok: false, code: 'disallowed-file' };
}

export function isHarmonyRegisterableFont(assetPath: string): boolean {
  return HARMONY_FONT_EXTENSIONS.has(themeAssetExtension(assetPath));
}

export function isSupportedBackgroundImage(assetPath: string): boolean {
  return IMAGE_EXTENSIONS.has(themeAssetExtension(assetPath));
}

export function isHarmonyPlayableAudio(assetPath: string): boolean {
  return AUDIO_EXTENSIONS.has(themeAssetExtension(assetPath));
}

export function themeAssetMaxBytes(kind: ThemeAssetKind): number {
  if (kind === 'image') return THEME_MAX_IMAGE_BYTES;
  if (kind === 'svg') return THEME_MAX_SVG_BYTES;
  if (kind === 'video') return THEME_MAX_VIDEO_BYTES;
  if (kind === 'font') return THEME_MAX_FONT_BYTES;
  if (kind === 'audio') return THEME_MAX_AUDIO_BYTES;
  return THEME_MAX_CODE_BYTES;
}

function asciiAt(data: Uint8Array, offset: number, text: string): boolean {
  if (offset + text.length > data.byteLength) return false;
  for (let i = 0; i < text.length; i++) {
    if (data[offset + i] !== text.charCodeAt(i)) return false;
  }
  return true;
}

function prefixBytes(data: Uint8Array, offset: number, expected: ReadonlyArray<number>): boolean {
  if (offset + expected.length > data.byteLength) return false;
  for (let i = 0; i < expected.length; i++) {
    if (data[offset + i] !== expected[i]) return false;
  }
  return true;
}

function hasAvifBrand(data: Uint8Array): boolean {
  if (data.byteLength < 12 || !asciiAt(data, 4, 'ftyp')) return false;
  const rawBox = ((data[0] << 24) | (data[1] << 16) | (data[2] << 8) | data[3]) >>> 0;
  const boxSize = Math.min(data.byteLength, rawBox);
  if (boxSize < 12) return false;
  if (asciiAt(data, 8, 'avif') || asciiAt(data, 8, 'avis')) return true;
  for (let i = 16; i + 4 <= boxSize; i += 4) {
    if (asciiAt(data, i, 'avif') || asciiAt(data, i, 'avis')) return true;
  }
  return false;
}

/** Validates magic bytes for raster images, fonts, audio, video, SVG, and JSON code themes. */
export function validThemeAssetMagic(kind: ThemeAssetKind, ext: string, data: Uint8Array): boolean {
  if (data.byteLength === 0) return false;
  if (kind === 'image') {
    if (ext === '.png') {
      return data.byteLength >= 24 && prefixBytes(data, 0, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    }
    if (ext === '.jpg' || ext === '.jpeg') {
      return data.byteLength >= 4 && prefixBytes(data, 0, [0xff, 0xd8, 0xff]);
    }
    if (ext === '.gif') {
      return data.byteLength >= 6 && (asciiAt(data, 0, 'GIF87a') || asciiAt(data, 0, 'GIF89a'));
    }
    if (ext === '.webp') {
      return data.byteLength >= 12 && asciiAt(data, 0, 'RIFF') && asciiAt(data, 8, 'WEBP');
    }
    if (ext === '.avif') {
      return hasAvifBrand(data);
    }
    return false;
  }
  if (kind === 'font') {
    if (ext === '.woff2') {
      return data.byteLength >= 4 && asciiAt(data, 0, 'wOF2');
    }
    if (ext === '.ttf') {
      return data.byteLength >= 4 && (
        prefixBytes(data, 0, [0x00, 0x01, 0x00, 0x00]) ||
        asciiAt(data, 0, 'true')
      );
    }
    if (ext === '.otf') {
      return data.byteLength >= 4 && asciiAt(data, 0, 'OTTO');
    }
    return false;
  }
  if (kind === 'audio') {
    if (ext === '.wav') {
      return data.byteLength >= 12 && asciiAt(data, 0, 'RIFF') && asciiAt(data, 8, 'WAVE');
    }
    if (ext === '.mp3') {
      return data.byteLength >= 3 && (
        asciiAt(data, 0, 'ID3') ||
        (data[0] === 0xff && (data[1] & 0xe0) === 0xe0)
      );
    }
    if (ext === '.ogg') {
      return data.byteLength >= 4 && asciiAt(data, 0, 'OggS');
    }
    if (ext === '.flac') {
      return data.byteLength >= 4 && asciiAt(data, 0, 'fLaC');
    }
    if (ext === '.m4a') {
      return data.byteLength >= 12 && asciiAt(data, 4, 'ftyp');
    }
    return false;
  }
  if (kind === 'video') {
    if (ext === '.mp4') {
      return data.byteLength >= 12 && asciiAt(data, 4, 'ftyp');
    }
    if (ext === '.webm') {
      return data.byteLength >= 4 && prefixBytes(data, 0, [0x1a, 0x45, 0xdf, 0xa3]);
    }
    return false;
  }
  if (kind === 'svg') {
    try {
      const text = utf8Decode(data).toLowerCase();
      return text.includes('<svg') && !text.includes('<script') && !text.includes('javascript:');
    } catch {
      return false;
    }
  }
  if (kind === 'code') {
    try {
      const parsed = JSON.parse(stripJsonComments(utf8Decode(data))) as Object;
      return typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed);
    } catch {
      return false;
    }
  }
  return false;
}

// ---------------------------------------------------------------------------
// Color, gradient, and fallback resolution
// ---------------------------------------------------------------------------

function clampUnit(v: number): number {
  if (!Number.isFinite(v)) return 0;
  if (v < 0) return 0;
  if (v > 1) return 1;
  return v;
}

function clampByte(v: number): number {
  if (!Number.isFinite(v)) return 0;
  const r = Math.round(v);
  if (r < 0) return 0;
  if (r > 255) return 255;
  return r;
}

function clampRange(v: number, min: number, max: number): number {
  if (!Number.isFinite(v)) return min;
  if (v < min) return min;
  if (v > max) return max;
  return v;
}

function parseCssAlpha(raw: string | undefined): number {
  if (raw === undefined) return 1;
  const t = raw.trim();
  if (t.length === 0) return 1;
  if (t.endsWith('%')) {
    const pct = Number(t.slice(0, t.length - 1));
    return Number.isFinite(pct) ? clampUnit(pct / 100) : 1;
  }
  const n = Number(t);
  return Number.isFinite(n) ? clampUnit(n) : 1;
}

function parseRgbChannel(raw: string): number | undefined {
  const t = raw.trim();
  if (t.length === 0) return undefined;
  if (t === 'none') return 0;
  if (t.endsWith('%')) {
    const pct = Number(t.slice(0, t.length - 1));
    if (!Number.isFinite(pct)) return undefined;
    return clampByte((pct / 100) * 255);
  }
  const n = Number(t);
  if (!Number.isFinite(n)) return undefined;
  return clampByte(n);
}

function parseCssAngleDeg(raw: string): number | undefined {
  const t = raw.trim().toLowerCase();
  if (t.length === 0) return undefined;
  if (t === 'none') return 0;
  if (t.endsWith('deg')) {
    const n = Number(t.slice(0, t.length - 3));
    return Number.isFinite(n) ? n : undefined;
  }
  if (t.endsWith('turn')) {
    const n = Number(t.slice(0, t.length - 4));
    return Number.isFinite(n) ? n * 360 : undefined;
  }
  if (t.endsWith('rad')) {
    const n = Number(t.slice(0, t.length - 3));
    return Number.isFinite(n) ? (n * 180) / Math.PI : undefined;
  }
  if (t.endsWith('grad')) {
    const n = Number(t.slice(0, t.length - 4));
    return Number.isFinite(n) ? n * 0.9 : undefined;
  }
  const n = Number(t);
  return Number.isFinite(n) ? n : undefined;
}

function parsePercentOrUnit(raw: string, unitMax: number): number | undefined {
  const t = raw.trim();
  if (t.length === 0) return undefined;
  if (t === 'none') return 0;
  if (t.endsWith('%')) {
    const n = Number(t.slice(0, t.length - 1));
    return Number.isFinite(n) ? (n / 100) * unitMax : undefined;
  }
  const n = Number(t);
  return Number.isFinite(n) ? n : undefined;
}

function linearSrgbToByte(c: number): number {
  const clamped = clampUnit(c);
  const gamma = clamped <= 0.0031308
    ? 12.92 * clamped
    : 1.055 * Math.pow(clamped, 1 / 2.4) - 0.055;
  return clampByte(gamma * 255);
}

function oklabToRgba(L: number, a: number, b: number, alpha: number): ThemeColorRGBA {
  const lPrime = L + 0.3963377774 * a + 0.2158037573 * b;
  const mPrime = L - 0.1055613458 * a - 0.0638541728 * b;
  const sPrime = L - 0.0894841775 * a - 1.2914855480 * b;
  const l = lPrime * lPrime * lPrime;
  const m = mPrime * mPrime * mPrime;
  const s = sPrime * sPrime * sPrime;
  const rLin = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s;
  const gLin = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s;
  const bLin = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;
  return {
    r: linearSrgbToByte(rLin),
    g: linearSrgbToByte(gLin),
    b: linearSrgbToByte(bLin),
    a: clampUnit(alpha),
  };
}

interface SplitCssArgs {
  parts: string[];
  alpha?: string;
}

function splitCssFnArgs(inner: string): SplitCssArgs {
  const slashIdx = inner.indexOf('/');
  const mainPart = slashIdx >= 0 ? inner.slice(0, slashIdx).trim() : inner.trim();
  const alphaPart = slashIdx >= 0 ? inner.slice(slashIdx + 1).trim() : undefined;
  const rawTokens = mainPart.includes(',')
    ? mainPart.split(',')
    : mainPart.split(/\s+/);
  const parts: string[] = [];
  for (let i = 0; i < rawTokens.length; i++) {
    const tok = rawTokens[i].trim();
    if (tok.length > 0) parts.push(tok);
  }
  if (alphaPart !== undefined) {
    return { parts, alpha: alphaPart };
  }
  if (parts.length === 4) {
    return { parts: parts.slice(0, 3), alpha: parts[3] };
  }
  return { parts };
}

/**
 * Parses a CSS color value (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()`, `rgba()`,
 * `hsl()`, `hsla()`, `oklch()`, `oklab()`, `transparent`) into RGBA channels.
 */
export function parseThemeColorRgba(raw: string): ThemeColorRGBA | undefined {
  const trimmed = raw.trim().toLowerCase();
  if (trimmed.length === 0 || trimmed.length > MAX_COLOR) return undefined;
  if (trimmed === 'transparent') {
    return { r: 0, g: 0, b: 0, a: 0 };
  }
  if (trimmed.startsWith('#')) {
    const hex = trimmed.slice(1);
    if (!/^[0-9a-f]+$/.test(hex)) return undefined;
    if (hex.length === 3 || hex.length === 4) {
      const r = parseInt(hex[0] + hex[0], 16);
      const g = parseInt(hex[1] + hex[1], 16);
      const b = parseInt(hex[2] + hex[2], 16);
      const a = hex.length === 4 ? parseInt(hex[3] + hex[3], 16) / 255 : 1;
      return { r, g, b, a };
    }
    if (hex.length === 6 || hex.length === 8) {
      const r = parseInt(hex.slice(0, 2), 16);
      const g = parseInt(hex.slice(2, 4), 16);
      const b = parseInt(hex.slice(4, 6), 16);
      const a = hex.length === 8 ? parseInt(hex.slice(6, 8), 16) / 255 : 1;
      return { r, g, b, a };
    }
    return undefined;
  }

  const fnMatch = /^([a-z]+)\((.+)\)$/.exec(trimmed);
  if (fnMatch === null) return undefined;
  const fnName = fnMatch[1];
  const split = splitCssFnArgs(fnMatch[2]);
  if (split.parts.length !== 3) return undefined;
  const alpha = parseCssAlpha(split.alpha);

  if (fnName === 'rgb' || fnName === 'rgba') {
    const r = parseRgbChannel(split.parts[0]);
    const g = parseRgbChannel(split.parts[1]);
    const b = parseRgbChannel(split.parts[2]);
    if (r === undefined || g === undefined || b === undefined) return undefined;
    return { r, g, b, a: alpha };
  }

  if (fnName === 'hsl' || fnName === 'hsla') {
    const hRaw = parseCssAngleDeg(split.parts[0]);
    const sRaw = parsePercentOrUnit(split.parts[1], 1);
    const lRaw = parsePercentOrUnit(split.parts[2], 1);
    if (hRaw === undefined || sRaw === undefined || lRaw === undefined) return undefined;
    const h = ((hRaw % 360) + 360) % 360;
    const s = clampUnit(sRaw > 1 ? sRaw / 100 : sRaw);
    const l = clampUnit(lRaw > 1 ? lRaw / 100 : lRaw);
    const c = (1 - Math.abs(2 * l - 1)) * s;
    const x = c * (1 - Math.abs(((h / 60) % 2) - 1));
    const m = l - c / 2;
    let rp = 0;
    let gp = 0;
    let bp = 0;
    if (h < 60) { rp = c; gp = x; }
    else if (h < 120) { rp = x; gp = c; }
    else if (h < 180) { gp = c; bp = x; }
    else if (h < 240) { gp = x; bp = c; }
    else if (h < 300) { rp = x; bp = c; }
    else { rp = c; bp = x; }
    return {
      r: clampByte((rp + m) * 255),
      g: clampByte((gp + m) * 255),
      b: clampByte((bp + m) * 255),
      a: alpha,
    };
  }

  if (fnName === 'oklab') {
    const L = parsePercentOrUnit(split.parts[0], 1);
    const a = parsePercentOrUnit(split.parts[1], 0.4);
    const b = parsePercentOrUnit(split.parts[2], 0.4);
    if (L === undefined || a === undefined || b === undefined) return undefined;
    return oklabToRgba(L, a, b, alpha);
  }

  if (fnName === 'oklch') {
    const L = parsePercentOrUnit(split.parts[0], 1);
    const C = parsePercentOrUnit(split.parts[1], 0.4);
    const H = parseCssAngleDeg(split.parts[2]);
    if (L === undefined || C === undefined || H === undefined) return undefined;
    const hRad = (H * Math.PI) / 180;
    const a = C * Math.cos(hRad);
    const b = C * Math.sin(hRad);
    return oklabToRgba(L, a, b, alpha);
  }

  return undefined;
}

function splitTopLevelCommas(input: string): string[] | null {
  const parts: string[] = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < input.length; i++) {
    const ch = input.charAt(i);
    if (ch === '(') {
      depth++;
      if (depth > 1) return null;
    } else if (ch === ')') {
      depth--;
      if (depth < 0) return null;
    } else if (ch === ',' && depth === 0) {
      parts.push(input.slice(start, i).trim());
      start = i + 1;
    }
  }
  if (depth !== 0) return null;
  parts.push(input.slice(start).trim());
  return parts;
}

function splitTopLevelSpaces(input: string): string[] | null {
  const tokens: string[] = [];
  let depth = 0;
  let start = -1;
  for (let i = 0; i < input.length; i++) {
    const ch = input.charAt(i);
    if (ch === '(') {
      if (start < 0) start = i;
      depth++;
      if (depth > 1) return null;
    } else if (ch === ')') {
      depth--;
      if (depth < 0) return null;
    } else if (/\s/.test(ch) && depth === 0) {
      if (start >= 0) {
        tokens.push(input.slice(start, i));
        start = -1;
      }
    } else if (start < 0) {
      start = i;
    }
  }
  if (depth !== 0) return null;
  if (start >= 0) tokens.push(input.slice(start));
  return tokens;
}

function isValidAngleToken(raw: string): boolean {
  const lower = raw.toLowerCase();
  if (lower === '0') return true;
  const units: ReadonlyArray<string> = ['deg', 'rad', 'grad', 'turn'];
  for (let i = 0; i < units.length; i++) {
    const u = units[i];
    if (lower.endsWith(u)) {
      const n = Number(lower.slice(0, lower.length - u.length));
      return Number.isFinite(n);
    }
  }
  return false;
}

function isValidStopPosition(raw: string, conic: boolean): boolean {
  const lower = raw.toLowerCase();
  if (lower === '0') return true;
  if (lower.endsWith('%')) {
    const n = Number(lower.slice(0, lower.length - 1));
    return Number.isFinite(n);
  }
  if (conic) {
    return isValidAngleToken(lower);
  }
  const units: ReadonlyArray<string> = ['px', 'em', 'rem'];
  for (let i = 0; i < units.length; i++) {
    const u = units[i];
    if (lower.endsWith(u)) {
      const n = Number(lower.slice(0, lower.length - u.length));
      return Number.isFinite(n);
    }
  }
  return false;
}

function parseGradientStop(raw: string, conic: boolean): ThemeColorRGBA | undefined {
  const tokens = splitTopLevelSpaces(raw);
  if (tokens === null || tokens.length < 1 || tokens.length > 3) return undefined;
  const color = parseThemeColorRgba(tokens[0]);
  if (color === undefined) return undefined;
  for (let i = 1; i < tokens.length; i++) {
    if (!isValidStopPosition(tokens[i], conic)) return undefined;
  }
  return color;
}

function isValidGradientLead(kind: 'linear' | 'radial' | 'conic', raw: string): boolean {
  const tokens = splitTopLevelSpaces(raw.toLowerCase());
  if (tokens === null || tokens.length === 0) return false;
  const horizontal: Set<string> = new Set<string>(['left', 'right']);
  const vertical: Set<string> = new Set<string>(['top', 'bottom']);
  const radialPos: Set<string> = new Set<string>(['left', 'center', 'right', 'top', 'bottom']);
  const radialShapes: Set<string> = new Set<string>(['circle', 'ellipse']);
  const radialExtents: Set<string> = new Set<string>([
    'closest-side', 'closest-corner', 'farthest-side', 'farthest-corner',
  ]);

  const validAt = (slice: string[]): boolean => {
    if (slice.length < 1 || slice.length > 2) return false;
    for (let i = 0; i < slice.length; i++) {
      if (!radialPos.has(slice[i]) && !isValidStopPosition(slice[i], false)) return false;
    }
    return true;
  };

  if (kind === 'linear') {
    if (tokens.length === 1) return isValidAngleToken(tokens[0]);
    if (tokens[0] !== 'to' || tokens.length > 3) return false;
    if (tokens.length === 2) return horizontal.has(tokens[1]) || vertical.has(tokens[1]);
    return (horizontal.has(tokens[1]) && vertical.has(tokens[2])) ||
      (vertical.has(tokens[1]) && horizontal.has(tokens[2]));
  }
  if (kind === 'radial') {
    const atIdx = tokens.indexOf('at');
    const head = atIdx >= 0 ? tokens.slice(0, atIdx) : tokens;
    if (atIdx >= 0 && !validAt(tokens.slice(atIdx + 1))) return false;
    if (head.length === 0) return atIdx === 0;
    if (head.length > 2) return false;
    let sawShape = false;
    let sawExtent = false;
    for (let i = 0; i < head.length; i++) {
      const tok = head[i];
      if (radialShapes.has(tok) && !sawShape) {
        sawShape = true;
      } else if (radialExtents.has(tok) && !sawExtent) {
        sawExtent = true;
      } else {
        return false;
      }
    }
    return true;
  }
  let idx = 0;
  if (tokens[idx] === 'from') {
    idx++;
    if (idx >= tokens.length || !isValidAngleToken(tokens[idx])) return false;
    idx++;
  }
  if (idx < tokens.length && tokens[idx] === 'at') {
    return validAt(tokens.slice(idx + 1));
  }
  return idx > 0 && idx === tokens.length;
}

interface GradientPrefixSpec {
  prefix: string;
  kind: 'linear' | 'radial' | 'conic';
}

const GRADIENT_PREFIXES: ReadonlyArray<GradientPrefixSpec> = [
  { prefix: 'repeating-linear-gradient(', kind: 'linear' },
  { prefix: 'repeating-radial-gradient(', kind: 'radial' },
  { prefix: 'repeating-conic-gradient(', kind: 'conic' },
  { prefix: 'linear-gradient(', kind: 'linear' },
  { prefix: 'radial-gradient(', kind: 'radial' },
  { prefix: 'conic-gradient(', kind: 'conic' },
];

/** Validates a safe CSS gradient and returns its first valid stop color, or undefined if invalid. */
export function gradientFallbackColor(raw: string): ThemeColorRGBA | undefined {
  const trimmed = raw.trim();
  if (trimmed.length === 0 || trimmed.length > MAX_GRADIENT) return undefined;
  const lower = trimmed.toLowerCase();
  if (
    lower.includes(';') ||
    lower.includes('{') ||
    lower.includes('}') ||
    lower.includes('\\') ||
    lower.includes('/*') ||
    lower.includes('url(') ||
    lower.includes('var(')
  ) {
    return undefined;
  }
  if (!lower.endsWith(')')) return undefined;
  let matched: GradientPrefixSpec | null = null;
  for (let i = 0; i < GRADIENT_PREFIXES.length; i++) {
    if (lower.startsWith(GRADIENT_PREFIXES[i].prefix)) {
      matched = GRADIENT_PREFIXES[i];
      break;
    }
  }
  if (matched === null) return undefined;
  const inner = trimmed.slice(matched.prefix.length, trimmed.length - 1);
  const args = splitTopLevelCommas(inner);
  if (args === null || args.length < 2) return undefined;
  for (let i = 0; i < args.length; i++) {
    if (args[i].length === 0) return undefined;
  }
  const isConic = matched.kind === 'conic';
  let startIndex = 0;
  if (parseGradientStop(args[0], isConic) === undefined) {
    if (!isValidGradientLead(matched.kind, args[0])) return undefined;
    startIndex = 1;
  }
  if (args.length - startIndex < 2) return undefined;
  let firstColor: ThemeColorRGBA | undefined = undefined;
  for (let i = startIndex; i < args.length; i++) {
    const color = parseGradientStop(args[i], isConic);
    if (color === undefined) return undefined;
    if (firstColor === undefined) firstColor = color;
  }
  return firstColor;
}

/** Parses a direct CSS color or extracts the first valid stop from a safe CSS gradient. */
export function parseThemeColorOrGradientFallback(raw: string): ThemeColorRGBA | undefined {
  const direct = parseThemeColorRgba(raw);
  if (direct !== undefined) return direct;
  return gradientFallbackColor(raw);
}

function byteToHex(b: number): string {
  const clamped = clampByte(b);
  const s = clamped.toString(16).toUpperCase();
  return s.length === 1 ? `0${s}` : s;
}

/** Formats an RGBA color as ArkUI hex (`#RRGGBB` when opaque, `#AARRGGBB` when translucent). */
export function rgbaToArkHex(c: ThemeColorRGBA): string {
  const rgb = `${byteToHex(c.r)}${byteToHex(c.g)}${byteToHex(c.b)}`;
  if (c.a >= 0.998) return `#${rgb}`;
  const aa = byteToHex(c.a * 255);
  return `#${aa}${rgb}`;
}

/** Formats an RGBA color multiplied by an extra opacity factor as ArkUI `#AARRGGBB`. */
export function rgbaWithAlphaToArkHex(c: ThemeColorRGBA, alphaFactor: number): string {
  return rgbaToArkHex({ r: c.r, g: c.g, b: c.b, a: clampUnit(c.a * alphaFactor) });
}

function findThemeFallback(token: string): string | undefined {
  for (let i = 0; i < KETTU_THEME_FALLBACKS.length; i++) {
    if (KETTU_THEME_FALLBACKS[i].token === token) {
      return KETTU_THEME_FALLBACKS[i].fallback;
    }
  }
  return undefined;
}

/** Resolves a theme token from a variant's raw token map following Kettu fallback rules. */
export function resolveThemeColorToken(
  tokens: Record<string, string>,
  token: string,
): ThemeColorRGBA | undefined {
  let cursor: string | undefined = token;
  for (let depth = 0; depth < 8 && cursor !== undefined; depth++) {
    const raw = tokens[cursor];
    if (raw !== undefined && raw.trim().length > 0) {
      const parsed = isThemeBackgroundToken(cursor)
        ? parseThemeColorOrGradientFallback(raw)
        : parseThemeColorRgba(raw);
      if (parsed !== undefined) return parsed;
    }
    cursor = findThemeFallback(cursor);
  }
  return undefined;
}

/** Normalizes every known token in a theme variant (plus fallbacks) into ArkUI hex strings. */
export function resolveThemeVariantHexMap(tokens: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  const keys = Object.keys(tokens);
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    const parsed = resolveThemeColorToken(tokens, k);
    if (parsed !== undefined) out[k] = rgbaToArkHex(parsed);
  }
  for (let i = 0; i < KETTU_THEME_FALLBACKS.length; i++) {
    const tok = KETTU_THEME_FALLBACKS[i].token;
    if (out[tok] === undefined) {
      const parsed = resolveThemeColorToken(tokens, tok);
      if (parsed !== undefined) out[tok] = rgbaToArkHex(parsed);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// JSONC stripping & Format 1 / Format 2 manifest parser
// ---------------------------------------------------------------------------

/** Strips `//` line comments, block comments, and trailing commas outside JSON strings. */
export function stripJsonComments(input: string): string {
  let out = '';
  let i = 0;
  let inString = false;
  let escaped = false;
  while (i < input.length) {
    const ch = input.charAt(i);
    if (inString) {
      out += ch;
      if (escaped) {
        escaped = false;
      } else if (ch === '\\') {
        escaped = true;
      } else if (ch === '"') {
        inString = false;
      }
      i++;
      continue;
    }
    if (ch === '"') {
      inString = true;
      out += ch;
      i++;
      continue;
    }
    if (ch === '/' && i + 1 < input.length && input.charAt(i + 1) === '/') {
      i += 2;
      while (i < input.length && input.charAt(i) !== '\n' && input.charAt(i) !== '\r') {
        i++;
      }
      continue;
    }
    if (ch === '/' && i + 1 < input.length && input.charAt(i + 1) === '*') {
      i += 2;
      while (i + 1 < input.length && !(input.charAt(i) === '*' && input.charAt(i + 1) === '/')) {
        if (input.charAt(i) === '\n') out += '\n';
        i++;
      }
      i += 2;
      continue;
    }
    out += ch;
    i++;
  }
  // Remove trailing commas before `}` or `]` outside strings.
  let cleaned = '';
  inString = false;
  escaped = false;
  for (let j = 0; j < out.length; j++) {
    const ch = out.charAt(j);
    if (inString) {
      cleaned += ch;
      if (escaped) {
        escaped = false;
      } else if (ch === '\\') {
        escaped = true;
      } else if (ch === '"') {
        inString = false;
      }
      continue;
    }
    if (ch === '"') {
      inString = true;
      cleaned += ch;
      continue;
    }
    if (ch === ',') {
      let look = j + 1;
      while (look < out.length && /\s/.test(out.charAt(look))) {
        look++;
      }
      if (look < out.length && (out.charAt(look) === '}' || out.charAt(look) === ']')) {
        continue;
      }
    }
    cleaned += ch;
  }
  return cleaned;
}

type WireObj = Record<string, unknown>;

function asRec(v: unknown): WireObj | null {
  return typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as WireObj) : null;
}

function plainText(value: unknown, max: number): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed.length > max || hasControlChar(trimmed)) return null;
  return trimmed;
}

function parseLengthPx(value: unknown): number | null {
  if (typeof value === 'number') return Number.isFinite(value) ? value : null;
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (trimmed === '0') return 0;
  const match = PX_LENGTH_RE.exec(trimmed);
  if (match === null) return null;
  const num = Number(match[1]);
  return Number.isFinite(num) ? num : null;
}

function parseFontWeight(value: unknown): string | null {
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) return null;
    return String(Math.round(clampRange(value, 1, 1000)));
  }
  if (typeof value !== 'string') return null;
  const parts = value.trim().split(/\s+/);
  if (parts.length < 1 || parts.length > 2) return null;
  const nums: number[] = [];
  for (let i = 0; i < parts.length; i++) {
    if (!/^\d{1,4}$/.test(parts[i])) return null;
    nums.push(Math.round(clampRange(Number(parts[i]), 1, 1000)));
  }
  if (nums.length === 2 && nums[0] > nums[1]) {
    return `${nums[1]} ${nums[0]}`;
  }
  return nums.join(' ');
}

function parsePosition(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const normalized = value.trim().toLowerCase().replace(/\s+/g, ' ');
  if (POSITION_KEYWORDS.has(normalized)) return normalized;
  const match = POSITION_PERCENT_RE.exec(normalized);
  if (match === null) return null;
  const x = clampRange(Number(match[1]), 0, 100);
  const y = clampRange(Number(match[2]), 0, 100);
  return `${x}% ${y}%`;
}

function parseThemeShadow(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed.length > MAX_SHADOW) return null;
  if (trimmed.toLowerCase() === 'none') return 'none';
  if (
    trimmed.includes(';') ||
    trimmed.includes('{') ||
    trimmed.includes('}') ||
    trimmed.includes('\\') ||
    trimmed.includes('/*') ||
    trimmed.toLowerCase().includes('url(') ||
    trimmed.toLowerCase().includes('var(')
  ) {
    return null;
  }
  return trimmed;
}

function parseValueTokensSection(
  rawSection: unknown,
  fieldPrefix: string,
  file: string,
  ignoreFn: (path: string) => void,
): { ok: true; tokens: ThemeValueTokenMap } | ThemeFileParseFail {
  const rec = asRec(rawSection);
  if (rec === null) {
    return { ok: false, error: { code: 'invalid-field', path: fieldPrefix, file, line: 1 } };
  }
  const parsed: ThemeValueTokenMap = {};
  const keys = Object.keys(rec);
  for (let i = 0; i < keys.length; i++) {
    const token = keys[i];
    const value = rec[token];
    const fieldPath = `${fieldPrefix}.${token}`;
    const spec = THEME_VALUE_TOKEN_SPECS[token];
    if (spec === undefined) {
      ignoreFn(fieldPath);
      continue;
    }
    if (spec.kind === 'length') {
      const px = parseLengthPx(value);
      if (px === null) {
        return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
      }
      parsed[token] = clampRange(px, spec.min ?? 0, spec.max ?? 9999);
    } else if (spec.kind === 'number') {
      if (typeof value !== 'number' || !Number.isFinite(value)) {
        return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
      }
      parsed[token] = clampRange(value, spec.min ?? 0, spec.max ?? 100);
    } else if (spec.kind === 'enum') {
      if (typeof value !== 'string' || spec.values === undefined || spec.values.indexOf(value) < 0) {
        return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
      }
      parsed[token] = value;
    } else {
      const shadow = parseThemeShadow(value);
      if (shadow === null) {
        return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
      }
      parsed[token] = shadow;
    }
  }
  return { ok: true, tokens: parsed };
}

function parseBackgroundsSection(
  rawSection: unknown,
  fieldPrefix: string,
  file: string,
  ignoreFn: (path: string) => void,
  trackAssetFn: (rawVal: unknown, kinds: ThemeAssetKind[], path: string) => string | null,
): { ok: true; backgrounds: ThemeBackgrounds } | ThemeFileParseFail {
  const rec = asRec(rawSection);
  if (rec === null) {
    return { ok: false, error: { code: 'invalid-field', path: fieldPrefix, file, line: 1 } };
  }
  const out: ThemeBackgrounds = {};
  const keys = Object.keys(rec);
  for (let i = 0; i < keys.length; i++) {
    const region = keys[i];
    const value = rec[region];
    const fieldPath = `${fieldPrefix}.${region}`;
    if (!BACKGROUND_REGIONS_SET.has(region)) {
      ignoreFn(fieldPath);
      continue;
    }
    const bgRec = asRec(value);
    if (bgRec === null) {
      return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
    }
    const bgKeys = Object.keys(bgRec);
    for (let j = 0; j < bgKeys.length; j++) {
      if (!BG_KEYS.has(bgKeys[j])) ignoreFn(`${fieldPath}.${bgKeys[j]}`);
    }
    const src = trackAssetFn(bgRec['src'], ['image', 'svg', 'video'], `${fieldPath}.src`);
    if (src === null) {
      return { ok: false, error: { code: 'invalid-field', path: `${fieldPath}.src`, file, line: 1 } };
    }
    const bg: ThemeBackground = { src };
    if (bgRec['fit'] !== undefined) {
      if (typeof bgRec['fit'] !== 'string' || !BACKGROUND_FITS_SET.has(bgRec['fit'] as string)) {
        return { ok: false, error: { code: 'invalid-field', path: `${fieldPath}.fit`, file, line: 1 } };
      }
      bg.fit = bgRec['fit'] as ThemeBackgroundFit;
    }
    if (bgRec['position'] !== undefined) {
      const pos = parsePosition(bgRec['position']);
      if (pos === null) {
        return { ok: false, error: { code: 'invalid-field', path: `${fieldPath}.position`, file, line: 1 } };
      }
      bg.position = pos;
    }
    if (bgRec['overlay'] !== undefined) {
      const ov = bgRec['overlay'];
      if (typeof ov !== 'string' || parseThemeColorRgba(ov) === undefined) {
        return { ok: false, error: { code: 'invalid-color', path: `${fieldPath}.overlay`, file, line: 1 } };
      }
      bg.overlay = ov.trim();
    }
    if (bgRec['overlayOpacity'] !== undefined) {
      const op = bgRec['overlayOpacity'];
      if (typeof op !== 'number' || !Number.isFinite(op)) {
        return { ok: false, error: { code: 'invalid-field', path: `${fieldPath}.overlayOpacity`, file, line: 1 } };
      }
      bg.overlayOpacity = clampRange(op, 0, 1);
    }
    if (bgRec['blur'] !== undefined) {
      const blurPx = parseLengthPx(bgRec['blur']);
      if (blurPx === null) {
        return { ok: false, error: { code: 'invalid-field', path: `${fieldPath}.blur`, file, line: 1 } };
      }
      bg.blur = clampRange(blurPx, 0, 64);
    }
    if (bgRec['opacity'] !== undefined) {
      const op = bgRec['opacity'];
      if (typeof op !== 'number' || !Number.isFinite(op)) {
        return { ok: false, error: { code: 'invalid-field', path: `${fieldPath}.opacity`, file, line: 1 } };
      }
      bg.opacity = clampRange(op, 0, 1);
    }
    if (region === 'window') out.window = bg;
    else if (region === 'sidebar') out.sidebar = bg;
    else if (region === 'thread') out.thread = bg;
    else if (region === 'composer') out.composer = bg;
  }
  return { ok: true, backgrounds: out };
}

function parseWindowSection(
  rawSection: unknown,
  fieldPrefix: string,
  file: string,
  ignoreFn: (path: string) => void,
): { ok: true; window: ThemeWindowStyle } | ThemeFileParseFail {
  const rec = asRec(rawSection);
  if (rec === null) {
    return { ok: false, error: { code: 'invalid-field', path: fieldPrefix, file, line: 1 } };
  }
  const keys = Object.keys(rec);
  for (let i = 0; i < keys.length; i++) {
    if (!WINDOW_KEYS.has(keys[i])) ignoreFn(`${fieldPrefix}.${keys[i]}`);
  }
  const win: ThemeWindowStyle = {};
  if (rec['material'] !== undefined) {
    if (typeof rec['material'] !== 'string' || !WINDOW_MATERIALS_SET.has(rec['material'] as string)) {
      return { ok: false, error: { code: 'invalid-field', path: `${fieldPrefix}.material`, file, line: 1 } };
    }
    win.material = rec['material'] as string;
  }
  if (rec['opacity'] !== undefined) {
    if (typeof rec['opacity'] !== 'number' || !Number.isFinite(rec['opacity'] as number)) {
      return { ok: false, error: { code: 'invalid-field', path: `${fieldPrefix}.opacity`, file, line: 1 } };
    }
    win.opacity = clampRange(rec['opacity'] as number, 0.2, 1);
  }
  return { ok: true, window: win };
}

function parseIconMapSection(
  rawMap: unknown,
  fieldPath: string,
  file: string,
  trackAssetFn: (rawVal: unknown, kinds: ThemeAssetKind[], path: string) => string | null,
): { ok: true; map: Record<string, string> } | ThemeFileParseFail {
  const rec = asRec(rawMap);
  if (rec === null) {
    return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
  }
  const keys = Object.keys(rec);
  if (keys.length > MAX_ICON_MAP) {
    return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
  }
  const out: Record<string, string> = {};
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i];
    const itemField = `${fieldPath}.${key}`;
    if (!ICON_KEY_RE.test(key)) {
      return { ok: false, error: { code: 'invalid-field', path: itemField, file, line: 1 } };
    }
    const asset = trackAssetFn(rec[key], ['image', 'svg'], itemField);
    if (asset === null) {
      return { ok: false, error: { code: 'invalid-field', path: itemField, file, line: 1 } };
    }
    out[key] = asset;
  }
  return { ok: true, map: out };
}

function parseIconsSection(
  rawSection: unknown,
  fieldPrefix: string,
  file: string,
  ignoreFn: (path: string) => void,
  trackAssetFn: (rawVal: unknown, kinds: ThemeAssetKind[], path: string) => string | null,
): { ok: true; icons: ThemeIcons } | ThemeFileParseFail {
  const rec = asRec(rawSection);
  if (rec === null) {
    return { ok: false, error: { code: 'invalid-field', path: fieldPrefix, file, line: 1 } };
  }
  const keys = Object.keys(rec);
  for (let i = 0; i < keys.length; i++) {
    if (!ICON_KEYS.has(keys[i])) ignoreFn(`${fieldPrefix}.${keys[i]}`);
  }
  const icons: ThemeIcons = {};
  if (rec['app'] !== undefined) {
    const a = trackAssetFn(rec['app'], ['image', 'svg'], `${fieldPrefix}.app`);
    if (a === null) return { ok: false, error: { code: 'invalid-field', path: `${fieldPrefix}.app`, file, line: 1 } };
    icons.app = a;
  }
  if (rec['tray'] !== undefined) {
    const a = trackAssetFn(rec['tray'], ['image', 'svg'], `${fieldPrefix}.tray`);
    if (a === null) return { ok: false, error: { code: 'invalid-field', path: `${fieldPrefix}.tray`, file, line: 1 } };
    icons.tray = a;
  }
  const groups: ReadonlyArray<'ui' | 'files' | 'folders'> = ['ui', 'files', 'folders'];
  for (let i = 0; i < groups.length; i++) {
    const g = groups[i];
    if (rec[g] === undefined) continue;
    const mapRes = parseIconMapSection(rec[g], `${fieldPrefix}.${g}`, file, trackAssetFn);
    if (!mapRes.ok) return { ok: false, error: (mapRes as ThemeFileParseFail).error };
    if (Object.keys(mapRes.map).length > 0) {
      if (g === 'ui') icons.ui = mapRes.map;
      else if (g === 'files') icons.files = mapRes.map;
      else icons.folders = mapRes.map;
    }
  }
  return { ok: true, icons };
}

/**
 * Parses and validates a Kettu format 1 or format 2 `theme.json` manifest (supporting JSONC comments).
 */
export function parseThemeManifestText(text: string, file: string = 'theme.json'): ThemeFileParseResult {
  if (utf8Encode(text).byteLength > KETTU_THEME_MAX_BYTES) {
    return { ok: false, error: { code: 'too-large', file, line: 1 } };
  }
  let parsedRaw: unknown;
  try {
    parsedRaw = JSON.parse(stripJsonComments(text)) as Object;
  } catch {
    return { ok: false, error: { code: 'not-json', file, line: 1 } };
  }
  const raw = asRec(parsedRaw);
  if (raw === null) {
    return { ok: false, error: { code: 'not-theme', file, line: 1 } };
  }

  const formatRaw = raw['kettuTheme'];
  if (typeof formatRaw !== 'number' || !Number.isInteger(formatRaw) || formatRaw < 1) {
    return { ok: false, error: { code: 'not-theme', file, line: 1 } };
  }
  if (formatRaw > THEME_FORMAT) {
    return { ok: false, error: { code: 'newer-format', file, line: 1 } };
  }
  const format: 1 | 2 = formatRaw === 2 ? 2 : 1;
  const isV2 = format === 2;

  const name = plainText(raw['name'], MAX_NAME);
  if (name === null) {
    return { ok: false, error: { code: 'invalid-field', path: 'name', file, line: 1 } };
  }
  if (name.toLowerCase() === KETTU_THEME_BUILTIN_ID) {
    return { ok: false, error: { code: 'reserved-name', file, line: 1 } };
  }

  const ignored: string[] = [];
  const ignoreFn = (path: string): void => {
    if (ignored.length < MAX_IGNORED) ignored.push(path);
  };
  const assetRefs: ThemeAssetRef[] = [];
  const trackAssetFn = (rawVal: unknown, kinds: ThemeAssetKind[], path: string): string | null => {
    if (typeof rawVal !== 'string') return null;
    const normalized = normalizeThemeAssetPath(rawVal);
    if (normalized === null) return null;
    assetRefs.push({ asset: normalized, kinds, path, line: 1 });
    return normalized;
  };

  const allowedTop = isV2 ? TOP_KEYS_V2 : TOP_KEYS_V1;
  const topKeys = Object.keys(raw);
  for (let i = 0; i < topKeys.length; i++) {
    if (!allowedTop.has(topKeys[i])) ignoreFn(topKeys[i]);
  }

  const manifest: ThemeManifest = { format, name };

  if (raw['author'] !== undefined) {
    const author = plainText(raw['author'], MAX_AUTHOR);
    if (author === null) {
      return { ok: false, error: { code: 'invalid-field', path: 'author', file, line: 1 } };
    }
    manifest.author = author;
  }
  if (raw['version'] !== undefined) {
    const version = plainText(raw['version'], MAX_VERSION);
    if (version === null || !SEMVER_RE.test(version)) {
      return { ok: false, error: { code: 'invalid-field', path: 'version', file, line: 1 } };
    }
    manifest.version = version;
  }
  if (isV2) {
    if (raw['license'] !== undefined) {
      const lic = plainText(raw['license'], MAX_LICENSE);
      if (lic === null) {
        return { ok: false, error: { code: 'invalid-field', path: 'license', file, line: 1 } };
      }
      manifest.license = lic;
    }
    if (raw['description'] !== undefined) {
      const desc = plainText(raw['description'], MAX_DESCRIPTION);
      if (desc === null) {
        return { ok: false, error: { code: 'invalid-field', path: 'description', file, line: 1 } };
      }
      manifest.description = desc;
    }
    if (raw['preview'] !== undefined) {
      const prev = trackAssetFn(raw['preview'], ['image', 'svg'], 'preview');
      if (prev === null) {
        return { ok: false, error: { code: 'invalid-field', path: 'preview', file, line: 1 } };
      }
      manifest.preview = prev;
    }
    if (raw['tokens'] !== undefined) {
      const tokRes = parseValueTokensSection(raw['tokens'], 'tokens', file, ignoreFn);
      if (!tokRes.ok) return { ok: false, error: (tokRes as ThemeFileParseFail).error };
      if (Object.keys(tokRes.tokens).length > 0) manifest.tokens = tokRes.tokens;
    }
    if (raw['backgrounds'] !== undefined) {
      const bgRes = parseBackgroundsSection(raw['backgrounds'], 'backgrounds', file, ignoreFn, trackAssetFn);
      if (!bgRes.ok) return { ok: false, error: (bgRes as ThemeFileParseFail).error };
      if (hasAnyBackground(bgRes.backgrounds)) manifest.backgrounds = bgRes.backgrounds;
    }
    if (raw['window'] !== undefined) {
      const winRes = parseWindowSection(raw['window'], 'window', file, ignoreFn);
      if (!winRes.ok) return { ok: false, error: (winRes as ThemeFileParseFail).error };
      if (winRes.window.material !== undefined || winRes.window.opacity !== undefined) {
        manifest.window = winRes.window;
      }
    }
    if (raw['icons'] !== undefined) {
      const iconRes = parseIconsSection(raw['icons'], 'icons', file, ignoreFn, trackAssetFn);
      if (!iconRes.ok) return { ok: false, error: (iconRes as ThemeFileParseFail).error };
      if (hasAnyIcon(iconRes.icons)) manifest.icons = iconRes.icons;
    }
    if (raw['sounds'] !== undefined) {
      const soundsRec = asRec(raw['sounds']);
      if (soundsRec === null) {
        return { ok: false, error: { code: 'invalid-field', path: 'sounds', file, line: 1 } };
      }
      const sounds: ThemeSounds = {};
      const skeys = Object.keys(soundsRec);
      for (let i = 0; i < skeys.length; i++) {
        const scenario = skeys[i];
        const fieldPath = `sounds.${scenario}`;
        if (!SOUND_SCENARIOS_SET.has(scenario)) {
          ignoreFn(fieldPath);
          continue;
        }
        const asset = trackAssetFn(soundsRec[scenario], ['audio'], fieldPath);
        if (asset === null) {
          return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
        }
        sounds[scenario] = asset;
      }
      if (Object.keys(sounds).length > 0) manifest.sounds = sounds;
    }
  }

  const allowedVariantKeys = isV2 ? VARIANT_KEYS_V2 : VARIANT_KEYS_V1;
  for (let m = 0; m < THEME_MODES.length; m++) {
    const mode = THEME_MODES[m];
    const rawVariant = raw[mode];
    if (rawVariant === undefined) {
      if (!isV2) {
        return { ok: false, error: { code: 'missing-variant', variant: mode, file, line: 1 } };
      }
      continue;
    }
    const varRec = asRec(rawVariant);
    if (varRec === null) {
      return { ok: false, error: { code: 'invalid-field', path: mode, file, line: 1 } };
    }
    const vKeys = Object.keys(varRec);
    for (let i = 0; i < vKeys.length; i++) {
      if (!allowedVariantKeys.has(vKeys[i])) ignoreFn(`${mode}.${vKeys[i]}`);
    }
    const variant: ThemeVariant = { colors: {} };
    const rawColors = varRec['colors'] !== undefined ? varRec['colors'] : {};
    const colorsRec = asRec(rawColors);
    if (colorsRec === null) {
      return { ok: false, error: { code: 'invalid-field', path: `${mode}.colors`, file, line: 1 } };
    }
    const cKeys = Object.keys(colorsRec);
    for (let i = 0; i < cKeys.length; i++) {
      const tok = cKeys[i];
      const val = colorsRec[tok];
      const cPath = `${mode}.colors.${tok}`;
      if (!isThemeToken(tok)) {
        ignoreFn(cPath);
        continue;
      }
      if (typeof val !== 'string') {
        return { ok: false, error: { code: 'invalid-color', path: cPath, file, line: 1 } };
      }
      const validColor = val.length <= MAX_COLOR && parseThemeColorRgba(val) !== undefined;
      const validGrad = isV2 && isThemeBackgroundToken(tok) && gradientFallbackColor(val) !== undefined;
      if (!validColor && !validGrad) {
        return { ok: false, error: { code: 'invalid-color', path: cPath, file, line: 1 } };
      }
      variant.colors[tok] = val.trim();
    }
    if (varRec['code'] !== undefined) {
      const code = varRec['code'];
      if (typeof code !== 'string') {
        return { ok: false, error: { code: 'invalid-field', path: `${mode}.code`, file, line: 1 } };
      }
      if (CODE_THEME_RE.test(code)) {
        variant.code = code;
      } else if (isV2 && (code.startsWith('assets/') || code.startsWith('./assets/'))) {
        const asset = trackAssetFn(code, ['code'], `${mode}.code`);
        if (asset === null || !asset.toLowerCase().endsWith('.json')) {
          return { ok: false, error: { code: 'invalid-field', path: `${mode}.code`, file, line: 1 } };
        }
        variant.code = asset;
      } else {
        return { ok: false, error: { code: 'invalid-field', path: `${mode}.code`, file, line: 1 } };
      }
    }
    if (isV2 && varRec['tokens'] !== undefined) {
      const tokRes = parseValueTokensSection(varRec['tokens'], `${mode}.tokens`, file, ignoreFn);
      if (!tokRes.ok) return { ok: false, error: (tokRes as ThemeFileParseFail).error };
      if (Object.keys(tokRes.tokens).length > 0) variant.tokens = tokRes.tokens;
    }
    if (isV2 && varRec['backgrounds'] !== undefined) {
      const bgRes = parseBackgroundsSection(varRec['backgrounds'], `${mode}.backgrounds`, file, ignoreFn, trackAssetFn);
      if (!bgRes.ok) return { ok: false, error: (bgRes as ThemeFileParseFail).error };
      if (hasAnyBackground(bgRes.backgrounds)) variant.backgrounds = bgRes.backgrounds;
    }
    if (isV2 && varRec['window'] !== undefined) {
      const winRes = parseWindowSection(varRec['window'], `${mode}.window`, file, ignoreFn);
      if (!winRes.ok) return { ok: false, error: (winRes as ThemeFileParseFail).error };
      if (winRes.window.material !== undefined || winRes.window.opacity !== undefined) {
        variant.window = winRes.window;
      }
    }
    if (isV2 && varRec['icons'] !== undefined) {
      const iconRes = parseIconsSection(varRec['icons'], `${mode}.icons`, file, ignoreFn, trackAssetFn);
      if (!iconRes.ok) return { ok: false, error: (iconRes as ThemeFileParseFail).error };
      if (hasAnyIcon(iconRes.icons)) variant.icons = iconRes.icons;
    }
    if (mode === 'light') manifest.light = variant;
    else manifest.dark = variant;
  }

  if (raw['fonts'] !== undefined) {
    const fontsRec = asRec(raw['fonts']);
    if (fontsRec === null) {
      return { ok: false, error: { code: 'invalid-field', path: 'fonts', file, line: 1 } };
    }
    const chosen: ThemeFonts = {};
    const customFamilies: Set<string> = new Set<string>();
    if (isV2 && fontsRec['faces'] !== undefined) {
      const rawFaces = fontsRec['faces'];
      if (!Array.isArray(rawFaces) || rawFaces.length > MAX_FONT_FACES) {
        return { ok: false, error: { code: 'invalid-field', path: 'fonts.faces', file, line: 1 } };
      }
      const faces: ThemeFontFace[] = [];
      for (let i = 0; i < rawFaces.length; i++) {
        const entry = asRec(rawFaces[i]);
        const facePath = `fonts.faces[${i}]`;
        if (entry === null) {
          return { ok: false, error: { code: 'invalid-field', path: facePath, file, line: 1 } };
        }
        const ek = Object.keys(entry);
        for (let k = 0; k < ek.length; k++) {
          if (!FONT_FACE_KEYS.has(ek[k])) ignoreFn(`${facePath}.${ek[k]}`);
        }
        const fam = plainText(entry['family'], MAX_NAME);
        if (fam === null || !FONT_FAMILY_RE.test(fam)) {
          return { ok: false, error: { code: 'invalid-field', path: `${facePath}.family`, file, line: 1 } };
        }
        const src = trackAssetFn(entry['src'], ['font'], `${facePath}.src`);
        if (src === null) {
          return { ok: false, error: { code: 'invalid-field', path: `${facePath}.src`, file, line: 1 } };
        }
        const face: ThemeFontFace = { family: fam, src };
        if (entry['weight'] !== undefined) {
          const w = parseFontWeight(entry['weight']);
          if (w === null) {
            return { ok: false, error: { code: 'invalid-field', path: `${facePath}.weight`, file, line: 1 } };
          }
          face.weight = w;
        }
        if (entry['style'] !== undefined) {
          if (typeof entry['style'] !== 'string' || !FONT_STYLES_SET.has(entry['style'] as string)) {
            return { ok: false, error: { code: 'invalid-field', path: `${facePath}.style`, file, line: 1 } };
          }
          face.style = entry['style'] as 'normal' | 'italic' | 'oblique';
        }
        customFamilies.add(fam);
        faces.push(face);
      }
      if (faces.length > 0) chosen.faces = faces;
    }

    const fontKeys = Object.keys(fontsRec);
    for (let i = 0; i < fontKeys.length; i++) {
      const role = fontKeys[i];
      if (role === 'faces') continue;
      const val = fontsRec[role];
      const fieldPath = `fonts.${role}`;
      if (role === 'heading' && isV2) {
        if (typeof val !== 'string' || (THEME_BUNDLED_UI_FONTS.indexOf(val) < 0 && !customFamilies.has(val))) {
          return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
        }
        chosen.heading = val;
        continue;
      }
      if (role !== 'ui' && role !== 'prose' && role !== 'code') {
        ignoreFn(fieldPath);
        continue;
      }
      const allowedBundled = role === 'code' ? THEME_BUNDLED_CODE_FONTS : THEME_BUNDLED_UI_FONTS;
      if (typeof val !== 'string' || (allowedBundled.indexOf(val) < 0 && !(isV2 && customFamilies.has(val)))) {
        return { ok: false, error: { code: 'invalid-field', path: fieldPath, file, line: 1 } };
      }
      if (role === 'ui') chosen.ui = val;
      else if (role === 'prose') chosen.prose = val;
      else chosen.code = val;
    }
    if (
      chosen.ui !== undefined ||
      chosen.prose !== undefined ||
      chosen.code !== undefined ||
      chosen.heading !== undefined ||
      (chosen.faces !== undefined && chosen.faces.length > 0)
    ) {
      manifest.fonts = chosen;
    }
  }

  return { ok: true, theme: manifest, ignored, assetRefs };
}

function hasAnyBackground(bg: ThemeBackgrounds | undefined): boolean {
  if (bg === undefined) return false;
  return bg.window !== undefined || bg.sidebar !== undefined || bg.thread !== undefined || bg.composer !== undefined;
}

function hasAnyIcon(icons: ThemeIcons | undefined): boolean {
  if (icons === undefined) return false;
  return icons.app !== undefined ||
    icons.tray !== undefined ||
    (icons.ui !== undefined && Object.keys(icons.ui).length > 0) ||
    (icons.files !== undefined && Object.keys(icons.files).length > 0) ||
    (icons.folders !== undefined && Object.keys(icons.folders).length > 0);
}

/**
 * Validates a complete format 1 or format 2 theme package (`theme.json`, optional `theme.css`,
 * optional `assets/...`). Desktop-only `theme.css` is allowed cleanly without failing install.
 */
export function validateThemePackageFiles(files: ReadonlyArray<ThemePackageFile>): ThemePackageValidationResult {
  if (files.length === 0) {
    return { ok: false, error: { code: 'not-package', file: 'theme.json', line: 1 } };
  }
  if (files.length > THEME_PACKAGE_MAX_FILES) {
    return { ok: false, error: { code: 'too-large', file: 'theme.json', line: 1 } };
  }

  const ordered = files.slice().sort((a: ThemePackageFile, b: ThemePackageFile): number =>
    a.path < b.path ? -1 : a.path > b.path ? 1 : 0,
  );
  const seen: Set<string> = new Set<string>();
  let totalBytes = 0;
  let manifestFile: ThemePackageFile | null = null;
  let cssFile: ThemePackageFile | null = null;
  const assetFiles: ThemePackageFile[] = [];
  const assetKinds: ThemeAssetKind[] = [];
  const assetExts: string[] = [];

  for (let i = 0; i < ordered.length; i++) {
    const entry = ordered[i];
    if (!safeThemePackagePath(entry.path)) {
      return { ok: false, error: { code: 'unsafe-path', file: entry.path.slice(0, 200), line: 1 } };
    }
    const key = entry.path.toLowerCase();
    if (seen.has(key)) {
      return { ok: false, error: { code: 'unsafe-path', file: entry.path, line: 1 } };
    }
    seen.add(key);

    totalBytes += entry.data.byteLength;
    if (totalBytes > THEME_PACKAGE_MAX_BYTES) {
      return { ok: false, error: { code: 'too-large', file: entry.path, line: 1 } };
    }

    if (entry.path === 'theme.json') {
      if (entry.data.byteLength > KETTU_THEME_MAX_BYTES) {
        return { ok: false, error: { code: 'file-too-large', file: 'theme.json', line: 1 } };
      }
      manifestFile = entry;
      continue;
    }
    if (entry.path === 'theme.css') {
      if (entry.data.byteLength > THEME_MAX_CSS_BYTES) {
        return { ok: false, error: { code: 'file-too-large', file: 'theme.css', line: 1 } };
      }
      cssFile = entry;
      continue;
    }
    if (entry.path.startsWith('assets/')) {
      const classified = classifyThemeAsset(entry.path);
      if (!classified.ok || classified.kind === undefined || classified.ext === undefined) {
        return {
          ok: false,
          error: { code: classified.code ?? 'disallowed-file', file: entry.path, line: 1 },
        };
      }
      assetFiles.push(entry);
      assetKinds.push(classified.kind);
      assetExts.push(classified.ext);
      continue;
    }
    return { ok: false, error: { code: 'disallowed-file', file: entry.path, line: 1 } };
  }

  if (manifestFile === null) {
    return { ok: false, error: { code: 'not-package', file: 'theme.json', line: 1 } };
  }

  let manifestText = '';
  try {
    manifestText = utf8Decode(manifestFile.data);
  } catch {
    return { ok: false, error: { code: 'not-json', file: 'theme.json', line: 1 } };
  }

  const parsed = parseThemeManifestText(manifestText, 'theme.json');
  if (!parsed.ok) return { ok: false, error: (parsed as ThemeFileParseFail).error };

  const format: 1 | 2 = parsed.theme.format;
  if (format === 1) {
    if (cssFile !== null) {
      return { ok: false, error: { code: 'disallowed-file', file: cssFile.path, line: 1 } };
    }
    if (assetFiles.length > 0) {
      return { ok: false, error: { code: 'disallowed-file', file: assetFiles[0].path, line: 1 } };
    }
  }

  const assetsMap: Record<string, ThemeAssetKind> = {};
  for (let i = 0; i < assetFiles.length; i++) {
    const file = assetFiles[i];
    const kind = assetKinds[i];
    const ext = assetExts[i];
    if (file.data.byteLength > themeAssetMaxBytes(kind)) {
      return { ok: false, error: { code: 'file-too-large', file: file.path, line: 1 } };
    }
    if (!validThemeAssetMagic(kind, ext, file.data)) {
      const code = kind === 'font' ? 'invalid-font' : (kind === 'svg' ? 'unsafe-svg' : 'invalid-asset');
      return { ok: false, error: { code, file: file.path, line: 1 } };
    }
    assetsMap[file.path] = kind;
  }

  for (let i = 0; i < parsed.assetRefs.length; i++) {
    const ref = parsed.assetRefs[i];
    const foundKind = assetsMap[ref.asset];
    if (foundKind === undefined) {
      return {
        ok: false,
        error: { code: 'missing-asset', asset: ref.asset, file: 'theme.json', line: ref.line },
      };
    }
    if (ref.kinds.indexOf(foundKind) < 0) {
      const code = ref.kinds.length === 1 && ref.kinds[0] === 'font' ? 'invalid-font' : 'invalid-asset';
      return { ok: false, error: { code, file: 'theme.json', line: ref.line } };
    }
  }

  let cssText: string | null = null;
  if (cssFile !== null) {
    try {
      cssText = utf8Decode(cssFile.data);
    } catch {
      return { ok: false, error: { code: 'css-syntax', file: 'theme.css', line: 1 } };
    }
  }

  return {
    ok: true,
    pkg: {
      theme: parsed.theme,
      ignored: parsed.ignored,
      format,
      manifestText,
      cssText,
      assets: assetsMap,
      files: ordered,
    },
  };
}

// ---------------------------------------------------------------------------
// Theme resolution, single-mode pinning, and platform mapping
// ---------------------------------------------------------------------------

/** Returns the pinned color mode for a single-mode theme, or null for dual-mode / built-in themes. */
export function themePinnedMode(theme: ThemeManifest | KettuThemeDefinition | null | undefined): ThemeMode | null {
  if (theme === null || theme === undefined) return null;
  const manifestLike = theme as ThemeManifest;
  const defLike = theme as KettuThemeDefinition;
  if (defLike.hasLight !== undefined || defLike.hasDark !== undefined) {
    const hasL = defLike.hasLight === true;
    const hasD = defLike.hasDark === true;
    if (hasL && !hasD) return 'light';
    if (hasD && !hasL) return 'dark';
    return null;
  }
  const hasLight = manifestLike.light !== undefined;
  const hasDark = manifestLike.dark !== undefined;
  if (hasLight && !hasDark) return 'light';
  if (hasDark && !hasLight) return 'dark';
  return null;
}

/** Pure color-mode pinning policy: never overwrites user's preference when a single-mode theme pins a mode. */
export function resolveThemeColorModePolicy(
  userPreference: ThemeColorModePreference,
  pinnedMode: ThemeMode | null,
): ThemeColorModePolicy {
  if (pinnedMode !== null) {
    return {
      userPreference,
      pinnedMode,
      effectiveOverride: pinnedMode,
      isPinned: true,
    };
  }
  return {
    userPreference,
    pinnedMode: null,
    effectiveOverride: userPreference === 'system' ? null : userPreference,
    isPinned: false,
  };
}

/** Computes whether the UI should render in dark mode given the user's preference, system dark mode, and optional pin. */
export function resolvedColorModeIsDark(
  userPreference: ThemeColorModePreference,
  systemIsDark: boolean,
  pinnedMode: ThemeMode | null,
): boolean {
  const policy = resolveThemeColorModePolicy(userPreference, pinnedMode);
  if (policy.effectiveOverride !== null) {
    return policy.effectiveOverride === 'dark';
  }
  return systemIsDark;
}

/** Extracts the variant for `mode`, falling back to the only defined variant for single-mode themes. */
export function themeVariantForMode(manifest: ThemeManifest | null | undefined, mode: ThemeMode): ThemeVariant | undefined {
  if (manifest === null || manifest === undefined) return undefined;
  if (mode === 'light') return manifest.light ?? manifest.dark;
  return manifest.dark ?? manifest.light;
}

/** Merges raw color tokens with ordered fallback rules for one color mode. */
export function resolveThemeRawColors(manifest: ThemeManifest | null | undefined, mode: ThemeMode): Record<string, string> {
  const variant = themeVariantForMode(manifest, mode);
  if (variant === undefined) return {};
  const out: Record<string, string> = {};
  const keys = Object.keys(variant.colors);
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    if (isThemeToken(k)) out[k] = variant.colors[k];
  }
  for (let i = 0; i < KETTU_THEME_FALLBACKS.length; i++) {
    const rule = KETTU_THEME_FALLBACKS[i];
    if (out[rule.token] === undefined && out[rule.fallback] !== undefined) {
      out[rule.token] = out[rule.fallback];
    }
  }
  return out;
}

/** Merges top-level and variant-level value tokens for one mode (variant overrides shared). */
export function resolveThemeValueTokens(
  manifest: ThemeManifest | null | undefined,
  mode: ThemeMode,
): ThemeValueTokenMap {
  const out: ThemeValueTokenMap = {};
  if (manifest === null || manifest === undefined) return out;
  if (manifest.tokens !== undefined) {
    const keys = Object.keys(manifest.tokens);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = manifest.tokens[keys[i]];
    }
  }
  const variant = themeVariantForMode(manifest, mode);
  if (variant !== undefined && variant.tokens !== undefined) {
    const keys = Object.keys(variant.tokens);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = variant.tokens[keys[i]];
    }
  }
  return out;
}

function readTokenLength(tokens: ThemeValueTokenMap, key: string, minVal: number, maxVal: number): number | undefined {
  const raw = tokens[key];
  if (raw === undefined) return undefined;
  const px = parseLengthPx(raw);
  if (px === null) return undefined;
  return clampRange(px, minVal, maxVal);
}

function roundTenth(v: number): number {
  return Math.round(v * 10) / 10;
}

/** Resolves clamped radii from theme value tokens, scaling cleanly relative to desktop base `radius: 6`. */
export function resolveThemeRadii(tokens: ThemeValueTokenMap): ResolvedThemeRadii {
  const base = readTokenLength(tokens, 'radius', 0, 24);
  const explicitCard = readTokenLength(tokens, 'radius-card', 0, 32) ?? readTokenLength(tokens, 'radius-2xl', 0, 32);
  const explicitModal = readTokenLength(tokens, 'radius-modal', 0, 32) ?? readTokenLength(tokens, 'radius-dialog', 0, 32);
  const explicitControl = readTokenLength(tokens, 'button-radius', 0, 24) ?? readTokenLength(tokens, 'radius-xl', 0, 28);
  const explicitPill = readTokenLength(tokens, 'radius-pill', 0, 9999);
  const explicitTile = readTokenLength(tokens, 'radius-tile', 0, 24);
  const explicitCode = readTokenLength(tokens, 'code-block-radius', 0, 24);
  const explicitComposer = readTokenLength(tokens, 'composer-radius', 0, 32);
  const explicitMessageUser = readTokenLength(tokens, 'message-user-radius', 0, 32);

  const hasAny =
    base !== undefined ||
    explicitCard !== undefined ||
    explicitModal !== undefined ||
    explicitControl !== undefined ||
    explicitPill !== undefined ||
    explicitTile !== undefined ||
    explicitCode !== undefined ||
    explicitComposer !== undefined ||
    explicitMessageUser !== undefined;

  if (!hasAny) {
    return {
      hasCustomRadius: false,
      card: BUILTIN_THEME_RADII.card,
      banner: BUILTIN_THEME_RADII.banner,
      control: BUILTIN_THEME_RADII.control,
      pill: BUILTIN_THEME_RADII.pill,
      codeBlock: BUILTIN_THEME_RADII.codeBlock,
      composerCard: BUILTIN_THEME_RADII.composerCard,
      composerTray: BUILTIN_THEME_RADII.composerTray,
      messageUser: BUILTIN_THEME_RADII.messageUser,
      tile: BUILTIN_THEME_RADII.tile,
      modal: BUILTIN_THEME_RADII.modal,
    };
  }

  const scale = (base !== undefined ? base : 6) / 6;
  const scaled = (builtIn: number, maxVal: number): number =>
    clampRange(roundTenth(builtIn * scale), 0, maxVal);

  const card = explicitCard !== undefined ? explicitCard : scaled(BUILTIN_THEME_RADII.card, 28);
  const banner = explicitCard !== undefined ? Math.min(24, explicitCard) : scaled(BUILTIN_THEME_RADII.banner, 24);
  const control = explicitControl !== undefined ? explicitControl : scaled(BUILTIN_THEME_RADII.control, 22);
  let pill = BUILTIN_THEME_RADII.pill;
  if (explicitPill !== undefined) {
    pill = clampRange(explicitPill, 0, 999);
  } else if (base !== undefined && base === 0) {
    pill = 0;
  } else if (base !== undefined) {
    pill = scaled(10, 999);
  }
  const codeBlock = explicitCode !== undefined ? explicitCode : scaled(BUILTIN_THEME_RADII.codeBlock, 22);
  const composerCard = explicitComposer !== undefined ? explicitComposer : scaled(BUILTIN_THEME_RADII.composerCard, 26);
  const composerTray = explicitComposer !== undefined
    ? Math.min(30, explicitComposer + 6)
    : scaled(BUILTIN_THEME_RADII.composerTray, 30);
  const messageUser = explicitMessageUser !== undefined ? explicitMessageUser : scaled(BUILTIN_THEME_RADII.messageUser, 26);
  const tile = explicitTile !== undefined ? explicitTile : scaled(BUILTIN_THEME_RADII.tile, 18);
  const modal = explicitModal !== undefined
    ? explicitModal
    : (explicitCard !== undefined ? explicitCard : scaled(BUILTIN_THEME_RADII.modal, 28));

  return {
    hasCustomRadius: true,
    card,
    banner,
    control,
    pill,
    codeBlock,
    composerCard,
    composerTray,
    messageUser,
    tile,
    modal,
  };
}

function builtinFontChoice(): ResolvedThemeFontChoice {
  return { kind: 'builtin', familyName: '', assetPaths: [] };
}

/** Resolves theme font roles onto built-in, system, or HarmonyOS-registerable `.ttf`/`.otf` faces. */
export function resolveThemeFonts(fonts: ThemeFonts | undefined): ResolvedThemeFonts {
  if (fonts === undefined) {
    return {
      ui: builtinFontChoice(),
      prose: builtinFontChoice(),
      code: builtinFontChoice(),
      heading: builtinFontChoice(),
    };
  }
  const facesByFamily: Record<string, string[]> = {};
  const faces = fonts.faces ?? [];
  for (let i = 0; i < faces.length; i++) {
    const face = faces[i];
    const normalized = normalizeThemeAssetPath(face.src);
    if (normalized !== null && isHarmonyRegisterableFont(normalized)) {
      if (facesByFamily[face.family] === undefined) {
        facesByFamily[face.family] = [];
      }
      if (facesByFamily[face.family].indexOf(normalized) < 0) {
        facesByFamily[face.family].push(normalized);
      }
    }
  }

  const resolveRole = (raw: string | undefined): ResolvedThemeFontChoice => {
    if (raw === undefined || raw.length === 0) return builtinFontChoice();
    if (raw === 'system' || raw === 'inter') {
      return { kind: 'system', familyName: '', assetPaths: [] };
    }
    if (raw === 'source-serif-4') {
      return { kind: 'bundled', familyName: 'Source Serif 4', assetPaths: [] };
    }
    if (raw === 'jetbrains-mono') {
      return { kind: 'bundled', familyName: 'JetBrains Mono', assetPaths: [] };
    }
    const customPaths = facesByFamily[raw];
    if (customPaths !== undefined && customPaths.length > 0) {
      return { kind: 'custom', familyName: raw, assetPaths: customPaths.slice() };
    }
    // Unsupported (e.g. .woff2-only) or unknown family falls back silently to built-in font.
    return builtinFontChoice();
  };

  return {
    ui: resolveRole(fonts.ui),
    prose: resolveRole(fonts.prose),
    code: resolveRole(fonts.code),
    heading: resolveRole(fonts.heading),
  };
}

function resolveOneBackground(
  bg: ThemeBackground | undefined,
  reduceMotion: boolean,
): ResolvedThemeBackground | undefined {
  if (bg === undefined) return undefined;
  const asset = normalizeThemeAssetPath(bg.src);
  if (asset === null || !isSupportedBackgroundImage(asset)) return undefined;
  const overlayColor = bg.overlay !== undefined ? (parseThemeColorRgba(bg.overlay) ?? null) : null;
  return {
    assetPath: asset,
    fit: bg.fit ?? 'cover',
    position: bg.position ?? 'center',
    opacity: clampRange(bg.opacity ?? 1, 0, 1),
    blur: clampRange(bg.blur ?? 0, 0, 64),
    overlay: overlayColor,
    overlayOpacity: clampRange(bg.overlayOpacity ?? 1, 0, 1),
    staticOnly: reduceMotion,
  };
}

/** Resolves applicable image backgrounds per region, respecting reduced transparency and motion. */
export function resolveThemeBackgrounds(
  manifest: ThemeManifest | null | undefined,
  mode: ThemeMode,
  reduceTransparency: boolean = false,
  reduceMotion: boolean = false,
): ResolvedThemeBackgrounds {
  const out: ResolvedThemeBackgrounds = {};
  if (manifest === null || manifest === undefined || reduceTransparency) return out;
  const shared = manifest.backgrounds;
  const variant = themeVariantForMode(manifest, mode);
  const own = variant !== undefined ? variant.backgrounds : undefined;

  const winBg = own?.window ?? shared?.window;
  const sideBg = own?.sidebar ?? shared?.sidebar;
  const threadBg = own?.thread ?? shared?.thread;
  const compBg = own?.composer ?? shared?.composer;

  const rWin = resolveOneBackground(winBg, reduceMotion);
  const rSide = resolveOneBackground(sideBg, reduceMotion);
  const rThread = resolveOneBackground(threadBg, reduceMotion);
  const rComp = resolveOneBackground(compBg, reduceMotion);

  if (rWin !== undefined) out.window = rWin;
  if (rSide !== undefined) out.sidebar = rSide;
  if (rThread !== undefined) out.thread = rThread;
  if (rComp !== undefined) out.composer = rComp;
  return out;
}

/** Resolves supported audio asset paths per notification scenario. */
export function resolveThemeSounds(manifest: ThemeManifest | null | undefined): Record<string, string> {
  const out: Record<string, string> = {};
  if (manifest === null || manifest === undefined || manifest.sounds === undefined) return out;
  const keys = Object.keys(manifest.sounds);
  for (let i = 0; i < keys.length; i++) {
    const scenario = keys[i];
    if (!SOUND_SCENARIOS_SET.has(scenario)) continue;
    const raw = manifest.sounds[scenario];
    const asset = normalizeThemeAssetPath(raw);
    if (asset !== null && isHarmonyPlayableAudio(asset)) {
      out[scenario] = asset;
    }
  }
  return out;
}

/** Lists desktop-only parts present in an installed theme that HarmonyOS cleanly ignores. */
export function ignoredDesktopPartsOfTheme(installed: InstalledTheme | null | undefined): string[] {
  const parts: string[] = [];
  if (installed === null || installed === undefined) return parts;
  if (installed.hasCss === true) parts.push('css');
  const m = installed.manifest;
  if (m !== undefined) {
    const hasWin =
      (m.window !== undefined && (m.window.material !== undefined || m.window.opacity !== undefined)) ||
      (m.light?.window !== undefined && (m.light.window.material !== undefined || m.light.window.opacity !== undefined)) ||
      (m.dark?.window !== undefined && (m.dark.window.material !== undefined || m.dark.window.opacity !== undefined));
    if (hasWin) parts.push('window');

    const hasIcons =
      hasAnyIcon(m.icons) ||
      hasAnyIcon(m.light?.icons) ||
      hasAnyIcon(m.dark?.icons);
    if (hasIcons) parts.push('icons');

    const hasVideoBg = hasVideoBackground(m.backgrounds) ||
      hasVideoBackground(m.light?.backgrounds) ||
      hasVideoBackground(m.dark?.backgrounds);
    if (hasVideoBg) parts.push('video-background');
  }
  return parts;
}

function hasVideoBackground(bgs: ThemeBackgrounds | undefined): boolean {
  if (bgs === undefined) return false;
  const list: (ThemeBackground | undefined)[] = [bgs.window, bgs.sidebar, bgs.thread, bgs.composer];
  for (let i = 0; i < list.length; i++) {
    const bg = list[i];
    if (bg !== undefined && VIDEO_EXTENSIONS.has(themeAssetExtension(bg.src))) return true;
  }
  return false;
}

/** Collects deduplicated asset paths HarmonyOS uses (raster backgrounds, `.ttf`/`.otf` fonts, playable audio). */
export function applicableThemeAssetPaths(manifest: ThemeManifest | null | undefined): string[] {
  if (manifest === null || manifest === undefined) return [];
  const out: string[] = [];
  const add = (raw: string | undefined, predicate: (p: string) => boolean): void => {
    if (raw === undefined) return;
    const norm = normalizeThemeAssetPath(raw);
    if (norm !== null && predicate(norm) && out.indexOf(norm) < 0) {
      out.push(norm);
    }
  };

  const faces = manifest.fonts?.faces ?? [];
  for (let i = 0; i < faces.length; i++) {
    add(faces[i].src, isHarmonyRegisterableFont);
  }

  const bgGroups: (ThemeBackgrounds | undefined)[] = [
    manifest.backgrounds,
    manifest.light?.backgrounds,
    manifest.dark?.backgrounds,
  ];
  for (let g = 0; g < bgGroups.length; g++) {
    const bgs = bgGroups[g];
    if (bgs === undefined) continue;
    add(bgs.window?.src, isSupportedBackgroundImage);
    add(bgs.sidebar?.src, isSupportedBackgroundImage);
    add(bgs.thread?.src, isSupportedBackgroundImage);
    add(bgs.composer?.src, isSupportedBackgroundImage);
  }

  if (manifest.sounds !== undefined) {
    const skeys = Object.keys(manifest.sounds);
    for (let i = 0; i < skeys.length; i++) {
      add(manifest.sounds[skeys[i]], isHarmonyPlayableAudio);
    }
  }
  return out;
}

/** Builds a Format 1/2 `ThemeManifest` from an `InstalledTheme` (supporting both v0.1.67 and legacy shapes). */
export function manifestOfInstalledTheme(installed: InstalledTheme | null | undefined): ThemeManifest | null {
  if (installed === null || installed === undefined || installed.builtin || installed.id === KETTU_THEME_BUILTIN_ID) {
    return null;
  }
  if (installed.manifest !== undefined) {
    return installed.manifest;
  }
  const def = installed.theme;
  const hasLight = def.hasLight !== undefined ? def.hasLight : (def.lightVariant !== undefined || Object.keys(def.light).length > 0);
  const hasDark = def.hasDark !== undefined ? def.hasDark : (def.darkVariant !== undefined || Object.keys(def.dark).length > 0);
  const manifest: ThemeManifest = {
    format: def.format ?? 2,
    name: def.name || installed.name || installed.id,
    author: def.author ?? installed.author,
    version: def.version ?? installed.version,
    license: def.license,
    description: def.description ?? installed.description,
    preview: def.preview,
    fonts: def.fonts,
    tokens: def.tokens,
    backgrounds: def.backgrounds,
    window: def.window,
    icons: def.icons,
    sounds: def.sounds,
  };
  if (def.lightVariant !== undefined) {
    manifest.light = def.lightVariant;
  } else if (hasLight || !hasDark) {
    manifest.light = { colors: def.light };
  }
  if (def.darkVariant !== undefined) {
    manifest.dark = def.darkVariant;
  } else if (hasDark || !hasLight) {
    manifest.dark = { colors: def.dark };
  }
  return manifest;
}

/** Resolves an installed theme for one color mode into HarmonyOS-ready colors, radii, fonts, backgrounds, and sounds. */
export function resolveTheme(
  installed: InstalledTheme | null | undefined,
  mode: ThemeMode,
  reduceTransparency: boolean = false,
  reduceMotion: boolean = false,
): ResolvedTheme {
  const manifest = manifestOfInstalledTheme(installed);
  if (installed === null || installed === undefined || manifest === null) {
    return {
      themeId: KETTU_THEME_BUILTIN_ID,
      pinnedMode: null,
      colors: {},
      radii: resolveThemeRadii({}),
      fonts: resolveThemeFonts(undefined),
      backgrounds: {},
      sounds: {},
      ignoredDesktopParts: [],
    };
  }

  const pinned = themePinnedMode(manifest);
  const effectiveMode: ThemeMode = pinned ?? mode;
  const rawColors = resolveThemeRawColors(manifest, effectiveMode);
  const colors: Record<string, ThemeColorRGBA> = {};
  const cKeys = Object.keys(rawColors);
  for (let i = 0; i < cKeys.length; i++) {
    const tok = cKeys[i];
    if (!isThemeToken(tok)) continue;
    const css = rawColors[tok];
    const parsed = isThemeBackgroundToken(tok)
      ? parseThemeColorOrGradientFallback(css)
      : parseThemeColorRgba(css);
    if (parsed !== undefined) {
      colors[tok] = parsed;
    }
  }

  const tokens = resolveThemeValueTokens(manifest, effectiveMode);
  const radii = resolveThemeRadii(tokens);
  const fonts = resolveThemeFonts(manifest.fonts);
  const backgrounds = resolveThemeBackgrounds(manifest, effectiveMode, reduceTransparency, reduceMotion);
  const sounds = resolveThemeSounds(manifest);
  const ignoredDesktopParts = ignoredDesktopPartsOfTheme(installed);

  return {
    themeId: installed.id,
    pinnedMode: pinned,
    colors,
    radii,
    fonts,
    backgrounds,
    sounds,
    ignoredDesktopParts,
  };
}

const ANSI_TOKEN_NAMES: ReadonlyArray<string> = [
  'ansi-black',
  'ansi-red',
  'ansi-green',
  'ansi-yellow',
  'ansi-blue',
  'ansi-magenta',
  'ansi-cyan',
  'ansi-white',
  'ansi-bright-black',
  'ansi-bright-red',
  'ansi-bright-green',
  'ansi-bright-yellow',
  'ansi-bright-blue',
  'ansi-bright-magenta',
  'ansi-bright-cyan',
  'ansi-bright-white',
];

/** Resolves terminal background, foreground, cursor, selection, and 16 ANSI colors with built-in fallbacks. */
export function resolveThemeTerminalPalette(colors: Record<string, ThemeColorRGBA>): ResolvedThemeTerminalPalette {
  const pick = (token: string, fallback: string): string => {
    const c = colors[token];
    return c !== undefined ? rgbaToArkHex(c) : fallback;
  };
  const ansi: string[] = [];
  for (let i = 0; i < 16; i++) {
    const fallback = i < TERMINAL_ANSI_COLORS.length ? TERMINAL_ANSI_COLORS[i] : '#ECECEC';
    ansi.push(pick(ANSI_TOKEN_NAMES[i], fallback));
  }
  return {
    background: pick('terminal-background', TERMINAL_BG),
    foreground: pick('terminal-foreground', TERMINAL_FG),
    cursor: pick('terminal-cursor', TERMINAL_CARET),
    selection: pick('terminal-selection', TERMINAL_SELECTION),
    ansi,
  };
}

/** Resolves code syntax colors with built-in fallback hex values for light or dark mode. */
export function resolveThemeSyntaxPalette(
  colors: Record<string, ThemeColorRGBA>,
  dark: boolean,
): ResolvedThemeSyntaxPalette {
  const pick = (token: string, fallback: string): string => {
    const c = colors[token];
    return c !== undefined ? rgbaToArkHex(c) : fallback;
  };
  return {
    keyword: pick('syntax-keyword', dark ? '#A78DF0' : '#7A5CC0'),
    string: pick('syntax-string', dark ? '#5CC08E' : '#1A7F4B'),
    number: pick('syntax-number', dark ? '#FB8A55' : '#C2410C'),
    functionName: pick('syntax-function', dark ? '#5B9AFF' : '#0060E2'),
    type: pick('syntax-type', dark ? '#5B9AFF' : '#0060E2'),
    comment: pick('syntax-comment', dark ? '#77777A' : '#9A9A9A'),
  };
}

// ---------------------------------------------------------------------------
// Human-readable error formatting & offline cache serialization
// ---------------------------------------------------------------------------

export function formatThemeFileError(err: ThemeFileError): string {
  const loc = err.file !== undefined ? ` (${err.file}${err.line !== undefined ? `:${err.line}` : ''})` : '';
  if (err.code === 'too-large') return `Theme package exceeds maximum size${loc}.`;
  if (err.code === 'file-too-large') return `File exceeds theme size limit${loc}.`;
  if (err.code === 'not-json') return `Invalid JSON syntax${loc}.`;
  if (err.code === 'not-theme') return `Not a valid Kettu theme file${loc}.`;
  if (err.code === 'not-package') return `Theme package is missing theme.json.`;
  if (err.code === 'newer-format') return `This theme requires a newer version of Kettu.`;
  if (err.code === 'reserved-name') return `"Kettu" is reserved for the built-in theme.`;
  if (err.code === 'missing-variant') return `Missing required ${err.variant ?? 'light/dark'} variant${loc}.`;
  if (err.code === 'invalid-color') return `Invalid color value at ${err.path ?? 'colors'}${loc}.`;
  if (err.code === 'invalid-field') return `Invalid theme field at ${err.path ?? 'theme.json'}${loc}.`;
  if (err.code === 'unsafe-path') return `Unsafe file path in theme package${loc}.`;
  if (err.code === 'disallowed-file') return `Disallowed file in theme package${loc}.`;
  if (err.code === 'invalid-font') return `Invalid or unsupported font file${loc}.`;
  if (err.code === 'invalid-asset') return `Invalid theme asset${loc}.`;
  if (err.code === 'unsafe-svg') return `Unsafe SVG asset in theme package${loc}.`;
  if (err.code === 'missing-asset') return `Missing referenced asset ${err.asset ?? ''}${loc}.`;
  return `Theme error (${err.code})${loc}.`;
}

export function formatThemeLoadFailure(failure: ThemeLoadFailure): string {
  if (failure.code === 'missing') return 'Theme file is missing.';
  if (failure.code === 'unreadable') return 'Theme file could not be read.';
  if (failure.error !== undefined) return formatThemeFileError(failure.error);
  return 'Theme could not be validated.';
}

export function serializeThemeSelection(rec: ThemeSelectionRecord): string {
  return JSON.stringify(rec);
}

export function parseThemeSelection(rawText: string): ThemeSelectionRecord {
  const fallback: ThemeSelectionRecord = {
    selectedId: KETTU_THEME_BUILTIN_ID,
    updatedAt: 0,
  };
  if (rawText.trim().length === 0) return fallback;
  try {
    const parsed = asRec(JSON.parse(rawText) as Object);
    if (parsed === null) return fallback;
    const rawId = typeof parsed['selectedId'] === 'string' ? (parsed['selectedId'] as string).trim() : '';
    const selectedId = rawId.length > 0 && (rawId === KETTU_THEME_BUILTIN_ID || isValidThemeId(rawId))
      ? rawId
      : KETTU_THEME_BUILTIN_ID;
    const out: ThemeSelectionRecord = {
      selectedId,
      updatedAt: typeof parsed['updatedAt'] === 'number' && Number.isFinite(parsed['updatedAt'] as number)
        ? (parsed['updatedAt'] as number)
        : 0,
    };
    if (typeof parsed['sourceHostId'] === 'string' && (parsed['sourceHostId'] as string).length > 0) {
      out.sourceHostId = parsed['sourceHostId'] as string;
    }
    if (typeof parsed['sourceHostName'] === 'string' && (parsed['sourceHostName'] as string).length > 0) {
      out.sourceHostName = parsed['sourceHostName'] as string;
    }
    return out;
  } catch {
    return fallback;
  }
}

export function serializeThemeSnapshot(theme: InstalledTheme): string {
  return JSON.stringify(theme);
}

export interface ParsedThemeSnapshotResult {
  theme: InstalledTheme | null;
  error: string | null;
}

/** Parses a cached `InstalledTheme` snapshot from JSON, returning `error` when corrupted. */
export function parseThemeSnapshotJson(rawText: string): ParsedThemeSnapshotResult {
  if (rawText.trim().length === 0) {
    return { theme: null, error: 'Cached theme snapshot is empty.' };
  }
  try {
    const raw = JSON.parse(rawText) as Object;
    const rec = asRec(raw);
    if (rec === null || typeof rec['id'] !== 'string' || (rec['id'] as string).trim().length === 0) {
      return { theme: null, error: 'Cached theme snapshot is corrupted.' };
    }
    const id = (rec['id'] as string).trim();
    const themeRec = asRec(rec['theme']);
    const manifestRec = asRec(rec['manifest']);
    if (themeRec === null && manifestRec === null) {
      return { theme: null, error: 'Cached theme snapshot is missing theme data.' };
    }
    const installed = raw as InstalledTheme;
    if (installed.name === undefined || installed.name.length === 0) {
      installed.name = installed.manifest?.name ?? installed.theme?.name ?? id;
    }
    return { theme: installed, error: null };
  } catch {
    return { theme: null, error: 'Cached theme snapshot could not be read.' };
  }
}
