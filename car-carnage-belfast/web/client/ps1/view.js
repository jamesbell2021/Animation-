// Car Carnage: Belfast Edition - the 3D view. Same game, same playback as the flat renderer it extends; this
// one stands the arena up as textured low-poly models and films it. Labels and orders are drawn crisp on top.

import { Renderer } from '../render.js';
import { renderGround } from '../art.js';
import { PS1, Batch, camera, project, unproject } from './gl.js';
import { TILE, paintSheet, paintSky } from './textures.js';
import { buildArena, buildGround, buildSky, carModel, emit, rot, mul, hexRgb, PARTS, ROOF, wheelSpots, wheelKind, wheelR, gunModel } from './models.js';
import { wallAt, rampAt, inWater, wallTop } from './heights.js';

const TAU = Math.PI * 2, FOV = 26, TEX = 16;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v)), lerp = (a, b, t) => a + (b - a) * t, smooth = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };
const FOG = [0.6, 0.33, 0.2], CLEAR = [0.16, 0.11, 0.13];
const rgba = (() => { const m = new Map(); return (s) => { let c = m.get(s); if (c) return c; if (s[0] === '#') { const h = s.length === 4 ? '#' + s[1] + s[1] + s[2] + s[2] + s[3] + s[3] : s; c = [...hexRgb(h), 1]; } else { const q = s.match(/[\d.]+/g).map(Number); c = [q[0] / 255, q[1] / 255, q[2] / 255, q[3] ?? 1]; } m.set(s, c); return c; }; })();

export class Renderer3D extends Renderer {
  constructor(canvas, fx, audio) {
    super(canvas, fx, audio);
    this.ps = new PS1(); this.sheetCanvas = paintSheet();
    this.dyn = new Batch(1 << 18); this.decal = new Batch(1 << 16); this.alpha = new Batch(1 << 16); this.addB = new Batch(1 << 16); this.waterB = new Batch(1 << 16);
    this.vis = new Map(); this.turrets = new Map(); this.yaw = 0; this.pose = null; this.fitCache = new Map(); this.upright = 0; this.cut = 0;
    this.upload(); this.ps.onRestore = () => { this.upload(); if (this.map) this.buildScene(); };
    fx.floor = (x, y) => { if (!this.map) return 0; const r = rampAt(this.map, x, y); if (r) return r.h; return inWater(this.map, x, y) ? null : 0; };
    fx.solid = (x, y, z) => (this.walls ? wallAt(this.walls, x, y, z, this.breached) || (z < 0.32 && this.map && (x < 0 || y < 0 || x > this.map.width || y > this.map.height) && x > -0.3 && y > -0.3 && x < this.map.width + 0.3 && y < this.map.height + 0.3) : null);
    fx.sound = (k, x, y, v) => { const p = this.panOf(x, y); if (k === 'clank') audio.clank(p, v); else if (k === 'thud') audio.thud(p); else audio.explosion(audio.now(), k === 'boom' ? 1.1 : 0.35, p); };
    this.is3D = true;
  }
  upload() { this.sheet = this.ps.texture(this.sheetCanvas); this.skyMesh = this.ps.mesh(buildSky()); }
  resize() { super.resize(); if (this.fitCache) this.fitCache.clear(); }
  setMap(map) { super.setMap(map); this.vis.clear(); this.buildScene(); }
  buildScene() {
    const map = this.map, ps = this.ps;
    // the ground is painted at 16 texels an inch, then given long evening shadows
    const g = renderGround(map, TEX, false); const s = document.createElement('canvas'); s.width = g.width; s.height = g.height; const c = s.getContext('2d'); c.scale(TEX, TEX); c.fillStyle = '#000';
    for (const w of map.walls) { const h = Math.min(4.6, wallTop(w)), n = Math.ceil(h / 0.08); for (let i = 0; i <= n; i++) { const o = i / n * h; c.save(); c.translate(o * 0.5, o * 0.43); c.beginPath(); if (w.kind === 'circle') c.arc(w.x, w.y, w.style === 'tree' ? w.r * 0.5 + 0.35 * i / n : w.style === 'craneleg' ? 0.32 : w.r, 0, TAU); else if (w.kind === 'poly') w.pts.forEach(([x, y], k) => (k ? c.lineTo(x, y) : c.moveTo(x, y))); else c.rect(w.x, w.y, w.w, w.h); c.fill(); c.restore(); } }
    const gc = g.getContext('2d'); gc.setTransform(1, 0, 0, 1, 0, 0); gc.globalAlpha = 0.5; gc.drawImage(s, 0, 0); gc.globalAlpha = 1;
    ps.freeTexture(this.groundTex); ps.freeTexture(this.markTex); ps.freeTexture(this.skyTex);
    this.groundTex = ps.texture(g); this.groundMesh = ps.mesh(buildGround(map), this.groundMesh); this.skyTex = ps.texture(paintSky(map.theme));
    this.markSmall = document.createElement('canvas'); this.markSmall.width = g.width; this.markSmall.height = g.height; this.markTex = ps.texture(this.markSmall); this.marksDirty = true; this.wallKey = null;
  }
  // rebuild the walls only when one has been knocked about
  syncWalls() {
    const k = this.walls.map((w) => (this.breached.has(w.id) ? 'x' : w.maxDp < 9999 ? Math.ceil(w.dp / w.maxDp * 3) : 9)).join(''); if (k === this.wallKey) return; this.wallKey = k;
    const a = buildArena(this.map, this.walls, this.breached); this.solidMesh = this.ps.mesh(a.solid, this.solidMesh); this.overMesh = this.ps.mesh(a.over, this.overMesh);
  }
  syncMarks() { if (!this.marksDirty || this.time - (this.lastMarks || 0) < 0.08) return; this.marksDirty = false; this.lastMarks = this.time; const c = this.markSmall.getContext('2d'); c.clearRect(0, 0, this.markSmall.width, this.markSmall.height); c.drawImage(this.marks, 0, 0, this.markSmall.width, this.markSmall.height); this.ps.updateTexture(this.markTex, this.markSmall); }
  panOf(x, y = 0) { if (!this.view) return 0; const e = this.view.eye, r = this.view.right, dx = x - e[0], dy = y - e[1]; return clamp((dx * r[0] + dy * r[1]) / (6 + Math.hypot(dx, dy) * 0.7), -1, 1); }

