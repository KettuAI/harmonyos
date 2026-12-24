// The title of the item on the Overview detail page and in the panel of waiting requests.

import type { DrawnItem } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';

/**
 * Draws the title and tells the page which item it is of. Both come from the values handed to this
 * title: one that ArkUI leaves on the page goes on naming its own item, and no answer goes out.
 */
@Component
export struct ReviewItemTitle {
  @Prop title: string;
  /** What `ReviewDesk.idOf` gives for the item. */
  @Prop @Watch('onItemChanged') itemId: string;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  /** One line, for the head of a panel. */
  @Prop compact: boolean = false;
  @Prop lines: number = 1000;
  drawn: DrawnItem | undefined = undefined;
  private token: number = 0;

  aboutToAppear(): void {
    this.token = this.drawn?.enter(this.itemId) ?? 0;
  }

  aboutToDisappear(): void {
    this.drawn?.leave(this.token);
  }

  onItemChanged(): void {
    this.drawn?.change(this.token, this.itemId);
  }

  build() {
    Text(this.title)
      .fontSize(scaledFont(this.compact ? 15 : 19, this.textSizeIndex))
      .fontWeight(this.compact ? FontWeight.Medium : FontWeight.Bold)
      .fontColor(this.palette.ink)
      .lineHeight(scaledFont(this.compact ? 20 : 25, this.textSizeIndex))
      .maxLines(this.lines)
      .textOverflow({ overflow: TextOverflow.Ellipsis });
  }
}
