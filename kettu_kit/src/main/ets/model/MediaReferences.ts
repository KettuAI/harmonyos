// 1:1 port of Kettu for iOS MediaReferences.swift, BlockRenderPolicy.swift, MathMarkup,
// SvgBackdrop, and MediaViewerState (PR #83 & PR #85).

import { isFileURI, safeDecodePercent } from './MarkdownLinks';
import { hasGlobWildcard, isLocalFileTarget, mediaKindOfPath } from './LocalFileLink';
import type { MediaKind } from './LocalFileLink';
import type { ToolStep } from './DomainModels';

export type MediaReferenceOrigin = 'image' | 'text' | 'tool';

export interface MediaReference {
  path: string;
  origin: MediaReferenceOrigin;
  mediaKind: MediaKind;
}

export type MediaItemSourceKind = 'file' | 'blob' | 'carried';

export interface MediaItem {
  /** Stable identity key (PR #85): never changes across background probes or reorderings. */
  sourceKey: string;
  canonicalKey: string;
  sourceKind: MediaItemSourceKind;
  mediaKind: MediaKind;
  name: string;
  projectPath?: string;
  path?: string;
  sessionId?: string;
  blobHash?: string;
  mimeType?: string;
  dataUrl?: string;
  carriedKey?: string;
  width?: number;
  height?: number;
  size?: number;
}

export type MediaAvailability = 'available' | 'gone' | 'unknown';

export const INLINE_MATH_SENTINEL: string = '\uE000';
export const BLOCK_MAX_POINT_SIDE: number = 4096;
export const BLOCK_MAX_PIXEL_SIDE: number = 4096;
export const BLOCK_MAX_IMAGE_PIXELS: number = 4_000_000;
export const BLOCK_VIEWPORT_DEFAULT_SIDE: number = 800;
export const BLOCK_VIEWPORT_SHRINK_THRESHOLD: number = 1280;
export const MEDIA_AVAILABILITY_TTL_MS: number = 60_000;
export const MEDIA_CHUNK_BYTES: number = 1024 * 1024;
export const MEDIA_MAX_MEMORY_BYTES: number = 32 * 1024 * 1024;

const DRIVE_RE = /^[a-zA-Z]:[\\/]/;
const EXPLICIT_PATH_START_RE = /^(?:\/(?!\/)|~[\\/]|\.{1,2}[\\/]|[a-zA-Z]:[\\/]|file:)/i;
const IMAGE_MD_RE = /!\[[^\]\n]*\]\((<[^>\n]+>|[^()\s\n]+)\)/g;
const LINK_MD_RE = /(?<!!)\[[^\]\n]*\]\((<[^>\n]+>|[^()\s\n]+)\)/g;
const CODE_SPAN_RE = /`([^`\n]+)`/g;
const FENCE_LINE_RE = /^\s*(`{3,}|~{3,})/;

function unwrapFileUriToLocal(path: string): string {
  if (!isFileURI(path)) return path;
  let rest = path.slice(5);
  const hash = rest.indexOf('#');
  if (hash >= 0) rest = rest.slice(0, hash);
  const query = rest.indexOf('?');
  if (query >= 0) rest = rest.slice(0, query);
  if (rest.startsWith('//')) {
    const after = rest.slice(2);
    const slash = after.indexOf('/');
    rest = slash >= 0 ? after.slice(slash) : '';
  }
  let decoded = safeDecodePercent(rest);
  if (decoded.length >= 4 && decoded[0] === '/' && DRIVE_RE.test(decoded.slice(1))) {
    decoded = decoded.slice(1);
  }
  return decoded;
}

/** Normalizes a media path for deduplication across file://, absolute, and relative forms. */
export function canonicalMediaFileKey(path: string, projectPath?: string): string {
  let clean = unwrapFileUriToLocal(path);
  if (clean.includes('%')) clean = safeDecodePercent(clean);
  clean = clean.replace(/\\/g, '/');
  while (clean.startsWith('./')) clean = clean.slice(2);
  if (projectPath !== undefined && projectPath.length > 0) {
    let root = projectPath.replace(/\\/g, '/');
    while (root.length > 1 && root.endsWith('/')) root = root.slice(0, root.length - 1);
    const caseInsensitive = DRIVE_RE.test(root) || root.startsWith('//');
    const cmpClean = caseInsensitive ? clean.toLowerCase() : clean;
    const cmpRoot = caseInsensitive ? root.toLowerCase() : root;
    const prefix = cmpRoot === '/' ? '/' : cmpRoot + '/';
    if (cmpClean.startsWith(prefix)) {
      clean = clean.slice(prefix.length);
    }
  }
  return clean;
}

