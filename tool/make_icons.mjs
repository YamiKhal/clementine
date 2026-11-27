// Draws the Clementine mascot and writes:
//   assets/icon.png     1024px app icon (cream rounded background)
//   assets/icon_fg.png  1024px Android adaptive-icon foreground (transparent)
//   assets/tray.ico     Windows tray icon (16..256 px)
// No dependencies: tiny SDF rasterizer + PNG/ICO encoder.  Run: node tool/make_icons.mjs
import { deflateSync } from 'node:zlib';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'assets');
mkdirSync(outDir, { recursive: true });

const hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16) / 255);
const C = {
  cream: hex('#FBF5EE'),
  body: hex('#F39A45'),
  light: hex('#FFC98A'),
  line: hex('#6E4129'),
  leaf: hex('#8DB36B'),
  vein: hex('#6A9150'),
  eye: hex('#4A2F22'),
  blush: hex('#F07F6E'),
  white: [1, 1, 1],
};

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);

function inEllipse(x, y, cx, cy, rx, ry, rot = 0) {
  const c = Math.cos(rot), s = Math.sin(rot);
  const dx = x - cx, dy = y - cy;
  const u = dx * c + dy * s, v = -dx * s + dy * c;
  return (u * u) / (rx * rx) + (v * v) / (ry * ry) <= 1;
}
const inCircle = (x, y, cx, cy, r) => (x - cx) ** 2 + (y - cy) ** 2 <= r * r;
function inRoundRect(x, y, x0, y0, x1, y1, r) {
  const qx = Math.max(x0 + r - x, 0, x - (x1 - r));
  const qy = Math.max(y0 + r - y, 0, y - (y1 - r));
  return qx * qx + qy * qy <= r * r;
}
function distToSegment(x, y, ax, ay, bx, by) {
  const vx = bx - ax, vy = by - ay;
  const t = clamp(((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy), 0, 1);
  return Math.hypot(x - (ax + t * vx), y - (ay + t * vy));
}

/** Premultiplied RGBA of one sample point. (x,y) in unit square, y down. */
function scene(x, y, { bg, scale }) {
  let px = [0, 0, 0], pa = 0;
  const over = (col, a = 1) => {
    px = px.map((v, i) => col[i] * a + v * (1 - a));
    pa = a + pa * (1 - a);
  };

  if (bg && inRoundRect(x, y, 0, 0, 1, 1, 0.23)) over(C.cream);

  // content space
  const u = (x - 0.5) / scale + 0.5;
  const v = (y - 0.5) / scale + 0.5 + 0.03;
  const W = 0.026; // outline width

  // body
  const bx = 0.5, by = 0.58, br = 0.35;
  if (inCircle(u, v, bx, by, br + W)) over(C.line);
  if (inCircle(u, v, bx, by, br)) {
    const glow = clamp(1 - Math.hypot(u - 0.38, v - 0.44) / 0.34, 0, 1);
    over(mix(C.body, C.light, glow * 0.75));
    if (inEllipse(u, v, 0.335, 0.425, 0.055, 0.03, -0.7)) over(C.white, 0.75);
  }

  // stem
  if (inRoundRect(u, v, 0.475 - W / 2, 0.15, 0.525 + W / 2, 0.255, 0.03)) over(C.line);

  // leaf
  const lx = 0.635, ly = 0.205, rot = -0.45;
  if (inEllipse(u, v, lx, ly, 0.15 + W, 0.072 + W, rot)) over(C.line);
  if (inEllipse(u, v, lx, ly, 0.15, 0.072, rot)) {
    over(C.leaf);
    const c = Math.cos(rot), s = Math.sin(rot);
    if (distToSegment(u, v, lx - 0.11 * c, ly - 0.11 * s, lx + 0.11 * c, ly + 0.11 * s) < 0.009) {
      over(C.vein);
    }
  }

  // face
  for (const ex of [0.4, 0.6]) {
    if (inCircle(u, v, ex, 0.585, 0.04)) over(C.eye);
    if (inCircle(u, v, ex - 0.013, 0.57, 0.013)) over(C.white);
  }
  for (const cx of [0.305, 0.695]) {
    if (inEllipse(u, v, cx, 0.665, 0.056, 0.033)) over(C.blush, 0.55);
  }
  // smile: lower arc of a ring
  const d = Math.hypot(u - 0.5, v - 0.625);
  if (Math.abs(d - 0.05) < 0.0115 && v > 0.632) over(C.eye);

  return [...px, pa];
}

function render(size, opts) {
  const ss = size <= 64 ? 6 : size <= 256 ? 4 : 3;
  const buf = Buffer.alloc(size * size * 4);
  for (let py = 0; py < size; py++) {
    for (let pxl = 0; pxl < size; pxl++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < ss; sy++) {
        for (let sx = 0; sx < ss; sx++) {
          const s = scene((pxl + (sx + 0.5) / ss) / size, (py + (sy + 0.5) / ss) / size, opts);
          r += s[0]; g += s[1]; b += s[2]; a += s[3];
        }
      }
      const n = ss * ss;
      a /= n;
      const i = (py * size + pxl) * 4;
      if (a > 0) {
        buf[i] = Math.round(clamp(r / n / a, 0, 1) * 255);
        buf[i + 1] = Math.round(clamp(g / n / a, 0, 1) * 255);
        buf[i + 2] = Math.round(clamp(b / n / a, 0, 1) * 255);
      }
      buf[i + 3] = Math.round(a * 255);
    }
  }
  return buf;
}

const CRC = new Uint32Array(256).map((_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(buf) {
  let c = 0xffffffff;
  for (const byte of buf) c = CRC[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png(size, rgba) {
  const stride = size * 4;
  const raw = Buffer.alloc((stride + 1) * size);
  for (let y = 0; y < size; y++) rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr.set([8, 6, 0, 0, 0], 8);
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}
function ico(images) {
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(images.length, 4);
  const entries = [];
  let offset = 6 + 16 * images.length;
  for (const { size, data } of images) {
    const e = Buffer.alloc(16);
    e[0] = size >= 256 ? 0 : size;
    e[1] = size >= 256 ? 0 : size;
    e.writeUInt16LE(1, 4);
    e.writeUInt16LE(32, 6);
    e.writeUInt32LE(data.length, 8);
    e.writeUInt32LE(offset, 12);
    offset += data.length;
    entries.push(e);
  }
  return Buffer.concat([header, ...entries, ...images.map((i) => i.data)]);
}

writeFileSync(join(outDir, 'icon.png'), png(1024, render(1024, { bg: true, scale: 0.86 })));
writeFileSync(join(outDir, 'icon_fg.png'), png(1024, render(1024, { bg: false, scale: 0.6 })));
writeFileSync(
  join(outDir, 'tray.ico'),
  ico([16, 20, 24, 32, 48, 64, 256].map((s) => ({ size: s, data: png(s, render(s, { bg: false, scale: 1 })) }))),
);
console.log('icons written to', outDir);
