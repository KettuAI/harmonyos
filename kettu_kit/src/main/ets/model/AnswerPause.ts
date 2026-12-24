// When a request is handled elsewhere, the next one takes its place under the finger. For a short
// moment after that the answer buttons take no taps, so that nobody answers what they never read.
// Moving on by hand, or by answering, never waits. A request that comes up by itself where messages are
// written waits as well, as the next key or tap was meant for the message.

import type { OpenRequest } from './OpenRequests';

/** How long the answer buttons take no taps after the page moved on by itself. Same on every platform. */
export const ANSWER_PAUSE_MS: number = 600;

/** The same for a request that comes up while a message is written, counted once the keyboard has gone. */
export const WRITING_PAUSE_MS: number = 1000;

/** Counting starts after this long at the latest, should nothing tell that the keyboard has gone. */
export const KEYBOARD_LIMIT_MS: number = 1000;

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

/** How a request came to stand where messages are written. */
export type DockEntry = 'asked' | 'cameUp' | 'cameUpWriting';

/**
 * The place at the bottom of a session or a Bot's chat, which holds either the composer or the requests
 * that wait. Tells a request that took the composer's place by itself from one the user went to.
 */
export class DockPlace {
  /** How the requests that stand there now, or did last, came up. */
  entry: DockEntry = 'asked';
  private shown: boolean = false;
  private composerStood: boolean = false;
  private read: boolean = false;

  /** The user opened this session or chat: what waits in it already is what they came for. */
  open(): void {
    this.entry = 'asked';
    this.shown = false;
    this.composerStood = false;
    this.read = false;
  }

  /** The user goes back to the requests they had put aside. */
  ask(): void {
    this.entry = 'asked';
    this.shown = true;
  }

  /**
   * Told whenever something changed, before it is drawn. `read`: what waits is known from the computer
   * by now, so what comes after is new. `writing`: the composer has the focus.
   */
  update(shown: boolean, read: boolean, writing: boolean): void {
    if (shown && !this.shown) {
      const opened = !this.composerStood || (!this.read && !writing);
      this.entry = opened ? 'asked' : (writing ? 'cameUpWriting' : 'cameUp');
    }
    if (!shown) this.composerStood = true;
    this.shown = shown;
    // It stays true: a request that came while the connection was lost is a new one as well.
    if (read) this.read = true;
  }
}

/** The pause of one place that shows requests. */
export class AnswerPause {
  /** Taps on the answer buttons are dropped now. */
  waits: boolean = false;
  /** The request came up by itself where messages are written, and could not be answered yet. */
  comesUp: boolean = false;
  private readonly own: OwnAnswers;
  private readonly changed: (waits: boolean) => void;
  private shown: AskedRequest | undefined = undefined;
  private cards: AskedRequest[] = [];
  /** The page moved on by itself, to a request it could not show yet. */
  private moved: boolean = false;
  /** How long the pause that is on lasts once it is counted. */
  private lasts: number = ANSWER_PAUSE_MS;
  /** The keyboard a message was written with is still going away. */
  private keyboardUp: boolean = false;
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

  /** The request shown next came up as `entry` says; called before `show`. */
  comeUp(entry: DockEntry, keyboardUp: boolean): void {
    if (entry === 'asked') return;
    const writing = entry === 'cameUpWriting';
    this.comesUp = true;
    this.lasts = writing ? WRITING_PAUSE_MS : ANSWER_PAUSE_MS;
    this.keyboardUp = writing && keyboardUp;
    this.moved = true;
    this.start();
  }

  keyboardGone(): void {
    if (!this.keyboardUp) return;
    this.keyboardUp = false;
    if (this.waits) this.start();
  }

  /** The buttons stand elsewhere than a moment ago: a request that comes up is counted from when they rest. */
  buttonsMoved(): void {
    if (this.waits && this.comesUp && !this.keyboardUp) this.start();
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
    this.timer = setTimeout((): void => this.end(), this.keyboardUp ? KEYBOARD_LIMIT_MS + this.lasts : this.lasts);
    if (this.waits) return;
    this.waits = true;
    this.changed(true);
  }

  private end(): void {
    this.dispose();
    this.comesUp = false;
    this.lasts = ANSWER_PAUSE_MS;
    this.keyboardUp = false;
    if (!this.waits) return;
    this.waits = false;
    this.changed(false);
  }
}
