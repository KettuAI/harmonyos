// Shared building blocks for the native Marketplace UI, 1:1 with iOS MarketParts.swift & MarketListing.swift.

import type { PluginTag } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { MarketTile, MarketTileArtSpec } from './MarketBrands';
import { AgentBubble } from './AgentMark';

@Component
export struct MarketKindTag {
  @Prop label: string = '';
  @Prop icon: string = '';
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;

  build() {
    Row({ space: 3 }) {
      if (this.icon.length > 0) {
        KettuIcon({ icon: this.icon, iconSize: 11, tint: this.palette.ink3 });
      }
      Text(this.label)
        .fontSize(scaledFont(11, this.textStep))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3)
        .maxLines(1);
    }
    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
    .borderRadius(6)
    .backgroundColor(this.palette.subtle)
    .border({ width: 0.5, color: this.palette.lineSubtle });
  }
}

@Component
export struct MarketDoneBadge {
  @Prop palette: ThemePalette;
  @Prop label: string = 'Installed';

  build() {
    Stack({ alignContent: Alignment.Center }) {
      KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.success });
    }
    .width(30)
    .height(30)
    .borderRadius(9)
    .backgroundColor(this.palette.successTint)
    .border({ width: 0.5, color: this.palette.successEdge })
    .accessibilityText(this.label);
  }
}

@Component
export struct MarketActionButton {
  @Prop label: string = '';
  @Prop busy: boolean = false;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop textStep: number = 2;
  onTap: () => void = () => {};

  build() {
    if (this.busy) {
      Stack({ alignContent: Alignment.Center }) {
        LoadingProgress().width(18).height(18).color(this.palette.ink3);
      }
      .width(30)
      .height(30);
    } else {
      Text(this.label)
        .fontSize(scaledFont(13.5, this.textStep))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .padding({ left: 12, right: 12 })
        .height(30)
        .textAlign(TextAlign.Center)
        .borderRadius(9)
        .backgroundColor(this.isDark ? '#2A2A2E' : '#FFFFFF')
        .border({ width: 0.5, color: this.palette.lineStrong })
        .onClick((): void => {
          this.onTap();
        });
    }
  }
}

@Component
export struct MarketSectionHeader {
  @Prop title: string = '';
  @Prop countText: string = '';
  @Prop trailingText: string = '';
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;
  onTrailing: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      Text(this.title)
        .fontSize(scaledFont(13.5, this.textStep))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3)
        .maxLines(1);
      if (this.countText.length > 0) {
        Text(this.countText)
          .fontSize(scaledFont(13, this.textStep))
          .fontColor(this.palette.faint)
          .maxLines(1);
      }
      Blank().layoutWeight(1);
      if (this.trailingText.length > 0) {
        Text(this.trailingText)
          .fontSize(scaledFont(13, this.textStep))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .onClick((): void => {
            this.onTrailing();
          });
      }
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 8 });
  }
}

@Component
export struct MarketFoldRow {
  @Prop tiles: MarketTileArtSpec[] = [];
  @Prop label: string = '';
  @Prop busy: boolean = false;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop textStep: number = 2;
  onTap: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      if (this.tiles.length > 0) {
        Row({ space: 3 }) {
          ForEach(this.tiles.slice(0, 3), (art: MarketTileArtSpec, index: number) => {
            MarketTile({ art, tileSize: 'tiny', palette: this.palette, isDark: this.isDark });
          }, (_art: MarketTileArtSpec, index: number): string => `fold-${index}`);
        }
      }
      Text(this.label)
        .fontSize(scaledFont(14.5, this.textStep))
        .fontColor(this.palette.ink2)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.busy) {
        LoadingProgress().width(16).height(16).color(this.palette.ink3);
      } else {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 46 })
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .onClick((): void => {
      if (!this.busy) this.onTap();
    });
  }
}

@Component
export struct MarketCheckbox {
  @Prop checked: boolean = false;
  @Prop palette: ThemePalette;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.checked) {
        KettuIcon({ icon: 'check', iconSize: 13, tint: '#FFFFFF' });
      }
    }
    .width(20)
    .height(20)
    .borderRadius(6)
    .backgroundColor(this.checked ? this.palette.control : Color.Transparent)
    .border({ width: this.checked ? 0 : 1.5, color: this.palette.lineStrong });
  }
}

@Component
export struct MarketPluginTagsRow {
  @Prop tags: PluginTag[] = [];
  @Prop isZh: boolean = false;
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;

  private tagIcon(kind: string): string {
    if (kind === 'skill') return 'sparkles';
    if (kind === 'server') return 'mcp';
    if (kind === 'command') return 'slash';
    if (kind === 'role') return 'user';
    if (kind === 'workflow') return 'flowchart';
    if (kind === 'theme') return 'paint';
    if (kind === 'template') return 'layers';
    return 'code';
  }

