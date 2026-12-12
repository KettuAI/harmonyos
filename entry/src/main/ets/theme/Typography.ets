// Scalable typography ramp matching Kettu's 7 mobile text sizes, plus the
// KettuType styles and bundled font families shared with Kettu for Android.

export const TEXT_SCALE_STEPS: number[] = [0.85, 0.92, 1.0, 1.08, 1.16, 1.24, 1.32];

// The system font size scale (Configuration.fontSizeScale), kept by EntryAbility. Numbers passed
// to fontSize render in fp, which the system scale multiplies on top of.
let systemFontScale: number = 1;

// True while the text size follows the system (no size picked on Appearance). A pinned size is
// compensated for the fp scale so a fixed step renders at the same size whatever the system says,
// as a pinned Dynamic Type size does on iOS.
let textSizePinned: boolean = false;

export function setSystemFontScale(scale: number): void {
  systemFontScale = scale > 0 ? scale : 1;
}

export function setTextSizePinned(pinned: boolean): void {
  textSizePinned = pinned;
}

export function scaledFont(baseFp: number, stepIndex: number): number {
  const clamped = Math.max(0, Math.min(TEXT_SCALE_STEPS.length - 1, stepIndex));
  const compensation = textSizePinned ? 1 / systemFontScale : 1;
  // shortcut: a system font size change while a size is pinned keeps the stale compensation until
  // the next re-render; upgrade to a reactive re-render trigger if it ever bothers anyone.
  return Math.round(baseFp * TEXT_SCALE_STEPS[clamped] * compensation * 10) / 10;
}

/** The slider step nearest to the system scale, where the thumb sits while it follows the system. */
export function systemScaleStepIndex(scale: number = systemFontScale): number {
  let best = 0;
  for (let i = 1; i < TEXT_SCALE_STEPS.length; i++) {
    if (Math.abs(TEXT_SCALE_STEPS[i] - scale) < Math.abs(TEXT_SCALE_STEPS[best] - scale)) {
      best = i;
    }
  }
  return best;
}

// Bundled fonts (SIL OFL 1.1) registered in Index.aboutToAppear from rawfile/fonts.
export const SERIF_FONT_FAMILY: string = 'Source Serif 4';
export const MONO_FONT_FAMILY: string = 'JetBrains Mono';

export type ReadingFontChoice = 'system' | 'serif' | 'mono';

export const KETTU_READING_FONT_KEY: string = 'kettu.readingFont';

let currentReadingFont: ReadingFontChoice = 'system';

export function normalizeReadingFontChoice(raw: string): ReadingFontChoice {
  if (raw === 'serif') return 'serif';
  if (raw === 'mono') return 'mono';
  return 'system';
}

export function setActiveReadingFont(choice: ReadingFontChoice): void {
  currentReadingFont = choice;
  try {
    AppStorage.setOrCreate(KETTU_READING_FONT_KEY, choice);
  } catch {
    // Ignore when called outside UI ability context (e.g. unit tests).
  }
}

export function activeReadingFont(): ReadingFontChoice {
  return currentReadingFont;
}

export function readingFontFamily(choice?: ReadingFontChoice): string {
  const effective = choice !== undefined ? choice : currentReadingFont;
  if (effective === 'serif') return SERIF_FONT_FAMILY;
  if (effective === 'mono') return MONO_FONT_FAMILY;
  return '';
}

export interface KettuTextStyle {
  size: number;
  lineHeight: number;
}

// 1:1 with KettuType in Kettu for Android (KettuTheme.kt).
export class KettuType {
  static readonly body: KettuTextStyle = { size: 16, lineHeight: 23 };
  static readonly facts: KettuTextStyle = { size: 13, lineHeight: 18 };
  static readonly section: KettuTextStyle = { size: 13.5, lineHeight: 18 };
  static readonly buttonSmall: KettuTextStyle = { size: 13.5, lineHeight: 18 };
  static readonly button: KettuTextStyle = { size: 15, lineHeight: 20 };
  static readonly tag: KettuTextStyle = { size: 11, lineHeight: 14 };
  static readonly code: KettuTextStyle = { size: 13, lineHeight: 19 };
}
