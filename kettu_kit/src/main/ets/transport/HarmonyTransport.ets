// HarmonyOS @kit.NetworkKit WebSocket and length-prefixed TCP transport adapters.

import { hilog } from '@kit.PerformanceAnalysisKit';
import { socket, webSocket } from '@kit.NetworkKit';
import { connectMessage, connectSocketPath, relaySocketUrl } from '../protocol/Relay';
import type { FrameTransport, TransportDialer } from './Transport';

class HarmonyRelayTransport implements FrameTransport {
  private readonly ws: webSocket.WebSocket;
  private frameHandler: ((frame: Uint8Array) => void) | null = null;
  private closeHandler: ((code: number, reason: string) => void) | null = null;

  constructor(ws: webSocket.WebSocket) {
    this.ws = ws;
    this.ws.on('message', (_err, data) => {
      if (data instanceof ArrayBuffer && this.frameHandler !== null) {
        this.frameHandler(new Uint8Array(data));
      }
    });
    this.ws.on('close', (_err, result) => {
      if (this.closeHandler !== null) {
        this.closeHandler(result.code, result.reason);
      }
    });
  }

  /** @throws If Network Kit cannot send the frame. */
  async send(frame: Uint8Array): Promise<void> {
    const buffer = frame.buffer.slice(frame.byteOffset, frame.byteOffset + frame.byteLength);
    await this.ws.send(buffer);
  }

  close(code?: number, reason?: string): void {
    this.ws.close({ code: code ?? 1000, reason: reason ?? '' }, (err) => {
      if (err) {
        hilog.warn(0x0000, 'Kettu', 'WebSocket close failed (code %{public}d)', err.code);
      }
    });
  }

  onFrame(handler: (frame: Uint8Array) => void): void {
    this.frameHandler = handler;
  }

  onClose(handler: (code: number, reason: string) => void): void {
    this.closeHandler = handler;
  }
}

class HarmonyDirectTcpTransport implements FrameTransport {
  private readonly tcp: socket.TCPSocket;
  private frameHandler: ((frame: Uint8Array) => void) | null = null;
  private closeHandler: ((code: number, reason: string) => void) | null = null;
  private buffer: Uint8Array = new Uint8Array(0);

  constructor(tcp: socket.TCPSocket) {
    this.tcp = tcp;
    this.tcp.on('message', (info: socket.SocketMessageInfo) => {
      this.appendBytes(new Uint8Array(info.message));
    });
    this.tcp.on('close', () => {
      if (this.closeHandler !== null) {
        this.closeHandler(1000, 'closed');
      }
    });
  }

  /** @throws If Network Kit cannot send the frame. */
  async send(frame: Uint8Array): Promise<void> {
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

  onFrame(handler: (frame: Uint8Array) => void): void {
    this.frameHandler = handler;
  }

  onClose(handler: (code: number, reason: string) => void): void {
    this.closeHandler = handler;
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
      if (this.frameHandler !== null) {
        this.frameHandler(frame);
      }
    }
  }
}

export class HarmonyTransportDialer implements TransportDialer {
  /** @throws If the TCP connection cannot be established. */
  async dialDirect(host: string, port: number): Promise<FrameTransport> {
    const tcp = socket.constructTCPSocketInstance();
    await tcp.connect({
      address: { address: host, port },
      timeout: 6000,
    });
    return new HarmonyDirectTcpTransport(tcp);
  }

  async dialRelay(
    relayOrigin: string,
    hostId: string,
    token: string | null
  ): Promise<FrameTransport> {
    const ws = webSocket.createWebSocket();
    const url = relaySocketUrl(relayOrigin, connectSocketPath(hostId));
    return new Promise<FrameTransport>((resolve, reject) => {
      let joined = false;
      ws.on('open', () => {
        void ws.send(JSON.stringify(connectMessage(token)));
      });
      ws.on('message', (_err, data) => {
        if (!joined && typeof data === 'string') {
          try {
            const parsed = JSON.parse(data) as Record<string, Object>;
            if (parsed['type'] === 'joined') {
              joined = true;
              resolve(new HarmonyRelayTransport(ws));
            }
          } catch {
            // Ignore non-JSON control text prior to joined.
          }
        }
      });
      ws.on('error', (err) => {
        if (!joined) {
          reject(new Error(`Relay connection failed: ${err.message}`));
        }
      });
      ws.on('close', (_err, res) => {
        if (!joined) {
          reject(new Error(`Relay closed before join (${res.code})`));
        }
      });
      void ws.connect(url);
    });
  }
}
