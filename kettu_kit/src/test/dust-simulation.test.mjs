import test from 'node:test';
import assert from 'node:assert/strict';
import {
  DustRNG,
  DustSimulation,
  parseHexColorToRGBA,
  unblendPremultipliedPixel,
} from '../main/ets/index.ts';

test('unblendPremultipliedPixel drops background pixels and recovers foreground colors', () => {
  const whiteBg = { r: 255, g: 255, b: 255, a: 255 };
  assert.equal(unblendPremultipliedPixel(255, 255, 255, 255, whiteBg), undefined);
  assert.equal(unblendPremultipliedPixel(0, 0, 0, 0, whiteBg), undefined);

  const darkText = unblendPremultipliedPixel(31, 31, 31, 255, whiteBg);
  assert.ok(darkText !== undefined);
  assert.ok(darkText.a > 200);
  assert.ok(darkText.r < 50);

  assert.deepEqual(parseHexColorToRGBA('#141416'), { r: 20, g: 20, b: 22, a: 255 });
});

test('DustRNG is deterministic for identical seeds', () => {
  const a = new DustRNG(123456);
  const b = new DustRNG(123456);
  for (let i = 0; i < 10; i++) {
    assert.equal(a.nextUInt32(), b.nextUInt32());
  }
});

test('DustSimulation builds particles, renders frame 0, sweeps, fades out, and supports stopAll rollback', () => {
  const w = 16;
  const h = 8;
  const bytes = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const isInk = i % 2 === 0;
    bytes[i * 4] = isInk ? 31 : 255;
    bytes[i * 4 + 1] = isInk ? 31 : 255;
    bytes[i * 4 + 2] = isInk ? 31 : 255;
    bytes[i * 4 + 3] = 255;
  }

  const sim = DustSimulation.create(
    [{
      originX: 4,
      originY: 64,
      widthPt: 16,
      heightPt: 8,
      pixelWidth: w,
      pixelHeight: h,
      bytesPerRow: w * 4,
      bytes,
      format: 'rgba',
      background: { r: 255, g: 255, b: 255, a: 255 },
    }],
    1.0,
    1,
    42,
  );
  assert.ok(sim !== null);
  assert.equal(sim.count, 64);
  assert.ok(sim.sweepPassedMs(0) > 0);
  assert.ok(sim.totalDurationMs > sim.sweepPassedMs(0));

  const outW = 100;
  const outH = 90;
  const rgba = new Uint8ClampedArray(outW * outH * 4);
  assert.equal(sim.renderRGBA(0, rgba, outW, outH), true);
  let nonZeroAtStart = 0;
  for (let i = 3; i < rgba.length; i += 4) {
    if (rgba[i] > 0) nonZeroAtStart++;
  }
  assert.ok(nonZeroAtStart > 0);

  // After totalDurationMs all particles have dissolved
  assert.equal(sim.renderRGBA(sim.totalDurationMs + 50, rgba, outW, outH), false);

  // stopAll makes simulation empty immediately (rollback)
  sim.stopAll();
  assert.equal(sim.isEmpty, true);
  assert.equal(sim.renderRGBA(0, rgba, outW, outH), false);
});
