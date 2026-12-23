// A deleted row turns to dust: its pixels drift off as a wave crosses it, then the list closes over
// the place. The dust is drawn on a canvas only a little larger than the row, over every page.

import { image } from '@kit.ImageKit';
import { displaySync } from '@kit.ArkGraphics2D';
import { curves } from '@kit.ArkUI';
import { vibrator } from '@kit.SensorServiceKit';
import {
  DUST_ROOM_ABOVE, DUST_ROOM_BELOW, DUST_ROOM_LEFT, DUST_ROOM_RIGHT, DustSimulation, parseHexColorToRGBA,
} from '@kettu/kit';
import type { DustPieceSource, DustPixelFormat } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';

/** What the confirmation needs to leave the screen before the row goes. */
const DIALOG_LEAVE_MS: number = 220;
const COLLAPSE_MS: number = 220;
/** More rows at once than this go without dust. */
const MAX_PIECES: number = 6;

export interface DustDissolvePiece {
  /** The row's component id; the row goes blank while its dust shows, by `AppStore.dustVeil`. */
  componentId: string;
  onHold: () => void;
  onCommit: () => void;
  onRollback: () => void;
  performDelete: () => Promise<boolean>;
}

/** Where the canvas stands in the window, in vp, and how many pixels it has. */
interface DustRegion {
  x: number;
  y: number;
  width: number;
  height: number;
  scale: number;
}

interface DustCapture {
  piece: DustDissolvePiece;
  source: DustPieceSource;
}

class DustRun {
  id: number;
  sim: DustSimulation;
  region: DustRegion;

  constructor(id: number, sim: DustSimulation, region: DustRegion) {
    this.id = id;
    this.sim = sim;
    this.region = region;
  }
}

function pause(ms: number): Promise<void> {
  return new Promise<void>((done: () => void): void => { setTimeout((): void => done(), ms); });
}

class RowDustCoordinator {
  private listener: (() => void) | null = null;
  private runs: DustRun[] = [];
  private lastId: number = 0;

  attach(listener: () => void): void {
    this.listener = listener;
  }

  detach(): void {
    this.listener = null;
    this.runs = [];
  }

  active(): DustRun[] {
    return this.runs;
  }

  finish(id: number): void {
    this.runs = this.runs.filter((run: DustRun): boolean => run.id !== id);
    if (this.listener !== null) this.listener();
  }

  private triggerSoftHaptic(): void {
    try {
      vibrator.startVibration(
        { type: 'preset', effectId: 'haptic.effect.soft', count: 1 },
        { id: 0, usage: 'touch' },
      ).catch((): void => {});
    } catch {
      // Haptics are optional on emulators and devices without linear motors.
    }
  }

  private async capture(ui: UIContext, piece: DustDissolvePiece, scale: number,
    background: string): Promise<DustCapture | null> {
    if (piece.componentId.length === 0) return null;
    try {
      const rect = ui.getComponentUtils().getRectangleById(piece.componentId);
      if (rect.size.width <= 0 || rect.size.height <= 0) return null;
      const density = ui.vp2px(1);
      const pixels: image.PixelMap =
        await ui.getComponentSnapshot().get(piece.componentId, { scale: scale / density });
      try {
        const info: image.ImageInfo = pixels.getImageInfoSync();
        const byteCount = pixels.getPixelBytesNumber();
        if (info.size.width <= 0 || info.size.height <= 0 || byteCount <= 0) return null;
        const buffer = new ArrayBuffer(byteCount);
        pixels.readPixelsToBufferSync(buffer);
        const format: DustPixelFormat = info.pixelFormat === image.PixelMapFormat.BGRA_8888 ? 'bgra' : 'rgba';
        const source: DustPieceSource = {
          originX: ui.px2vp(rect.windowOffset.x),
          originY: ui.px2vp(rect.windowOffset.y),
          widthPt: ui.px2vp(rect.size.width),
          heightPt: ui.px2vp(rect.size.height),
          pixelWidth: info.size.width,
          pixelHeight: info.size.height,
          bytesPerRow: Math.floor(byteCount / info.size.height),
          bytes: new Uint8Array(buffer),
          format,
          background: parseHexColorToRGBA(background),
        };
        return { piece, source };
      } finally {
        pixels.release();
      }
    } catch {
      return null;
    }
  }

