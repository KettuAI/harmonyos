// When a computer was last there, in the words the lists use.

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

function daysBefore(at: number, now: number): number {
  const day = new Date(at);
  const today = new Date(now);
  const from = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime();
  const to = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime();
  return Math.round((to - from) / 86400000);
}

export function clockTime(at: number, zh: boolean): string {
  const date = new Date(at);
  const hours = date.getHours();
  if (zh) return `${pad2(hours)}:${pad2(date.getMinutes())}`;
  return `${hours % 12 === 0 ? 12 : hours % 12}:${pad2(date.getMinutes())} ${hours < 12 ? 'AM' : 'PM'}`;
}

export function shortDate(at: number, zh: boolean): string {
  const date = new Date(at);
  if (zh) return `${date.getMonth() + 1}月${date.getDate()}日`;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return `${months[date.getMonth()]} ${date.getDate()}`;
}

/** "6:12 PM" today, "yesterday, 6:12 PM", else the date. */
export function seenTime(at: number, now: number, zh: boolean): string {
  const days = daysBefore(at, now);
  if (days <= 0) return clockTime(at, zh);
  if (days === 1) return zh ? `昨天 ${clockTime(at, zh)}` : `yesterday, ${clockTime(at, zh)}`;
  return shortDate(at, zh);
}

/** The time today, "Yesterday", else the date. */
export function asOfTime(at: number, now: number, zh: boolean): string {
  const days = daysBefore(at, now);
  if (days <= 0) return clockTime(at, zh);
  if (days === 1) return zh ? '昨天' : 'Yesterday';
  return shortDate(at, zh);
}

/** "Now", "4 min", "3 h" today, "Yesterday", else the date. */
export function shortSince(at: number, now: number, zh: boolean): string {
  const seconds = (now - at) / 1000;
  if (seconds < 60) return zh ? '刚刚' : 'Now';
  if (seconds < 3600) return `${Math.floor(seconds / 60)} ${zh ? '分钟' : 'min'}`;
  const days = daysBefore(at, now);
  if (days <= 0) return `${Math.floor(seconds / 3600)} ${zh ? '小时' : 'h'}`;
  if (days === 1) return zh ? '昨天' : 'Yesterday';
  return shortDate(at, zh);
}
