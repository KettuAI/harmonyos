// Kettu light and dark color tokens, theme package overrides (colors, radii, syntax, diff,
// component slots, terminal ANSI), and protected built-in palette resolver.
// Kettu brand orange (`fox`) and agent brand marks stay protected and unchanged by themes.

import type {
  CatalogTheme,
  InstalledTheme,
  MarketThemeSummary,
  ResolvedThemeRadii,
  ThemeColorRGBA,
} from '@kettu/kit';
import {
  BUILTIN_THEME_RADII,
  KETTU_THEME_BUILTIN_ID,
  manifestOfInstalledTheme,
  marketThemePinnedMode,
  marketThemePreviewColors,
  parseThemeColorOrGradientFallback,
  resolveThemeColorToken,
  resolveThemeRawColors,
  resolveThemeSyntaxPalette,
  resolveThemeTerminalPalette,
  rgbaToArkHex,
  rgbaWithAlphaToArkHex,
  TERMINAL_ANSI_COLORS,
  TERMINAL_BG,
  TERMINAL_CARET,
  TERMINAL_FG,
  TERMINAL_SELECTION,
  themePinnedMode,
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

  // Attention & protected Kettu brand mark (`fox` is always protected)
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

  // Code, Syntax & Diffs
  codeInlineBg: string;
  codeInline: string;
  added: string;
  removed: string;
  diffAdd: string;
  diffDel: string;
  diffAddWord: string;
  diffDelWord: string;
  syntaxKeyword: string;
  syntaxString: string;
  syntaxNumber: string;
  syntaxFunction: string;
  syntaxType: string;
  syntaxComment: string;

  // Component slots
  messageUserBg: string;
  messageUserFg: string;
  messageUserBorder: string;
  composerBg: string;
  composerTrayBg: string;
  composerBorder: string;
  composerFg: string;
  composerSendBg: string;
  composerSendFg: string;
  codeBlockHeaderBg: string;
  codeBlockHeaderFg: string;
  codeBlockBorder: string;

  // Terminal ANSI
  terminalBg: string;
  terminalFg: string;
  terminalCursor: string;
  terminalSelection: string;
  terminalAnsi: string[];

  // Usage & Limits
  limitOk: string;
  limitWarn: string;
  limitBad: string;
  ringTrack: string;
  usageGreen: string;
  usageBlue: string;
  usageOrange: string;
  usageRed: string;

  // Clamped radii from theme value tokens (built-in defaults when omitted)
  radii: ResolvedThemeRadii;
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
  diffAddWord: '#2E1A7F4B',
  diffDelWord: '#29CF222E',
  syntaxKeyword: '#7A5CC0',
  syntaxString: '#1A7F4B',
  syntaxNumber: '#C2410C',
  syntaxFunction: '#0060E2',
  syntaxType: '#0060E2',
  syntaxComment: '#9A9A9A',

  messageUserBg: '#F4F4F5',
  messageUserFg: '#1F1F1F',
  messageUserBorder: '#0F000000',
  composerBg: '#FFFFFF',
  composerTrayBg: '#F4F4F4',
  composerBorder: '#1A000000',
  composerFg: '#1F1F1F',
  composerSendBg: '#0060E2',
  composerSendFg: '#FFFFFF',
  codeBlockHeaderBg: '#F5F5F7',
  codeBlockHeaderFg: '#85000000',
  codeBlockBorder: '#0F000000',

  terminalBg: TERMINAL_BG,
  terminalFg: TERMINAL_FG,
  terminalCursor: TERMINAL_CARET,
  terminalSelection: TERMINAL_SELECTION,
  terminalAnsi: TERMINAL_ANSI_COLORS.slice(),

  limitOk: '#2A78D6',
  limitWarn: '#E5A000',
  limitBad: '#DC3F3A',
  ringTrack: '#17000000',
  usageGreen: '#2B9A3F',
  usageBlue: '#2A78D6',
  usageOrange: '#D46A00',
  usageRed: '#DC3F3A',

  radii: BUILTIN_THEME_RADII,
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
  diffAddWord: '#383FB978',
  diffDelWord: '#33F85149',
  syntaxKeyword: '#A78DF0',
  syntaxString: '#5CC08E',
  syntaxNumber: '#FB8A55',
  syntaxFunction: '#5B9AFF',
  syntaxType: '#5B9AFF',
  syntaxComment: '#77777A',

  messageUserBg: '#2A2A2D',
  messageUserFg: '#E9E9EA',
  messageUserBorder: '#14FFFFFF',
  composerBg: '#1B1B1E',
  composerTrayBg: '#1D1D20',
  composerBorder: '#1FFFFFFF',
  composerFg: '#E9E9EA',
  composerSendBg: '#5B9AFF',
  composerSendFg: '#141416',
  codeBlockHeaderBg: '#1B1B1F',
  codeBlockHeaderFg: '#8AFFFFFF',
  codeBlockBorder: '#14FFFFFF',

  terminalBg: TERMINAL_BG,
  terminalFg: TERMINAL_FG,
  terminalCursor: TERMINAL_CARET,
  terminalSelection: TERMINAL_SELECTION,
  terminalAnsi: TERMINAL_ANSI_COLORS.slice(),

  limitOk: '#3987E5',
  limitWarn: '#D4A017',
  limitBad: '#E5605A',
  ringTrack: '#1FFFFFFF',
  usageGreen: '#4CC15A',
  usageBlue: '#3987E5',
  usageOrange: '#F2A03D',
  usageRed: '#E5605A',

  radii: BUILTIN_THEME_RADII,
};

