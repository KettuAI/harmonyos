import type { IconPathData } from './KettuIconData';

export const SESSION_ICON_PATHS: Map<string, IconPathData[]> = new Map<string, IconPathData[]>([
  ['terminal', [
    { d: 'M3 6 Q3 4 5 4 H19 Q21 4 21 6 V18 Q21 20 19 20 H5 Q3 20 3 18 Z M7 9 L10 12 L7 15 M12 15 H17', strokeWidth: 1.6, filled: false },
  ]],
  ['brain', [
    { d: 'M12 5 C10 1 5 3 5 7 C2 8 2 13 5 14 C4 19 8 21 12 18 C16 21 20 19 19 14 C22 13 22 8 19 7 C19 3 14 1 12 5 Z M12 5 V18 M5 7 Q9 7 9 10 M19 7 Q15 7 15 10 M5 14 L8 13 M19 14 L16 13', strokeWidth: 1.6, filled: false },
  ]],
  ['clock', [
    { d: 'M12 3 A9 9 0 1 1 11.99 3 Z M12 7 V12 L15 14', strokeWidth: 1.7, filled: false },
  ]],
  ['trash', [
    { d: 'M5 6 H19 M9 6 V4 H15 V6 M7 6 L8 20 H16 L17 6 M10 10 V16 M14 10 V16', strokeWidth: 1.6, filled: false },
  ]],
  ['camera', [
    { d: 'M4 7 H8 L10 4 H14 L16 7 H20 Q21 7 21 9 V18 Q21 20 19 20 H5 Q3 20 3 18 V9 Q3 7 4 7 Z M12 10 A3 3 0 1 1 11.99 10 Z', strokeWidth: 1.6, filled: false },
  ]],
  ['plug', [
    { d: 'M9 3 V8 M15 3 V8 M6 8 H18 M8 8 V12 A4 4 0 0 0 16 12 V8 M12 16 V21', strokeWidth: 1.7, filled: false },
  ]],
  ['windows', [
    { d: 'M3 5 L11 4 V11 H3Z M12 4 L21 3 V11 H12Z M3 12 H11 V20 L3 19Z M12 12 H21 V21 L12 20Z', strokeWidth: 0, filled: true },
  ]],
  ['send-up', [
    { d: 'M12 19 V5 M6 11 L12 5 L18 11', strokeWidth: 2.4, filled: false },
  ]],
]);
