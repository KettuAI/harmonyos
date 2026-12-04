// Native origami Bot avatar geometry, palette color-mixing, and state animation engine.
// Ported 1:1 from Kettu desktop (src/renderer/src/features/bots/bot-figures.ts,
// bot-figure.tsx, bot-figure.css, tokens.css, and turn-dot-patterns.ts).
// Pure ArkTS-strict TypeScript (no DOM or Node globals).

import type { BotAvatarPalette, BotAvatarPreset, BotStatus } from './BotModels';
import { resolveBotAvatarPreset } from './BotModels';

export type FigureTone = 'l' | 'ml' | 'm' | 'md' | 'd' | 'dd' | 'w' | 'w2' | 'ink' | 'beak';
export type FigureLineKind = 'pleat' | 'curl' | 'spiral' | 'spout';
export type FigureState = 'idle' | 'working' | 'needs' | 'paused' | 'done';
export type FigureMotionMode = 'still' | 'once' | 'infinite';

export const BOT_FIGURE_DONE_MS: number = 1800;

export interface FigurePoint {
  x: number;
  y: number;
}

export interface FigurePathCmd {
  op: 'M' | 'L' | 'Q';
  x: number;
  y: number;
  cx: number;
  cy: number;
}

export interface FigurePolyNode {
  k: 'poly';
  tone: FigureTone;
  points: number[]; // flat [x0, y0, x1, y1, ...]
}

export interface FigureLineNode {
  k: 'line';
  kind: FigureLineKind;
  cmds: FigurePathCmd[];
}

export interface FigureDropNode {
  k: 'drop';
  cx: number;
  cy: number;
  r: number;
}

export interface FigureEyesNode {
  k: 'eyes';
  at: FigurePoint[];
  r: number;
}

export interface FigurePartNode {
  k: 'part';
  name: string;
  ox: number;
  oy: number;
  kids: FigureNode[];
}

export type FigureNode =
  | FigurePolyNode
  | FigureLineNode
  | FigureDropNode
  | FigureEyesNode
  | FigurePartNode;

export interface BotFigureSpec {
  fit: number;
  atX: number;
  atY: number;
  poseX: number;
  poseY: number;
  loopX: number;
  loopY: number;
  nodes: FigureNode[];
}

export interface BotFigureFrameBox {
  fit: number;
  tx: number;
  ty: number;
}

export interface BotFigureColors {
  bg: string;
  fg: string;
  paper: string;
  l: string;
  ml: string;
  m: string;
  md: string;
  d: string;
  dd: string;
  w: string;
  w2: string;
  ink: string;
  beak: string;
  spout: string;
  light: string;
}

export interface FigureTransform {
  /** Translate in tile-width percentage units (e.g. -6 means -6% of tile size). */
  txPct: number;
  tyPct: number;
  /** Rotation in degrees. */
  rotDeg: number;
  scaleX: number;
  scaleY: number;
  /** Optional post-rotation translate in tile percentage units (for CSS `rotate(...) translate(...)`). */
  postTxPct: number;
  postTyPct: number;
}

export interface FigurePartState {
  pose: FigureTransform;
  anim: FigureTransform;
  opacity: number;
}

export interface FigureZFloat {
  opacity: number;
  txPct: number;
  tyPct: number;
}

export interface EvaluatedFigureFrame {
  glowOpacity: number;
  bodyPose: FigureTransform;
  bodyLoop: FigureTransform;
  lookTxPct: number;
  eyeScaleX: number;
  eyeScaleY: number;
  dotScaleY: number;
  dotOpacity: number;
  closedOpacity: number;
  happyOpacity: number;
  markInScale: number;
  markInOpacity: number;
  needsPingScale: number;
  zFirst: FigureZFloat;
  zSecond: FigureZFloat;
  parts: Map<string, FigurePartState>;
}

// MARK: - Palette & Color Mixing (tokens.css & bot-figure.css)

const COLOR_LIGHT = '#FFFFFF';
const COLOR_WARM = '#FFF3C4';
const COLOR_INK = '#1C1B18';
const COLOR_PAPER = '#FFFAF4';
const COLOR_PAPER_2 = '#EFE5DA';
const COLOR_SPOUT = '#8FB5FF';
const COLOR_BEAK = '#F5B000';

function parseHexByte(hex: string, offset: number): number {
  return parseInt(hex.substring(offset, offset + 2), 16);
}

function toHexByte(n: number): string {
  const clamped = Math.max(0, Math.min(255, Math.round(n)));
  const s = clamped.toString(16).toUpperCase();
  return s.length < 2 ? `0${s}` : s;
}

/** Exact CSS `color-mix(in srgb, base weight%, target)` hex result. */
export function mixSrgbHex(baseHex: string, weightPercent: number, targetHex: string): string {
  const a = baseHex.startsWith('#') ? baseHex.substring(1) : baseHex;
  const b = targetHex.startsWith('#') ? targetHex.substring(1) : targetHex;
  const w = Math.max(0, Math.min(100, weightPercent)) / 100;
  const r = parseHexByte(a, 0) * w + parseHexByte(b, 0) * (1 - w);
  const g = parseHexByte(a, 2) * w + parseHexByte(b, 2) * (1 - w);
  const bl = parseHexByte(a, 4) * w + parseHexByte(b, 4) * (1 - w);
  return `#${toHexByte(r)}${toHexByte(g)}${toHexByte(bl)}`;
}

export function botAvatarPaperColor(palette: BotAvatarPalette): string {
  switch (palette) {
    case 'slate': return '#5D6E84';
    case 'sage': return '#2E9E64';
    case 'indigo': return '#4F5BE6';
    case 'amber': return '#F2A516';
    case 'rose': return '#E8457A';
    case 'cyan': return '#169CB8';
    case 'plum': return '#9455D0';
    default: return '#FA5615'; // fox
  }
}

export function botAvatarTileBg(palette: BotAvatarPalette, isDark: boolean): string {
  switch (palette) {
    case 'slate': return isDark ? '#252A32' : '#EFF1F5';
    case 'sage': return isDark ? '#1C2E24' : '#EAF4EE';
    case 'indigo': return isDark ? '#22253A' : '#EEF0FF';
    case 'amber': return isDark ? '#312819' : '#FDF5E4';
    case 'rose': return isDark ? '#361F27' : '#FDEEF2';
    case 'cyan': return isDark ? '#192D33' : '#E8F5F8';
    case 'plum': return isDark ? '#2C2136' : '#F5EFFA';
    default: return isDark ? '#362219' : '#FFF0E8'; // fox
  }
}

export function botAvatarTileFg(palette: BotAvatarPalette, isDark: boolean): string {
  switch (palette) {
    case 'slate': return isDark ? '#C2CBD6' : '#3B4656';
    case 'sage': return isDark ? '#7FD4A0' : '#266945';
    case 'indigo': return isDark ? '#9CA8FF' : '#3E47B8';
    case 'amber': return isDark ? '#EBBD62' : '#8C5C00';
    case 'rose': return isDark ? '#F08CA9' : '#AB2E52';
    case 'cyan': return isDark ? '#72CFE0' : '#146375';
    case 'plum': return isDark ? '#CCA2F0' : '#6B3D96';
    default: return isDark ? '#FF9A6C' : '#C2410C'; // fox
  }
}

const COLOR_CACHE: Map<string, BotFigureColors> = new Map();

