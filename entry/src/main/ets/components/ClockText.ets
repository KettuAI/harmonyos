// When something happened, in the short words of a row.

import type { KettuStrings } from '../theme/Strings';

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/** Just now, minutes, HH:mm today, days this week, else M/d. */
export function formatRelativeClock(epochMs: number, strings: KettuStrings): string {
  if (epochMs <= 0) return '';
  const diffSec = Math.max(0, Math.floor((Date.now() - epochMs) / 1000));
  if (diffSec < 60) return strings.homeNow;
  if (diffSec < 3600) return strings.homeMinutes.replace('%d', `${Math.floor(diffSec / 60)}`);
  const d = new Date(epochMs);
  if (diffSec < 86400) return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
  if (diffSec < 7 * 86400) return strings.homeDays.replace('%d', `${Math.floor(diffSec / 86400)}`);
  return `${d.getMonth() + 1}/${d.getDate()}`;
}
