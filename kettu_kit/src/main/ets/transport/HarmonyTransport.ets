// HarmonyOS @kit.NetworkKit WebSocket and length-prefixed TCP transport adapters.

import { hilog } from '@kit.PerformanceAnalysisKit';
import { socket, webSocket } from '@kit.NetworkKit';
import type { BusinessError } from '@kit.BasicServicesKit';
import { HostClosedError } from '../protocol/HostConnection';
import { connectMessage, connectSocketPath, RELAY_URL, relayRefusal, relaySocketUrl, trustedRelay } from '../protocol/Relay';
import type { FrameTransport, TransportDialer } from './Transport';

abstract class BufferedTransport implements FrameTransport {
  private frames: Uint8Array[] = [];
  private queuedBytes: number = 0;
  private frameHandler: ((frame: Uint8Array) => void) | null = null;
  private closeHandler: ((code: number, reason: string) => void) | null = null;
  private closedCode: number | null = null;

  abstract send(frame: Uint8Array): Promise<void>;
  abstract close(code?: number, reason?: string): void;

  onFrame(handler: (frame: Uint8Array) => void): void {
    this.frameHandler = handler;
    const frames = this.frames;
    this.frames = [];
    this.queuedBytes = 0;
    for (const frame of frames) handler(frame);
  }

  onClose(handler: (code: number, reason: string) => void): void {
    this.closeHandler = handler;
    if (this.closedCode !== null) handler(this.closedCode, 'closed');
  }

  protected received(frame: Uint8Array): void {
    if (this.closedCode !== null) return;
    if (frame.length === 0 || frame.length > 65535) {
      this.ended(1009);
      this.close();
    } else if (this.frameHandler !== null) {
      this.frameHandler(frame);
    } else {
      this.queuedBytes += frame.length;
      if (this.queuedBytes > 1024 * 1024 || this.frames.length >= 128) {
        this.ended(1009);
        this.close();
        return;
      }
      this.frames.push(frame);
    }
  }

  protected ended(code: number): void {
    if (this.closedCode !== null) return;
    this.closedCode = code;
    this.frames = [];
    this.queuedBytes = 0;
    this.closeHandler?.(code, 'closed');
  }
}

class HarmonyRelayTransport extends BufferedTransport {
  private readonly ws: webSocket.WebSocket;

  constructor(ws: webSocket.WebSocket) {
    super();
    this.ws = ws;
    this.ws.on('message', (_err, data) => {
      if (data instanceof ArrayBuffer) {
        this.received(new Uint8Array(data));
      }
    });
    this.ws.on('close', (_err, result) => {
      this.ended(result.code);
    });
    this.ws.on('error', (): void => { this.ended(1006); });
  }

  /** @throws If Network Kit cannot send the frame. */
  async send(frame: Uint8Array): Promise<void> {
    if (frame.length === 0 || frame.length > 65535) throw new Error('Invalid Noise frame size');
    const buffer = frame.buffer.slice(frame.byteOffset, frame.byteOffset + frame.byteLength);
    if (!await this.ws.send(buffer)) throw new Error('WebSocket send failed');
  }

  close(code?: number, reason?: string): void {
    this.ws.close({ code: code ?? 1000, reason: reason ?? '' }, (err) => {
      if (err) {
        hilog.warn(0x0000, 'Kettu', 'WebSocket close failed (code %{public}d)', err.code);
      }
    });
  }
}

class HarmonyDirectTcpTransport extends BufferedTransport {
  private readonly tcp: socket.TCPSocket;
  private buffer: Uint8Array = new Uint8Array(0);

  constructor(tcp: socket.TCPSocket) {
    super();
    this.tcp = tcp;
    this.tcp.on('message', (info: socket.SocketMessageInfo) => {
      this.appendBytes(new Uint8Array(info.message));
    });
    this.tcp.on('close', () => {
      this.ended(1000);
    });
    this.tcp.on('error', (err: BusinessError): void => {
      hilog.warn(0x0000, 'Kettu', 'TCP error %{public}d %{public}s', err.code ?? -1, err.message ?? '');
      this.ended(1006);
    });
  }

