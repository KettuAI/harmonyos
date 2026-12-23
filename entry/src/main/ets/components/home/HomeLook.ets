// What every row of Home reads to draw itself, handed down as one plain object. A row is made
// again when it changes, through the row's key, so nothing here needs to be watched.

import type { HomeRowEnd, HostSummary } from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import { fillIn, homeWords } from '../../theme/HomeWords';
import type { HomeWords } from '../../theme/HomeWords';
import type { ThemePalette } from '../../theme/Palette';
import type { AppLanguage } from '../../theme/Strings';
import { scaledFont } from '../../theme/Typography';

export class HomeLook {
  readonly palette: ThemePalette;
  readonly isDark: boolean;
  readonly lang: AppLanguage;
  readonly textSizeIndex: number;
  readonly reduceMotion: boolean;
  readonly words: HomeWords;
  /** Changes with anything above. */
  readonly id: string;

  constructor(palette: ThemePalette, isDark: boolean, lang: AppLanguage, textSizeIndex: number, reduceMotion: boolean) {
    this.palette = palette;
    this.isDark = isDark;
    this.lang = lang;
    this.textSizeIndex = textSizeIndex;
    this.reduceMotion = reduceMotion;
    this.words = homeWords(lang);
    this.id = [isDark, lang, textSizeIndex, reduceMotion, scaledFont(16, textSizeIndex), palette.app, palette.ink,
      palette.ink3, palette.control, palette.selected, palette.attDot].join('/');
  }

  font(size: number): number {
    return scaledFont(size, this.textSizeIndex);
  }
}

/** The shortest a row can say when: "Now", "4m", "3h", "2d", then the day. */
export function briefTime(at: number, nowMs: number, words: HomeWords, lang: AppLanguage): string {
  const seconds = (nowMs - at) / 1000;
  if (seconds < 60) return words.now;
  if (seconds < 3600) return fillIn(words.minutes, Math.floor(seconds / 60));
  if (seconds < 86400) return fillIn(words.hours, Math.floor(seconds / 3600));
  if (seconds < 7 * 86400) return fillIn(words.days, Math.floor(seconds / 86400));
  const date = new Date(at);
  if (lang === 'zh-CN') return `${date.getMonth() + 1}月${date.getDate()}日`;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return `${months[date.getMonth()]} ${date.getDate()}`;
}

/** What a row's end says in words, for its key and its time. */
export function endText(end: HomeRowEnd, nowMs: number, look: HomeLook): string {
  if (end.kind === 'time') {
    const at = end.at ?? 0;
    return end.step ?? (at > 0 ? briefTime(at, nowMs, look.words, look.lang) : '');
  }
  if (end.kind === 'pull') return `${end.pullNumber}`;
  return end.step ?? '';
}

export function endKey(end: HomeRowEnd, nowMs: number, look: HomeLook): string {
  return `${end.kind}:${endText(end, nowMs, look)}:${end.pullState ?? ''}:${end.unread === true ? 1 : 0}`;
}

/** Not connected and not on its way: what is shown of it is this device's saved copy. */
export function hostIsAway(store: AppStore, host: HostSummary | undefined): boolean {
  if (host === undefined) return true;
  return !store.isHostConnected(host.id) && host.signal !== 'connecting' && host.signal !== 'reconnecting';
}
