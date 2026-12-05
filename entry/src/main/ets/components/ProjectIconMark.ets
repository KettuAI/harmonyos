// Project icons and Home project tile ported 1:1 from Kettu for iOS ProjectIconMark.swift
// and HomeProjects.swift: two-tone blue folder (with optional Git branch emblem), dashed
// folder for No project, and custom built-in icon or single-emoji support.

import { LengthMetricsUnit } from '@kit.ArkUI';
import type { HostProject, ProjectIcon, ProjectIconColor } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { KettuIcon } from './KettuIcon';

const FOLDER_TAB_PATH: string =
  'M2.5 6.6A2.6 2.6 0 0 1 5.1 4h3.6c.7 0 1.4.3 1.9.8l.9.9c.2.2.5.3.8.3h6.1A2.6 2.6 0 0 1 21 8.6V12H2.5V6.6Z';
const FOLDER_BODY_PATH: string =
  'M2 11.6A2.6 2.6 0 0 1 4.6 9h14.8a2.6 2.6 0 0 1 2.6 2.6v4.8a3.6 3.6 0 0 1-3.6 3.6H5.6A3.6 3.6 0 0 1 2 16.4v-4.8Z';
const DASHED_FOLDER_PATH: string =
  'M8 7H16.75C18.8567 7 19.91 7 20.6667 7.50559C20.9943 7.72447 21.2755 8.00572 21.4944 8.33329C22 9.08996 22 10.1433 22 12.25C22 15.7612 22 17.5167 21.1573 18.7779C20.7926 19.3238 20.3238 19.7926 19.7779 20.1573C18.5167 21 16.7612 21 13.25 21H12C7.28595 21 4.92893 21 3.46447 19.5355C2 18.0711 2 15.714 2 11V7.94427C2 6.1278 2 5.21956 2.38032 4.53806C2.65142 4.05227 3.05227 3.65142 3.53806 3.38032C4.21956 3 5.1278 3 6.94427 3C8.10802 3 8.6899 3 9.19926 3.19101C10.3622 3.62712 10.8418 4.68358 11.3666 5.73313L12 7';

function resolveProjectIconColor(color: ProjectIconColor | undefined, isDark: boolean, fallback: string): string {
  switch (color) {
    case 'red': return isDark ? '#F06A64' : '#DC3F3A';
    case 'orange': return isDark ? '#F58547' : '#E05A1E';
    case 'yellow': return isDark ? '#E6B947' : '#C88D08';
    case 'green': return isDark ? '#45C486' : '#1E8E5A';
    case 'blue': return isDark ? '#58A6FF' : '#1A73E8';
    case 'purple': return isDark ? '#A78BFA' : '#7A5CC0';
    case 'pink': return isDark ? '#F472B6' : '#D63384';
    case 'slate': return isDark ? '#94A3B8' : '#64748B';
    default: return fallback;
  }
}

function mapBuiltInProjectIcon(name: string): string {
  switch (name) {
    case 'folder': return 'folder';
    case 'terminal': return 'terminal';
    case 'git-branch': return 'branch';
    case 'bug': return 'bug';
    case 'settings': return 'settings';
    case 'globe': return 'globe';
    case 'server': return 'server';
    case 'database': return 'database';
    case 'smartphone': return 'phone';
    case 'laptop': return 'computer';
    case 'sparkles': return 'sparkles';
    case 'brain': return 'brain';
    case 'robot': return 'bot';
    case 'bolt': return 'bolt';
    case 'layers': return 'layers';
    case 'file': return 'file';
    case 'chart': return 'activity';
    case 'shield': return 'shield-check';
    case 'lock': return 'lock';
    case 'star': return 'star';
    case 'camera': return 'camera';
    default: return 'folder';
  }
}

/** Two-tone blue folder mark with optional white Git branch emblem, matching iOS ProjectFolderMark. */
@Component
export struct ProjectFolderMark {
  @Prop @Watch('redraw') iconSize: number = 17;
  @Prop @Watch('redraw') isRepo: boolean = false;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private ready: boolean = false;