export function botFigureColors(palette: BotAvatarPalette, isDark: boolean): BotFigureColors {
  const key = `${palette}:${isDark ? 'd' : 'l'}`;
  const cached = COLOR_CACHE.get(key);
  if (cached !== undefined) return cached;
  const c = botAvatarPaperColor(palette);
  const colors: BotFigureColors = {
    bg: botAvatarTileBg(palette, isDark),
    fg: botAvatarTileFg(palette, isDark),
    paper: c,
    l: mixSrgbHex(c, 66, COLOR_LIGHT),
    ml: mixSrgbHex(c, 84, COLOR_WARM),
    m: c,
    md: mixSrgbHex(c, 86, COLOR_INK),
    d: mixSrgbHex(c, 72, COLOR_INK),
    dd: mixSrgbHex(c, 58, COLOR_INK),
    w: COLOR_PAPER,
    w2: COLOR_PAPER_2,
    ink: COLOR_INK,
    beak: COLOR_BEAK,
    spout: COLOR_SPOUT,
    light: COLOR_LIGHT,
  };
  COLOR_CACHE.set(key, colors);
  return colors;
}

export function figureToneHex(colors: BotFigureColors, tone: FigureTone): string {
  switch (tone) {
    case 'l': return colors.l;
    case 'ml': return colors.ml;
    case 'm': return colors.m;
    case 'md': return colors.md;
    case 'd': return colors.d;
    case 'dd': return colors.dd;
    case 'w': return colors.w;
    case 'w2': return colors.w2;
    case 'ink': return colors.ink;
    case 'beak': return colors.beak;
  }
}

export function figureLineStrokeHex(colors: BotFigureColors, kind: FigureLineKind): string {
  switch (kind) {
    case 'pleat': return colors.w2;
    case 'curl': return colors.ml;
    case 'spiral': return colors.ml;
    case 'spout': return colors.spout;
  }
}

export function figureLineWidth(kind: FigureLineKind): number {
  switch (kind) {
    case 'pleat': return 1.3;
    case 'curl': return 2.6;
    case 'spiral': return 4.6;
    case 'spout': return 2.6;
  }
}

// MARK: - Geometry Parsing & Twelve Origami Figures

function parsePoints(pts: string): number[] {
  const tokens = pts.trim().split(/[\s,]+/);
  const out: number[] = [];
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i].length > 0) {
      out.push(Number(tokens[i]));
    }
  }
  return out;
}

function parseSvgLinePath(d: string): FigurePathCmd[] {
  const cmds: FigurePathCmd[] = [];
  const re = /[MLVQql]|-?\d+(?:\.\d+)?/g;
  const tokens: string[] = [];
  let match: RegExpExecArray | null = re.exec(d);
  while (match !== null) {
    tokens.push(match[0]);
    match = re.exec(d);
  }
  let idx = 0;
  let curX = 0;
  let curY = 0;
  let op = '';
  while (idx < tokens.length) {
    const tok = tokens[idx];
    if (tok === 'M' || tok === 'L' || tok === 'V' || tok === 'Q' || tok === 'q' || tok === 'l') {
      op = tok;
      idx++;
    }
    if (op === 'M') {
      curX = Number(tokens[idx++]);
      curY = Number(tokens[idx++]);
      cmds.push({ op: 'M', x: curX, y: curY, cx: 0, cy: 0 });
      op = 'L';
    } else if (op === 'L') {
      curX = Number(tokens[idx++]);
      curY = Number(tokens[idx++]);
      cmds.push({ op: 'L', x: curX, y: curY, cx: 0, cy: 0 });
    } else if (op === 'l') {
      curX += Number(tokens[idx++]);
      curY += Number(tokens[idx++]);
      cmds.push({ op: 'L', x: curX, y: curY, cx: 0, cy: 0 });
    } else if (op === 'V') {
      curY = Number(tokens[idx++]);
      cmds.push({ op: 'L', x: curX, y: curY, cx: 0, cy: 0 });
    } else if (op === 'Q') {
      const cx = Number(tokens[idx++]);
      const cy = Number(tokens[idx++]);
      curX = Number(tokens[idx++]);
      curY = Number(tokens[idx++]);
      cmds.push({ op: 'Q', x: curX, y: curY, cx, cy });
    } else if (op === 'q') {
      const cx = curX + Number(tokens[idx++]);
      const cy = curY + Number(tokens[idx++]);
      curX += Number(tokens[idx++]);
      curY += Number(tokens[idx++]);
      cmds.push({ op: 'Q', x: curX, y: curY, cx, cy });
    } else {
      idx++;
    }
  }
  return cmds;
}

function poly(tone: FigureTone, pts: string): FigureNode {
  return { k: 'poly', tone, points: parsePoints(pts) };
}

function line(kind: FigureLineKind, d: string): FigureNode {
  return { k: 'line', kind, cmds: parseSvgLinePath(d) };
}

function drop(cx: number, cy: number, r: number): FigureNode {
  return { k: 'drop', cx, cy, r };
}

function part(name: string, ox: number, oy: number, kids: FigureNode[]): FigureNode {
  return { k: 'part', name, ox, oy, kids };
}

function eyes(pairs: number[][], r: number): FigureNode {
  const at: FigurePoint[] = [];
  for (let i = 0; i < pairs.length; i++) {
    at.push({ x: pairs[i][0], y: pairs[i][1] });
  }
  return { k: 'eyes', at, r };
}