/** Display filename for a media path or file:// URI. */
export function mediaDisplayName(path: string): string {
  let clean = unwrapFileUriToLocal(path);
  if (clean.includes('%')) clean = safeDecodePercent(clean);
  clean = clean.replace(/\\/g, '/');
  const slash = clean.lastIndexOf('/');
  const name = slash >= 0 ? clean.slice(slash + 1) : clean;
  return name.length > 0 ? name : path;
}

function isBareOrRootFile(path: string): boolean {
  if (isFileURI(path)) return false;
  if (!path.includes('/') && !path.includes('\\')) return true;
  if (path.startsWith('/') && !path.slice(1).includes('/') && !path.slice(1).includes('\\')) return true;
  return false;
}

/** Matches iOS `MediaReferences.shouldHideFailure(origin, path)`. */
export function shouldHideMediaFailure(origin: MediaReferenceOrigin, path: string): boolean {
  if (origin === 'image') return false;
  if (origin === 'text') return true;
  return isBareOrRootFile(path);
}

/** Ordered deduplicated candidate paths to try with `media.read`. */
export function mediaReadCandidates(path: string): string[] {
  const out: string[] = [];
  const pushUnique = (candidate: string): void => {
    if (candidate.length > 0 && !out.includes(candidate)) out.push(candidate);
  };
  pushUnique(path);
  if (isFileURI(path)) {
    const local = unwrapFileUriToLocal(path);
    pushUnique(local);
    if (path.includes('%')) {
      const decoded = safeDecodePercent(path);
      if (!decoded.includes('#') && !decoded.includes('?')) pushUnique(decoded);
    } else {
      const encoded = encodeURI(path);
      pushUnique(encoded);
    }
  } else {
    if (path.includes('%')) {
      pushUnique(safeDecodePercent(path));
    } else {
      const encoded = path.split('/').map((seg: string): string => encodeURIComponent(seg)).join('/');
      if (encoded !== path) pushUnique(encoded);
    }
  }
  return out;
}

function isCodeFolderHint(code: string): boolean {
  const trimmed = code.trim();
  if (trimmed.length < 2) return false;
  if (!trimmed.endsWith('/') && !trimmed.endsWith('\\')) return false;
  if (isFileURI(trimmed) || hasGlobWildcard(trimmed)) return false;
  return isLocalFileTarget(trimmed);
}

function extractLocalDest(rawDest: string): string {
  const t = rawDest.trim();
  if (t.startsWith('<') && t.endsWith('>')) return t.slice(1, t.length - 1).trim();
  return t;
}

/**
 * Extracts local media references (images, videos, audio) from Markdown text outside code fences.
 * Mirrors iOS `MediaReferences.inMarkdown`: explicit `![alt](path)` upgrades earlier `.text` mentions.
 */
