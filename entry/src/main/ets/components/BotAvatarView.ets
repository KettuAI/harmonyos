// Squircle Bot avatar rendering the twelve native origami animals (with layered state poses,
// corner marks, beat replay, and done flourish), monogram tiles, or custom images (bots.readAvatar).
// Aligned 1:1 with Kettu desktop (bot-avatar.tsx, bot-figure.tsx, bot-figure.css).

import { LengthMetricsUnit } from '@kit.ArkUI';
import { HOST_FOREGROUND_KEY } from '../entryability/EntryAbility';
import {
  BOT_FIGURE_DONE_MS,
  botAvatarTileBg,
  botAvatarTileFg,
  botFigureBeatRangeMs,
  botFigureColors,
  botFigureFrameBox,
  botFigureOneShotDurationMs,
  botFigureSpec,
  botStatusToFigureState,
  botTurnDotChaseOpacity,
  evaluateBotFigureFrame,
  figureLineStrokeHex,
  figureLineWidth,
  figureToneHex,
} from '@kettu/kit';
import type {
  BotAvatar,
  BotAvatarPalette,
  BotFigureColors,
  BotStatus,
  EvaluatedFigureFrame,
  FigureMotionMode,
  FigureNode,
  FigureState,
  FigureTransform,
} from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { withAlpha } from '../theme/PullColors';
import { KettuIcon } from './KettuIcon';

export const BOT_AVATAR_ACTIVE_TAB_KEY = 'kettu_bot_avatar_active_tab';

export interface BotAvatarGradientColors {
  top: string;
  bottom: string;
  ink: string;
}

export function botAvatarGradient(pal: BotAvatarPalette, isDark: boolean): BotAvatarGradientColors {
  const bg = botAvatarTileBg(pal, isDark);
  const ink = botAvatarTileFg(pal, isDark);
  return { top: bg, bottom: bg, ink };
}

function applyTileTransform(
  ctx: CanvasRenderingContext2D,
  tf: FigureTransform,
  pivotX: number,
  pivotY: number,
  sizePx: number,
): void {
  const hasPre = tf.txPct !== 0 || tf.tyPct !== 0;
  const hasRot = tf.rotDeg !== 0;
  const hasScale = tf.scaleX !== 1 || tf.scaleY !== 1;
  const hasPost = tf.postTxPct !== 0 || tf.postTyPct !== 0;
  if (!hasPre && !hasRot && !hasScale && !hasPost) return;

  ctx.translate(pivotX, pivotY);
  if (hasPre) {
    ctx.translate((tf.txPct * sizePx) / 100, (tf.tyPct * sizePx) / 100);
  }
  if (hasRot) {
    ctx.rotate((tf.rotDeg * Math.PI) / 180);
  }
  if (hasScale) {
    ctx.scale(tf.scaleX, tf.scaleY);
  }
  if (hasPost) {
    ctx.translate((tf.postTxPct * sizePx) / 100, (tf.postTyPct * sizePx) / 100);
  }
  ctx.translate(-pivotX, -pivotY);
}

function drawRoundedRectPath(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  r: number,
): void {
  const cr = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + cr, y);
  ctx.lineTo(x + w - cr, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + cr);
  ctx.lineTo(x + w, y + h - cr);
  ctx.quadraticCurveTo(x + w, y + h, x + w - cr, y + h);
  ctx.lineTo(x + cr, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - cr);
  ctx.lineTo(x, y + cr);
  ctx.quadraticCurveTo(x, y, x + cr, y);
  ctx.closePath();
}

function drawVectorZ(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  size: number,
  color: string,
  alpha: number,
): void {
  if (alpha <= 0.01) return;
  ctx.save();
  ctx.globalAlpha *= alpha;
  ctx.strokeStyle = color;
  ctx.lineWidth = Math.max(1, size * 0.24);
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(x + size, y);
  ctx.lineTo(x, y + size);
  ctx.lineTo(x + size, y + size);
  ctx.stroke();
  ctx.restore();
}