function buildFiguresMap(): Map<BotAvatarPreset, BotFigureSpec> {
  const map: Map<BotAvatarPreset, BotFigureSpec> = new Map();

  map.set('whale', {
    fit: 0.92,
    atX: 54,
    atY: 58,
    poseX: 50,
    poseY: 80,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('spout', 70, 37, [
        line('spout', 'M70 35 V22 M67 35 Q63 29 59 26 M73 35 Q77 29 81 26'),
        drop(58, 24, 1.6),
        drop(82, 24, 1.6),
        drop(70, 19, 1.8),
      ]),
      part('tail', 26, 56, [
        poly('m', '20.6,35.6 28,35.4 30,51.6 15,58.6'),
        poly('l', '11,21 24.4,26.4 20.6,35.6'),
        poly('m', '24.4,26.4 39,21.4 30.6,34'),
        poly('md', '20.6,35.6 24.4,26.4 30.6,34 28,36'),
      ]),
      poly('md', '15,58.6 54.6,37 40,72.6 30.4,78.2'),
      poly('ml', '54.6,37 79,37 89.4,47.6 89.4,59 40,72.6'),
      poly('w', '89.4,59 72.6,79.4 30.4,78.2 40,72.6'),
      line('pleat', 'M81 61.3 L73 79 M71 64.1 L61 79 M61 66.8 L50 78.8'),
      eyes([[65.4, 51.6], [83.4, 51.6]], 2.3),
    ],
  });

  map.set('fox', {
    fit: 0.94,
    atX: 52,
    atY: 55,
    poseX: 60,
    poseY: 86,
    loopX: 50,
    loopY: 50,
    nodes: [
      poly('md', '44,58 66,62 62,86 42,86'),
      part('tail', 42, 80, [
        poly('w', '8,42 15,21 34,30'),
        poly('m', '8,42 34,30 42,52 52,84'),
        poly('ml', '8,42 52,84 24,84'),
        poly('md', '8,42 52,84 36,70'),
      ]),
      poly('w', '52,58 68,62 76,56 74,86 54,86'),
      poly('w2', '68,62 76,56 74,86 66,86'),
      line('pleat', 'M62 70 L58 83 M68 68 L64 84'),
      part('head', 66, 62, [
        part('earL', 49, 40, [
          poly('md', '47,21 56,32 50,40'),
          poly('d', '47,21 50,40 41,47'),
        ]),
        part('earR', 84, 40, [
          poly('md', '89,21 75,32 84,40'),
          poly('d', '89,21 84,40 92,47'),
        ]),
        poly('ml', '40,48 56,32 68,62'),
        poly('m', '56,32 75,32 68,62'),
        poly('md', '75,32 92,48 68,62'),
        eyes([[58, 50], [78, 50]], 2.1),
      ]),
    ],
  });

  map.set('elephant', {
    fit: 0.96,
    atX: 51,
    atY: 52,
    poseX: 50,
    poseY: 94,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('earL', 36, 34, [
        poly('ml', '6,40 20,16 36,20 35,40'),
        poly('m', '6,40 35,40 37,56 22,62'),
        poly('md', '6,40 22,62 9,55'),
      ]),
      part('earR', 64, 34, [
        poly('m', '94,40 80,16 64,20 65,40'),
        poly('md', '94,40 65,40 63,56 78,62'),
        poly('d', '94,40 78,62 91,55'),
      ]),
      poly('md', '33,62 50,58 49,92 30,92 27,80'),
      poly('m', '50,58 67,62 73,80 71,92 51,92'),
      poly('w', '29,86 38,92 28,92'),
      poly('w', '64,86 72,92 62,92'),
      poly('l', '36,20 50,16 52,38 38,50'),
      poly('ml', '50,16 64,20 52,38'),
      poly('md', '64,20 67,46 52,38'),
      poly('m', '38,50 52,38 67,46 60,60 44,60'),
      eyes([[44, 42], [60, 42]], 2.1),
      part('trunk', 52, 56, [
        poly('l', '46,56 57,55 60,72 52,76'),
        poly('ml', '52,76 60,72 72,70 75,76 62,80'),
        line('curl', 'M74 73 q6 -3 5 -9 q-1 -5 -6 -3 q-3 2 0 5'),
      ]),
    ],
  });

  map.set('penguin', {
    fit: 0.94,
    atX: 53,
    atY: 55,
    poseX: 50,
    poseY: 86,
    loopX: 50,
    loopY: 86,
    nodes: [
      poly('md', '26,38 49,21 52,34 42,52 38,86 22,86 22,64'),
      poly('m', '49,21 70,21 81,33 52,34'),
      poly('w', '52,34 81,33 78,62 70,86 40,86 42,52'),
      poly('w2', '42,52 52,62 48,86 40,86'),
      line('pleat', 'M58 68 L53 84 M65 66 L60 84'),
      part('flipL', 30, 46, [poly('m', '10,72 26,42 36,56')]),
      part('flipR', 71, 57, [poly('m', '70,54 83,75 68,75')]),
      poly('beak', '62,40 70,40 66,44'),
      eyes([[52, 40], [78, 40]], 2.1),
    ],
  });

  map.set('rabbit', {
    fit: 0.96,
    atX: 51,
    atY: 52,
    poseX: 51,
    poseY: 94,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('earL', 43, 40, [
        poly('m', '33,3 44,13 47,40 39,40'),
        poly('w', '35,9 42,15 44,33 40,28'),
      ]),
      part('earR', 59, 40, [
        poly('md', '70,3 60,13 56,40 64,40'),
        poly('w', '68,9 61,15 59,33 63,28'),
      ]),
      poly('m', '36,62 51,62 51,94 34,94 29,80'),
      poly('md', '51,62 66,62 73,80 68,94 51,94'),
      poly('w', '45,64 57,64 56,80 51,90 46,80'),
      poly('w', '33,88 42,94 32,94'),
      poly('w', '60,88 70,94 59,94'),
      poly('m', '41,36 61,36 51,54'),
      poly('ml', '41,36 32,50 43,62 51,54'),
      poly('md', '61,36 70,50 59,62 51,54'),
      poly('d', '43,62 51,54 59,62 51,65'),
      poly('w', '48,55 54,55 51,59'),
      eyes([[42, 49], [60, 49]], 2.1),
    ],
  });

  map.set('bear', {
    fit: 0.94,
    atX: 52,
    atY: 55,
    poseX: 51,
    poseY: 92,
    loopX: 50,
    loopY: 50,
    nodes: [
      poly('m', '34,58 51,62 48,92 32,92 28,70'),
      poly('md', '51,62 68,58 74,70 70,92 54,92'),
      poly('d', '40,58 62,58 51,74'),
      part('legL', 26, 76, [
        poly('m', '12,72 28,70 32,90 20,92 12,82'),
        poly('w', '16,78 26,78 29,88 21,91 15,85'),
      ]),
      part('legR', 78, 76, [
        poly('md', '90,72 74,70 70,90 82,92 90,82'),
        poly('w', '86,78 76,78 73,88 81,91 87,85'),
      ]),
      part('head', 51, 58, [
        part('earL', 29, 24, [
          poly('m', '20,17 26,11 36,12 38,22 30,29 21,27'),
          poly('w', '27,18 34,18 31,25'),
        ]),
        part('earR', 73, 24, [
          poly('md', '82,17 76,11 66,12 64,22 72,29 81,27'),
          poly('w', '75,18 68,18 71,25'),
        ]),
        poly('ml', '36,14 66,14 51,40'),
        poly('m', '36,14 24,26 24,46 38,58 51,40'),
        poly('md', '66,14 78,26 78,46 64,58 51,40'),
        poly('w', '41,47 51,41 61,47 58,56 51,59 44,56'),
        poly('ink', '47,45 55,45 51,50'),
        eyes([[40, 38], [62, 38]], 2.1),
      ]),
    ],
  });

  map.set('owl', {
    fit: 0.94,
    atX: 53,
    atY: 55,
    poseX: 46,
    poseY: 86,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('wingL', 30, 44, [
        poly('dd', '22,44 40,60 32,86'),
        poly('md', '22,44 32,86 10,79'),
      ]),
      poly('w', '56,45 73,57 73,80 66,86 32,86 40,60'),
      line('pleat', 'M52 66 L46 84 M60 64 L55 84 M67 64 L63 84'),
      part('wingR', 76, 46, [poly('md', '80,44 78,78 72,80 72,56')]),
      part('head', 52, 46, [
        poly('md', '18,18 38,28 66,28 86,16 76,36 28,38'),
        poly('l', '30,38 48,36 52,46 40,52 26,46'),
        poly('l', '52,36 74,36 80,46 70,54 56,46'),
        poly('m', '26,46 40,52 40,60 22,44'),
        poly('beak', '53,45 61,45 57,52'),
        eyes([[46, 42], [68, 42]], 2.1),
      ]),
    ],
  });

  map.set('lion', {
    fit: 0.94,
    atX: 52,
    atY: 54,
    poseX: 51,
    poseY: 92,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('tail', 24, 86, [
        poly('md', '16,72 21,72 26,86 22,88'),
        poly('m', '8,61 19,62 21,72 13,73'),
      ]),
      poly('m', '36,66 51,72 46,92 28,92 30,82'),
      poly('md', '51,72 66,66 72,82 74,92 56,92'),
      poly('ml', '44,68 58,68 51,86'),
      poly('w', '30,86 44,86 46,92 28,92'),
      poly('w', '56,86 70,86 74,92 56,92'),
      part('head', 51, 66, [
        part('mane', 51, 40, [
          poly('d', '30,13 51,8 51,40'),
          poly('md', '51,8 71,13 51,40'),
          poly('d', '71,13 84,28 51,40'),
          poly('md', '84,28 88,48 51,40'),
          poly('d', '88,48 78,62 51,40'),
          poly('md', '78,62 62,68 51,40'),
          poly('d', '62,68 51,72 40,68 51,40'),
          poly('md', '40,68 24,62 51,40'),
          poly('d', '24,62 14,48 51,40'),
          poly('md', '14,48 16,28 51,40'),
          poly('d', '16,28 30,13 51,40'),
        ]),
        poly('w', '26,24 36,25 27,33'),
        poly('w', '66,25 76,24 75,32'),
        poly('l', '36,26 66,26 51,46'),
        poly('l', '36,26 28,38 30,54 51,46'),
        poly('ml', '66,26 74,38 71,54 51,46'),
        poly('l', '30,54 40,62 51,64 51,46'),
        poly('ml', '71,54 62,62 51,64 51,46'),
        poly('w', '40,56 51,50 62,56 58,62 51,64 44,62'),
        poly('dd', '47,49 55,49 51,53'),
        eyes([[40, 43], [62, 43]], 2.1),
      ]),
    ],
  });

  map.set('turtle', {
    fit: 0.94,
    atX: 52,
    atY: 48,
    poseX: 50,
    poseY: 76,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('flipBL', 24, 64, [
        poly('m', '8,62 22,57 26,61 14,63'),
        poly('md', '8,80 20,66 31,67 23,76'),
      ]),
      part('flipFL', 60, 60, [poly('md', '56,58 66,58 54,74 43,84')]),
      part('flipFR', 72, 58, [poly('d', '68,58 76,56 86,76 76,72')]),
      part('head', 64, 52, [
        poly('m', '58,56 66,38 74,46 70,56'),
        poly('ml', '68,32 86,30 92,38 88,46 74,46 66,38'),
        poly('w', '74,46 88,46 80,51'),
        eyes([[79, 37], [88, 37]], 2.1),
      ]),
      poly('w', '20,57 62,55 56,63 30,66'),
      line('pleat', 'M36 58 L33 64 M46 57 L43 64 M55 57 L52 62'),
      poly('d', '10,50 19,36 26,48'),
      poly('m', '19,36 34,26 40,40 26,48'),
      poly('ml', '34,26 54,26 58,36 40,40'),
      poly('md', '54,26 66,30 72,40 58,36'),
      poly('m', '26,48 40,40 58,36 62,48 44,52'),
      poly('md', '58,36 72,40 68,52 62,48'),
      poly('d', '10,50 26,48 44,52 62,48 68,52 62,57 20,58'),
    ],
  });

  map.set('snail', {
    fit: 0.94,
    atX: 52,
    atY: 51,
    poseX: 50,
    poseY: 82,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('neck', 66, 80, [
        poly('ml', '60,52 74,34 80,44 70,80 56,80'),
        poly('w', '80,44 86,44 76,82 68,82'),
        poly('ml', '74,32 88,30 92,34 92,42 78,42'),
        eyes([[80, 36], [89, 36]], 1.9),
      ]),
      poly('m', '40,78 76,78 74,82 40,82'),
      part('shell', 35, 53, [
        poly('md', '8,46 28,24 52,24 62,36 62,66 50,82 22,82 8,66'),
        poly('d', '8,66 22,82 50,82 35,53'),
        line('spiral', 'M20 70 L20 50 L32 38 L50 38 L56 50 L52 66 L38 70 L30 62 L32 52 L42 48 L46 56 L40 60'),
      ]),
    ],
  });

  map.set('bat', {
    fit: 0.96,
    atX: 50,
    atY: 50,
    poseX: 52,
    poseY: 80,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('wingL', 44, 48, [
        poly('ml', '4,42 29,29 14,50'),
        poly('d', '29,29 20,67 14,50'),
        poly('m', '29,29 44,48 34,60 20,67'),
        poly('md', '44,48 53,80 34,60'),
      ]),
      part('wingR', 56, 48, [
        poly('m', '96,42 71,29 86,50'),
        poly('dd', '71,29 80,67 86,50'),
        poly('md', '71,29 56,48 66,60 80,67'),
        poly('d', '56,48 47,80 66,60'),
      ]),
      poly('w', '46,51 62,51 53,80'),
      poly('w2', '53,51 62,51 53,80'),
      part('earL', 44, 34, [poly('m', '41,24 48,33 40,40')]),
      part('earR', 62, 34, [poly('md', '66,23 67,40 58,33')]),
      poly('l', '39,40 46,33 60,33 67,40 66,51 40,51'),
      eyes([[47, 43], [60, 43]], 1.9),
    ],
  });

  map.set('lamb', {
    fit: 0.94,
    atX: 52,
    atY: 53,
    poseX: 51,
    poseY: 92,
    loopX: 50,
    loopY: 50,
    nodes: [
      part('legL', 35, 78, [poly('md', '30,77 40,78 40,92 32,92')]),
      part('legM', 49, 82, [poly('m', '44,82 54,82 52,92 45,92')]),
      part('legR', 70, 78, [poly('md', '64,78 76,78 72,92 66,92')]),
      part('wool', 53, 68, [
        poly('w', '22,56 28,50 38,56 62,56 74,50 84,56 86,68 74,78 60,80 40,80 24,76 20,66'),
        poly('w2', '62,56 74,50 84,56 86,68 74,78 60,80 66,66'),
        poly('w2', '24,76 20,66 32,68 40,80'),
      ]),
      part('earL', 31, 42, [
        poly('m', '12,41 21,34 31,38 30,45 18,47'),
        poly('dd', '24,40 31,38 30,45 19,47'),
      ]),
      part('earR', 69, 42, [
        poly('md', '88,41 79,34 69,38 70,45 82,47'),
        poly('dd', '76,40 69,38 70,45 81,47'),
      ]),
      poly('w', '24,26 30,16 52,12 66,15 74,26 72,36 62,40 40,40 24,36'),
      poly('w2', '52,12 66,15 74,26 72,36 62,40 54,28'),
      poly('m', '32,38 46,40 50,62 38,58 34,50'),
      poly('md', '46,40 56,40 68,38 66,52 62,58 50,62'),
      poly('w', '46,53 54,53 50,57'),
      eyes([[40, 45], [59, 45]], 2.1),
    ],
  });

  return map;
}

