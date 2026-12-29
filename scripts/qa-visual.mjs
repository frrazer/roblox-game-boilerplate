// Visual regression for studio:test captures, in plain Node (zlib): no Pillow, no new dependency.
// A capture and its reference are both reduced to WIDTH px wide; a pixel changed when its largest channel delta
// exceeds PIXEL_TOLERANCE; the shot fails when more than MAX_RATIO of its pixels changed. Ported from Steal the
// Speed's tools/qa/visual_diff.py (same numbers).
import { deflateSync, inflateSync } from 'node:zlib';

export const WIDTH = 480; // small committed PNGs; enough to catch layout, colour and missing-art regressions
export const PIXEL_TOLERANCE = 24; // per-channel noise from lighting and antialiasing
export const MAX_RATIO = 0.03; // share of changed pixels that fails the shot

const SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const CHANNELS = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 };

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(bytes) {
  let c = 0xffffffff;
  for (const byte of bytes) c = CRC_TABLE[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

// { width, height, rgb: Uint8Array (3 bytes per pixel) }. 8-bit, non-interlaced PNGs (what Studio captures and
// encodePng write); alpha is composited over black.
export function decodePng(bytes) {
  if (!bytes.subarray(0, 8).equals(SIGNATURE)) throw new Error('not a PNG');
  let at = 8;
  let header;
  let palette;
  const data = [];
  while (at < bytes.length) {
    const length = bytes.readUInt32BE(at);
    const type = bytes.toString('latin1', at + 4, at + 8);
    const body = bytes.subarray(at + 8, at + 8 + length);
    if (type === 'IHDR') header = { width: body.readUInt32BE(0), height: body.readUInt32BE(4), depth: body[8], colour: body[9], interlace: body[12] };
    else if (type === 'PLTE') palette = body;
    else if (type === 'IDAT') data.push(body);
    else if (type === 'IEND') break;
    at += 12 + length;
  }
  if (!header) throw new Error('PNG without IHDR');
  const { width, height, depth, colour, interlace } = header;
  const channels = CHANNELS[colour];
  if (depth !== 8 || !channels || interlace !== 0) throw new Error(`unsupported PNG (bit depth ${depth}, colour type ${colour}, interlace ${interlace})`);
  const raw = inflateSync(Buffer.concat(data));
  const stride = width * channels;
  const pixels = new Uint8Array(stride * height);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    const out = y * stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= channels ? pixels[out + x - channels] : 0;
      const b = y > 0 ? pixels[out - stride + x] : 0;
      const c = x >= channels && y > 0 ? pixels[out - stride + x - channels] : 0;
      let predictor = 0;
      if (filter === 1) predictor = a;
      else if (filter === 2) predictor = b;
      else if (filter === 3) predictor = (a + b) >> 1;
      else if (filter === 4) {
        const p = a + b - c;
        const pa = Math.abs(p - a);
        const pb = Math.abs(p - b);
        const pc = Math.abs(p - c);
        predictor = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      } else if (filter !== 0) throw new Error(`bad PNG filter ${filter}`);
      pixels[out + x] = (line[x] + predictor) & 0xff;
    }
  }
  const rgb = new Uint8Array(width * height * 3);
  for (let i = 0; i < width * height; i++) {
    const p = i * channels;
    let r;
    let g;
    let b;
    let alpha = 255;
    if (colour === 3) [r, g, b] = [palette[pixels[p] * 3], palette[pixels[p] * 3 + 1], palette[pixels[p] * 3 + 2]];
    else if (channels <= 2) r = g = b = pixels[p];
    else [r, g, b] = [pixels[p], pixels[p + 1], pixels[p + 2]];
    if (channels === 2) alpha = pixels[p + 1];
    if (channels === 4) alpha = pixels[p + 3];
    rgb[i * 3] = (r * alpha) / 255;
    rgb[i * 3 + 1] = (g * alpha) / 255;
    rgb[i * 3 + 2] = (b * alpha) / 255;
  }
  return { width, height, rgb };
}

function chunk(type, body) {
  const out = Buffer.alloc(12 + body.length);
  out.writeUInt32BE(body.length, 0);
  out.write(type, 4, 'latin1');
  body.copy(out, 8);
  out.writeUInt32BE(crc32(out.subarray(4, 8 + body.length)), 8 + body.length);
  return out;
}

export function encodePng({ width, height, rgb }) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 2;
  const raw = Buffer.alloc((width * 3 + 1) * height);
  for (let y = 0; y < height; y++) Buffer.from(rgb.buffer, rgb.byteOffset + y * width * 3, width * 3).copy(raw, y * (width * 3 + 1) + 1);
  return Buffer.concat([SIGNATURE, chunk('IHDR', header), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// Area-average reduction to `width` px wide (nearest neighbour when the source is narrower).
export function reduce(image, width = WIDTH) {
  const height = Math.max(1, Math.round((image.height * width) / image.width));
  const rgb = new Uint8Array(width * height * 3);
  const sx = image.width / width;
  const sy = image.height / height;
  for (let y = 0; y < height; y++) {
    const y0 = Math.floor(y * sy);
    const y1 = Math.max(y0 + 1, Math.floor((y + 1) * sy));
    for (let x = 0; x < width; x++) {
      const x0 = Math.floor(x * sx);
      const x1 = Math.max(x0 + 1, Math.floor((x + 1) * sx));
      const sum = [0, 0, 0];
      for (let yy = y0; yy < y1; yy++) for (let xx = x0; xx < x1; xx++) for (let c = 0; c < 3; c++) sum[c] += image.rgb[(yy * image.width + xx) * 3 + c];
      const n = (y1 - y0) * (x1 - x0);
      for (let c = 0; c < 3; c++) rgb[(y * width + x) * 3 + c] = Math.round(sum[c] / n);
    }
  }
  return { width, height, rgb };
}

// The committed reference for a capture: the capture reduced, as PNG bytes.
export const referenceBytes = (captureBytes) => encodePng(reduce(decodePng(captureBytes)));

// Compares a capture (full size) with its reference (already reduced). Returns { status, ratio, diff? } where
// diff is a PNG of the reduced capture with changed pixels in magenta.
export function compare(captureBytes, referenceBytesIn) {
  const a = reduce(decodePng(captureBytes));
  const b = decodePng(referenceBytesIn);
  if (a.width !== b.width || a.height !== b.height) return { status: 'fail', reason: `size ${a.width}x${a.height} != reference ${b.width}x${b.height}` };
  const marked = new Uint8Array(a.rgb);
  let changed = 0;
  for (let i = 0; i < a.width * a.height; i++) {
    const p = i * 3;
    const delta = Math.max(Math.abs(a.rgb[p] - b.rgb[p]), Math.abs(a.rgb[p + 1] - b.rgb[p + 1]), Math.abs(a.rgb[p + 2] - b.rgb[p + 2]));
    if (delta > PIXEL_TOLERANCE) {
      changed++;
      marked.set([255, 0, 255], p);
    }
  }
  const ratio = Math.round((changed / (a.width * a.height)) * 1e5) / 1e5;
  return { status: ratio <= MAX_RATIO ? 'pass' : 'fail', ratio, diff: changed ? encodePng({ ...a, rgb: marked }) : null };
}