  /** Room for the dust to drift in around the rows, and the rows' own places inside it. */
  private place(sources: DustPieceSource[], scale: number): DustRegion {
    let left = Number.MAX_VALUE;
    let top = Number.MAX_VALUE;
    let right = 0;
    let bottom = 0;
    for (let i = 0; i < sources.length; i++) {
      left = Math.min(left, sources[i].originX);
      top = Math.min(top, sources[i].originY);
      right = Math.max(right, sources[i].originX + sources[i].widthPt);
      bottom = Math.max(bottom, sources[i].originY + sources[i].heightPt);
    }
    const x = Math.max(0, Math.floor(left - DUST_ROOM_LEFT));
    const y = Math.max(0, Math.floor(top - DUST_ROOM_ABOVE));
    for (let i = 0; i < sources.length; i++) {
      sources[i].originX -= x;
      sources[i].originY -= y;
    }
    return {
      x, y, scale,
      width: Math.ceil(right + DUST_ROOM_RIGHT) - x,
      height: Math.ceil(bottom + DUST_ROOM_BELOW) - y,
    };
  }

  /**
   * Turns the rows to dust and deletes them. The delete goes out once the wave has passed: its
   * answer takes the row off the list, which would close over dust still in its place.
   */
  async dissolve(
    ui: UIContext,
    store: AppStore,
    pieces: DustDissolvePiece[],
    groundHex: string,
  ): Promise<void> {
    if (pieces.length === 0) return;
    if (store.reduceMotion) {
      ui.animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
        for (let i = 0; i < pieces.length; i++) pieces[i].onHold();
      });
      await this.runDeletes(pieces);
      return;
    }
    await pause(DIALOG_LEAVE_MS);

    const scale = Math.min(2, Math.max(1, ui.vp2px(1)));
    const captured: DustCapture[] = [];
    for (let i = 0; i < Math.min(pieces.length, MAX_PIECES); i++) {
      const one = await this.capture(ui, pieces[i], scale, groundHex);
      if (one !== null) captured.push(one);
    }
    const sources = captured.map((one: DustCapture): DustPieceSource => one.source);
    let wait = 0;
    if (sources.length > 0) {
      const region = this.place(sources, scale);
      const sim = DustSimulation.create(sources, scale);
      if (sim !== null) {
        this.triggerSoftHaptic();
        this.runs = this.runs.concat([new DustRun(++this.lastId, sim, region)]);
        if (this.listener !== null) this.listener();
        store.veilRows(captured.map((one: DustCapture): string => one.piece.componentId), true);
        wait = sim.sweepPassedMs(sources.length - 1);
      }
    }
    if (wait > 0) await pause(wait);
    ui.animateTo({ duration: COLLAPSE_MS, curve: curves.cubicBezierCurve(0.2, 0.8, 0.2, 1) }, (): void => {
      for (let i = 0; i < pieces.length; i++) pieces[i].onHold();
    });
    // The row stays blank until it has left the list.
    setTimeout((): void => {
      store.veilRows(captured.map((one: DustCapture): string => one.piece.componentId), false);
    }, COLLAPSE_MS + 60);
    await this.runDeletes(pieces);
  }

  private async runDeletes(pieces: DustDissolvePiece[]): Promise<void> {
    await Promise.all(pieces.map(async (p: DustDissolvePiece): Promise<void> => {
      let gone = false;
      try {
        gone = await p.performDelete();
      } catch {
        gone = false;
      }
      if (gone) p.onCommit();
      else p.onRollback();
    }));
  }

  /** Helper for dissolving a single session row cleanly via AppStore hold/commit/rollback. */
  dissolveSession(
    uiContext: UIContext,
    store: AppStore,
    fullSessionId: string,
    componentId: string,
    groundHex: string,
    onError?: () => void,
  ): void {
    const piece: DustDissolvePiece = {
      componentId,
      onHold: (): void => store.holdDeleteSession(fullSessionId),
      onCommit: (): void => store.commitDeleteSession(fullSessionId),
      onRollback: (): void => {
        store.rollbackDeleteSession(fullSessionId);
        if (onError !== undefined) onError();
      },
      performDelete: (): Promise<boolean> => store.deleteSession(fullSessionId),
    };
    void this.dissolve(uiContext, store, [piece], groundHex);
  }

  /** Helper for dissolving a single workflow task row cleanly via AppStore hold/commit/rollback. */
  dissolveTask(
    uiContext: UIContext,
    store: AppStore,
    hostId: string,
    taskId: string,
    componentId: string,
    groundHex: string,
    onError?: () => void,
  ): void {
    const piece: DustDissolvePiece = {
      componentId,
      onHold: (): void => store.holdDeleteTask(hostId, taskId),
      onCommit: (): void => store.commitDeleteTask(hostId, taskId),
      onRollback: (): void => {
        store.rollbackDeleteTask(hostId, taskId);
        if (onError !== undefined) onError();
      },
      performDelete: (): Promise<boolean> => store.deleteTask(hostId, taskId),
    };
    void this.dissolve(uiContext, store, [piece], groundHex);
  }
}