const BOT_FIGURES_MAP: Map<BotAvatarPreset, BotFigureSpec> = buildFiguresMap();

export function botFigureSpec(preset: string | undefined): BotFigureSpec {
  const key = resolveBotAvatarPreset(preset);
  return BOT_FIGURES_MAP.get(key) ?? BOT_FIGURES_MAP.get('fox')!;
}

export function botFigureFrameBox(spec: BotFigureSpec, small: boolean): BotFigureFrameBox {
  const fit = small ? Math.min(1.06, spec.fit + 0.12) : spec.fit;
  const tx = small ? 50 : spec.atX;
  const ty = small ? 51 : spec.atY;
  return { fit, tx, ty };
}

export function botStatusToFigureState(status: BotStatus | ''): FigureState {
  switch (status) {
    case 'running': return 'working';
    case 'needs_you': return 'needs';
    case 'paused': return 'paused';
    default: return 'idle';
  }
}

/** Beat replay interval [minMs, maxMs] for resting states; null for working/done. */
export function botFigureBeatRangeMs(state: FigureState): number[] | null {
  switch (state) {
    case 'idle': return [12000, 18000];
    case 'paused': return [12000, 18000];
    case 'needs': return [4000, 6000];
    default: return null;
  }
}

// MARK: - Easing & Keyframe Evaluation (bot-figure.css)

type EasingKind = 'linear' | 'ease' | 'ease-in-out' | 'ease-out' | 'spring' | 'paused';

function sampleCubicBezier(p1x: number, p1y: number, p2x: number, p2y: number, x: number): number {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  // Newton-Raphson with bisection fallback on cubic Bezier x(t) = x
  let lo = 0;
  let hi = 1;
  let t = x;
  for (let i = 0; i < 8; i++) {
    const u = 1 - t;
    const bx = 3 * u * u * t * p1x + 3 * u * t * t * p2x + t * t * t;
    const dx = bx - x;
    if (Math.abs(dx) < 1e-4) break;
    if (dx < 0) lo = t;
    else hi = t;
    const deriv = 3 * u * u * p1x + 6 * u * t * (p2x - p1x) + 3 * t * t * (1 - p2x);
    if (Math.abs(deriv) > 1e-5) {
      const next = t - dx / deriv;
      t = next >= lo && next <= hi ? next : (lo + hi) * 0.5;
    } else {
      t = (lo + hi) * 0.5;
    }
  }
  const u = 1 - t;
  return 3 * u * u * t * p1y + 3 * u * t * t * p2y + t * t * t;
}

function ease(kind: EasingKind, t: number): number {
  const c = Math.max(0, Math.min(1, t));
  switch (kind) {
    case 'linear': return c;
    case 'ease': return sampleCubicBezier(0.25, 0.1, 0.25, 1, c);
    case 'ease-in-out': return sampleCubicBezier(0.42, 0, 0.58, 1, c);
    case 'ease-out': return sampleCubicBezier(0, 0, 0.58, 1, c);
    case 'spring': return sampleCubicBezier(0.34, 1.5, 0.6, 1, c);
    case 'paused': return sampleCubicBezier(0.45, 0, 0.25, 1, c);
  }
}

