// Which waiting item the Overview detail page shows, and whether an answer given on the page may
// still be sent. The page draws `view` and nothing else, so the position, the text and the buttons
// always come from the same item.

import type { OverviewReviewFilter } from './AgentInboxModels';

/** What the page draws at one moment. */
export interface ReviewView<T> {
  /** The item shown; none when nothing waits, or when the one shown waits no longer. */
  item?: T;
  /** Its place in the queue from 0, or -1 without an item. */
  index: number;
  count: number;
  /** The item shown before is no longer waiting, and the user has not moved on yet. */
  gone: boolean;
}

export class ReviewDesk<T> {
  view: ReviewView<T> = { index: -1, count: 0, gone: false };
  /** The key of the item to show; empty for the first one. */
  key: string = '';
  private readonly keyOf: (item: T) => string;
  private readonly answerIdOf: (item: T) => string;
  /** The queue when it last held the item shown. */
  private order: string[] = [];
  private lastIndex: number = 0;

  /**
   * `answerIdOf` names what an answer on the item goes to; it differs once the computer asks
   * something else under the same key.
   */
  constructor(keyOf: (item: T) => string, answerIdOf: (item: T) => string) {
    this.keyOf = keyOf;
    this.answerIdOf = answerIdOf;
  }

  /** Shows the item with this key. */
  open(key: string, items: T[]): void {
    this.key = key;
    this.refresh(items);
  }

  /**
   * Takes the queue as it is now. An item that waits no longer is never replaced by another one
   * here: a finger on its way to a button would answer the wrong one. While an answer to it is
   * being sent (`answering`) the item stays, as the list may drop it before the answer is back.
   */
  refresh(items: T[], answering: boolean = false): void {
    let index = -1;
    if (this.key.length === 0) {
      index = items.length > 0 ? 0 : -1;
    } else {
      index = items.findIndex((item: T): boolean => this.keyOf(item) === this.key);
      if (index < 0) {
        // A session's row is split into its requests once they are read.
        index = items.findIndex((item: T): boolean => this.keyOf(item).startsWith(`${this.key}::`));
      }
    }
    if (index >= 0) {
      this.key = this.keyOf(items[index]);
      this.lastIndex = index;
      this.order = items.map((item: T): string => this.keyOf(item));
      this.view = { item: items[index], index, count: items.length, gone: false };
      return;
    }
    const shown = this.view.item;
    if (answering && shown !== undefined && this.keyOf(shown) === this.key) return;
    this.view = { index: -1, count: items.length, gone: this.key.length > 0 };
  }

  /** Moves to the next (1) or the previous (-1) item. */
  step(delta: number, items: T[]): void {
    if (items.length === 0) {
      this.refresh(items);
      return;
    }
    const at = items.findIndex((item: T): boolean => this.keyOf(item) === this.key);
    // Without the item shown, the one that took its place is the next.
    const from = at >= 0 ? at : (delta > 0 ? this.lastIndex - 1 : this.lastIndex);
    const next = (((from + delta) % items.length) + items.length) % items.length;
    this.open(this.keyOf(items[next]), items);
  }

  /**
   * Moves on from an item that was answered or put off, to the one that came after it. When the
   * user went to another item meanwhile, that one stays. False when nothing else waits.
   */
  moveOn(answeredKey: string, items: T[]): boolean {
    if (this.key !== answeredKey) {
      this.refresh(items);
      return true;
    }
    const rest = items.filter((item: T): boolean => this.keyOf(item) !== answeredKey);
    if (rest.length === 0) {
      this.key = '';
      this.refresh(rest);
      return false;
    }
    const at = this.order.indexOf(answeredKey);
    let next = this.keyOf(rest[0]);
    for (let i = 1; at >= 0 && i < this.order.length; i++) {
      const key = this.order[(at + i) % this.order.length];
      if (rest.some((item: T): boolean => this.keyOf(item) === key)) {
        next = key;
        break;
      }
    }
    this.open(next, items);
    return true;
  }

  /**
   * Whether an answer from the buttons of `tapped` may be sent: the page still shows that item,
   * and in `live`, the queue read just now, it still asks the same.
   */
  mayAnswer(tapped: T, live: T[]): boolean {
    const shown = this.view.item;
    if (shown === undefined) return false;
    const key = this.keyOf(tapped);
    const answerId = this.answerIdOf(tapped);
    if (this.keyOf(shown) !== key || this.answerIdOf(shown) !== answerId) return false;
    return live.some((item: T): boolean => this.keyOf(item) === key && this.answerIdOf(item) === answerId);
  }
}

/** The filter bar shows from this many waiting items on. */
export const REVIEW_FILTER_MIN_ITEMS: number = 4;

/**
 * The filter in effect: the one picked, unless its chip is no longer on the page, as the list
 * would stay empty with no way to show the rest.
 */
export function activeReviewFilter(
  picked: OverviewReviewFilter,
  total: number,
  matching: number,
): OverviewReviewFilter {
  return total < REVIEW_FILTER_MIN_ITEMS || matching === 0 ? 'all' : picked;
}