export function extractMediaReferencesFromMarkdown(markdown: string, projectPath?: string): MediaReference[] {
  const lines = markdown.replace(/\r\n?/g, '\n').split('\n');
  const results: MediaReference[] = [];
  const indexByKey = new Map<string, number>();

  const record = (rawPath: string, origin: MediaReferenceOrigin): void => {
    const clean = rawPath.trim();
    if (clean.length === 0 || hasGlobWildcard(clean) || !isLocalFileTarget(clean)) return;
    const mKind = mediaKindOfPath(clean);
    if (mKind === null) return;
    const key = canonicalMediaFileKey(clean, projectPath);
    const existing = indexByKey.get(key);
    if (existing !== undefined) {
      if (origin === 'image' && results[existing].origin !== 'image') {
        results[existing] = { path: clean, origin: 'image', mediaKind: mKind };
      }
      return;
    }
    indexByKey.set(key, results.length);
    results.push({ path: clean, origin, mediaKind: mKind });
  };

  let inFence = false;
  let fenceChar = '';
  let fenceLen = 0;
  let blockFolder: string | null = null;

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const fence = FENCE_LINE_RE.exec(line);
    if (fence !== null) {
      const marker = fence[1];
      if (!inFence) {
        inFence = true;
        fenceChar = marker[0];
        fenceLen = marker.length;
        blockFolder = null;
        continue;
      } else if (marker[0] === fenceChar && marker.length >= fenceLen && line.trim() === marker) {
        inFence = false;
        continue;
      }
    }
    if (inFence) continue;
    if (line.trim().length === 0) {
      blockFolder = null;
      continue;
    }

    // 1. Explicit Markdown images
    IMAGE_MD_RE.lastIndex = 0;
    let imgMatch = IMAGE_MD_RE.exec(line);
    while (imgMatch !== null) {
      record(extractLocalDest(imgMatch[1]), 'image');
      imgMatch = IMAGE_MD_RE.exec(line);
    }

    // 2. Markdown links
    LINK_MD_RE.lastIndex = 0;
    let linkMatch = LINK_MD_RE.exec(line);
    while (linkMatch !== null) {
      record(extractLocalDest(linkMatch[1]), 'text');
      linkMatch = LINK_MD_RE.exec(line);
    }

    // 3. Inline code spans (supports block-scoped folder prefix)
    CODE_SPAN_RE.lastIndex = 0;
    let codeMatch = CODE_SPAN_RE.exec(line);
    while (codeMatch !== null) {
      const token = codeMatch[1].trim();
      if (isCodeFolderHint(token)) {
        blockFolder = token;
      } else if (!hasGlobWildcard(token) && isLocalFileTarget(token)) {
        const hasSpace = /\s/.test(token);
        if (!hasSpace || EXPLICIT_PATH_START_RE.test(token)) {
          const mKind = mediaKindOfPath(token);
          if (mKind !== null) {
            const qualified = (blockFolder !== null && !token.includes('/') && !token.includes('\\') && !isFileURI(token))
              ? blockFolder + token
              : token;
            record(qualified, 'text');
          }
        }
      }
      codeMatch = CODE_SPAN_RE.exec(line);
    }
  }

  return results;
}

/** Extracts referenced local media files from a tool step (diffs, digested diffs, locations). */
export function extractMediaReferencesFromTool(tool: ToolStep, projectPath?: string): MediaReference[] {
  if (tool.category === 'delete') return [];
  if ((tool.images !== undefined && tool.images.length > 0) ||
    (tool.imageBlobs !== undefined && tool.imageBlobs.length > 0)) {
    return [];
  }
  const candidates: string[] = [];
  if (tool.diff !== undefined) candidates.push(tool.diff.path);
  if (tool.diffs !== undefined) {
    for (let i = 0; i < tool.diffs.length; i++) candidates.push(tool.diffs[i].path);
  }
  if (tool.digestedDiffPaths !== undefined) {
    for (let i = 0; i < tool.digestedDiffPaths.length; i++) candidates.push(tool.digestedDiffPaths[i]);
  }
  if (tool.contentDigests !== undefined) {
    for (let i = 0; i < tool.contentDigests.length; i++) {
      const d = tool.contentDigests[i];
      if (d.of === 'diff' && d.path !== undefined) candidates.push(d.path);
    }
  }
  if (tool.locations !== undefined) {
    for (let i = 0; i < tool.locations.length; i++) candidates.push(tool.locations[i]);
  }
  const seen = new Set<string>();
  const out: MediaReference[] = [];
  for (let i = 0; i < candidates.length; i++) {
    const p = candidates[i].trim();
    if (p.length === 0 || hasGlobWildcard(p)) continue;
    const mKind = mediaKindOfPath(p);
    if (mKind === null) continue;
    const key = canonicalMediaFileKey(p, projectPath);
    if (seen.has(key)) continue;
    seen.add(key);
    out.push({ path: p, origin: 'tool', mediaKind: mKind });
  }
  return out;
}

// MARK: - MediaViewer ordering, PR #85 stable slot keying & nearest-first probing

export function mediaFileSourceKey(projectPath: string, path: string, sessionId?: string): string {
  return `file:${projectPath}|${path}|${sessionId ?? ''}`;
}