function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

export function identityTransform(): FigureTransform {
  return { txPct: 0, tyPct: 0, rotDeg: 0, scaleX: 1, scaleY: 1, postTxPct: 0, postTyPct: 0 };
}

function makeTransform(
  txPct: number = 0,
  tyPct: number = 0,
  rotDeg: number = 0,
  scaleX: number = 1,
  scaleY: number = 1,
  postTxPct: number = 0,
  postTyPct: number = 0,
): FigureTransform {
  return { txPct, tyPct, rotDeg, scaleX, scaleY, postTxPct, postTyPct };
}

function lerpTransform(a: FigureTransform, b: FigureTransform, t: number): FigureTransform {
  return {
    txPct: lerp(a.txPct, b.txPct, t),
    tyPct: lerp(a.tyPct, b.tyPct, t),
    rotDeg: lerp(a.rotDeg, b.rotDeg, t),
    scaleX: lerp(a.scaleX, b.scaleX, t),
    scaleY: lerp(a.scaleY, b.scaleY, t),
    postTxPct: lerp(a.postTxPct, b.postTxPct, t),
    postTyPct: lerp(a.postTyPct, b.postTyPct, t),
  };
}

interface ScalarKey {
  at: number;
  v: number;
}

function sampleScalarKeys(keys: ScalarKey[], p: number, easing: EasingKind): number {
  if (p <= keys[0].at) return keys[0].v;
  for (let i = 0; i < keys.length - 1; i++) {
    const a = keys[i];
    const b = keys[i + 1];
    if (p <= b.at) {
      const span = b.at - a.at;
      const local = span > 0 ? (p - a.at) / span : 1;
      return lerp(a.v, b.v, ease(easing, local));
    }
  }
  return keys[keys.length - 1].v;
}

interface TransformKey {
  at: number;
  tx: number;
  ty: number;
  rot: number;
  sx: number;
  sy: number;
}

function tk(at: number, tx: number, ty: number, rot: number, sx: number, sy: number): TransformKey {
  return { at, tx, ty, rot, sx, sy };
}

function sampleTransformKeys(keys: TransformKey[], p: number, easing: EasingKind): FigureTransform {
  if (p <= keys[0].at) {
    const k = keys[0];
    return makeTransform(k.tx, k.ty, k.rot, k.sx, k.sy);
  }
  for (let i = 0; i < keys.length - 1; i++) {
    const a = keys[i];
    const b = keys[i + 1];
    if (p <= b.at) {
      const span = b.at - a.at;
      const e = ease(easing, span > 0 ? (p - a.at) / span : 1);
      return makeTransform(
        lerp(a.tx, b.tx, e),
        lerp(a.ty, b.ty, e),
        lerp(a.rot, b.rot, e),
        lerp(a.sx, b.sx, e),
        lerp(a.sy, b.sy, e),
      );
    }
  }
  const last = keys[keys.length - 1];
  return makeTransform(last.tx, last.ty, last.rot, last.sx, last.sy);
}

/** Computes normalized animation phase [0..1], returning -1 if not yet started or already ended (unless fillBoth). */
function animPhase(
  elapsedMs: number,
  durationMs: number,
  delayMs: number,
  mode: FigureMotionMode,
  maxIterations: number,
  fillBoth: boolean = false,
): number {
  if (mode === 'still') return fillBoth ? 1 : -1;
  const local = elapsedMs - delayMs;
  if (local < 0) return fillBoth ? 0 : -1;
  const iters = mode === 'infinite' && maxIterations <= 0 ? 0 : (mode === 'once' ? 1 : maxIterations);
  if (iters > 0 && local >= durationMs * iters) {
    return fillBoth ? 1 : -1;
  }
  return (local % durationMs) / durationMs;
}