  // ------------------------------------------------------------ the camera
  // Outside the film the camera is still "a point on the ground and a zoom", leaning over as it closes in.
  free() { const i = this.insets, w = Math.max(80, this.W - i.l - i.r), h = Math.max(80, this.H - i.t - i.b); return { w, h, sx: (i.l - i.r) / this.W, sy: (i.b - i.t) / this.H }; }
  lean(zoom) { return lerp(68, 42, smooth((zoom / Math.max(1, this.fitZoom || zoom) - 1.15) / 2.2)) * Math.PI / 180; }
  orbitCam(c, pitch, yaw = 0) {
    const d = this.H / (2 * Math.tan(FOV * Math.PI / 360) * c.zoom), f = this.free(), cp = Math.cos(pitch) * d;
    return camera([c.x + Math.sin(yaw) * cp, c.y + Math.cos(yaw) * cp, Math.sin(pitch) * d], [c.x, c.y, 0], FOV, this.W / this.H, Math.max(0.3, d * 0.12), d * 3 + 60, 0, f.sx, f.sy);
  }
  fitMap(instant) {
    if (!this.map || !this.fitCache) return;
    const i = this.insets, key = [this.W, this.H, i.l, i.t, i.r, i.b, this.map.id].join(); let t = this.fitCache.get(key);
    if (!t) {
      const M = this.map, f = this.free(), pitch = 68 * Math.PI / 180; let lo = 2, hi = 200; t = { x: M.width / 2, y: M.height / 2, zoom: 10 };
      for (let k = 0; k < 18; k++) {
        t.zoom = (lo + hi) / 2; let ok = true;
        for (let j = 0; j < 8; j++) { const c = this.orbitCam(t, pitch), a = project(c, 0, 0, 0)[1], b = project(c, 0, M.height, 0)[1]; t.y += (((a + b) / 2 - f.sy) * this.H / 2) / t.zoom * -0.9; }
        const c = this.orbitCam(t, pitch); for (const [x, y] of [[-0.3, -0.3], [M.width + 0.3, -0.3], [-0.3, M.height + 0.3], [M.width + 0.3, M.height + 0.3]]) { const p = project(c, x, y, 0); if (Math.abs(p[0] - f.sx) > f.w / this.W || Math.abs(p[1] - f.sy) > f.h / this.H) ok = false; }
        if (ok) lo = t.zoom; else hi = t.zoom;
      }
      this.fitCache.set(key, t);
    }
    this.fitZoom = t.zoom; const b = this.playback && !this.playback.done && !instant && !this.attract ? this.actionBox : null;
    if (b) { const f = this.free(), z = Math.min(f.w / (b.w + 7), f.h / (b.h * 0.85 + 6)); if (z > t.zoom * 1.1) { this.camTarget = { x: b.x, y: b.y, zoom: Math.min(z, t.zoom * 2.7) }; return; } }
    this.camTarget = { ...t }; if (instant) this.cam = { ...t };
  }
  // while a turn plays out, close in on whoever is in the thick of it, and always keep the player's own car in shot
  play(tl, base, opts) {
    super.play(tl, base, opts); this.actionBox = null; if (opts.director === false) return;
    const hot = new Set(); for (const e of tl.events) { if (e.type === 'shot' && e.hit) { hot.add(e.from); hot.add(e.to); } else if (['collision', 'death', 'explode', 'roll', 'vault', 'jump', 'mine', 'wall', 'spin'].includes(e.type) && e.kind !== 'scrape') for (const id of [e.id, e.a, e.b]) if (id != null) hot.add(id); }
    if (this.myVehicleId != null) hot.add(this.myVehicleId);
    let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; base.forEach((v, i) => { if (!hot.has(v.id) || v.status !== 'alive') return; for (const f of [tl.frames[0], tl.frames[tl.frames.length - 1]]) { const s = f[i]; x0 = Math.min(x0, s[0]); x1 = Math.max(x1, s[0]); y0 = Math.min(y0, s[1]); y1 = Math.max(y1, s[1]); } });
    if (x1 >= x0) this.actionBox = { x: (x0 + x1) / 2, y: (y0 + y1) / 2, w: x1 - x0, h: y1 - y0 };
  }
  minZoom() { return this.map ? (this.fitZoom || 8) * 0.7 : 5; }
  now() {
    if (this.pose) { const p = this.pose; return camera(p.eye, p.look, p.fov * (this.W < this.H ? 1.35 : 1), this.W / this.H, 0.07, 130, p.roll || 0); }
    if (this.attract) { const c = { ...this.cam, zoom: this.cam.zoom * 1.55 }; return this.orbitCam(c, 0.42, this.time * 0.07); }
    return this.orbitCam(this.cam, this.lean(this.cam.zoom), 0);
  }
  worldToScreen(x, y, z = 0) { const p = project(this.view || this.now(), x, y, z); return [(p[0] + 1) * this.W / 2, (1 - p[1]) * this.H / 2, p[2]]; }
  screenToWorld(sx, sy) { return unproject(this.now(), sx / this.W * 2 - 1, 1 - sy / this.H * 2); }

  // throw a car into the air for show; the rules still have it on the ground, so it comes straight back down
  kick(id, vz, flips = 0) { const s = this.vis.get(id); if (!s) return; s.z += 0.03; s.vz = Math.max(s.vz, vz); s.up = true; if (flips) { s.flip = 0; s.flipRate = flips * TAU / (2 * vz / 9); s.flipTo = Math.abs(flips) * TAU; } }

