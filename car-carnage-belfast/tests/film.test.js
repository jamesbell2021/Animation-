// The end-of-match film, checked without a browser: bots fight on every arena, then the film is walked from
// end to end to prove that it never stops, never skips and never looks at the inside of a building.
import { MAPS } from '../web/shared/maps.js';
import { createMatch, resolveTurn, vehicleSummary, circleOverlapPoly, obbCorners } from '../web/shared/engine.js';
import { botOrders } from '../web/shared/ai.js';
import { STOCK, PLAYER_COLORS, DEFAULT_OPTIONS } from '../web/shared/data.js';
import { buildFilm, TURN_TICKS } from '../web/client/film.js';
import { wallAt, inWall } from '../web/client/ps1/heights.js';

let failures = 0; const check = (c, m) => { if (!c) { failures++; console.log('  FAIL', m); } };
const copy = (o) => JSON.parse(JSON.stringify(o));
function match(map, seed, turns) {
  const players = Array.from({ length: 8 }, (_, i) => { const d = STOCK[(seed + i * 3) % STOCK.length]; return { id: 'p' + i, name: 'Bot ' + i, color: PLAYER_COLORS[i], bot: true, skill: 0, def: { ...d, color: PLAYER_COLORS[i] } }; });
  const st = createMatch(map, players, { ...DEFAULT_OPTIONS, maxTurns: turns, startSpeed: 30 }, seed * 37 + 5), start = copy(st.vehicles.map(vehicleSummary)), history = [];
  while (!st.over && st.turn <= turns) { const o = {}; for (const v of st.vehicles) if (v.status === 'alive') o[v.owner.id] = botOrders(st, map, v, seed + st.turn); const tl = resolveTurn(st, o, map); history.push(copy({ turn: tl.turn, timeline: tl, vehicles: st.vehicles.map(vehicleSummary), counters: st.counters, walls: st.walls.map((w) => ({ id: w.id, dp: w.dp, breached: w.breached })) })); }
  return { start, history, standings: st.standings };
}

for (const map of MAPS) for (const [seed, turns] of [[1, 30], [2, 15], [3, 60]]) {
  const m = match(map, seed, turns), f = buildFilm(m.history, m.start, map, { standings: m.standings }), tag = `${map.id} #${seed}`, step = 1 / 30;
  check(f.turns === m.history.length && f.ticks === m.history.length * TURN_TICKS, tag + ': every turn is in the film');
  // the clock: every frame of film moves the match on, including across every turn line
  let slowest = Infinity, prev = f.tickAt(0); for (let t = step; t < f.duration; t += step) { const g = f.tickAt(t); slowest = Math.min(slowest, (g - prev) / step); prev = g; }
  check(slowest > 4, `${tag}: never stops (slowest ${slowest.toFixed(1)} ticks a second)`); check(f.tickAt(f.duration) >= f.total - 1e-6, tag + ': reaches the end'); check(f.duration < 150, `${tag}: a sensible length (${f.duration.toFixed(0)}s)`);
  // no car jumps, and a car on a steady course does not stutter between phases
  let jump = 0, stop = 0, steady = 0; const hit = new Set(); for (const e of f.events) if (['collision', 'wall', 'jump', 'land', 'vault', 'roll', 'mine', 'death', 'explode', 'speed', 'text', 'crash', 'skid', 'control'].includes(e.type)) for (const id of [e.id, e.a, e.b]) if (id != null) for (let g = e.t - 30; g <= e.t + 30; g++) hit.add(id + ':' + g);
  for (let g = 1; g <= f.ticks; g++) f.frames[g].forEach((s, c) => { const p = f.frames[g - 1][c], d = Math.hypot(s[0] - p[0], s[1] - p[1]); jump = Math.max(jump, d); if (g < f.ticks - 4 && !(s[6] & 66) && s[3] >= 30 && !hit.has(m.start[c].id + ':' + g)) { steady++; if (d < 0.02) stop++; } });
  check(jump < 0.5, `${tag}: no jumps (${jump.toFixed(2)})`); check(stop === 0, `${tag}: ${stop} of ${steady} steady frames standing still`);
  // the cut: shots meet end to end, last long enough to read, and keep the camera out of the walls
  let blind = 0, inside = 0, n = 0; const broken = new Map(); for (const e of f.events) if (e.type === 'breach') broken.set(e.wallId, e.t);
  f.shots.forEach((s, i) => { check(i === 0 ? s.t0 === 0 : Math.abs(s.t0 - f.shots[i - 1].t1) < 1e-6, tag + ': no gap between shots'); check(s.t1 - s.t0 > 0.55 && s.t1 - s.t0 < 6, `${tag}: shot length ${(s.t1 - s.t0).toFixed(2)}`); if (s.clear < 0.4) blind++; });
  check(Math.abs(f.shots[f.shots.length - 1].t1 - f.duration) < 1e-6, tag + ': the last shot runs to the end'); check(blind <= 1, `${tag}: ${blind} shots cannot see their car`); check(new Set(f.shots.map((s) => s.type)).size >= 5, tag + ': a proper mix of angles');
  for (let t = 0; t < f.duration; t += 0.1) { const p = f.poseAt(t); n++; check([...p.eye, ...p.look, p.fov].every(Number.isFinite), tag + ': camera is a real place'); if (wallAt(map.walls.map((w, i) => ({ ...w, id: i })), p.eye[0], p.eye[1], p.eye[2], null, 0)) inside++; }
  check(inside / n < 0.02, `${tag}: camera inside a wall ${inside} of ${n}`);
  console.log(tag.padEnd(14), `${m.history.length} turns, ${f.duration.toFixed(1)}s, ${f.shots.length} shots, slowest ${slowest.toFixed(0)} ticks/s`);
}

// round obstacles must push a car away, not swallow it
{ const o = circleOverlapPoly(1, 0, 0.5, obbCorners(0.2, 0, 0, 1, 0.5)); check(o && o.nx > 0.99, 'a circle ahead of the car reads as ahead'); }
for (const map of MAPS) { const m = match(map, 5, 30); let stuck = 0; for (const h of m.history) for (const fr of h.timeline.frames) for (const s of fr) if (!(s[6] & 64)) for (const [i, w] of map.walls.entries()) if (w.kind === 'circle' && !h.walls[i].breached && inWall(w, s[0], s[1], -0.05)) stuck++; check(stuck === 0, `${map.id}: ${stuck} frames with a car inside a round obstacle`); }

console.log(failures ? failures + ' failures' : 'all film checks passed'); process.exit(failures ? 1 : 0);
