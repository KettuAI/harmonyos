import { decodeBase64Url, encodeBase64Url } from '../crypto/BaseEncoding';
import { NoiseHandshake } from '../crypto/Noise';
import type { X25519KeyPair } from '../crypto/Primitives';
import { EncryptedChannel } from './Channel';
import type { ChannelCompression, ChannelMessage } from './Channel';
import { linkPairingCode } from './Pairing';
import type { PairingPayload } from './Pairing';
import {
  buildHarmonyHello, MIN_PROTOCOL_VERSION, PROTOCOL_VERSION, RESUME_VERSION,
} from './ProtocolTypes';
import type { AckMessage, DeviceDescriptor, DirectAddress, HostRelay, PaceMessage, ResumeRequest } from './ProtocolTypes';
import { parseHostRelay, RELAY_URL, trustedRelay } from './Relay';
import type { FrameTransport, TransportDialer } from '../transport/Transport';

export interface PairedHost {
  id: string;
  hostKey: string;
  name: string;
  platform: string;
  version: string;
  route: 'direct' | 'relay';
  addresses: DirectAddress[];
  relay?: HostRelay;
}

export interface LiveHostOptions {
  appVersion: string;
  osVersion: string;
  device: DeviceDescriptor;
  account?: string;
  getRelayToken?: () => Promise<string | null>;
}

export interface LiveHostCallbacks {
  onReceive: (rawJson: string) => void;
  onDisconnect: (error: Error) => void;
  onVerificationCode: (code: string) => void;
}

interface ConnectionOptions {
  resume?: ResumeRequest;
  cellularOnly: boolean;
}

interface DialRoute {
  kind: 'direct' | 'relay';
  delay: number;
  dial(): Promise<FrameTransport>;
}

interface AuthenticatedRoute {
  kind: 'direct' | 'relay';
  reader: FrameReader;
  handshake: NoiseHandshake;
}

export class HostClosedError extends Error {
  readonly reason: string;

  constructor(reason: string) {
    super(`Host closed connection (${reason})`);
    this.reason = reason;
  }
}

class FrameReader {
  readonly transport: FrameTransport;
  private frames: Uint8Array[] = [];
  private bytes: number = 0;
  private error: Error | null = null;
  private resolve: ((frame: Uint8Array) => void) | null = null;
  private reject: ((error: Error) => void) | null = null;

  constructor(transport: FrameTransport) {
    this.transport = transport;
    transport.onClose((code: number): void => this.end(new Error(`Connection closed (${code})`)));
    transport.onFrame((frame: Uint8Array): void => {
      if (this.error !== null) return;
      if (this.resolve !== null) {
        const resolve = this.resolve;
        this.resolve = null;
        this.reject = null;
        resolve(frame);
      } else {
        this.bytes += frame.length;
        if (this.bytes > 32 * 1024 * 1024 || this.frames.length >= 1024) {
          this.end(new Error('Receive queue exceeded its limit'));
          return;
        }
        this.frames.push(frame);
      }
    });
  }

  async receive(timeout?: number): Promise<Uint8Array> {
    if (this.error !== null) throw this.error;
    const queued = this.frames.shift();
    if (queued !== undefined) {
      this.bytes -= queued.length;
      return queued;
    }
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      return await new Promise<Uint8Array>((resolve, reject): void => {
        this.resolve = resolve;
        this.reject = reject;
        if (timeout !== undefined) {
          timer = setTimeout((): void => this.end(new Error('Host response timed out')), timeout);
        }
      });
    } finally {
      clearTimeout(timer);
    }
  }

  end(error: Error): void {
    if (this.error !== null) return;
    this.error = error;
    this.frames = [];
    this.bytes = 0;
    const reject = this.reject;
    this.reject = null;
    this.resolve = null;
    this.transport.close();
    reject?.(error);
  }
}

function localAddress(host: string): boolean {
  const address = host.toLowerCase().replace(/^::ffff:/, '');
  return /^(?:0\.|10\.|127\.|169\.254\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.)/.test(address) ||
    /^(?:f[cd][\da-f]{2}:|fe[89ab][\da-f]:)/.test(address) || address === '::1' ||
    address === 'localhost' || address.endsWith('.local');
}