  // ------------------------------------------------------------ per-car motion the rules do not track
  update(dt) {
    super.update(dt);
    if (!this.map) return;
    this.upright = lerp(this.upright, this.pose || this.attract ? 1 : 0, 1 - Math.exp(-dt * 6));
    const k = dt * (this.pace ?? 1);
    for (const v of this.currentVehicles()) {
      let s = this.vis.get(v.id); if (!s) { s = { x: v.x, y: v.y, h: v.heading, z: 0, vz: 0, spin: 0, pitch: 0, lean: 0, steer: 0, sp: 0 }; this.vis.set(v.id, s); }
      const dx = v.x - s.x, dy = v.y - s.y, d = Math.hypot(dx, dy), fwd = dx * Math.cos(v.heading) + dy * Math.sin(v.heading), dh = Math.atan2(Math.sin(v.heading - s.h), Math.cos(v.heading - s.h));
      const r = rampAt(this.map, v.x, v.y), goal = (r ? r.h : 0) + (v.z || 0) * 1.5;
      if (d > 3) { s.z = goal; s.vz = 0; } else if (goal >= s.z - 0.002 && !(s.up && s.vz > 0)) { s.vz = Math.max(0, (goal - s.z) / Math.max(k, 1e-3) * 0.3); s.z = lerp(s.z, goal, Math.min(1, k * 14)); } else { s.vz -= 9 * k; s.z = Math.max(goal, s.z + s.vz * k); if (s.z === goal && s.vz <= 0) { // drops off the end of a ramp under gravity, and lands with a bang
        if (s.up && s.vz < -2) { const h = -s.vz; this.fx.sparks(v.x, v.y, 8 * h, '#ffd27a', 2 + h, 0.05); this.fx.smoke(v.x, v.y, 12, 'rgba(150,130,105,0.55)', 0.3, 0, 0, 0.05); this.fx.shakeBy(h * 0.14); this.fx.sound('thud', v.x, v.y, 1); if (h > 3.5) { this.fx.shed(v, 'L', 1, 1.1); this.fx.shed(v, 'R', 1, 1.1); this.fx.fire(v.x, v.y, 10, 0.4); } s.vz = h * 0.28; s.z += 0.01; if (s.vz < 1) { s.up = false; s.vz = 0; } s.flip = 0; s.flipRate = 0; } else { s.up = false; s.vz = 0; s.flip = 0; s.flipRate = 0; } } }
      if (s.flipRate) { s.flip += s.flipRate * k; if (Math.abs(s.flip) >= s.flipTo) { s.flip = 0; s.flipRate = 0; } }
      const sp = k > 1e-4 ? fwd / k : 0, acc = clamp((sp - s.sp) * 0.02, -0.1, 0.1), rate = k > 1e-4 ? dh / k : 0; s.sp = lerp(s.sp, sp, 0.2);
      const slope = r ? r.slope * Math.cos(v.heading - r.angle) : v.air ? 0.22 * Math.cos(Math.min(1, v.z || 0) * 2.6) : 0;
      s.pitch = lerp(s.pitch, slope + acc, Math.min(1, dt * 9)); s.lean = lerp(s.lean, clamp(-rate * Math.min(1, Math.abs(sp) / 3) * 0.05, -0.13, 0.13), Math.min(1, dt * 8)); s.steer = lerp(s.steer, clamp(rate * 0.28, -0.55, 0.55), Math.min(1, dt * 9));
      s.spin -= fwd / 0.1; s.x = v.x; s.y = v.y; s.h = v.heading;
    }
  }