@Component
export struct BotFigureCanvas {
  @Prop @Watch('onVisualChange') preset: string = 'fox';
  @Prop @Watch('onVisualChange') paletteKey: BotAvatarPalette = 'fox';
  /** Tile size in vp; pass 0 to auto-fit the Canvas container bounds (e.g. picker grid). */
  @Prop @Watch('onModeChange') avatarSize: number = 44;
  @Prop @Watch('onStatusChange') status: BotStatus | '' = '';
  /** Done and not looked at yet: the figure rests pleased. */
  @Prop @Watch('onStatusChange') unread: boolean = false;
  @Prop @Watch('onVisualChange') isDark: boolean = false;
  @Prop @Watch('onVisualChange') ground: string = '#FFFFFF';
  @Prop @Watch('onVisualChange') attDotColor: string = '#FA5615';
  @Prop @Watch('onVisualChange') successColor: string = '#2E7550';
  @Prop @Watch('onVisualChange') foxColor: string = '#FA5615';
  @Prop @Watch('onVisualChange') mutedInkColor: string = '#98989B';
  @Prop @Watch('onModeChange') showMarks: boolean = true;
  @Prop @Watch('onModeChange') quiet: boolean = false;
  @Prop @Watch('onModeChange') reduceMotion: boolean = false;
  /** Main tab index owning this avatar (0 = Home, 1 = Bots), or -1 when not inside a tab. */
  @Prop @Watch('onVisibilityChange') ownerTab: number = -1;
  @StorageProp(BOT_AVATAR_ACTIVE_TAB_KEY) @Watch('onVisibilityChange') activeTab: number = 0;
  @StorageProp(HOST_FOREGROUND_KEY) @Watch('onVisibilityChange') hostForeground: boolean = true;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private ready: boolean = false;
  private areaVisible: boolean = false;
  private motionActive: boolean = false;
  private lastStatus: BotStatus | '' = '';
  private lastUnread: boolean = false;
  private currentState: FigureState = 'idle';
  private prevState: FigureState = 'idle';
  private poseStartMs: number = 0;
  private motionStartMs: number = 0;
  private motionMode: FigureMotionMode = 'still';
  private stopMotionAtMs: number = 0;
  private frameTimer: number = -1;
  private beatTimer: number = -1;
  private doneTimer: number = -1;

  aboutToAppear(): void {
    this.lastStatus = this.status;
    this.lastUnread = this.unread;
    this.currentState = this.restingState();
    this.prevState = this.currentState;
    this.motionActive = this.isMotionAllowed();
    this.configureMotion(false);
  }

  aboutToDisappear(): void {
    this.motionActive = false;
    this.stopAllTimers();
  }

  private isTabActive(): boolean {
    return this.ownerTab < 0 || this.activeTab === this.ownerTab;
  }

  private isMotionAllowed(): boolean {
    return this.hostForeground && this.isTabActive() && this.areaVisible;
  }

  private setAreaVisible(visible: boolean): void {
    if (this.areaVisible === visible) return;
    this.areaVisible = visible;
    this.onVisibilityChange();
  }

  private suspendMotion(): void {
    this.stopAllTimers();
    if (this.currentState === 'done') {
      this.currentState = botStatusToFigureState(this.lastStatus);
    }
    this.prevState = this.currentState;
    this.motionMode = 'still';
    this.stopMotionAtMs = 0;
  }

  onVisibilityChange(): void {
    const allowed = this.isMotionAllowed();
    if (allowed === this.motionActive) return;
    this.motionActive = allowed;
    if (!allowed) {
      this.suspendMotion();
    } else {
      this.configureMotion(false);
      this.redraw();
    }
  }

  private stopAllTimers(): void {
    this.stopFrameTimer();
    this.stopBeatTimer();
    this.stopDoneTimer();
  }