function objectValue(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
    ? value as Record<string, unknown> : null;
}

export function parseHostWelcome(raw: unknown, endpoint: PairedHost): PairedHost {
  const message = objectValue(raw);
  const host = objectValue(message?.host);
  const protocol = message?.protocol;
  if (message?.type !== 'welcome' || typeof protocol !== 'number' ||
    !Number.isInteger(protocol) || protocol < MIN_PROTOCOL_VERSION || protocol > PROTOCOL_VERSION ||
    host === null || typeof host.name !== 'string' || host.name.length === 0 || host.name.length > 256 ||
    typeof host.platform !== 'string' || host.platform.length === 0 || host.platform.length > 64 ||
    typeof host.version !== 'string' || host.version.length === 0 || host.version.length > 64) {
    throw new Error('Invalid host welcome');
  }
  const addresses: DirectAddress[] = [];
  if (Array.isArray(message.addresses)) {
    for (const rawAddress of message.addresses) {
      const address = objectValue(rawAddress);
      if (address !== null && typeof address.host === 'string' &&
        /^[A-Za-z0-9.:_-]{1,253}$/.test(address.host) && typeof address.port === 'number' &&
        Number.isInteger(address.port) && address.port > 0 && address.port <= 65535 && addresses.length < 16) {
        addresses.push({ host: address.host, port: address.port });
      }
    }
  }
  const relay = parseHostRelay(message.relay) ?? endpoint.relay;
  return {
    id: endpoint.id, hostKey: endpoint.hostKey,
    name: host.name, platform: host.platform, version: host.version,
    addresses: addresses.length > 0 ? addresses : endpoint.addresses,
    relay, route: endpoint.route,
  };
}

/** One authenticated connection. Create another instance to reconnect. */
export class HostConnection {
  private reader: FrameReader | null = null;
  private channel: EncryptedChannel | null = null;
  private ended: Error | null = null;
  private started: boolean = false;
  private online: boolean = false;
  private pairing: boolean = false;
  private compared: boolean = false;
  private codeShown: boolean = false;
  private welcome: PairedHost | null = null;
  private resolveWelcome: ((host: PairedHost) => void) | null = null;
  private rejectWelcome: ((error: Error) => void) | null = null;
  private candidates: Set<FrameReader> = new Set();
  private routeTimers: ReturnType<typeof setTimeout>[] = [];
  private rejectRoutes: ((error: Error) => void) | null = null;
  private heartbeat: ReturnType<typeof setTimeout> | undefined;
  private ackTimer: ReturnType<typeof setTimeout> | undefined;
  private foreground: boolean = true;
  private waiting: boolean = false;
  private lastRead: number = 0;
  private pingAt: number = 0;
  private pingSending: boolean = false;
  private protocol: number = 1;
  private received: number = 0;
  private unacked: number = 0;
  private resume: ResumeRequest | undefined;
  private resumeToken: string | undefined;
  resumedRequest: number | undefined;
  deviceId: string = '';
  private readonly dialer: TransportDialer;
  private readonly options: LiveHostOptions;
  private readonly callbacks: LiveHostCallbacks;
  private readonly compression?: ChannelCompression;

  constructor(
    dialer: TransportDialer,
    options: LiveHostOptions,
    callbacks: LiveHostCallbacks,
    compression?: ChannelCompression,
  ) {
    this.dialer = dialer;
    this.options = options;
    this.callbacks = callbacks;
    this.compression = compression;
  }

  pair(payload: PairingPayload, key: X25519KeyPair): Promise<PairedHost> {
    const hostKey = encodeBase64Url(payload.hostKey);
    const endpoint: PairedHost = {
      id: hostKey, hostKey, name: '', platform: '', version: '', route: 'direct',
      addresses: payload.addresses, relay: payload.relay,
    };
    return this.open(endpoint, key, payload.secret);
  }

  connect(host: PairedHost, key: X25519KeyPair, options?: ConnectionOptions): Promise<PairedHost> {
    this.resume = options?.resume;
    return this.open(host, key, undefined, options?.cellularOnly ?? false);
  }

  get resumeCursor(): ResumeRequest | undefined {
    return this.resumeToken === undefined ? undefined : { token: this.resumeToken, received: this.received };
  }

