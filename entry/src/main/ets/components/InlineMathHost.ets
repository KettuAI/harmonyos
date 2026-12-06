// 全局单实例按需挂载的离屏 ArkWeb 行内公式渲染宿主：
// 首次出现行内公式时懒加载本地 KaTeX 资源，串行调用 `window.kettuInlineMath` 并通过 `webPageSnapshot`
// 输出透明背景、基线已对齐的 `image.PixelMap`，供 `MarkdownText` 的 `ImageSpan` 内联混排。

import { display } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { image } from '@kit.ImageKit';
import {
  INLINE_MATH_ACTIVE_KEY,
  InlineMathRequest,
  inlineMathStore,
} from '../state/InlineMathStore';

const INLINE_MATH_WEB_ID = 'kettu_inline_math_renderer';
const SNAPSHOT_TIMEOUT_MS = 2500;

interface InlineMathBridgeOutcome {
  ok: boolean;
  width?: number;
  height?: number;
  baseline?: number;
  message?: string;
  start?: number;
}

@Component
export struct InlineMathHost {
  @StorageProp(INLINE_MATH_ACTIVE_KEY) private active: boolean = false;
  @State private stageW: number = 120;
  @State private stageH: number = 32;
  private controller: webview.WebviewController = new webview.WebviewController();
  private pageLoaded: boolean = false;
  private draining: boolean = false;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    try {
      // 启用整页绘制能力，确保离屏快照完整捕获 KaTeX 渲染帧。
      webview.WebviewController.enableWholeWebPageDrawing();
    } catch {
      // 忽略重复启用或非支持环境抛出的异常。
    }
    inlineMathStore.setWakeupHandler((): void => {
      this.kickDrain();
    });
  }

  aboutToDisappear(): void {
    this.disposed = true;
    inlineMathStore.setWakeupHandler(undefined);
  }

  private kickDrain(): void {
    if (this.disposed || !this.pageLoaded || this.draining) return;
    void this.drainQueue();
  }

  private screenDensity(): number {
    try {
      const density = display.getDefaultDisplaySync().densityPixels;
      if (Number.isFinite(density) && density > 0) {
        return Math.max(1, Math.min(4, density));
      }
    } catch {
      // 读取失败时回退到常见 2x 密度。
    }
    return 2;
  }

  private decodeOutcome(raw: string): InlineMathBridgeOutcome {
    try {
      let text = raw;
      if (text.startsWith('"') && text.endsWith('"')) {
        text = JSON.parse(text) as string;
      }
      return JSON.parse(text) as InlineMathBridgeOutcome;
    } catch {
      return { ok: false, message: 'Invalid inline math renderer response', start: -1 };
    }
  }

  private captureSnapshot(pxW: number, pxH: number): Promise<image.PixelMap | undefined> {
    return new Promise<image.PixelMap | undefined>((resolve: (value: image.PixelMap | undefined) => void): void => {
      let settled = false;
      const timer = setTimeout((): void => {
        if (settled) return;
        settled = true;
        resolve(undefined);
      }, SNAPSHOT_TIMEOUT_MS);

      try {
        this.controller.webPageSnapshot(
          {
            id: INLINE_MATH_WEB_ID,
            size: { width: `${pxW}px`, height: `${pxH}px` },
          },
          (error, result) => {
            if (settled) return;
            settled = true;
            clearTimeout(timer);
            if (!error && result?.imagePixelMap) {
              resolve(result.imagePixelMap);
            } else {
              resolve(undefined);
            }
          },
        );
      } catch {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          resolve(undefined);
        }
      }
    });
  }

  private async drainQueue(): Promise<void> {
    if (this.draining || this.disposed || !this.pageLoaded) return;
    this.draining = true;
    try {
      while (!this.disposed) {
        const req: InlineMathRequest | undefined = inlineMathStore.nextPending();
        if (req === undefined) break;
        await this.renderOne(req);
      }
    } finally {
      this.draining = false;
    }
  }

  private async renderOne(req: InlineMathRequest): Promise<void> {
    try {
      const expr = `(async()=>{const r=await window.kettuInlineMath(${JSON.stringify(req.tex)},${JSON.stringify(req.colorHex)},${req.fontSizeVp});return JSON.stringify(r)})()`;
      const rawJson = await this.controller.runJavaScript(expr);
      if (this.disposed) return;
      const outcome = this.decodeOutcome(rawJson);
      if (!outcome.ok) {
        inlineMathStore.resolveFailed(req.key, outcome.start ?? 0, true);
        return;
      }
      const w = Math.min(Math.max(4, Math.ceil(outcome.width ?? 16)), 1024);
      const h = Math.min(Math.max(10, Math.ceil(outcome.height ?? 18)), 256);
      this.stageW = w;
      this.stageH = h;
      await this.controller.runJavaScript(
        `(async()=>{if(window.kettuWaitForPaint){await window.kettuWaitForPaint(${w},${h})}return '1'})()`,
      );
      if (this.disposed) return;
      const density = this.screenDensity();
      const pxW = Math.max(1, Math.ceil(w * density));
      const pxH = Math.max(1, Math.ceil(h * density));
      const pixelMap = await this.captureSnapshot(pxW, pxH);
      if (this.disposed) {
        if (pixelMap !== undefined) {
          try { void pixelMap.release().catch((): void => {}); } catch {}
        }
        return;
      }
      if (pixelMap !== undefined) {
        inlineMathStore.resolveReady(req.key, pixelMap, w, h);
      } else {
        // 快照失败属于渲染降级而非公式语法错误，UI 保持斜体衬线原文展示。
        inlineMathStore.resolveFailed(req.key, -1, false);
      }
    } catch {
      if (!this.disposed) {
        inlineMathStore.resolveFailed(req.key, -1, false);
      }
    }
  }

  build() {
    Stack() {
      if (this.active) {
        Web({ src: $rawfile('render/render.html'), controller: this.controller, incognitoMode: true })
          .id(INLINE_MATH_WEB_ID)
          .width(this.stageW)
          .height(this.stageH)
          .backgroundColor(Color.Transparent)
          .opacity(0)
          .hitTestBehavior(HitTestMode.None)
          .position({ x: -2000, y: -2000 })
          .javaScriptAccess(true)
          .fileAccess(true)
          .domStorageAccess(false)
          .databaseAccess(false)
          .geolocationAccess(false)
          .multiWindowAccess(false)
          .blockNetwork(true)
          .zoomAccess(false)
          .onPageEnd((): void => {
            this.pageLoaded = true;
            this.kickDrain();
          });
      }
    }
    .width(0)
    .height(0)
    .hitTestBehavior(HitTestMode.None);
  }
}
