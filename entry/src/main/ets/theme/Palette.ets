// 1:1 port of Kettu's light and dark color tokens from Kettu for iOS (Palette.swift).
// Colors carry strict semantic meaning:
// - Fox orange: agent working or waiting for user
// - Blue: interactive controls & primary actions
// - Green: done / allowed / online
// - Amber: warnings & 70% plan limits
// - Red: failures & destructive actions
// - Violet: Auto permission mode

import type { CatalogTheme, InstalledTheme, ThemeColorRGBA } from '@kettu/kit';
import {
  KETTU_THEME_BUILTIN_ID,
  resolveThemeColorToken,
  rgbaToArkHex,
  rgbaWithAlphaToArkHex,
} from '@kettu/kit';

export interface ThemePalette {
  // Grounds
  app: string;
  desk: string;
  card: string;
  subtle: string;
  raised: string;
  hover: string;
  selected: string;
  codeBlock: string;
  planPaper: string;
  tray: string;
  composerCard: string;
  scrim: string;

  // Text & Lines
  ink: string;
  ink2: string;
  ink3: string;
  faint: string;
  disabled: string;
  iconInk: string;
  prose: string;
  threadInk: string;
  threadText: string;
  threadMuted: string;
  threadFaint: string;
  threadRail: string;
  line: string;
  lineSubtle: string;
  lineStrong: string;
  folder: string;
  projectIconRed: string;
  projectIconOrange: string;
  projectIconYellow: string;
  projectIconGreen: string;
  projectIconBlue: string;
  projectIconPurple: string;
  projectIconPink: string;
  projectIconSlate: string;
  searchMark: string;

  // Ink fill
  inkFill: string;
  onFill: string;
  toast: string;
  toastInk: string;

  // Controls (blue)
  control: string;
  controlTint: string;
  primaryBg: string;
  primaryInk: string;
  switchOn: string;
  track: string;

  // Attention (fox orange)
  fox: string;
  att: string;
  attDot: string;
  attTint: string;
  attRing: string;

  // States
  success: string;
  ok: string;
  successTint: string;
  successEdge: string;
  online: string;
  warning: string;
  warningTint: string;
  danger: string;
  dangerStrong: string;
  dangerTint: string;
  dangerBorder: string;
  violet: string;
  violetTint: string;
  info: string;
  infoTint: string;

  // Code & Diffs
  codeInlineBg: string;
  codeInline: string;
  added: string;
  removed: string;
  diffAdd: string;
  diffDel: string;

  // Usage & Limits
  limitOk: string;
  limitWarn: string;
  limitBad: string;
  ringTrack: string;
  usageGreen: string;
  usageBlue: string;
  usageOrange: string;
  usageRed: string;
}

export const LIGHT_PALETTE: ThemePalette = {
  app: '#FFFFFF',
  desk: '#F6F6F7',
  card: '#FFFFFF',
  subtle: '#F4F4F5',
  raised: '#FFFFFF',
  hover: '#0A000000',
  selected: '#0F000000',
  codeBlock: '#F5F5F7',
  planPaper: '#FBFAF7',
  tray: '#F4F4F4',
  composerCard: '#FFFFFF',
  scrim: '#5210161E',

  ink: '#1F1F1F',
  ink2: '#5C5C5C',
  ink3: '#6E6E6E',
  faint: '#9A9A9A',
  disabled: '#B0B0B0',
  iconInk: '#636363',
  prose: '#CC000000',
  threadInk: '#E0000000',
  threadText: '#A3000000',
  threadMuted: '#85000000',
  threadFaint: '#6B000000',
  threadRail: '#7FAFEF',
  line: '#1A000000',
  lineSubtle: '#0F000000',
  lineStrong: '#29000000',
  folder: '#47A5F5',
  projectIconRed: '#CF4237',
  projectIconOrange: '#D45E16',
  projectIconYellow: '#B07908',
  projectIconGreen: '#2A854E',
  projectIconBlue: '#246FD1',
  projectIconPurple: '#7A56C4',
  projectIconPink: '#C44474',
  projectIconSlate: '#626D7C',
  searchMark: '#73FACC15',

  inkFill: '#1B1C1F',
  onFill: '#FFFFFF',
  toast: '#161C24',
  toastInk: '#E9EDF2',

  control: '#0060E2',
  controlTint: '#120060E2',
  primaryBg: '#170060E2',
  primaryInk: '#0A59CC',
  switchOn: '#3C85E9',
  track: '#D5DAE1',

  fox: '#F2581B',
  att: '#C2410C',
  attDot: '#FA5615',
  attTint: '#FFF4EE',
  attRing: '#4DFA5615',

  success: '#2E7550',
  ok: '#22A06B',
  successTint: '#EAF1ED',
  successEdge: '#382E7550',
  online: '#2FB26A',
  warning: '#936600',
  warningTint: '#F9F4E6',
  danger: '#AC3B2D',
  dangerStrong: '#DC3F3A',
  dangerTint: '#FAF3F2',
  dangerBorder: '#F0DCD9',
  violet: '#7A5CC0',
  violetTint: '#F2EEFA',
  info: '#48525F',
  infoTint: '#F1F2F4',

  codeInlineBg: '#1AF2581B',
  codeInline: '#A8431C',
  added: '#1A7F4B',
  removed: '#DC2626',
  diffAdd: '#171A7F4B',
  diffDel: '#12CF222E',

  limitOk: '#2A78D6',
  limitWarn: '#E5A000',
  limitBad: '#DC3F3A',
  ringTrack: '#17000000',
  usageGreen: '#2B9A3F',
  usageBlue: '#2A78D6',
  usageOrange: '#D46A00',
  usageRed: '#DC3F3A',
};