  private stopFrameTimer(): void {
    if (this.frameTimer >= 0) {
      clearInterval(this.frameTimer);
      this.frameTimer = -1;
    }
  }

  private stopBeatTimer(): void {
    if (this.beatTimer >= 0) {
      clearTimeout(this.beatTimer);
      this.beatTimer = -1;
    }
  }

  private stopDoneTimer(): void {
    if (this.doneTimer >= 0) {
      clearTimeout(this.doneTimer);
      this.doneTimer = -1;
    }
  }

  private isStillMode(): boolean {
    return this.quiet || (this.avatarSize > 0 && this.avatarSize < 40);
  }

  private restingState(): FigureState {
    const state = botStatusToFigureState(this.status);
    return state === 'idle' && this.unread ? 'done' : state;
  }

  onStatusChange(): void {
    if (this.status === this.lastStatus && this.unread === this.lastUnread) return;
    this.lastUnread = this.unread;
    const wasRunning = this.lastStatus === 'running';
    const nextStatus = this.status;
    this.lastStatus = nextStatus;
    this.stopDoneTimer();

    if (wasRunning && (nextStatus === 'idle' || nextStatus === '') && this.isMotionAllowed()) {
      this.prevState = this.currentState;
      this.currentState = 'done';
      this.configureMotion(true);
      this.redraw();
      this.doneTimer = setTimeout((): void => {
        this.doneTimer = -1;
        this.prevState = this.currentState;
        this.currentState = this.restingState();
        this.configureMotion(true);
        this.redraw();
      }, BOT_FIGURE_DONE_MS);
      return;
    }

    this.prevState = this.currentState;
    this.currentState = this.restingState();
    this.configureMotion(true);
    this.redraw();
  }

  onModeChange(): void {
    this.configureMotion(false);
    this.redraw();
  }

  onVisualChange(): void {
    this.redraw();
  }

  private startFrameLoop(): void {
    if (this.frameTimer >= 0 || !this.isMotionAllowed()) return;
    this.frameTimer = setInterval((): void => {
      if (!this.isMotionAllowed()) {
        this.suspendMotion();
        return;
      }
      const now = Date.now();
      if (this.stopMotionAtMs > 0 && now >= this.stopMotionAtMs) {
        this.stopFrameTimer();
        if (this.motionMode === 'once') {
          this.motionMode = 'still';
        }
        this.prevState = this.currentState;
        this.redraw();
        this.scheduleNextBeatIfNeeded();
        return;
      }
      this.redraw();
    }, 33);
  }

  private scheduleNextBeatIfNeeded(): void {
    this.stopBeatTimer();
    if (this.reduceMotion || this.isStillMode() || !this.isMotionAllowed()) return;
    const range = botFigureBeatRangeMs(this.currentState);
    if (range === null) return;
    const delay = range[0] + Math.random() * (range[1] - range[0]);
    this.beatTimer = setTimeout((): void => {
      this.beatTimer = -1;
      if (this.reduceMotion || this.isStillMode() || !this.isMotionAllowed()) return;
      const now = Date.now();
      this.motionMode = 'once';
      this.motionStartMs = now;
      this.stopMotionAtMs = now + botFigureOneShotDurationMs(this.preset, this.currentState);
      this.redraw();
      this.startFrameLoop();
    }, delay);
  }

