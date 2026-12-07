import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const source = readFileSync(new URL('../main/ets/state/AttachmentPicker.ets', import.meta.url), 'utf8')
  .replace(/^import .*;\r?\n/gm, '').replace(/^export /gm, '');
const factory = new Function('util', 'camera', 'cameraPicker', 'fileIo', 'fileUri', 'picker',
  'uniformTypeDescriptor', 'image', 'photoAccessHelper',
  stripTypeScriptTypes(source) + '\nreturn { pickAttachments, attachmentName, prepareAttachment, releaseCameraCapture };');

const cameraContext = { tempDir: '/data/storage/el2/base/temp' };

function setup(options = {}) {
  const state = {
    bytes: Buffer.from('a file'), offset: 0, reads: 0, closed: 0, sourceReleased: 0,
    pixels: [], packs: [], packers: 0, packersReleased: 0, pickerCalls: [],
    selection: ['file://docs/a'], cameraResult: null,
    captureNumber: 0, created: [], temporaryFiles: new Set(), unlinked: [],
    mime: 'image/jpeg', width: 100, height: 50, orientation: 'Top-left', transparent: false,
    readLimit: Infinity, packSize: () => 12, ...options,
  };
  const select = async (kind, opts) => {
    state.pickerCalls.push({ kind, opts });
    if (state.pickerError) throw state.pickerError;
    return state.selection;
  };
  const photoAccessHelper = {
    PhotoSelectOptions: class {},
    PhotoViewMIMETypes: { IMAGE_TYPE: 'image/*' },
    PhotoViewPicker: class { async select(opts) { return { photoUris: await select('photos', opts) }; } },
  };
  const picker = {
    DocumentSelectOptions: class {},
    DocumentSelectMode: { FILE: 0 },
    DocumentViewPicker: class {
      constructor(context) { state.context = context; }
      select(opts) { return select('files', opts); }
    },
  };
  const cameraPicker = {
    PickerMediaType: { PHOTO: 'photo' },
    async pick(context, mediaTypes, profile) {
      state.pickerCalls.push({ kind: 'camera', mediaTypes, profile });
      state.context = context;
      assert.ok(state.temporaryFiles.has(new URL(profile.saveUri).pathname));
      assert.ok(state.closed >= state.created.length);
      if (state.pickerError) throw state.pickerError;
      return state.cameraResult ?? { resultCode: 0, resultUri: profile.saveUri };
    },
  };
  const fileIo = {
    OpenMode: { READ_ONLY: 0, READ_WRITE: 2, CREATE: 64 }, WhenceType: { SEEK_SET: 0 },
    async open(uri, mode) {
      state.opened = uri;
      if (mode & this.OpenMode.CREATE) {
        assert.equal(mode & this.OpenMode.READ_WRITE, this.OpenMode.READ_WRITE);
        assert.ok(uri.startsWith(cameraContext.tempDir + '/kettu-camera-'));
        if (state.createError) throw state.createError;
        assert.equal(state.temporaryFiles.has(uri), false);
        state.temporaryFiles.add(uri);
        state.created.push(uri);
      }
      return { fd: 5 };
    },
    async stat() { return { size: state.size ?? state.bytes.length }; },
    async read(fd, buffer, opts = {}) {
      state.reads++;
      const count = Math.min(buffer.byteLength, opts.length ?? Infinity, state.readLimit,
        state.bytes.length - state.offset);
      new Uint8Array(buffer).set(state.bytes.subarray(state.offset, state.offset + count));
      state.offset += count;
      return count;
    },
    lseek(fd, offset) { state.offset = offset; },
    async close() {
      state.closed++;
      if (state.closeError) throw state.closeError;
    },
    async unlink(path) {
      state.unlinked.push(path);
      if (state.unlinkError) throw state.unlinkError;
      await Promise.resolve();
      if (!state.temporaryFiles.delete(path)) {
        throw Object.assign(new Error('No such file'), { code: 13900002 });
      }
    },
  };
  const extensions = {
    '.txt': 'text/plain', '.json': 'application/json', '.xml': 'application/xml',
    '.yaml': 'application/yaml', '.toml': 'application/toml', '.sql': 'application/sql',
    '.pdf': 'application/pdf', '.png': 'image/png', '.jpg': 'image/jpeg',
    '.gif': 'image/gif', '.webp': 'image/webp', '.heic': 'image/heic',
  };
  const uniformTypeDescriptor = {
    UniformDataType: { IMAGE: 'general.image' },
    getUniformDataTypeByFilenameExtension: (ext) => extensions[ext] ?? 'application/octet-stream',
    getTypeDescriptor: (type) => ({ mimeTypes: [type], belongsTo: () => type.startsWith('image/') }),
  };
  const image = {
    PropertyKey: { ORIENTATION: 'Orientation' },
    PixelMapFormat: { RGBA_8888: 3 }, AlphaType: { OPAQUE: 1 }, DecodingDynamicRange: { SDR: 1 },
    createImageSource() {
      return {
        async getImageInfo() {
          if (state.decodeError) throw state.decodeError;
          return { size: { width: state.width, height: state.height }, mimeType: state.mime };
        },
        async getImageProperty() {
          if (state.metadataError) throw state.metadataError;
          return state.orientation;
        },
        async createPixelMap(opts) {
          state.offset = state.bytes.length;
          const pixel = {
            size: { ...opts.desiredSize }, opts, transforms: [], released: false,
            async getImageInfo() { return { size: this.size, alphaType: 2 }; },
            getBytesNumberPerRow() { return this.size.width * 4 + 8; },
            getPixelBytesNumber() { return this.getBytesNumberPerRow() * this.size.height; },
            async readPixelsToBuffer(buffer) {
              const bytes = new Uint8Array(buffer);
              // Zero padding must never be mistaken for a transparent pixel.
              for (let row = 0; row < this.size.height; row++) {
                for (let col = 0; col < this.size.width; col++) {
                  bytes[row * this.getBytesNumberPerRow() + col * 4 + 3] = 255;
                }
              }
              if (state.transparent) bytes[3] = 128;
            },
            async flip(horizontal, vertical) { this.transforms.push(['flip', horizontal, vertical]); },
            async rotate(angle) {
              this.transforms.push(['rotate', angle]);
              if (angle !== 180) this.size = { width: this.size.height, height: this.size.width };
              if (state.rotateError) throw state.rotateError;
            },
            async release() { this.released = true; },
          };
          state.pixels.push(pixel);
          return pixel;
        },
        async release() { state.sourceReleased++; },
      };
    },
    createImagePacker() {
      state.packers++;
      return {
        async packToData(pixel, opts) {
          state.packs.push({ size: { ...pixel.size }, transforms: pixel.transforms, ...opts });
          if (state.packError) throw state.packError;
          return new ArrayBuffer(state.packSize(pixel, opts));
        },
        async release() { state.packersReleased++; },
      };
    },
  };
  const util = {
    generateRandomUUID: () => 'capture-' + (++state.captureNumber),
    TextDecoder: { create: (encoding, opts) => ({ decodeToString: (bytes) => new TextDecoder(encoding, opts).decode(bytes) }) },
    Base64Helper: class { encodeToStringSync(bytes) { return Buffer.from(bytes).toString('base64'); } },
  };
  const fileUri = {
    getUriFromPath: (path) => 'file://sh.kettu.harmonyos' + path,
    FileUri: class { constructor(uri) { this.name = decodeURIComponent(new URL(uri).pathname.split('/').at(-1)); } },
  };
  state.api = factory(util, { CameraPosition: { CAMERA_POSITION_BACK: 0 } }, cameraPicker,
    fileIo, fileUri, picker, uniformTypeDescriptor, image, photoAccessHelper);
  state.prepare = (uri = 'file://docs/test.jpg', kind = 'files') => state.api.prepareAttachment(uri, kind);
  state.assertReleased = () => {
    assert.equal(state.closed, 1);
    assert.equal(state.sourceReleased, 1);
    assert.ok(state.pixels.every((pixel) => pixel.released));
    assert.equal(state.packersReleased, state.packers);
  };
  return state;
}

