import type { X25519KeyPair } from '../crypto/Primitives';
import type { TransportDialer } from '../transport/Transport';
import type { ChannelCompression } from './Channel';
import { ChannelMessageTooLarge } from './Channel';
import { HostClosedError, HostConnection } from './HostConnection';
import type { LiveHostOptions, PairedHost } from './HostConnection';
import type { ResumeRequest } from './ProtocolTypes';

export type HostSignal = 'connecting' | 'connected' | 'reconnecting' | 'offline' | 'unreachable';

export interface HostLinkCallbacks {
  onState(signal: HostSignal, reason?: string): void;
  onConnected(host: PairedHost, resumed: boolean, deviceId: string): void;
  onReceive(raw: string): void;
}

interface LinkRequest {
  message: Record<string, unknown>;
  wire: number;
  sentOn: HostConnection | null;
  resolve(): void;
  reject(error: Error): void;
}

export class HostLink {
  private readonly dialer: TransportDialer;
  private readonly options: LiveHostOptions;
  private readonly callbacks: HostLinkCallbacks;
  private readonly compression?: ChannelCompression;
  private host: PairedHost | null = null;
  private key: X25519KeyPair | null = null;
  private connection: HostConnection | null = null;
  private sending: HostConnection | null = null;
  private resume: ResumeRequest | undefined;
  private requests: Map<number, LinkRequest> = new Map();
  private inFlight: Map<number, number> = new Map();
  private nextWire: number = 1;
  private retryTimer: ReturnType<typeof setTimeout> | undefined;
  private attemptTimer: ReturnType<typeof setTimeout> | undefined;
  private signalTimer: ReturnType<typeof setTimeout> | undefined;
  private resumeTimer: ReturnType<typeof setTimeout> | undefined;
  private resumeExpiresAt: number = 0;
  private foreground: boolean = true;
  private cellularOnly: boolean = false;
  private stopped: boolean = false;
  private welcomed: boolean = false;
  private failures: number = 0;
  signal: HostSignal = 'connecting';

  constructor(dialer: TransportDialer, options: LiveHostOptions, callbacks: HostLinkCallbacks,
    compression?: ChannelCompression) {
    this.dialer = dialer;
    this.options = options;
    this.callbacks = callbacks;
    this.compression = compression;
  }

  start(host: PairedHost, key: X25519KeyPair): void {
    this.host = host;
    this.key = key;
    this.callbacks.onState(this.signal);
    this.dial();
  }

  async send(raw: string): Promise<void> {
    const message = JSON.parse(raw) as Record<string, unknown>;
    const id = message.id;
    if (message.type !== 'request' || typeof id !== 'number' || !Number.isSafeInteger(id) || id <= 0 ||
      this.requests.has(id)) throw new Error('Invalid host request');
    if (this.stopped || this.signal === 'offline' || this.signal === 'unreachable') throw new Error('offline');
    return new Promise<void>((resolve, reject): void => {
      this.requests.set(id, { message, wire: 0, sentOn: null, resolve, reject });
      void this.flush();
    });
  }

  setForeground(foreground: boolean): void {
    if (this.foreground === foreground) return;
    this.foreground = foreground;
    if (this.welcomed) {
      this.connection?.setForeground(foreground);
    } else if (!foreground) {
      this.cancelDial();
    } else {
      this.dial();
    }
  }

  networkChanged(cellularOnly: boolean): void {
    this.cellularOnly = cellularOnly;
    if (this.welcomed) this.connection?.probe();
    else {
      this.cancelDial();
      this.dial();
    }
  }

  retry(): void {
    if (this.welcomed) {
      this.connection?.probe();
      return;
    }
    this.stopped = false;
    this.failures = 0;
    this.cancelDial();
    this.setSignal('connecting');
    this.dial();
  }

  close(): void {
    this.stopped = true;
    this.welcomed = false;
    this.cancelDial();
    clearTimeout(this.signalTimer);
    this.endSession();
    this.failRequests('offline', false);
  }

  private dial(): void {
    const host = this.host;
    const key = this.key;
    if (host === null || key === null || this.connection !== null || this.stopped || !this.foreground) return;
    clearTimeout(this.retryTimer);
    const link = new HostConnection(this.dialer, this.options, {
      onReceive: (raw: string): void => {
        if (this.connection === link) this.receive(raw);
      },
      onDisconnect: (error: Error): void => this.dropped(link, error),
      onVerificationCode: (): void => {},
    }, this.compression);
    this.connection = link;
    const relayCount = (host.relay?.urls.length ?? 0) + (host.relay?.own === undefined ? 0 : 1);
    this.attemptTimer = setTimeout((): void => link.disconnect(new Error('Connection attempt timed out')),
      10000 + Math.max(0, relayCount - 1) * 2000);
    void link.connect(host, key, { resume: this.resume, cellularOnly: this.cellularOnly }).then((next: PairedHost): void => {
      if (this.connection !== link) return;
      clearTimeout(this.attemptTimer);
      clearTimeout(this.resumeTimer);
      this.resumeExpiresAt = 0;
      this.failures = 0;
      this.welcomed = true;
      this.host = next;
      const read = link.resumedRequest;
      if (read === undefined) {
        this.failRequests('host_restarted', true);
        this.nextWire = 1;
      } else {
        for (const request of this.requests.values()) {
          if (request.sentOn !== null && request.wire <= read) request.sentOn = link;
        }
      }
      this.resume = link.resumeCursor;
      clearTimeout(this.signalTimer);
      this.setSignal('connected');
      this.callbacks.onConnected(next, read !== undefined, link.deviceId);
      void this.flush();
    }).catch((error: Error): void => link.disconnect(error));
  }