function sampleNamedKeyframe(name: string, p: number): FigureTransform {
  switch (name) {
    case 'batL':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.4, 0, 0, 24, 1, 1), tk(0.8, 0, 0, -8, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'batR':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.4, 0, 0, -24, 1, 1), tk(0.8, 0, 0, 8, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'bob':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, -2.5, 0, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'breathe':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, -1.2, 0, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'breatheY':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 0, 1, 0.9), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'flapX':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 0, 0.8, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'flickL':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.3, 0, 0, -18, 1, 1), tk(0.6, 0, 0, 0, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'flickR':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.3, 0, 0, 18, 1, 1), tk(0.6, 0, 0, 0, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'flipL':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 18, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'flipR':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, -18, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'hop':
      return sampleTransformKeys([
        tk(0, 0, 0, 0, 1, 1), tk(0.12, 0, -6, 0, 1, 1), tk(0.24, 0, 0, 0, 1, 1),
        tk(0.32, 0, -2.5, 0, 1, 1), tk(0.4, 0, 0, 0, 1, 1), tk(1, 0, 0, 0, 1, 1),
      ], p, 'ease-in-out');
    case 'hop1':
      return sampleTransformKeys([
        tk(0, 0, 0, 0, 1, 1), tk(0.3, 0, -7, 0, 1, 1), tk(0.6, 0, 0, 0, 1, 1),
        tk(0.78, 0, -2, 0, 1, 1), tk(1, 0, 0, 0, 1, 1),
      ], p, 'ease-out');
    case 'kickL':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, -12, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'kickR':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 12, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'mane':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 0, 1.06, 1.06), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'maneBig':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.4, 0, 0, 0, 1.14, 1.14), tk(0.7, 0, 0, 0, 0.98, 0.98), tk(1, 0, 0, 0, 1, 1)], p, 'ease-out');
    case 'nod':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 2.6, 3, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'paddle':
      return sampleTransformKeys([tk(0, 0, 0, -14, 1, 1), tk(0.5, 0, 0, 14, 1, 1), tk(1, 0, 0, -14, 1, 1)], p, 'ease-in-out');
    case 'peek':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.4, 3, -4, -8, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-out');
    case 'puff':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 0, 1.03, 1.03), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'spout':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 0.55), tk(0.5, 0, 0, 0, 1, 1.1), tk(1, 0, 0, 0, 1, 0.55)], p, 'ease-in-out');
    case 'spoutBig':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 0.2), tk(0.4, 0, 0, 0, 1, 1.4), tk(1, 0, 0, 0, 1, 0.9)], p, 'ease-out');
    case 'step':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, -2.5, 0, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'stretch':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, -4, 1, 1.07), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'sway':
      return sampleTransformKeys([tk(0, 0, 0, -4, 1, 1), tk(0.5, 0, 0, 4, 1, 1), tk(1, 0, 0, -4, 1, 1)], p, 'ease-in-out');
    case 'swim':
      return sampleTransformKeys([tk(0, -1.5, 0, 0, 1, 1), tk(0.5, 1.5, -1.2, 0, 1, 1), tk(1, -1.5, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'swivel':
      return sampleTransformKeys([
        tk(0, 0, 0, 0, 1, 1), tk(0.7, 0, 0, 0, 1, 1), tk(0.78, 0, 0, 10, 1, 1),
        tk(0.9, 0, 0, 10, 1, 1), tk(1, 0, 0, 0, 1, 1),
      ], p, 'ease-in-out');
    case 'toot':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.4, 0, 0, -40, 1, 1), tk(0.7, 0, 0, -30, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-out');
    case 'trunk':
      return sampleTransformKeys([tk(0, 0, 0, -10, 1, 1), tk(0.5, 0, 0, 12, 1, 1), tk(1, 0, 0, -10, 1, 1)], p, 'ease-in-out');
    case 'twitch':
      return sampleTransformKeys([
        tk(0, 0, 0, 0, 1, 1), tk(0.84, 0, 0, 0, 1, 1), tk(0.87, 0, 0, -18, 1, 1),
        tk(0.9, 0, 0, 0, 1, 1), tk(0.93, 0, 0, -12, 1, 1), tk(0.96, 0, 0, 0, 1, 1), tk(1, 0, 0, 0, 1, 1),
      ], p, 'ease-in-out');
    case 'waddle':
      return sampleTransformKeys([tk(0, 0, 0, -5, 1, 1), tk(0.5, 0, 0, 5, 1, 1), tk(1, 0, 0, -5, 1, 1)], p, 'ease-in-out');
    case 'wag':
      return sampleTransformKeys([tk(0, 0, 0, -14, 1, 1), tk(0.5, 0, 0, 10, 1, 1), tk(1, 0, 0, -14, 1, 1)], p, 'ease-in-out');
    case 'wingL':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, 18, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    case 'wingR':
      return sampleTransformKeys([tk(0, 0, 0, 0, 1, 1), tk(0.5, 0, 0, -18, 1, 1), tk(1, 0, 0, 0, 1, 1)], p, 'ease-in-out');
    default:
      return identityTransform();
  }
}

interface PartAnimRule {
  part: string;
  keyframe: string;
  durationMs: number;
  delayMs: number;
  /** 0 means infinite in CSS (clamped to 1 in once/beat mode). */
  iterations: number;
  fillBoth: boolean;
}

function animRule(
  partName: string,
  keyframe: string,
  durationMs: number,
  delayMs: number = 0,
  iterations: number = 0,
  fillBoth: boolean = false,
): PartAnimRule {
  return { part: partName, keyframe, durationMs, delayMs, iterations, fillBoth };
}

function bodyPoseFor(preset: BotAvatarPreset, state: FigureState): FigureTransform {
  if (state === 'paused') {
    if (preset === 'whale') return makeTransform(0, 6, 4, 1, 1);
    if (preset === 'penguin') return makeTransform(0, 2, 0, 1, 1);
    if (preset === 'lamb') return makeTransform(0, 8, 0, 1, 1);
  }
  return identityTransform();
}

function bodyLoopRule(preset: BotAvatarPreset, state: FigureState): PartAnimRule | null {
  if (state === 'idle') return animRule('body', 'breathe', 3600);
  if (state === 'needs') return animRule('body', 'hop', 1600);
  if (state === 'done') return animRule('body', 'hop1', 700, 0, 1);
  if (state === 'working') {
    switch (preset) {
      case 'whale': return animRule('body', 'swim', 1000);
      case 'penguin': return animRule('body', 'waddle', 600);
      case 'rabbit': return animRule('body', 'bob', 500);
      case 'turtle': return animRule('body', 'swim', 1000);
      case 'snail': return animRule('body', 'swim', 800);
      case 'bat': return animRule('body', 'bob', 400);
      case 'lamb': return animRule('body', 'bob', 500);
      default: return null;
    }
  }
  return null;
}

function partPoseFor(preset: BotAvatarPreset, state: FigureState, partName: string): FigureTransform {
  if (preset === 'whale') {
    if (state === 'needs' && partName === 'spout') return makeTransform(0, 0, 0, 1.25, 1.25);
    if (state === 'paused' && partName === 'tail') return makeTransform(0, 0, -24, 1, 1);
  } else if (preset === 'fox') {
    if (state === 'needs') {
      if (partName === 'head') return makeTransform(0, 0, -8, 1, 1);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1.12, 1.12);
    } else if (state === 'paused') {
      if (partName === 'tail') return makeTransform(0, 0, 26, 1, 1);
      if (partName === 'head') return makeTransform(0, 0, 6, 1, 1, 0, 2);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1, 0.45);
    }
  } else if (preset === 'elephant') {
    if (state === 'needs') {
      if (partName === 'trunk') return makeTransform(0, 0, -38, 1, 1);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1.08, 1);
    } else if (state === 'paused') {
      if (partName === 'trunk') return makeTransform(0, 0, 10, 0.92, 0.92);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 0.75, 1);
    }
  } else if (preset === 'penguin') {
    if (state === 'needs') {
      if (partName === 'flipL') return makeTransform(0, 0, 45, 1, 1);
      if (partName === 'flipR') return makeTransform(0, 0, -45, 1, 1);
    } else if (state === 'paused') {
      if (partName === 'flipL') return makeTransform(0, 0, -12, 0.9, 0.9);
      if (partName === 'flipR') return makeTransform(0, 0, 10, 0.9, 0.9);
    }
  } else if (preset === 'rabbit') {
    if (state === 'needs') {
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1.08, 1.08);
    } else if (state === 'paused') {
      if (partName === 'earL') return makeTransform(0, 0, -18, 1, 0.5);
      if (partName === 'earR') return makeTransform(0, 0, 18, 1, 0.5);
    }
  } else if (preset === 'bear') {
    if (state === 'needs') {
      if (partName === 'head') return makeTransform(0, 0, -8, 1, 1);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1.12, 1.12);
    } else if (state === 'paused') {
      if (partName === 'head') return makeTransform(0, 0, 9, 1, 1, 0, 2);
    }
  } else if (preset === 'owl') {
    if (state === 'needs' && partName === 'head') return makeTransform(0, 0, -14, 1, 1);
    if (state === 'paused') {
      if (partName === 'head') return makeTransform(0, 3, 4, 1, 1);
      if (partName === 'wingL' || partName === 'wingR') return makeTransform(0, 0, 0, 0.9, 1);
    }
  } else if (preset === 'lion') {
    if (state === 'needs') {
      if (partName === 'head') return makeTransform(0, 0, -8, 1, 1);
      if (partName === 'mane') return makeTransform(0, 0, 0, 1.08, 1.08);
    } else if (state === 'paused') {
      if (partName === 'mane') return makeTransform(0, 0, 0, 0.94, 0.94);
      if (partName === 'head') return makeTransform(0, 0, 8, 1, 1, 0, 2);
      if (partName === 'tail') return makeTransform(0, 0, -30, 1, 1);
    }
  } else if (preset === 'turtle') {
    if (state === 'needs' && partName === 'head') return makeTransform(3, -4, -8, 1, 1);
    if (state === 'paused') {
      if (partName === 'head') return makeTransform(-10, 4, 0, 0.7, 0.7);
      if (partName === 'flipFL' || partName === 'flipFR' || partName === 'flipBL') return makeTransform(0, 0, 0, 0.55, 0.55);
    }
  } else if (preset === 'snail') {
    if (state === 'needs' && partName === 'neck') return makeTransform(0, 0, -6, 1, 1.12);
    if (state === 'paused' && partName === 'neck') return makeTransform(-14, 0, 0, 0.55, 0.55);
  } else if (preset === 'bat') {
    if (state === 'needs') {
      if (partName === 'wingL') return makeTransform(0, 0, 14, 1, 1);
      if (partName === 'wingR') return makeTransform(0, 0, -14, 1, 1);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1.18, 1.18);
    } else if (state === 'paused') {
      if (partName === 'wingL' || partName === 'wingR') return makeTransform(0, 0, 0, 0.38, 1);
      if (partName === 'earL' || partName === 'earR') return makeTransform(0, 0, 0, 1, 0.6);
    }
  } else if (preset === 'lamb') {
    if (state === 'needs') {
      if (partName === 'earL') return makeTransform(0, 0, 14, 1, 1);
      if (partName === 'earR') return makeTransform(0, 0, -14, 1, 1);
    } else if (state === 'paused') {
      if (partName === 'legL' || partName === 'legM' || partName === 'legR') return makeTransform(0, 0, 0, 1, 0.35);
      if (partName === 'earL') return makeTransform(0, 0, -20, 1, 1);
      if (partName === 'earR') return makeTransform(0, 0, 20, 1, 1);
    }
  }
  return identityTransform();
}