  // ------------------------------------------------------------ drawing
  oddOne(v) { let h = 0; for (const c of String(v.id) + v.name) h = (h * 31 + c.charCodeAt(0)) >>> 0; return h; }
  putCar(v, B, tintK = 1) {
    const s = this.vis.get(v.id) || { z: 0, spin: 0, pitch: 0, lean: 0, steer: 0 }, wreck = v.status !== 'alive', col = hexRgb(v.color), roll = (v.rollAngle || 0) + (s.flip || 0), H = 0.17, hw = v.wid * 0.5;
    let M = rot(v.heading, s.pitch, s.lean); if (roll) M = mul(M, rot(0, 0, roll));
    // turn over about the middle of the car, resting on whatever is underneath
    const lift = roll ? Math.abs(Math.sin(roll)) * hw + Math.abs(Math.cos(roll)) * H - H : 0, cz = s.z + lift + H, spots = wheelSpots(v), R = wheelR(v), wheel = PARTS[wheelKind(v)];
    let tiltX = 0, tiltY = 0; if (!roll) for (const w of spots) if (w.t.dp <= 0) { tiltX += Math.sign(w.p[0]) * 0.05; tiltY += Math.sign(w.p[1]) * 0.07; } if (wreck && !roll) { tiltX += 0.03; tiltY += (this.oddOne(v) % 2 ? 0.05 : -0.05); } if (tiltX || tiltY) M = mul(M, rot(0, -tiltX, -tiltY));
    const up = [M[2], M[5], M[8]], ox = v.x - up[0] * H, oy = v.y - up[1] * H, oz = cz - up[2] * H, at = (x, y, z) => [ox + M[0] * x + M[1] * y + M[2] * z, oy + M[3] * x + M[4] * y + M[5] * z, oz + M[6] * x + M[7] * y + M[8] * z];
    const token = this.pose || this.attract ? 1 : lerp(1.3, 1, smooth((this.cam.zoom - 20) / 22)); if (token > 1.001) M = M.map((q) => q * token);
    emit(B, carModel(v), M, ox, oy, oz, col, tintK);
    const lost = wreck ? this.oddOne(v) % spots.length : -1;
    for (const [i, w] of spots.entries()) { if (wreck ? i === lost : w.t.dp <= 0) continue; const p = at(w.p[0], w.p[1], R); emit(B, wheel, mul(mul(M, rot(w.steer ? s.steer : 0, 0, 0)), rot(0, s.spin, 0)), p[0], p[1], p[2], col, tintK * (wreck ? 0.55 : 1)); }
    const tw = (v.weapons || []).filter((w) => w.side === 'T' && w.dp > 0);
    if (v.turret && !wreck) { const z = ROOF(v), T = mul(M, rot(v.turretAngle || 0, 0, 0)), p = at(v.style === 'pickup' ? 0.06 : -0.06, 0, z); emit(B, PARTS.turret, T, p[0], p[1], p[2], col, tintK); tw.forEach((w, i) => { const y = (i - (tw.length - 1) / 2) * 0.1; emit(B, gunModel(w), T, p[0] + T[0] * 0.08 + T[1] * y, p[1] + T[3] * 0.08 + T[4] * y, p[2] + T[6] * 0.08 + T[7] * y + 0.02, col, tintK); }); }
    return { at, M };
  }
  decalQuad(x, y, L, W, a, tile, col, z = 0.02) { const c = Math.cos(a), s = Math.sin(a), P = (f, l) => [x + c * f - s * l, y + s * f + c * l, z]; this.decal.quad(P(-L, -W), P(L, -W), P(L, W), P(-L, W), TILE[tile], col); }
  line(x1, y1, x2, y2, w, col, z = 0.05) { const a = Math.atan2(y2 - y1, x2 - x1); this.decalQuad((x1 + x2) / 2, (y1 + y2) / 2, Math.hypot(x2 - x1, y2 - y1) / 2, w / 2, a, 'plain', col, z); }
  sprite(B, x, y, z, s, tile, col, spin = 0, sy = s) { const v = this.view, c = Math.cos(spin), q = Math.sin(spin), R = v.right, U = v.up; const P = (a, b) => { const r = (a * c - b * q) * s, u = (a * q + b * c) * sy; return [x + R[0] * r + U[0] * u, y + R[1] * r + U[1] * u, z + R[2] * r + U[2] * u]; }; B.quad(P(-1, 1), P(1, 1), P(1, -1), P(-1, -1), TILE[tile], col); }
  streak(B, a, b, w, tile, col) { // a ribbon that always faces the camera
    const e = this.view.eye, d = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], t = [e[0] - a[0], e[1] - a[1], e[2] - a[2]]; let n = [d[1] * t[2] - d[2] * t[1], d[2] * t[0] - d[0] * t[2], d[0] * t[1] - d[1] * t[0]]; const l = Math.hypot(...n) || 1; n = n.map((q) => q / l * w / 2);
    B.quad([a[0] - n[0], a[1] - n[1], a[2] - n[2]], [b[0] - n[0], b[1] - n[1], b[2] - n[2]], [b[0] + n[0], b[1] + n[1], b[2] + n[2]], [a[0] + n[0], a[1] + n[1], a[2] + n[2]], TILE[tile], col);
  }
  draw() {
    const ps = this.ps, ctx = this.ctx, cw = this.canvas.width, ch = this.canvas.height;
    if (!this.map || ps.lost) { ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.fillStyle = '#0b0d10'; ctx.fillRect(0, 0, cw, ch); return; }
    const film = !!this.pose, low = film || this.attract;
    // whole-number pixels: about 320x240's worth for the film, finer while you are reading the map
    const f = Math.max(1, Math.round(Math.sqrt(cw * ch) / (low ? 341 : 533))); this.pix = f; ps.resize(Math.ceil(cw / f), Math.ceil(ch / f));
    this.syncWalls(); this.syncMarks();
    const cam = this.view = this.shaken(), fx = this.fx, t = this.time, zK = lerp(0.62, 1, this.upright);
    for (const b of [this.dyn, this.decal, this.alpha, this.addB, this.waterB]) b.clear();
    const vehicles = this.currentVehicles();
    this.idleEffects(vehicles);
    // cars, their shadows and headlights
    for (const v of vehicles) {
      if (v.status === 'gone') continue;
      const s = this.vis.get(v.id), z = s ? s.z : 0, r = rampAt(this.map, v.x, v.y), fl = r ? r.h : 0, h = Math.max(0, z - fl);
      if (!r) this.decalQuad(v.x + h * 0.4, v.y + h * 0.34, v.len * (0.54 + h * 0.06), v.wid * (0.58 + h * 0.08), v.heading, 'shadow', [0, 0, 0, 0.55 / (1 + h * 0.6)], 0.022);
      this.putCar(v, this.dyn);
      if (v.status === 'alive' && !(v.rollAngle > 0.4) && h < 0.2 && !r) { const c = Math.cos(v.heading), q = Math.sin(v.heading); this.addGround(v.x + c * (v.len * 0.5 + 0.85), v.y + q * (v.len * 0.5 + 0.85), 0.95, v.wid * 0.95, v.heading, [1, 0.86, 0.5, 0.26]); }
      if (v.status === 'alive' && low) for (const q of v.kind === 'cycle' ? [0] : [-0.17, 0.17]) { const c = Math.cos(v.heading), g = Math.sin(v.heading), hx = v.x + c * v.len * 0.52 - g * q, hy = v.y + g * v.len * 0.52 + c * q, e = cam.eye, face = ((e[0] - hx) * c + (e[1] - hy) * g) / (Math.hypot(e[0] - hx, e[1] - hy) || 1); if (face > 0.1) this.sprite(this.addB, hx, hy, z + 0.17, 0.09 + face * 0.1, 'glow', [1, 0.92, 0.65, face * 0.8]); else if (face < -0.3) this.sprite(this.addB, v.x - c * v.len * 0.52 - g * q, v.y - g * v.len * 0.52 + c * q, z + 0.18, 0.09, 'glow', [1, 0.15, 0.08, 0.7]); }
    }
    for (const q of fx.parts) this.putPart(q);
    this.putCounters(t, low); this.putWater(t); this.putGlowing(t, low);
    if (!this.playback && !film) this.putPlanning();
    this.putFx();
    // paint the frame
    const d = this.pose ? 0 : this.H / (2 * Math.tan(FOV * Math.PI / 360) * this.cam.zoom), fog = film ? [7, 52, 0.96] : [d * 1.15 + 6, d * 2 + 50, 0.9];
    const lights = fx.lights.slice().sort((a, b) => b.r * b.life / b.max - a.r * a.life / a.max).slice(0, 4).map((l) => ({ ...l, c: l.c.map((q) => q * l.life / l.max) }));
    ps.begin(low ? FOG : CLEAR, cam.m, fog, FOG, lights);
    if (low) { const e = cam.eye, S = this.skyAt(cam); ps.gl.uniformMatrix4fv(ps.main.u.uM, false, S); ps.draw(this.skyMesh, { tex: this.skyTex, depth: 'none', fog: false, affine: 0, snap: 0, cut: 0 }); ps.gl.uniformMatrix4fv(ps.main.u.uM, false, cam.m); }
    ps.draw(this.solidMesh, { tex: this.sheet, z: zK });
    ps.draw(this.groundMesh, { tex: this.groundTex, marks: this.markTex, affine: 0.5 });
    if (!low) ps.draw(this.dyn, { tex: this.sheet, depth: 'behind', stipple: 0.42, flat: 0.75 }); // cars show through buildings while you plan
    ps.draw(this.dyn, { tex: this.sheet });
    ps.draw(this.overMesh, { tex: this.sheet, z: zK, stipple: low ? 1 : 0.4 });
    ps.draw(this.waterB, { tex: this.sheet, blend: 'alpha', cut: 0, bias: 0.0002 });
    ps.draw(this.decal, { tex: this.sheet, blend: 'alpha', cut: 0.05, bias: 0.0004 });
    ps.draw(this.alpha, { tex: this.sheet, blend: 'alpha', cut: 0.05, affine: 0, lit: 0.12 });
    ps.draw(this.addB, { tex: this.sheet, blend: 'add', cut: 0.02, affine: 0, bias: 0.0003, lit: 0 });
    const fc = rgba(fx.flashColor); ps.end([fc[0], fc[1], fc[2], Math.min(0.8, fx.flashA * (this.heavy ? 1 : 0.4))], film ? 0.5 : 0.3, 1, this.heavy && low ? fx.chroma * 1.6 : 0);
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.imageSmoothingEnabled = false; ctx.globalAlpha = 1; ctx.drawImage(ps.canvas, 0, 0, ps.w, ps.h, 0, 0, ps.w * f, ps.h * f);
    // drifting ash, one screen pixel of the old hardware each
    ctx.fillStyle = '#d8c8b0'; for (const a of this.ash) { ctx.globalAlpha = a.a * 0.8; ctx.fillRect(Math.floor(a.x * this.dpr / f) * f, Math.floor(a.y * this.dpr / f) * f, f, f); } ctx.globalAlpha = 1;
    ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0); if (!film) this.overlay(ctx, vehicles);
  }
  shaken() {
    const s = this.fx.shake * (this.heavy ? 1 : 0.35); if (!this.pose) { const c = this.now(); if (s < 0.01) return c; const j = () => (Math.random() - 0.5) * s * 0.016; for (let i = 0; i < 4; i++) { const w = c.m[i * 4 + 3]; if (i === 0) { this._jx = j(); this._jy = j(); } c.m[i * 4] += w * this._jx; c.m[i * 4 + 1] += w * this._jy; } return c; }
    const p = this.pose, t = this.time, h = 0.012, q = Math.min(1.6, s) * 0.09, J = () => (Math.random() - 0.5) * q, n = (k) => Math.sin(t * 1.7 * k + k) * h + Math.sin(t * 3.1 * k) * h * 0.5; // a camera on somebody's shoulder
    return camera([p.eye[0] + n(1) + J(), p.eye[1] + n(1.3) + J(), Math.max(0.09, p.eye[2] + n(0.8) * 0.6 + J())], [p.look[0] + n(1.1) + J() * 2, p.look[1] + n(0.9) + J() * 2, p.look[2] + n(1.4) + J() * 2], p.fov * (this.W < this.H ? 1.35 : 1) * (1 - this.fx.zoomPunch * 0.05), this.W / this.H, 0.07, 130, (p.roll || 0) + J() * 0.4);
  }
  skyAt(cam) { const m = new Float32Array(cam.m); for (let r = 0; r < 4; r++) m[12 + r] += m[r] * cam.eye[0] + m[4 + r] * cam.eye[1] + m[8 + r] * cam.eye[2]; return m; }
  addGround(x, y, L, W, a, col, tile = 'glow', z = 0.03) { const c = Math.cos(a), s = Math.sin(a), P = (f, l) => [x + c * f - s * l, y + s * f + c * l, z]; this.addB.quad(P(-L, -W), P(L, -W), P(L, W), P(-L, W), TILE[tile], col); }
  putPart(q) {
    const model = q.kind === 'hulk' ? carModel(q.model) : PARTS[q.kind]; if (!model) return;
    const M = q.roll || q.fall || (q.P.wheel && q.rest) ? mul(rot(q.rz, 0, q.fall || q.rest ? q.rx : 0), rot(0, q.spin || 0, 0)) : rot(q.rz, q.ry, q.rx), K = q.size === 1 ? M : M.map((v) => v * q.size), up = q.kind === 'hulk' ? 0.17 : 0;
    emit(this.dyn, model, K, q.x - M[2] * up, q.y - M[5] * up, q.z + (up ? up * (1 - M[8]) + 0.02 : 0), hexRgb(q.color), q.burn > 0 ? 1.15 : 0.95);
    if (!q.quiet) { const g = q.z, r = (q.kind === 'hulk' ? 0.42 : q.P.wheel ? 0.09 : 0.12 * q.size); if (g > 0.03) this.decalQuad(q.x + g * 0.4, q.y + g * 0.34, r, r * 0.7, q.rz, 'shadow', [0, 0, 0, 0.4 / (1 + g * 0.5)], 0.02); }
  }
  putCounters(t, low) {
    for (const c of this.playback ? this.liveCounters : this.counters) {
      if (c.ttl === 0) continue; const a = c.angle || 0, L = c.w / 2, W = c.h / 2, id = typeof c.id === 'number' ? c.id : 3;
      switch (c.type) {
        case 'oil': this.decalQuad(c.x, c.y, L * 1.1, W * 1.2, a, 'disc', [0.05, 0.04, 0.09, 0.9], 0.024); this.decalQuad(c.x, c.y, L * 0.7, W * 0.7, a, 'disc', [0.24 + 0.1 * Math.sin(t * 2), 0.15, 0.4, 0.7], 0.026); break;
        case 'flamingoil': this.decalQuad(c.x, c.y, L * 1.1, W * 1.2, a, 'disc', [0.08, 0.03, 0.02, 0.9], 0.024); if (Math.random() < 0.8) this.fx.fire(c.x + (Math.random() - 0.5) * c.w * 0.8, c.y + (Math.random() - 0.5) * c.w * 0.5, 1, 0.34, 0.08); this.addGround(c.x, c.y, L * 2.6, L * 2.6, 0, [1, 0.45, 0.1, 0.35 + 0.15 * Math.sin(t * 13 + id)]); break;
        case 'smoke': case 'paint': { const q = c.type === 'smoke' ? [0.68, 0.67, 0.68] : [1.2, 0.1, 0.8], k = c.ttl < 0 ? 1 : Math.min(1, c.ttl / 3), ca = Math.cos(a), sa = Math.sin(a); for (let i = 0; i < 7; i++) { const u = ((i * 0.37) % 1 - 0.5) * c.w, l = ((i * 0.61) % 1 - 0.5) * c.h; const sx = c.x + ca * u - sa * l, sy = c.y + sa * u + ca * l, near = this.pose ? smooth((Math.hypot(sx - this.view.eye[0], sy - this.view.eye[1]) - 0.5) / 1.6) : 1; this.sprite(this.alpha, sx, sy, 0.3 + (i % 3) * 0.24 + Math.sin(t + i) * 0.05, 0.5, 'smoke', [...q, 0.72 * k * near], i + t * 0.15); } break; }
        case 'mines': case 'spearmines': for (let i = 0; i < 3; i++) { const b = i * 2.1, x = c.x + Math.cos(b) * c.w * 0.25, y = c.y + Math.sin(b) * c.w * 0.25; this.decalQuad(x, y, 0.09, 0.09, b, 'disc', [0, 0, 0, 0.5], 0.024); emit(this.dyn, PARTS.mine, rot(b, 0, 0), x, y, 0, [1, 1, 1], 1); if (Math.sin(t * 5 + i) > 0.2) this.sprite(this.addB, x, y, 0.07, low ? 0.05 : 0.1, 'glow', [1, 0.1, 0.05, 1]); } break;
        case 'spikes': for (let i = 0; i < 8; i++) { const x = c.x + ((i % 4) - 1.5) * c.w / 4, y = c.y + ((i >> 2) - 0.5) * c.h / 2; this.streak(this.alpha, [x, y, 0], [x + 0.02, y, 0.13], 0.035, 'plain', [0.85, 0.85, 0.9, 1]); } break;
        case 'debris': for (let i = 0; i < 5; i++) { const x = c.x + ((i % 3) - 1) * c.w / 3, y = c.y + ((i / 3 | 0) - 0.5) * c.h / 2; emit(this.dyn, PARTS[['panel', 'shard', 'shard', 'exhaust', 'panel'][i]], rot(i * 1.7 + a, i * 0.1, 0.15 * i), x, y, 0.03 + i * 0.006, [0.35, 0.33, 0.32], 0.8); } break;
        default: break;
      }
    }
  }
  putWater(t) {
    const flip = Math.floor(t * 3);
    for (const w of this.map.terrain) {
      if (w.type !== 'water') continue; const nx = Math.max(1, Math.round(w.w)), ny = Math.max(1, Math.round(w.h)), deep = (w.depth || 1) > 1.5;
      const z = (x, y) => 0.03 + 0.025 * Math.sin(x * 1.9 + t * 2) * Math.cos(y * 1.7 - t * 1.5);
      for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) { const x0 = w.x + w.w * i / nx, x1 = w.x + w.w * (i + 1) / nx, y0 = w.y + w.h * j / ny, y1 = w.y + w.h * (j + 1) / ny, T = TILE.water, m = (i * 7 + j * 3 + flip) & 1, k = (deep ? 0.95 : 1.4) * (0.9 + 0.2 * Math.sin(t * 1.4 + i * 0.8 + j)); this.waterB.quad([x0, y0, z(x0, y0)], [x1, y0, z(x1, y0)], [x1, y1, z(x1, y1)], [x0, y1, z(x0, y1)], m ? T : [T[2], T[1], T[0], T[3]], [k, k * 1.08, k, deep ? 0.86 : 0.62]); }
    }
  }
  putGlowing(t, low) {
    for (const w of this.map.terrain) if (w.type === 'rad') { const p = 0.5 + 0.5 * Math.sin(t * 2.2 + (w.id || 0)); this.addGround(w.x, w.y, w.r * 1.45, w.r * 1.45, 0, [0.32, 1, 0.16, 0.55 + p * 0.3], 'glow', 0.035); this.addGround(w.x, w.y, w.r * 0.95, w.r * 0.95, 0, [0.2, 0.7, 0.1, 0.3], 'disc', 0.033); if (Math.random() < 0.16 * (this.pace ?? 1)) { const a = Math.random() * TAU, d = Math.random() * w.r * 0.8; this.fx.add({ t: 'glow', x: w.x + Math.cos(a) * d, y: w.y + Math.sin(a) * d, z: 0.05, vx: 0, vy: 0, vz: 0.4, life: 1.3, max: 1.3, size: 0.07, color: 'rgba(130,255,70,1)', drag: 0 }); } }
    for (const w of this.walls) { if (this.breached.has(w.id)) continue; if (w.style === 'lamp') { const a = (w.id * 2.4) % TAU, x = w.x + Math.cos(a) * 0.4, y = w.y + Math.sin(a) * 0.4, on = (w.id % 5) ? 1 : Math.sin(t * 17 + w.id) > -0.3 ? 1 : 0.1; this.sprite(this.addB, x, y, 1.62 * (low ? 1 : 0.62), low ? 0.34 : 0.26, 'glow', [1, 0.72, 0.34, 0.85 * on]); this.addGround(x, y, 1.1, 1.1, 0, [1, 0.62, 0.25, 0.22 * on]); } else if (w.style === 'bonfire') this.addGround(w.x, w.y, 2.8, 2.8, 0, [1, 0.45, 0.12, 0.4 + 0.12 * Math.sin(t * 11)]); }
  }
  putFx() {
    const fx = this.fx, A = this.alpha, D = this.addB, E = this.view.eye, clearLens = (q) => (this.pose ? smooth((Math.hypot(q.x - E[0], q.y - E[1], q.z - E[2]) - q.size * 0.7 - 0.25) / 1.7) : 1); // nothing hides the shot by drifting into the lens
    for (const q of fx.p) {
      const f = q.life / q.max, c = q.color ? rgba(q.color) : null;
      switch (q.t) {
        case 'spark': { const l = this.pose ? 0.024 : 0.045; this.streak(D, [q.x, q.y, q.z + 0.01], [q.x - q.vx * l, q.y - q.vy * l, q.z - q.vz * l], q.size * (this.pose ? 0.4 : 2), 'plain', [c[0] * 1.2, c[1] * (0.55 + f * 0.5), c[2] * f, Math.min(1, f * 1.6)]); break; }
        case 'smoke': this.sprite(A, q.x, q.y, q.z + q.size * 0.4, q.size, 'smoke', [c[0] * 1.25, c[1] * 1.2, c[2] * 1.2, Math.min(1, f * 1.5) * Math.min(1, c[3] * 1.15) * clearLens(q)], q.spin); break;
        case 'fire': { const i = f > 0.8 && q.size > 0.3 ? 0 : f > 0.5 ? 1 : f > 0.24 ? 2 : 3; this.sprite(A, q.x, q.y, q.z + q.size * 0.25, q.size * (0.55 + f * 0.6), 'fire' + i, [1, 1, 1, (i === 3 ? 0.7 : 0.92) * clearLens(q)], q.spin); if (i === 1 && q.id0) this.sprite(D, q.x, q.y, q.z + q.size * 0.25, q.size * 0.9, 'glow', [0.85, 0.26, 0.05, 0.32 * Math.min(1, 0.5 / q.size)], q.spin); break; }
        case 'debris': emit(this.dyn, PARTS.shard, rot(q.rot, q.rot * 1.3, q.rot * 0.7).map((v) => v * q.size * 20), q.x, q.y, q.z + 0.02, c, 1); break;
        case 'glow': this.sprite(D, q.x, q.y, q.z, q.size, 'glow', [c[0], c[1], c[2], f * c[3] * Math.min(1, 0.95 / q.size)]); break; // big glows stay thin so they never white out the screen
        default: break;
      }
    }
    for (const r of fx.rings) { const c = rgba(r.color); this.addGround(r.x, r.y, r.r * 1.15, r.r * 1.15, 0, [c[0], c[1], c[2], r.life / r.max * c[3]], 'ring', 0.05); }
    for (const b of fx.beams) { const f = b.life / b.max, c = rgba(b.color), a = [b.x1, b.y1, b.z1], e = [b.x2, b.y2, b.z2]; this.streak(D, a, e, b.width * 5 * f, 'plain', [c[0], c[1], c[2], f * 0.35]); this.streak(D, a, e, b.width * 2.2 * f, 'plain', [c[0], c[1], c[2], f * 0.8]); this.streak(D, a, e, b.width * 0.8, 'plain', [1, 1, 1, f]); this.sprite(D, e[0], e[1], e[2], 0.45 * f + 0.1, 'glow', [c[0], c[1], c[2], f]); }
    for (const b of fx.bullets) { const c = rgba(b.color), l = Math.min(b.d, b.big ? 0.6 : 0.85), p = [b.x, b.y, b.z], q = [b.x - Math.cos(b.a) * l, b.y - Math.sin(b.a) * l, b.z - b.vz / b.v * l]; this.streak(D, p, q, b.big ? 0.12 : this.pose ? 0.035 : 0.07, 'plain', [1.3, 1.1 * c[1], 0.6, 1]); this.sprite(D, b.x, b.y, b.z, b.big ? 0.3 : 0.13, 'glow', [c[0], c[1] * 0.8, c[2] * 0.5, 0.8]); }
    for (const r of fx.rockets) { emit(this.dyn, PARTS.rocket, rot(r.a, r.pitch, r.t * 9), r.x, r.y, r.z, [1, 1, 1], 1.2); this.sprite(D, r.x - Math.cos(r.a) * 0.2, r.y - Math.sin(r.a) * 0.2, r.z, 0.3, 'glow', [1, 0.7, 0.3, 1]); }
  }
  // orders on the map: range, arcs of fire, the predicted path
  putPlanning() {
    const g = this.ghost, me = this.vehicles.find((v) => v.id === this.myVehicleId), t = this.time, px = 1.6 / Math.max(8, this.cam.zoom), B = this.decal; if (!me || me.status !== 'alive') return;
    const P = (x, y, z = 0.05) => [x, y, z], tri = (a, b, c, col) => B.quad(a, b, c, c, TILE.plain, col);
    if (this.rangeRing > 0) for (let i = 0; i < 90; i += 2) { const a = i / 90 * TAU, b = (i + 1) / 90 * TAU, R = this.rangeRing; this.line(me.x + Math.cos(a) * R, me.y + Math.sin(a) * R, me.x + Math.cos(b) * R, me.y + Math.sin(b) * R, px * 1.4, [1, 1, 1, 0.45]); }
    if (me.weapons) { const sides = new Set(me.weapons.filter((w) => w.dp > 0 && w.shots > 0 && !w.type.startsWith('drop')).map((w) => w.side)), c = Math.cos(me.heading), s = Math.sin(me.heading), L = (f, l) => P(me.x + c * f - s * l, me.y + s * f + c * l), hl = me.len / 2, hw = me.wid / 2, R = 6, col = [1, 0.78, 0.2, 0.15], fan = (a, b, d, e) => B.quad(a, b, d, e, TILE.plain, col); if (sides.has('F')) fan(L(hl, -hw), L(hl + R, -hw - R), L(hl + R, hw + R), L(hl, hw)); if (sides.has('B')) fan(L(-hl, -hw), L(-hl - R, -hw - R), L(-hl - R, hw + R), L(-hl, hw)); if (sides.has('L')) fan(L(-hl, -hw), L(-hl - R, -hw - R), L(hl + R, -hw - R), L(hl, -hw)); if (sides.has('R')) fan(L(-hl, hw), L(-hl - R, hw + R), L(hl + R, hw + R), L(hl, hw)); if (sides.has('T')) this.decalQuad(me.x, me.y, R * 0.8, R * 0.8, 0, 'disc', col, 0.05); }
    // your car, and your target
    const box = (x, y, h, L, W, w, col) => { const c = Math.cos(h), s = Math.sin(h), q = [[L, -W], [L, W], [-L, W], [-L, -W]].map(([f, l]) => [x + c * f - s * l, y + s * f + c * l]); for (let i = 0; i < 4; i++) this.line(...q[i], ...q[(i + 1) % 4], w, col); };
    box(me.x, me.y, me.heading, me.len / 2 + 0.14, me.wid / 2 + 0.14, px * 1.6, [1, 1, 1, 0.9]);
    const tg = this.vehicles.find((v) => v.id === this.targetId); if (tg) { const r = 0.8 + 0.08 * Math.sin(t * 6); for (let i = 0; i < 24; i++) { const a = i / 24 * TAU + t, b = (i + 0.7) / 24 * TAU + t; this.line(tg.x + Math.cos(a) * r, tg.y + Math.sin(a) * r, tg.x + Math.cos(b) * r, tg.y + Math.sin(b) * r, px * 2.4, [1, 0.2, 0.15, 1]); } }
    if (!g) return;
    const col = g.risk >= 7 ? [1, 0.23, 0.2, 1] : g.risk >= 4 ? [1, 0.5, 0.12, 1] : g.risk > 0 ? [1, 0.85, 0.2, 1] : [0.5, 1, 0.25, 1];
    for (let i = 1; i < g.points.length; i++) { const a = g.points[i - 1], b = g.points[i], d = Math.hypot(b.x - a.x, b.y - a.y), n = Math.max(1, Math.round(d / 0.3)); for (let k = 0; k < n; k++) { const u = (k + 0.12) / n, w = (k + 0.78) / n; this.line(lerp(a.x, b.x, u), lerp(a.y, b.y, u), lerp(a.x, b.x, w), lerp(a.y, b.y, w), px * 2.6, col, 0.06); } this.decalQuad(b.x, b.y, 0.17, 0.17, 0, 'disc', [0.05, 0.05, 0.05, 1], 0.065); this.decalQuad(b.x, b.y, 0.13, 0.13, 0, 'disc', col, 0.07); }
    const e = g.points[g.points.length - 1]; box(e.x, e.y, e.h, me.len / 2, me.wid / 2, px * 2, col); this.decalQuad(e.x + Math.cos(e.h) * 0.75, e.y + Math.sin(e.h) * 0.75, 0.18, 0.18, e.h, 'arrow', col, 0.06);
  }
  overlay(ctx, vehicles) {
    ctx.textAlign = 'center';
    const font = (px) => `${px}px "Jersey 10", Impact, sans-serif`;
    for (const t of this.fx.texts) { const p = this.worldToScreen(t.x, t.y, t.z); if (p[2] < 0.1) continue; const s = Math.round(clamp(t.size * this.cam.zoom * 1.25, 15, 54)); ctx.globalAlpha = Math.min(1, t.life / t.max * 2); ctx.font = font(s); ctx.textBaseline = 'middle'; ctx.fillStyle = '#000'; const o = Math.max(1, Math.round(s / 14)); for (const [x, y] of [[-o, 0], [o, 0], [0, -o], [0, o], [o, o * 2]]) ctx.fillText(t.text, Math.round(p[0]) + x, Math.round(p[1]) + y); ctx.fillStyle = t.color; ctx.fillText(t.text, Math.round(p[0]), Math.round(p[1])); }
    ctx.globalAlpha = 1; if (!this.showLabels) return;
    for (const v of vehicles) {
      if (v.status === 'gone') continue; const s = this.vis.get(v.id), p = this.worldToScreen(v.x, v.y, (s ? s.z : 0) + 0.5), alive = v.status === 'alive', x = Math.round(p[0]), y = Math.round(p[1]) - 6;
      ctx.font = font(17); ctx.textBaseline = 'alphabetic'; const w = Math.ceil(ctx.measureText(v.owner.name).width) + 10; ctx.globalAlpha = alive ? 1 : 0.45;
      ctx.fillStyle = 'rgba(8,8,16,0.78)'; ctx.fillRect(x - (w >> 1), y - 20, w, 21); ctx.fillStyle = v.color; ctx.fillText(v.owner.name, x, y - 7);
      if (alive && v.armor && v.armorMax) { const sum = (o) => Object.values(o).reduce((a, b) => a + b, 0), k = sum(v.armor) / (sum(v.armorMax) || 1), dp = v.driver ? v.driver.dp : 3, bw = w - 22; ctx.fillStyle = '#000'; ctx.fillRect(x - (w >> 1) + 2, y - 5, bw, 4); ctx.fillStyle = k > 0.5 ? '#7dff3a' : k > 0.25 ? '#ffd02f' : '#ff3b3b'; ctx.fillRect(x - (w >> 1) + 2, y - 5, Math.round(bw * k), 4); for (let i = 0; i < 3; i++) { ctx.fillStyle = i < dp ? '#fff' : '#444'; ctx.fillRect(x + (w >> 1) - 17 + i * 5, y - 5, 4, 4); } }
    }
    ctx.globalAlpha = 1;
    if (!this.playback && this.ghost && this.myVehicleId != null) { ctx.font = font(15); ctx.textBaseline = 'middle'; ctx.fillStyle = '#000'; for (const q of this.ghost.points.slice(1)) if (this.cam.zoom > 17) { const p = this.worldToScreen(q.x, q.y, 0.07); ctx.fillText(String(q.phase), Math.round(p[0]) + 0.5, Math.round(p[1]) + 1); } }
  }
}