  setWaiting(waiting: boolean): void {
    if (this.waiting === waiting) return;
    this.waiting = waiting;
    this.scheduleHeartbeat();
  }

  setForeground(foreground: boolean): void {
    if (this.foreground === foreground) return;
    this.foreground = foreground;
    if (!this.online) return;
    if (foreground && this.protocol >= 3 && Date.now() - this.lastRead >= 20000) {
      this.disconnect(new Error('Host connection became idle in the background'));
      return;
    }
    this.pingAt = 0;
    if (this.protocol >= RESUME_VERSION) {
      const pace: PaceMessage = { type: 'pace', ms: foreground ? 0 : 1000 };
      void this.control(pace);
    }
    this.scheduleHeartbeat();
  }

  probe(): void {
    if (!this.online || !this.foreground || this.protocol < 3) return;
    if (this.pingAt === 0 && !this.pingSending) void this.ping(3000);
  }

  confirmPairing(matches: boolean): void {
    if (!this.pairing || !this.codeShown || this.ended !== null) {
      throw new Error('Pairing is not waiting for verification');
    }
    if (!matches) {
      this.disconnect(new Error('Pairing verification rejected'));
      return;
    }
    // Link pairing is approved on the host. pair-confirm belongs to account discovery.
    this.compared = true;
    this.finishWelcome();
  }

  async send(rawJson: string): Promise<void> {
    if (!this.online || this.channel === null || this.ended !== null) {
      throw this.ended ?? new Error('Host is not connected');
    }
    const value: unknown = JSON.parse(rawJson);
    if (objectValue(value) === null) throw new Error('A host message must be a JSON object');
    await this.channel.send({ kind: 'json', value });
  }

  disconnect(error: Error = new Error('Disconnected')): void {
    if (this.ended !== null) return;
    this.ended = error;
    this.online = false;
    clearTimeout(this.heartbeat);
    clearTimeout(this.ackTimer);
    for (const timer of this.routeTimers) clearTimeout(timer);
    this.routeTimers = [];
    this.rejectRoutes?.(error);
    this.rejectRoutes = null;
    this.reader?.end(error);
    for (const reader of this.candidates) reader.end(error);
    this.candidates.clear();
    this.rejectWelcome?.(error);
    this.rejectWelcome = null;
    this.resolveWelcome = null;
    this.callbacks.onDisconnect(error);
  }

  private async open(endpoint: PairedHost, key: X25519KeyPair, secret?: Uint8Array,
    cellularOnly: boolean = false): Promise<PairedHost> {
    if (this.started) throw new Error('Connection has already been started');
    this.started = true;
    this.pairing = secret !== undefined;
    try {
      const publicKey = decodeBase64Url(endpoint.hostKey);
      if (publicKey === null || publicKey.length !== 32) throw new Error('Invalid host public key');
      const routes: DialRoute[] = [];
      for (const address of endpoint.addresses) {
        if (cellularOnly && localAddress(address.host)) continue;
        routes.push({
          kind: 'direct', delay: 0, dial: (): Promise<FrameTransport> => this.dialer.dialDirect(address.host, address.port),
        });
      }
      const relay = endpoint.relay;
      if (relay !== undefined) {
        const urls = relay.pin === undefined ? relay.urls.slice() : [];
        if (relay.own !== undefined && relay.own.pin === undefined && !urls.includes(relay.own.url)) {
          urls.unshift(relay.own.url);
        }
        for (let index = 0; index < urls.length; index++) {
          const url = urls[index];
          routes.push({
            kind: 'relay', delay: index * 2000,
            dial: async (): Promise<FrameTransport> => {
              const token = trustedRelay(url, RELAY_URL) && this.options.getRelayToken !== undefined
                ? await this.options.getRelayToken() : null;
              if (this.ended !== null) throw this.ended;
              return this.dialer.dialRelay(url, relay.id, token);
            },
          });
        }
      }
      const noRoute = new Error(relay?.pin !== undefined
        ? 'Certificate-pinned relay requires a supported transport' : 'No reachable host routes');
      if (routes.length === 0) throw noRoute;
      const selected = await this.selectRoute(routes, key, publicKey, noRoute, secret);
      if (this.ended !== null) throw this.ended;
      const reader = selected.reader;
      const handshake = selected.handshake;
      const reached: PairedHost = {
        id: endpoint.id, hostKey: endpoint.hostKey, name: endpoint.name, platform: endpoint.platform,
        version: endpoint.version, route: selected.kind, addresses: endpoint.addresses, relay: endpoint.relay,
      };
      const channel = new EncryptedChannel(await handshake.split(), {
        write: (frame: Uint8Array): Promise<void> => reader.transport.send(frame),
        message: (message: ChannelMessage): void => this.receive(message, reached),
        end: (error: Error): void => this.disconnect(error),
      }, { compression: this.compression });
      this.channel = channel;
      const hello = buildHarmonyHello(this.options.appVersion, this.options.osVersion,
        this.pairing ? this.options.device : undefined, this.options.account);
      hello.resume = this.resume;
      await channel.send({ kind: 'json', value: hello });
      if (this.pairing) {
        const code = await linkPairingCode(handshake.handshakeHash);
        this.codeShown = true;
        this.callbacks.onVerificationCode(code);
      }
      if (this.ended !== null) throw this.ended;
      return await new Promise<PairedHost>((resolve, reject): void => {
        this.resolveWelcome = resolve;
        this.rejectWelcome = reject;
        void this.serve(reader, channel);
      });
    } catch (error) {
      const failure = error instanceof Error ? error : new Error('Host connection failed');
      this.disconnect(failure);
      throw failure;
    }
  }