  private configureMotion(stateJustChanged: boolean): void {
    this.stopFrameTimer();
    this.stopBeatTimer();

    if (this.reduceMotion || !this.isMotionAllowed()) {
      this.motionMode = 'still';
      this.stopMotionAtMs = 0;
      this.prevState = this.currentState;
      return;
    }

    const now = Date.now();
    const still = this.isStillMode();

    if (this.currentState === 'done') {
      this.motionMode = 'once';
      this.poseStartMs = now;
      this.motionStartMs = now;
      this.stopMotionAtMs = now + Math.max(BOT_FIGURE_DONE_MS, botFigureOneShotDurationMs(this.preset, 'done'));
      this.startFrameLoop();
      return;
    }

    if (this.currentState === 'working' && !still) {
      this.motionMode = 'infinite';
      this.poseStartMs = stateJustChanged ? now : now - 1000;
      this.motionStartMs = now;
      this.stopMotionAtMs = 0;
      this.startFrameLoop();
      return;
    }

    if (still) {
      if (stateJustChanged) {
        this.motionMode = 'once';
        this.poseStartMs = now;
        this.motionStartMs = now;
        this.stopMotionAtMs = now + botFigureOneShotDurationMs(this.preset, this.currentState);
        this.startFrameLoop();
      } else {
        this.motionMode = 'still';
        this.stopMotionAtMs = 0;
        this.prevState = this.currentState;
      }
      return;
    }

    // Large resting states (idle / paused / needs): animate once on state change, then beat-replay
    if (stateJustChanged) {
      this.motionMode = 'once';
      this.poseStartMs = now;
      this.motionStartMs = now;
      this.stopMotionAtMs = now + botFigureOneShotDurationMs(this.preset, this.currentState);
      this.startFrameLoop();
    } else {
      this.motionMode = 'still';
      this.stopMotionAtMs = 0;
      this.prevState = this.currentState;
      this.scheduleNextBeatIfNeeded();
    }
  }

  private drawNodes(
    ctx: CanvasRenderingContext2D,
    nodes: FigureNode[],
    frame: EvaluatedFigureFrame,
    colors: BotFigureColors,
    tx: number,
    ty: number,
    fit: number,
    sizePx: number,
  ): void {
    const unitPx = (sizePx * fit) / 100;
    const toX = (x: number): number => ((tx + (x - 50) * fit) / 100) * sizePx;
    const toY = (y: number): number => ((ty + (y - 50) * fit) / 100) * sizePx;

    for (let i = 0; i < nodes.length; i++) {
      const node = nodes[i];
      if (node.k === 'poly') {
        const pts = node.points;
        if (pts.length < 4) continue;
        const hex = figureToneHex(colors, node.tone);
        ctx.fillStyle = hex;
        ctx.strokeStyle = hex;
        ctx.lineWidth = Math.max(0.5, 0.5 * unitPx);
        ctx.lineJoin = 'round';
        ctx.beginPath();
        ctx.moveTo(toX(pts[0]), toY(pts[1]));
        for (let j = 2; j < pts.length; j += 2) {
          ctx.lineTo(toX(pts[j]), toY(pts[j + 1]));
        }
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
      } else if (node.k === 'line') {
        ctx.strokeStyle = figureLineStrokeHex(colors, node.kind);
        ctx.lineWidth = figureLineWidth(node.kind) * unitPx;
        ctx.lineCap = 'round';
        ctx.lineJoin = 'round';
        ctx.beginPath();
        for (let j = 0; j < node.cmds.length; j++) {
          const cmd = node.cmds[j];
          if (cmd.op === 'M') {
            ctx.moveTo(toX(cmd.x), toY(cmd.y));
          } else if (cmd.op === 'L') {
            ctx.lineTo(toX(cmd.x), toY(cmd.y));
          } else {
            ctx.quadraticCurveTo(toX(cmd.cx), toY(cmd.cy), toX(cmd.x), toY(cmd.y));
          }
        }
        ctx.stroke();
      } else if (node.k === 'drop') {
        ctx.fillStyle = colors.spout;
        ctx.beginPath();
        ctx.arc(toX(node.cx), toY(node.cy), node.r * unitPx, 0, Math.PI * 2);
        ctx.fill();
      } else if (node.k === 'eyes') {
        ctx.save();
        if (frame.lookTxPct !== 0) {
          ctx.translate((frame.lookTxPct * sizePx) / 100, 0);
        }
        const rPx = node.r * unitPx;
        const arcLineW = Math.max(0.8, rPx * 0.62);
        for (let e = 0; e < node.at.length; e++) {
          const pt = node.at[e];
          const ex = toX(pt.x);
          const ey = toY(pt.y);
          ctx.save();
          ctx.translate(ex, ey);
          ctx.scale(frame.eyeScaleX, frame.eyeScaleY);
          if (frame.dotOpacity > 0.01) {
            ctx.save();
            ctx.globalAlpha *= frame.dotOpacity;
            ctx.scale(1, frame.dotScaleY);
            ctx.fillStyle = colors.ink;
            ctx.beginPath();
            ctx.arc(0, 0, rPx, 0, Math.PI * 2);
            ctx.fill();
            ctx.restore();
          }
          if (frame.closedOpacity > 0.01) {
            ctx.save();
            ctx.globalAlpha *= frame.closedOpacity;
            ctx.strokeStyle = colors.ink;
            ctx.lineWidth = arcLineW;
            ctx.lineCap = 'round';
            ctx.beginPath();
            ctx.moveTo(-rPx, -rPx * 0.1);
            ctx.quadraticCurveTo(0, rPx * 0.95, rPx, -rPx * 0.1);
            ctx.stroke();
            ctx.restore();
          }
          if (frame.happyOpacity > 0.01) {
            ctx.save();
            ctx.globalAlpha *= frame.happyOpacity;
            ctx.strokeStyle = colors.ink;
            ctx.lineWidth = arcLineW;
            ctx.lineCap = 'round';
            ctx.beginPath();
            ctx.moveTo(-rPx, rPx * 0.55);
            ctx.quadraticCurveTo(0, -rPx * 0.95, rPx, rPx * 0.55);
            ctx.stroke();
            ctx.restore();
          }
          ctx.restore();
        }
        ctx.restore();
      } else if (node.k === 'part') {
        const ps = frame.parts.get(node.name);
        if (ps !== undefined && ps.opacity <= 0.005) continue;
        ctx.save();
        if (ps !== undefined) {
          ctx.globalAlpha *= ps.opacity;
          const pivX = toX(node.ox);
          const pivY = toY(node.oy);
          applyTileTransform(ctx, ps.pose, pivX, pivY, sizePx);
          applyTileTransform(ctx, ps.anim, pivX, pivY, sizePx);
        }
        this.drawNodes(ctx, node.kids, frame, colors, tx, ty, fit, sizePx);
        ctx.restore();
      }
    }
  }