export const rowDustCoordinator: RowDustCoordinator = new RowDustCoordinator();

/** One run's canvas. Two pictures take turns, so none changes while it is on its way to the screen. */
@Component
struct DustCanvas {
  run: DustRun | undefined = undefined;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private clock: displaySync.DisplaySync | null = null;
  private startMs: number = 0;
  private pictures: image.PixelMap[] = [];
  private turn: number = 0;
  private cells: Uint32Array = new Uint32Array(0);
  private pixelWidth: number = 0;
  private pixelHeight: number = 0;
  private done: boolean = false;

  aboutToDisappear(): void {
    this.stop();
  }

  private begin(): void {
    const run = this.run;
    if (run === undefined || this.clock !== null) return;
    this.pixelWidth = Math.max(1, Math.round(run.region.width * run.region.scale));
    this.pixelHeight = Math.max(1, Math.round(run.region.height * run.region.scale));
    this.cells = new Uint32Array(this.pixelWidth * this.pixelHeight);
    for (let i = 0; i < 2; i++) {
      this.pictures.push(image.createPixelMapSync({
        size: { width: this.pixelWidth, height: this.pixelHeight },
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        srcPixelFormat: image.PixelMapFormat.RGBA_8888,
        alphaType: image.AlphaType.PREMUL,
        editable: true,
      }));
    }
    this.startMs = Date.now();
    this.draw();
    const clock = displaySync.create();
    clock.setExpectedFrameRateRange({ expected: 120, min: 60, max: 120 });
    clock.on('frame', (): void => this.draw());
    clock.start();
    this.clock = clock;
  }

  private stop(): void {
    this.done = true;
    if (this.clock !== null) {
      this.clock.stop();
      this.clock = null;
    }
    for (let i = 0; i < this.pictures.length; i++) void this.pictures[i].release();
    this.pictures = [];
  }

  private draw(): void {
    const run = this.run;
    if (this.done || run === undefined) return;
    const elapsed = Date.now() - this.startMs;
    const lives = run.sim.renderPremultiplied(elapsed, this.cells, this.pixelWidth, this.pixelHeight);
    if (!lives || elapsed >= run.sim.totalDurationMs) {
      this.done = true;
      this.ctx.clearRect(0, 0, run.region.width, run.region.height);
      // Taking the canvas down while its own clock calls would free what the clock still uses.
      setTimeout((): void => rowDustCoordinator.finish(run.id), 0);
      return;
    }
    this.turn = 1 - this.turn;
    const picture = this.pictures[this.turn];
    picture.writeBufferToPixelsSync(this.cells.buffer as ArrayBuffer);
    this.ctx.clearRect(0, 0, run.region.width, run.region.height);
    this.ctx.drawImage(picture, 0, 0, run.region.width, run.region.height);
  }

  build() {
    Canvas(this.ctx)
      .width(this.run?.region.width ?? 0)
      .height(this.run?.region.height ?? 0)
      .onReady((): void => this.begin())
  }
}

@Component
export struct RowDustOverlay {
  @State private runs: DustRun[] = [];

  aboutToAppear(): void {
    rowDustCoordinator.attach((): void => { this.runs = rowDustCoordinator.active(); });
  }

  aboutToDisappear(): void {
    rowDustCoordinator.detach();
  }

  build() {
    if (this.runs.length > 0) {
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach(this.runs, (run: DustRun) => {
          // The canvas may reach past the screen's end; it must not be centred for that.
          Stack({ alignContent: Alignment.TopStart }) {
            DustCanvas({ run });
          }
          .width(run.region.width)
          .height(run.region.height)
          .position({ x: run.region.x, y: run.region.y });
        }, (run: DustRun): string => String(run.id));
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None);
    }
  }
}
