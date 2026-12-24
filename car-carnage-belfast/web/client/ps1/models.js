// Car Carnage: Belfast Edition - low-poly models, all built in code: the arenas and their landmarks, the
// cars with their guns and damage, and the bits that come off them.

import { Batch } from './gl.js';
import { TILE, sub } from './textures.js';
import { wallTop, RAMP_H } from './heights.js';

const TAU = Math.PI * 2;
const SUN = (() => { const v = [-0.42, -0.36, 0.83], l = Math.hypot(...v); return v.map((q) => q / l); })();
export function light(nx, ny, nz) {
  const d = Math.max(0, nx * SUN[0] + ny * SUN[1] + nz * SUN[2]), b = Math.max(0, ny) * 0.16;
  return [0.56 + d * 0.86 + b, 0.53 + d * 0.72 + b, 0.62 + d * 0.5 + b];
}
export function hexRgb(h) { const m = /^#?([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(h || ''); return m ? [1, 2, 3].map((i) => parseInt(m[i], 16) / 255) : [0.7, 0.7, 0.7]; }
function rngOf(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

// ---------------------------------------------------------------- building blocks for the static world
class Build {
  constructor(batch) { this.b = batch; }
  col(n, tint, k = 1) { const l = light(...n); return [l[0] * tint[0] * k, l[1] * tint[1] * k, l[2] * tint[2] * k, 1]; }
  quad(a, b, c, d, n, tile, tint = [1, 1, 1], k = 1) { this.b.quad(a, b, c, d, Array.isArray(tile) ? tile : TILE[tile], this.col(n, tint, k)); }
  // an upright face from (x0,y0) to (x1,y1), split into tiles; darker towards the ground like baked occlusion
  wall(x0, y0, x1, y1, z0, z1, n, tile, tint = [1, 1, 1], uw = 1.25, uh = 1.25) {
    const len = Math.hypot(x1 - x0, y1 - y0), cols = Math.max(1, Math.round(len / uw)), rows = Math.max(1, Math.round((z1 - z0) / uh));
    for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
      const a = c / cols, b = (c + 1) / cols, za = z0 + (z1 - z0) * r / rows, zb = z0 + (z1 - z0) * (r + 1) / rows;
      const t = typeof tile === 'function' ? tile(c, r, cols, rows) : tile; if (!t) continue;
      this.quad([x0 + (x1 - x0) * a, y0 + (y1 - y0) * a, zb], [x0 + (x1 - x0) * b, y0 + (y1 - y0) * b, zb], [x0 + (x1 - x0) * b, y0 + (y1 - y0) * b, za], [x0 + (x1 - x0) * a, y0 + (y1 - y0) * a, za], n, t, tint, r === 0 ? 0.88 : 1);
    }
  }
  floor(x, y, w, h, z, tile, tint, u = 1.5) {
    const cols = Math.max(1, Math.round(w / u)), rows = Math.max(1, Math.round(h / u));
    for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) { const xa = x + w * c / cols, xb = x + w * (c + 1) / cols, ya = y + h * r / rows, yb = y + h * (r + 1) / rows; this.quad([xa, ya, z], [xb, ya, z], [xb, yb, z], [xa, yb, z], [0, 0, 1], tile, tint); }
  }
  box(x, y, w, h, z0, z1, side, top, tint = [1, 1, 1], uw, uh) {
    this.wall(x, y + h, x + w, y + h, z0, z1, [0, 1, 0], side, tint, uw, uh); this.wall(x + w, y, x, y, z0, z1, [0, -1, 0], side, tint, uw, uh);
    this.wall(x + w, y + h, x + w, y, z0, z1, [1, 0, 0], side, tint, uw, uh); this.wall(x, y, x, y + h, z0, z1, [-1, 0, 0], side, tint, uw, uh);
    if (top) this.floor(x, y, w, h, z1, top, tint);
  }
  prism(cx, cy, r, n, z0, z1, side, top, tint = [1, 1, 1], r2 = r, rot = 0, from = 0, to = n) {
    for (let i = from; i < to; i++) {
      const a = rot + i / n * TAU, b = rot + (i + 1) / n * TAU, m = (a + b) / 2, nz = (r - r2) / Math.max(0.01, z1 - z0), l = Math.hypot(1, nz);
      this.quad([cx + Math.cos(a) * r2, cy + Math.sin(a) * r2, z1], [cx + Math.cos(b) * r2, cy + Math.sin(b) * r2, z1], [cx + Math.cos(b) * r, cy + Math.sin(b) * r, z0], [cx + Math.cos(a) * r, cy + Math.sin(a) * r, z0], [Math.cos(m) / l, Math.sin(m) / l, nz / l], side, tint);
      if (top && r2 > 0.01) this.quad([cx, cy, z1], [cx + Math.cos(a) * r2, cy + Math.sin(a) * r2, z1], [cx + Math.cos(b) * r2, cy + Math.sin(b) * r2, z1], [cx, cy, z1], [0, 0, 1], top, tint);
    }
  }
  dome(cx, cy, r, z, h, tile, tint = [1, 1, 1], n = 10, from = 0, to = n) { const st = 4; for (let i = 0; i < st; i++) { const a = i / st * Math.PI / 2, b = (i + 1) / st * Math.PI / 2; this.prism(cx, cy, Math.cos(a) * r, n, z + Math.sin(a) * h, z + Math.sin(b) * h, tile, null, tint, Math.cos(b) * r, 0, from, to); } }
  // a pitched roof along the longer side
  gable(x, y, w, h, z, rise, tile, end, tint = [1, 1, 1]) {
    const o = 0.06, along = w >= h, L = along ? w : h, n = Math.max(1, Math.round(L / 1.25));
    for (let i = 0; i < n; i++) {
      const a = i / n, b = (i + 1) / n;
      if (along) { const xa = x + w * a, xb = x + w * b, ym = y + h / 2; this.quad([xa, ym, z + rise], [xb, ym, z + rise], [xb, y + h + o, z - 0.03], [xa, y + h + o, z - 0.03], [0, 0.6, 0.8], tile, tint); this.quad([xb, ym, z + rise], [xa, ym, z + rise], [xa, y - o, z - 0.03], [xb, y - o, z - 0.03], [0, -0.6, 0.8], tile, tint); }
      else { const ya = y + h * a, yb = y + h * b, xm = x + w / 2; this.quad([xm, ya, z + rise], [xm, yb, z + rise], [x + w + o, yb, z - 0.03], [x + w + o, ya, z - 0.03], [0.6, 0, 0.8], tile, tint); this.quad([xm, yb, z + rise], [xm, ya, z + rise], [x - o, ya, z - 0.03], [x - o, yb, z - 0.03], [-0.6, 0, 0.8], tile, tint); }
    }
    if (along) for (const [xx, nx] of [[x, -1], [x + w, 1]]) this.quad([xx, y + h / 2, z + rise], [xx, y + h / 2, z + rise], [xx, y + h, z], [xx, y, z], [nx, 0, 0], end, tint);
    else for (const [yy, ny] of [[y, -1], [y + h, 1]]) this.quad([x + w / 2, yy, z + rise], [x + w / 2, yy, z + rise], [x + w, yy, z], [x, yy, z], [0, ny, 0], end, tint);
  }
  // walls bombed down to a broken top edge, open to the sky
  ruin(x, y, w, h, z, tile, rng, tint = [1, 1, 1]) {
    const run = (x0, y0, x1, y1, n) => { const len = Math.hypot(x1 - x0, y1 - y0), c = Math.max(2, Math.round(len / 0.7)); let ph = 0.45 + rng() * 0.55; for (let i = 0; i < c; i++) { const nh = i === c - 1 ? 0.6 + rng() * 0.4 : 0.22 + rng() * 0.8, a = i / c, b = (i + 1) / c; this.quad([x0 + (x1 - x0) * a, y0 + (y1 - y0) * a, z * ph], [x0 + (x1 - x0) * b, y0 + (y1 - y0) * b, z * nh], [x0 + (x1 - x0) * b, y0 + (y1 - y0) * b, 0], [x0 + (x1 - x0) * a, y0 + (y1 - y0) * a, 0], n, tile, tint); ph = nh; } };
    run(x, y + h, x + w, y + h, [0, 1, 0]); run(x + w, y, x, y, [0, -1, 0]); run(x + w, y + h, x + w, y, [1, 0, 0]); run(x, y, x, y + h, [-1, 0, 0]);
    this.floor(x, y, w, h, 0.03, 'charred', tint);
    for (let i = 0; i < Math.min(16, w * h * 1.2); i++) this.chunk(x + 0.2 + rng() * (w - 0.4), y + 0.2 + rng() * (h - 0.4), 0.14 + rng() * 0.22, tile, rng, tint);
  }
  chunk(x, y, s, tile, rng, tint) { const a = rng() * TAU; this.prism(x, y, s, 4, 0, s * (0.5 + rng() * 0.8), tile, tile, tint, s * (0.4 + rng() * 0.4), a); }
  cross(x, y, w, h, tile, tint = [1, 1, 1], z = 0) { for (const a of [0.5, 2.07]) { const dx = Math.cos(a) * w / 2, dy = Math.sin(a) * w / 2; this.quad([x - dx, y - dy, z + h], [x + dx, y + dy, z + h], [x + dx, y + dy, z], [x - dx, y - dy, z], [0, 0, 1], tile, tint, 0.8); } }
}
function boundsOf(w) { if (w.kind === 'circle') return { x: w.x - w.r, y: w.y - w.r, w: w.r * 2, h: w.r * 2 }; if (w.kind === 'poly') { const xs = w.pts.map((p) => p[0]), ys = w.pts.map((p) => p[1]); return { x: Math.min(...xs), y: Math.min(...ys), w: Math.max(...xs) - Math.min(...xs), h: Math.max(...ys) - Math.min(...ys) }; } return w; }

