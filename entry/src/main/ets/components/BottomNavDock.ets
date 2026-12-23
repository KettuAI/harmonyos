// Floating Liquid Glass bottom navigation dock + detached New Session circle for phones
// and folded screens, resolving harmonyos#121 ("底部导航栏太靠上了").
//
// Root cause of harmonyos#121:
// 1) HdsTabs.barFloatingStyle internally offsets above TYPE_NAVIGATION_INDICATOR (~28 vp),
//    so passing `barBottomMargin: this.bottomInset + 12` double-applied bottomInset (~68 vp).
// 2) On edge-to-edge full-screen windows, TYPE_NAVIGATION_INDICATOR already includes ~12–14 vp
//    of visual breathing room above the 4–5 vp gesture pill. Placing a floating dock at
//    `bottomInset + 12` floats it 40+ vp off the bottom edge instead of the hi-fi 22–26 vp.
//
// The metric helpers here apply the inset once, for the tab bar, the bar over it and the pages under it.

export const BOTTOM_DOCK_HEIGHT: number = 56;

/**
 * Single-applied bottom offset (vp from physical screen bottom) for a custom floating dock
 * mounted inside an edge-to-edge full-screen container (which does NOT apply bottomInset padding).
 * - Classic 3-button nav bar (`systemBottomInset > 0`): sits 10 vp above the nav bar buttons.
 * - Gesture indicator pill (`navIndicatorInset > 0`, ~28 vp on phones, ~20 vp on tablets):
 *   sits cleanly ~10 vp above the visual pill (`max(16, navIndicatorInset - 4)` -> 24 vp on phone,
 *   matching iOS 24 pt & Android 26 dp hi-fi specs).
 * - Desktop / 2-in-1 (`0` inset): sits 16 vp from the bottom edge.
 */
function computeDockBottomOffset(
  bottomInset: number,
  systemBottomInset: number = 0,
  navIndicatorInset: number = 0,
): number {
  const safeSys = Number.isFinite(systemBottomInset) && systemBottomInset > 0 ? systemBottomInset : 0;
  const safeNav = Number.isFinite(navIndicatorInset) && navIndicatorInset > 0 ? navIndicatorInset : 0;
  const safeFallback = Number.isFinite(bottomInset) && bottomInset > 0 ? bottomInset : 0;

  if (safeSys > 0) {
    return Math.round(safeSys + 10);
  }
  if (safeNav > 0) {
    return Math.max(16, Math.round(safeNav - 4));
  }
  if (safeFallback >= 38) {
    // Heuristic for callers passing only legacy `BOTTOM_INSET_KEY`: >= 38 vp indicates 3-button bar.
    return Math.round(safeFallback + 8);
  }
  if (safeFallback > 0) {
    return Math.max(16, Math.round(safeFallback - 4));
  }
  return 16;
}

/**
 * Safe `barBottomMargin` for `HdsTabs.barFloatingStyle` in `Index.ets` (fixes harmonyos#121).
 * On edge-to-edge full-screen windows (`setWindowLayoutFullScreen(true)`), `HdsTabs` positions
 * the floating bar relative to the bottom of the `HdsTabs` viewport and requires a `vp` length.
 * Returning `computeDockBottomOffset(...) - 4` (clamped >= 16 vp on gesture phones -> ~20 vp,
 * or `systemBottomInset + 10` on 3-button nav) keeps the floating Liquid Glass dock cleanly
 * above the gesture indicator pill without floating too high or colliding with it.
 */
export function computeHdsTabBarBottomMargin(
  bottomInset: number,
  systemBottomInset: number = 0,
  navIndicatorInset: number = 0,
): number {
  const safeSys = Number.isFinite(systemBottomInset) && systemBottomInset > 0 ? systemBottomInset : 0;
  if (safeSys > 0) {
    return Math.round(safeSys + 10);
  }
  const offset = computeDockBottomOffset(bottomInset, systemBottomInset, navIndicatorInset);
  return Math.max(16, offset - 4);
}

/** Bottom margin for the floating `RequestBar` positioned directly above the bottom dock. */
export function computeRequestBarBottomOffset(
  bottomInset: number,
  systemBottomInset: number = 0,
  navIndicatorInset: number = 0,
): number {
  return BOTTOM_DOCK_HEIGHT + computeHdsTabBarBottomMargin(bottomInset, systemBottomInset, navIndicatorInset) + 10;
}

/** Scrollable content bottom clearance so list items never hide under the dock or RequestBar. */
export function computeDockContentClearance(
  bottomInset: number,
  requestBarHeight: number = 0,
  systemBottomInset: number = 0,
  navIndicatorInset: number = 0,
): number {
  const extraReq = Number.isFinite(requestBarHeight) && requestBarHeight > 0 ? requestBarHeight : 0;
  return BOTTOM_DOCK_HEIGHT + computeHdsTabBarBottomMargin(bottomInset, systemBottomInset, navIndicatorInset) + 20 + extraReq;
}
