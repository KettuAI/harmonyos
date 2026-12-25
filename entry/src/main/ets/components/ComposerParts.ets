// Shared parts of the composer's floating menu cards, ported from Kettu for iOS
// (MenuCard.swift, ComposerParts.swift, ComposerTray.swift): the folder marks, the tray item,
// menu rows and rules, the segmented control and the agent online mark.

import { LengthMetrics, LengthMetricsUnit } from '@kit.ArkUI';
import { modelLine } from '@kettu/kit';
import type { ModelWords } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';
import { agentMarkMedia } from './AgentMark';
import { KettuIcon } from './KettuIcon';

interface LinePart {
  text: string;
  color: string;
  weight: FontWeight;
  /** The part with the lowest rank is cut first. */
  rank: number;
}

const PART_GAP: number = 4;
/** Less room than this shows nothing of a part but its ellipsis. */
const PART_MIN_WIDTH: number = 24;

/** Texts on one line, each as wide as it needs until the space ends, which it does by their rank. */
@Component
struct RankedLine {
  @Prop parts: LinePart[] = [];
  @Prop textSize: number = 14;

  onMeasureSize(_self: GeometryInfo, children: Array<Measurable>, constraint: ConstraintSizeOptions): SizeResult {
    const byRank = children.map((_child: Measurable, index: number): number => index)
      .sort((a: number, b: number): number => (this.parts[b]?.rank ?? 0) - (this.parts[a]?.rank ?? 0));
    let room = typeof constraint.maxWidth === 'number' ? constraint.maxWidth : Number.MAX_SAFE_INTEGER;
    let width = 0;
    let height = 0;
    for (const index of byRank) {
      const gap = width > 0 ? PART_GAP : 0;
      const free = width > 0 && room - gap < PART_MIN_WIDTH ? 0 : Math.max(0, room - gap);
      const size = children[index].measure({ minWidth: 0, maxWidth: free, minHeight: 0, maxHeight: constraint.maxHeight });
      if (size.width <= 0) continue;
      width += size.width + gap;
      room -= size.width + gap;
      height = Math.max(height, size.height);
    }
    return { width, height };
  }

  onPlaceChildren(self: GeometryInfo, children: Array<Layoutable>, _constraint: ConstraintSizeOptions): void {
    let x = 0;
    for (const child of children) {
      child.layout({ x, y: (self.height - child.measureResult.height) / 2 });
      if (child.measureResult.width > 0) x += child.measureResult.width + PART_GAP;
    }
  }

  build() {
    ForEach(this.parts, (part: LinePart) => {
      Text(part.text)
        .fontSize(this.textSize)
        .fontWeight(part.weight)
        .fontColor(part.color)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }, (part: LinePart): string => `${part.rank}:${part.text}:${part.color}:${part.weight}:${this.textSize}`);
  }
}

/**
 * A model on one line: `source · upstream` muted before its name, and an agent before them. In a
 * narrow space the source is cut first, then the upstream, and the name last.
 */
@Component
export struct ModelNameLine {
  @Prop words: ModelWords;
  @Prop agentName: string = '';
  @Prop textSize: number = 14;
  @Prop nameWeight: FontWeight = FontWeight.Normal;
  @Prop nameColor: string = '';
  @Prop originColor: string = '';
  /** A dot before the name too, where its color does not set it apart. */
  @Prop dotted: boolean = false;

  private lineParts(): LinePart[] {
    const origin = [this.words.source, this.words.upstream].filter((text: string): boolean => text.length > 0);
    const parts: LinePart[] = [];
    if (this.agentName.length > 0) {
      parts.push({
        text: this.words.name.length > 0 ? `${this.agentName} ·` : this.agentName,
        color: this.nameColor,
        weight: this.nameWeight,
        rank: 2,
      });
    }
    origin.forEach((text: string, index: number): void => {
      const last = index === origin.length - 1;
      parts.push({
        text: !last || this.dotted ? `${text} ·` : text,
        color: this.originColor,
        weight: FontWeight.Normal,
        rank: last && this.words.upstream.length > 0 ? 1 : 0,
      });
    });
    if (this.words.name.length > 0) {
      parts.push({ text: this.words.name, color: this.nameColor, weight: this.nameWeight, rank: 3 });
    }
    return parts;
  }

  build() {
    Row() {
      RankedLine({ parts: this.lineParts(), textSize: this.textSize });
    }
    .accessibilityGroup(true)
    .accessibilityText([this.agentName, modelLine(this.words)]
      .filter((part: string): boolean => part.length > 0).join(' · '));
  }
}

/** A project's folder in the system's two blues, with a white git-branch mark for repos. */
@Component
export struct ProjectFolderMark {
  @Prop markSize: number = 15;
  @Prop repo: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // The folder's tab in the deeper blue, its body in the lighter one.
      Column()
        .width(this.markSize * 0.42)
        .height(this.markSize * 0.24)
        .borderRadius({ topLeft: this.markSize * 0.1, topRight: this.markSize * 0.1 })
        .backgroundColor('#1A8CF0')
        .alignSelf(ItemAlign.Start)
        .offset({ x: -this.markSize * 0.2, y: 0 });
      Column()
        .width(this.markSize)
        .height(this.markSize * 0.72)
        .borderRadius(this.markSize * 0.16)
        .backgroundColor('#45B6FF')
        .offset({ y: this.markSize * 0.2 });
      if (this.repo) {
        KettuIcon({ icon: 'branch', iconSize: this.markSize * 0.5, tint: '#FFFFFF' })
          .offset({ y: this.markSize * 0.14 });
      }
    }
    .width(this.markSize)
    .height(this.markSize)
    .clip(true);
  }
}