export function mediaBlobSourceKey(sessionId: string, hash: string): string {
  return `blob:${sessionId}|${hash}`;
}

export function mediaCarriedSourceKey(carriedKey: string): string {
  return `carried:${carriedKey}`;
}

/** Builds ordered target media list keeping the tapped item at its canonical slot and filtering known-gone entries. */
export function buildMediaViewerList(
  conversationItems: MediaItem[],
  tapped: MediaItem,
  knownGoneKeys: Set<string>,
): MediaItem[] {
  const out: MediaItem[] = [];
  let matched = false;
  for (let i = 0; i < conversationItems.length; i++) {
    const item = conversationItems[i];
    if (item.canonicalKey === tapped.canonicalKey) {
      if (!matched) {
        out.push(tapped);
        matched = true;
      }
      continue;
    }
    if (knownGoneKeys.has(item.canonicalKey)) continue;
    out.push(item);
  }
  if (!matched) {
    out.unshift(tapped);
  }
  return out;
}

/** Orders indices around `center` nearest-first (+1, -1, +2, -2, ...) for background availability probing. */
export function mediaProbeOrder(count: number, center: number): number[] {
  const order: number[] = [];
  for (let delta = 1; delta < count; delta++) {
    const right = center + delta;
    if (right >= 0 && right < count) order.push(right);
    const left = center - delta;
    if (left >= 0 && left < count) order.push(left);
  }
  return order;
}

/** Filters gone items while strictly preserving `initialSourceKey` and `currentSourceKey` (PR #85). */
export function visibleMediaViewerItems(
  items: MediaItem[],
  goneSourceKeys: Set<string>,
  initialSourceKey: string,
  currentSourceKey: string,
): MediaItem[] {
  return items.filter((item: MediaItem): boolean =>
    item.sourceKey === initialSourceKey ||
    item.sourceKey === currentSourceKey ||
    !goneSourceKeys.has(item.sourceKey),
  );
}

// MARK: - MathMarkup preprocessing (1:1 port of iOS MathMarkup.prepare)

function countBackticksBefore(line: string, index: number): number {
  let count = 0;
  for (let i = 0; i < index; i++) {
    if (line[i] === '`') count++;
  }
  return count;
}

function rewriteInlineMathLine(line: string): string {
  if (!line.includes('$$')) return line;
  let out = '';
  let i = 0;
  while (i < line.length) {
    const open = line.indexOf('$$', i);
    if (open < 0) {
      out += line.slice(i);
      break;
    }
    // Never rewrite inside backtick code spans
    if (countBackticksBefore(line, open) % 2 === 1) {
      out += line.slice(i, open + 2);
      i = open + 2;
      continue;
    }
    const close = line.indexOf('$$', open + 2);
    if (close < 0) {
      out += line.slice(i);
      break;
    }
    const tex = line.slice(open + 2, close).trim();
    if (tex.length === 0) {
      out += line.slice(i, close + 2);
      i = close + 2;
      continue;
    }
    out += line.slice(i, open);
    const wrapped = INLINE_MATH_SENTINEL + tex;
    const ticks = wrapped.includes('`') ? '``' : '`';
    const pad = wrapped.startsWith('`') || wrapped.endsWith('`') ? ' ' : '';
    out += `${ticks}${pad}${wrapped}${pad}${ticks}`;
    i = close + 2;
  }
  return out;
}

/**
 * Prepares Markdown math delimiters matching iOS `MathMarkup.prepare`:
 * - Single `$` is NEVER math.
 * - Display `$$` blocks and single-line `$$...$$` paragraphs become ```math code blocks.
 * - Inline `$$...$$` outside code spans becomes sentinel-prefixed inline code spans.
 * - Unclosed trailing `$$` while streaming stays plain text.
 */
