// Staggered multi-relay dialer replicating iOS RelayDial.swift: tries relay endpoints in
// priority order, starts the next immediately when one fails or after `staggerMs` while silent,
// keeps the first that joins, cancels and closes all others, and aggregates the refusal verdict.

import { CancelController } from '../transport/Transport';
import type { CancelSignal, FrameTransport } from '../transport/Transport';
import { isRelayRefusal, RELAY_STAGGER_MS } from './Relay';
import type { RelayRefusal } from './Relay';

export class HostClosedError extends Error {
  readonly reason: string;

  constructor(reason: string) {
    super(`Host closed connection (${reason})`);
    this.reason = reason;
  }
}

export class RelayDialCancelledError extends Error {
  constructor() {
    super('Relay dial cancelled');
  }
}

/** One relay target to dial, mirroring iOS RelayEndpoint. */
export interface RelayEndpoint {
  origin: string;
  /** Certificate SPKI pin (base64url SHA-256) when dialing a bare-IP or pinned relay. */
  pin: string | null;
  /** Whether Kettu account credentials may be sent; always false for owner-hosted relays. */
  sendsToken: boolean;
}

/** How one relay's try ended, mirroring iOS RelayAttempt. */
export type RelayAttempt = 'joined' | 'unreachable' | 'answered';

/** How asking a host's relays to join it ended, mirroring iOS RelayDialResult. */
export type RelayDialResult =
  | { kind: 'joined'; transport: FrameTransport; relay: string; endpoint: RelayEndpoint }
  | { kind: 'offline' }
  | { kind: 'forbidden' }
  | { kind: 'refused'; reason: RelayRefusal }
  | { kind: 'unreachable' };

export interface DialRelaysOptions {
  endpoints: ReadonlyArray<RelayEndpoint>;
  timeoutMs: number;
  staggerMs?: number;
  signal?: CancelSignal;
  open: (endpoint: RelayEndpoint, signal: CancelSignal) => Promise<FrameTransport>;
  attempted?: (origin: string, attempt: RelayAttempt) => void;
}

/**
 * Asks each relay in `endpoints` in order to join the device to the host. Starts the next
 * immediately when one fails or after `staggerMs` (default 2s) if the latest started relay has
 * not joined yet. Keeps the first that joins and immediately cancels and closes all other tries.
 */
export function dialRelays(options: DialRelaysOptions): Promise<RelayDialResult> {
  const endpoints = options.endpoints;
  if (options.signal?.aborted) {
    return Promise.reject(new RelayDialCancelledError());
  }
  if (endpoints.length === 0) {
    return Promise.resolve({ kind: 'unreachable' });
  }
  const staggerMs = options.staggerMs ?? RELAY_STAGGER_MS;
  return new Promise<RelayDialResult>((resolve, reject): void => {
    const localCancel = new CancelController();
    let settled = false;
    let next = 0;
    let unsettled = endpoints.length;
    const refusals: RelayRefusal[] = [];
    let staggerTimer: ReturnType<typeof setTimeout> | undefined;
    let deadlineTimer: ReturnType<typeof setTimeout> | undefined;
    let unsubParent: (() => void) | null = null;

    const cleanup = (): void => {
      clearTimeout(staggerTimer);
      clearTimeout(deadlineTimer);
      staggerTimer = undefined;
      deadlineTimer = undefined;
      if (unsubParent !== null) {
        unsubParent();
        unsubParent = null;
      }
    };

    const verdict = (): RelayDialResult => {
      if (refusals.includes('forbidden')) {
        return { kind: 'forbidden' };
      }
      if (refusals.length === 0) {
        return { kind: 'unreachable' };
      }
      for (let i = 0; i < refusals.length; i++) {
        if (refusals[i] !== 'offline') {
          return { kind: 'refused', reason: refusals[i] };
        }
      }
      return { kind: 'offline' };
    };

    const finish = (result: RelayDialResult): void => {
      if (settled) {
        if (result.kind === 'joined') {
          result.transport.close();
        }
        return;
      }
      settled = true;
      cleanup();
      localCancel.abort();
      if (options.signal?.aborted) {
        if (result.kind === 'joined') {
          result.transport.close();
        }
        reject(new RelayDialCancelledError());
        return;
      }
      resolve(result);
    };

    if (options.signal !== undefined) {
      unsubParent = options.signal.onCancel((): void => {
        if (settled) {
          return;
        }
        settled = true;
        cleanup();
        localCancel.abort();
        reject(new RelayDialCancelledError());
      });
    }

    const startNext = (): void => {
      if (settled || next >= endpoints.length) {
        return;
      }
      clearTimeout(staggerTimer);
      staggerTimer = undefined;
      const endpoint = endpoints[next];
      next += 1;
      const started = next;
      if (next < endpoints.length) {
        staggerTimer = setTimeout((): void => {
          // Only the wait after the latest start counts, mirroring iOS RelayDial.swift.
          if (!settled && started === next) {
            startNext();
          }
        }, staggerMs);
      }

      let opening: Promise<FrameTransport>;
      try {
        opening = options.open(endpoint, localCancel.signal);
      } catch (syncError) {
        opening = Promise.reject(syncError instanceof Error ? syncError : new Error('Relay dial failed'));
      }

      void opening.then((transport: FrameTransport): void => {
        if (settled || localCancel.signal.aborted) {
          transport.close();
          return;
        }
        options.attempted?.(endpoint.origin, 'joined');
        finish({ kind: 'joined', transport, relay: endpoint.origin, endpoint });
      }).catch((error: unknown): void => {
        if (settled) {
          return;
        }
        const cancelled = localCancel.signal.aborted || error instanceof RelayDialCancelledError;
        if (error instanceof HostClosedError) {
          if (!cancelled) {
            options.attempted?.(endpoint.origin, 'answered');
          }
          const rawRefusal: RelayRefusal = isRelayRefusal(error.reason) ? error.reason : 'offline';
          // Owner-run relays must never trigger Kettu account errors or token refreshes in mixed dials.
          const effectiveRefusal: RelayRefusal =
            !endpoint.sendsToken && rawRefusal === 'forbidden' ? 'unauthorized' : rawRefusal;
          refusals.push(effectiveRefusal);
        } else if (!cancelled) {
          options.attempted?.(endpoint.origin, 'unreachable');
        }
        unsettled -= 1;
        if (unsettled === 0) {
          finish(verdict());
        } else {
          // One that failed makes way for the next at once.
          startNext();
        }
      });
    };

    deadlineTimer = setTimeout((): void => {
      finish(verdict());
    }, options.timeoutMs);

    startNext();
  });
}