test('pickers respect room, request images or files, and preserve authorized URIs', async () => {
  const f = setup({ selection: Array.from({ length: 25 }, (_, i) => 'file://docs/' + i) });
  for (const room of [0, -1, NaN, Infinity, 0.9]) {
    assert.deepEqual(await f.api.pickAttachments('photos', room, {}), []);
  }
  assert.equal(f.pickerCalls.length, 0);
  assert.equal((await f.api.pickAttachments('photos', 100, {})).length, 20);
  assert.equal(f.pickerCalls[0].opts.maxSelectNumber, 20);
  assert.equal(f.pickerCalls[0].opts.MIMEType, 'image/*');
  const context = cameraContext;
  assert.equal((await f.api.pickAttachments('files', 2.9, context)).length, 2);
  assert.equal(f.context, context);
  assert.equal(f.pickerCalls[1].opts.selectMode, 0);
  const captures = await f.api.pickAttachments('camera', 1, context);
  assert.deepEqual(captures, [f.pickerCalls[2].profile.saveUri]);
  assert.equal(new URL(captures[0]).pathname, f.created[0]);
  assert.deepEqual(f.pickerCalls[2].mediaTypes, ['photo']);
});

test('picker cancellation is empty and actual failures propagate', async () => {
  const f = setup({ selection: [] });
  for (const kind of ['photos', 'files']) assert.deepEqual(await f.api.pickAttachments(kind, 2, {}), []);
  for (const result of [{ resultCode: -1 }, { resultCode: 0, resultUri: '' }]) {
    f.cameraResult = result;
    assert.deepEqual(await f.api.pickAttachments('camera', 1, cameraContext), []);
    assert.equal(f.temporaryFiles.size, 0);
  }
  f.cameraResult = { resultCode: 7400101 };
  await assert.rejects(f.api.pickAttachments('camera', 1, cameraContext), /7400101/);
  assert.equal(f.temporaryFiles.size, 0);
  f.pickerError = new Error('permission denied');
  for (const kind of ['photos', 'files', 'camera']) {
    await assert.rejects(f.api.pickAttachments(kind, 1, cameraContext), /permission denied/);
  }
  assert.equal(f.temporaryFiles.size, 0);
  assert.deepEqual(f.unlinked, f.created);
});

