import { decodeBase64Url, encodeBase64Url } from '../crypto/BaseEncoding';
import { NoiseHandshake } from '../crypto/Noise';
import type { X25519KeyPair } from '../crypto/Primitives';
import { EncryptedChannel, MAX_CHANNEL_BYTES } from './Channel';
import { findStreamPlaceholders, HostDownloads } from './HostDownloads';
import type { ChannelCompression, ChannelMessage } from './Channel';
import { linkPairingCode } from './Pairing';
import type { PairingPayload } from './Pairing';
import {
  ACCOUNT_ATTACH_FEATURE, buildHarmonyHello, BYTES_FEATURE, LOAD_FEATURE, MAX_UPLOAD_BYTES, MIN_PROTOCOL_VERSION,
  PROTOCOL_VERSION, PUSH_FEATURE, RESUME_VERSION, SESSION_LIST_DELTA_FEATURE, STANDBY_FEATURE,
} from './ProtocolTypes';
import type {
  AckMessage, DeviceDescriptor, DirectAddress, HostRelay, HostRelayRoutePreference, PaceMessage, ResumeRequest,
} from './ProtocolTypes';
import { parseHostRelayRoutePreference } from './ProtocolTypes';
import { isOwnRelay, parseHostRelay, RELAY_STAGGER_MS, RELAY_URL, relayOriginsForHost, trustedRelay } from './Relay';
import { dialRelays, HostClosedError, RelayDialCancelledError } from './RelayDial';
import type { RelayAttempt, RelayEndpoint } from './RelayDial';
import { ownRelayEndpoint } from './RelayRegions';
import { CancelController } from '../transport/Transport';
import type { CancelSignal, FrameTransport, TransportDialer } from '../transport/Transport';

export { HostClosedError } from './RelayDial';

export interface ResolveRelayOptions {
  includeOfficial: boolean;
  excluding?: string;
  lastRelay?: string;
  hostId?: string;
  routePreference?: HostRelayRoutePreference;
}

export interface PrepareRelayOptions {
  excluding?: string;
  excludeOrigins?: Set<string>;
  timeoutMs: number;
  /** Only dial targets matching the active manual preference (prevents faster unrequested relays
   * from staggering in at 2s and cancelling an explicit switch to a slower node). */
  preferredOnly?: boolean;
  /** Host-scoped preferred origin to target when `preferredOnly` is set. */
  preferredOrigin?: string;
}

export interface PairedHost {
  id: string;
  hostKey: string;
  name: string;
  platform: string;
  version: string;
  route: 'direct' | 'relay';
  addresses: DirectAddress[];
  relay?: HostRelay;
  /** The account id the host's welcome named, when it is signed in to one. */
  account?: string;
  /** The relay origin the last connection went through, when it did. */
  lastRelay?: string;
  /** Whether the relay origin of the last connection was owner-hosted (`sendsToken === false`). */
  lastRelayOwn?: boolean;
  /** Per-host relay route preference (`auto` | `own` | `official`), defaulting to `auto`. */
  relayPreference?: HostRelayRoutePreference;
}

export interface LiveHostOptions {
  appVersion: string;
  osVersion: string;
  device: DeviceDescriptor;
  account?: string;
  /** A relay token for the account's relays; `refused` forces a fresh one after a 4403. */
  getRelayToken?: (refused?: string) => Promise<string | null>;
  /** Legacy account credentials are accepted only by the fixed main relay. */
  getMainRelayToken?: (refused?: string) => Promise<string | null>;
  /** Reads the current account for each hello, including after sign-out. */
  getAccount?: () => string | undefined;
  /** The relay endpoints to dial for a host in the order to try them, replacing the
   * welcome's url order; absent keeps the previous behavior. */
  resolveRelayEndpoints?: (relay: HostRelay) => string[];
  /** Whether a manual relay preference is active, and which endpoint matches it. */
  hasRelayPreference?: () => boolean;
  matchesRelayPreference?: (origin: string, relay: HostRelay) => boolean;
  /** Host-scoped preferred relay origin, or null when global preference does not apply to this host. */
  getPreferredRelayOrigin?: (relay: HostRelay, hostId: string, routePreference?: HostRelayRoutePreference) => string | null;
  /** Official pins from a verified region list, never from host metadata or pairing codes. */
  getRelayPin?: (origin: string) => string | null;
  /** Unified relay token lookup (iOS RelayRegionService.token): checks features and obtains
   * a scoped relay token before resolving endpoints. */
  prepareRelayToken?: (refused?: string) => Promise<string | null>;
  /** Resolves ranked RelayEndpoints (origin, pin, sendsToken) after token preparation. */
  resolveRelayTargets?: (relay: HostRelay, options: ResolveRelayOptions) => RelayEndpoint[];
  /** Whether official Kettu relays may be dialed (signed in and relay enabled). */
  isOfficialRelayAllowed?: () => boolean;
  /** Reports each official relay dial attempt outcome (iOS RelayRegionService.dialed). */
  onRelayAttempted?: (origin: string, attempt: RelayAttempt) => void;
  /** A relay region reports it drains: the session should move off it. `official` is false for own relays. */
  onRelayDrain?: (origin: string, official?: boolean) => void;
  /** Extra channel features this client implements, appended to the hello's feature list
   * (e.g. `relay-regions`). Declare only features whose messages are both parsed and used. */
  features?: string[];
}

export interface LiveHostCallbacks {
  onReceive: (rawJson: string) => void;
  onDisconnect: (error: Error) => void;
  onVerificationCode: (code: string) => void;
  onRoundTrip?: (ms: number) => void;
}

interface ConnectionOptions {
  resume?: ResumeRequest;
  nextUploadStream?: number;
  cellularOnly: boolean;
  standby?: 'keep' | 'join';
  holdMessages?: boolean;
  attemptTimeoutMs?: number;
}

interface HostUpload {
  request: number;
  cancelled: boolean;
}

export class HostUploadError extends Error {}