  private drawCornerMark(
    ctx: CanvasRenderingContext2D,
    frame: EvaluatedFigureFrame,
    colors: BotFigureColors,
    sizePx: number,
    motionElapsedMs: number,
  ): void {
    if (!this.showMarks || this.quiet || this.avatarSize < 28 || this.currentState === 'idle') {
      return;
    }
    const left = sizePx * 0.075;
    const top = sizePx * 0.075;
    const w = sizePx * 0.19;
    const mx = left + w / 2;
    const my = top + w / 2;

    ctx.save();
    ctx.globalAlpha *= frame.markInOpacity;
    ctx.translate(mx, my);
    ctx.scale(frame.markInScale, frame.markInScale);
    ctx.translate(-mx, -my);

    if (this.currentState === 'working') {
      drawRoundedRectPath(ctx, left, top, w, w, w * 0.32);
      ctx.fillStyle = colors.ink;
      ctx.fill();
      ctx.strokeStyle = this.ground;
      ctx.lineWidth = Math.max(1, sizePx * 0.02);
      ctx.stroke();

      const pad = sizePx * 0.025;
      const inner = Math.max(2, w - pad * 2);
      const cell = inner / 3;
      const dotR = Math.max(0.8, cell * 0.31);
      const stillDots = this.reduceMotion || this.motionMode === 'still';
      ctx.fillStyle = this.foxColor;
      for (let idx = 0; idx < 9; idx++) {
        const col = idx % 3;
        const row = Math.floor(idx / 3);
        const cx = left + pad + (col + 0.5) * cell;
        const cy = top + pad + (row + 0.5) * cell;
        ctx.save();
        ctx.globalAlpha *= botTurnDotChaseOpacity(idx, motionElapsedMs, stillDots);
        ctx.beginPath();
        ctx.arc(cx, cy, dotR, 0, Math.PI * 2);
        ctx.fill();
        ctx.restore();
      }
    } else if (this.currentState === 'needs') {
      ctx.translate(mx, my);
      ctx.scale(frame.needsPingScale, frame.needsPingScale);
      ctx.translate(-mx, -my);
      const r = w * 0.45;
      ctx.beginPath();
      ctx.arc(mx, my, r, 0, Math.PI * 2);
      ctx.strokeStyle = this.ground;
      ctx.lineWidth = Math.max(1.2, w * 0.14);
      ctx.stroke();
      ctx.fillStyle = this.attDotColor;
      ctx.fill();

      ctx.strokeStyle = colors.light;
      ctx.lineWidth = Math.max(1.2, w * 0.13);
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(mx, my - w * 0.22);
      ctx.lineTo(mx, my + w * 0.055);
      ctx.stroke();

      ctx.fillStyle = colors.light;
      ctx.beginPath();
      ctx.arc(mx, my + w * 0.22, Math.max(0.9, w * 0.068), 0, Math.PI * 2);
      ctx.fill();
    } else if (this.currentState === 'done') {
      const r = w * 0.45;
      ctx.beginPath();
      ctx.arc(mx, my, r, 0, Math.PI * 2);
      ctx.strokeStyle = this.ground;
      ctx.lineWidth = Math.max(1.2, w * 0.14);
      ctx.stroke();
      ctx.fillStyle = this.successColor;
      ctx.fill();

      ctx.strokeStyle = colors.light;
      ctx.lineWidth = Math.max(1.2, w * 0.13);
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(mx - w * 0.2, my + w * 0.02);
      ctx.lineTo(mx - w * 0.06, my + w * 0.16);
      ctx.lineTo(mx + w * 0.21, my - w * 0.13);
      ctx.stroke();
    } else if (this.currentState === 'paused') {
      const z1Size = w * 0.48;
      const z2Size = w * 0.36;
      drawVectorZ(
        ctx,
        left + (frame.zFirst.txPct * sizePx) / 100,
        top + w * 0.4 + (frame.zFirst.tyPct * sizePx) / 100,
        z1Size,
        this.mutedInkColor,
        frame.zFirst.opacity,
      );
      drawVectorZ(
        ctx,
        left + w * 0.45 + (frame.zSecond.txPct * sizePx) / 100,
        top + (frame.zSecond.tyPct * sizePx) / 100,
        z2Size,
        this.mutedInkColor,
        frame.zSecond.opacity,
      );
    }

    ctx.restore();
  }