export interface PaletteThemeOverrides {
  themeId: string;
  themeName: string;
  light: Record<string, string>;
  dark: Record<string, string>;
  lightRadii?: ResolvedThemeRadii;
  darkRadii?: ResolvedThemeRadii;
}

export interface ThemePreviewColors {
  app: string;
  card: string;
  subtle: string;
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

function tokHexAny(tokens: Record<string, string>, keys: ReadonlyArray<string>, fallback: string): string {
  for (let i = 0; i < keys.length; i++) {
    const c = resolveThemeColorToken(tokens, keys[i]);
    if (c !== undefined) return rgbaToArkHex(c);
  }
  return fallback;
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

function collectResolvedRgbaMap(tokens: Record<string, string>): Record<string, ThemeColorRGBA> {
  const out: Record<string, ThemeColorRGBA> = {};
  const keys = Object.keys(tokens);
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    const c = resolveThemeColorToken(tokens, k);
    if (c !== undefined) out[k] = c;
  }
  return out;
}

function buildOverriddenPalette(
  base: ThemePalette,
  tokens: Record<string, string>,
  radii: ResolvedThemeRadii,
  dark: boolean,
): ThemePalette {
  const rgbaMap = collectResolvedRgbaMap(tokens);
  const terminal = resolveThemeTerminalPalette(rgbaMap);
  const syntax = resolveThemeSyntaxPalette(rgbaMap, dark);

  const app = tokHex(tokens, 'bg-app', base.app);
  const desk = tokHexAny(tokens, ['bg-sidebar', 'bg-desk', 'bg-app'], base.desk);
  const card = tokHex(tokens, 'bg-surface', base.card);
  const subtle = tokHex(tokens, 'bg-subtle', base.subtle);
  const raised = tokHex(tokens, 'bg-raised', card !== base.card ? card : base.raised);
  const ink = tokHex(tokens, 'text-primary', base.ink);
  const ink2 = tokHex(tokens, 'text-secondary', base.ink2);
  const ink3 = tokHexAny(tokens, ['text-tertiary', 'text-muted'], base.ink3);
  const faint = tokHex(tokens, 'text-placeholder', tokAlphaHex(tokens, 'text-tertiary', 0.78, base.faint));
  const disabled = tokHex(tokens, 'text-disabled', tokAlphaHex(tokens, 'text-tertiary', 0.52, base.disabled));
  const iconInk = tokHex(tokens, 'icon-default', ink2);

  const line = tokHex(tokens, 'border-default', base.line);
  const lineSubtle = tokHex(tokens, 'border-subtle', tokAlphaHex(tokens, 'border-default', 0.65, base.lineSubtle));
  const lineStrong = tokHex(tokens, 'border-strong', tokAlphaHex(tokens, 'border-default', 1.35, base.lineStrong));

  const control = tokHexAny(tokens, ['control-on', 'primary-from', 'link'], base.control);
  const switchOn = tokHex(tokens, 'switch-on', control !== base.control ? control : base.switchOn);
  const track = tokHex(tokens, 'track', base.track);
  const att = tokHex(tokens, 'attention', base.att);
  const attDot = tokHex(tokens, 'attention-dot', att !== base.att ? att : base.attDot);

  const success = tokHex(tokens, 'success', base.success);
  const warning = tokHex(tokens, 'warning', base.warning);
  const danger = tokHex(tokens, 'danger', base.danger);
  const violet = tokHexAny(tokens, ['merged', 'violet'], base.violet);
  const info = tokHex(tokens, 'info', base.info);

  const added = tokHex(tokens, 'code-success', success !== base.success ? success : base.added);
  const removed = tokHex(tokens, 'code-danger', danger !== base.danger ? danger : base.removed);
  const codeInline = tokHex(tokens, 'code-inline', base.codeInline);
  const codeInlineBg = tokHex(tokens, 'bg-code-inline', tokAlphaHex(tokens, 'code-inline', 0.14, base.codeInlineBg));
  const codeBlock = tokHexAny(tokens, ['bg-code-block', 'bg-code'], subtle !== base.subtle ? subtle : base.codeBlock);

  const onFill = tokHex(tokens, 'primary-foreground', base.onFill);
  const tintAlpha = dark ? 0.18 : 0.12;
  const strongTintAlpha = dark ? 0.24 : 0.15;

  const composerBg = tokHex(tokens, 'composer-bg', card);
  const composerTrayBg = tokHex(tokens, 'composer-tray-bg', subtle);
  const composerBorder = tokHex(tokens, 'composer-border', line);
  const composerFg = tokHex(tokens, 'composer-fg', ink);
  const composerSendBg = tokHexAny(tokens, ['composer-send-bg', 'send', 'primary-from'], control);
  const composerSendFg = tokHex(tokens, 'composer-send-fg', onFill);

  return {
    app,
    desk,
    card,
    subtle,
    raised,
    hover: tokHex(tokens, 'bg-hover', base.hover),
    selected: tokHex(tokens, 'bg-selected', base.selected),
    codeBlock,
    planPaper: tokHex(tokens, 'bg-plan', card !== base.card ? card : base.planPaper),
    tray: tokHexAny(tokens, ['composer-tray-bg', 'bg-tray'], subtle !== base.subtle ? subtle : base.tray),
    composerCard: composerBg,
    scrim: tokHex(tokens, 'scrim', base.scrim),

    ink,
    ink2,
    ink3,
    faint,
    disabled,
    iconInk,
    prose: tokAlphaHex(tokens, 'text-primary', 0.88, base.prose),
    threadInk: tokAlphaHex(tokens, 'text-primary', 0.92, base.threadInk),
    threadText: tokAlphaHex(tokens, 'text-primary', 0.76, base.threadText),
    threadMuted: tokAlphaHex(tokens, 'text-secondary', 0.85, base.threadMuted),
    threadFaint: tokAlphaHex(tokens, 'text-tertiary', 0.8, base.threadFaint),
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
    searchMark: tokHex(tokens, 'mark', base.searchMark),

    inkFill: ink !== base.ink ? ink : base.inkFill,
    onFill,
    toast: tokHex(tokens, 'toast', dark ? raised : ink),
    toastInk: tokHex(tokens, 'toast-foreground', dark ? ink : card),

    control,
    controlTint: tokAlphaHex(tokens, 'control-on', tintAlpha, base.controlTint),
    primaryBg: tokAlphaHex(tokens, 'control-on', strongTintAlpha, base.primaryBg),
    primaryInk: control !== base.control ? control : base.primaryInk,
    switchOn,
    track,

    // Kettu brand orange stays protected; semantic attention tokens follow theme.
    fox: base.fox,
    att,
    attDot,
    attTint: tokAlphaHex(tokens, 'attention', tintAlpha, base.attTint),
    attRing: tokAlphaHex(tokens, 'attention', 0.32, base.attRing),

    success,
    ok: success,
    successTint: tokHex(tokens, 'success-tint', tokAlphaHex(tokens, 'success', tintAlpha, base.successTint)),
    successEdge: tokAlphaHex(tokens, 'success', 0.25, base.successEdge),
    online: success !== base.success ? success : base.online,
    warning,
    warningTint: tokHex(tokens, 'warning-tint', tokAlphaHex(tokens, 'warning', tintAlpha, base.warningTint)),
    danger,
    dangerStrong: danger,
    dangerTint: tokHex(tokens, 'danger-tint', tokAlphaHex(tokens, 'danger', tintAlpha, base.dangerTint)),
    dangerBorder: tokHex(tokens, 'danger-border', tokAlphaHex(tokens, 'danger', 0.28, base.dangerBorder)),
    violet,
    violetTint: tokAlphaHex(tokens, 'merged', tintAlpha, base.violetTint),
    info,
    infoTint: tokHex(tokens, 'info-tint', subtle),

    codeInlineBg,
    codeInline,
    added,
    removed,
    diffAdd: tokHex(tokens, 'diff-add', tokAlphaHex(tokens, 'code-success', 0.14, base.diffAdd)),
    diffDel: tokHex(tokens, 'diff-del', tokAlphaHex(tokens, 'code-danger', 0.14, base.diffDel)),
    diffAddWord: tokHex(tokens, 'diff-add-word', tokAlphaHex(tokens, 'code-success', 0.24, base.diffAddWord)),
    diffDelWord: tokHex(tokens, 'diff-del-word', tokAlphaHex(tokens, 'code-danger', 0.24, base.diffDelWord)),
    syntaxKeyword: syntax.keyword,
    syntaxString: syntax.string,
    syntaxNumber: syntax.number,
    syntaxFunction: syntax.functionName,
    syntaxType: syntax.type,
    syntaxComment: syntax.comment,

    messageUserBg: tokHex(tokens, 'message-user-bg', subtle),
    messageUserFg: tokHex(tokens, 'message-user-fg', ink),
    messageUserBorder: tokHex(tokens, 'message-user-border', lineSubtle),
    composerBg,
    composerTrayBg,
    composerBorder,
    composerFg,
    composerSendBg,
    composerSendFg,
    codeBlockHeaderBg: tokHex(tokens, 'code-block-header-bg', codeBlock),
    codeBlockHeaderFg: tokHex(tokens, 'code-block-header-fg', ink3),
    codeBlockBorder: tokHex(tokens, 'code-block-border', lineSubtle),

    terminalBg: terminal.background,
    terminalFg: terminal.foreground,
    terminalCursor: terminal.cursor,
    terminalSelection: terminal.selection,
    terminalAnsi: terminal.ansi,

    limitOk: tokHex(tokens, 'limit-ok', control !== base.control ? control : base.limitOk),
    limitWarn: tokHex(tokens, 'limit-warn', warning !== base.warning ? warning : base.limitWarn),
    limitBad: tokHex(tokens, 'limit-bad', danger !== base.danger ? danger : base.limitBad),
    ringTrack: line,
    usageGreen: tokHex(tokens, 'usage-green', success !== base.success ? success : base.usageGreen),
    usageBlue: tokHex(tokens, 'usage-blue', control !== base.control ? control : base.usageBlue),
    usageOrange: tokHex(tokens, 'usage-orange', att !== base.att ? att : base.usageOrange),
    usageRed: tokHex(tokens, 'usage-red', danger !== base.danger ? danger : base.usageRed),

    radii,
  };
}

/**
 * Always returns the built-in Kettu palette following color mode only.
 * Use on protected trust and security surfaces (pairing, sign-in, security lock,
 * destructive confirmations, and broken-theme error recovery).
 */
export function resolveProtectedPalette(dark: boolean): ThemePalette {
  return dark ? DARK_PALETTE : LIGHT_PALETTE;
}

export function resolvePalette(dark: boolean): ThemePalette {
  if (activeThemeOverrides === null) {
    return dark ? DARK_PALETTE : LIGHT_PALETTE;
  }
  if (dark) {
    if (cachedDarkPalette === null) {
      cachedDarkPalette = buildOverriddenPalette(
        DARK_PALETTE,
        activeThemeOverrides.dark,
        activeThemeOverrides.darkRadii ?? BUILTIN_THEME_RADII,
        true,
      );
    }
    return cachedDarkPalette;
  }
  if (cachedLightPalette === null) {
    cachedLightPalette = buildOverriddenPalette(
      LIGHT_PALETTE,
      activeThemeOverrides.light,
      activeThemeOverrides.lightRadii ?? BUILTIN_THEME_RADII,
      false,
    );
  }
  return cachedLightPalette;
}

export function kettuThemePreview(dark: boolean): ThemePreviewColors {
  const base = dark ? DARK_PALETTE : LIGHT_PALETTE;
  return {
    app: base.desk,
    card: base.card,
    subtle: base.subtle,
    ink: base.ink,
    ink2: base.ink2,
    accent: base.control,
    fox: base.fox,
    line: base.line,
  };
}

function previewPickHex(tokens: Record<string, string>, keys: ReadonlyArray<string>, fallback: string): string {
  for (let i = 0; i < keys.length; i++) {
    const raw = tokens[keys[i]];
    if (raw !== undefined && raw.trim().length > 0) {
      const parsed = parseThemeColorOrGradientFallback(raw);
      if (parsed !== undefined) return rgbaToArkHex(parsed);
    }
    const viaFallback = resolveThemeColorToken(tokens, keys[i]);
    if (viaFallback !== undefined) return rgbaToArkHex(viaFallback);
  }
  return fallback;
}

export function resolveThemePreviewColors(
  tokens: Record<string, string>,
  dark: boolean,
): ThemePreviewColors {
  const base = dark ? DARK_PALETTE : LIGHT_PALETTE;
  return {
    app: previewPickHex(tokens, ['bg-app', 'bg-sidebar'], base.desk),
    card: previewPickHex(tokens, ['bg-surface', 'bg-app'], base.card),
    subtle: previewPickHex(tokens, ['bg-subtle', 'bg-sidebar', 'bg-selected'], base.subtle),
    ink: previewPickHex(tokens, ['text-primary'], base.ink),
    ink2: previewPickHex(tokens, ['text-secondary', 'text-tertiary'], base.ink2),
    accent: previewPickHex(tokens, ['primary-from', 'control-on', 'attention', 'attention-dot'], base.control),
    fox: previewPickHex(tokens, ['attention-dot', 'attention', 'primary-to', 'primary-from'], base.fox),
    line: previewPickHex(tokens, ['border-default', 'border-subtle'], base.line),
  };
}

export function resolveInstalledThemePreview(
  theme: InstalledTheme,
  dark: boolean,
): ThemePreviewColors {
  if (theme.builtin || theme.id === KETTU_THEME_BUILTIN_ID) {
    return kettuThemePreview(dark);
  }
  const manifest = manifestOfInstalledTheme(theme);
  if (manifest !== null) {
    const pinned = themePinnedMode(manifest);
    const mode = pinned ?? (dark ? 'dark' : 'light');
    return resolveThemePreviewColors(resolveThemeRawColors(manifest, mode), mode === 'dark');
  }
  return resolveThemePreviewColors(dark ? theme.theme.dark : theme.theme.light, dark);
}

export function resolveMarketThemePreview(
  summary: MarketThemeSummary | null | undefined,
  dark: boolean,
): ThemePreviewColors {
  if (summary === null || summary === undefined) {
    return kettuThemePreview(dark);
  }
  const pinned = marketThemePinnedMode(summary);
  const mode = pinned ?? (dark ? 'dark' : 'light');
  return resolveThemePreviewColors(marketThemePreviewColors(summary, mode), mode === 'dark');
}

export function resolveCatalogThemePreview(
  theme: CatalogTheme,
  dark: boolean,
): ThemePreviewColors {
  return resolveThemePreviewColors(dark ? theme.dark : theme.light, dark);
}