function buildWall(B, w, breached, map) {
  const rng = rngOf((w.id + 1) * 7331), b = boundsOf(w), z = wallTop(w);
  const hurt = w.maxDp < 9999 ? 1 - Math.max(0, w.dp) / w.maxDp : 0, k = 1 - Math.min(0.45, hurt * 0.5), tint = [k, k, k];
  if (breached) {
    const tile = { shop: 'brick', ruin: 'brick', peacewall: 'corrug', wreck: 'charred', barrier: 'concrete', lowwall: 'concrete', bonfire: 'wood', bigfish: 'fish', lamp: 'gun', tree: 'wood' }[w.style] || 'rock';
    const n = Math.min(26, Math.max(4, b.w * b.h * 5)); for (let i = 0; i < n; i++) B.chunk(b.x + rng() * b.w, b.y + rng() * b.h, (w.r && w.r < 0.2 ? 0.05 : 0.1) + rng() * 0.12, rng() < 0.7 ? tile : 'charred', rng, [0.85, 0.85, 0.85]);
    return;
  }
  switch (w.style) {
    case 'building':
      if (w.name === 'the Obel') { B.box(b.x, b.y, b.w, b.h, 0, z, 'tower', 'concrete'); B.box(b.x + 0.6, b.y + 0.6, b.w - 1.2, b.h - 1.2, z, z + 0.7, 'concrete', 'concrete'); }
      else { B.box(b.x, b.y, b.w, b.h, 0, z, (c, r) => (r === 0 ? 'shop' : 'brickwin'), 'slate', tint); B.box(b.x + b.w * 0.2, b.y + b.h * 0.25, 0.5, 0.5, z, z + 0.4, 'brick', 'concrete'); B.box(b.x + b.w * 0.65, b.y + b.h * 0.35, 0.8, 0.5, z, z + 0.25, 'corrug', 'corrug'); }
      break;
    case 'ruin':
      if (w.name === 'paint hall') { B.box(b.x, b.y, b.w, b.h, 0, z * 0.8, 'corrug', null, tint, 1.4, 1.4); B.gable(b.x, b.y, b.w, b.h, z * 0.8, z * 0.3, 'corrug', 'corrug', tint); }
      else if (/chapel|mission/.test(w.name)) { B.box(b.x, b.y, b.w, b.h, 0, 1.1, (c, r, n) => (c === 1 && n > 2 ? 'mural' : 'stonewin'), null, tint, 1.1, 1.1); B.gable(b.x, b.y, b.w, b.h, 1.1, 0.75, 'slate', 'stone', tint); B.box(b.x + 0.1, b.y + b.h / 2 - 0.35, 0.7, 0.7, 0, 2.2, 'stone', 'stone', tint); B.prism(b.x + 0.45, b.y + b.h / 2, 0.5, 4, 2.2, 3.1, 'slate', null, tint, 0.02, Math.PI / 4); }
      else if (/Wing/.test(w.name)) { B.box(b.x, b.y, b.w, b.h, 0, 1.5, 'stonewin', null, [0.8 * k, 0.76 * k, 0.72 * k], 1, 1.5); B.gable(b.x, b.y, b.w, b.h, 1.5, 0.5, 'slate', 'stone', tint); }
      else B.ruin(b.x, b.y, b.w, b.h, z, /City Hall|Lanyon|lodge|gate/.test(w.name) ? 'stonewin' : 'brickwin', rng, tint);
      break;
    case 'shop':
      if (w.name === 'terrace') { B.box(b.x, b.y, b.w, b.h, 0, 1.0, 'terrace', null, [tint[0] * (0.85 + rng() * 0.3), tint[1] * (0.85 + rng() * 0.25), tint[2] * (0.85 + rng() * 0.3)], 1.5, 1); B.gable(b.x, b.y, b.w, b.h, 1.0, 0.42, 'slate', 'brick', tint); B.box(b.x + 0.1, b.y + b.h / 2 - 0.12, 0.28, 0.24, 1.2, 1.62, 'brick', 'charred', tint); }
      else { B.box(b.x, b.y, b.w, b.h, 0, 1.5, (c, r) => (r === 0 ? 'shop' : 'brickwin'), 'slate', tint, 1.2, 0.75); }
      break;
    case 'lowwall': B.box(b.x, b.y, b.w, b.h, 0, z, 'concrete', 'concrete', tint, 1, 0.3); break;
    case 'barrier': B.box(b.x, b.y, b.w, b.h, 0, z, 'barrier', 'barrier', tint, 0.8, 0.4); break;
    case 'lamp': { const a = (w.id * 2.4) % TAU; B.prism(w.x, w.y, 0.055, 4, 0, 1.55, 'gun', null, [0.8, 0.8, 0.8], 0.035); B.quad([w.x, w.y, 1.6], [w.x + Math.cos(a) * 0.4, w.y + Math.sin(a) * 0.4, 1.68], [w.x + Math.cos(a) * 0.4, w.y + Math.sin(a) * 0.4, 1.6], [w.x, w.y, 1.5], [0, 0, 1], 'gun'); break; }
    case 'tree': B.prism(w.x, w.y, 0.11, 5, 0, 0.7, 'wood', null, [0.7, 0.65, 0.6], 0.07); B.cross(w.x, w.y, 1.9, 1.9, 'tree', [1.1, 1.05, 1], 0.05); { const z = 1.25, r = 0.95, x = w.x, y = w.y; for (const a of [0.4, 2.5]) { const c = Math.cos(a) * r, d = Math.sin(a) * r; B.quad([x - c + d, y - d - c, z], [x + c + d, y + d - c, z], [x + c - d, y + d + c, z], [x - c - d, y - d + c, z], [0, 0, 1], sub('tree', 0.05, 0.02, 0.95, 0.62), [1, 0.95, 0.85]); } } break;
    case 'peacewall': B.box(b.x, b.y, b.w, b.h, 0, 1.15, 'peace', 'concrete', tint, 1.15, 1.15); { const v = b.h > b.w; if (v) B.wall(b.x + b.w / 2, b.y, b.x + b.w / 2, b.y + b.h, 1.15, 1.7, [1, 0, 0.3], 'mesh', tint, 0.6, 0.6); else B.wall(b.x, b.y + b.h / 2, b.x + b.w, b.y + b.h / 2, 1.15, 1.7, [0, 1, 0.3], 'mesh', tint, 0.6, 0.6); } break;
    case 'wreck': wreckProp(B, w, b, rng, tint); break;
    case 'craneleg': { // the four feet lean in to meet the beam
      const d = (map.deco || []).filter((q) => q.type === 'crane').sort((p, q) => Math.abs(p.x - w.x) - Math.abs(q.x - w.x))[0]; const tx = d ? d.x + Math.sign(w.x - d.x) * 0.5 : w.x;
      B.prism(w.x, w.y, w.r, 8, 0, 0.7, 'hazard', 'gantry', [1, 1, 1], w.r * 0.92, Math.PI / 8); const s = 0.3, n = 6;
      for (let i = 0; i < n; i++) { const xa = w.x + (tx - w.x) * i / n, xb = w.x + (tx - w.x) * (i + 1) / n, za = 0.7 + (z - 0.7) * i / n, zb = 0.7 + (z - 0.7) * (i + 1) / n; for (const [dx, dy, ex, ey, nn] of [[-s, s, s, s, [0, 1, 0]], [s, -s, -s, -s, [0, -1, 0]], [s, s, s, -s, [1, 0, 0]], [-s, -s, -s, s, [-1, 0, 0]]]) B.quad([xb + dx, w.y + dy, zb], [xb + ex, w.y + ey, zb], [xa + ex, w.y + ey, za], [xa + dx, w.y + dy, za], nn, 'gantry'); }
      break; }
    case 'titanic': { // four ship's prows round a glass core, the way the real one is
      B.prism(w.x, w.y, w.r * 0.62, 8, 0, 3.4, 'tower', 'concrete');
      for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + Math.PI / 4, c = Math.cos(a), s = Math.sin(a), P = (f, l, zz) => [w.x + c * f - s * l, w.y + s * f + c * l, zz], r = w.r;
        for (const sd of [-1, 1]) { const n = [c * 0.5 - s * sd * 0.86, s * 0.5 + c * sd * 0.86, 0.1]; for (let q = 0; q < 3; q++) { const za = q * 1.45, zb = (q + 1) * 1.45, fa = r * (0.98 + q * 0.1), fb = r * (0.98 + (q + 1) * 0.1), la = r * 0.5, lb = r * 0.5; B.quad(P(r * 0.25, sd * lb, zb), P(fb, 0, zb), P(fa, 0, za), P(r * 0.25, sd * la, za), n, 'shard'); } }
        B.quad(P(r * 0.25, -r * 0.5, 4.35), P(r * 1.28, 0, 4.35), P(r * 1.28, 0, 4.35), P(r * 0.25, r * 0.5, 4.35), [0, 0, 1], 'shard'); }
      break; }
    case 'cityhall': B.box(b.x, b.y, b.w, b.h, 0, z, (c, r) => (r === 0 ? 'stonewin' : 'column'), 'copper', [1.12, 1.12, 1.08], 1.2, 1.3); for (const [cx, cy] of [[0.55, 0.55], [b.w - 0.55, 0.55], [0.55, b.h - 0.55], [b.w - 0.55, b.h - 0.55]]) { B.prism(b.x + cx, b.y + cy, 0.5, 8, z, z + 0.7, 'column', null); B.dome(b.x + cx, b.y + cy, 0.5, z + 0.7, 0.55, 'copper', [1, 1, 1], 8); } break;
    case 'statue':
      if (w.name === 'castle tower') { B.prism(w.x, w.y, w.r, 8, 0, 3.1, 'stonewin', null); B.prism(w.x, w.y, w.r * 1.15, 8, 3.1, 4, 'slate', null, [1, 1, 1], 0.02); }
      else { B.box(w.x - w.r, w.y - w.r, w.r * 2, w.r * 2, 0, 0.35, 'stone', 'stone'); B.box(w.x - w.r * 0.55, w.y - w.r * 0.55, w.r * 1.1, w.r * 1.1, 0.35, 0.95, 'stone', 'stone', [1.1, 1.1, 1.1]); B.prism(w.x, w.y, 0.13, 5, 0.95, 1.45, 'copper', 'copper', [0.7, 0.8, 0.75], 0.1); B.prism(w.x, w.y, 0.07, 5, 1.45, 1.6, 'copper', 'copper', [0.7, 0.8, 0.75]); B.box(w.x + 0.06, w.y - 0.03, 0.3, 0.06, 1.34, 1.4, 'copper', 'copper', [0.7, 0.8, 0.75]); }
      break;
    case 'clock': { // the Albert Clock, still leaning
      const r = w.r * 0.8, lean = 0.05, st = 5; for (let i = 0; i < st; i++) { const za = i * 0.8, zb = za + 0.8, xa = za * lean, xb = zb * lean, face = i === st - 1 ? 'clock' : i === 0 ? 'stone' : 'stonewin'; for (const [dx, dy, ex, ey, n] of [[-r, r, r, r, [0, 1, 0]], [r, -r, -r, -r, [0, -1, 0]], [r, r, r, -r, [1, 0, 0]], [-r, -r, -r, r, [-1, 0, 0]]]) B.quad([w.x + xb + dx, w.y + dy, zb], [w.x + xb + ex, w.y + ey, zb], [w.x + xa + ex, w.y + ey, za], [w.x + xa + dx, w.y + dy, za], n, face); }
      B.prism(w.x + 0.2, w.y, r * 1.45, 4, 4, 5.3, 'slate', null, [1, 1, 1], 0.02, Math.PI / 4); break; }
    case 'waterfront': B.prism(w.x, w.y, w.r, 14, 0, 0.75, 'shop', null); B.prism(w.x, w.y, w.r * 0.96, 14, 0.75, 1.7, 'tower', null); B.prism(w.x, w.y, w.r * 1.08, 14, 1.7, 1.8, 'copper', null); B.prism(w.x, w.y, w.r * 1.08, 14, 1.8, 2.3, 'copper', 'copper', [1, 1, 1], w.r * 0.4); break;
    case 'bigfish': { const cx = b.x + b.w / 2, cy = b.y + b.h / 2, L = b.w / 2, st = [[-L, 0.03, 0.34, 0.4], [-L * 0.75, 0.2, 0.14, 0.62], [-L * 0.2, 0.3, 0.05, 0.78], [L * 0.35, 0.2, 0.16, 0.62], [L * 0.65, 0.05, 0.3, 0.46], [L, 0.03, 0.12, 0.72]]; for (let i = 0; i < st.length - 1; i++) { const [xa, ha, la, ta] = st[i], [xb, hb, lb, tb] = st[i + 1], ma = (la + ta) / 2, mb = (lb + tb) / 2; for (const s of [-1, 1]) { B.quad([cx + xa, cy, ta], [cx + xb, cy, tb], [cx + xb, cy + s * hb, mb], [cx + xa, cy + s * ha, ma], [0, s * 0.6, 0.8], 'fish', tint); B.quad([cx + xa, cy + s * ha, ma], [cx + xb, cy + s * hb, mb], [cx + xb, cy, lb], [cx + xa, cy, la], [0, s * 0.8, -0.4], 'fish', tint); } } break; }
    case 'bonfire': for (let i = 0; i < 6; i++) B.prism(w.x, w.y, w.r * (0.95 - i * 0.12), 6, i * 0.3, i * 0.3 + 0.24, 'wood', 'wood', tint, w.r * (0.9 - i * 0.12), i * 0.4); break;
    case 'boulder': { const n = 7, r = w.r; B.prism(w.x, w.y, r * 0.95, n, 0, z * 0.55, 'rock', null, tint, r * 1.02, w.x); B.prism(w.x, w.y, r * 1.02, n, z * 0.55, z, 'rock', 'rock', tint, r * 0.5, w.x); break; }
    case 'cliff': { const cx = 22, st = [[1, 0], [0.9, 2.1], [0.68, 3.3], [0.34, 4.3]]; const at = (p, f) => [cx + (p[0] - cx) * f, p[1] * f - (1 - f) * 1.5]; for (let s = 0; s < 3; s++) for (let i = 1; i < w.pts.length; i++) { const p = w.pts[i], q = w.pts[(i + 1) % w.pts.length]; const n0 = [q[1] - p[1], -(q[0] - p[0])], l = Math.hypot(...n0) || 1; const [f, zf] = st[s], [g, zg] = st[s + 1], c = Math.max(1, Math.round(l / 1.6)); for (let k2 = 0; k2 < c; k2++) { const la = (t) => [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t], u = la(k2 / c), v = la((k2 + 1) / c); const A = at(u, g), D = at(u, f), C = at(v, f), E = at(v, g); B.quad([...A, zg + rng() * 0.0], [...E, zg], [...C, zf], [...D, zf], [-n0[0] / l * 0.7, Math.abs(n0[1] / l) * 0.7, 0.6], 'cliff', [1.15, 1.1, 1]); } } B.floor(cx - 3.2, -1.4, 6.4, 1.6, 4.3, 'cliff', [1.2, 1.2, 1]); break; }
    case 'castle': B.box(b.x, b.y, b.w, b.h, 0, 2.3, (c, r) => (r === 0 ? 'stone' : 'stonewin'), 'slate', [1.05, 0.98, 0.9], 1.2, 1.15); for (let x = 0; x < b.w - 0.1; x += 0.5) for (const yy of [b.y, b.y + b.h - 0.2]) B.box(b.x + x, yy, 0.27, 0.2, 2.3, 2.52, 'stone', 'stone'); for (const [cx, cy] of [[0, 0], [b.w, 0], [0, b.h], [b.w, b.h]]) { B.prism(b.x + cx, b.y + cy, 0.45, 7, 0, 2.9, 'stone', null); B.prism(b.x + cx, b.y + cy, 0.55, 7, 2.9, 3.7, 'slate', null, [1, 1, 1], 0.02); } break;
    case 'parliament': B.box(b.x, b.y, b.w, b.h, 0, z, (c, r) => (r === 0 ? 'stonewin' : 'column'), 'concrete', [1.3, 1.28, 1.22], 1.2, 1.45); { const cy = b.y + b.h / 2; B.box(b.x - 0.5, cy - 1.7, 0.6, 3.4, 0, 2.7, 'column', 'concrete', [1.35, 1.32, 1.25], 1.1, 2.7); B.gable(b.x - 0.6, cy - 1.8, 1.2, 3.6, 2.7, 0.01, 'concrete', 'stone'); B.quad([b.x - 0.55, cy, 3.6], [b.x - 0.55, cy, 3.6], [b.x - 0.55, cy + 1.8, 2.75], [b.x - 0.55, cy - 1.8, 2.75], [-1, 0, 0.2], 'stone', [1.35, 1.3, 1.25]); B.box(b.x + b.w / 2 - 0.8, cy - 0.8, 1.6, 1.6, z, z + 0.8, 'column', 'copper'); } break;
    case 'hub': B.prism(w.x, w.y, w.r, 10, 0, 1.3, 'stonewin', null, [0.95, 0.9, 0.85]); B.prism(w.x, w.y, w.r, 10, 1.3, 1.9, 'stone', null, [0.95, 0.9, 0.85]); B.prism(w.x, w.y, w.r * 1.05, 10, 1.9, 2.7, 'slate', null, [1, 1, 1], w.r * 0.35); B.prism(w.x, w.y, w.r * 0.35, 8, 2.7, 3.2, 'tower', 'copper'); break;
    case 'tower': B.prism(w.x, w.y, w.r * 0.7, 6, 0, 1.9, 'concrete', null); B.prism(w.x, w.y, w.r, 6, 1.9, 2.5, 'glass', null, [1.4, 1.4, 1.4]); B.prism(w.x, w.y, w.r * 1.15, 6, 2.5, 2.8, 'corrug', 'corrug', [1, 1, 1], 0.1); break;
    default: if (w.kind === 'circle') B.prism(w.x, w.y, w.r, 8, 0, z, 'concrete', 'concrete', tint); else B.box(b.x, b.y, b.w, b.h, 0, z, 'concrete', 'concrete', tint);
  }
}
function wreckProp(B, w, b, rng, tint) {
  const cy = b.y + b.h / 2, n = w.name || '';
  if (n === 'container') { B.box(b.x, b.y, b.w, b.h, 0, 0.72, 'container', 'corrug', tint, 0.75, 0.72); if (w.id % 2) B.box(b.x + 0.15, b.y + 0.06, b.w * 0.85, b.h * 0.85, 0.72, 1.4, 'corrug', 'corrug', [0.7, 0.9, 1.15], 0.75, 0.7); return; }
  if (n === 'crashed helicopter') { B.prism(b.x + 0.7, cy, 0.42, 7, 0, 0.62, 'corrug', 'glass', [0.7, 0.8, 0.7], 0.3); B.box(b.x + 1, cy - 0.12, 1.9, 0.24, 0.24, 0.44, 'corrug', 'corrug', [0.7, 0.8, 0.7]); B.box(b.x + 2.75, cy - 0.04, 0.2, 0.08, 0.3, 0.85, 'corrug', 'corrug', [0.7, 0.8, 0.7]); for (const a of [0.4, 2.1, 3.6, 5.2]) B.quad([b.x + 0.7, cy, 0.68], [b.x + 0.7 + Math.cos(a) * 1.5, cy + Math.sin(a) * 1.5, 0.5 + rng() * 0.3], [b.x + 0.7 + Math.cos(a + 0.08) * 1.5, cy + Math.sin(a + 0.08) * 1.5, 0.5], [b.x + 0.7, cy + 0.08, 0.66], [0, 0, 1], 'gun'); return; }
  if (/bus|Glider/.test(n)) { const z = wallTop(w); B.box(b.x, b.y, b.w, b.h, 0.12, z, 'bus', 'charred', tint, 1.4, 1); B.box(b.x + 0.1, b.y + 0.08, b.w - 0.2, b.h - 0.16, 0, 0.12, 'charred', null); return; }
  // cars that never got out
  const L = b.w, W = b.h, t = /ministerial|taxi/.test(n) ? [0.32, 0.32, 0.34] : [0.8, 0.8, 0.85]; B.box(b.x, b.y, L, W, 0.05, 0.24, 'rust', 'charred', t, 1.2, 0.3); B.prism(b.x + L * 0.46, cy, L * 0.36, 4, 0.24, 0.42, 'charred', 'charred', t, L * 0.26, Math.PI / 4);
}

