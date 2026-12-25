// Shared four-level permission picker (Read / Write / Commands / Full access) for Bot screens.
// Keeps one row of four equal buttons whenever every label fits on a single line in the measured
// width; otherwise splits cleanly into two rows of two equal buttons without shrinking, clipping,
// or breaking inside a word.

import { BOT_GRANT_LEVELS } from '@kettu/kit';
import type { BotGrantLevel } from '@kettu/kit';
import { SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { grantLevelShort, grantLevelTitle } from '../theme/BotV2Strings';
import { scaledFont } from '../theme/Typography';

const BUTTON_GAP: number = 6;
const BUTTON_H_PADDING: number = 2;
const MEASURE_SAFETY: number = 1;

@Component
struct BotGrantLevelButton {
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop isFull: boolean = false;
  @Prop dangerFull: boolean = false;
  @Prop radius: number = 9;
  @Prop fontSize: number = 12;
  @Prop vPadding: number = 7;
  @Prop disabled: boolean = false;
  @Prop palette: ThemePalette;
  onTap: () => void = () => {};

  private inkOf(): string {
    if (!this.selected) return this.palette.ink2;
    return this.isFull && this.dangerFull ? this.palette.dangerStrong : this.palette.primaryInk;
  }

  private fillOf(): string {
    if (!this.selected) return this.palette.subtle;
    return this.isFull && this.dangerFull ? this.palette.dangerTint : this.palette.primaryBg;
  }

  build() {
    Text(this.label)
      .width('100%')
      .textAlign(TextAlign.Center)
      .fontSize(this.fontSize)
      .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.inkOf())
      .padding({
        left: BUTTON_H_PADDING,
        right: BUTTON_H_PADDING,
        top: this.vPadding,
        bottom: this.vPadding,
      })
      .backgroundColor(this.fillOf())
      .borderRadius(this.radius)
      .enabled(!this.disabled)
      .onClick((): void => {
        if (!this.disabled) this.onTap();
      });
  }
}

@Component
export struct BotGrantLevelPicker {
  @Prop selected: BotGrantLevel = 'read';
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop dangerFull: boolean = false;
  @Prop radius: number = 9;
  @Prop baseFontSize: number = 12;
  @Prop vPadding: number = 7;
  @Prop useFullTitle: boolean = false;
  @Prop disabled: boolean = false;
  /** Read when measuring so system text-size changes re-evaluate one vs two rows. */
  @StorageProp(SYSTEM_FONT_SCALE_KEY) systemFontScale: number = 1;
  onSelect: (level: BotGrantLevel) => void = () => {};

  @State rowWidth: number = 0;

  private labelOf(level: BotGrantLevel): string {
    return this.useFullTitle ? grantLevelTitle(level, this.lang) : grantLevelShort(level, this.lang);
  }

  private fontSize(): number {
    return scaledFont(this.baseFontSize, this.textSizeIndex);
  }

  /**
   * Decides between one row of four and two rows of two from the actual measured width of the
   * container and the rendered width of all four labels at Medium (selected) weight.
   */
  private fitsOneRow(): boolean {
    if (this.systemFontScale <= 0) return false;
    if (this.rowWidth <= 0) return !this.useFullTitle;
    const count = BOT_GRANT_LEVELS.length;
    const slotWidth = (this.rowWidth - BUTTON_GAP * (count - 1)) / count;
    const textRoom = slotWidth - BUTTON_H_PADDING * 2 - MEASURE_SAFETY;
    if (textRoom <= 0) return false;
    const ui = this.getUIContext();
    const font = this.fontSize();
    for (let i = 0; i < count; i++) {
      const size = ui.getMeasureUtils().measureTextSize({
        textContent: this.labelOf(BOT_GRANT_LEVELS[i]),
        fontSize: font,
        fontWeight: FontWeight.Medium,
        maxLines: 1,
      });
      if (Math.ceil(ui.px2vp(Number(size.width))) > textRoom) {
        return false;
      }
    }
    return true;
  }

  build() {
    Column({ space: BUTTON_GAP }) {
      if (this.fitsOneRow()) {
        Row({ space: BUTTON_GAP }) {
          BotGrantLevelButton({
            label: this.labelOf('read'),
            selected: this.selected === 'read',
            isFull: false,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('read'),
          }).layoutWeight(1);
          BotGrantLevelButton({
            label: this.labelOf('write'),
            selected: this.selected === 'write',
            isFull: false,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('write'),
          }).layoutWeight(1);
          BotGrantLevelButton({
            label: this.labelOf('commands'),
            selected: this.selected === 'commands',
            isFull: false,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('commands'),
          }).layoutWeight(1);
          BotGrantLevelButton({
            label: this.labelOf('full'),
            selected: this.selected === 'full',
            isFull: true,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('full'),
          }).layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      } else {
        Row({ space: BUTTON_GAP }) {
          BotGrantLevelButton({
            label: this.labelOf('read'),
            selected: this.selected === 'read',
            isFull: false,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('read'),
          }).layoutWeight(1);
          BotGrantLevelButton({
            label: this.labelOf('write'),
            selected: this.selected === 'write',
            isFull: false,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('write'),
          }).layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Row({ space: BUTTON_GAP }) {
          BotGrantLevelButton({
            label: this.labelOf('commands'),
            selected: this.selected === 'commands',
            isFull: false,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('commands'),
          }).layoutWeight(1);
          BotGrantLevelButton({
            label: this.labelOf('full'),
            selected: this.selected === 'full',
            isFull: true,
            dangerFull: this.dangerFull,
            radius: this.radius,
            fontSize: this.fontSize(),
            vPadding: this.vPadding,
            disabled: this.disabled,
            palette: this.palette,
            onTap: (): void => this.onSelect('full'),
          }).layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
    }
    .width('100%')
    .enabled(!this.disabled)
    .onSizeChange((_before: SizeOptions, now: SizeOptions): void => {
      const width = Number(now.width);
      if (Number.isFinite(width) && Math.abs(width - this.rowWidth) >= 1) {
        this.rowWidth = width;
      }
    });
  }
}
