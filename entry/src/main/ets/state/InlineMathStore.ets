// 行内 KaTeX 公式离屏渲染的 ArkUI 全局存储桥接层，负责 PixelMap 缓存与 AppStorage 刷新通知。

import { image } from '@kit.ImageKit';
import {
  argbHexToCssColor,
  buildInlineMathKey,
  fitInlineMathSize,
  InlineMathCache,
  InlineMathCacheEntry,
  InlineMathRequest,
} from './InlineMathCache';

export { argbHexToCssColor, buildInlineMathKey, fitInlineMathSize };
export type { InlineMathCacheEntry, InlineMathRequest };

export const INLINE_MATH_REVISION_KEY = 'kettu_inline_math_revision';
export const INLINE_MATH_ACTIVE_KEY = 'kettu_inline_math_active';

class InlineMathStore {
  private readonly cache: InlineMathCache<image.PixelMap>;
  private wakeupHandler: (() => void) | undefined = undefined;

  constructor() {
    this.cache = new InlineMathCache<image.PixelMap>(96, (pm: image.PixelMap): void => {
      try {
        void pm.release().catch((): void => {});
      } catch {
        // 忽略已释放 PixelMap 的重复释放异常。
      }
    });
  }

  setWakeupHandler(handler: (() => void) | undefined): void {
    this.wakeupHandler = handler;
    if (handler !== undefined && this.cache.hasPending()) {
      handler();
    }
  }

  peek(key: string): InlineMathCacheEntry<image.PixelMap> | undefined {
    return this.cache.peek(key);
  }

  request(tex: string, colorHex: string, fontSizeVp: number, dark: boolean): string {
    const cleanTex = tex.trim();
    const key = buildInlineMathKey(cleanTex, colorHex, fontSizeVp, dark);
    if (cleanTex.length === 0) return key;
    const queued = this.cache.request(cleanTex, colorHex, fontSizeVp, dark);
    if (queued) {
      AppStorage.setOrCreate<boolean>(INLINE_MATH_ACTIVE_KEY, true);
      if (this.wakeupHandler !== undefined) {
        this.wakeupHandler();
      }
    }
    return key;
  }

  retain(keys: string[]): void {
    this.cache.retain(keys);
  }

  release(keys: string[]): void {
    this.cache.release(keys);
  }

  nextPending(): InlineMathRequest | undefined {
    return this.cache.nextPending();
  }

  resolveReady(key: string, pixelMap: image.PixelMap, widthVp: number, heightVp: number): void {
    const rev = this.cache.resolveReady(key, pixelMap, widthVp, heightVp);
    AppStorage.setOrCreate<number>(INLINE_MATH_REVISION_KEY, rev);
  }

  resolveFailed(key: string, errorStart: number, isParseError: boolean): void {
    const rev = this.cache.resolveFailed(key, errorStart, isParseError);
    AppStorage.setOrCreate<number>(INLINE_MATH_REVISION_KEY, rev);
  }
}

export const inlineMathStore = new InlineMathStore();
