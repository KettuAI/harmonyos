// 1:1 port of Kettu's light and dark color tokens from Kettu for iOS (Palette.swift).
// Colors carry strict semantic meaning:
// - Fox orange: agent working or waiting for user
// - Blue: interactive controls & primary actions
// - Green: done / allowed / online
// - Amber: warnings & 70% plan limits
// - Red: failures & destructive actions
// - Violet: Auto permission mode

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

export function resolvePalette(dark: boolean): ThemePalette {
  return dark ? DARK_PALETTE : LIGHT_PALETTE;
}
