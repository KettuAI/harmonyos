import { zlib } from '@kit.BasicServicesKit';
import type { ChannelCompression } from './Channel';

/** The channel uses RFC 1951 raw DEFLATE, including a bounded inflate output. */
export class HarmonyChannelCompression implements ChannelCompression {
  async deflate(body: Uint8Array): Promise<Uint8Array> {
    const zip = zlib.createZipSync();
    const stream: zlib.ZStream = {};
    await zip.deflateInit2(stream, zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
      zlib.CompressMethod.DEFLATED, -15, zlib.MemLevel.MEM_LEVEL_DEFAULT,
      zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY);
    try {
      const output = new ArrayBuffer(await zip.deflateBound(stream, body.length));
      stream.nextIn = body.buffer.slice(body.byteOffset, body.byteOffset + body.length);
      stream.availableIn = body.length;
      stream.nextOut = output;
      stream.availableOut = output.byteLength;
      const status = await zip.deflate(stream, zlib.CompressFlushMode.FINISH);
      const result = await zip.getZStream();
      if (status !== zlib.ReturnStatus.STREAM_END || result.totalOut === undefined) {
        throw new Error('Channel compression failed');
      }
      return new Uint8Array(output.slice(0, result.totalOut));
    } finally {
      await zip.deflateEnd(stream);
    }
  }

  async inflate(body: Uint8Array, limit: number): Promise<Uint8Array | null> {
    const zip = zlib.createZipSync();
    const stream: zlib.ZStream = {};
    await zip.inflateInit2(stream, -15);
    try {
      const output = new ArrayBuffer(limit + 1);
      stream.nextIn = body.buffer.slice(body.byteOffset, body.byteOffset + body.length);
      stream.availableIn = body.length;
      stream.nextOut = output;
      stream.availableOut = output.byteLength;
      const status = await zip.inflate(stream, zlib.CompressFlushMode.FINISH);
      const result = await zip.getZStream();
      if (status !== zlib.ReturnStatus.STREAM_END || result.totalOut === undefined ||
        result.totalOut > limit || result.totalIn !== body.length) return null;
      return new Uint8Array(output.slice(0, result.totalOut));
    } finally {
      await zip.inflateEnd(stream);
    }
  }
}