  private receive(raw: string): void {
    const message = JSON.parse(raw) as Record<string, unknown>;
    if ((message.type === 'response' || message.type === 'error') && typeof message.id === 'number') {
      const wireId = message.id;
      const id = this.inFlight.get(wireId);
      if (id === undefined) return;
      const request = this.requests.get(id);
      this.inFlight.delete(wireId);
      this.requests.delete(id);
      message.id = id;
      this.callbacks.onReceive(JSON.stringify(message));
      request?.resolve();
      this.connection?.setWaiting(this.requests.size > 0);
    } else {
      this.callbacks.onReceive(raw);
    }
  }

  private async flush(): Promise<void> {
    const link = this.connection;
    if (!this.welcomed || link === null || this.sending === link) return;
    this.sending = link;
    try {
      link.setWaiting(this.requests.size > 0);
      for (const [id, request] of this.requests.entries()) {
        if (this.connection !== link) break;
        if (request.sentOn === link) continue;
        this.inFlight.delete(request.wire);
        request.wire = this.nextWire++;
        request.sentOn = link;
        this.inFlight.set(request.wire, id);
        const message: Record<string, unknown> = { ...request.message, id: request.wire };
        try {
          await link.send(JSON.stringify(message));
        } catch (error) {
          if (!(error instanceof ChannelMessageTooLarge)) throw error;
          this.requests.delete(id);
          this.inFlight.delete(request.wire);
          request.reject(error);
          link.setWaiting(this.requests.size > 0);
        }
      }
    } catch (error) {
      link.disconnect(error as Error);
    } finally {
      if (this.sending === link) this.sending = null;
    }
  }

  private dropped(link: HostConnection, error: Error): void {
    if (this.connection !== link) return;
    const wasOnline = this.welcomed;
    this.connection = null;
    this.welcomed = false;
    clearTimeout(this.attemptTimer);
    if (!wasOnline && this.resumeExpiresAt > 0 && Date.now() >= this.resumeExpiresAt) this.endSession();
    const reason = error instanceof HostClosedError ? error.reason : undefined;
    if (reason !== undefined && reason !== 'offline') {
      this.endSession();
      if (['update_client', 'update_host', 'invalid', 'removed', 'rejected', 'other_account'].includes(reason)) {
        this.stopped = true;
        this.setSignal('unreachable', reason);
        this.failRequests('offline', false);
        return;
      }
    } else if (wasOnline) {
      this.resume = link.resumeCursor;
      if (this.resume === undefined) this.endSession();
      else {
        const retention = this.foreground ? 60000 : 300000;
        this.resumeExpiresAt = Date.now() + retention;
        this.resumeTimer = setTimeout((): void => {
          if (this.connection === null) this.endSession();
        }, retention);
      }
    }
    if (wasOnline) {
      this.setSignal('reconnecting', reason);
      this.signalTimer = setTimeout((): void => this.setSignal('unreachable'), 5000);
      this.dial();
    } else {
      if (reason === 'offline') {
        clearTimeout(this.signalTimer);
        this.setSignal('offline');
      } else if (this.signal !== 'reconnecting') {
        this.setSignal('unreachable', reason);
      }
      const delay = Math.min(30000, 1000 * 2 ** Math.min(this.failures++, 5));
      if (this.foreground) this.retryTimer = setTimeout((): void => this.dial(), delay);
    }
  }

  private setSignal(signal: HostSignal, reason?: string): void {
    if (this.signal === signal && reason === undefined) return;
    this.signal = signal;
    this.callbacks.onState(signal, reason);
    if (signal === 'unreachable' || signal === 'offline') {
      for (const [id, request] of this.requests.entries()) {
        if (request.sentOn !== null) continue;
        this.requests.delete(id);
        request.reject(new Error('offline'));
      }
    }
  }

  private cancelDial(): void {
    clearTimeout(this.attemptTimer);
    clearTimeout(this.retryTimer);
    const link = this.connection;
    this.connection = null;
    link?.disconnect();
  }

  private endSession(): void {
    clearTimeout(this.resumeTimer);
    this.resumeExpiresAt = 0;
    this.resume = undefined;
    this.failRequests('host_restarted', true);
  }

  private failRequests(reason: string, sentOnly: boolean): void {
    for (const [id, request] of this.requests.entries()) {
      if (sentOnly && request.sentOn === null) continue;
      this.requests.delete(id);
      this.inFlight.delete(request.wire);
      request.reject(new Error(reason));
    }
  }
}