test('successful camera captures live in private temporary files until explicitly released', async () => {
  const f = setup();
  const [uri] = await f.api.pickAttachments('camera', 1, cameraContext);
  assert.ok(f.temporaryFiles.has(f.created[0]));
  assert.deepEqual(f.unlinked, []);
  await f.api.prepareAttachment(uri, 'camera');
  assert.deepEqual(f.unlinked, []);
  await f.api.releaseCameraCapture(uri);
  assert.equal(f.temporaryFiles.size, 0);
  assert.deepEqual(f.unlinked, f.created);
  await f.api.releaseCameraCapture(uri);
  assert.equal(f.unlinked.length, 1);
});

test('dropped or unreadable successful captures can be released without preparing them', async () => {
  for (const prepare of [false, true]) {
    const f = setup({ decodeError: new Error('bad image') });
    const [uri] = await f.api.pickAttachments('camera', 1, cameraContext);
    if (prepare) await assert.rejects(f.api.prepareAttachment(uri, 'camera'), /bad image/);
    await f.api.releaseCameraCapture(uri);
    assert.equal(f.temporaryFiles.size, 0);
  }
});

test('unexpected camera result URIs clean only the newly generated capture', async () => {
  const f = setup();
  const [first] = await f.api.pickAttachments('camera', 1, cameraContext);
  for (const resultUri of ['file://media/camera.jpg', 'file://docs/report.txt', first]) {
    f.cameraResult = { resultCode: 0, resultUri };
    await assert.rejects(f.api.pickAttachments('camera', 1, cameraContext), /unexpected file/);
    assert.deepEqual([...f.temporaryFiles], [f.created[0]]);
    assert.equal(f.unlinked.at(-1), f.created.at(-1));
  }
  await f.api.releaseCameraCapture(first);
  assert.equal(f.temporaryFiles.size, 0);
});

test('release ignores photo, document, and unowned sandbox URIs', async () => {
  const f = setup();
  const [owned] = await f.api.pickAttachments('camera', 1, cameraContext);
  for (const uri of [
    'file://media/camera.jpg', 'file://docs/report.txt', f.created[0],
    'file://sh.kettu.harmonyos' + cameraContext.tempDir + '/kettu-camera-unowned.jpg',
    owned + '?alias=1',
  ]) await f.api.releaseCameraCapture(uri);
  assert.deepEqual(f.unlinked, []);
  assert.equal(f.temporaryFiles.size, 1);
});

