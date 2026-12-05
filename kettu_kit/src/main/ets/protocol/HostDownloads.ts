import { encodeBase64Url, utf8Decode } from '../crypto/BaseEncoding';
import { MAX_CHANNEL_MESSAGE } from './Channel';
import type { ChannelCompression } from './Channel';

type DownloadKind = 'field' | 'response';

interface Download {
  kind: DownloadKind;
  request: number;
  result?: Record<string, unknown>;
  deflated: boolean;
  bytes: Uint8Array;
  offset: number;
}

export interface StreamErrorPayload {
  code: string;
  message: string;
}

// Reassembles host-initiated even byte streams for:
// 1. Binary field placeholders (`artifacts.file`, `sessions.blob`) where `result.bytes` is `{ $stream, size }`.
// 2. Chunked large JSON responses (`response.stream`) with optional raw deflate compression.
export class HostDownloads {
  private active: Map<number, Download> = new Map();
  private allocated: number = 0;

  private readonly deliver: (raw: string) => void;
  private readonly cancel: (stream: number) => void;
  private readonly compression?: ChannelCompression;

  constructor(
    deliver: (raw: string) => void,
    cancel: (stream: number) => void,
    compression?: ChannelCompression,
  ) {
    this.deliver = deliver;
    this.cancel = cancel;
    this.compression = compression;
  }

  private validStreamId(stream: number): boolean {
    return Number.isSafeInteger(stream) && stream > 0 && stream <= 0xffffffff && stream % 2 === 0;
  }

  begin(request: number, stream: number, size: number, result: Record<string, unknown>): void {
    if (!this.validStreamId(stream) || this.active.has(stream)) {
      throw new Error('Invalid download stream');
    }
    if (!Number.isSafeInteger(size) || size < 0 || size > MAX_CHANNEL_MESSAGE - this.allocated) {
      this.cancel(stream);
      this.fail(request);
      return;
    }
    this.allocated += size;
    this.active.set(stream, {
      kind: 'field',
      request,
      result,
      deflated: false,
      bytes: new Uint8Array(size),
      offset: 0,
    });
  }

  beginResponse(request: number, stream: number, size: number, deflated: boolean): void {
    if (!this.validStreamId(stream) || this.active.has(stream) ||
      !Number.isSafeInteger(size) || size < 0 || size > MAX_CHANNEL_MESSAGE - this.allocated) {
      if (this.validStreamId(stream)) {
        this.cancel(stream);
      }
      this.fail(request, { code: 'stream', message: 'Response stream failed' });
      return;
    }
    this.allocated += size;
    this.active.set(stream, {
      kind: 'response',
      request,
      deflated,
      bytes: new Uint8Array(size),
      offset: 0,
    });
  }

  append(stream: number, data: Uint8Array): void {
    const item = this.active.get(stream);
    if (item === undefined) return; // A cancelled stream can still have bytes in transit.
    if (data.length > item.bytes.length - item.offset) {
      this.cancel(stream);
      void this.end(stream, false);
      return;
    }
    item.bytes.set(data, item.offset);
    item.offset += data.length;
  }

  async end(stream: number, complete: boolean, error?: StreamErrorPayload): Promise<void> {
    const item = this.active.get(stream);
    if (item === undefined) return;
    this.active.delete(stream);
    this.allocated -= item.bytes.length;
    if (!complete || item.offset !== item.bytes.length) {
      this.fail(item.request, error ?? (item.kind === 'response'
        ? { code: 'stream', message: 'Response stream failed' }
        : undefined));
      return;
    }
    if (item.kind === 'field') {
      const resultObj = item.result ?? {};
      resultObj.bytes = encodeBase64Url(item.bytes);
      this.deliver(JSON.stringify({ type: 'response', id: item.request, result: resultObj }));
      return;
    }
    try {
      let payload = item.bytes;
      if (item.deflated) {
        if (this.compression === undefined) {
          this.fail(item.request, { code: 'stream', message: 'Decompressor unavailable for response stream' });
          return;
        }
        const inflated = await this.compression.inflate(item.bytes, MAX_CHANNEL_MESSAGE);
        if (inflated === null) {
          this.fail(item.request, { code: 'stream', message: 'Response stream inflates past limit' });
          return;
        }
        payload = inflated;
      }
      const parsed: unknown = JSON.parse(utf8Decode(payload));
      this.deliver(JSON.stringify({ type: 'response', id: item.request, result: parsed }));
    } catch {
      this.fail(item.request, { code: 'stream', message: 'Malformed streamed response' });
    }
  }

  close(): void {
    const keys = Array.from(this.active.keys());
    for (let i = 0; i < keys.length; i++) {
      void this.end(keys[i], false);
    }
  }

  private fail(id: number, error?: StreamErrorPayload): void {
    const err = error ?? { code: 'download', message: 'File download failed' };
    this.deliver(JSON.stringify({ type: 'error', id, error: err }));
  }
}
