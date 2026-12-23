// What every request is answered with, wherever it shows. Green lets it happen and red stops it,
// always in the same two places; how dangerous it is shows on the card and never changes what a
// button's color means.

import { LengthMetrics } from '@kit.ArkUI';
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
        .wordBreak(WordBreak.BREAK_ALL)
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

/** One answer of a request. `main` lets it happen, `decline` stops it, the others are wider ones. */
export interface AnswerSpec {
  id: string;
  title: string;
  icon: string;
  role: 'main' | 'decline' | 'more' | 'extra';
  /** Neither lets it happen nor stops it, such as putting something off. */
  neutral?: boolean;
  /** Lets something destructive happen: green without its fill. */
  outlined?: boolean;
}

const ANSWER_GAP: number = 10;

/**
 * A request's answers as every place shows them: the one that stops it on the left, the one that
 * lets it happen on the right, and the wider ones as lines under them.
 */
@Component
export struct RequestAnswers {
  @Prop answers: AnswerSpec[] = [];
  /** Says why nothing wider is offered. */
  @Prop askedEveryTime: boolean = false;
  @Prop available: boolean = true;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textSizeIndex: number = 2;
  @State private room: number = 0;
  onAnswer: (id: string) => void = () => {};

  private capsules(): AnswerSpec[] {
    return this.answers.filter((a: AnswerSpec): boolean => a.role === 'decline')
      .concat(this.answers.filter((a: AnswerSpec): boolean => a.role === 'main'));
  }

  private wider(): AnswerSpec[] {
    return this.answers.filter((a: AnswerSpec): boolean => a.role === 'more' || a.role === 'extra');
  }

  private tone(answer: AnswerSpec): AnswerTone {
    if (answer.neutral === true) return 'plain';
    return answer.role === 'decline' ? 'deny' : 'allow';
  }

  /** Side by side while the words fit, one under the other where they would not. */
  private stacked(): boolean {
    const list = this.capsules();
    if (this.room <= 0 || list.length < 2) return false;
    const measure = this.getUIContext().getMeasureUtils();
    let needed = ANSWER_GAP * (list.length - 1);
    for (let i = 0; i < list.length; i++) {
      const words = measure.measureText({
        textContent: list[i].title, fontSize: scaledFont(TypeSize.title, this.textSizeIndex), fontWeight: 600,
      });
      needed += this.getUIContext().px2vp(words) + 24 + (list[i].icon.length > 0 ? 24 : 0);
    }
    return needed > this.room;
  }

  build() {
    Column({ space: 2 }) {
      Flex({
        direction: this.stacked() ? FlexDirection.Column : FlexDirection.Row,
        space: { main: LengthMetrics.vp(this.stacked() ? 8 : ANSWER_GAP) },
      }) {
        ForEach(this.capsules(), (answer: AnswerSpec) => {
          Column() {
            AnswerCapsule({
              title: answer.title,
              icon: answer.icon,
              tone: this.tone(answer),
              outlined: answer.outlined === true,
              available: this.available,
              palette: this.palette,
              isDark: this.isDark,
              textSizeIndex: this.textSizeIndex,
              onAnswer: (): void => this.onAnswer(answer.id),
            });
          }
          .flexGrow(1)
          .flexBasis(this.stacked() ? 'auto' : 0);
        }, (answer: AnswerSpec): string => `${answer.id}|${answer.title}|${answer.outlined === true}`);
      }
      .width('100%');
      ForEach(this.wider(), (answer: AnswerSpec) => {
        AnswerLine({
          title: answer.title,
          icon: answer.icon,
          available: this.available,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          onAnswer: (): void => this.onAnswer(answer.id),
        });
      }, (answer: AnswerSpec): string => `${answer.id}|${answer.title}`);
      if (this.askedEveryTime && this.wider().length === 0) {
        Text(this.lang === 'zh-CN' ? '每次都会询问，不能设为始终允许。' : 'Asked every time. It can’t be always allowed.')
          .fontSize(scaledFont(TypeSize.detail, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .textAlign(TextAlign.Center)
          .width('100%')
          .constraintSize({ minHeight: 44 });
      }
    }
    .width('100%')
    .onAreaChange((_old: Area, next: Area): void => {
      if (typeof next.width === 'number') this.room = next.width;
    });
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
    if (this.risk === 'destructive') return this.lang === 'zh-CN' ? '破坏性' : 'Destructive';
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