test('temporary file creation and close failures do not launch the camera', async () => {
  const create = setup({ createError: new Error('disk full') });
  await assert.rejects(create.api.pickAttachments('camera', 1, cameraContext), /disk full/);
  assert.deepEqual(create.pickerCalls, []);
  assert.deepEqual(create.unlinked, []);
  const close = setup({ closeError: new Error('close failed') });
  await assert.rejects(close.api.pickAttachments('camera', 1, cameraContext), /close failed/);
  assert.deepEqual(close.pickerCalls, []);
  assert.deepEqual(close.unlinked, close.created);
  assert.equal(close.temporaryFiles.size, 0);
});

test('release is safe for missing files, concurrent callers, and retry after an unlink failure', async () => {
  const f = setup();
  const [missing] = await f.api.pickAttachments('camera', 1, cameraContext);
  f.temporaryFiles.delete(f.created[0]);
  await f.api.releaseCameraCapture(missing);
  const [concurrent] = await f.api.pickAttachments('camera', 1, cameraContext);
  await Promise.all([f.api.releaseCameraCapture(concurrent), f.api.releaseCameraCapture(concurrent)]);
  const [retry] = await f.api.pickAttachments('camera', 1, cameraContext);
  f.unlinkError = Object.assign(new Error('I/O error'), { code: 13900005 });
  await assert.rejects(f.api.releaseCameraCapture(retry), /I\/O error/);
  assert.deepEqual([...f.temporaryFiles], [f.created[2]]);
  f.unlinkError = null;
  await f.api.releaseCameraCapture(retry);
  assert.equal(f.temporaryFiles.size, 0);
});

test('platform filename extraction handles encoded Unicode, spaces, and query strings', () => {
  assert.equal(setup().api.attachmentName('file://docs/%E6%8A%A5%E5%91%8A%20%231.txt?x=1'), '报告 #1.txt');
});

test('file MIME follows strict UTF-8 contents and never labels binary bytes as text', async () => {
  const cases = [
    ['note.json', Buffer.from('{"name":"名字"}'), 'application/json'],
    ['notes.unknown', Buffer.from('plain text'), 'text/plain'],
    ['text.pdf', Buffer.from('UTF-8 text'), 'text/plain'],
    ['empty', Buffer.alloc(0), 'text/plain'],
    ['binary.json', Buffer.from([0xff]), 'application/octet-stream'],
    ['nul.txt', Buffer.from([65, 0, 66]), 'application/octet-stream'],
    ['overlong.txt', Buffer.from([0xc0, 0xaf]), 'application/octet-stream'],
    ['surrogate.txt', Buffer.from([0xed, 0xa0, 0x80]), 'application/octet-stream'],
    ['binary.pdf', Buffer.from([0, 255]), 'application/pdf'],
  ];
  for (const [name, bytes, mimeType] of cases) {
    const f = setup({ bytes, readLimit: 2 });
    const prepared = await f.prepare('file://docs/' + name);
    assert.deepEqual(prepared, { bytes: new Uint8Array(bytes), mimeType, thumb: null });
    assert.equal(f.closed, 1);
  }
  // 超过 256 KB 的大 XML/文本文件直接保留扩展名 MIME，跳过全量 UTF-8 解码，交由主机端作为文件链接发送。
  const bigXml = Buffer.alloc(256 * 1024 + 128, 0x41);
  const bigFixture = setup({ bytes: bigXml });
  const bigPrepared = await bigFixture.prepare('file://docs/payload.json');
  assert.equal(bigPrepared.mimeType, 'application/json');
  assert.equal(bigPrepared.bytes.length, bigXml.length);
  const bigUnknown = setup({ bytes: bigXml });
  assert.equal((await bigUnknown.prepare('file://docs/payload.unknown')).mimeType, 'application/octet-stream');
});

test('file upload boundary, short reads, and files changing during reading', async () => {
  const f = setup({ size: 20 * 1024 * 1024 + 1 });
  await assert.rejects(f.prepare('file://docs/large.bin'), /too large/);
  assert.equal(f.reads, 0);
  assert.equal(f.closed, 1);
  const exact = setup({ bytes: Buffer.alloc(20 * 1024 * 1024) });
  assert.equal((await exact.prepare('file://docs/exact.bin')).bytes.length, 20 * 1024 * 1024);
  for (const size of [2, 100]) {
    const changed = setup({ size });
    await assert.rejects(changed.prepare('file://docs/changed.bin'), /changed/);
    assert.equal(changed.closed, 1);
  }
});