export const DARK_PALETTE: ThemePalette = {
  app: '#141416',
  desk: '#0E0E10',
  card: '#212124',
  subtle: '#2A2A2D',
  raised: '#333336',
  hover: '#0FFFFFFF',
  selected: '#17FFFFFF',
  codeBlock: '#1B1B1F',
  planPaper: '#1B1B1D',
  tray: '#1D1D20',
  composerCard: '#1B1B1E',
  scrim: '#85000000',

  ink: '#E9E9EA',
  ink2: '#ABABAD',
  ink3: '#98989B',
  faint: '#77777A',
  disabled: '#5E5E62',
  iconInk: '#A5A5A7',
  prose: '#D6FFFFFF',
  threadInk: '#E6FFFFFF',
  threadText: '#A8FFFFFF',
  threadMuted: '#8AFFFFFF',
  threadFaint: '#6BFFFFFF',
  threadRail: '#3F6FB8',
  line: '#1FFFFFFF',
  lineSubtle: '#14FFFFFF',
  lineStrong: '#2EFFFFFF',
  folder: '#4AA3F0',
  projectIconRed: '#F07B72',
  projectIconOrange: '#F5904C',
  projectIconYellow: '#E6B84C',
  projectIconGreen: '#5CC185',
  projectIconBlue: '#68A6F8',
  projectIconPurple: '#A98BE8',
  projectIconPink: '#EB7CA4',
  projectIconSlate: '#9AA4B2',
  searchMark: '#4DFACC15',

  inkFill: '#ECECEE',
  onFill: '#141416',
  toast: '#2B2B2F',
  toastInk: '#E9EDF2',

  control: '#5B9AFF',
  controlTint: '#1C5B9AFF',
  primaryBg: '#295B9AFF',
  primaryInk: '#A3C6FF',
  switchOn: '#4D8DFF',
  track: '#3A424D',

  fox: '#F2581B',
  att: '#FB8A55',
  attDot: '#FA6E28',
  attTint: '#2E211B',
  attRing: '#57FA6E28',

  success: '#6FBF8F',
  ok: '#3FBF86',
  successTint: '#1C2B25',
  successEdge: '#426FBF8F',
  online: '#2FB26A',
  warning: '#D9B463',
  warningTint: '#2D281C',
  danger: '#EA8A7D',
  dangerStrong: '#E5605A',
  dangerTint: '#2D2022',
  dangerBorder: '#4A3034',
  violet: '#A78DF0',
  violetTint: '#29243A',
  info: '#AEB6C1',
  infoTint: '#26292E',

  codeInlineBg: '#24FF6A2B',
  codeInline: '#F2A27C',
  added: '#5CC08E',
  removed: '#F87171',
  diffAdd: '#213FB978',
  diffDel: '#1CF85149',

  limitOk: '#3987E5',
  limitWarn: '#D4A017',
  limitBad: '#E5605A',
  ringTrack: '#1FFFFFFF',
  usageGreen: '#4CC15A',
  usageBlue: '#3987E5',
  usageOrange: '#F2A03D',
  usageRed: '#E5605A',
};

export interface PaletteThemeOverrides {
  themeId: string;
  themeName: string;
  light: Record<string, string>;
  dark: Record<string, string>;
}

export interface ThemePreviewColors {
  app: string;
  card: string;
  ink: string;
  ink2: string;
  accent: string;
  fox: string;
  line: string;
}

let activeThemeOverrides: PaletteThemeOverrides | null = null;
let cachedLightPalette: ThemePalette | null = null;
let cachedDarkPalette: ThemePalette | null = null;

export function applyPaletteThemeOverrides(overrides: PaletteThemeOverrides | null): void {
  activeThemeOverrides = overrides;
  cachedLightPalette = null;
  cachedDarkPalette = null;
}

