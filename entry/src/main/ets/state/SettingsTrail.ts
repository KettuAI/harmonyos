// The way back inside You: the pages under the one that shows, in the order they were opened. A page opened from
// outside, such as from search, has none under it.

export interface SettingsPlace<Page> {
  page: Page;
  trail: Page[];
}

/** The trail after another page opens over `from`. */
export function settingsForward<Page>(trail: Page[], from: Page): Page[] {
  return trail.concat([from]);
}

/**
 * Where back leads, or undefined when it leaves You. Beside its list, `beside`, the list itself is no page to go
 * back to.
 */
export function settingsBack<Page>(trail: Page[], beside: boolean): SettingsPlace<Page> | undefined {
  if (trail.length === 0 || (beside && trail.length === 1)) return undefined;
  return { page: trail[trail.length - 1], trail: trail.slice(0, trail.length - 1) };
}

/** How far down each page of You was left: one that is opened starts at its top, one gone back to keeps its place. */
export class SettingsScroll<Page> {
  private offsets: Map<Page, number> = new Map();

  opened(page: Page): void {
    this.offsets.delete(page);
  }

  moved(page: Page, offset: number): void {
    // Pulled past the top, a page reports less than nothing.
    this.offsets.set(page, Math.max(0, offset));
  }

  offsetOf(page: Page): number {
    return this.offsets.get(page) ?? 0;
  }

  clear(): void {
    this.offsets.clear();
  }
}
