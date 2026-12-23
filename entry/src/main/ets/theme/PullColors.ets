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

/** `ink` (#AARRGGBB) as it looks laid over the solid `ground` (#RRGGBB); `ink` itself over anything else. */
export function laidOver(ground: string, ink: string): string {
  if (ground.length !== 7 || ink.length !== 9) return ink;
  const part = (color: string, at: number): number => parseInt(color.substring(at, at + 2), 16);
  const alpha = part(ink, 1) / 255;
  let out = '#';
  for (let i = 0; i < 3; i++) {
    const mixed = Math.round(part(ground, 1 + i * 2) * (1 - alpha) + part(ink, 3 + i * 2) * alpha);
    out += mixed.toString(16).padStart(2, '0');
  }
  return out;
}
