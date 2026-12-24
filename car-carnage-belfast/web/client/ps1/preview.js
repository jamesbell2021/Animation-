// Car Carnage: Belfast Edition - the turntable in the lobby and garage, and the arena snapshot.
import * as flat from '../art.js';
import { PS1, Batch, camera } from './gl.js';
import { paintSheet, TILE } from './textures.js';
import { buildArena, buildGround, carModel, emit, rot, hexRgb, PARTS, wheelSpots, wheelKind, wheelR, ROOF, gunModel } from './models.js';
import { renderGround } from '../art.js';

let ps = null, sheet, dead = false; const table = new Map();
function hardware() { if (dead) return null; if (!ps) { try { ps = new PS1(); sheet = ps.texture(paintSheet()); ps.onRestore = () => { sheet = ps.texture(paintSheet()); }; } catch { dead = true; return null; } } return ps; }
function show(canvas, w, h) { const c = canvas.getContext('2d'); c.setTransform(1, 0, 0, 1, 0, 0); c.imageSmoothingEnabled = false; c.drawImage(ps.canvas, 0, 0, w, h, 0, 0, canvas.width, canvas.height); }

export function drawCarPreview(canvas, def, color) {
  if (!hardware()) return flat.drawCarPreview(canvas, def, color);
  const cyc = def.kind === 'cycle' || /cycle/.test(def.body || ''), v = { id: 1, len: cyc ? 0.5 : 1, wid: cyc ? 0.25 : 0.5, kind: def.kind || 'car', style: def.style, status: 'alive', armor: { F: 9, B: 9, L: 9, R: 9, T: 9 }, armorMax: { F: 9, B: 9, L: 9, R: 9, T: 9 }, weapons: def.weapons.map((w) => ({ ...w, dp: 1 })), tires: def.tires, turret: def.weapons.some((w) => w.side === 'T') || (def.acc || []).some((a) => /turret/.test(a)) };
  const fresh = !table.has(canvas); table.set(canvas, { v, color }); if (fresh) requestAnimationFrame(() => spin(canvas)); 
}
function spin(canvas) {
  const o = table.get(canvas); if (!o) return; if (!canvas.isConnected) { table.delete(canvas); return; }
  if (canvas.offsetParent && !ps.lost) {
    const w = canvas.width >> 1, h = canvas.height >> 1, t = performance.now() / 1000, B = new Batch(1 << 15), G = new Batch(1 << 12), { v } = o, col = hexRgb(o.color), M = rot(t * 0.7, 0, 0), k = v.kind === 'cycle' ? 0.6 : 1; ps.resize(w, h);
    for (let i = 0; i < 10; i++) for (let j = 0; j < 10; j++) { const x = (i - 5) * 0.4, y = (j - 5) * 0.4, q = (i + j) & 1 ? 0.34 : 0.5; G.quad([x, y, 0], [x + 0.4, y, 0], [x + 0.4, y + 0.4, 0], [x, y + 0.4, 0], TILE.concrete, [q, q, q * 1.15, 1]); }
    emit(B, carModel(v), M, 0, 0, 0, col); for (const s of wheelSpots(v)) emit(B, PARTS[wheelKind(v)], M, M[0] * s.p[0] + M[1] * s.p[1], M[3] * s.p[0] + M[4] * s.p[1], wheelR(v));
    if (v.turret) { const T = rot(t * 0.7 + Math.sin(t) * 0.8, 0, 0), z = ROOF(v); emit(B, PARTS.turret, T, 0, 0, z, col); for (const g of v.weapons.filter((q) => q.side === 'T')) emit(B, gunModel(g), T, T[0] * 0.08, T[3] * 0.08, z + 0.02, col); }
    const c = camera([0, 1.75 * k, 0.85 * k], [0, 0, 0.17 * k], 38, w / h, 0.1, 20); ps.begin([0.09, 0.08, 0.13], c.m, [1.8, 3.6, 1], [0.09, 0.08, 0.13]); ps.draw(G, { tex: sheet }); ps.draw(B, { tex: sheet }); ps.end([0, 0, 0, 0], 0.4); show(canvas, w, h);
  }
  requestAnimationFrame(() => spin(canvas));
}
export function drawMapPreview(canvas, map) {
  if (!hardware() || ps.lost) return flat.drawMapPreview(canvas, map);
  const w = Math.round(canvas.width / 1.5), h = Math.round(canvas.height / 1.5); ps.resize(w, h);
  const a = buildArena(map, map.walls.map((q, i) => ({ ...q, id: i, dp: q.dp ?? 9999, maxDp: q.dp ?? 9999 })), new Set()), tex = ps.texture(renderGround(map, 12)), W = map.width, H = map.height;
  const S = new Batch(1 << 13); map.spawns.forEach((s) => { const c = Math.cos(s.heading), q = Math.sin(s.heading), P = (f, l) => [s.x + c * f - q * l, s.y + q * f + c * l, 0.06]; S.quad(P(-0.9, -0.9), P(0.9, -0.9), P(0.9, 0.9), P(-0.9, 0.9), TILE.arrow, [1, 0.8, 0.15, 1]); });
  const c = camera([W / 2, H * 1.5, 31 * W / 42], [W / 2, H * 0.53, 0], 43, w / h, 4, 140); ps.begin([0.16, 0.11, 0.13], c.m, [44, 90, 0.9], [0.4, 0.24, 0.17]); ps.draw(a.solid, { tex: sheet, z: 0.8 }); ps.draw(buildGround(map), { tex }); ps.draw(a.over, { tex: sheet, z: 0.8, stipple: 0.6 }); ps.draw(S, { tex: sheet, blend: 'alpha', cut: 0.1, bias: 0.0005 }); ps.end([0, 0, 0, 0], 0.4); show(canvas, w, h); ps.freeTexture(tex);
}
