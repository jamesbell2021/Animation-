// Car Carnage: Belfast Edition - how tall things are. Shared by the models, the wreckage physics and the
// film director (which must not park a camera inside a building). No DOM in here, so node can test it.

export const RAMP_H = 0.42;
const H = { building: 2.8, ruin: 1.5, shop: 1.5, lowwall: 0.22, barrier: 0.34, lamp: 1.7, tree: 1.9, peacewall: 1.5, wreck: 0.36, craneleg: 7.4, titanic: 4.2, cityhall: 2.6, statue: 1.7, clock: 5.2, waterfront: 2.1, bigfish: 0.8, bonfire: 1.9, boulder: 0.8, cliff: 4.4, castle: 2.6, parliament: 2.9, hub: 2.6, tower: 2.7 };
const NAMED = { 'the Obel': 8.5, 'burnt-out bus': 0.95, 'burnt-out Glider': 0.62, container: 0.72, 'crashed helicopter': 0.7, 'paint hall': 2.6, 'castle tower': 3.6, 'terrace': 1.25, 'prison van': 0.55 };
export function wallTop(w) { if (NAMED[w.name]) return NAMED[w.name]; if (w.style === 'boulder') return w.r * 1.1; return H[w.style] || 1.2; }

export function inWall(w, x, y, pad = 0) {
  if (w.kind === 'circle') return (x - w.x) ** 2 + (y - w.y) ** 2 < (w.r + pad) ** 2;
  if (w.kind === 'poly') { let c = false; const p = w.pts; for (let i = 0, j = p.length - 1; i < p.length; j = i++) if ((p[i][1] > y) !== (p[j][1] > y) && x < (p[j][0] - p[i][0]) * (y - p[i][1]) / (p[j][1] - p[i][1]) + p[i][0]) c = !c; return c; }
  return x > w.x - pad && x < w.x + w.w + pad && y > w.y - pad && y < w.y + w.h + pad;
}
export function wallAt(walls, x, y, z, breached, pad = 0) {
  for (let i = 0; i < walls.length; i++) { const w = walls[i]; if (breached && breached.has(w.id ?? i)) continue; if (z < wallTop(w) && inWall(w, x, y, pad)) return w; }
  return null;
}
// ramps are wedges that climb the way they point
export function rampAt(map, x, y) {
  for (const t of map.terrain) {
    if (t.type !== 'ramp' || x < t.x || x > t.x + t.w || y < t.y || y > t.y + t.h) continue;
    const c = Math.round(Math.cos(t.angle)), s = Math.round(Math.sin(t.angle)), L = c ? t.w : t.h;
    const f = c ? (c > 0 ? (x - t.x) / t.w : 1 - (x - t.x) / t.w) : (s > 0 ? (y - t.y) / t.h : 1 - (y - t.y) / t.h);
    return { h: f * RAMP_H, slope: Math.atan2(RAMP_H, L), angle: t.angle };
  }
  return null;
}
export function inWater(map, x, y) {
  for (const t of map.terrain) if (t.type === 'water' && x > t.x && x < t.x + t.w && y > t.y && y < t.y + t.h) return true;
  return false;
}