test('all model formats retain original bytes at the image limits and get a thumbnail', async () => {
  for (const mime of ['image/png', 'image/jpeg', 'image/gif', 'image/webp']) {
    const f = setup({ mime, width: 2000, height: 1000, bytes: Buffer.alloc(3932160) });
    const result = await f.prepare('file://docs/picture', 'photos');
    assert.deepEqual(result.bytes, new Uint8Array(f.bytes));
    assert.equal(result.mimeType, mime);
    assert.match(result.thumb, /^data:image\/jpeg;base64,/);
    assert.deepEqual(f.packs[0].size, { width: 224, height: 112 });
    f.assertReleased();
  }
});

test('large or unsupported images reencode, preserve alpha, and shrink repeatedly', async () => {
  for (const transparent of [true, false]) {
    const f = setup({ width: 4000, height: 2000, transparent,
      packSize: (pixel) => pixel.size.width > 1600 ? 3932161 : 15 });
    const result = await f.prepare();
    assert.equal(result.mimeType, transparent ? 'image/png' : 'image/jpeg');
    assert.match(result.thumb, transparent ? /^data:image\/png;/ : /^data:image\/jpeg;/);
    assert.deepEqual(f.packs.map((pack) => pack.size.width), [224, 2000, 1600]);
    assert.equal(f.packs[1].quality, 90);
    f.assertReleased();
  }
  const heic = setup({ mime: 'image/heic' });
  assert.equal((await heic.prepare('file://docs/a.heic')).mimeType, 'image/jpeg');
  heic.assertReleased();
  const oversized = setup({ size: 30 * 1024 * 1024, width: 4000 });
  assert.equal((await oversized.prepare()).mimeType, 'image/jpeg');
  assert.equal(oversized.reads, 0);
  oversized.assertReleased();
});

test('a PNG without EXIF still uploads with its thumbnail and original bytes', async () => {
  const f = setup({ mime: 'image/png', metadataError: new Error('async context unwrap failed') });
  const result = await f.prepare('file://docs/test.png');
  assert.equal(result.mimeType, 'image/png');
  assert.deepEqual([...result.bytes], [...f.bytes]);
  assert.ok(result.thumb.startsWith('data:image/'));
});

test('all eight EXIF orientations transform thumbnails and reencoded images', async () => {
  const names = ['Top-left', 'Top-right', 'Bottom-right', 'Bottom-left', 'Left-top', 'Right-top', 'Right-bottom', 'Left-bottom'];
  const transforms = [[], [['flip', true, false]], [['rotate', 180]], [['flip', false, true]],
    [['flip', true, false], ['rotate', 270]], [['rotate', 90]],
    [['flip', true, false], ['rotate', 90]], [['rotate', 270]]];
  for (let i = 0; i < names.length; i++) {
    for (const orientation of [names[i], String(i + 1)]) {
      const f = setup({ orientation, mime: 'image/heic', width: 300, height: 100 });
      await f.prepare('file://docs/a.heic');
      for (const pack of f.packs) assert.deepEqual(pack.transforms, transforms[i]);
      assert.deepEqual(f.packs[1].size, i >= 4 ? { width: 100, height: 300 } : { width: 300, height: 100 });
      f.assertReleased();
    }
  }
});

test('oversized transparent thumbnail falls back to JPEG within the data URL limit', async () => {
  const f = setup({ transparent: true, packSize: (_, opts) => opts.format === 'image/png' ? 200000 : 100 });
  assert.match((await f.prepare()).thumb, /^data:image\/jpeg;base64,/);
  f.assertReleased();
});

test('decode, transform, encode, and size failures release acquired resources', async () => {
  const broken = setup({ decodeError: new Error('bad image') });
  await assert.rejects(broken.prepare(), /bad image/);
  broken.assertReleased();
  const rotated = setup({ orientation: 'Right-top', rotateError: new Error('rotation failed') });
  await assert.rejects(rotated.prepare(), /rotation failed/);
  rotated.assertReleased();
  const pack = setup({ packError: new Error('encode failed') });
  await assert.rejects(pack.prepare(), /encode failed/);
  pack.assertReleased();
  const huge = setup({ width: 4000, packSize: (_, opts) => opts.quality === 90 ? 3932161 : 12 });
  await assert.rejects(huge.prepare(), /too large/);
  huge.assertReleased();
  const thumb = setup({ packSize: () => 200000 });
  await assert.rejects(thumb.prepare(), /thumbnail is too large/);
  thumb.assertReleased();
});