/** The folder icon's outline drawn dashed, for No project in the project menu. */
@Component
export struct DashedFolder {
  @Prop markSize: number = 18;
  @Prop tint: string = '#636363';
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private ready: boolean = false;

  private draw(): void {
    if (!this.ready) return;
    const ctx = this.ctx;
    const sizePx = this.getUIContext().vp2px(this.markSize);
    ctx.resetTransform();
    ctx.clearRect(0, 0, sizePx, sizePx);
    const scale = sizePx / 24;
    ctx.scale(scale, scale);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.setLineDash([2.2, 2.2]);
    ctx.strokeStyle = this.tint;
    ctx.lineWidth = 1.15;
    ctx.stroke(new Path2D(
      'M8 7H16.75C18.8567 7 19.91 7 20.6667 7.50559C20.9943 7.72447 21.2755 8.00572 21.4944 8.33329C22 9.08996 22 10.1433 22 12.25C22 15.7612 22 17.5167 21.1573 18.7779C20.7926 19.3238 20.3238 19.7926 19.7779 20.1573C18.5167 21 16.7612 21 13.25 21H12C7.28595 21 4.92893 21 3.46447 19.5355C2 18.0711 2 15.714 2 11V7.94427C2 6.1278 2 5.21956 2.38032 4.53806C2.65142 4.05227 3.05227 3.65142 3.53806 3.38032C4.21956 3 5.1278 3 6.94427 3C8.10802 3 8.6899 3 9.19926 3.19101C10.3622 3.62712 10.8418 4.68358 11.3666 5.73313L12 7'));
  }

  build() {
    Canvas(this.ctx)
      .width(this.markSize)
      .height(this.markSize)
      .onReady(() => {
        this.ready = true;
        this.draw();
      });
  }
}

/** An agent's mark with a green dot while its computer is online. */
@Component
export struct OnlineMark {
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop markSize: number = 16;
  @Prop online: boolean = true;
  @Prop isDark: boolean = false;
  @Prop cardColor: string = '#FFFFFF';

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.Center }) {
        if (agentMarkMedia(this.agentId, this.isDark) !== null) {
          Image(agentMarkMedia(this.agentId, this.isDark) as Resource)
            .width(this.markSize)
            .height(this.markSize)
            .objectFit(ImageFit.Contain);
        } else {
          Text((this.agentName.length > 0 ? this.agentName : this.agentId).substring(0, 1).toUpperCase())
            .fontSize(this.markSize * 0.52)
            .fontWeight(FontWeight.Medium)
            .fontColor('#5C5C5C');
        }
      }
      .width(this.markSize)
      .height(this.markSize);
      if (this.online) {
        Circle()
          .width(this.markSize / 3)
          .height(this.markSize / 3)
          .fill('#2FB26A')
          .stroke(this.cardColor)
          .strokeWidth(1.5)
          .offset({ x: 2, y: 2 });
      }
    }
    .width(this.markSize)
    .height(this.markSize);
  }
}

/** An item of the tray's row: an icon and a name, with a chevron when it opens a menu. */
@Component
export struct TrayItem {
  @Prop title: string = '';
  @Prop icon: string = '';
  @Prop iconSize: number = 13;
  @Prop picks: boolean = false;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  @Prop enabledState: boolean = true;
  onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      if (this.icon.length > 0) {
        KettuIcon({ icon: this.icon, iconSize: this.iconSize, tint: this.palette.ink3 });
      }
      Row({ space: 3 }) {
        Text(this.title)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.picks) {
          KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.faint });
        }
      }
    }
    .opacity(this.enabledState ? 1 : 0.45)
    .onClick(() => {
      if (this.enabledState) this.onTap();
    });
  }
}

/** The hairline between two groups of a menu card, edge to edge. */
@Component
export struct MenuRule {
  @Prop palette: ThemePalette;
  @Prop horizontal: number = 12;

  build() {
    Row()
      .width('100%')
      .height(0.5)
      .backgroundColor(this.palette.line)
      .margin({ left: this.horizontal, right: this.horizontal, top: 6, bottom: 6 });
  }
}

/**
 * The kit's segmented control (`.seg`): a gray track with the chosen segment lifted on it,
 * small as the model menu's effort dial.
 */
@Component
export struct KettuSegmented {
  @Prop options: string[] = [];
  @Prop names: string[] = [];
  @Prop selection: string = '';
  @Prop palette: ThemePalette;
  @Prop dimmed: boolean = false;
  onPick: (value: string) => void = () => {};

  build() {
    Row() {
      ForEach(this.options, (value: string, index: number) => {
        Row() {
          Text(index < this.names.length ? this.names[index] : value)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.selection === value ? this.palette.ink : this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .layoutWeight(1)
        .height(28)
        .justifyContent(FlexAlign.Center)
        .borderRadius(9)
        .padding({ left: 4, right: 4 })
        .backgroundColor(this.selection === value ? this.palette.raised : Color.Transparent)
        .shadow(this.selection === value ? { radius: 1, color: '#19000000', offsetY: 1 } : { radius: 0 })
        .onClick(() => {
          if (!this.dimmed) this.onPick(value);
        });
      }, (value: string): string => value);
    }
    .width('100%')
    .padding(2)
    .borderRadius(11)
    .backgroundColor(this.palette.subtle)
    .opacity(this.dimmed ? 0.45 : 1);
  }
}