export interface HostRoute {
  key: string;
  kind: 'direct' | 'relay';
  address?: DirectAddress;
  delay: number;
  /** The relay origin the route dials, for `lastRelay` of the host it reaches. */
  origin?: string;
  /** Whether this relay route sends a Kettu account/relay token (false for own/pinned host relays). */
  sendsToken?: boolean;
  dial(signal?: CancelSignal, timeoutMs?: number): Promise<FrameTransport>;
}

interface AuthenticatedRoute {
  key: string;
  rtt: number;
  kind: 'direct' | 'relay';
  address?: DirectAddress;
  /** The relay origin of a relay route, undefined for a direct one. */
  origin?: string;
  /** Whether this relay route sends a Kettu account/relay token (`false` for owner-hosted relays). */
  sendsToken?: boolean;
  reader: FrameReader;
  handshake: NoiseHandshake;
}

interface JoinedRoute {
  route: HostRoute;
  transport: FrameTransport;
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

export function parseHostAddresses(value: unknown): DirectAddress[] {
  const addresses: DirectAddress[] = [];
  if (!Array.isArray(value)) return addresses;
  for (const raw of value.slice(0, 64)) {
    const address = objectValue(raw);
    if (address !== null && typeof address.host === 'string' &&
      /^[A-Za-z0-9.:_-]{1,253}$/.test(address.host) && typeof address.port === 'number' &&
      Number.isInteger(address.port) && address.port > 0 && address.port <= 65535) {
      addresses.push({ host: address.host, port: address.port });
    }
  }
  return addresses;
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
  const addresses = parseHostAddresses(message.addresses);
  const relay = parseHostRelay(message.relay) ?? endpoint.relay;
  const out: PairedHost = {
    id: endpoint.id, hostKey: endpoint.hostKey,
    name: host.name, platform: host.platform, version: host.version,
    addresses: addresses.length > 0 ? addresses : endpoint.addresses,
    relay, route: endpoint.route,
  };
  if (typeof message.account === 'string' && message.account.length > 0) {
    out.account = message.account;
  }
  if (endpoint.lastRelay !== undefined) {
    out.lastRelay = endpoint.lastRelay;
  }
  if (endpoint.lastRelayOwn !== undefined) {
    out.lastRelayOwn = endpoint.lastRelayOwn;
  }
  const routePreference = parseHostRelayRoutePreference(endpoint.relayPreference);
  if (routePreference !== 'auto') {
    out.relayPreference = routePreference;
  }
  return out;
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
  private dialCancel: CancelController = new CancelController();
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
  private bytesSupported: boolean = false;
  private terminalPermitted: boolean = false;
  private pushPermitted: boolean = false;
  private accountAttachPermitted: boolean = false;
  private loadPermitted: boolean = false;
  private sessionListDeltaPermitted: boolean = false;
  private hostFeatures: string[] = [];
  private nextStream: number = 1;
  private uploads: Map<number, HostUpload> = new Map();
  private uploading: number = 0;
  private downloads: HostDownloads;
  private prepared: AuthenticatedRoute | null = null;
  private endpoint: PairedHost | null = null;
  private held: boolean = false;
  private heldMessage: ChannelMessage | null = null;
  private resumeRead: (() => void) | null = null;
  private holdAfterWelcome: boolean = false;
  private aside: boolean = false;
  private standing: boolean = false;
  private promoting: boolean = false;
  private standbySupported: boolean = false;
  pathKey: string = '';
  address: DirectAddress | undefined;
  origin: string | undefined;
  private routeKind: 'direct' | 'relay' | undefined;
  private routeSendsToken: boolean | undefined;
  roundTrip: number = 0;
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
    this.downloads = new HostDownloads(
      (raw: string): void => this.callbacks.onReceive(raw),
      (stream: number): void => { void this.control({ type: 'stream.cancel', stream }); },
      compression,
    );
  }

  pair(payload: PairingPayload, key: X25519KeyPair): Promise<PairedHost> {
    const hostKey = encodeBase64Url(payload.hostKey);
    const endpoint: PairedHost = {
      id: hostKey, hostKey, name: '', platform: '', version: '', route: 'direct',
      addresses: payload.addresses, relay: payload.relay,
    };
    const baseRelayCount = (payload.relay?.urls.length ?? 0) + (payload.relay?.own === undefined ? 0 : 1);
    const relayCount = payload.relay !== undefined && this.options.resolveRelayTargets !== undefined
      ? Math.min(8, Math.max(baseRelayCount + 3, 4))
      : baseRelayCount;
    const attemptTimeoutMs = 10000 + Math.max(0, relayCount - 1) * RELAY_STAGGER_MS;
    return this.open(endpoint, key, payload.secret, false, attemptTimeoutMs);
  }

  connect(host: PairedHost, key: X25519KeyPair, options?: ConnectionOptions): Promise<PairedHost> {
    this.resume = options?.resume;
    this.nextStream = options?.nextUploadStream ?? 1;
    this.holdAfterWelcome = options?.holdMessages ?? false;
    return this.open(host, key, undefined, options?.cellularOnly ?? false, options?.attemptTimeoutMs ?? 10000);
  }

  get carriesBytes(): boolean {
    return this.online && this.bytesSupported;
  }

  get terminalAllowed(): boolean {
    return this.online && this.terminalPermitted;
  }

  get pushSupported(): boolean {
    return this.online && this.pushPermitted;
  }

  get accountAttachSupported(): boolean {
    return this.online && this.accountAttachPermitted;
  }

  get loadSupported(): boolean {
    return this.online && this.loadPermitted;
  }

  get sessionListDeltaSupported(): boolean {
    return this.online && this.sessionListDeltaPermitted;
  }

  get welcomeFeatures(): string[] {
    return this.online ? this.hostFeatures.slice() : [];
  }

  get nextUploadStream(): number {
    // Resuming keeps the host's last opened stream ID.
    return this.nextStream;
  }

  get resumeCursor(): ResumeRequest | undefined {
    return this.resumeToken === undefined ? undefined : { token: this.resumeToken, received: this.received };
  }

  get supportsStandby(): boolean { return this.standbySupported; }
  get isStandby(): boolean { return this.standing && this.ended === null; }
  get isOwnRelay(): boolean { return this.routeKind === 'relay' && this.routeSendsToken === false; }
  get failure(): Error | null { return this.ended; }