export function prepareMathMarkup(markdown: string, streaming: boolean = false): string {
  if (!markdown.includes('$$')) return markdown;
  const lines = markdown.replace(/\r\n?/g, '\n').split('\n');
  const out: string[] = [];
  let inFence = false;
  let fenceChar = '';
  let fenceLen = 0;

  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    const fenceMatch = FENCE_LINE_RE.exec(line);
    if (fenceMatch !== null) {
      const marker = fenceMatch[1];
      if (!inFence) {
        inFence = true;
        fenceChar = marker[0];
        fenceLen = marker.length;
        out.push(line);
        i++;
        continue;
      } else if (marker[0] === fenceChar && marker.length >= fenceLen && line.trim() === marker) {
        inFence = false;
        out.push(line);
        i++;
        continue;
      }
    }
    if (inFence) {
      out.push(line);
      i++;
      continue;
    }

    const trimmed = line.trim();
    // Multi-line display math starting with `$$` alone on a line
    if (trimmed === '$$') {
      let closeIdx = -1;
      for (let j = i + 1; j < lines.length; j++) {
        if (lines[j].trim() === '$$') {
          closeIdx = j;
          break;
        }
      }
      if (closeIdx < 0) {
        // Unclosed display math stays plain text (especially while streaming)
        out.push(line);
        i++;
        continue;
      }
      const body = lines.slice(i + 1, closeIdx).join('\n').trim();
      if (body.length === 0) {
        for (let k = i; k <= closeIdx; k++) out.push(lines[k]);
      } else {
        out.push('```math');
        out.push(body);
        out.push('```');
      }
      i = closeIdx + 1;
      continue;
    }

    // Single-line display math `$$ ... $$` on its own line with no inner `$$`
    if (trimmed.startsWith('$$') && trimmed.endsWith('$$') && trimmed.length > 4) {
      const inner = trimmed.slice(2, trimmed.length - 2);
      if (!inner.includes('$$') && inner.trim().length > 0 && !streaming) {
        out.push('```math');
        out.push(inner.trim());
        out.push('```');
        i++;
        continue;
      }
    }

    out.push(rewriteInlineMathLine(line));
    i++;
  }
  return out.join('\n');
}

// MARK: - Block render policy, PR #83 4096px viewport sizing, LRU cache & SVG dark backdrop

export interface BlockSnapshotMetrics {
  clampedWidth: number;
  clampedHeight: number;
  pixelScale: number;
  snapshotWidth: number;
  snapshotHeight: number;
}

export function computeBlockSnapshotMetrics(
  contentWidth: number,
  contentHeight: number,
  displayScale: number,
  isMath: boolean,
): BlockSnapshotMetrics {
  const safeW = Math.max(1, contentWidth);
  const safeH = Math.max(1, contentHeight);
  let clampedW = safeW;
  let clampedH = safeH;
  if (isMath) {
    clampedW = Math.min(safeW, BLOCK_MAX_POINT_SIDE);
    clampedH = Math.min(safeH, BLOCK_MAX_POINT_SIDE);
  } else if (safeW > BLOCK_MAX_POINT_SIDE || safeH > BLOCK_MAX_POINT_SIDE) {
    const ratio = Math.min(BLOCK_MAX_POINT_SIDE / safeW, BLOCK_MAX_POINT_SIDE / safeH);
    clampedW = Math.max(1, Math.round(safeW * ratio));
    clampedH = Math.max(1, Math.round(safeH * ratio));
  }
  const desiredScale = isMath ? Math.max(1, displayScale) : Math.max(2, Math.min(displayScale, 2.5));
  const areaCap = Math.sqrt(BLOCK_MAX_IMAGE_PIXELS / Math.max(1, clampedW * clampedH));
  const sideCap = BLOCK_MAX_PIXEL_SIDE / Math.max(clampedW, clampedH);
  const pixelScale = Math.max(0.25, Math.min(desiredScale, areaCap, sideCap));
  const scaleDiv = Math.max(1, displayScale);
  return {
    clampedWidth: clampedW,
    clampedHeight: clampedH,
    pixelScale,
    snapshotWidth: Math.max(1, Math.round((clampedW * pixelScale) / scaleDiv)),
    snapshotHeight: Math.max(1, Math.round((clampedH * pixelScale) / scaleDiv)),
  };
}

export interface BlockViewportSize {
  width: number;
  height: number;
}