// ---------------------------------------------------------------- the whole arena
export function buildArena(map, walls, breached) {
  const solid = new Batch(1 << 18), over = new Batch(1 << 14), B = new Build(solid), O = new Build(over), W = map.width, H = map.height;
  for (const w of walls) buildWall(B, w, breached.has(w.id), map);
  // ramps
  for (const t of map.terrain) {
    if (t.type === 'ramp') {
      const c = Math.round(Math.cos(t.angle)), s = Math.round(Math.sin(t.angle)), cx = t.x + t.w / 2, cy = t.y + t.h / 2, L = (c ? t.w : t.h) / 2, D = (c ? t.h : t.w) / 2, n = 2;
      const P = (f, l, z) => [cx + c * f - s * l, cy + s * f + c * l, z], h = (f) => (f + L) / (2 * L) * RAMP_H + 0.01;
      for (let i = 0; i < n; i++) { const fa = -L + 2 * L * i / n, fb = -L + 2 * L * (i + 1) / n; for (const m of [-1, 0]) { const la = m * D, lb = (m + 1) * D; B.quad(P(fa, la, h(fa)), P(fb, la, h(fb)), P(fb, lb, h(fb)), P(fa, lb, h(fa)), [-c * 0.2, -s * 0.2, 0.96], 'ramp', [1.15, 1.15, 1.1]); } }
      for (const m of [-1, 1]) B.quad(P(-L, m * D, 0), P(L, m * D, RAMP_H), P(L, m * D, 0), P(-L, m * D, 0), [-s * m, c * m, 0], 'hazard'); B.quad(P(L, -D, RAMP_H), P(L, D, RAMP_H), P(L, D, 0), P(L, -D, 0), [c, s, 0], 'hazard');
    } else if (t.type === 'rubble' || t.type === 'debris') {
      const rng = rngOf(t.id * 91 + 3), b = boundsOf(t), n = Math.min(46, b.w * b.h * (t.type === 'rubble' ? 2.4 : 5));
      for (let i = 0; i < n; i++) { const x = b.x + rng() * b.w, y = b.y + rng() * b.h; if (t.kind === 'circle' && Math.hypot(x - t.x, y - t.y) > t.r) continue; B.chunk(x, y, 0.05 + rng() * 0.12, rng() < 0.5 ? 'brick' : rng() < 0.5 ? 'rock' : 'rust', rng, [0.85, 0.85, 0.85]); }
    }
  }
  for (const d of map.deco || []) {
    const rng = rngOf(Math.round(d.x * 31 + d.y * 7));
    if (d.type === 'crane') { // the gantry beam overhead, on its own mesh so it can go see-through from above
      const z = 7.4, y0 = d.y - 6.6, y1 = d.y + 6.6, h = 1.1, w = 0.85; O.box(d.x - w / 2, y0, w, y1 - y0, z, z + h, (c, r, n) => (c === (n >> 1) || c === 1 ? 'gantrysign' : 'gantry'), 'gantry', [1.15, 1.15, 1.1], 1.1, 1.1); O.floor(d.x - w / 2, y0, w, y1 - y0, z, 'gantry', [0.5, 0.5, 0.55]); O.box(d.x - 0.6, d.y - 1.5, 1.2, 1, z - 0.5, z, 'hazard', null); O.box(d.x - 0.05, d.y - 1.05, 0.1, 0.1, 3.6, z - 0.5, 'gun', null); O.prism(d.x, d.y - 1, 0.18, 5, 3.3, 3.6, 'hazard', null);
    } else if (d.type === 'dome') { B.prism(d.x, d.y, d.r, 12, 2.6, 3.7, 'column', null, [1.1, 1.1, 1.05]); B.dome(d.x, d.y, d.r, 3.7, 1.7, 'copper', [1.1, 1.1, 1.05], 12, 2, 10); B.prism(d.x, d.y, d.r * 0.94, 12, 3.6, 3.72, 'charred', 'charred'); }
    else if (d.type === 'gorse') for (let i = 0; i < d.r * 6; i++) B.cross(d.x + (rng() - 0.5) * d.r * 2, d.y + (rng() - 0.5) * d.r * 2, 0.55 + rng() * 0.3, 0.42 + rng() * 0.2, 'gorse', [1.2, 1.2, 1.1]);
    else if (d.type === 'shipwreck') { const c = Math.cos(-0.3), s = Math.sin(-0.3), P = (x, y, z) => [d.x + x * c - y * s, d.y + x * s + y * c + 1.2, z + x * 0.08]; const st = [[-4, 0.6, 1.1], [-1.5, 0.85, 1], [2, 0.8, 1.05], [4, 0.35, 1.3], [5, 0.02, 1.5]]; for (let i = 0; i < 4; i++) for (const m of [-1, 1]) { const [xa, wa, za] = st[i], [xb, wb, zb] = st[i + 1]; B.quad(P(xa, m * wa, za), P(xb, m * wb, zb), P(xb, m * wb * 0.5, -0.3), P(xa, m * wa * 0.5, -0.3), [-s * m * 0.9, c * m * 0.9, 0.1], 'rust', [1.2, 1.1, 1]); if (m > 0) B.quad(P(xa, -wa, za), P(xb, -wb, zb), P(xb, wb, zb), P(xa, wa, za), [0, 0, 1], 'charred', [1.3, 1.2, 1.1]); } }
    else if (d.type === 'tunnel') B.box(d.x - 0.9, d.y - 0.2, 1.8, 0.5, 0, 0.9, 'stone', 'stone');
    else if (d.type === 'weir') for (let i = 0; i < 4; i++) B.box(d.x - 0.2, d.y + d.h * (i + 0.5) / 4 - 0.25, 0.5, 0.5, 0, 0.55, 'concrete', 'hazard');
  }
  // a kerb of blast barriers round the edge, with the odd one missing
  const pr = rngOf(W * 7 + H);
  const block = (x, y, w, h) => { if (pr() < 0.07) return; const k = 0.8 + pr() * 0.3; B.box(x, y, w, h, 0, 0.3 + pr() * 0.05, pr() < 0.25 ? 'barrier' : 'concrete', 'concrete', [k, k, k], 1, 0.4); };
  for (let x = 0; x < W; x++) { block(x + 0.04, -0.22, 0.92, 0.18); block(x + 0.04, H + 0.04, 0.92, 0.18); } for (let y = 0; y < H; y++) { block(-0.22, y + 0.04, 0.18, 0.92); block(W + 0.04, y + 0.04, 0.18, 0.92); }
  outside(B, map);
  return { solid, over };
}
// the city beyond the barriers: enough of it to stand up to a camera at bumper height
function outside(B, map) {
  const W = map.width, H = map.height, rng = rngOf(map.id.length * 313 + W), hill = map.theme === 'hill', park = map.theme === 'avenue', dock = map.theme === 'dock';
  const g = hill ? [1.25, 1.15, 0.8] : park ? [1.1, 1.1, 0.75] : [1, 0.98, 1];
const slab = (x0, y0, x1, y1) => { const nx = Math.ceil((x1 - x0) / 4), ny = Math.ceil((y1 - y0) / 4); for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) { const xa = x0 + (x1 - x0) * i / nx, xb = x0 + (x1 - x0) * (i + 1) / nx, ya = y0 + (y1 - y0) * j / ny, yb = y0 + (y1 - y0) * (j + 1) / ny, k = 0.9 + rng() * 0.2; B.quad([xa, ya, -0.01], [xb, ya, -0.01], [xb, yb, -0.01], [xa, yb, -0.01], [0, 0, 1], 'apron', [g[0] * k, g[1] * k, g[2] * k]); } };
  slab(-60, -60, W + 60, 0); slab(-60, H, W + 60, H + 60); slab(-60, 0, 0, H); slab(W, 0, W + 60, H);
  for (let gy = -20; gy < H + 20; gy += 4.6) for (let gx = -20; gx < W + 20; gx += 4.6) {
    const x = gx + rng() * 1.6, y = gy + rng() * 1.6; const d = Math.max(-x, x - W, -y, y - H); if (d < 2.6 || (x > -3.4 && x < W + 1 && y > -3.4 && y < H + 1)) continue;
    const r = rng(), far = Math.min(1.8, 0.8 + d / 14);
    if (hill) { if (r < 0.4) B.cross(x, y, 2.2 + rng(), 2 + rng() * 0.8, 'tree', [1, 1, 0.95]); else if (r < 0.62) B.chunk(x, y, 0.5 + rng() * 1.3, 'rock', rng, [1, 1, 1]); else if (r < 0.75) B.cross(x, y, 0.9, 0.7, 'gorse'); continue; }
    if (park && r < 0.66) { B.cross(x, y, 2.4 + rng(), 2.4 + rng(), 'tree', [1, 1, 0.95]); continue; }
    if (r < 0.14) continue;
    const w = 1.8 + rng() * 1.8, h = 1.6 + rng() * 1.6, t = 0.7 + rng() * 0.35, tint = [t, t, t];
    if (r < 0.34) B.ruin(x, y, w, h, 1.4 + rng() * 1.6 * far, 'brickwin', rng, tint);
    else if (dock && r < 0.7) { const z = 1 + rng(); B.box(x, y, w, h, 0, z, r < 0.5 ? 'container' : 'corrug', null, tint, 1.2, 1); B.gable(x, y, w, h, z, 0.4, 'corrug', 'corrug', tint); }
    else if (r < 0.66) { const z = 1 + rng() * 0.6; B.box(x, y, w, h, 0, z, 'terrace', null, tint, 1.2, 1.1); B.gable(x, y, w, h, z, 0.55, 'slate', 'brick', tint); }
    else B.box(x, y, w, h, 0, (1.8 + rng() * 3) * far, r < 0.82 ? 'tower' : (c, q) => (q === 0 ? 'shop' : 'brickwin'), 'concrete', tint);
  }
}
export function buildGround(map) {
  const b = new Batch(map.width * map.height * 54), W = map.width, H = map.height;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) b.quad([x, y, 0], [x + 1, y, 0], [x + 1, y + 1, 0], [x, y + 1, 0], [x / W, y / H, (x + 1) / W, (y + 1) / H], [1.72, 1.52, 1.4, 1]);
  return b;
}
export function buildSky() {
  const b = new Batch(80 * 54), n = 32, R = 60; const tone = [1, 1, 1, 1];
  for (let i = 0; i < n; i++) { const a = i / n * TAU, c = (i + 1) / n * TAU; b.quad([Math.cos(a) * R, Math.sin(a) * R, 36], [Math.cos(c) * R, Math.sin(c) * R, 36], [Math.cos(c) * R, Math.sin(c) * R, -2.4], [Math.cos(a) * R, Math.sin(a) * R, -2.4], [i / n, 0.002, (i + 1) / n, 0.998], tone);
    b.quad([0, 0, 58], [0, 0, 58], [Math.cos(c) * R, Math.sin(c) * R, 36], [Math.cos(a) * R, Math.sin(a) * R, 36], [i / n, 0.002, (i + 1) / n, 0.002], tone); } // and a lid of night over the top
  return b;
}