  private async selectRoute(routes: DialRoute[], key: X25519KeyPair, publicKey: Uint8Array,
    noRoute: Error, secret?: Uint8Array): Promise<AuthenticatedRoute> {
    if (secret !== undefined) {
      let failure = noRoute;
      for (const route of routes) {
        try {
          const result = await this.authenticateRoute(route, key, publicKey, secret);
          this.reader = result.reader;
          return result;
        } catch (error) {
          if (this.ended !== null) throw this.ended;
          failure = error as Error;
        }
      }
      throw failure;
    }
    return new Promise<AuthenticatedRoute>((resolve, reject): void => {
      this.rejectRoutes = reject;
      let remaining = routes.length;
      let offline: Error | undefined;
      for (const route of routes) {
        const start = (): void => {
          if (this.reader !== null) return;
          if (this.ended !== null) { reject(this.ended); return; }
          this.authenticateRoute(route, key, publicKey).then((result: AuthenticatedRoute): void => {
            if (this.ended !== null || this.reader !== null) {
              result.reader.end(this.ended ?? new Error('Another route connected'));
              return;
            }
            this.reader = result.reader;
            for (const candidate of this.candidates) {
              if (candidate !== this.reader) candidate.end(new Error('Another route connected'));
            }
            this.candidates.clear();
            for (const timer of this.routeTimers) clearTimeout(timer);
            this.routeTimers = [];
            this.rejectRoutes = null;
            resolve(result);
          }).catch((error: Error): void => {
            if (error instanceof HostClosedError && error.reason === 'offline') offline = error;
            if (--remaining === 0) reject(this.ended ?? offline ?? error);
          });
        };
        if (route.delay > 0) this.routeTimers.push(setTimeout(start, route.delay));
        else start();
      }
    });
  }

  private async authenticateRoute(route: DialRoute, key: X25519KeyPair, publicKey: Uint8Array,
    secret?: Uint8Array): Promise<AuthenticatedRoute> {
    const transport = await route.dial();
    if (this.ended !== null || this.reader !== null) {
      transport.close();
      throw this.ended ?? new Error('Another route connected');
    }
    const reader = new FrameReader(transport);
    this.candidates.add(reader);
    try {
      const handshake = await NoiseHandshake.create({
        pattern: secret === undefined ? 'IK' : 'IKpsk1', role: 'initiator',
        staticKey: key, remoteStaticKey: publicKey, psk: secret,
      });
      await transport.send(await handshake.writeMessage());
      await handshake.readMessage(await reader.receive(10000));
      return { kind: route.kind, reader, handshake };
    } catch (error) {
      this.candidates.delete(reader);
      const failure = error instanceof Error ? error : new Error('Host handshake failed');
      reader.end(failure);
      throw failure;
    }
  }