  redraw(): void {
    if (!this.ready) return;
    const ctx = this.ctx;
    const wPx = ctx.width > 0 ? ctx.width : this.getUIContext().vp2px(this.avatarSize > 0 ? this.avatarSize : 44);
    const hPx = ctx.height > 0 ? ctx.height : wPx;
    const sizePx = Math.min(wPx, hPx);
    if (sizePx <= 0) return;

    const now = Date.now();
    const poseElapsedMs = Math.max(0, now - this.poseStartMs);
    const motionElapsedMs = Math.max(0, now - this.motionStartMs);

    const spec = botFigureSpec(this.preset);
    const small = this.avatarSize > 0 && this.avatarSize <= 24;
    const box = botFigureFrameBox(spec, small);
    const colors = botFigureColors(this.paletteKey, this.isDark);
    const frame = evaluateBotFigureFrame(
      this.preset,
      this.currentState,
      this.prevState,
      poseElapsedMs,
      motionElapsedMs,
      this.motionMode,
    );

    ctx.resetTransform();
    ctx.globalAlpha = 1;
    ctx.clearRect(0, 0, wPx, hPx);

    // Center square canvas when container is slightly non-square
    const offX = (wPx - sizePx) / 2;
    const offY = (hPx - sizePx) / 2;
    ctx.save();
    ctx.translate(offX, offY);

    // Tile background fill
    ctx.fillStyle = colors.bg;
    ctx.fillRect(0, 0, sizePx, sizePx);

    // Working heat glow
    if (frame.glowOpacity > 0.005) {
      ctx.save();
      ctx.globalAlpha = frame.glowOpacity;
      ctx.fillStyle = colors.paper;
      ctx.fillRect(0, 0, sizePx, sizePx);
      ctx.restore();
    }

    // Layered origami figure
    const toX = (x: number): number => ((box.tx + (x - 50) * box.fit) / 100) * sizePx;
    const toY = (y: number): number => ((box.ty + (y - 50) * box.fit) / 100) * sizePx;
    ctx.save();
    applyTileTransform(ctx, frame.bodyPose, toX(spec.poseX), toY(spec.poseY), sizePx);
    applyTileTransform(ctx, frame.bodyLoop, toX(spec.loopX), toY(spec.loopY), sizePx);
    this.drawNodes(ctx, spec.nodes, frame, colors, box.tx, box.ty, box.fit, sizePx);
    ctx.restore();

    // Top-left state corner mark (>= 28vp, non-quiet)
    this.drawCornerMark(ctx, frame, colors, sizePx, motionElapsedMs);

    ctx.restore();
  }