  /** Freeze the delivery cursor before a resume hello can move the host's outbox. */
  hold(): void {
    this.held = true;
    clearTimeout(this.heartbeat);
    clearTimeout(this.ackTimer);
    this.ackTimer = undefined;
  }

  release(): void {
    this.held = false;
    const message = this.heldMessage;
    this.heldMessage = null;
    if (message !== null && this.endpoint !== null && this.ended === null) {
      void this.receive(message, this.endpoint);
    }
    this.resumeRead?.();
    this.resumeRead = null;
    this.pingAt = 0;
    this.scheduleHeartbeat();
  }

  finishDownloads(): void { this.downloads.close(); }

  keepAsStandby(): void {
    this.aside = true;
    this.standing = false;
    this.uploads.clear();
    this.release();
  }

  async promote(resume: ResumeRequest, nextUploadStream: number): Promise<PairedHost> {
    if (this.ended !== null) throw this.ended;
    this.resume = resume;
    this.nextStream = nextUploadStream;
    this.resumedRequest = undefined;
    this.welcome = null;
    this.online = false;
    this.aside = false;
    this.standing = false;
    this.promoting = true;
    this.holdAfterWelcome = true;
    const ready = this.waitForWelcome();
    this.release();
    void this.control({ type: 'standby.promote', received: resume.received });
    return ready;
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

  async send(rawJson: string, upload?: Uint8Array): Promise<void> {
    if (!this.online || this.channel === null || this.ended !== null) {
      throw this.ended ?? new Error('Host is not connected');
    }
    const value = objectValue(JSON.parse(rawJson));
    if (value === null) throw new Error('A host message must be a JSON object');
    if (upload === undefined) {
      await this.channel.send({ kind: 'json', value });
      return;
    }
    const params = objectValue(value.params);
    const source = objectValue(params?.source);
    const isAttachmentUpload = value.method === 'attachments.add' && source !== null && source.bytes === null;
    const isBotSpaceUpload = value.method === 'bots.spaceAdd' && params !== null && params.bytes === null;
    if (value.type !== 'request' || typeof value.id !== 'number' || !Number.isSafeInteger(value.id) ||
      value.id <= 0 || (!isAttachmentUpload && !isBotSpaceUpload)) {
      throw new HostUploadError(
        'An upload requires attachments.add with source.bytes set to null, or bots.spaceAdd with params.bytes set to null',
      );
    }
    if (!this.carriesBytes) throw new HostUploadError('Host does not support byte uploads');
    if (upload.length > MAX_UPLOAD_BYTES) throw new HostUploadError('An upload is at most 20 MiB');
    if (!Number.isInteger(this.nextStream) || this.nextStream < 1 || this.nextStream > 0xffffffff ||
      this.nextStream % 2 !== 1) throw new HostUploadError('Upload stream IDs exhausted');
    const stream = this.nextStream;
    this.nextStream += 2;
    if (isAttachmentUpload && source !== null) {
      source.bytes = { $stream: stream };
    } else if (isBotSpaceUpload && params !== null) {
      params.bytes = { $stream: stream };
    }
    const pending: HostUpload = { request: value.id, cancelled: false };
    this.uploads.set(stream, pending);
    this.uploading++;
    this.scheduleHeartbeat();
    try {
      await this.channel.send({ kind: 'json', value: { type: 'stream.open', stream, size: upload.length } });
      for (let offset = 0; offset < upload.length; offset += MAX_CHANNEL_BYTES) {
        if (!this.uploadActive(pending)) return;
        await this.channel.send({ kind: 'bytes', stream, data: upload.subarray(offset, offset + MAX_CHANNEL_BYTES) });
      }
      if (!this.uploadActive(pending)) return;
      await this.channel.send({ kind: 'json', value: { type: 'stream.end', stream } });
      if (!this.uploadActive(pending)) return;
      await this.channel.send({ kind: 'json', value });
    } catch (error) {
      if (this.uploads.delete(stream) && this.ended === null) {
        await this.control({ type: 'stream.cancel', stream });
      }
      throw error;
    } finally {
      this.uploading--;
      this.scheduleHeartbeat();
    }
  }

  private uploadActive(upload: HostUpload): boolean {
    if (this.ended !== null) throw this.ended;
    return !upload.cancelled;
  }

  disconnect(error: Error = new Error('Disconnected')): void {
    if (this.ended !== null) return;
    this.ended = error;
    this.release();
    this.online = false;
    this.downloads.close();
    this.uploads.clear();
    clearTimeout(this.heartbeat);
    clearTimeout(this.ackTimer);
    for (const timer of this.routeTimers) clearTimeout(timer);
    this.routeTimers = [];
    this.dialCancel.abort();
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

  routes(endpoint: PairedHost, cellularOnly: boolean): HostRoute[] {
      const routes: HostRoute[] = [];
      for (const address of endpoint.addresses) {
        if (cellularOnly && localAddress(address.host)) continue;
        routes.push({
          key: `direct ${address.host}:${address.port}`, address,
          kind: 'direct', delay: 0,
          dial: (signal?: CancelSignal, timeoutMs?: number): Promise<FrameTransport> =>
            this.dialer.dialDirect(address.host, address.port,
              signal !== undefined || timeoutMs !== undefined ? { signal, timeoutMs } : undefined),
        });
      }
      const relay = endpoint.relay;
      if (relay !== undefined) {
        const official = (url: string): boolean => trustedRelay(url, RELAY_URL) ||
          (this.options.getRelayPin?.(url) ?? null) !== null;
        const officialAllowed = this.options.isOfficialRelayAllowed !== undefined
          ? this.options.isOfficialRelayAllowed() : true;
        const own = ownRelayEndpoint(relay, RELAY_URL);
        let urls: string[] = [];
        if (relay.pin !== undefined && relay.own === undefined) {
          urls = relay.urls.slice(0, 1);
        } else if (this.options.resolveRelayEndpoints !== undefined) {
          urls = this.options.resolveRelayEndpoints(relay).filter((url: string) =>
            (officialAllowed && official(url)) || url === own?.url);
        } else {
          urls = officialAllowed
            ? relay.urls.slice()
            : relay.urls.filter((url: string): boolean => !official(url));
          if (endpoint.lastRelay !== undefined) {
            const lastIdx = urls.indexOf(endpoint.lastRelay);
            if (lastIdx > 0) {
              urls.splice(lastIdx, 1);
              urls.unshift(endpoint.lastRelay);
            }
          }
        }
        if (own !== null && !urls.includes(own.url)) urls.push(own.url);
        if (own !== null) {
          const ownIdx = urls.indexOf(own.url);
          if (endpoint.relayPreference === 'own' && ownIdx > 0) {
            urls.splice(ownIdx, 1);
            urls.unshift(own.url);
          } else if (endpoint.relayPreference === 'official' && ownIdx >= 0 && ownIdx < urls.length - 1) {
            urls.splice(ownIdx, 1);
            urls.push(own.url);
          }
        }
        for (let index = 0; index < urls.length; index++) {
          const url = urls[index];
          const pin = url === own?.url ? own.pin : url === relay.urls[0] ? relay.pin : undefined;
          const takes = url !== own?.url && pin === undefined && official(url);
          routes.push({
            key: `relay ${url}`,
            kind: 'relay', delay: index * RELAY_STAGGER_MS, origin: url, sendsToken: takes,
            dial: async (signal?: CancelSignal, timeoutMs?: number): Promise<FrameTransport> => {
              const getToken = url === RELAY_URL
                ? this.options.getMainRelayToken ?? this.options.getRelayToken : this.options.getRelayToken;
              // A host-provided endpoint or pin never grants access to account credentials.
              let token = takes && getToken !== undefined
                ? await (getToken as (refused?: string) => Promise<string | null>)() : null;
              if (this.ended !== null) throw this.ended;
              if (signal?.aborted) throw new RelayDialCancelledError();
              const dialOpts = signal !== undefined || timeoutMs !== undefined ? { signal, timeoutMs } : undefined;
              try {
                return await this.dialer.dialRelay(url, relay.id, token,
                  (origin: string): void => this.options.onRelayDrain?.(origin, takes), pin, dialOpts);
              } catch (error) {
                // An official relay that refused the token as forbidden or unauthorized gets one retry with a fresh one.
                if (!(error instanceof HostClosedError) ||
                  (error.reason !== 'forbidden' && error.reason !== 'unauthorized') ||
                  !takes || token === null || getToken === undefined) {
                  throw error;
                }
                const fresh = await getToken(token);
                if (fresh === null || fresh === token) throw error;
                if (this.ended !== null) throw this.ended;
                if (signal?.aborted) throw new RelayDialCancelledError();
                return this.dialer.dialRelay(url, relay.id, fresh,
                  (origin: string): void => this.options.onRelayDrain?.(origin, takes), pin, dialOpts);
              }
            },
          });
        }
      }
      return routes;
  }

  /** Authenticate a candidate without a hello, leaving the current session at its host. */
  async prepare(endpoint: PairedHost, key: X25519KeyPair, routes: HostRoute[]): Promise<void> {
    if (this.started) throw new Error('Connection has already been started');
    this.started = true;
    const publicKey = decodeBase64Url(endpoint.hostKey);
    if (publicKey === null || publicKey.length !== 32) throw new Error('Invalid host public key');
    const joined = routes.length > 1 ? await this.dialLegacyRelays(routes, 10000, this.dialCancel.signal) : undefined;
    const selected = await this.authenticateRoute(joined?.route ?? routes[0], key, publicKey, undefined, joined?.transport);
    this.prepared = selected;
    this.reader = selected.reader;
    this.endpoint = endpoint;
    this.pathKey = selected.key;
    this.address = selected.address;
    this.origin = selected.origin;
    this.routeKind = selected.kind;
    this.routeSendsToken = selected.sendsToken;
    this.roundTrip = selected.rtt;
  }

  /** Async relay-only probe matching iOS RemoteChannel.relayRoute(): fetches token first, resolves
   * ranked endpoints after, staggers via dialRelays, and runs one Noise handshake on the winner. */
  async prepareRelay(endpoint: PairedHost, key: X25519KeyPair, options: PrepareRelayOptions): Promise<boolean> {
    if (this.started) throw new Error('Connection has already been started');
    this.started = true;
    const publicKey = decodeBase64Url(endpoint.hostKey);
    if (publicKey === null || publicKey.length !== 32) throw new Error('Invalid host public key');
    const joined = await this.openRelayTransport(endpoint, options, this.dialCancel.signal);
    if (joined === null) {
      return false;
    }
    const selected = await this.authenticateRoute(joined.route, key, publicKey, undefined, joined.transport);
    this.prepared = selected;
    this.reader = selected.reader;
    this.endpoint = endpoint;
    this.pathKey = selected.key;
    this.address = selected.address;
    this.origin = selected.origin;
    this.routeKind = selected.kind;
    this.routeSendsToken = selected.sendsToken;
    this.roundTrip = selected.rtt;
    return true;
  }

  /** Replicates iOS RemoteChannel.relayRoute(): prepares token BEFORE resolving ranked endpoints,
   * dials via dialRelays with 2s stagger + immediate failover + cancel, and refreshes once on 4403. */
  private async openRelayTransport(
    endpoint: PairedHost,
    options: PrepareRelayOptions,
    signal: CancelSignal,
  ): Promise<JoinedRoute | null> {
    const relay = endpoint.relay;
    if (relay === undefined) {
      return null;
    }
    const excluded = (origin: string): boolean =>
      origin === options.excluding || (options.excludeOrigins !== undefined && options.excludeOrigins.has(origin));
    const isOfficialOrigin = (origin: string): boolean =>
      trustedRelay(origin, RELAY_URL) || (this.options.getRelayPin?.(origin) ?? null) !== null;
    const own = ownRelayEndpoint(relay, RELAY_URL);

    // iOS-aligned path: async token acquisition before resolving ranked targets.
    if (this.options.prepareRelayToken !== undefined || this.options.resolveRelayTargets !== undefined) {
      const ownOnly = isOwnRelay(relay, RELAY_URL) || (relay.pin !== undefined && relay.own === undefined);
      const hasOfficial = !ownOnly &&
        (this.options.isOfficialRelayAllowed !== undefined ? this.options.isOfficialRelayAllowed() : true);
      const ownAvailable = own !== null && !excluded(own.url);
      if (!hasOfficial && !ownAvailable) {
        return null;
      }
      const fetchToken = this.options.prepareRelayToken ?? this.options.getMainRelayToken ?? this.options.getRelayToken;
      let token: string | null = hasOfficial && fetchToken !== undefined ? await fetchToken() : null;
      if (this.ended !== null) throw this.ended;
      if (signal.aborted) throw new RelayDialCancelledError();

      const allowOfficial = hasOfficial && token !== null;
      if (hasOfficial && !allowOfficial && !ownAvailable) {
        throw new Error('Signed out of Kettu account');
      }

      const buildTargets = (includeOfficial: boolean): RelayEndpoint[] => {
        const out: RelayEndpoint[] = [];
        if (this.options.resolveRelayTargets !== undefined) {
          const raw = this.options.resolveRelayTargets(relay, {
            includeOfficial,
            excluding: options.excluding,
            lastRelay: endpoint.lastRelay,
            hostId: endpoint.id,
            routePreference: endpoint.relayPreference,
          });
          for (let i = 0; i < raw.length; i++) {
            const item = raw[i];
            if (excluded(item.origin)) continue;
            if (own !== null && item.origin === own.url) {
              if (!out.some((e: RelayEndpoint): boolean => e.origin === item.origin)) {
                out.push({ origin: item.origin, pin: own.pin ?? null, sendsToken: false });
              }
              continue;
            }
            if (item.sendsToken && includeOfficial && isOfficialOrigin(item.origin)) {
              if (!out.some((e: RelayEndpoint): boolean => e.origin === item.origin)) {
                const verifiedPin = this.options.getRelayPin?.(item.origin) ?? null;
                out.push({ origin: item.origin, pin: verifiedPin, sendsToken: true });
              }
            }
          }
        } else {
          const officialUrls = includeOfficial ? relayOriginsForHost(relay, RELAY_URL, endpoint.lastRelay) : [];
          if (endpoint.relayPreference === 'own' && own !== null && !excluded(own.url)) {
            out.push({ origin: own.url, pin: own.pin ?? null, sendsToken: false });
          }
          for (let i = 0; i < officialUrls.length; i++) {
            const origin = officialUrls[i];
            if (!excluded(origin) && !out.some((e: RelayEndpoint): boolean => e.origin === origin)) {
              out.push({ origin, pin: null, sendsToken: true });
            }
          }
          if (own !== null && !excluded(own.url) && !out.some((e: RelayEndpoint): boolean => e.origin === own.url)) {
            out.push({ origin: own.url, pin: own.pin ?? null, sendsToken: false });
          }
        }
        return out;
      };

      const filterPreferred = (list: RelayEndpoint[]): RelayEndpoint[] => {
        if (options.preferredOnly !== true) {
          return list;
        }
        if (options.preferredOrigin !== undefined) {
          const wanted = options.preferredOrigin;
          return list.filter((ep: RelayEndpoint): boolean => ep.origin === wanted);
        }
        if (this.options.matchesRelayPreference !== undefined) {
          const matchPref = this.options.matchesRelayPreference;
          return list.filter((ep: RelayEndpoint): boolean => matchPref(ep.origin, relay));
        }
        return list;
      };

      let targets = filterPreferred(buildTargets(allowOfficial));
      if (targets.length === 0) {
        return null;
      }

      const runDial = (list: RelayEndpoint[], currentToken: string | null) =>
        dialRelays({
          endpoints: list,
          timeoutMs: options.timeoutMs,
          staggerMs: RELAY_STAGGER_MS,
          signal,
          open: (target: RelayEndpoint, attemptSignal: CancelSignal): Promise<FrameTransport> =>
            this.dialer.dialRelay(
              target.origin,
              relay.id,
              target.sendsToken ? currentToken : null,
              (origin: string): void => this.options.onRelayDrain?.(origin, target.sendsToken),
              target.sendsToken ? undefined : (target.pin ?? undefined),
              {
                timeoutMs: options.timeoutMs,
                signal: attemptSignal,
                officialPin: target.sendsToken ? (target.pin ?? undefined) : undefined,
              },
            ),
          attempted: (origin: string, attempt: RelayAttempt, target: RelayEndpoint): void => {
            if (target.sendsToken) {
              this.options.onRelayAttempted?.(origin, attempt);
            }
          },
        });

      let result = await runDial(targets, token);
      // Refresh the relay token once on a 4401 (unauthorized) or 4403 (forbidden) refusal from an official endpoint.
      if ((result.kind === 'forbidden' || result.kind === 'unauthorized') &&
        targets.some((ep: RelayEndpoint): boolean => ep.sendsToken) &&
        token !== null && fetchToken !== undefined) {
        const fresh = await fetchToken(token);
        if (this.ended !== null) throw this.ended;
        if (signal.aborted) throw new RelayDialCancelledError();
        if (fresh !== null && fresh !== token) {
          token = fresh;
          targets = filterPreferred(buildTargets(true));
          if (targets.length > 0) {
            result = await runDial(targets, fresh);
          }
        }
      }
      if (result.kind === 'joined') {
        const joinedTransport = result.transport;
        const route: HostRoute = {
          key: `relay ${result.relay}`,
          kind: 'relay',
          delay: 0,
          origin: result.relay,
          sendsToken: result.endpoint.sendsToken,
          dial: (): Promise<FrameTransport> => Promise.resolve(joinedTransport),
        };
        return { route, transport: joinedTransport };
      }
      if (result.kind === 'offline') throw new HostClosedError('offline');
      if (result.kind === 'forbidden') {
        throw new HostClosedError(targets.some((ep: RelayEndpoint): boolean => ep.sendsToken) ? 'forbidden' : 'unauthorized');
      }
      if (result.kind === 'unauthorized') throw new HostClosedError('unauthorized');
      if (result.kind === 'refused') throw new HostClosedError(result.reason);
      throw new Error('Relay unreachable');
    }

    // Legacy compatibility path (used when tests provide resolveRelayEndpoints / getRelayToken only).
    let relayRoutes = this.routes(endpoint, false).filter((route: HostRoute): boolean =>
      route.kind === 'relay' && !excluded(route.origin ?? ''));
    if (options.preferredOnly === true) {
      if (options.preferredOrigin !== undefined) {
        const wanted = options.preferredOrigin;
        relayRoutes = relayRoutes.filter((route: HostRoute): boolean => route.origin === wanted);
      } else if (this.options.matchesRelayPreference !== undefined) {
        const matchPref = this.options.matchesRelayPreference;
        relayRoutes = relayRoutes.filter((route: HostRoute): boolean =>
          route.origin !== undefined && matchPref(route.origin, relay));
      }
    }
    if (relayRoutes.length === 0) {
      return null;
    }
    return this.dialLegacyRelays(relayRoutes, options.timeoutMs, signal);
  }

  /** Staggered relay dial over legacy HostRoute[] (immediate failover on error, 2s stagger on pending). */
  private async dialLegacyRelays(
    routes: HostRoute[],
    timeoutMs: number,
    signal: CancelSignal,
  ): Promise<JoinedRoute> {
    const byOrigin: Map<string, HostRoute> = new Map();
    const endpoints: RelayEndpoint[] = [];
    for (let i = 0; i < routes.length; i++) {
      const route = routes[i];
      const origin = route.origin ?? route.key;
      if (byOrigin.has(origin)) continue;
      byOrigin.set(origin, route);
      endpoints.push({ origin, pin: null, sendsToken: route.sendsToken === true });
    }
    const result = await dialRelays({
      endpoints,
      timeoutMs,
      staggerMs: RELAY_STAGGER_MS,
      signal,
      open: (endpoint: RelayEndpoint, attemptSignal: CancelSignal): Promise<FrameTransport> => {
        const route = byOrigin.get(endpoint.origin);
        if (route === undefined) return Promise.reject(new Error('Unknown relay route'));
        return route.dial(attemptSignal, timeoutMs);
      },
      attempted: (origin: string, attempt: RelayAttempt, endpoint: RelayEndpoint): void => {
        if (endpoint.sendsToken) {
          this.options.onRelayAttempted?.(origin, attempt);
        }
      },
    });
    if (result.kind === 'joined') {
      const route = byOrigin.get(result.relay) as HostRoute;
      return { route, transport: result.transport };
    }
    if (result.kind === 'offline') throw new HostClosedError('offline');
    if (result.kind === 'forbidden') throw new HostClosedError('forbidden');
    if (result.kind === 'unauthorized') throw new HostClosedError('unauthorized');
    if (result.kind === 'refused') throw new HostClosedError(result.reason);
    throw new Error('Relay unreachable');
  }

  async connectPrepared(options: ConnectionOptions): Promise<PairedHost> {
    if (this.prepared === null || this.endpoint === null) throw new Error('Path is not prepared');
    this.resume = options.resume;
    this.nextStream = options.nextUploadStream ?? 1;
    this.holdAfterWelcome = options.holdMessages ?? false;
    this.aside = options.standby === 'join';
    return this.greet(this.endpoint, this.prepared, options.standby);
  }

  private async open(endpoint: PairedHost, key: X25519KeyPair, secret?: Uint8Array,
    cellularOnly: boolean = false, attemptTimeoutMs: number = 10000): Promise<PairedHost> {
    if (this.started) throw new Error('Connection has already been started');
    this.started = true;
    this.pairing = secret !== undefined;
    try {
      const publicKey = decodeBase64Url(endpoint.hostKey);
      if (publicKey === null || publicKey.length !== 32) throw new Error('Invalid host public key');
      const directRoutes = this.routes(endpoint, cellularOnly).filter((route: HostRoute): boolean => route.kind === 'direct');
      const hasRelay = endpoint.relay !== undefined;
      const noRoute = new Error('No reachable host routes');
      if (directRoutes.length === 0 && !hasRelay) throw noRoute;
      const selected = await this.selectRoute(endpoint, directRoutes, hasRelay, key, publicKey, noRoute,
        attemptTimeoutMs, secret);
      return await this.greet(endpoint, selected);
    } catch (error) {
      const failure = error instanceof Error ? error : new Error('Host connection failed');
      this.disconnect(failure);
      throw failure;
    }
  }

  private async greet(endpoint: PairedHost, selected: AuthenticatedRoute,
    standby?: 'keep' | 'join'): Promise<PairedHost> {
    try {
      if (this.ended !== null) throw this.ended;
      this.pathKey = selected.key;
      this.address = selected.address;
      this.origin = selected.origin;
      this.routeKind = selected.kind;
      this.routeSendsToken = selected.sendsToken;
      this.roundTrip = selected.rtt;
      const reader = selected.reader;
      const handshake = selected.handshake;
      const reached: PairedHost = {
        id: endpoint.id, hostKey: endpoint.hostKey, name: endpoint.name, platform: endpoint.platform,
        version: endpoint.version, route: selected.kind, addresses: endpoint.addresses, relay: endpoint.relay,
      };
      if (selected.kind === 'relay' && selected.origin !== undefined) {
        reached.lastRelay = selected.origin;
        reached.lastRelayOwn = selected.sendsToken === false;
      }
      if (endpoint.relayPreference !== undefined && endpoint.relayPreference !== 'auto') {
        reached.relayPreference = endpoint.relayPreference;
      }
      this.endpoint = reached;
      const channel = new EncryptedChannel(await handshake.split(), {
        write: (frame: Uint8Array): Promise<void> => {
          if (this.ended !== null) return Promise.reject(this.ended);
          return reader.transport.send(frame);
        },
        message: (message: ChannelMessage): void | Promise<void> => this.receive(message, reached),
        end: (error: Error): void => this.disconnect(error),
      }, { compression: this.compression });
      this.channel = channel;
      const account = this.options.getAccount === undefined ? this.options.account : this.options.getAccount();
      const hello = buildHarmonyHello(this.options.appVersion, this.options.osVersion,
        this.pairing ? this.options.device : undefined, account, this.options.features);
      if (this.resume !== undefined) {
        hello.resume = this.resume;
        if (standby !== undefined) {
          hello.standby = standby;
        }
      }
      const code = this.pairing ? await linkPairingCode(handshake.handshakeHash) : null;
      if (this.ended !== null) throw this.ended;
      const ready = this.waitForWelcome();
      void this.serve(reader, channel);
      void channel.send({ kind: 'json', value: hello }).then((): void => {
        if (code !== null && this.ended === null) {
          this.codeShown = true;
          this.callbacks.onVerificationCode(code);
        }
      }).catch((error: Error): void => this.disconnect(error));
      return await ready;
    } catch (error) {
      const failure = error instanceof Error ? error : new Error('Host connection failed');
      this.disconnect(failure);
      throw failure;
    }
  }

  private waitForWelcome(): Promise<PairedHost> {
    return new Promise<PairedHost>((resolve, reject): void => {
      const timer = setTimeout((): void => this.disconnect(new Error('Host response timed out')),
        this.pairing ? 300000 : 10000);
      this.resolveWelcome = (host: PairedHost): void => { clearTimeout(timer); resolve(host); };
      this.rejectWelcome = (error: Error): void => { clearTimeout(timer); reject(error); };
    });
  }

  /** Races all direct LAN addresses in parallel against one staggered relay dial -> 1 Noise handshake,
   * closing all losing direct and relay sockets as soon as the first path authenticates. */
  private selectRoute(
    endpoint: PairedHost,
    directRoutes: HostRoute[],
    hasRelay: boolean,
    key: X25519KeyPair,
    publicKey: Uint8Array,
    noRoute: Error,
    attemptTimeoutMs: number,
    secret?: Uint8Array,
  ): Promise<AuthenticatedRoute> {
    return new Promise<AuthenticatedRoute>((resolve, reject): void => {
      const roundCancel = new CancelController();
      const unsubDisconnect = this.dialCancel.signal.onCancel((): void => roundCancel.abort());
      let settled = false;
      let directRemaining = directRoutes.length;
      let totalRemaining = directRoutes.length + (hasRelay ? 1 : 0);
      let relayStarted = false;
      let relayDelayTimer: ReturnType<typeof setTimeout> | undefined;
      let relayFailure: Error | undefined;
      let lastFailure: Error = noRoute;

      const finishReject = (error: Error): void => {
        if (settled) return;
        settled = true;
        clearTimeout(relayDelayTimer);
        unsubDisconnect();
        roundCancel.abort();
        this.rejectRoutes = null;
        reject(error);
      };

      const finishResolve = (result: AuthenticatedRoute): void => {
        if (settled || this.ended !== null || this.reader !== null) {
          result.reader.end(this.ended ?? new Error('Another route connected'));
          return;
        }
        settled = true;
        clearTimeout(relayDelayTimer);
        unsubDisconnect();
        this.reader = result.reader;
        roundCancel.abort();
        for (const candidate of this.candidates) {
          if (candidate !== this.reader) candidate.end(new Error('Another route connected'));
        }
        this.candidates.clear();
        for (const timer of this.routeTimers) clearTimeout(timer);
        this.routeTimers = [];
        this.rejectRoutes = null;
        resolve(result);
      };

      this.rejectRoutes = (error: Error): void => finishReject(error);

      const maybeExhausted = (): void => {
        if (settled || totalRemaining > 0) return;
        finishReject(this.ended ?? relayFailure ?? lastFailure);
      };

      const startRelay = (): void => {
        if (settled || relayStarted || !hasRelay) return;
        relayStarted = true;
        clearTimeout(relayDelayTimer);
        void this.openRelayTransport(endpoint, { timeoutMs: attemptTimeoutMs }, roundCancel.signal)
          .then((joined: JoinedRoute | null): Promise<AuthenticatedRoute> => {
            if (joined === null) {
              throw noRoute;
            }
            return this.authenticateRoute(joined.route, key, publicKey, secret, joined.transport, roundCancel.signal);
          })
          .then((result: AuthenticatedRoute): void => finishResolve(result))
          .catch((error: Error): void => {
            if (error instanceof HostClosedError) {
              relayFailure = error;
            } else if (error !== noRoute || directRoutes.length === 0) {
              lastFailure = error;
            }
            totalRemaining -= 1;
            maybeExhausted();
          });
      };

      for (let i = 0; i < directRoutes.length; i++) {
        const route = directRoutes[i];
        void this.authenticateRoute(route, key, publicKey, secret, undefined, roundCancel.signal)
          .then((result: AuthenticatedRoute): void => finishResolve(result))
          .catch((error: Error): void => {
            if (lastFailure === noRoute || !(error instanceof RelayDialCancelledError)) {
              lastFailure = error;
            }
            directRemaining -= 1;
            totalRemaining -= 1;
            if (directRemaining === 0 && hasRelay && !relayStarted) {
              // All direct LAN attempts failed fast: start relay immediately.
              startRelay();
            }
            maybeExhausted();
          });
      }

      if (hasRelay) {
        if (secret !== undefined && directRoutes.length > 0) {
          // Link pairing gives direct LAN a brief 250ms head start so same-network pairing avoids
          // touching the relay or requesting tokens, while off-LAN pairing starts relay quickly.
          relayDelayTimer = setTimeout(startRelay, 250);
          this.routeTimers.push(relayDelayTimer);
        } else {
          startRelay();
        }
      }
    });
  }

  private async authenticateRoute(route: HostRoute, key: X25519KeyPair, publicKey: Uint8Array,
    secret?: Uint8Array, joined?: FrameTransport, signal?: CancelSignal): Promise<AuthenticatedRoute> {
    const transport = joined ?? await route.dial(signal, 6000);
    if (this.ended !== null || this.reader !== null || signal?.aborted) {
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
      const started = Date.now();
      await transport.send(await handshake.writeMessage());
      await handshake.readMessage(await reader.receive(10000));
      return { key: route.key, rtt: Date.now() - started, kind: route.kind, address: route.address,
        origin: route.origin, sendsToken: route.sendsToken, reader, handshake };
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
        if (this.held) await new Promise<void>((resolve): void => { this.resumeRead = resolve; });
        if (this.ended !== null) break;
        this.lastRead = Date.now();
        this.scheduleHeartbeat();
        await channel.receive(frame);
      }
    } catch (error) {
      this.disconnect(error instanceof Error ? error : new Error('Host receive failed'));
    }
  }

  private receive(message: ChannelMessage, endpoint: PairedHost): void | Promise<void> {
    if (this.held) { this.heldMessage = message; return; }
    if (message.kind === 'bytes') {
      if (!this.online || this.aside || this.promoting) return;
      this.downloads.append(message.stream, message.data);
      this.countReceived();
      return;
    }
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
    if (value.type === 'pong') {
      if (this.pingAt !== 0) this.callbacks.onRoundTrip?.(Date.now() - this.pingAt);
      this.pingAt = 0;
      this.scheduleHeartbeat();
      return;
    }
    this.pingAt = 0;
    this.scheduleHeartbeat();
    if (this.aside) {
      if (value.type === 'standby') {
        this.standing = true;
        this.protocol = Math.max(this.protocol, 3);
        this.online = true;
        this.scheduleHeartbeat();
        this.resolveWelcome?.(endpoint);
        this.resolveWelcome = null;
        this.rejectWelcome = null;
      }
      return;
    }
    if (this.promoting && value.type !== 'welcome') return;
    if (this.welcome === null) {
      this.promoting = false;
      this.welcome = parseHostWelcome(value, endpoint);
      this.protocol = value.protocol as number;
      const featureList: string[] = [];
      if (Array.isArray(value.features)) {
        for (let i = 0; i < value.features.length; i++) {
          const item = value.features[i];
          if (typeof item === 'string') featureList.push(item);
        }
      }
      this.hostFeatures = featureList;
      this.bytesSupported = featureList.includes(BYTES_FEATURE);
      this.terminalPermitted = value.terminal === true;
      this.pushPermitted = featureList.includes(PUSH_FEATURE);
      this.accountAttachPermitted = featureList.includes(ACCOUNT_ATTACH_FEATURE);
      this.loadPermitted = featureList.includes(LOAD_FEATURE);
      this.sessionListDeltaPermitted = featureList.includes(SESSION_LIST_DELTA_FEATURE);
      this.standbySupported = this.protocol >= 3 && featureList.includes(STANDBY_FEATURE);
      this.resumeToken = undefined;
      this.received = 0;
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
      if (this.resumedRequest === undefined) this.nextStream = 1;
      this.finishWelcome();
      return;
    }
    if (!this.online) return;
    if (value.type === 'terminal' && typeof value.allowed === 'boolean') {
      this.terminalPermitted = value.allowed;
      this.callbacks.onReceive(JSON.stringify(value));
      this.countReceived();
      return;
    }
    const placeholders = value.type === 'response' && typeof value.id === 'number' && value.result !== undefined
      ? findStreamPlaceholders(value.result)
      : [];
    if (value.type === 'response.stream' && typeof value.id === 'number') {
      const stream = typeof value.stream === 'number' ? value.stream : -1;
      const size = typeof value.size === 'number' ? value.size : -1;
      const encoding = value.encoding;
      if (encoding !== undefined && encoding !== null && encoding !== 'deflate') {
        if (Number.isSafeInteger(stream) && stream > 0 && stream % 2 === 0) {
          void this.control({ type: 'stream.cancel', stream });
        }
        this.callbacks.onReceive(JSON.stringify({
          type: 'error',
          id: value.id,
          error: { code: 'stream', message: 'Unsupported response stream encoding' },
        }));
      } else {
        this.downloads.beginResponse(value.id, stream, size, encoding === 'deflate');
      }
    } else if (value.type === 'response' && typeof value.id === 'number' && placeholders.length > 0) {
      this.downloads.beginPlaceholders(value.id, value.result, placeholders);
    } else if ((value.type === 'stream.end' || value.type === 'stream.cancel') &&
      typeof value.stream === 'number' && value.stream % 2 === 0) {
      const errObj = objectValue(value.error);
      const errPayload = errObj !== null && typeof errObj.code === 'string' && typeof errObj.message === 'string'
        ? { code: errObj.code, message: errObj.message }
        : undefined;
      const done = this.downloads.end(value.stream, value.type === 'stream.end', errPayload);
      return done.then((): void => {
        this.countReceived();
      });
    } else if (value.type === 'stream.cancel') {
      const stream = value.stream;
      const pending = typeof stream === 'number' ? this.uploads.get(stream) : undefined;
      if (pending !== undefined) {
        pending.cancelled = true;
        this.uploads.delete(stream as number);
        const error = objectValue(value.error) ?? { code: 'cancelled', message: 'Host cancelled upload' };
        this.callbacks.onReceive(JSON.stringify({ type: 'error', id: pending.request, error }));
      }
    } else {
      if (value.type === 'response' || value.type === 'error') {
        for (const [stream, pending] of this.uploads.entries()) {
          if (pending.request === value.id) this.uploads.delete(stream);
        }
      }
      this.callbacks.onReceive(JSON.stringify(value));
    }
    this.countReceived();
  }

  private countReceived(): void {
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
    if (this.holdAfterWelcome) this.hold();
    this.scheduleHeartbeat();
    this.resolveWelcome?.(this.welcome);
    this.resolveWelcome = null;
    this.rejectWelcome = null;
  }

  private scheduleHeartbeat(): void {
    if (this.pingAt !== 0 || this.pingSending) return;
    clearTimeout(this.heartbeat);
    if (!this.online || !this.foreground || this.held || this.protocol < 3) return;
    const awaitsAnswer = this.waiting && this.uploading === 0;
    const idle = awaitsAnswer ? 2000 : 10000;
    this.heartbeat = setTimeout((): void => { void this.ping(awaitsAnswer ? 3000 : 5000); },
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
