// What this device may notify about, by each computer's own choices. The computer keeps them for this device
// and goes by them for the pushes it sends; Kettu sends its local notifications itself, so it has to do the
// same here: nothing at all of a muted session, not even a request that waits, and nothing of a kind turned off.

import type { BotNotify, BotSessionRef, HostNotificationChoices, HostNotificationsState, NotificationKindKey }
  from '../../../../../kettu_kit/src/main/ets/index';
import { offeredNotificationKinds } from '../../../../../kettu_kit/src/main/ets/index';
import type { NeedItem } from './RequestStore';

export type NoticeKind = 'permission' | 'turnEnded' | 'errors' | 'routines' | 'tasks' | 'device';

/** `unknown` until the computer said what it keeps for this device: such a notice waits. */
export type NoticeVerdict = 'send' | 'quiet' | 'unknown';

/** The kinds this device can notify about itself; the others only ever come as a push, which it does not get. */
export function localNotificationKinds(choices: HostNotificationChoices): NotificationKindKey[] {
  return offeredNotificationKinds(choices)
    .filter((kind: NotificationKindKey): boolean => kind !== 'planLimits' && kind !== 'updates');
}

/** What a Bot is asked about: its own switches keep its chats and its work quiet. */
export interface NoticeBot {
  id: string;
  hostId: string;
  notify?: BotNotify;
}

export class NoticeGate {
  private readonly states: Record<string, HostNotificationsState>;
  private readonly settled: ReadonlySet<string>;
  private readonly bots: ReadonlyArray<NoticeBot>;

  /** `settled` are the computers that answered, cannot answer, or keep no choices. */
  constructor(states: Record<string, HostNotificationsState>, settled: ReadonlySet<string>,
    bots: ReadonlyArray<NoticeBot> = []) {
    this.states = states;
    this.settled = settled;
    this.bots = bots;
  }

  /** `sessionId` with or without its computer in front. */
  verdict(hostId: string, kind: NoticeKind, sessionId: string = ''): NoticeVerdict {
    const choices = this.states[hostId]?.choices;
    if (choices === undefined) return this.settled.has(hostId) ? 'send' : 'unknown';
    const prefix = hostId + '/';
    const raw = sessionId.startsWith(prefix) ? sessionId.substring(prefix.length) : sessionId;
    if (raw.length > 0 && choices.muted.includes(raw)) return 'quiet';
    // An older computer leaves out the kinds it does not know.
    return choices[kind] === false ? 'quiet' : 'send';
  }

  /** Whether the Bot a session belongs to is told to keep quiet about this. */
  botQuiet(hostId: string, ref: BotSessionRef | undefined, moment: keyof BotNotify): boolean {
    if (ref === undefined) return false;
    const home = ref.homeHostId ?? hostId;
    const bot = this.bots.find((one: NoticeBot): boolean => one.id === ref.botId && one.hostId === home);
    return bot?.notify?.[moment] === false;
  }

  forNeed(item: NeedItem): NoticeVerdict {
    const ref: BotSessionRef | undefined = item.botId === undefined ? item.session?.bot
      : { botId: item.botId, role: 'work', homeHostId: item.botHomeHostId };
    if (this.botQuiet(item.hostId, ref, 'waiting')) return 'quiet';
    return this.verdict(item.hostId, item.kind === 'task' ? 'tasks' : 'permission', item.sessionId);
  }

  /** Whether titles and text of this computer may show. */
  details(hostId: string): boolean {
    return this.states[hostId]?.choices.details !== false;
  }
}

/**
 * What waits and was passed over without a notification. It stays passed over once its session is unmuted or
 * its kind is turned on again: it counts in the summary then, and only what is asked later notifies.
 */
export class WaitingLedger {
  private passed: Map<string, string> = new Map();

  /** What may notify and count, of all that waits. */
  sort(items: ReadonlyArray<NeedItem>, gate: NoticeGate): NeedItem[] {
    this.follow(items);
    const heard: NeedItem[] = [];
    for (const item of items) {
      const verdict = gate.forNeed(item);
      if (verdict === 'send') heard.push(item);
      else if (verdict === 'quiet') this.pass(item);
    }
    return heard;
  }

  pass(item: NeedItem): void {
    this.passed.set(item.id, item.sessionId ?? item.id);
  }

  isPassed(item: NeedItem): boolean {
    return this.passed.has(item.id);
  }

  // A session waits as one item until its requests are read, and as one item for each request after that.
  private follow(items: ReadonlyArray<NeedItem>): void {
    const waiting = new Set<string>(items.map((item: NeedItem): string => item.sessionId ?? item.id));
    const requests = new Set<string>();
    for (const [id, owner] of Array.from(this.passed.entries())) {
      if (!waiting.has(owner)) this.passed.delete(id);
      else if (id !== owner) requests.add(owner);
    }
    const read = new Set<string>();
    for (const item of items) {
      const owner = item.sessionId ?? item.id;
      if (item.id === owner) {
        if (requests.has(owner)) this.pass(item);
      } else if (this.passed.has(owner)) {
        read.add(owner);
        if (!requests.has(owner)) this.pass(item);
      }
    }
    for (const owner of Array.from(read)) this.passed.delete(owner);
  }
}
