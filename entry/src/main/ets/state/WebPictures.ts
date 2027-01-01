// What is known of the pictures on the web that a session's replies show. The computer gets them and
// keeps them with the session; the app asks the computer, never the site. One loads by itself once it
// is on screen and its reply is written, unless its address seems to carry something (`addressRisk`)
// or its reply already shows as many as load by themselves.

import {
  addressRisk,
  canonicalMediaFileKey,
  firstWebPictures,
  isMediaImagePath,
  mediaBlobSourceKey,
  safeDecodePercent,
  webPictureAddresses,
  webPictureFile,
  webPictureHost,
} from '../../../../../kettu_kit/src/main/ets/index';
import type {
  ConversationRow,
  MediaItem,
  RemoteImageAnswer,
  RemoteImageFailure,
  WebPicture,
} from '../../../../../kettu_kit/src/main/ets/index';

export interface WebPictureState {
  /** `idle`: not there. `unavailable`: the computer runs a Kettu that cannot get pictures. */
  kind: 'idle' | 'loading' | 'saved' | 'failed' | 'unavailable';
  /**
   * An idle one that does not load by itself. `user`: the user stopped it, or its kept copy is gone.
   * `many`: its reply shows as many as load by themselves already.
   */
  wait?: 'user' | 'many';
  /** The copy the computer keeps with the session; its size is absent where its header does not tell. */
  hash?: string;
  mimeType?: string;
  width?: number;
  height?: number;
  reason?: RemoteImageFailure;
  status?: number;
}

/** The computer of the session. */
export interface WebPictureSource {
  /** `saved` only looks for the kept copy, which asks no site; `click` gets the picture. */
  ask(address: string, how: 'saved' | 'click'): Promise<RemoteImageAnswer>;
  cancel(address: string): Promise<void>;
  /** The kept copy as a data URL. */
  read(hash: string): Promise<string>;
}

interface ReplyPictures {
  pictures: WebPicture[];
  addresses: string[];
  /** Nothing is asked for before the text is done, as an address being written says only part of what it holds. */
  writing: boolean;
}

interface SeenPicture {
  address: string;
  /** The reply it is in. */
  entryId: string;
}

/** How many kept copies are looked for at a time. */
const MOST_LOOKUPS = 4;
/** The most characters of data URLs kept for pictures off the screen. */
const MOST_KEPT_CHARS = 32 * 1024 * 1024;

/** Its site, for a sentence: a long one is cut at its start, since its end says whose it is. */
export function webPictureSite(picture: WebPicture): string {
  const host = webPictureHost(picture);
  return host.length > 48 ? `…${host.slice(-47)}` : host;
}

/**
 * The kept copy as the viewer shows it, named after the file in its address, or after what the reply
 * calls it.
 */
