// Car Carnage: Belfast Edition - turns a finished match into one continuous film. No DOM in here, so the
// tests can check the cut.
//
// The rules play in turns of one second, and a car at 30 mph only moves in phases 1, 3 and 5, so a straight
// playback stutters. Here every turn is joined end to end on one clock, the stop-start is smoothed out of
// each car's path (but never across an impact, so crashes stay sharp), the pace eases between brisk and slow
// motion without ever stopping, and a director picks the camera for each stretch knowing what comes next.

import { TICKS_PER_PHASE, PHASES, normAngle } from '../shared/engine.js';
import { wallAt, rampAt } from './ps1/heights.js';

export const TURN_TICKS = TICKS_PER_PHASE * PHASES;
const lerp = (a, b, t) => a + (b - a) * t, clamp = (v, a, b) => Math.max(a, Math.min(b, v)), smooth = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };
const TAU = Math.PI * 2;
function rngOf(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

// a moving average whose width can change from sample to sample
function boxSmooth(src, half) {
  const n = src.length, P = new Float64Array(n + 1), out = new Float64Array(n);
  for (let i = 1; i < n; i++) P[i] = P[i - 1] + (src[i - 1] + src[i]) / 2;
  const at = (t) => { if (t <= 0) return t * src[0]; if (t >= n - 1) return P[n - 1] + (t - n + 1) * src[n - 1]; const i = Math.floor(t), f = t - i, v = lerp(src[i], src[i + 1], f); return P[i] + (src[i] + v) / 2 * f; };
  for (let i = 0; i < n; i++) { const h = half[i]; out[i] = h < 0.05 ? src[i] : (at(i + h) - at(i - h)) / (2 * h); }
  return out;
}

export function buildFilm(history, startVehicles, map, { standings = null, seed = 7 } = {}) {
  const K = history.length, N = K * TURN_TICKS, n = startVehicles.length, rng = rngOf(seed + N);
  // ---- one clock: every turn laid end to end
  const events = [];
  history.forEach((h, k) => { for (const e of h.timeline.events) events.push({ ...e, t: k * TURN_TICKS + Math.min(e.t, TURN_TICKS), turn: k }); });
  events.forEach((e, i) => { e.order = i; }); events.sort((a, b) => a.t - b.t || a.order - b.order);
  const raw = []; // [car][field][tick]
  for (let c = 0; c < n; c++) {
    const f = Array.from({ length: 8 }, () => new Float64Array(N + 1));
    for (let k = 0; k < K; k++) {
      const fr = history[k].timeline.frames;
      for (let i = 0; i <= TURN_TICKS; i++) { const s = fr[i === TURN_TICKS && k === K - 1 ? fr.length - 1 : Math.min(i, fr.length - 1)][c]; for (let q = 0; q < 8; q++) f[q][k * TURN_TICKS + i] = s[q] || 0; }
    }
    for (const q of [2, 5, 7]) for (let g = 1; g <= N; g++) f[q][g] = f[q][g - 1] + normAngle(f[q][g] - f[q][g - 1]); // unwrap angles
    raw.push(f);
  }
  const idx = new Map(startVehicles.map((v, i) => [v.id, i]));
  // ---- smooth each car's path between its impacts
  const hits = Array.from({ length: n }, () => []);
  for (const e of events) {
    if (!['collision', 'wall', 'vault', 'roll', 'jump', 'land', 'mine', 'explode'].includes(e.type) || (e.type === 'wall' && e.kind === 'scrape')) continue;
    for (const id of [e.id, e.a, e.b]) if (idx.has(id)) hits[idx.get(id)].push(e.t);
  }
  const track = raw.map((f, c) => {
    const near = (max) => { const h = new Float64Array(N + 1).fill(max); for (const t of hits[c]) for (let g = Math.max(0, t - max); g <= Math.min(N, t + max); g++) h[g] = Math.min(h[g], Math.abs(g - t)); return h; };
    const wide = near(TICKS_PER_PHASE), mid = near(6), slim = near(3), two = (a, h) => boxSmooth(boxSmooth(a, h), h);
    const loose = new Float64Array(N + 1).fill(16), soft = new Float64Array(N + 1).fill(7);
    const x = two(f[0], wide), y = two(f[1], wide);
    return { x, y, h: two(f[2], mid), v: boxSmooth(f[3], mid), z: boxSmooth(f[4], slim), r: boxSmooth(f[5], slim), fl: f[6], ta: boxSmooth(f[7], mid), cx: two(x, soft), cy: two(y, soft), ch: two(f[2], loose) };
  });

  // ---- the story: what happens, how much it matters, who it happens to
  const beats = [];
  for (const e of events) {
    let w = 0, slow = 0, id = e.id, other = null;
    if (e.type === 'explode') { w = 10; slow = 0.72; const d = events.find((q) => q.type === 'death' && q.id === e.id); other = d ? d.by : null; }
    else if (e.type === 'death') { w = 8; slow = 0.55; other = e.by; } else if (e.type === 'vault') { w = 7.5; slow = 0.66; } else if (e.type === 'roll') { w = 6.5; slow = 0.6; } else if (e.type === 'jump') { w = 5.5; slow = 0.5; } else if (e.type === 'mine') { w = 6; slow = 0.45; }
    else if (e.type === 'wall' && e.kind === 'breach') { w = 6; slow = 0.5; } else if (e.type === 'wall' && e.kind === 'ram' && e.speed >= 30) { w = 3.5; }
    else if (e.type === 'collision' && e.speed >= 20) { w = Math.min(7, e.speed / 9); slow = e.speed >= 45 ? 0.55 : 0; id = e.a; other = e.b; }
    else if (e.type === 'shot' && e.hit && e.dmg >= 3) { w = 2 + Math.min(4, e.dmg * 0.25); id = e.to; other = e.from; } else if (e.type === 'spin') w = 3; else if (e.type === 'fire') w = 3.2;
    if (w && idx.has(id)) beats.push({ g: e.t, w, slow, id, other: idx.has(other) && other !== id ? other : null, type: e.type, e });
  }
  // ---- pace: ticks of the match per second of film
  const heat = new Float64Array(N + 1); for (const b of beats) for (let g = Math.max(0, b.g - 22); g <= Math.min(N, b.g + 16); g++) heat[g] += b.w * (g < b.g ? 1 - (b.g - g) / 24 : 1 - (g - b.g) / 18) * 0.28;
  const slowAt = []; for (const b of beats.filter((q) => q.slow).sort((a, b) => b.w - a.w)) if (!slowAt.some((s) => Math.abs(s.g - b.g) < 34)) slowAt.push(b);
  const slowF = new Float64Array(N + 1).fill(1);
  for (const b of slowAt) for (let g = Math.max(0, b.g - 6); g <= Math.min(N, b.g + 18); g++) { const d = g - b.g, k = d < -1 ? smooth((d + 6) / 5) : d <= 7 ? 1 : 1 - smooth((d - 7) / 11); slowF[g] = Math.min(slowF[g], 1 - b.slow * k); }
  let rate, T, calm = 44, act = 25;
  for (let pass = 0; pass < 4; pass++) {
    rate = boxSmooth(Float64Array.from({ length: N + 1 }, (_, g) => lerp(calm, act, clamp(heat[g], 0, 1)) * slowF[g]), new Float64Array(N + 1).fill(2)); T = new Float64Array(N + 1);
    for (let g = 1; g <= N; g++) T[g] = T[g - 1] + 2 / (rate[g - 1] + rate[g]);
    if (T[N] <= 120) break; calm = Math.min(100, calm * 1.35); act = Math.min(36, act * 1.1); // a very long match is told a little faster
  }

  // ---- coda: the winner throws donuts
  const top = (standings || [])[0], alive = (c) => !(track[c].fl[N] & 66), W = top && idx.has(top.id) && alive(idx.get(top.id)) ? idx.get(top.id) : -1;
  const CODA = 120, codaRate = 26, end = T[N], dur = end + CODA / codaRate;
  const frames = [];
  for (let g = 0; g <= N; g++) frames.push(track.map((t) => [t.x[g], t.y[g], t.h[g], t.v[g], Math.max(0, t.z[g]), t.r[g], t.fl[g], t.ta[g]]));
  const walls = map.walls.map((w, i) => ({ ...w, id: i })), last = frames[N]; let donut = null;
  if (W >= 0) {
    const [x, y, h] = last[W], broken = new Set(); for (const q of history[K - 1].walls || []) if (q.breached) broken.add(q.id);
    for (const s of [1, -1]) { const R = 0.6, cx = x - Math.sin(h) * s * R, cy = y + Math.cos(h) * s * R; let ok = cx > 1 && cy > 1 && cx < map.width - 1 && cy < map.height - 1; for (let i = 0; i < 16 && ok; i++) { const a = i / 16 * TAU, px = cx + Math.cos(a) * R, py = cy + Math.sin(a) * R; if (wallAt(walls, px, py, 0.1, broken, 0.5) || rampAt(map, px, py)) ok = false; for (let c = 0; c < n && ok; c++) if (c !== W && !(last[c][6] & 64) && Math.hypot(last[c][0] - px, last[c][1] - py) < 0.95) ok = false; } if (ok) { donut = { s, R, cx, cy, a0: Math.atan2(y - cy, x - cx) }; break; } }
  }
  for (let g = 1; g <= CODA; g++) {
    const row = last.map((s) => s.slice());
    if (W >= 0) { const u = g / CODA, turn = 3.4 * TAU * (u < 0.15 ? u * u / 0.3 : u - 0.075), s = donut ? donut.s : 1, r = row[W]; if (donut) { const a = donut.a0 + turn * s; r[0] = donut.cx + Math.cos(a) * donut.R; r[1] = donut.cy + Math.sin(a) * donut.R; } r[2] = last[W][2] + (turn + 0.55 * smooth(u * 5)) * s; r[3] = 65 * smooth(u * 4); r[4] = 0; r[5] = 0; r[6] = (r[6] & 1) | 4; }
    frames.push(row);
  }
  const total = N + CODA;
  const tickAt = (t) => { if (t >= end) return Math.min(total, N + (t - end) * codaRate); if (t <= 0) return 0; let lo = 0, hi = N; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (T[m] <= t) lo = m; else hi = m; } return lo + (t - T[lo]) / (T[hi] - T[lo]); };
  const timeAt = (g) => (g >= N ? end + (g - N) / codaRate : lerp(T[Math.floor(g)], T[Math.min(N, Math.floor(g) + 1)], g - Math.floor(g)));
  const rateAt = (g) => (g >= N ? codaRate : lerp(rate[Math.floor(g)], rate[Math.min(N, Math.floor(g) + 1)], g - Math.floor(g)));

  // ---- where things are, for the camera: softer than the cars themselves so the framing never twitches
  const spot = (id, g) => { const c = idx.get(id); if (g >= N) { const s = frames[Math.min(total, Math.round(g))][c], q = donut && c === W ? [donut.cx, donut.cy] : [s[0], s[1]], k = smooth((g - N) / 18); return { x: lerp(track[c].cx[N], q[0], k), y: lerp(track[c].cy[N], q[1], k), h: track[c].ch[N], z: 0 }; } const i = Math.floor(g), j = Math.min(N, i + 1), f = g - i, t = track[c]; return { x: lerp(t.cx[i], t.cx[j], f), y: lerp(t.cy[i], t.cy[j], f), h: lerp(t.ch[i], t.ch[j], f), z: lerp(t.z[i], t.z[j], f) }; };
  const breachAt = new Map(); for (const e of events) if (e.type === 'breach') breachAt.set(e.wallId, e.t);
  const film = { frames, events, turns: K, turnTicks: TURN_TICKS, ticks: N, total, duration: dur, storyEnd: end, tickAt, timeAt, rateAt, base: 25, beats, winner: W >= 0 ? startVehicles[W].id : null, shots: [], captions: captionsOf(events, startVehicles, timeAt, W, end) };
  direct(film, { startVehicles, idx, spot, walls, map, breachAt, rng, dur, end, W, frames, tickAt, timeAt });
  film.poseAt = (t) => { const s = film.shots; let i = film._i || 0; if (!s[i] || t < s[i].t0) i = 0; while (i < s.length - 1 && t >= s[i + 1].t0) i++; film._i = i; const q = s[i]; return { shot: q, index: i, ...q.pose(clamp((t - q.t0) / (q.t1 - q.t0), 0, 1), tickAt(t), t) }; };
  return film;
}

