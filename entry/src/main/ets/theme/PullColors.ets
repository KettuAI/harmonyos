// A pull request's state in the colors GitHub gives it.

export function pullRequestColor(state: string | undefined, isDark: boolean): string {
  switch (state) {
    case 'merged': return isDark ? '#A371F7' : '#8250DF';
    case 'closed': return isDark ? '#F85149' : '#CF222E';
    case 'draft': return isDark ? '#8B949E' : '#6E7781';
    default: return isDark ? '#3FB950' : '#1A7F37';
  }
}

/** `color` (#RRGGBB) at `alpha` 0..1. */
export function withAlpha(color: string, alpha: number): string {
  const rgb = color.length === 9 ? color.substring(3) : color.substring(1);
  const a = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).toUpperCase();
  return `#${a.length < 2 ? '0' + a : a}${rgb}`;
}