export function webPictureItem(
  sessionId: string,
  picture: WebPicture,
  saved: WebPictureState,
  dataUrl?: string,
): MediaItem {
  const file = safeDecodePercent(webPictureFile(picture));
  const ending = (saved.mimeType ?? 'image/png').replace(/^.*\//, '').replace(/\+.*$/, '').replace('jpeg', 'jpg');
  const hash = saved.hash ?? '';
  return {
    sourceKey: mediaBlobSourceKey(sessionId, hash),
    canonicalKey: canonicalMediaFileKey(`${sessionId}:${hash}`),
    sourceKind: 'blob',
    mediaKind: 'image',
    name: isMediaImagePath(file) ? file : `${picture.alt.length > 0 ? picture.alt : webPictureSite(picture)}.${ending}`,
    sessionId,
    blobHash: hash,
    mimeType: saved.mimeType,
    width: saved.width,
    height: saved.height,
    dataUrl,
  };
}

/** The computer went out of reach before it answered, which says nothing of the picture. */
function lostComputer(error: Error): boolean {
  const code = codeOf(error);
  return [code, error.message].some((word: string): boolean =>
    word === 'offline' || word === 'host_restarted' || word === 'timeout');
}

function codeOf(error: Error): string {
  return (error as Error & { code?: string }).code ?? '';
}

export class WebPictures {
  online: boolean = false;
  /** The device's switch: also one whose address is a risk loads like any other. */
  showsRisky: boolean = false;
  /** Turns that switch on, with a way back. */
  readonly showAll: () => void;

  private readonly source: WebPictureSource;
  /** By address; one not looked for yet has none. */
  private readonly states: Map<string, WebPictureState> = new Map();
  /** The last question about each, so an answer that comes after a newer one is dropped. */
  private readonly asking: Map<string, number> = new Map();
  private questions: number = 0;
  private lookups: number = 0;
  private replies: Map<string, ReplyPictures> = new Map();
  private rows: ConversationRow[] = [];
  /** What is on screen, by the view that shows it. */
  private readonly near: Map<() => void, SeenPicture> = new Map();
  private readonly copies: Map<string, string> = new Map();
  private keptChars: number = 0;
  private readonly reading: Map<string, Promise<string>> = new Map();
  private readonly listeners: Set<() => void> = new Set();

  constructor(source: WebPictureSource, showAll: () => void) {
    this.source = source;
    this.showAll = showAll;
  }

  subscribe(listener: () => void): void { this.listeners.add(listener); }
  unsubscribe(listener: () => void): void {
    this.listeners.delete(listener);
    this.near.delete(listener);
  }

  /** Takes what the thread shows now. Called on every change of the store, so it only compares. */
  sync(rows: ConversationRow[], online: boolean, showsRisky: boolean): void {
    if (rows === this.rows && online === this.online && showsRisky === this.showsRisky) return;
    if (online && !this.online) {
      // Its Kettu may have been updated meanwhile.
      for (const [address, state] of this.states) {
        if (state.kind === 'unavailable') this.states.delete(address);
      }
    }
    if (rows !== this.rows) this.follow(rows);
    this.online = online;
    this.showsRisky = showsRisky;
    this.advance();
    this.changed();
  }

  private follow(rows: ConversationRow[]): void {
    this.rows = rows;
    const replies: Map<string, ReplyPictures> = new Map();
    for (const row of rows) {
      const entry = row.entries[0];
      if (entry?.kind !== 'assistant' || row.markdown === undefined) continue;
      const addresses = webPictureAddresses(row.markdown);
      if (addresses.length === 0) continue;
      const reply = replies.get(entry.id) ?? { pictures: [], addresses: [], writing: entry.streaming === true };
      reply.addresses.push(...addresses);
      for (const block of row.markdown) reply.pictures.push(...(block.pictures ?? []));
      replies.set(entry.id, reply);
    }
    this.replies = replies;
  }

  stateOf(address: string): WebPictureState | undefined { return this.states.get(address); }

  /** The pictures of a reply that came, in its order. */
  savedIn(entryId: string): WebPicture[] {
    return (this.replies.get(entryId)?.pictures ?? [])
      .filter((picture: WebPicture): boolean => this.states.get(picture.address)?.kind === 'saved');
  }

  /** Those past the first many of a reply that still wait for the user. */
  waitingIn(entryId: string): string[] {
    const addresses = this.replies.get(entryId)?.addresses ?? [];
    const first = firstWebPictures(addresses);
    return Array.from(new Set(addresses)).filter((address: string): boolean => {
      const state = this.states.get(address);
      return !first.has(address) && addressRisk(address) === null &&
        (state === undefined || (state.kind === 'idle' && state.wait === 'many'));
    });
  }

  /** Whether one that is not there loads by itself, rather than waits for the user. */
  loadsItself(address: string, wait?: 'user' | 'many'): boolean {
    if (wait === 'user') return false;
    return this.showsRisky || (wait === undefined && addressRisk(address) === null);
  }

  /** The picture of a view came on screen; nothing when it left it. */
  see(listener: () => void, seen?: SeenPicture): void {
    if (seen === undefined) {
      this.near.delete(listener);
      return;
    }
    this.near.set(listener, seen);
    this.advance();
  }

  /** Gets a picture. */
  load(address: string): void {
    const kind = this.states.get(address)?.kind;
    if (kind !== 'loading' && kind !== 'saved') this.request(address, 'click');
  }

  cancel(address: string): void {
    this.asking.delete(address);
    this.put(address, { kind: 'idle', wait: 'user' });
    void this.source.cancel(address).catch((): void => {});
  }

  /** What came is no picture this device can draw. */
  drop(address: string): void {
    this.put(address, { kind: 'failed', reason: 'unsupported' });
  }

  /** The kept copy of a picture, or nothing when it cannot be read now. */
  async copyOf(address: string): Promise<string> {
    const hash = this.states.get(address)?.hash;
    if (hash === undefined) return '';
    const kept = this.copies.get(hash);
    if (kept !== undefined) {
      this.copies.delete(hash);
      this.copies.set(hash, kept);
      return kept;
    }
    if (!this.online) return '';
    let reading = this.reading.get(hash);
    if (reading === undefined) {
      reading = this.source.read(hash).finally((): void => { this.reading.delete(hash); });
      this.reading.set(hash, reading);
    }
    try {
      const copy = await reading;
      this.keep(hash, copy);
      return copy;
    } catch (error) {
      // Its file is gone, so it waits for the user again. One whose computer went away is read again later.
      if (!lostComputer(error as Error) && this.states.get(address)?.hash === hash) {
        this.put(address, { kind: 'idle', wait: 'user' });
      }
      return '';
    }
  }

  private keep(hash: string, copy: string): void {
    if (this.copies.has(hash) || copy.length > MOST_KEPT_CHARS) return;
    this.copies.set(hash, copy);
    this.keptChars += copy.length;
    for (const [oldest, old] of this.copies) {
      if (this.keptChars <= MOST_KEPT_CHARS) break;
      this.copies.delete(oldest);
      this.keptChars -= old.length;
    }
  }

  /** Takes the next step for each picture that needs one. */
  private advance(): void {
    if (!this.online) return;
    // The kept copies are looked for before they are on screen, so that they do not grow under the reader.
    for (const reply of this.replies.values()) {
      if (reply.writing) continue;
      for (const address of reply.addresses) {
        if (this.lookups >= MOST_LOOKUPS) break;
        if (!this.states.has(address) && !this.asking.has(address)) this.request(address, 'saved');
      }
    }
    for (const seen of Array.from(this.near.values())) {
      const address = seen.address;
      const state = this.states.get(address);
      const reply = this.replies.get(seen.entryId);
      if (state?.kind !== 'idle' || reply === undefined || reply.writing) continue;
      if (this.asking.has(address) || !this.loadsItself(address, state.wait)) continue;
      if (this.showsRisky || firstWebPictures(reply.addresses).has(address)) this.request(address, 'click');
      else this.put(address, { kind: 'idle', wait: 'many' });
    }
  }

  private request(address: string, how: 'saved' | 'click'): void {
    const mine = ++this.questions;
    this.asking.set(address, mine);
    if (how === 'saved') this.lookups++;
    else this.put(address, { kind: 'loading' });
    const over = (next: WebPictureState | undefined): void => {
      if (how === 'saved') this.lookups--;
      if (this.asking.get(address) === mine) {
        this.asking.delete(address);
        if (next === undefined) this.states.delete(address);
        else this.states.set(address, next);
        this.changed();
        // One that could not be asked about is looked for again once the computer is back.
        if (next === undefined) return;
      }
      this.advance();
    };
    this.source.ask(address, how).then(
      (answer: RemoteImageAnswer): void => over(this.stateFrom(answer, how)),
      (error: Error): void => {
        if (codeOf(error) === 'unknown_method') over({ kind: 'unavailable' });
        else if (lostComputer(error)) over(undefined);
        else over(how === 'click' ? { kind: 'failed', reason: 'unreachable' } : { kind: 'idle' });
      },
    );
  }

  private stateFrom(answer: RemoteImageAnswer, how: 'saved' | 'click'): WebPictureState {
    if (answer.state === 'saved') {
      return {
        kind: 'saved', hash: answer.hash, mimeType: answer.mimeType, width: answer.width, height: answer.height,
      };
    }
    if (answer.state === 'failed') return { kind: 'failed', reason: answer.reason, status: answer.status };
    return how === 'click' ? { kind: 'idle', wait: 'user' } : { kind: 'idle' };
  }

  private put(address: string, state: WebPictureState): void {
    this.states.set(address, state);
    this.changed();
  }

  private changed(): void {
    for (const listener of Array.from(this.listeners)) listener();
  }
}