  private async serve(reader: FrameReader, channel: EncryptedChannel): Promise<void> {
    try {
      while (this.ended === null) {
        // Pairing waits for the owner to compare the code at the computer, which takes as long
        // as it takes; the code itself expires after five minutes there, so the host closes first.
        const frame = await reader.receive(this.online ? undefined : this.pairing ? 300000 : 10000);
        this.lastRead = Date.now();
        this.pingAt = 0;
        this.scheduleHeartbeat();
        await channel.receive(frame);
      }
    } catch (error) {
      this.disconnect(error instanceof Error ? error : new Error('Host receive failed'));
    }
  }

  private receive(message: ChannelMessage, endpoint: PairedHost): void {
    if (message.kind !== 'json') throw new Error('Unexpected binary host message');
    const value = objectValue(message.value);
    if (value === null || typeof value.type !== 'string') throw new Error('Invalid host message');
    if (value.type === 'closing') {
      const reason = typeof value.reason === 'string' ? value.reason : 'unknown';
      this.disconnect(new HostClosedError(reason));
      return;
    }
    if (value.type === 'ping') {
      void this.control({ type: 'pong' });
      return;
    }
    if (value.type === 'pong') return;
    if (this.welcome === null) {
      this.welcome = parseHostWelcome(value, endpoint);
      this.protocol = value.protocol as number;
      const deviceId = objectValue(value.device)?.id;
      this.deviceId = typeof deviceId === 'string' ? deviceId : '';
      if (this.protocol >= RESUME_VERSION) {
        const token = value.resume;
        if (typeof token === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(token)) this.resumeToken = token;
        const request = objectValue(value.resumed)?.request;
        if (this.resume !== undefined && typeof request === 'number' && Number.isSafeInteger(request) && request >= 0) {
          this.resumedRequest = request;
          this.received = this.resume.received;
        }
      }
      this.finishWelcome();
      return;
    }
    if (!this.online) return;
    this.callbacks.onReceive(JSON.stringify(value));
    if (this.protocol >= RESUME_VERSION) {
      this.received++;
      if (++this.unacked >= 32) {
        this.acknowledge();
      } else if (this.ackTimer === undefined) {
        this.ackTimer = setTimeout((): void => this.acknowledge(), 20);
      }
    }
  }

  private finishWelcome(): void {
    if (this.ended !== null || this.welcome === null || (this.pairing && !this.compared) || this.online) return;
    this.online = true;
    this.scheduleHeartbeat();
    this.resolveWelcome?.(this.welcome);
    this.resolveWelcome = null;
    this.rejectWelcome = null;
  }

  private scheduleHeartbeat(): void {
    if (this.pingAt !== 0 || this.pingSending) return;
    clearTimeout(this.heartbeat);
    if (!this.online || !this.foreground || this.protocol < 3) return;
    const idle = this.waiting ? 2000 : 10000;
    this.heartbeat = setTimeout((): void => { void this.ping(this.waiting ? 3000 : 5000); },
      Math.max(0, this.lastRead + idle - Date.now()));
  }

  private async ping(timeout: number): Promise<void> {
    clearTimeout(this.heartbeat);
    this.pingSending = true;
    this.pingAt = Date.now();
    try {
      await this.control({ type: 'ping' });
    } finally {
      this.pingSending = false;
    }
    if (!this.online || !this.foreground) return;
    if (this.pingAt === 0) {
      this.scheduleHeartbeat();
      return;
    }
    this.pingAt = Date.now();
    this.heartbeat = setTimeout((): void => this.disconnect(new Error('Host heartbeat timed out')), timeout);
  }

  private async control(value: object): Promise<void> {
    try {
      await this.channel?.send({ kind: 'json', value }, { priority: 'high' });
    } catch (error) {
      this.disconnect(error instanceof Error ? error : new Error('Host send failed'));
    }
  }

  private acknowledge(): void {
    clearTimeout(this.ackTimer);
    this.ackTimer = undefined;
    this.unacked = 0;
    const ack: AckMessage = { type: 'ack', received: this.received };
    void this.control(ack);
  }
}