  build() {
    Canvas(this.ctx)
      .width(this.avatarSize > 0 ? this.avatarSize : '100%')
      .height(this.avatarSize > 0 ? this.avatarSize : '100%')
      .onReady((): void => {
        this.ready = true;
        this.redraw();
      })
      .onAreaChange((): void => {
        this.redraw();
      })
      .onVisibleAreaChange([0], (isExpanding: boolean, currentRatio: number): void => {
        this.setAreaVisible(currentRatio > 0 || isExpanding);
      })
      .accessibilityLevel('no');
  }
}

@Component
export struct BotAvatarView {
  @Prop avatar: BotAvatar;
  @Prop avatarSize: number = 44;
  @Prop status: BotStatus | '' = '';
  @Prop unread: boolean = false;
  @Prop isPrivate: boolean = false;
  /** Its computer cannot be reached: gray, still, and with no state to tell. */
  @Prop offline: boolean = false;
  @Prop fallbackName: string = '';
  @Prop ground: string = '#FFFFFF';
  @Prop showReadyDot: boolean = false;
  /** Off where the row says the state at its end instead. */
  @Prop showStatus: boolean = true;
  @Prop customImageUrl: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop quiet: boolean = false;
  @Prop reduceMotion: boolean = false;
  @Prop ownerTab: number = -1;

  private radius(): number {
    return Math.max(4, this.avatarSize * 0.265);
  }

  private paletteKey(): BotAvatarPalette {
    return this.avatar.palette ?? 'fox';
  }

  private initials(): string {
    const raw = (this.avatar.kind === 'monogram' ? (this.avatar.text ?? '') : '').trim();
    if (raw.length > 0) return raw.slice(0, 2).toUpperCase();
    const fallback = this.fallbackName.trim();
    return fallback.length > 0 ? fallback.slice(0, 1).toUpperCase() : 'B';
  }

  private isPreset(): boolean {
    return this.avatar.kind === 'preset';
  }

  private usesCornerMark(): boolean {
    return this.isPreset() && !this.quiet && this.avatarSize >= 28;
  }

  private dotColor(): string {
    if (!this.showStatus) return '';
    if (this.offline) return this.palette.disabled;
    if (this.usesCornerMark()) {
      // Corner mark shows running / needs_you / paused; keep only the subtle ready channel dot on idle.
      if (this.status === 'idle' && this.showReadyDot) return this.palette.online;
      return '';
    }
    if (this.status === 'needs_you') return this.palette.attDot;
    if (this.status === 'running') return this.palette.online;
    if (this.status === 'paused') return this.palette.disabled;
    if (this.status === 'idle' && this.showReadyDot) return this.palette.online;
    return '';
  }

