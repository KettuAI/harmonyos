// When a request is handled elsewhere, the next one takes its place under the finger. For a short
// moment after that the answer buttons take no taps, so that nobody answers what they never read.
// Moving on by hand, or by answering, never waits.

import type { OpenRequest } from './OpenRequests';

/** How long the answer buttons take no taps after the page moved on by itself. Same on every platform. */
export const ANSWER_PAUSE_MS: number = 600;

/** How long an answer that arrived still explains why its request went away. */
export const OWN_ANSWER_MS: number = 10000;

/** A request as a page shows it. */
export interface AskedRequest {
  /** Differs whenever the buttons answer something else. */
  key: string;
  /** The names an answer to it is sent under; see `answerNameOf`. */
  answers: string[];
  /** The page has moved to it but cannot show yet what it asks. */
  loading?: boolean;
}

/** An entry's id is only known to be unique within its session. */
function entryAnswerName(sessionId: string, entryId: string): string {
  return `${sessionId.substring(sessionId.indexOf('/') + 1)}\n${entryId}`;
}

/** The names under which an answer to `request` may be sent. `sessionId` with or without its computer. */
export function answerNamesOf(sessionId: string, request: OpenRequest): string[] {
  const names: string[] = [entryAnswerName(sessionId, request.entryId)];
  const entry = request.entry;
  const ids: (string | undefined)[] = [
    entry?.permission?.requestId,
    entry?.question?.requestId,
    entry?.botWorkRequest?.permission?.requestId,
    entry?.botDelivery?.requestId,
    entry?.botChannelReply?.replyId,
    request.suggestion?.id,
  ];
  for (const id of ids) {
    if (id !== undefined && id.length > 0) names.push(id);
  }
  return names;
}

export function askedRequestOf(sessionId: string, request: OpenRequest): AskedRequest {
  return { key: `${sessionId}\n${request.id}`, answers: answerNamesOf(sessionId, request) };
}

const ANSWER_METHODS: string[] = [
  'permissions.respond', 'agentInbox.archive', 'agentInbox.later', 'bots.deliveryAction',
  'bots.channelReplyAnswer', 'computer.declineSetup', 'fileAccess.decline', 'fileAccess.dismissFallback',
  'genui.submit', 'genui.dismiss',
];

/** What a call to the computer answers, or an empty string when it answers nothing. */
export function answerNameOf(method: string, params: Record<string, unknown> | null): string {
  if (params === null) return '';
  if (!ANSWER_METHODS.includes(method) && !/\.answer([A-Z]|$)/.test(method)) return '';
  if (typeof params.sessionId === 'string' && typeof params.entryId === 'string') {
    return entryAnswerName(params.sessionId, params.entryId);
  }
  for (const id of [params.requestId, params.replyId, params.id]) {
    if (typeof id === 'string') return id;
  }
  return '';
}

/** The answers given on this phone: they tell a request answered here from one handled elsewhere. */
export class OwnAnswers {
  /** When each one arrived; 0 while it is on its way. */
  private readonly arrived: Map<string, number> = new Map();

  sending(name: string): void {
    if (name.length === 0) return;
    const now = Date.now();
    this.arrived.forEach((at: number, key: string): void => {
      if (at > 0 && now - at > OWN_ANSWER_MS) this.arrived.delete(key);
    });
    this.arrived.set(name, 0);
  }

  sent(name: string): void {
    if (this.arrived.has(name)) this.arrived.set(name, Date.now());
  }

  /** It did not count, so whatever takes the request away now is not this phone. */
  failed(name: string): void {
    this.arrived.delete(name);
  }

  has(names: string[]): boolean {
    return names.some((name: string): boolean => {
      const at = this.arrived.get(name);
      return at !== undefined && (at === 0 || Date.now() - at <= OWN_ANSWER_MS);
    });
  }
}

/** The pause of one place that shows requests. */
export class AnswerPause {
  /** Taps on the answer buttons are dropped now. */
  waits: boolean = false;
  private readonly own: OwnAnswers;
  private readonly changed: (waits: boolean) => void;
  private shown: AskedRequest | undefined = undefined;
  private cards: AskedRequest[] = [];
  /** The page moved on by itself, to a request it could not show yet. */
  private moved: boolean = false;
  private timer: ReturnType<typeof setTimeout> | undefined = undefined;

  constructor(own: OwnAnswers, changed: (waits: boolean) => void) {
    this.own = own;
    this.changed = changed;
  }

  /** The user moved on by hand, or opened something else: what is shown next is what they asked for. */
  choose(): void {
    this.shown = undefined;
    this.cards = [];
    this.moved = false;
    this.end();
  }

  /** For a page with one request at a time: the one it shows now, or none. */
  show(next: AskedRequest | undefined): void {
    const before = this.shown;
    this.shown = next;
    if (next === undefined) {
      this.moved = false;
      return;
    }
    if (before !== undefined && before.key !== next.key && before.loading !== true && !this.own.has(before.answers)) {
      this.moved = true;
    }
    if (this.moved && next.loading !== true) {
      this.moved = false;
      this.start();
    }
  }

  /** For a list: its waiting cards from top to bottom. One that folds moves the others. */
  showCards(next: AskedRequest[]): void {
    const before = this.cards;
    this.cards = next;
    if (next.length === 0) return;
    const folded = before.some((card: AskedRequest): boolean =>
      !next.some((it: AskedRequest): boolean => it.key === card.key) && !this.own.has(card.answers));
    if (folded) this.start();
  }

  /** Once the page is gone. */
  dispose(): void {
    clearTimeout(this.timer);
    this.timer = undefined;
  }

  private start(): void {
    clearTimeout(this.timer);
    this.timer = setTimeout((): void => this.end(), ANSWER_PAUSE_MS);
    if (this.waits) return;
    this.waits = true;
    this.changed(true);
  }

  private end(): void {
    this.dispose();
    if (!this.waits) return;
    this.waits = false;
    this.changed(false);
  }
}

/**
 * Where a pager stands once its list changed: still on the item shown, or, when that one is gone, on
 * the item that took its place.
 */
export function pagerIndex(ids: string[], shownId: string, index: number): number {
  const at = ids.indexOf(shownId);
  return at >= 0 ? at : Math.max(0, Math.min(index, ids.length - 1));
}