export function clearPaletteThemeOverrides(): void {
  applyPaletteThemeOverrides(null);
}

export function hasActivePaletteOverrides(): boolean {
  return activeThemeOverrides !== null && activeThemeOverrides.themeId !== KETTU_THEME_BUILTIN_ID;
}

export function activePaletteThemeId(): string {
  return activeThemeOverrides !== null ? activeThemeOverrides.themeId : KETTU_THEME_BUILTIN_ID;
}

export function activePaletteThemeName(): string {
  return activeThemeOverrides !== null ? activeThemeOverrides.themeName : 'Kettu';
}

function tokHex(tokens: Record<string, string>, key: string, fallback: string): string {
  const c = resolveThemeColorToken(tokens, key);
  return c !== undefined ? rgbaToArkHex(c) : fallback;
}

function tokAlphaHex(
  tokens: Record<string, string>,
  key: string,
  alpha: number,
  fallback: string,
): string {
  const c: ThemeColorRGBA | undefined = resolveThemeColorToken(tokens, key);
  return c !== undefined ? rgbaWithAlphaToArkHex(c, alpha) : fallback;
}

function buildOverriddenPalette(base: ThemePalette, tokens: Record<string, string>, dark: boolean): ThemePalette {
  const app = tokHex(tokens, 'bg-app', base.app);
  const desk = tokHex(tokens, 'bg-desk', tokHex(tokens, 'bg-app', base.desk));
  const card = tokHex(tokens, 'bg-surface', base.card);
  const subtle = tokHex(tokens, 'bg-subtle', base.subtle);
  const raised = tokHex(tokens, 'bg-raised', card !== base.card ? card : base.raised);
  const ink = tokHex(tokens, 'text-primary', base.ink);
  const ink2 = tokHex(tokens, 'text-secondary', base.ink2);
  const ink3 = tokHex(tokens, 'text-muted', base.ink3);
  const line = tokHex(tokens, 'border-default', base.line);
  const lineSubtle = tokHex(tokens, 'border-subtle', tokAlphaHex(tokens, 'border-default', 0.65, base.lineSubtle));
  const lineStrong = tokHex(tokens, 'border-strong', tokAlphaHex(tokens, 'border-default', 1.35, base.lineStrong));
  const control = tokHex(tokens, 'control-on', base.control);
  const switchOn = tokHex(tokens, 'switch-on', control !== base.control ? control : base.switchOn);
  const track = tokHex(tokens, 'track', base.track);
  const fox = tokHex(tokens, 'attention', base.fox);
  const success = tokHex(tokens, 'success', base.success);
  const warning = tokHex(tokens, 'warning', base.warning);
  const danger = tokHex(tokens, 'danger', base.danger);
  const violet = tokHex(tokens, 'violet', base.violet);
  const added = tokHex(tokens, 'code-success', base.added);
  const removed = tokHex(tokens, 'code-danger', base.removed);
  const codeInline = tokHex(tokens, 'code-inline', base.codeInline);
  const onFill = tokHex(tokens, 'primary-foreground', base.onFill);

  const tintAlpha = dark ? 0.18 : 0.12;
  const strongTintAlpha = dark ? 0.24 : 0.15;

  return {
    app,
    desk,
    card,
    subtle,
    raised,
    hover: tokHex(tokens, 'bg-hover', base.hover),
    selected: tokHex(tokens, 'bg-selected', base.selected),
    codeBlock: tokHex(tokens, 'bg-code', subtle),
    planPaper: tokHex(tokens, 'bg-plan', card),
    tray: tokHex(tokens, 'bg-tray', subtle),
    composerCard: card,
    scrim: base.scrim,

    ink,
    ink2,
    ink3,
    faint: tokAlphaHex(tokens, 'text-muted', 0.78, base.faint),
    disabled: tokAlphaHex(tokens, 'text-muted', 0.52, base.disabled),
    iconInk: ink2,
    prose: tokAlphaHex(tokens, 'text-primary', 0.88, base.prose),
    threadInk: tokAlphaHex(tokens, 'text-primary', 0.92, base.threadInk),
    threadText: tokAlphaHex(tokens, 'text-primary', 0.76, base.threadText),
    threadMuted: tokAlphaHex(tokens, 'text-secondary', 0.85, base.threadMuted),
    threadFaint: tokAlphaHex(tokens, 'text-muted', 0.8, base.threadFaint),
    threadRail: tokAlphaHex(tokens, 'control-on', 0.65, base.threadRail),
    line,
    lineSubtle,
    lineStrong,
    folder: base.folder,
    projectIconRed: base.projectIconRed,
    projectIconOrange: base.projectIconOrange,
    projectIconYellow: base.projectIconYellow,
    projectIconGreen: base.projectIconGreen,
    projectIconBlue: base.projectIconBlue,
    projectIconPurple: base.projectIconPurple,
    projectIconPink: base.projectIconPink,
    projectIconSlate: base.projectIconSlate,
    searchMark: base.searchMark,

    inkFill: ink !== base.ink ? ink : base.inkFill,
    onFill,
    toast: dark ? raised : ink,
    toastInk: dark ? ink : card,

    control,
    controlTint: tokAlphaHex(tokens, 'control-on', tintAlpha, base.controlTint),
    primaryBg: tokAlphaHex(tokens, 'control-on', strongTintAlpha, base.primaryBg),
    primaryInk: control !== base.control ? control : base.primaryInk,
    switchOn,
    track,

    fox,
    att: fox,
    attDot: fox,
    attTint: tokAlphaHex(tokens, 'attention', tintAlpha, base.attTint),
    attRing: tokAlphaHex(tokens, 'attention', 0.32, base.attRing),

    success,
    ok: success,
    successTint: tokAlphaHex(tokens, 'success', tintAlpha, base.successTint),
    successEdge: tokAlphaHex(tokens, 'success', 0.25, base.successEdge),
    online: success !== base.success ? success : base.online,
    warning,
    warningTint: tokAlphaHex(tokens, 'warning', tintAlpha, base.warningTint),
    danger,
    dangerStrong: danger,
    dangerTint: tokAlphaHex(tokens, 'danger', tintAlpha, base.dangerTint),
    dangerBorder: tokAlphaHex(tokens, 'danger', 0.28, base.dangerBorder),
    violet,
    violetTint: tokAlphaHex(tokens, 'violet', tintAlpha, base.violetTint),
    info: ink2,
    infoTint: subtle,

    codeInlineBg: tokAlphaHex(tokens, 'code-inline', 0.14, base.codeInlineBg),
    codeInline,
    added,
    removed,
    diffAdd: tokAlphaHex(tokens, 'code-success', 0.14, base.diffAdd),
    diffDel: tokAlphaHex(tokens, 'code-danger', 0.14, base.diffDel),

    limitOk: control !== base.control ? control : base.limitOk,
    limitWarn: warning !== base.warning ? warning : base.limitWarn,
    limitBad: danger !== base.danger ? danger : base.limitBad,
    ringTrack: line,
    usageGreen: success !== base.success ? success : base.usageGreen,
    usageBlue: control !== base.control ? control : base.usageBlue,
    usageOrange: fox !== base.fox ? fox : base.usageOrange,
    usageRed: danger !== base.danger ? danger : base.usageRed,
  };
}