  redraw(): void {
    if (!this.ready) return;
    const ctx = this.ctx;
    const sizePx = this.getUIContext().vp2px(this.iconSize);
    ctx.resetTransform();
    ctx.clearRect(0, 0, sizePx, sizePx);
    const scale = sizePx / 24;
    ctx.scale(scale, scale);
    ctx.fillStyle = '#1A8CF0';
    ctx.fill(new Path2D(FOLDER_TAB_PATH));
    ctx.fillStyle = '#45B6FF';
    ctx.fill(new Path2D(FOLDER_BODY_PATH));
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Canvas(this.ctx)
        .width(this.iconSize)
        .height(this.iconSize)
        .onReady(() => {
          this.ready = true;
          this.redraw();
        });
      if (this.isRepo) {
        KettuIcon({ icon: 'branch', iconSize: this.iconSize * 0.52, tint: '#FFFFFF' })
          .offset({ y: this.iconSize * 0.12 });
      }
    }
    .width(this.iconSize)
    .height(this.iconSize);
  }
}

/** Dashed folder outline used for "No project" rows, matching iOS DashedFolder. */
@Component
export struct DashedFolderMark {
  @Prop @Watch('redraw') iconSize: number = 17;
  @Prop @Watch('redraw') tint: string = '#636363';
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private ready: boolean = false;

  redraw(): void {
    if (!this.ready) return;
    const ctx = this.ctx;
    const sizePx = this.getUIContext().vp2px(this.iconSize);
    ctx.resetTransform();
    ctx.clearRect(0, 0, sizePx, sizePx);
    const scale = sizePx / 24;
    ctx.scale(scale, scale);
    ctx.strokeStyle = this.tint;
    ctx.lineWidth = 1.4;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.setLineDash([2.3, 2.3]);
    ctx.stroke(new Path2D(DASHED_FOLDER_PATH));
    ctx.setLineDash([]);
  }

  build() {
    Canvas(this.ctx)
      .width(this.iconSize)
      .height(this.iconSize)
      .onReady(() => {
        this.ready = true;
        this.redraw();
      });
  }
}

/** Renders a project's custom icon (built-in or emoji), default two-tone folder, or No-project dashed folder. */
@Component
export struct ProjectIconMark {
  @Prop project: HostProject | undefined = undefined;
  @Prop isNoProject: boolean = false;
  @Prop iconSize: number = 17;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;

  private customIcon(): ProjectIcon | undefined {
    return this.isNoProject ? undefined : this.project?.icon;
  }

  build() {
    if (this.isNoProject || this.project === undefined) {
      DashedFolderMark({ iconSize: this.iconSize, tint: this.palette.iconInk });
    } else if (this.customIcon() === undefined) {
      ProjectFolderMark({ iconSize: this.iconSize, isRepo: this.project.isRepository === true });
    } else if (this.customIcon()!.kind === 'emoji') {
      Text(this.customIcon()!.value)
        .fontSize(Math.max(10, this.iconSize * 0.84))
        .maxLines(1)
        .textAlign(TextAlign.Center)
        .width(this.iconSize)
        .height(this.iconSize);
    } else {
      KettuIcon({
        icon: mapBuiltInProjectIcon(this.customIcon()!.value),
        iconSize: this.iconSize,
        tint: resolveProjectIconColor(this.customIcon()!.color, this.isDark, this.palette.iconInk),
      });
    }
  }
}

/** Leading rounded square tile for a project row on Home, matching iOS ProjectTile / MarkTile(.small). */
@Component
export struct ProjectTile {
  @Prop project: HostProject | undefined = undefined;
  @Prop isNoProject: boolean = false;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop waiting: boolean = false;
  @Prop running: boolean = false;
  @Prop tileSize: number = 34;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        ProjectIconMark({
          project: this.project,
          isNoProject: this.isNoProject,
          iconSize: 17,
          palette: this.palette,
          isDark: this.isDark,
        });
      }
      .width(this.tileSize)
      .height(this.tileSize)
      .borderRadius(9)
      .backgroundColor(this.isDark ? '#1D1D20' : '#FFFFFF')
      .border({ width: 0.5, color: this.palette.line });

      if (this.waiting) {
        Column()
          .width(10)
          .height(10)
          .borderRadius(5)
          .backgroundColor(this.palette.attDot)
          .border({ width: 2, color: this.palette.app })
          .position({ x: this.tileSize - 7, y: -3 });
      }
      if (this.running) {
        Row({ space: 2 }) {
          Column().width(3).height(3).borderRadius(1.5).backgroundColor(this.palette.fox);
          Column().width(3).height(3).borderRadius(1.5).backgroundColor(this.palette.fox);
          Column().width(3).height(3).borderRadius(1.5).backgroundColor(this.palette.fox);
        }
        .padding({ left: 4, right: 4, top: 3, bottom: 3 })
        .borderRadius(999)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .position({ x: this.tileSize - 16, y: this.tileSize - 9 });
      }
    }
    .width(this.tileSize)
    .height(this.tileSize);
  }
}
