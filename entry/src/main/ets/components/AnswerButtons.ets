// What every request is answered with, wherever it shows. Green lets it happen and red stops it,
// always in the same two places; how dangerous it is shows on the card and never changes what a
// button's color means.

import { answerColors } from '../theme/AnswerColors';
import { Motion, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

export type AnswerTone = 'allow' | 'deny' | 'blue' | 'plain';

/** A capsule that answers: Deny, Allow once, or a choice that is neither. */
@Component
export struct AnswerCapsule {
  @Prop title: string = '';
  @Prop icon: string = '';
  @Prop tone: AnswerTone = 'plain';
  /** Allowing something destructive: the green stays, its fill goes. */
  @Prop outlined: boolean = false;
  @Prop available: boolean = true;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop textSizeIndex: number = 2;
  @State private pressed: boolean = false;
  onAnswer: () => void = () => {};

  private ink(): string {
    switch (this.tone) {
      case 'allow': return answerColors(this.isDark).allowInk;
      case 'deny': return answerColors(this.isDark).denyInk;
      case 'blue': return this.palette.primaryInk;
      default: return this.palette.ink;
    }
  }

  private fill(): ResourceColor {
    if (this.outlined) return Color.Transparent;
    switch (this.tone) {
      case 'allow': return answerColors(this.isDark).allowFill;
      case 'deny': return answerColors(this.isDark).denyFill;
      case 'blue': return this.palette.primaryBg;
      default: return this.palette.selected;
    }
  }

  build() {
    Row({ space: 7 }) {
      if (this.icon.length > 0) {
        KettuIcon({ icon: this.icon, iconSize: 17, tint: this.ink() });
      }
      Text(this.title)
        .fontSize(scaledFont(TypeSize.title, this.textSizeIndex))
        .minFontSize(scaledFont(TypeSize.title, this.textSizeIndex) * 0.78)
        .maxFontSize(scaledFont(TypeSize.title, this.textSizeIndex))
        .fontWeight(600)
        .fontColor(this.ink())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);
    }
    .width('100%')
    .constraintSize({ minHeight: 50 })
    .padding({ left: 12, right: 12 })
    .justifyContent(FlexAlign.Center)
    .borderRadius(25)
    .backgroundColor(this.fill())
    .border(this.outlined ? { width: 1.2, color: answerColors(this.isDark).allowEdge } : { width: 0 })
    .opacity(this.pressed ? 0.6 : this.available ? 1 : 0.45)
    .animation({ duration: Motion.press, curve: Curve.EaseOut })
    .enabled(this.available)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) this.pressed = true;
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.pressed = false;
    })
    .onClick((): void => this.onAnswer());
  }
}

/** A quiet line under the answers: what else can be answered, named exactly. */
@Component
export struct AnswerLine {
  @Prop title: string = '';
  @Prop icon: string = 'check-double';
  @Prop available: boolean = true;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  onAnswer: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      if (this.icon.length > 0) {
        KettuIcon({ icon: this.icon, iconSize: 15, tint: this.palette.ink3 });
      }
      Text(this.title)
        .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
        .fontColor(this.palette.ink2)
        .textAlign(TextAlign.Center)
        .flexShrink(1);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ top: 6, bottom: 6 })
    .justifyContent(FlexAlign.Center)
    .opacity(this.available ? 1 : 0.45)
    .enabled(this.available)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick((): void => this.onAnswer());
  }
}

export type AskRisk = 'safe' | 'risky' | 'destructive';

/** Nothing said when it is safe, a small amber tag when it is risky, red when it destroys. */
@Component
export struct RiskTag {
  @Prop risk: AskRisk = 'safe';
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textSizeIndex: number = 2;

  private words(): string {
    if (this.risk === 'destructive') return this.lang === 'zh-CN' ? '会造成破坏' : 'Destructive';
    return this.lang === 'zh-CN' ? '有风险' : 'Risky';
  }

  build() {
    if (this.risk !== 'safe') {
      Text(this.words())
        .fontSize(scaledFont(TypeSize.small, this.textSizeIndex))
        .fontWeight(600)
        .fontColor(this.risk === 'destructive' ? answerColors(this.isDark).denyInk : answerColors(this.isDark).riskInk)
        .maxLines(1)
        .constraintSize({ minHeight: 21 })
        .padding({ left: 8, right: 8 })
        .borderRadius(11)
        .backgroundColor(this.risk === 'destructive'
          ? answerColors(this.isDark).destroyTag : answerColors(this.isDark).riskFill);
    }
  }
}