export function resolvePalette(dark: boolean): ThemePalette {
  if (activeThemeOverrides === null) {
    return dark ? DARK_PALETTE : LIGHT_PALETTE;
  }
  if (dark) {
    if (cachedDarkPalette === null) {
      cachedDarkPalette = buildOverriddenPalette(DARK_PALETTE, activeThemeOverrides.dark, true);
    }
    return cachedDarkPalette;
  }
  if (cachedLightPalette === null) {
    cachedLightPalette = buildOverriddenPalette(LIGHT_PALETTE, activeThemeOverrides.light, false);
  }
  return cachedLightPalette;
}

export function kettuThemePreview(dark: boolean): ThemePreviewColors {
  const base = dark ? DARK_PALETTE : LIGHT_PALETTE;
  return {
    app: base.desk,
    card: base.card,
    ink: base.ink,
    ink2: base.ink2,
    accent: base.control,
    fox: base.fox,
    line: base.line,
  };
}

export function resolveThemePreviewColors(
  tokens: Record<string, string>,
  dark: boolean,
): ThemePreviewColors {
  const base = dark ? DARK_PALETTE : LIGHT_PALETTE;
  return {
    app: tokHex(tokens, 'bg-app', base.desk),
    card: tokHex(tokens, 'bg-surface', base.card),
    ink: tokHex(tokens, 'text-primary', base.ink),
    ink2: tokHex(tokens, 'text-secondary', base.ink2),
    accent: tokHex(tokens, 'control-on', base.control),
    fox: tokHex(tokens, 'attention', base.fox),
    line: tokHex(tokens, 'border-default', base.line),
  };
}

export function resolveInstalledThemePreview(
  theme: InstalledTheme,
  dark: boolean,
): ThemePreviewColors {
  if (theme.builtin || theme.id === KETTU_THEME_BUILTIN_ID) {
    return kettuThemePreview(dark);
  }
  return resolveThemePreviewColors(dark ? theme.theme.dark : theme.theme.light, dark);
}

export function resolveCatalogThemePreview(
  theme: CatalogTheme,
  dark: boolean,
): ThemePreviewColors {
  return resolveThemePreviewColors(dark ? theme.dark : theme.light, dark);
}