function partOpacityFor(preset: BotAvatarPreset, state: FigureState, partName: string): number {
  if (preset === 'whale' && partName === 'spout') {
    return state === 'working' || state === 'needs' || state === 'done' ? 1 : 0;
  }
  return 1;
}

function partAnimRulesFor(preset: BotAvatarPreset, state: FigureState): PartAnimRule[] {
  switch (preset) {
    case 'whale':
      if (state === 'idle') return [animRule('tail', 'sway', 3600)];
      if (state === 'working') return [animRule('tail', 'wag', 500), animRule('spout', 'spout', 1000)];
      if (state === 'needs') return [animRule('spout', 'spout', 600)];
      if (state === 'done') return [animRule('spout', 'spoutBig', 900, 0, 1, true)];
      return [];
    case 'fox':
      if (state === 'idle') return [animRule('tail', 'sway', 3600)];
      if (state === 'working') {
        return [
          animRule('tail', 'wag', 500),
          animRule('head', 'nod', 1000),
          animRule('earL', 'flickL', 1000),
          animRule('earR', 'flickR', 1000, 500),
        ];
      }
      if (state === 'done') return [animRule('tail', 'wag', 350, 0, 2)];
      return [];
    case 'elephant':
      if (state === 'idle') return [animRule('trunk', 'sway', 3600)];
      if (state === 'working') {
        return [
          animRule('trunk', 'trunk', 800),
          animRule('earL', 'flapX', 800),
          animRule('earR', 'flapX', 800, 400),
        ];
      }
      if (state === 'done') return [animRule('trunk', 'toot', 700, 0, 1)];
      return [];
    case 'penguin':
      if (state === 'idle') return [animRule('flipL', 'sway', 3600), animRule('flipR', 'sway', 3600)];
      if (state === 'working') return [animRule('flipL', 'flipL', 300), animRule('flipR', 'flipR', 300)];
      if (state === 'done') return [animRule('flipL', 'flipL', 350, 0, 2), animRule('flipR', 'flipR', 350, 0, 2)];
      return [];
    case 'rabbit':
      if (state === 'idle') return [animRule('earR', 'twitch', 5000)];
      if (state === 'working') return [animRule('earL', 'flickL', 500), animRule('earR', 'flickR', 500, 250)];
      if (state === 'done') return [animRule('earL', 'flickL', 350, 0, 2), animRule('earR', 'flickR', 350, 0, 2)];
      return [];
    case 'bear':
      if (state === 'idle') return [animRule('earR', 'twitch', 5000)];
      if (state === 'working') {
        return [
          animRule('head', 'nod', 1200),
          animRule('legL', 'kickL', 600),
          animRule('legR', 'kickR', 600, 300),
        ];
      }
      if (state === 'done') return [animRule('legL', 'kickL', 350, 0, 2), animRule('legR', 'kickR', 350, 0, 2)];
      return [];
    case 'owl':
      if (state === 'idle') return [animRule('head', 'swivel', 5000)];
      if (state === 'working') return [animRule('wingL', 'wingL', 500), animRule('wingR', 'wingR', 500)];
      if (state === 'done') return [animRule('wingL', 'wingL', 350, 0, 2), animRule('wingR', 'wingR', 350, 0, 2)];
      return [];
    case 'lion':
      if (state === 'idle') return [animRule('tail', 'sway', 3600)];
      if (state === 'working') {
        return [
          animRule('mane', 'mane', 800),
          animRule('head', 'nod', 800),
          animRule('tail', 'wag', 400),
        ];
      }
      if (state === 'done') return [animRule('mane', 'maneBig', 700, 0, 1)];
      return [];
    case 'turtle':
      if (state === 'idle') return [animRule('flipFL', 'sway', 3000), animRule('flipFR', 'sway', 3000)];
      if (state === 'working') {
        return [
          animRule('flipFL', 'paddle', 500),
          animRule('flipBL', 'paddle', 500),
          animRule('flipFR', 'paddle', 500, 250),
        ];
      }
      if (state === 'done') return [animRule('head', 'peek', 700, 0, 1)];
      return [];
    case 'snail':
      if (state === 'idle') return [animRule('neck', 'sway', 3600)];
      if (state === 'working') return [animRule('neck', 'stretch', 800), animRule('shell', 'sway', 800)];
      if (state === 'done') return [animRule('neck', 'stretch', 350, 0, 2)];
      return [];
    case 'bat':
      if (state === 'idle') return [animRule('wingL', 'breatheY', 3600), animRule('wingR', 'breatheY', 3600)];
      if (state === 'working') return [animRule('wingL', 'batL', 400), animRule('wingR', 'batR', 400)];
      if (state === 'done') return [animRule('wingL', 'batL', 350, 0, 2), animRule('wingR', 'batR', 350, 0, 2)];
      return [];
    case 'lamb':
      if (state === 'idle') return [animRule('earR', 'twitch', 5000)];
      if (state === 'working') {
        return [
          animRule('wool', 'puff', 500),
          animRule('legL', 'step', 500),
          animRule('legR', 'step', 500),
          animRule('legM', 'step', 500, 250),
        ];
      }
      if (state === 'done') {
        return [
          animRule('wool', 'puff', 350, 0, 2),
          animRule('earL', 'flickL', 350, 0, 2),
          animRule('earR', 'flickR', 350, 0, 2),
        ];
      }
      return [];
  }
}

function collectPartNames(nodes: FigureNode[], out: string[]): void {
  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    if (node.k === 'part') {
      out.push(node.name);
      collectPartNames(node.kids, out);
    }
  }
}

/** Total duration of one full motion beat (or quiet one-shot transition) in milliseconds. */
export function botFigureOneShotDurationMs(preset: string | undefined, state: FigureState): number {
  const canonical = resolveBotAvatarPreset(preset);
  let maxMs = state === 'paused' ? 750 : 550; // minimum covers pose transition
  if (state === 'idle') maxMs = Math.max(maxMs, 4400); // kbf-blink 4.4s
  if (state === 'working') maxMs = Math.max(maxMs, 2200); // kbf-dart 2.2s
  if (state === 'needs') maxMs = Math.max(maxMs, 1900); // kbf-ping 1.9s
  if (state === 'paused') maxMs = Math.max(maxMs, 4500); // kbf-z 3s + 1.5s delay
  if (state === 'done') maxMs = Math.max(maxMs, 900);

  const bodyRule = bodyLoopRule(canonical, state);
  if (bodyRule !== null) {
    const iters = bodyRule.iterations > 0 ? bodyRule.iterations : 1;
    maxMs = Math.max(maxMs, bodyRule.delayMs + bodyRule.durationMs * iters);
  }
  const rules = partAnimRulesFor(canonical, state);
  for (let i = 0; i < rules.length; i++) {
    const r = rules[i];
    const iters = r.iterations > 0 ? r.iterations : 1;
    maxMs = Math.max(maxMs, r.delayMs + r.durationMs * iters);
  }
  return maxMs;
}

function evaluateZFloat(elapsedMs: number, delayMs: number, mode: FigureMotionMode): FigureZFloat {
  const p = animPhase(elapsedMs, 3000, delayMs, mode, 0, false);
  if (p < 0) return { opacity: 0, txPct: 0, tyPct: 3 };
  const e = ease('ease-out', p);
  const opacity = p <= 0.3
    ? lerp(0, 1, ease('ease-out', p / 0.3))
    : lerp(1, 0, ease('ease-out', (p - 0.3) / 0.7));
  return {
    opacity,
    txPct: lerp(0, 4, e),
    tyPct: lerp(3, -8, e),
  };
}

/**
 * Evaluates all layer transforms and opacities for one frame of a Bot origami avatar.
 *
 * @param preset      Canonical or legacy preset id
 * @param state       Active figure state
 * @param prevState   Previous figure state (for pose transition interpolation)
 * @param poseElapsedMs  Milliseconds since state changed (controls pose & mark-in transitions)
 * @param motionElapsedMs Milliseconds since current motion/beat started
 * @param mode        'still' | 'once' | 'infinite'
 */
