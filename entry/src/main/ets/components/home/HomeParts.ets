// The small parts Home's rows are made of: the one mark at a row's end, a Bot's face and the
// agent's mark.

import type { BotView, HomeRowEnd } from '@kettu/kit';
import { HomeSize, TypeSize } from '../../theme/Metrics';
import { pullRequestColor, withAlpha } from '../../theme/PullColors';
import { agentMarkMedia } from '../AgentMark';
import { BotAvatarView } from '../BotAvatarView';
import { KettuIcon } from '../KettuIcon';
import { TurnDots } from '../TurnDots';
import type { HomeLook } from './HomeLook';
import { fillIn } from '../../theme/HomeWords';

/** Something waits for the user: an orange dot in a soft ring of itself. */
@Component
export struct WaitDot {
  color: string = '#FA5615';
  dotSize: number = 9;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(this.dotSize * 1.75)
        .height(this.dotSize * 1.75)
        .fill(withAlpha(this.color, 0.2));
      Circle()
        .width(this.dotSize)
        .height(this.dotSize)
        .fill(this.color);
    }
    .width(HomeSize.endMark)
    .height(HomeSize.endMark);
  }
}

@Component
export struct HomeRowEndView {
  end: HomeRowEnd = { kind: 'none' };
  /** The time as it is said now. */
  text: string = '';
  live: boolean = true;
  look: HomeLook | undefined = undefined;

  private l(): HomeLook {
    return this.look!;
  }

  @Builder
  private Unread() {
    Row() {
      Circle().width(8).height(8).fill(this.l().palette.control);
    }
    .width(HomeSize.endMark)
    .justifyContent(FlexAlign.Center)
    .accessibilityText(this.l().words.unread);
  }

  @Builder
  private Words(text: string, color: string, weight: FontWeight) {
    Text(text)
      .fontSize(this.l().font(TypeSize.detail))
      .fontWeight(weight)
      .fontColor(color)
      .fontFeature('"tnum" on')
      .maxLines(1);
  }

  build() {
    Row({ space: 6 }) {
      if (this.end.kind === 'waits') {
        WaitDot({ color: this.l().palette.attDot })
          .accessibilityText(this.l().words.needsYou);
      } else if (this.end.kind === 'runs') {
        if (this.end.step !== undefined) {
          this.Words(this.end.step, this.l().palette.ink3, FontWeight.Normal);
        }
        Row() {
          TurnDots({
            color: this.live ? this.l().palette.attDot : this.l().palette.faint,
            dotGridSize: 14,
            reduceMotion: this.l().reduceMotion || !this.live,
          });
        }
        .width(HomeSize.endMark)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(this.l().words.running);
      } else if (this.end.kind === 'failed' || this.end.kind === 'limit') {
        this.Words(this.end.kind === 'limit' ? this.l().words.limit : this.l().words.failed,
          this.l().palette.danger, FontWeight.Medium);
      } else if (this.end.kind === 'unread') {
        this.Unread();
      } else if (this.end.kind === 'time') {
        this.Words(this.text, this.l().palette.ink3, FontWeight.Normal);
      } else if (this.end.kind === 'pull') {
        Row({ space: 3 }) {
          KettuIcon({
            icon: 'pr', iconSize: 15, tint: pullRequestColor(this.end.pullState, this.l().isDark),
          });
          this.Words(`${this.end.pullNumber}`, pullRequestColor(this.end.pullState, this.l().isDark),
            FontWeight.Normal);
        }
        .accessibilityText(fillIn(this.l().words.pullRequest, `${this.end.pullNumber}`));
        if (this.end.unread === true) {
          this.Unread();
        }
      }
    }
    .flexShrink(0);
  }
}

@Component
export struct AgentGlyph {
  agentId: string = '';
  glyphSize: number = 17;
  look: HomeLook | undefined = undefined;

  build() {
    if (agentMarkMedia(this.agentId, this.look!.isDark) !== null) {
      Image(agentMarkMedia(this.agentId, this.look!.isDark) as Resource)
        .width(this.glyphSize)
        .height(this.glyphSize)
        .objectFit(ImageFit.Contain)
        .draggable(false);
    } else {
      KettuIcon({ icon: 'bot', iconSize: this.glyphSize, tint: this.look!.palette.ink3 });
    }
  }
}

/** A Bot's avatar where a session's agent has its mark, or the Bot symbol while it is not known. */
@Component
export struct BotWorkMark {
  bot: BotView | undefined = undefined;
  image: string = '';
  markSize: number = 20;
  look: HomeLook | undefined = undefined;

  build() {
    if (this.bot !== undefined) {
      BotAvatarView({
        avatar: this.bot.avatar,
        avatarSize: this.markSize,
        fallbackName: this.bot.name,
        ground: this.look!.palette.app,
        customImageUrl: this.image,
        palette: this.look!.palette,
        isDark: this.look!.isDark,
        quiet: true,
        reduceMotion: true,
      });
    } else {
      KettuIcon({ icon: 'bot', iconSize: this.markSize * 0.85, tint: this.look!.palette.ink3 });
    }
  }
}
