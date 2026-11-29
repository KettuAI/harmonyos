// Scalable typography ramp matching Kettu's 7 mobile text sizes, plus the
// KettuType styles and bundled font families shared with Kettu for Android.

export const TEXT_SCALE_STEPS: number[] = [0.85, 0.92, 1.0, 1.08, 1.16, 1.24, 1.32];

export function scaledFont(baseFp: number, stepIndex: number): number {
  const clamped = Math.max(0, Math.min(TEXT_SCALE_STEPS.length - 1, stepIndex));
  return Math.round(baseFp * TEXT_SCALE_STEPS[clamped] * 10) / 10;
}

// Bundled fonts (SIL OFL 1.1) registered in Index.aboutToAppear from rawfile/fonts.
export const SERIF_FONT_FAMILY: string = 'Source Serif 4';
export const MONO_FONT_FAMILY: string = 'JetBrains Mono';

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