// ---------------------------------------------------------------- cars and parts
// A model is a flat list of quads in local space (x forward, y right, z up) with normals; emit() places it.
export class Model {
  constructor() { this.q = []; }
  // c: [r,g,b]; paint: takes the driver's colour; glow: ignores the light
  face(a, b, c, d, uv, col = [1, 1, 1], paint = false, glow = false) {
    const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], wx = d[0] - a[0], wy = d[1] - a[1], wz = d[2] - a[2];
    let n = [uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx], l = Math.hypot(...n);
    if (l < 1e-9) { const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2]; n = [vy * wz - vz * wy, vz * wx - vx * wz, vx * wy - vy * wx]; l = Math.hypot(...n) || 1; }
    this.q.push({ p: [a, b, c, d], n: n.map((q) => q / l), uv: Array.isArray(uv) ? uv : TILE[uv], col, paint, glow }); return this;
  }
  // point every normal away from the middle, so winding never matters
  outward(cx = 0, cy = 0, cz = 0.18) { for (const f of this.q) { const mx = (f.p[0][0] + f.p[2][0]) / 2 - cx, my = (f.p[0][1] + f.p[2][1]) / 2 - cy, mz = (f.p[0][2] + f.p[2][2]) / 2 - cz; if (mx * f.n[0] + my * f.n[1] + mz * f.n[2] < 0) f.n = f.n.map((q) => -q); } return this; }
  box(x0, x1, y0, y1, z0, z1, side, top = side, col = [1, 1, 1], paint = false, ends = side) {
    const from = this.q.length;
    this.face([x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0], side, col, paint); this.face([x1, y0, z1], [x0, y0, z1], [x0, y0, z0], [x1, y0, z0], side, col, paint);
    this.face([x1, y0, z1], [x1, y1, z1], [x1, y1, z0], [x1, y0, z0], ends, col, paint); this.face([x0, y1, z1], [x0, y0, z1], [x0, y0, z0], [x0, y1, z0], ends, col, paint);
    this.face([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], top, col, paint); this.face([x0, y1, z0], [x1, y1, z0], [x1, y0, z0], [x0, y0, z0], 'under', col, false);
    const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, cz = (z0 + z1) / 2;
    for (let i = from; i < this.q.length; i++) { const f = this.q[i], m = [(f.p[0][0] + f.p[2][0]) / 2 - cx, (f.p[0][1] + f.p[2][1]) / 2 - cy, (f.p[0][2] + f.p[2][2]) / 2 - cz]; if (m[0] * f.n[0] + m[1] * f.n[1] + m[2] * f.n[2] < 0) f.n = f.n.map((q) => -q); }
    return this;
  }
}
// rotation: yaw about z, then pitch (nose up), then roll about the nose
export function rot(yaw, pitch, roll) {
  const cy = Math.cos(yaw), sy = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch), cr = Math.cos(roll), sr = Math.sin(roll);
  return [cy * cp, -sy * cr - cy * sp * sr, sy * sr - cy * sp * cr, sy * cp, cy * cr - sy * sp * sr, -cy * sr - sy * sp * cr, sp, cp * sr, cp * cr];
}
export function mul(a, b) { const r = new Array(9); for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++) r[i * 3 + j] = a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]; return r; }
export function emit(batch, model, M, ox, oy, oz, tint = [1, 1, 1], k = 1) {
  const q = model.q; batch.room(q.length * 54);
  for (let i = 0; i < q.length; i++) {
    const f = q[i], n = f.n; let r, g, b;
    if (f.glow) { r = f.col[0]; g = f.col[1]; b = f.col[2]; }
    else { const l = light(M[0] * n[0] + M[1] * n[1] + M[2] * n[2], M[3] * n[0] + M[4] * n[1] + M[5] * n[2], M[6] * n[0] + M[7] * n[1] + M[8] * n[2]); r = l[0] * f.col[0] * k; g = l[1] * f.col[1] * k; b = l[2] * f.col[2] * k; if (f.paint) { r *= tint[0] * 1.35 + 0.05; g *= tint[1] * 1.35 + 0.05; b *= tint[2] * 1.35 + 0.05; } }
    const P = f.p, u = f.uv; const w = [0, 0, 0, 0];
    for (let j = 0; j < 4; j++) { const p = P[j]; w[j] = [ox + M[0] * p[0] + M[1] * p[1] + M[2] * p[2], oy + M[3] * p[0] + M[4] * p[1] + M[5] * p[2], oz + M[6] * p[0] + M[7] * p[1] + M[8] * p[2]]; }
    const V = (j, uu, vv) => batch.v(w[j][0], w[j][1], w[j][2], uu, vv, r, g, b, 1);
    V(0, u[0], u[1]); V(1, u[2], u[1]); V(2, u[2], u[3]); V(0, u[0], u[1]); V(2, u[2], u[3]); V(3, u[0], u[3]);
  }
}