/** PR #83 wide-diagram viewport sizing policy (grows up to 4096px, shrinks above 1.5x/1280px). */
export function computeBlockViewportSize(
  currentWidth: number,
  currentHeight: number,
  requiredWidth: number,
  requiredHeight: number,
): BlockViewportSize {
  const reqW = Math.min(BLOCK_MAX_POINT_SIDE, Math.max(BLOCK_VIEWPORT_DEFAULT_SIDE, Math.ceil(requiredWidth)));
  const reqH = Math.min(BLOCK_MAX_POINT_SIDE, Math.max(BLOCK_VIEWPORT_DEFAULT_SIDE, Math.ceil(requiredHeight)));
  const shrinkW = Math.max(Math.ceil(reqW * 1.5), BLOCK_VIEWPORT_SHRINK_THRESHOLD);
  const shrinkH = Math.max(Math.ceil(reqH * 1.5), BLOCK_VIEWPORT_SHRINK_THRESHOLD);
  const nextW = currentWidth < reqW ? reqW : (currentWidth > shrinkW ? reqW : currentWidth);
  const nextH = currentHeight < reqH ? reqH : (currentHeight > shrinkH ? reqH : currentHeight);
  return { width: nextW, height: nextH };
}

/** Mermaid theme variables matching iOS BlockRenderer light/dark palettes 1:1. */
export function mermaidThemeVariables(dark: boolean): Record<string, string> {
  if (dark) {
    return {
      background: '#141416',
      edgeLabelBackground: '#141416',
      mainBkg: '#202026',
      secondaryColor: '#202026',
      nodeBorder: '#34363F',
      secondaryBorderColor: '#34363F',
      tertiaryBorderColor: '#34363F',
      clusterBorder: '#34363F',
      primaryColor: '#1B2538',
      primaryBorderColor: '#324D78',
      primaryTextColor: '#9BC0FB',
      tertiaryColor: '#1A1B20',
      clusterBkg: '#1A1B20',
      lineColor: '#626977',
      textColor: '#E9E9EA',
      secondaryTextColor: '#E9E9EA',
      tertiaryTextColor: '#E9E9EA',
      titleColor: '#E9E9EA',
      fontFamily: 'HarmonyOS Sans, -apple-system, system-ui, sans-serif',
      fontSize: '13px',
    };
  }
  return {
    background: '#FFFFFF',
    edgeLabelBackground: '#FFFFFF',
    mainBkg: '#FFFFFF',
    secondaryColor: '#FFFFFF',
    nodeBorder: '#D5DAE3',
    secondaryBorderColor: '#D5DAE3',
    tertiaryBorderColor: '#D5DAE3',
    clusterBorder: '#D5DAE3',
    primaryColor: '#EEF4FE',
    primaryBorderColor: '#ADC9F7',
    primaryTextColor: '#164999',
    tertiaryColor: '#F7F8FA',
    clusterBkg: '#F7F8FA',
    lineColor: '#9CA5B4',
    textColor: '#1F1F1F',
    secondaryTextColor: '#1F1F1F',
    tertiaryTextColor: '#1F1F1F',
    titleColor: '#1F1F1F',
    fontFamily: 'HarmonyOS Sans, -apple-system, system-ui, sans-serif',
    fontSize: '13px',
  };
}

/**
 * Determines whether an inline SVG needs a light paper backdrop (`#ECECEF`) in dark mode,
 * matching iOS `SvgBackdrop.needsLightPaper`.
 */
export function svgNeedsLightPaperInDarkMode(svgCode: string): boolean {
  const lower = svgCode.toLowerCase();
  // Full-canvas opaque <rect> means the SVG already draws its own backdrop.
  if (/<rect[^>]*width\s*=\s*["']100%["'][^>]*height\s*=\s*["']100%["']/.test(lower) &&
    !/fill\s*=\s*["'](?:none|transparent)["']/.test(lower)) {
    return false;
  }
  const hasDarkInk = /(?:stroke|fill)\s*[:=]\s*["']?(?:black|#0{3,6}\b|#1[0-9a-f]{5}\b|#2[0-9a-f]{5}\b|#3[0-9a-f]{5}\b|rgb\(\s*[0-5]?\d\s*,)/.test(lower);
  if (hasDarkInk) return true;
  const hasLightInk = /(?:stroke|fill)\s*[:=]\s*["']?(?:white|currentcolor|#f[0-9a-f]{2,5}\b|#e[0-9a-f]{2,5}\b|#d[0-9a-f]{2,5}\b)/.test(lower);
  return !hasLightInk;
}