  private dotSize(): number {
    return Math.max(8, Math.min(11, this.avatarSize * 0.24));
  }

  private dotOffset(): number {
    return Math.max(1.5, this.avatarSize * 0.045);
  }

  private lockSize(): number {
    return Math.max(14, Math.min(18, this.avatarSize * 0.34));
  }

  @Builder
  private PrivateBadge() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(this.lockSize() - 3)
        .height(this.lockSize() - 3)
        .borderRadius(this.lockSize() / 2)
        .backgroundColor(withAlpha(this.palette.ink3, 0.16));
      KettuIcon({ icon: 'lock', iconSize: this.lockSize() * 0.6, tint: this.palette.ink2 });
    }
    .width(this.lockSize())
    .height(this.lockSize())
    .borderRadius(this.lockSize() / 2)
    .backgroundColor(this.ground)
    .position({
      x: this.avatarSize - this.lockSize() + Math.max(2, this.avatarSize * 0.06),
      y: -Math.max(2, this.avatarSize * 0.06),
    });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.avatar.kind === 'image' && this.customImageUrl.length > 0) {
          Image(this.customImageUrl)
            .width(this.avatarSize)
            .height(this.avatarSize)
            .objectFit(ImageFit.Cover)
            .scale({
              x: Math.max(1.0, Math.min(4.0, this.avatar.crop?.scale ?? 1.0)),
              y: Math.max(1.0, Math.min(4.0, this.avatar.crop?.scale ?? 1.0)),
            })
            .offset({
              x: (this.avatar.crop?.x ?? 0) * this.avatarSize,
              y: (this.avatar.crop?.y ?? 0) * this.avatarSize,
            });
        } else if (this.avatar.kind === 'monogram' || this.avatar.kind === 'image') {
          Text(this.initials())
            .fontSize(this.avatarSize * (this.initials().length > 1 ? 0.36 : 0.44))
            .fontWeight(FontWeight.Bold)
            .fontColor(botAvatarTileFg(this.avatar.kind === 'image' ? 'slate' : this.paletteKey(), this.isDark))
            .maxLines(1);
        } else {
          BotFigureCanvas({
            preset: this.avatar.preset ?? 'fox',
            paletteKey: this.paletteKey(),
            avatarSize: this.avatarSize,
            status: this.offline ? '' : this.status,
            unread: this.unread && !this.offline && !this.quiet,
            isDark: this.isDark,
            ground: this.ground,
            attDotColor: this.palette.attDot,
            successColor: this.palette.success,
            foxColor: this.palette.fox,
            mutedInkColor: this.palette.ink3,
            showMarks: this.showStatus && !this.quiet && !this.offline && this.avatarSize >= 28,
            quiet: this.quiet || this.offline,
            reduceMotion: this.reduceMotion,
            ownerTab: this.ownerTab,
          });
        }
      }
      .width(this.avatarSize)
      .height(this.avatarSize)
      .borderRadius(this.radius())
      .clip(true)
      .backgroundColor(botAvatarTileBg(this.avatar.kind === 'image' ? 'slate' : this.paletteKey(), this.isDark))
      .border({ width: 0.5, color: this.palette.line })
      .opacity(this.offline ? 0.62 : this.status === 'paused' ? 0.55 : 1)
      .grayscale(this.offline || this.status === 'paused' ? 1 : 0);

      if (this.isPrivate && this.avatarSize >= 28) {
        this.PrivateBadge();
      }

      if (this.dotColor().length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(this.dotSize())
            .height(this.dotSize())
            .borderRadius(this.dotSize() / 2)
            .backgroundColor(this.dotColor());
        }
        .padding(2)
        .borderRadius((this.dotSize() + 4) / 2)
        .backgroundColor(this.ground)
        .offset({ x: this.dotOffset(), y: this.dotOffset() });
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize);
  }
}
