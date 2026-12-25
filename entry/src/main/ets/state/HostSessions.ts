import { OwnAnswers, answerNameOf } from '../../../../../kettu_kit/src/main/ets/index';
import type { DiscoveryAnswerResult, DiscoveryRequestEvent } from '../../../../../kettu_kit/src/main/ets/index';
import { LiveSessions } from './LiveSessions';
import type { LiveSessionRequest, LiveSessionUpdate } from './LiveSessions';

/** The answers given on this phone, on any page and to any computer. */
export const ownAnswers: OwnAnswers = new OwnAnswers();

interface PendingCall {
  method: string;
  /** Told once, when the answer starts to arrive and before any event that follows it. */
  answering?: () => void;
  resolve(update: LiveSessionUpdate): void;
  reject(error: Error): void;
}

export class HostCallError extends Error {
  readonly code: string;
  readonly reason: string | undefined;

  constructor(code: string, message: string, reason?: string) {
    super(reason ?? message);
    this.code = code;
    this.reason = reason;
  }
}

/** False for an event that was read but changes nothing, such as one whose content did not parse. */
function saysSomething(update: LiveSessionUpdate): boolean {
  return Object.values(update).some((value: unknown): boolean => value !== undefined);
}

/**
 * One computer's calls and events. Every update `LiveSessions` reads is published: there is no list
 * of the kinds to pass on here, so a new event cannot be read and then lost.
 */
export class HostSessions {
  readonly wire: LiveSessions;
  private calls = new Map<number, PendingCall>();
  private frame: ReturnType<typeof setTimeout> | undefined;
  private updates = new Map<string, LiveSessionUpdate>();

  private readonly send: (message: string, upload?: Uint8Array) => Promise<void>;
  private readonly publish: (update: LiveSessionUpdate) => void;

  constructor(hostId: string, hostName: string, send: (message: string, upload?: Uint8Array) => Promise<void>,
    publish: (update: LiveSessionUpdate) => void) {
    this.send = send;
    this.publish = publish;
    this.wire = new LiveSessions(hostId, hostName);
  }

  /**
   * `answering` tells the place of the answer among the events: those read before it were sent
   * before the host answered, those read after it later. The promise settles too late for that.
   */
  call(request: LiveSessionRequest, upload?: Uint8Array, answering?: () => void): Promise<LiveSessionUpdate> {
    return new Promise((resolve, reject) => {
      const answer = answerNameOf(request.method, request.params);
      ownAnswers.sending(answer);
      this.calls.set(request.id, {
        method: request.method,
        answering,
        resolve: (update: LiveSessionUpdate): void => {
          ownAnswers.sent(answer);
          resolve(update);
        },
        reject: (error: Error): void => {
          ownAnswers.failed(answer);
          reject(error);
        },
      });
      void this.send(JSON.stringify(request), upload).catch((error: Error) => this.fail(request.id, error));
    });
  }

  async pendingDiscovery(): Promise<DiscoveryRequestEvent | null> {
    const update = await this.call(this.wire.pendingDiscovery());
    return update.pendingDiscovery ?? null;
  }

  async answerDiscovery(requestId: number, add: boolean, name: string): Promise<DiscoveryAnswerResult> {
    const update = await this.call(this.wire.answerDiscovery(requestId, add, name));
    return update.answerDiscoveryResult ?? 'counted';
  }

  /** The answer to a request starts to arrive, in line with the events. */
  answering(requestId: number): void {
    const call = this.calls.get(requestId);
    const tell = call?.answering;
    if (call === undefined || tell === undefined) return;
    call.answering = undefined;
    tell();
  }

  receive(raw: unknown): void {
    const update = this.wire.receive(raw);
    if (update === null) return;
    const id = update.ack?.requestId ?? update.error?.requestId;
    if (id !== undefined) {
      const call = this.calls.get(id);
      if (!call) return;
      if (!update.error) this.answering(id);
      this.calls.delete(id);
      if (update.error) call.reject(new HostCallError(update.error.code, update.error.message, update.error.reason));
      else call.resolve(update);
    }
    if (update.thread !== undefined && update.ack === undefined && update.error === undefined) {
      const id = update.thread.sessionId;
      this.updates.delete(id);
      this.updates.set(id, update);
      if (this.frame === undefined) this.frame = setTimeout((): void => this.flush(), 16);
    } else if (saysSomething(update)) {
      this.flush();
      this.publish(update);
    }
  }

  private flush(): void {
    clearTimeout(this.frame);
    this.frame = undefined;
    for (const [id, update] of this.updates) {
      const thread = this.wire.thread(id);
      if (thread !== undefined) this.publish({ ...update, thread });
    }
    this.updates.clear();
  }

  private fail(id: number, error: Error): void {
    const call = this.calls.get(id);
    if (!call) return;
    this.wire.failRequest(id, error.message);
    this.calls.delete(id);
    call.reject(error);
  }

  close(): void {
    clearTimeout(this.frame);
    this.frame = undefined;
    this.updates.clear();
    // The link says `offline` for a call it never sent; for the rest nobody knows.
    for (const id of this.calls.keys()) this.fail(id, new Error('host_restarted'));
    this.wire.reset();
  }

  cancelCalls(prefix: string): void {
    for (const [id, call] of this.calls) {
      if (call.method.startsWith(prefix)) this.fail(id, new Error('offline'));
    }
  }
}