  /** @throws If Network Kit cannot send the frame. */
  async send(frame: Uint8Array): Promise<void> {
    if (frame.length === 0 || frame.length > 65535) throw new Error('Invalid Noise frame size');
    // Direct TCP uses a 2-byte big-endian length prefix per Noise message.
    const framed = new Uint8Array(2 + frame.length);
    framed[0] = (frame.length >>> 8) & 0xff;
    framed[1] = frame.length & 0xff;
    framed.set(frame, 2);
    await this.tcp.send({ data: framed.buffer });
  }

  close(_code?: number, _reason?: string): void {
    this.tcp.close((err) => {
      if (err) {
        hilog.warn(0x0000, 'Kettu', 'TCP close failed (code %{public}d)', err.code);
      }
    });
  }

  private appendBytes(chunk: Uint8Array): void {
    const next = new Uint8Array(this.buffer.length + chunk.length);
    next.set(this.buffer, 0);
    next.set(chunk, this.buffer.length);
    this.buffer = next;
    while (this.buffer.length >= 2) {
      const len = (this.buffer[0] << 8) | this.buffer[1];
      if (this.buffer.length < 2 + len) {
        break;
      }
      const frame = this.buffer.slice(2, 2 + len);
      this.buffer = this.buffer.slice(2 + len);
      this.received(frame);
    }
  }
}

export class HarmonyTransportDialer implements TransportDialer {
  /** @throws If the TCP connection cannot be established. */
  async dialDirect(host: string, port: number): Promise<FrameTransport> {
    const tcp = socket.constructTCPSocketInstance();
    const transport = new HarmonyDirectTcpTransport(tcp);
    try {
      await tcp.connect({
        address: { address: host, port, family: host.includes(':') ? 2 : 1 },
        timeout: 6000,
      });
      await tcp.setExtraOptions({ keepAlive: true, TCPNoDelay: true });
      return transport;
    } catch {
      transport.close();
      throw new Error('Direct connection failed');
    }
  }

  async dialRelay(
    relayOrigin: string,
    hostId: string,
    token: string | null
  ): Promise<FrameTransport> {
    const ws = webSocket.createWebSocket();
    const url = relaySocketUrl(relayOrigin, connectSocketPath(hostId));
    const transport = new HarmonyRelayTransport(ws);
    return new Promise<FrameTransport>((resolve, reject) => {
      let settled = false;
      const fail = (message: string, code?: number): void => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        transport.close();
        reject(code !== undefined && relayRefusal(code) === 'offline' ? new HostClosedError('offline') : new Error(message));
      };
      const timer = setTimeout((): void => fail('Relay join timed out'), 10000);
      ws.on('open', () => {
        const safeToken = trustedRelay(relayOrigin, RELAY_URL) ? token : null;
        ws.send(JSON.stringify(connectMessage(safeToken))).then((sent: boolean): void => {
          if (!sent) fail('Relay connect message failed');
        }).catch((): void => fail('Relay connect message failed'));
      });
      ws.on('message', (_err, data) => {
        if (!settled && typeof data === 'string') {
          try {
            const parsed = JSON.parse(data) as Record<string, Object>;
            if (parsed['type'] === 'joined') {
              settled = true;
              clearTimeout(timer);
              resolve(transport);
            }
          } catch {
            // Ignore non-JSON control text prior to joined.
          }
        }
      });
      ws.on('error', () => {
        fail('Relay connection failed');
      });
      ws.on('close', (_err, res) => {
        fail(`Relay closed before join (${res.code})`, res.code);
      });
      ws.connect(url).then((connected: boolean): void => {
        if (!connected) fail('Relay connection failed');
      }).catch((): void => fail('Relay connection failed'));
    });
  }
}
