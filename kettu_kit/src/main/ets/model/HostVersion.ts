// Tells whether a computer's Kettu has a feature, from the version it reports.

const VERSION: RegExp = /^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/;

/**
 * Whether a host reporting `version` is at `since` (`x.y.z`) or later. An unknown version, a
 * non-semver one and a dev build (`0.0.0`) count as new; a pre-release of `since` is before it.
 */
export function hostIsSince(version: string | undefined, since: string): boolean {
  const trimmed = (version ?? '').trim().replace(/^[vV]/, '');
  if (trimmed.length === 0 || trimmed === '0.0.0' || trimmed.startsWith('0.0.0-')) return true;
  const match = VERSION.exec(trimmed);
  const least = VERSION.exec(since);
  if (match === null || least === null) return true;
  for (let i = 1; i <= 3; i++) {
    const have = Number(match[i]);
    const need = Number(least[i]);
    if (have !== need) return have > need;
  }
  return (match[4] ?? '').length === 0;
}
