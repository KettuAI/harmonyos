// The rows and titles of Search. Each row takes plain members and is made again through its key.

import type { HostSummary } from '@kettu/kit';
import { highlightSearch } from '../../state/SearchCatalog';
import type { SearchPart } from '../../state/SearchCatalog';
import { TypeSize } from '../../theme/Metrics';
import type { SearchWords } from '../../theme/SearchWords';
import { BotAvatarView } from '../BotAvatarView';
import { HostIcon } from '../HostIcon';
import { AgentGlyph } from '../home/HomeParts';
import type { HomeLook } from '../home/HomeLook';
import { KettuIcon } from '../KettuIcon';
import { ProjectIconMark } from '../ProjectIconMark';
import type { ProjectIcon } from '@kettu/kit';
import type { Found } from './SearchResults';

/** The time today, "Yesterday", then the day. */
export function clockText(at: number, words: SearchWords, lang: string): string {
  if (at <= 0) return '';
  const date = new Date(at);
  const today = new Date();
  if (date.toDateString() === today.toDateString()) return date.toTimeString().slice(0, 5);
  today.setDate(today.getDate() - 1);
  if (date.toDateString() === today.toDateString()) return words.yesterday;
  return date.toLocaleDateString(lang, { month: 'short', day: 'numeric' });
}

@Component
export struct SearchTitle {
  label: string = '';
  action: string = '';
  look: HomeLook | undefined = undefined;
  first: boolean = false;
  onAction: () => void = () => {};

  build() {
    Row() {
      Text(this.label)
        .fontSize(this.look!.font(13.5))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.look!.palette.ink3)
        .accessibilityLevel('yes')
        .layoutWeight(1);
      if (this.action.length > 0) {
        Row() {
          Text(this.action)
            .fontSize(this.look!.font(13.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.look!.palette.primaryInk);
        }
        .height(44)
        .alignItems(VerticalAlign.Bottom)
        .padding({ left: 16 })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => this.onAction());
      }
    }
    .width('100%')
    .constraintSize({ minHeight: this.first ? 34 : 44 })
    .alignItems(VerticalAlign.Bottom)
    .padding({ left: 20, right: 20, bottom: 6 });
  }
}

/** The text with each word found marked in yellow. */
@Component
struct Marked {
  text: string = '';
  query: string = '';
  textSize: number = 16;
  heavy: boolean = false;
  ink: string = '';
  mark: string = '';
  markInk: string = '';

  build() {
    Text() {
      ForEach(highlightSearch(this.text, this.query), (part: SearchPart) => {
        Span(part.text)
          .fontColor(part.marked ? this.markInk : this.ink)
          .textBackgroundStyle({ color: part.marked ? this.mark : Color.Transparent });
      }, (part: SearchPart, index: number): string => `${index}:${part.marked}:${part.text}`);
    }
    .fontSize(this.textSize)
    .fontWeight(this.heavy ? FontWeight.Medium : FontWeight.Normal)
    .fontColor(this.ink)
    .maxLines(1)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .wordBreak(WordBreak.BREAK_ALL);
  }
}

/** Gray words, then the computer with its system's mark. */
@Component
struct PlaceLine {
  words: string = '';
  host: HostSummary | undefined = undefined;
  look: HomeLook | undefined = undefined;

  build() {
    Row({ space: 10 }) {
      if (this.words.length > 0) {
        Text(this.words)
          .fontSize(this.look!.font(TypeSize.facts))
          .fontColor(this.look!.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .flexShrink(1);
      }
      if (this.host !== undefined) {
        Row({ space: 4 }) {
          HostIcon({ platform: this.host.platform, iconSize: 12, tint: this.look!.palette.ink3 });
          Text(this.host.name)
            .fontSize(this.look!.font(TypeSize.facts))
            .fontColor(this.look!.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .flexShrink(1);
        }
        .flexShrink(1);
      }
    }
    .width('100%');
  }
}

@Component
export struct FoundRow {
  row: Found | undefined = undefined;
  query: string = '';
  look: HomeLook | undefined = undefined;
  words: SearchWords | undefined = undefined;
  image: string = '';
  projectIcon: ProjectIcon | undefined = undefined;
  repo: boolean = false;
  onOpen: () => void = () => {};
  @State private pressed: boolean = false;

  private noteText(): string {
    return this.row!.said.length > 0 ? `“${this.row!.said}”` : this.row!.note;
  }

  @Builder
  private Lead() {
    if (this.row!.bot !== undefined) {
      BotAvatarView({
        avatar: this.row!.bot.avatar,
        avatarSize: 30,
        showStatus: false,
        fallbackName: this.row!.bot.name,
        ground: this.look!.palette.app,
        customImageUrl: this.image,
        palette: this.look!.palette,
        isDark: this.look!.isDark,
        quiet: true,
      });
    } else {
      Row() {
        if (this.row!.kind === 'session') {
          AgentGlyph({ agentId: this.row!.agentId, glyphSize: 17, look: this.look });
        } else if (this.row!.kind === 'project') {
          ProjectIconMark({
            icon: this.projectIcon,
            markSize: 16,
            fallbackKind: 'folder',
            repo: this.repo,
            defaultIconTint: this.look!.palette.ink2,
            palette: this.look!.palette,
          });
        } else {
          KettuIcon({ icon: this.row!.icon, iconSize: 16, tint: this.look!.palette.ink2 });
        }
      }
      .width(30)
      .height(30)
      .justifyContent(FlexAlign.Center)
      .borderRadius(15)
      .backgroundColor(this.look!.palette.card)
      .border({ width: 0.5, color: this.look!.palette.line });
    }
  }

  build() {
    Row({ space: 12 }) {
      this.Lead();
      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Row() {
            Marked({
              text: this.row!.title,
              query: this.query,
              textSize: this.look!.font(TypeSize.row),
              heavy: true,
              ink: this.look!.palette.ink,
              mark: this.look!.palette.searchMark,
              markInk: this.look!.palette.ink,
            });
          }
          .layoutWeight(1);
          if (this.row!.at > 0 || this.row!.when.length > 0) {
            Text(this.row!.when.length > 0 ? this.row!.when : clockText(this.row!.at, this.words!, this.look!.lang))
              .fontSize(this.look!.font(TypeSize.facts))
              .fontColor(this.look!.palette.ink3);
          }
        }
        .width('100%');
        if (this.row!.said.length > 0 || this.row!.markNote) {
          Marked({
            text: this.noteText(),
            query: this.query,
            textSize: this.look!.font(TypeSize.facts),
            ink: this.look!.palette.ink3,
            mark: this.look!.palette.searchMark,
            markInk: this.look!.palette.ink,
          });
        } else if (this.row!.note.length > 0 || this.row!.host !== undefined) {
          PlaceLine({ words: this.row!.note, host: this.row!.host, look: this.look });
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 20, right: 20, top: 9, bottom: 9 })
    .backgroundColor(this.pressed ? this.look!.palette.hover : Color.Transparent)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) this.pressed = true;
      else if (event.type !== TouchType.Move) this.pressed = false;
    })
    .onClick((): void => this.onOpen());
  }
}
