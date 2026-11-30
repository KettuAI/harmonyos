import { decodeBase64Url, encodeBase64Url } from '../crypto/BaseEncoding';
import { NoiseHandshake } from '../crypto/Noise';
import type { X25519KeyPair } from '../crypto/Primitives';
import { EncryptedChannel } from './Channel';
import type { ChannelCompression, ChannelMessage } from './Channel';
import { linkPairingCode } from './Pairing';
import type { PairingPayload } from './Pairing';
import { buildHarmonyHello, MIN_PROTOCOL_VERSION, PROTOCOL_VERSION } from './ProtocolTypes';
import type { DeviceDescriptor, DirectAddress, HostRelay } from './ProtocolTypes';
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

// Bridges callback transports to the ordered handshake/channel receive loop.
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

  async receive(timeout: number): Promise<Uint8Array> {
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
        timer = setTimeout((): void => this.end(new Error('Host response timed out')), timeout);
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
  private heartbeat: ReturnType<typeof setInterval> | undefined;
  private protocol: number = 1;
  private received: number = 0;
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

  connect(host: PairedHost, key: X25519KeyPair): Promise<PairedHost> {
    return this.open(host, key);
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
    clearInterval(this.heartbeat);
    this.reader?.end(error);
    this.rejectWelcome?.(error);
    this.rejectWelcome = null;
    this.resolveWelcome = null;
    this.callbacks.onDisconnect(error);
  }

  private async open(endpoint: PairedHost, key: X25519KeyPair, secret?: Uint8Array): Promise<PairedHost> {
    if (this.started) throw new Error('Connection has already been started');
    this.started = true;
    this.pairing = secret !== undefined;
    try {
      const publicKey = decodeBase64Url(endpoint.hostKey);
      if (publicKey === null || publicKey.length !== 32) throw new Error('Invalid host public key');
      const routes: (() => Promise<FrameTransport>)[] = [];
      for (const address of endpoint.addresses) {
        routes.push((): Promise<FrameTransport> => {
          endpoint.route = 'direct';
          return this.dialer.dialDirect(address.host, address.port);
        });
      }
      const relay = endpoint.relay;
      if (relay !== undefined) {
        const urls = relay.pin === undefined ? relay.urls.slice() : [];
        if (relay.own !== undefined && relay.own.pin === undefined && !urls.includes(relay.own.url)) {
          urls.unshift(relay.own.url);
        }
        for (const url of urls) {
          routes.push(async (): Promise<FrameTransport> => {
            endpoint.route = 'relay';
            const token = trustedRelay(url, RELAY_URL) && this.options.getRelayToken !== undefined
              ? await this.options.getRelayToken() : null;
            if (this.ended !== null) throw this.ended;
            return this.dialer.dialRelay(url, relay.id, token);
          });
        }
      }
      let lastError = new Error(relay?.pin !== undefined
        ? 'Certificate-pinned relay requires a supported transport' : 'No reachable host routes');
      let handshake: NoiseHandshake | null = null;
      for (const dial of routes) {
        if (this.ended !== null) throw this.ended;
        let reader: FrameReader | null = null;
        try {
          const transport = await dial();
          if (this.ended !== null) {
            transport.close();
            throw this.ended;
          }
          reader = new FrameReader(transport);
          this.reader = reader;
          const candidate = await NoiseHandshake.create({
            pattern: secret === undefined ? 'IK' : 'IKpsk1', role: 'initiator',
            staticKey: key, remoteStaticKey: publicKey, psk: secret,
          });
          await transport.send(await candidate.writeMessage());
          await candidate.readMessage(await reader.receive(10000));
          handshake = candidate;
          break;
        } catch (error) {
          lastError = error instanceof Error ? error : new Error('Host handshake failed');
          reader?.end(lastError);
        }
      }
      if (handshake === null || this.reader === null) throw lastError;
      if (this.ended !== null) throw this.ended;
      const reader = this.reader;
      const channel = new EncryptedChannel(await handshake.split(), {
        write: (frame: Uint8Array): Promise<void> => reader.transport.send(frame),
        message: (message: ChannelMessage): void => this.receive(message, endpoint),
        end: (error: Error): void => this.disconnect(error),
      }, { compression: this.compression });
      this.channel = channel;
      // Only advertise features implemented by this raw-JSON service.
      const hello = buildHarmonyHello(this.options.appVersion, this.options.osVersion,
        this.pairing ? this.options.device : undefined, this.options.account);
      hello.features = [];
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

  private async serve(reader: FrameReader, channel: EncryptedChannel): Promise<void> {
    try {
      while (this.ended === null) {
        await channel.receive(await reader.receive(this.online ? 45000 : this.pairing ? 120000 : 10000));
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
      this.disconnect(new Error(`Host closed connection (${reason})`));
      return;
    }
    if (value.type === 'ping') {
      void this.control('pong');
      return;
    }
    if (value.type === 'pong') return;
    if (this.welcome === null) {
      this.welcome = parseHostWelcome(value, endpoint);
      this.protocol = value.protocol as number;
      this.finishWelcome();
      return;
    }
    if (!this.online) return;
    this.callbacks.onReceive(JSON.stringify(value));
    this.received++;
    if (this.protocol >= 2) void this.acknowledge();
  }

  private finishWelcome(): void {
    if (this.ended !== null || this.welcome === null || (this.pairing && !this.compared) || this.online) return;
    this.online = true;
    this.heartbeat = setInterval((): void => { void this.control('ping'); }, 15000);
    this.resolveWelcome?.(this.welcome);
    this.resolveWelcome = null;
    this.rejectWelcome = null;
  }

  private async control(type: string): Promise<void> {
    try {
      await this.channel?.send({ kind: 'json', value: { type } }, { priority: 'high' });
    } catch (error) {
      this.disconnect(error instanceof Error ? error : new Error('Host send failed'));
    }
  }

  private async acknowledge(): Promise<void> {
    try {
      await this.channel?.send({ kind: 'json', value: { type: 'ack', received: this.received } },
        { priority: 'high' });
    } catch (error) {
      this.disconnect(error instanceof Error ? error : new Error('Host acknowledgement failed'));
    }
  }
}