// body shells: stations [x, half width, sill, shoulder] front to back; cabin [front base, rear base, front top, rear top, half width, half roof, base, roof]
const SHELL = {
  saloon: { st: [[0.5, 0.2, 0.1, 0.17], [0.42, 0.235, 0.075, 0.2], [0.13, 0.24, 0.075, 0.225], [-0.3, 0.24, 0.075, 0.23], [-0.47, 0.235, 0.08, 0.215], [-0.5, 0.21, 0.1, 0.2]], cab: [0.17, -0.31, 0.04, -0.2, 0.21, 0.165, 0.222, 0.35] },
  hatch: { st: [[0.46, 0.19, 0.1, 0.17], [0.4, 0.23, 0.075, 0.205], [0.17, 0.235, 0.075, 0.235], [-0.4, 0.235, 0.075, 0.245], [-0.46, 0.21, 0.09, 0.23]], cab: [0.2, -0.43, 0.05, -0.33, 0.21, 0.165, 0.235, 0.375] },
  coupe: { st: [[0.5, 0.18, 0.08, 0.13], [0.4, 0.235, 0.065, 0.17], [0.1, 0.24, 0.065, 0.2], [-0.34, 0.248, 0.065, 0.22], [-0.5, 0.23, 0.09, 0.21]], cab: [0.15, -0.36, -0.03, -0.17, 0.205, 0.15, 0.2, 0.305], wing: true },
  limo: { st: [[0.52, 0.2, 0.1, 0.19], [0.45, 0.235, 0.075, 0.215], [0.18, 0.24, 0.075, 0.23], [-0.36, 0.24, 0.075, 0.235], [-0.5, 0.235, 0.08, 0.22], [-0.52, 0.21, 0.1, 0.21]], cab: [0.2, -0.37, 0.09, -0.3, 0.21, 0.175, 0.23, 0.36] },
  wagon: { st: [[0.5, 0.2, 0.1, 0.18], [0.42, 0.235, 0.075, 0.205], [0.16, 0.24, 0.075, 0.23], [-0.5, 0.24, 0.08, 0.235]], cab: [0.19, -0.495, 0.06, -0.44, 0.215, 0.175, 0.23, 0.365], rack: true },
  pickup: { st: [[0.5, 0.21, 0.11, 0.2], [0.44, 0.24, 0.085, 0.235], [0.2, 0.245, 0.085, 0.255], [-0.09, 0.245, 0.085, 0.255], [-0.1, 0.245, 0.085, 0.17], [-0.5, 0.245, 0.09, 0.17]], cab: [0.23, -0.08, 0.12, -0.05, 0.215, 0.18, 0.255, 0.41], bed: true, big: true },
  van: { st: [[0.5, 0.21, 0.11, 0.22], [0.44, 0.24, 0.085, 0.265], [0.34, 0.245, 0.085, 0.29], [-0.5, 0.245, 0.09, 0.29]], cab: [0.35, -0.5, 0.2, -0.49, 0.24, 0.215, 0.29, 0.5], box: true, big: true },
  trike: { st: [[0.46, 0.09, 0.11, 0.17], [0.3, 0.14, 0.08, 0.21], [0, 0.17, 0.08, 0.22], [-0.3, 0.13, 0.08, 0.22], [-0.48, 0.07, 0.11, 0.2]], open: true },
};
const cache = new Map();
const lvl = (v, s) => { const m = v.armorMax && v.armorMax[s]; if (!m) return 0; const f = (v.armor[s] || 0) / m; return f <= 0 ? 3 : f < 0.35 ? 2 : f < 0.7 ? 1 : 0; };
const HURT = [[1, 1, 1], [0.84, 0.8, 0.77], [0.62, 0.56, 0.52], [0.42, 0.37, 0.34]];
export function carModel(v) {
  const wreck = v.status !== 'alive', ls = ['F', 'B', 'L', 'R', 'T'].map((s) => (wreck ? 3 : lvl(v, s)));
  const guns = (v.weapons || []).filter((w) => w.dp > 0 && w.side !== 'T').map((w) => w.side + w.type + (['AC', 'ATG', 'RR', 'VMG'].includes(w.w) ? w.w : '')).join(',');
  const key = [v.style, v.len, v.wid, wreck, ls.join(''), guns, v.paintTurns > 0].join('|');
  let m = cache.get(key); if (m) return m;
  if (cache.size > 160) cache.clear();
  m = v.style === 'cycle' ? cycleBody(v, wreck, ls) : shellBody(v, wreck, ls);
  // guns bolted on where they will be seen
  const by = {}; for (const w of v.weapons || []) if (w.dp > 0 && w.side !== 'T') (by[w.side] = by[w.side] || []).push(w);
  const top = v.style === 'cycle' ? 0.16 : (SHELL[v.style] || SHELL.saloon).st[1][3];
  for (const s of Object.keys(by)) by[s].forEach((w, i) => {
    const n = by[s].length, o = (i - (n - 1) / 2) * (s === 'F' || s === 'B' ? Math.min(0.17, 0.36 / n) : Math.min(0.26, 0.6 / n)), g = gunModel(w), sc = v.style === 'cycle' ? 0.62 : 1;
    const at = { F: [v.len * 0.3, o * sc, top + 0.02, 0], B: [-v.len * 0.4, o * sc, top + 0.035, Math.PI], L: [o, -v.wid * 0.5, 0.17, -Math.PI / 2], R: [o, v.wid * 0.5, 0.17, Math.PI / 2] }[s]; if (!at) return;
    const R = rot(at[3], 0, 0).map((q) => q * sc), T = (p) => [at[0] + R[0] * p[0] + R[1] * p[1], at[1] + R[3] * p[0] + R[4] * p[1], at[2] + p[2] * sc];
    for (const f of g.q) m.q.push({ ...f, p: f.p.map(T), n: [(R[0] * f.n[0] + R[1] * f.n[1]) / sc, (R[3] * f.n[0] + R[4] * f.n[1]) / sc, f.n[2]] });
  });
  cache.set(key, m); return m;
}
function shellBody(v, wreck, [lF, lB, lL, lR, lT]) {
  const S = SHELL[v.style] || SHELL.saloon, L = v.len, W = v.wid / 0.5, m = new Model(), st = S.st;
  const skin = (t) => (wreck ? 'charred' : t), P = (i, s, z) => [st[i][0] * L, s * st[i][1] * W, z];
  const tone = (l) => (wreck ? [0.34, 0.3, 0.29] : HURT[l]);
  for (let i = 0; i < st.length - 1; i++) {
    const u0 = i / (st.length - 1), u1 = (i + 1) / (st.length - 1), front = st[i][0] > 0.1;
    for (const s of [-1, 1]) { const l = s < 0 ? lL : lR; m.face(P(i, s, st[i][3]), P(i + 1, s, st[i + 1][3]), P(i + 1, s, st[i + 1][2]), P(i, s, st[i][2]), l === 3 && !wreck ? sub('rust', u0, 0, u1, 1) : sub('carside', u0, 0, u1, 1), l === 3 && !wreck ? [0.9, 0.85, 0.8] : tone(l), wreck || l < 3); }
    // bonnet off: the engine is showing
    const bare = front && i >= 1 && lF === 3 && !wreck, l = front ? lF : st[i][0] < -0.28 ? lB : lT;
    m.face(P(i, -1, st[i][3]), P(i + 1, -1, st[i + 1][3]), P(i + 1, 1, st[i + 1][3]), P(i, 1, st[i][3]), bare ? 'engine' : sub(skin('cartop'), 0, 0, 1, 1), bare ? [1, 1, 1] : tone(l), !wreck && !bare);
    m.face(P(i, 1, st[i][2]), P(i + 1, 1, st[i + 1][2]), P(i + 1, -1, st[i + 1][2]), P(i, -1, st[i][2]), 'under');
  }
  const e = st.length - 1;
  m.face(P(0, -1, st[0][3]), P(0, 1, st[0][3]), P(0, 1, st[0][2]), P(0, -1, st[0][2]), skin('carfront'), wreck ? [0.7, 0.62, 0.6] : tone(lF), false); m.face(P(e, 1, st[e][3]), P(e, -1, st[e][3]), P(e, -1, st[e][2]), P(e, 1, st[e][2]), skin('carrear'), tone(lB), false);
  const paintJob = v.paintTurns > 0;
  if (S.cab) {
    const [f0, r0, f1, r1, hw, ht, zb, zt] = S.cab, g = 'glass', gc = wreck ? [0.16, 0.13, 0.12] : paintJob ? [2.6, 0.3, 1.9] : [1.25, 1.25, 1.3], C = (x, y, z) => [x * L, y * W, z];
    m.face(C(f1, -ht, zt), C(f1, ht, zt), C(f0, hw, zb), C(f0, -hw, zb), g, gc); m.face(C(r1, ht, zt), C(r1, -ht, zt), C(r0, -hw, zb), C(r0, hw, zb), S.box ? skin('carrear') : g, S.box ? tone(lB) : gc);
    for (const s of [-1, 1]) m.face(C(f1, s * ht, zt), C(r1, s * ht, zt), C(r0, s * hw, zb), C(f0, s * hw, zb), S.box ? 'carside' : g, S.box ? tone(s < 0 ? lL : lR) : gc, S.box);
    m.face(C(f1, -ht, zt), C(r1, -ht, zt), C(r1, ht, zt), C(f1, ht, zt), skin('cartop'), tone(lT), !wreck);
    if (S.rack && lT < 3 && !wreck) { m.box(-0.36 * L, 0.02 * L, -0.15 * W, 0.15 * W, zt + 0.02, zt + 0.045, 'gun'); m.box(-0.3 * L, -0.1 * L, -0.1 * W, 0.1 * W, zt + 0.045, zt + 0.12, 'container'); }
  }
  if (S.open && !wreck) { m.box(-0.02, 0.06, -0.07, 0.07, 0.22, 0.31, 'gun', 'gun', [0.5, 0.5, 0.55]); m.box(-0.13, -0.01, -0.06, 0.06, 0.22, 0.36, 'grit', 'grit', [0.35, 0.33, 0.38]); m.box(-0.115, -0.015, -0.045, 0.045, 0.36, 0.45, 'grit', 'grit', [1, 1, 1], true, 'glass'); for (const y of [-0.13, 0.13]) m.box(-0.2, -0.17, y - 0.012, y + 0.012, 0.2, 0.44, 'gun'); m.box(-0.2, -0.17, -0.13, 0.13, 0.43, 0.455, 'gun'); }
  if (S.open) for (const y of [-1, 1]) m.box(0.28, 0.34, y > 0 ? 0.1 : -0.24, y > 0 ? 0.24 : -0.1, 0.1, 0.13, 'gun');
  if (S.bed) { for (const y of [-0.245, 0.215]) m.box(-0.5 * L, -0.1 * L, y * W, (y + 0.03) * W, 0.16, 0.265, skin('carside'), skin('cartop'), tone(y < 0 ? lL : lR), !wreck); m.box(-0.5 * L, -0.475 * L, -0.24 * W, 0.24 * W, 0.16, 0.265, skin('carside'), skin('cartop'), tone(lB), !wreck); }
  if (S.wing && lB < 3 && !wreck) { for (const y of [-0.18, 0.16]) m.box(-0.47 * L, -0.43 * L, y * W, (y + 0.02) * W, 0.21, 0.29, 'gun'); m.box(-0.52 * L, -0.4 * L, -0.23 * W, 0.23 * W, 0.29, 0.308, 'cartop', 'cartop', [1, 1, 1], true); }
  // bull bar and side plates until they are shot off
  if (!S.open && lF < 2 && !wreck) { m.box(st[0][0] * L, st[0][0] * L + 0.045, -0.2 * W, 0.2 * W, 0.085, 0.125, 'gun'); for (const y of [-0.12, 0.09]) m.box(st[0][0] * L, st[0][0] * L + 0.04, y * W, (y + 0.03) * W, 0.08, 0.21, 'gun'); }
  return fixNormals(m);
}
function fixNormals(m) { for (const f of m.q) { const c = [(f.p[0][0] + f.p[2][0]) / 2, (f.p[0][1] + f.p[2][1]) / 2, (f.p[0][2] + f.p[2][2]) / 2 - 0.19]; if (f.n[0] * c[0] * 0.5 + f.n[1] * c[1] + f.n[2] * c[2] * 1.4 < 0 && f.uv !== TILE.gun) f.n = f.n.map((q) => -q); } return m; }
function cycleBody(v, wreck, [lF]) {
  const m = new Model(), L = v.len, t = wreck ? 'charred' : 'cartop', c = HURT[lF];
  m.box(-0.3 * L, 0.2 * L, -0.035, 0.035, 0.07, 0.15, wreck ? 'charred' : 'engine'); m.box(-0.02 * L, 0.24 * L, -0.045, 0.045, 0.14, 0.2, t, t, c, !wreck); m.box(-0.36 * L, -0.02 * L, -0.04, 0.04, 0.14, 0.175, 'grit', 'grit', [0.25, 0.25, 0.28]); m.box(0.24 * L, 0.36 * L, -0.055, 0.055, 0.12, 0.24, t, t, c, !wreck, 'carfront'); m.box(0.22 * L, 0.25 * L, -0.1, 0.1, 0.225, 0.24, 'gun');
  if (!wreck) { m.box(-0.2 * L, 0.0, -0.05, 0.05, 0.17, 0.3, 'grit', 'grit', [0.32, 0.3, 0.34]); m.box(-0.13 * L, 0.05 * L, -0.038, 0.038, 0.3, 0.375, 'grit', 'grit', [1, 1, 1], true, 'glass'); for (const y of [-0.07, 0.05]) m.box(-0.1 * L, 0.2 * L, y, y + 0.02, 0.225, 0.25, 'grit', 'grit', [0.32, 0.3, 0.34]); }
  return m;
}
export function gunModel(w) {
  const m = new Model(), t = w.type;
  if (t === 'laser') { m.box(-0.08, 0.1, -0.03, 0.03, 0, 0.055, 'gun', 'gun', [0.7, 0.9, 1.1]); m.box(0.1, 0.16, -0.017, 0.017, 0.012, 0.045, 'gun', 'gun', [0.6, 0.7, 0.8]); m.face([0.162, -0.02, 0.05], [0.162, 0.02, 0.05], [0.162, 0.02, 0.008], [0.162, -0.02, 0.008], 'plain', [0.3, 2, 2], false, true); }
  else if (t === 'flame') { m.box(-0.12, 0.02, -0.045, 0.045, 0, 0.08, 'container'); m.box(0.02, 0.17, -0.02, 0.02, 0.02, 0.055, 'gun'); m.box(0.16, 0.2, -0.032, 0.032, 0.008, 0.066, 'charred'); m.face([0.202, -0.018, 0.05], [0.202, 0.018, 0.05], [0.202, 0.018, 0.02], [0.202, -0.018, 0.02], 'plain', [2, 1, 0.2], false, true); }
  else if (t === 'rocket') { m.box(-0.12, 0.12, -0.05, 0.05, 0, 0.09, 'corrug', 'corrug', [0.7, 0.8, 0.65]); for (const y of [-0.024, 0.024]) m.box(0.12, 0.155, y - 0.015, y + 0.015, 0.025, 0.065, 'container'); }
  else if (t && t.startsWith('drop')) m.box(-0.05, 0.05, -0.045, 0.045, -0.02, 0.06, 'hazard');
  else if (w.w === 'VMG') { m.box(-0.1, 0.04, -0.04, 0.04, 0, 0.08, 'gun'); m.box(0.04, 0.21, -0.03, 0.03, 0.012, 0.068, 'gun', 'gun', [0.6, 0.6, 0.65]); m.box(0.2, 0.22, -0.036, 0.036, 0.006, 0.074, 'gun', 'gun', [1.3, 1.3, 1.3]); }
  else if (['AC', 'ATG', 'RR'].includes(w.w)) { m.box(-0.14, 0.05, -0.05, 0.05, 0, 0.09, 'gun'); m.box(0.05, 0.32, -0.022, 0.022, 0.025, 0.068, 'gun', 'gun', [0.75, 0.75, 0.8]); m.box(0.3, 0.35, -0.034, 0.034, 0.014, 0.08, 'gun', 'gun', [0.5, 0.5, 0.5]); }
  else { m.box(-0.08, 0.05, -0.03, 0.03, 0, 0.06, 'gun'); m.box(0.05, 0.2, -0.013, 0.013, 0.018, 0.044, 'gun', 'gun', [0.6, 0.6, 0.62]); }
  return m;
}
function wheelModel(r, w) {
  const m = new Model(), n = 8;
  for (let i = 0; i < n; i++) { const a = i / n * TAU, b = (i + 1) / n * TAU, A = [Math.cos(a) * r, Math.sin(a) * r], D = [Math.cos(b) * r, Math.sin(b) * r]; m.face([A[0], -w / 2, A[1]], [A[0], w / 2, A[1]], [D[0], w / 2, D[1]], [D[0], -w / 2, D[1]], sub('tread', 0, 0, 1, 0.25)); }
  for (const s of [-1, 1]) m.face([-r, s * w / 2, r], [r, s * w / 2, r], [r, s * w / 2, -r], [-r, s * w / 2, -r], 'tyre');
  return m.outward(0, 0, 0);
}
const plate = (l, w, t, side, top, paint = true) => new Model().box(-l / 2, l / 2, -w / 2, w / 2, -t / 2, t / 2, side, top, [1, 1, 1], paint);
export const PARTS = {
  wheel: wheelModel(0.1, 0.075), bigwheel: wheelModel(0.118, 0.085), bikewheel: wheelModel(0.085, 0.04),
  door: plate(0.3, 0.15, 0.025, 'carside', 'carside'), bonnet: plate(0.3, 0.42, 0.02, 'cartop', 'cartop'), boot: plate(0.17, 0.4, 0.02, 'cartop', 'cartop'), roof: plate(0.27, 0.34, 0.02, 'cartop', 'cartop'), panel: plate(0.16, 0.13, 0.015, 'carside', 'cartop'),
  bumper: plate(0.06, 0.44, 0.06, 'gun', 'gun', false), engine: plate(0.22, 0.2, 0.17, 'engine', 'engine', false), exhaust: plate(0.34, 0.035, 0.035, 'rust', 'rust', false), axle: plate(0.03, 0.42, 0.03, 'gun', 'rust', false), seat: plate(0.12, 0.13, 0.13, 'grit', 'container', false), shard: plate(0.07, 0.05, 0.012, 'charred', 'cartop'), casing: plate(0.05, 0.016, 0.016, 'plain', 'plain', false),
  brick: plate(0.12, 0.08, 0.07, 'brick', 'brick', false), slab: plate(0.3, 0.22, 0.09, 'brick', 'concrete', false), plank: plate(0.4, 0.05, 0.03, 'wood', 'wood', false), rockbit: plate(0.12, 0.1, 0.09, 'rock', 'rock', false),
  mine: new Model().box(-0.055, 0.055, -0.055, 0.055, 0, 0.035, 'hazard', 'gun').box(-0.02, 0.02, -0.02, 0.02, 0.035, 0.055, 'container'),
  gun: gunModel({ w: 'MG', type: 'proj' }), cannon: gunModel({ w: 'AC', type: 'proj' }), rocketpod: gunModel({ type: 'rocket' }), laser: gunModel({ type: 'laser' }), rocket: new Model().box(-0.14, 0.1, -0.022, 0.022, -0.022, 0.022, 'grit', 'grit').box(0.1, 0.15, -0.012, 0.012, -0.012, 0.012, 'container').box(-0.15, -0.09, -0.055, 0.055, -0.006, 0.006, 'container').box(-0.15, -0.09, -0.006, 0.006, -0.055, 0.055, 'container'),
  turret: new Model().box(-0.11, 0.1, -0.1, 0.1, 0, 0.09, 'carside', 'cartop', [0.75, 0.75, 0.75], true),
};
for (const f of PARTS.casing.q) f.col = [1.5, 1.1, 0.4];
export const ROOF = (v) => (v.style === 'cycle' ? 0.2 : (SHELL[v.style] || SHELL.saloon).cab ? (SHELL[v.style] || SHELL.saloon).cab[7] : 0.44);
export const isBig = (v) => !!(SHELL[v.style] || {}).big;
export function wheelSpots(v) {
  const x = v.style === 'cycle' ? 0.34 : 0.31, y = v.wid * 0.5 - 0.02;
  const at = { FL: [x * v.len, -y], FR: [x * v.len, y], BL: [-x * v.len, -y], BR: [-x * v.len, y], ML: [-0.09 * v.len, -y], MR: [-0.09 * v.len, y], F: [x * v.len, 0], B: [-(v.style === 'trike' ? 0.36 : x) * v.len, 0] };
  return (v.tires || []).map((t) => ({ t, p: at[t.pos], steer: t.pos[0] === 'F' })).filter((q) => q.p);
}
export const wheelKind = (v) => (v.style === 'cycle' ? 'bikewheel' : isBig(v) ? 'bigwheel' : 'wheel');
export const wheelR = (v) => (v.style === 'cycle' ? 0.085 : isBig(v) ? 0.118 : 0.1);