  private tagLabel(tag: PluginTag): string {
    if (tag.kind === 'script') return this.isZh ? '脚本' : 'Script';
    if (tag.kind === 'server' && tag.name !== undefined && tag.name.length > 0) return tag.name;
    if (this.isZh) {
      if (tag.kind === 'skill') return `${tag.count} 个 Skill`;
      if (tag.kind === 'server') return `${tag.count} 个 MCP`;
      if (tag.kind === 'command') return `${tag.count} 个命令`;
      if (tag.kind === 'role') return `${tag.count} 个角色`;
      if (tag.kind === 'workflow') return `${tag.count} 个工作流`;
      if (tag.kind === 'theme') return `${tag.count} 个主题`;
      return `${tag.count} 个模板`;
    }
    const plural = (word: string): string => tag.count === 1 ? `1 ${word}` : `${tag.count} ${word}s`;
    if (tag.kind === 'skill') return plural('Skill');
    if (tag.kind === 'server') return plural('MCP server');
    if (tag.kind === 'command') return plural('command');
    if (tag.kind === 'role') return plural('role');
    if (tag.kind === 'workflow') return plural('Workflow');
    if (tag.kind === 'theme') return plural('theme');
    return plural('template');
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.tags, (tag: PluginTag) => {
        Row({ space: 3 }) {
          KettuIcon({
            icon: this.tagIcon(tag.kind),
            iconSize: 11,
            tint: tag.kind === 'script' ? this.palette.warning : this.palette.ink2,
          });
          Text(this.tagLabel(tag))
            .fontSize(scaledFont(11, this.textStep))
            .fontColor(tag.kind === 'script' ? this.palette.warning : this.palette.ink2)
            .maxLines(1);
        }
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .borderRadius(6)
        .backgroundColor(tag.kind === 'script' ? this.palette.warningTint : this.palette.subtle)
        .margin({ right: 5, top: 4 });
      }, (tag: PluginTag): string => `${tag.kind}:${tag.count}:${tag.name ?? ''}`);
    }
    .width('100%');
  }
}

@Component
export struct MarketBannerCard {
  @Prop tone: 'warn' | 'bad' | 'neutral' = 'neutral';
  @Prop icon: string = 'info';
  @Prop message: string = '';
  @Prop actionLabel: string = '';
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;
  onAction: () => void = () => {};

  private bg(): string {
    if (this.tone === 'bad') return this.palette.dangerTint;
    if (this.tone === 'warn') return this.palette.warningTint;
    return this.palette.card;
  }

  private borderCol(): string {
    if (this.tone === 'bad') return this.palette.dangerBorder;
    if (this.tone === 'warn') return this.palette.line;
    return this.palette.line;
  }

  private iconTint(): string {
    if (this.tone === 'bad') return this.palette.dangerStrong;
    if (this.tone === 'warn') return this.palette.warning;
    return this.palette.ink2;
  }

  build() {
    Row({ space: 10 }) {
      KettuIcon({ icon: this.icon, iconSize: 17, tint: this.iconTint() });
      Column({ space: 8 }) {
        Text(this.message)
          .fontSize(scaledFont(13.5, this.textStep))
          .lineHeight(scaledFont(19, this.textStep))
          .fontColor(this.palette.ink);
        if (this.actionLabel.length > 0) {
          Text(this.actionLabel)
            .fontSize(scaledFont(13, this.textStep))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(8)
            .backgroundColor(this.palette.subtle)
            .border({ width: 0.5, color: this.palette.lineStrong })
            .onClick((): void => {
              this.onAction();
            });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(14)
    .borderRadius(15)
    .backgroundColor(this.bg())
    .border({ width: 0.5, color: this.borderCol() });
  }
}

@Component
export struct MarketToastPill {
  @Prop text: string = '';
  @Prop ok: boolean = true;
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;
  onDismiss: () => void = () => {};

  build() {
    Row({ space: 8 }) {
      KettuIcon({
        icon: this.ok ? 'check-circle' : 'alert',
        iconSize: 17,
        tint: this.ok ? this.palette.online : this.palette.limitBad,
      });
      Text(this.text)
        .fontSize(scaledFont(13.5, this.textStep))
        .fontColor(this.palette.toastInk)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
    }
    .constraintSize({ maxWidth: '90%' })
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(22)
    .backgroundColor(this.palette.toast)
    .shadow({ radius: 14, color: '#30000000', offsetY: 4 })
    .onClick((): void => {
      this.onDismiss();
    });
  }
}

@Component
export struct MarketAgentRow {
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop note: string = '';
  @Prop checked: boolean = false;
  @Prop enabledRow: boolean = true;
  @Prop useSwitch: boolean = false;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop textStep: number = 2;
  onToggle: (next: boolean) => void = () => {};

  build() {
    Row({ space: 12 }) {
      AgentBubble({
        agentId: this.agentId,
        agentName: this.agentName,
        isDark: this.isDark,
        ink: this.palette.ink,
        bubbleColor: this.palette.subtle,
        bubbleSize: 32,
      });
      Column({ space: 2 }) {
        Text(this.agentName)
          .fontSize(scaledFont(15.5, this.textStep))
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.note.length > 0) {
          Text(this.note)
            .fontSize(scaledFont(12.5, this.textStep))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      if (this.useSwitch) {
        if (this.enabledRow) {
          Toggle({ type: ToggleType.Switch, isOn: this.checked })
            .selectedColor(this.palette.switchOn)
            .onChange((isOn: boolean): void => {
              this.onToggle(isOn);
            });
        } else {
          Text(this.note)
            .fontSize(scaledFont(12.5, this.textStep))
            .fontColor(this.palette.ink3);
        }
      } else {
        MarketCheckbox({ checked: this.checked && this.enabledRow, palette: this.palette });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 54 })
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .opacity(this.enabledRow ? 1 : 0.48)
    .onClick((): void => {
      if (!this.useSwitch && this.enabledRow) {
        this.onToggle(!this.checked);
      }
    });
  }
}