function captionsOf(events, vehicles, timeAt, W, end) {
  const name = (id) => { const v = vehicles.find((q) => q.id === id); return v ? v.owner.name.toUpperCase() : '?'; }, out = [];
  for (const e of events) {
    let text = null;
    if (e.type === 'death') text = e.by != null && e.by !== e.id ? `${name(e.by)} TAKES OUT ${name(e.id)}` : `${name(e.id)} IS OUT`;
    else if (e.type === 'explode') text = events.some((q) => q.type === 'death' && q.id === e.id && Math.abs(q.t - e.t) < 12) ? null : `${name(e.id)} GOES UP`;
    else if (e.type === 'roll') text = `${name(e.id)} ROLLS IT`; else if (e.type === 'vault') text = `${name(e.id)} TAKES FLIGHT`; else if (e.type === 'jump') text = `${name(e.id)} JUMPS IT`; else if (e.type === 'wall' && e.kind === 'breach') text = `${name(e.id)} GOES STRAIGHT THROUGH`;
    if (text) out.push({ t: timeAt(e.t), text });
  }
  out.push({ t: end + 0.5, text: W >= 0 ? `${vehicles[W].owner.name.toUpperCase()} WINS` : 'NOBODY WALKS AWAY', final: true });
  return out;
}

// ---------------------------------------------------------------- the director
// Works through the film picking a run of shots. Each one is chosen from a handful of set-ups by trying them
// out: can it see the car the whole way, is it clear of buildings, does it catch the hit, is it a fresh angle.
function direct(film, S) {
  const { startVehicles, idx, spot, walls, map, breachAt, rng, dur, end, W, frames, tickAt, timeAt } = S;
  const beats = film.beats.map((b) => ({ ...b, t: timeAt(b.g) })).sort((a, b) => a.t - b.t);
  // keep the strongest beat in any three quarters of a second
  const main = []; for (const b of beats) { const p = main[main.length - 1]; if (p && b.t - p.t < 0.75) { if (b.w > p.w) main[main.length - 1] = b; } else main.push(b); }
  const goneAt = new Map(); for (const e of film.events) if (e.type === 'explode' || e.type === 'death') if (!goneAt.has(e.id)) goneAt.set(e.id, timeAt(e.t));
  const live = (id, t) => !(goneAt.has(id) && goneAt.get(id) < t);
  const busiest = (a, b) => { const s = {}; for (const q of beats) if (q.t >= a && q.t < b + 4) for (const id of [q.id, q.other]) if (id != null && live(id, a + 0.3)) s[id] = (s[id] || 0) + q.w / (1 + Math.max(0, q.t - b)); let best = null, w = -1; const recent = film.shots.slice(-2).map((q) => q.id); for (const v of startVehicles) { if (!live(v.id, a + 0.3)) continue; const k = (s[v.id] || 0) + rng() * 1.2 - (recent.includes(v.id) ? 1.4 : 0) + (Math.abs(frames[Math.round(tickAt(a))][idx.get(v.id)][3]) > 15 ? 1 : 0); if (k > w) { w = k; best = v.id; } } return best ?? startVehicles[0].id; };
  const add = (t0, t1, ctx) => { const s = choose(t0, t1, ctx); film.shots.push(s); return s; };

  const see = (eye, p, g) => { for (let i = 1; i < 14; i++) { const f = i / 14, z = lerp(eye[2], p.z, f), w = wallAt(walls, lerp(eye[0], p.x, f), lerp(eye[1], p.y, f), z, null, 0.02); if (w && !(breachAt.has(w.id) && breachAt.get(w.id) <= g)) return false; } return true; };
  const inFrame = (o, p, m = 1) => { const f = [o.look[0] - o.eye[0], o.look[1] - o.eye[1], o.look[2] - o.eye[2]], d = [p.x - o.eye[0], p.y - o.eye[1], p.z - o.eye[2]], c = (f[0] * d[0] + f[1] * d[1] + f[2] * d[2]) / ((Math.hypot(...f) || 1) * (Math.hypot(...d) || 1)); return Math.acos(clamp(c, -1, 1)) < o.fov * Math.PI / 360 * 1.15 * m; };

  const used = {};
  function setups(t0, t1, { id, other, beat, kind }) {
    const L = [], gb = beat ? beat.g : tickAt(lerp(t0, t1, 0.6)), at = (g) => spot(id, g), fwd = (h) => [Math.cos(h), Math.sin(h)];
    const B = at(gb), bx = beat && beat.e.x != null ? beat.e.x : B.x, by = beat && beat.e.y != null ? beat.e.y : B.y, bang = beat && beat.w >= 5.4, air = beat && ['jump', 'vault'].includes(beat.type), gun = beat && beat.type === 'shot';
    const push = (type, want, pose) => L.push({ type, want, pose });
    for (const s of [-1, 1]) {
      push('chase', kind === 'fill' ? 1.7 : gun ? 1.2 : 1.1, (u, g) => { const p = at(g), [c, q] = fwd(p.h), b = 2.05 - u * 0.4; return { eye: [p.x - c * b - q * s * 0.4, p.y - q * b + c * s * 0.4, p.z * 0.6 + 0.62 - u * 0.1], look: [p.x + c * 0.9, p.y + q * 0.9, p.z + 0.2], fov: 62, roll: s * 0.03 }; });
      push('nose', kind === 'fill' ? 1.4 : 1.2, (u, g) => { const p = at(g), [c, q] = fwd(p.h + s * (0.45 + u * 0.35)), b = 1.5 + u * 0.25; return { eye: [p.x + c * b, p.y + q * b, p.z * 0.7 + 0.24 + u * 0.12], look: [p.x, p.y, p.z + 0.2], fov: 52, roll: -s * 0.05 }; });
      push('wheel', kind === 'fill' ? 1.5 : 0.6, (u, g) => { const p = at(g), [c, q] = fwd(p.h); return { eye: [p.x - c * 0.72 - q * s * 0.6, p.y - q * 0.72 + c * s * 0.6, p.z + 0.17], look: [p.x + c * 1.4 - q * s * 0.1, p.y + q * 1.4 + c * s * 0.1, p.z + 0.24], fov: 72, roll: s * 0.07 }; });
      for (const d of [1.0, 1.9]) { const m = at(tickAt(lerp(t0, t1, bang ? 0.5 : 0.62))), [c, q] = fwd(m.h), X = bang ? bx : m.x, Y = bang ? by : m.y, a = rng() * 0.9, e = [X + c * a - q * s * d, Y + q * a + c * s * d, d < 1.5 ? 0.17 : 0.42]; push('tripod', kind === 'fill' ? 1.5 : air ? 3 : bang ? 2.3 : 1.5, (u, g) => { const p = at(g), k = Math.hypot(p.x - e[0], p.y - e[1]) || 0.5; return { eye: e, look: [p.x, p.y, p.z + (bang ? 0.3 : 0.18)], fov: clamp(2 * Math.atan(1.15 / k) * 57.3, 26, bang ? 66 : 60), roll: s * 0.04 }; }); }
      if (bang) { const a0 = at(gb).h + s * (0.8 + rng()); push('orbit', air ? 1.6 : 2.4, (u, g) => { const p = at(g), k = smooth((g - gb + 14) / 20), X = lerp(p.x, bx, k * (air ? 0 : 0.7)), Y = lerp(p.y, by, k * (air ? 0 : 0.7)), a = a0 + s * u * 1.15, r = 3.1 - u * 0.5; return { eye: [X + Math.cos(a) * r, Y + Math.sin(a) * r, 0.62 + u * 0.35], look: [X, Y, p.z + 0.45], fov: 54, roll: s * 0.05 }; }); }
      if (other != null) push('duel', gun ? 2.7 : bang ? 1.5 : 1.9, (u, g) => { const a = spot(other, g), b = at(g); let dx = b.x - a.x, dy = b.y - a.y; const l = Math.hypot(dx, dy) || 1; dx /= l; dy /= l; const k = Math.min(0.62, 1.6 / l + 0.25); return { eye: [a.x - dx * 1.45 - dy * s * 0.55, a.y - dy * 1.45 + dx * s * 0.55, a.z + 0.62], look: [lerp(a.x, b.x, k), lerp(a.y, b.y, k), 0.22], fov: 52 - Math.min(14, l), roll: s * 0.02 }; });
    }
    const h0 = rng() * TAU; push('chopper', kind === 'open' ? 1 : 0.8, (u, g) => { const p = at(g), a = h0 + u * 0.5; return { eye: [p.x + Math.cos(a) * 3.6, p.y + Math.sin(a) * 3.6, 4.4 - u * 0.5], look: [p.x, p.y, p.z + 0.1], fov: 44, roll: 0 }; });
    push('overhead', -0.6, (u, g) => { const p = at(g); return { eye: [p.x + 0.01, p.y + 1.1, 6.6 - u], look: [p.x, p.y, 0.1], fov: 46, roll: 0.1 - u * 0.2 }; });
    if (kind === 'open') { const cx = map.width / 2, cy = map.height / 2; L.length = 0; for (let i = 0; i < 6; i++) { const a = i / 6 * TAU + 0.4; push('crane', 3, (u, g) => { const p = at(g), k = smooth(u), r = lerp(15, 3.2, k); return { eye: [lerp(cx, p.x, k * 0.85) + Math.cos(a + k * 0.7) * r, lerp(cy, p.y, k * 0.85) + Math.sin(a + k * 0.7) * r, lerp(10.5, 1.3, k)], look: [lerp(cx, p.x, smooth(u * 1.4)), lerp(cy, p.y, smooth(u * 1.4)), 0.25], fov: 56, roll: 0 }; }); } }
    if (kind === 'coda') { L.length = 0; for (let i = 0; i < 8; i++) { const a = i / 8 * TAU; push('hero', 3, (u, g) => { const p = at(g), k = smooth(u), r = lerp(2.4, 3.6, k); return { eye: [p.x + Math.cos(a + u * 1.1) * r, p.y + Math.sin(a + u * 1.1) * r, lerp(0.3, 1.7, k)], look: [p.x, p.y, 0.25], fov: 54, roll: (1 - k) * 0.08 }; }); } push('overhead', 0, (u, g) => { const p = at(g); return { eye: [p.x + 0.01, p.y + 1.4, 5 + u * 2.4], look: [p.x, p.y, 0.1], fov: 46, roll: 0 }; }); }
    return L;
  }
  function choose(t0, t1, ctx) {
    const list = setups(t0, t1, ctx), prev = film.shots[film.shots.length - 1], prev2 = film.shots[film.shots.length - 2]; let best = null;
    const lastDir = prev ? (() => { const g = tickAt(t0), o = prev.pose(1, g), p = spot(ctx.id, g); return Math.atan2(o.eye[1] - p.y, o.eye[0] - p.x); })() : null;
    for (const c of list) {
      let s = c.want + rng() * 0.6; if (prev && prev.type === c.type) s -= 1.6; if (prev2 && prev2.type === c.type) s -= 0.6; s -= 0.11 * (used[c.type] || 0); // spread the set-ups around
      let clear = 0, bad = 0; const U = [0.02, 0.2, 0.4, 0.55, 0.7, 0.85, 0.99];
      for (const u of U) {
        const t = lerp(t0, t1, u), g = tickAt(t), o = c.pose(u, g), p = spot(ctx.id, g); p.z += 0.18;
        const key = ctx.beat && Math.abs(t - ctx.beat.t) < 0.7 ? 1.8 : 1;
        if (wallAt(walls, o.eye[0], o.eye[1], o.eye[2], null, 0.16)) { s -= 2.2; bad++; } else if (!see(o.eye, p, g)) s -= 1.1 * key; else clear++;
        const rp = rampAt(map, o.eye[0], o.eye[1]); if (rp && o.eye[2] < rp.h + 0.12) { s -= 1.5; bad++; }
        const out = Math.max(-o.eye[0], o.eye[0] - map.width, -o.eye[1], o.eye[1] - map.height); if (out > -0.35 && o.eye[2] < 0.55) s -= 1.2; if (out > 2.2 && o.eye[2] < 4) s -= 1.5;
        if (!inFrame(o, p)) s -= 0.9 * key;
        if (ctx.other != null) { const q = spot(ctx.other, g); q.z += 0.18; if (inFrame(o, q, 0.95) && see(o.eye, q, g)) s += 0.16 * key; }
        const row = frames[Math.round(g)]; for (let k = 0; k < row.length; k++) if (!(row[k][6] & 64) && Math.hypot(row[k][0] - o.eye[0], row[k][1] - o.eye[1], (row[k][4] + 0.2 - o.eye[2]) * 1.2) < 0.46) { s -= 1.4; bad++; }
      }
      if (lastDir != null && prev.id === ctx.id) { const o = c.pose(0, tickAt(t0)), p = spot(ctx.id, tickAt(t0)); const d = Math.abs(normAngle(Math.atan2(o.eye[1] - p.y, o.eye[0] - p.x) - lastDir)); if (d < 0.5 && !(prev.type !== c.type && ['chopper', 'overhead', 'crane'].includes(prev.type))) s -= 1.3; } // no jump cuts
      if (!best || s > best.score) best = { type: c.type, pose: c.pose, score: s, clear: clear / U.length, bad };
    }
    used[best.type] = (used[best.type] || 0) + 1;
    return { t0, t1, id: ctx.id, other: ctx.other ?? null, kind: ctx.kind, beat: ctx.beat || null, ...best };
  }

  let t = 0, bi = 0; const story = end;
  { const first = main.find((b) => b.t > 1.6), id = busiest(0, 3), stop = Math.min(3.4, first ? Math.max(1.7, first.t - 0.9) : 3.4, story); add(0, stop, { id, kind: 'open' }); t = stop; }
  while (t < story - 0.05) {
    while (bi < main.length && main[bi].t < t + 0.25) bi++;
    const b = main[bi], room = b ? b.t - t : Infinity;
    if (b && room < 3.1) {
      // close enough: this shot carries the hit and stays for the aftermath
      const next = main[bi + 1], hold = b.w >= 8 ? 2.1 : b.w >= 5.4 ? 1.7 : 1.05; let stop = b.t + hold; if (next && next.t - 0.35 < stop && next.w >= b.w - 2) stop = Math.max(b.t + 0.6, next.t - 0.35);
      if (room > 1.9 && stop - t > 3.4) { const cut = b.t - 0.95; const lead = b.other != null && live(b.other, t) ? b.other : b.id; add(t, cut, { id: lead, other: lead === b.id ? b.other : b.id, kind: 'fill' }); t = cut; }
      stop = Math.min(stop, story); if (story - stop < 1.1) stop = story; add(t, stop, { id: b.id, other: b.other, beat: b, kind: 'beat' }); t = stop; bi++;
    } else {
      let len = 2.3 + rng() * 1.2; if (room !== Infinity) { const free = room - 1.5; len = free < len * 1.5 ? Math.max(1.5, free) : len; } let stop = t + len; if (story - stop < 1.4) stop = story;
      add(t, stop, { id: busiest(t, stop), kind: 'fill' }); t = stop;
    }
  }
  const hero = W >= 0 ? startVehicles[W].id : beats.length ? beats[beats.length - 1].id : startVehicles[0].id;
  film.shots[film.shots.length - 1].t1 = story; add(story, dur, { id: hero, kind: 'coda' });
}