export function evaluateBotFigureFrame(
  preset: string | undefined,
  state: FigureState,
  prevState: FigureState,
  poseElapsedMs: number,
  motionElapsedMs: number,
  mode: FigureMotionMode,
): EvaluatedFigureFrame {
  const canonical = resolveBotAvatarPreset(preset);
  const spec = botFigureSpec(canonical);
  const poseDur = state === 'paused' ? 750 : 550;
  const poseEasing: EasingKind = state === 'paused' ? 'paused' : 'spring';
  const poseT = (mode === 'still' || prevState === state || poseElapsedMs >= poseDur)
    ? 1
    : ease(poseEasing, Math.max(0, poseElapsedMs) / poseDur);
  const opacityT = (mode === 'still' || prevState === state || poseElapsedMs >= 300)
    ? 1
    : Math.max(0, poseElapsedMs) / 300;
  const eyeScaleT = (mode === 'still' || prevState === state || poseElapsedMs >= 350)
    ? 1
    : ease('spring', Math.max(0, poseElapsedMs) / 350);
  const eyeOpT = (mode === 'still' || prevState === state || poseElapsedMs >= 200)
    ? 1
    : Math.max(0, poseElapsedMs) / 200;

  // Body pose
  const bodyPose = lerpTransform(bodyPoseFor(canonical, prevState), bodyPoseFor(canonical, state), poseT);

  // Body loop
  let bodyLoop = identityTransform();
  const bRule = bodyLoopRule(canonical, state);
  if (bRule !== null) {
    const p = animPhase(motionElapsedMs, bRule.durationMs, bRule.delayMs, mode, bRule.iterations, bRule.fillBoth);
    if (p >= 0) bodyLoop = sampleNamedKeyframe(bRule.keyframe, p);
  }

  // Glow (working heat pulse)
  let glowOpacity = 0;
  if (state === 'working') {
    const p = animPhase(motionElapsedMs, 1600, 0, mode, 0, false);
    glowOpacity = p >= 0
      ? sampleScalarKeys([{ at: 0, v: 0.16 }, { at: 0.5, v: 0.36 }, { at: 1, v: 0.16 }], p, 'ease-in-out')
      : 0.16;
  }

  // Eyes look dart (working)
  let lookTxPct = 0;
  if (state === 'working') {
    const p = animPhase(motionElapsedMs, 2200, 0, mode, 0, false);
    if (p >= 0) {
      lookTxPct = sampleScalarKeys([{ at: 0, v: -1.6 }, { at: 0.5, v: 1.6 }, { at: 1, v: -1.6 }], p, 'ease-in-out');
    }
  }

  // Eye scale by state
  const prevEyeSx = prevState === 'needs' ? 1.3 : 1;
  const prevEyeSy = prevState === 'needs' ? 1.3 : (prevState === 'working' ? 0.7 : 1);
  const curEyeSx = state === 'needs' ? 1.3 : 1;
  const curEyeSy = state === 'needs' ? 1.3 : (state === 'working' ? 0.7 : 1);
  const eyeScaleX = lerp(prevEyeSx, curEyeSx, eyeScaleT);
  const eyeScaleY = lerp(prevEyeSy, curEyeSy, eyeScaleT);

  // Eye dot / closed / happy opacities
  const prevDotOp = (prevState === 'paused' || prevState === 'done') ? 0 : 1;
  const curDotOp = (state === 'paused' || state === 'done') ? 0 : 1;
  const dotOpacity = lerp(prevDotOp, curDotOp, eyeOpT);
  const closedOpacity = lerp(prevState === 'paused' ? 1 : 0, state === 'paused' ? 1 : 0, eyeOpT);
  const happyOpacity = lerp(prevState === 'done' ? 1 : 0, state === 'done' ? 1 : 0, eyeOpT);

  // Idle blink
  let dotScaleY = 1;
  if (state === 'idle') {
    const p = animPhase(motionElapsedMs, 4400, 0, mode, 0, false);
    if (p >= 0) {
      dotScaleY = sampleScalarKeys([
        { at: 0, v: 1 }, { at: 0.93, v: 1 }, { at: 0.955, v: 0.12 }, { at: 1, v: 1 },
      ], p, 'ease');
    }
  }

  // Mark entrance (0.4s spring)
  const markInT = (mode === 'still' || poseElapsedMs >= 400) ? 1 : Math.max(0, poseElapsedMs) / 400;
  const markInScale = lerp(0.3, 1, ease('spring', markInT));
  const markInOpacity = Math.min(1, markInT * 1.4);

  // Needs mark ping
  let needsPingScale = 1;
  if (state === 'needs') {
    const p = animPhase(motionElapsedMs, 1900, 0, mode, 0, false);
    if (p >= 0) {
      needsPingScale = sampleScalarKeys([
        { at: 0, v: 1 }, { at: 0.1, v: 1.22 }, { at: 0.2, v: 0.94 },
        { at: 0.3, v: 1.06 }, { at: 0.6, v: 1 }, { at: 1, v: 1 },
      ], p, 'ease-in-out');
    }
  }

  // Paused floating Zs
  const zFirst = state === 'paused'
    ? (mode === 'still' ? { opacity: 0.85, txPct: 1, tyPct: 0 } : evaluateZFloat(motionElapsedMs, 0, mode))
    : { opacity: 0, txPct: 0, tyPct: 3 };
  const zSecond = state === 'paused'
    ? (mode === 'still' ? { opacity: 0.65, txPct: 2, tyPct: -3 } : evaluateZFloat(motionElapsedMs, 1500, mode))
    : { opacity: 0, txPct: 0, tyPct: 3 };

  // Parts
  const partNames: string[] = [];
  collectPartNames(spec.nodes, partNames);
  const rules = partAnimRulesFor(canonical, state);
  const parts: Map<string, FigurePartState> = new Map();
  for (let i = 0; i < partNames.length; i++) {
    const name = partNames[i];
    const pose = lerpTransform(partPoseFor(canonical, prevState, name), partPoseFor(canonical, state, name), poseT);
    const opacity = lerp(partOpacityFor(canonical, prevState, name), partOpacityFor(canonical, state, name), opacityT);
    let anim = identityTransform();
    for (let r = 0; r < rules.length; r++) {
      if (rules[r].part === name) {
        const rule = rules[r];
        const p = animPhase(motionElapsedMs, rule.durationMs, rule.delayMs, mode, rule.iterations, rule.fillBoth);
        if (p >= 0) {
          anim = sampleNamedKeyframe(rule.keyframe, p);
        }
        break;
      }
    }
    parts.set(name, { pose, anim, opacity });
  }

  return {
    glowOpacity,
    bodyPose,
    bodyLoop,
    lookTxPct,
    eyeScaleX,
    eyeScaleY,
    dotScaleY,
    dotOpacity,
    closedOpacity,
    happyOpacity,
    markInScale,
    markInOpacity,
    needsPingScale,
    zFirst,
    zSecond,
    parts,
  };
}

// MARK: - 3x3 Working Corner Mark Dots (turn-dot-patterns.ts chase pattern)

const CHASE_RING: number[] = [0, 1, 2, 7, -1, 3, 6, 5, 4];

/** Returns opacity [0.22..1] for cell index 0..8 in the 3x3 working corner mark. */
export function botTurnDotChaseOpacity(cellIndex: number, elapsedMs: number, still: boolean): number {
  const place = CHASE_RING[cellIndex] ?? -1;
  if (place < 0) return 0.22;
  if (still) {
    // Still frame holds the loop's starting distribution so the ring reads as active
    const p0 = place / 8;
    return p0 < 0.4 ? lerp(1, 0.22, p0 / 0.4) : 0.22;
  }
  const period = 960;
  const phase = (((elapsedMs / period) - (place / 8)) % 1 + 1) % 1;
  return phase < 0.4 ? lerp(1, 0.22, phase / 0.4) : 0.22;
}
