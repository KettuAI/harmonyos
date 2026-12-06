// 行内 KaTeX 公式离屏渲染的纯逻辑队列与 LRU 缓存状态机（支持引用计数保护在屏图像）。

export type InlineMathStatus = 'pending' | 'ready' | 'failed';

export interface InlineMathRequest {
  key: string;
  tex: string;
  colorHex: string;
  fontSizeVp: number;
  dark: boolean;
}

export interface InlineMathCacheEntry<TImage> {
  status: InlineMathStatus;
  image?: TImage;
  widthVp: number;
  heightVp: number;
  errorStart: number;
  isParseError: boolean;
}

/**
 * 将 ArkUI 颜色十六进制字符串（`#RRGGBB` 或 `#AARRGGBB`）转换为标准 CSS 颜色值，
 * 避免 `#AARRGGBB`（如 `#CC000000`）被浏览器按 `#RRGGBBAA` 误解析为全透明。
 */
export function argbHexToCssColor(hex: string): string {
  const clean = hex.trim();
  if (/^#[0-9a-fA-F]{6}$/.test(clean)) {
    return clean;
  }
  if (/^#[0-9a-fA-F]{8}$/.test(clean)) {
    const a = parseInt(clean.slice(1, 3), 16);
    const r = parseInt(clean.slice(3, 5), 16);
    const g = parseInt(clean.slice(5, 7), 16);
    const b = parseInt(clean.slice(7, 9), 16);
    const alpha = Math.round((a / 255) * 1000) / 1000;
    return `rgba(${r},${g},${b},${alpha})`;
  }
  return '#1F1F1F';
}

/** 规范化行内公式缓存键，将字号四舍五入到 0.5vp 档位避免浮点微差造成重复渲染。 */
export function buildInlineMathKey(
  tex: string,
  colorHex: string,
  fontSizeVp: number,
  dark: boolean,
): string {
  const bucketSize = Math.max(8, Math.round(fontSizeVp * 2) / 2);
  return `${dark ? '1' : '0'}|${colorHex}|${bucketSize}|${tex}`;
}

/** 根据容器可用最大宽度对行内公式显示尺寸做等比限宽。 */
export function fitInlineMathSize(
  widthVp: number,
  heightVp: number,
  maxWidthVp: number,
): { width: number; height: number } {
  const safeW = Math.max(4, widthVp);
  const safeH = Math.max(8, heightVp);
  const limit = Math.max(48, maxWidthVp);
  if (safeW <= limit) {
    return { width: safeW, height: safeH };
  }
  const scale = limit / safeW;
  return {
    width: Math.max(4, Math.round(safeW * scale * 10) / 10),
    height: Math.max(8, Math.round(safeH * scale * 10) / 10),
  };
}

/**
 * 离屏行内公式缓存与串行渲染队列：
 * - 通过引用计数保护屏幕上正在展示的图像不被 LRU 淘汰释放；
 * - 离屏条目超过 `maxKept` 时按最久未使用顺序淘汰并回调释放底层资源。
 */
export class InlineMathCache<TImage> {
  private readonly maxKept: number;
  private readonly onDisposeImage?: (img: TImage) => void;
  private readonly entries: Map<string, InlineMathCacheEntry<TImage>> = new Map();
  private readonly pendingQueue: InlineMathRequest[] = [];
  private readonly queuedKeys: Set<string> = new Set();
  private readonly refCounts: Map<string, number> = new Map();
  private revision: number = 0;

  constructor(maxKept: number = 96, onDisposeImage?: (img: TImage) => void) {
    this.maxKept = Math.max(16, maxKept);
    this.onDisposeImage = onDisposeImage;
  }

  getRevision(): number {
    return this.revision;
  }

  hasPending(): boolean {
    return this.pendingQueue.length > 0;
  }

  peek(key: string): InlineMathCacheEntry<TImage> | undefined {
    const entry = this.entries.get(key);
    if (entry !== undefined) {
      // 命中后刷新 LRU 顺序（Map 按插入顺序维护）。
      this.entries.delete(key);
      this.entries.set(key, entry);
    }
    return entry;
  }

  /** 请求渲染一条行内公式；若尚无缓存则加入串行队列并返回 true 表示需要唤醒渲染宿主。 */
  request(tex: string, colorHex: string, fontSizeVp: number, dark: boolean): boolean {
    const cleanTex = tex.trim();
    if (cleanTex.length === 0) return false;
    const key = buildInlineMathKey(cleanTex, colorHex, fontSizeVp, dark);
    const existing = this.entries.get(key);
    if (existing !== undefined) {
      this.entries.delete(key);
      this.entries.set(key, existing);
      return false;
    }
    this.entries.set(key, {
      status: 'pending',
      widthVp: 0,
      heightVp: 0,
      errorStart: -1,
      isParseError: false,
    });
    if (!this.queuedKeys.has(key)) {
      this.queuedKeys.add(key);
      this.pendingQueue.push({
        key,
        tex: cleanTex,
        colorHex,
        fontSizeVp: Math.max(8, Math.round(fontSizeVp * 2) / 2),
        dark,
      });
    }
    return true;
  }

  nextPending(): InlineMathRequest | undefined {
    const item = this.pendingQueue.shift();
    if (item !== undefined) {
      this.queuedKeys.delete(item.key);
    }
    return item;
  }

  resolveReady(key: string, img: TImage, widthVp: number, heightVp: number): number {
    const prev = this.entries.get(key);
    if (prev !== undefined && prev.image !== undefined && prev.image !== img && this.onDisposeImage !== undefined) {
      this.onDisposeImage(prev.image);
    }
    this.entries.delete(key);
    this.entries.set(key, {
      status: 'ready',
      image: img,
      widthVp: Math.max(4, widthVp),
      heightVp: Math.max(8, heightVp),
      errorStart: -1,
      isParseError: false,
    });
    this.evictIfNeeded();
    this.revision += 1;
    return this.revision;
  }

  resolveFailed(key: string, errorStart: number, isParseError: boolean): number {
    const prev = this.entries.get(key);
    if (prev !== undefined && prev.image !== undefined && this.onDisposeImage !== undefined) {
      this.onDisposeImage(prev.image);
    }
    this.entries.delete(key);
    this.entries.set(key, {
      status: 'failed',
      widthVp: 0,
      heightVp: 0,
      errorStart,
      isParseError,
    });
    this.evictIfNeeded();
    this.revision += 1;
    return this.revision;
  }

  retain(keys: string[]): void {
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      this.refCounts.set(k, (this.refCounts.get(k) ?? 0) + 1);
    }
  }

  release(keys: string[]): void {
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const next = (this.refCounts.get(k) ?? 0) - 1;
      if (next <= 0) {
        this.refCounts.delete(k);
      } else {
        this.refCounts.set(k, next);
      }
    }
    this.evictIfNeeded();
  }

  size(): number {
    return this.entries.size;
  }

  private evictIfNeeded(): void {
    if (this.entries.size <= this.maxKept) return;
    const keys = Array.from(this.entries.keys());
    for (let i = 0; i < keys.length && this.entries.size > this.maxKept; i++) {
      const k = keys[i];
      // 正在屏幕显示的图像与尚未完成的请求不得淘汰。
      if ((this.refCounts.get(k) ?? 0) > 0) continue;
      const entry = this.entries.get(k);
      if (entry === undefined || entry.status === 'pending') continue;
      this.entries.delete(k);
      if (entry.image !== undefined && this.onDisposeImage !== undefined) {
        this.onDisposeImage(entry.image);
      }
    }
  }
}
