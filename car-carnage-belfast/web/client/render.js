// Car Carnage: Belfast Edition - the renderer. Plays timelines back in real time, fires effects and
// sounds off the events, and draws the planning overlays.

import { drawCar, renderGround, drawTerrainLive, drawWalls, drawOverhead, drawCounter, OUTLINE } from './art.js';
import { WEAPONS } from '../shared/data.js';
import { gunPart } from './fx.js';
import { TICKS_PER_PHASE, PHASES, normAngle, obbCorners, arcOf } from '../shared/engine.js';

const TAU = Math.PI * 2;
const GROUND_PX = 40;
const lerp = (a, b, t) => a + (b - a) * t;
// a private copy of a vehicle, so damage can be applied as it happens
const own = (v) => ({ ...v, armor: { ...v.armor }, tires: (v.tires || []).map((t) => ({ ...t })) });
const lerpAngle = (a, b, t) => a + normAngle(b - a) * t;

export class Renderer {
  constructor(canvas, fx, audio) {
    this.canvas = canvas; this.ctx = canvas.getContext('2d'); this.fx = fx; this.audio = audio;
    this.scene = document.createElement('canvas'); this.sctx = this.scene.getContext('2d');
    this.map = null; this.ground = null; this.marks = null; this.mctx = null;
    this.vehicles = []; this.counters = []; this.breached = new Set(); this.wallDp = {};
    this.cam = { x: 20, y: 15, zoom: 1 }; this.camTarget = { x: 20, y: 15, zoom: 1 }; this.camMode = 'overview'; this.followId = null; this.focus = null; this.userMoved = 0;
    this.playback = null; this.ghost = null; this.ghostOwner = null; this.targetId = null; this.myId = null; this.myVehicleId = null;
    this.time = 0; this.dpr = Math.min(2, window.devicePixelRatio || 1); this.heavy = true;
    this.ash = []; this.onClick = null; this.onCar = null; this.hover = null; this.rangeRing = 0; this.showLabels = true;
    this.lastEngineUpdate = 0; this.cinematic = false; this.tint = true; this.blown = new Set(); this.pace = 1; this.insets = { l: 0, t: 0, r: 0, b: 0 };
    this.resize(); window.addEventListener('resize', () => this.resize());
    this.bindInput();
  }
  resize() {
    const w = this.canvas.clientWidth || window.innerWidth, h = this.canvas.clientHeight || window.innerHeight;
    this.canvas.width = Math.round(w * this.dpr); this.canvas.height = Math.round(h * this.dpr);
    this.scene.width = this.canvas.width; this.scene.height = this.canvas.height;
    this.W = w; this.H = h;
    if (this.map && this.camMode === 'overview') this.fitMap(true);
  }
  setMap(map) {
    this.map = map; this.ground = renderGround(map, GROUND_PX);
    this.marks = document.createElement('canvas'); this.marks.width = this.ground.width; this.marks.height = this.ground.height; this.mctx = this.marks.getContext('2d'); this.mctx.scale(GROUND_PX, GROUND_PX);
    this.breached = new Set(); this.wallDp = {}; this.walls = map.walls.map((w, i) => ({ ...w, id: i, dp: w.dp ?? 9999, maxDp: w.dp ?? 9999 }));
    this.fx.clear(); this.counters = []; this.playback = null; this.camMode = 'overview'; this.fitMap(true);
  }
  setWalls(list) { for (const w of list || []) { if (w.breached) this.breached.add(w.id); const ww = this.walls[w.id]; if (ww) ww.dp = w.dp; } }
  setState(vehicles, counters, walls) {
    this.vehicles = vehicles.map((v) => ({ ...v })); this.counters = (counters || []).slice();
    if (walls) this.setWalls(walls);
    if (this.myId != null) { const mine = this.vehicles.find((v) => v.owner.id === this.myId); this.myVehicleId = mine ? mine.id : null; }
  }
  fitMap(instant) {
    if (!this.map) return;
    const z = Math.min(this.W / (this.map.width + 1), this.H / (this.map.height + 1)) / GROUND_PX * GROUND_PX;
    this.camTarget = { x: this.map.width / 2, y: this.map.height / 2, zoom: z };
    if (instant) this.cam = { ...this.camTarget };
  }
  // pixels per inch at the current zoom
  get px() { return this.cam.zoom; }
  worldToScreen(x, y) { return [(x - this.cam.x) * this.cam.zoom + this.W / 2, (y - this.cam.y) * this.cam.zoom + this.H / 2]; }
  screenToWorld(sx, sy) { return [(sx - this.W / 2) / this.cam.zoom + this.cam.x, (sy - this.H / 2) / this.cam.zoom + this.cam.y]; }
  setCamMode(mode) { this.camMode = mode; this.userMoved = 0; if (mode === 'overview') this.fitMap(false); }
  bindInput() {
    const c = this.canvas; let drag = null, pinch = null;
    const down = (x, y, id) => { drag = { x, y, sx: x, sy: y, moved: false, id }; };
    const move = (x, y) => { if (!drag) return; const dx = x - drag.x, dy = y - drag.y; if (Math.hypot(x - drag.sx, y - drag.sy) > 6) drag.moved = true; if (drag.moved) { this.camMode = 'free'; this.camTarget.x -= dx / this.cam.zoom; this.camTarget.y -= dy / this.cam.zoom; this.cam.x = this.camTarget.x; this.cam.y = this.camTarget.y; this.userMoved = this.time; } drag.x = x; drag.y = y; };
    const up = (x, y) => { if (!drag) return; if (!drag.moved) this.click(x, y); drag = null; };
    c.addEventListener('mousedown', (e) => down(e.clientX, e.clientY));
    window.addEventListener('mousemove', (e) => { move(e.clientX, e.clientY); this.hover = this.screenToWorld(e.clientX, e.clientY); });
    window.addEventListener('mouseup', (e) => up(e.clientX, e.clientY));
    c.addEventListener('wheel', (e) => { e.preventDefault(); this.zoomAt(e.clientX, e.clientY, Math.exp(-e.deltaY * 0.0012)); }, { passive: false });
    c.addEventListener('touchstart', (e) => { if (e.touches.length === 1) down(e.touches[0].clientX, e.touches[0].clientY); else if (e.touches.length === 2) { drag = null; pinch = { d: dist2(e.touches), cx: (e.touches[0].clientX + e.touches[1].clientX) / 2, cy: (e.touches[0].clientY + e.touches[1].clientY) / 2 }; } }, { passive: true });
    c.addEventListener('touchmove', (e) => { e.preventDefault(); if (e.touches.length === 1 && drag) move(e.touches[0].clientX, e.touches[0].clientY); else if (e.touches.length === 2 && pinch) { const d = dist2(e.touches); this.zoomAt(pinch.cx, pinch.cy, d / pinch.d); pinch.d = d; } }, { passive: false });
    c.addEventListener('touchend', (e) => { if (e.touches.length === 0) { if (drag) up(drag.x, drag.y); pinch = null; } }, { passive: true });
    function dist2(t) { return Math.hypot(t[0].clientX - t[1].clientX, t[0].clientY - t[1].clientY); }
  }
  zoomAt(sx, sy, f) {
    const [wx, wy] = this.screenToWorld(sx, sy);
    const z = Math.max(this.minZoom(), Math.min(140, this.cam.zoom * f));
    this.cam.zoom = z; this.camTarget.zoom = z; this.camMode = 'free'; this.userMoved = this.time;
    const [nx, ny] = this.screenToWorld(sx, sy);
    this.cam.x += wx - nx; this.cam.y += wy - ny; this.camTarget.x = this.cam.x; this.camTarget.y = this.cam.y;
  }
  minZoom() { return this.map ? Math.min(this.W / (this.map.width + 2), this.H / (this.map.height + 2)) * 0.8 : 5; }
  click(sx, sy) {
    const [wx, wy] = this.screenToWorld(sx, sy);
    let best = null, bd = 0.9;
    for (const v of this.currentVehicles()) { const d = Math.hypot(v.x - wx, v.y - wy); if (d < bd) { bd = d; best = v; } }
    if (best && this.onCar) this.onCar(best); else if (this.onClick) this.onClick(wx, wy);
  }

  // ------------------------------------------------------------ playback
  // tl: {frames, events, ticks}; opts: {duration, onDone, onPhase, director, cinematic}
  play(tl, baseVehicles, opts = {}) {
    const events = tl.events.slice().sort((a, b) => a.t - b.t);
    this.playback = { tl, events, ei: 0, pos: 0, speed: (tl.ticks || tl.frames.length - 1) / (opts.duration || 4), base: baseVehicles.map(own), opts, phase: 0, done: false, fast: 1 };
    this.liveCounters = this.counters.slice(); this.blown = new Set();
    this.fx.slow = 0;
    this.audio.setMode('action');
  }
  // the finished match as one film: a single clock from the first tick to the last, never stopping between turns
  playFilm(film, startVehicles, history, opts = {}) {
    this.playback = { film, history, tl: { frames: film.frames, events: film.events, ticks: film.total }, events: film.events, ei: 0, pos: 0, time: 0, turn: 0, base: startVehicles.map(own), opts, phase: 0, done: false, fast: 1 };
    this.liveCounters = (history[0].countersBefore || []).slice(); this.blown = new Set();
    this.fx.slow = 0; this.audio.setMode('replay');
  }
  stopPlayback() { this.playback = null; this.audio.enginesOff(); }
  fastForward() { if (this.playback) this.playback.fast = 4; }
  currentVehicles() {
    const p = this.playback;
    if (!p) return this.vehicles;
    const frames = p.tl.frames, i = Math.min(frames.length - 1, Math.floor(p.pos)), j = Math.min(frames.length - 1, i + 1), t = p.pos - i;
    return p.base.map((v, k) => {
      const a = frames[i][k], b = frames[j][k];
      if (!a) return v;
      const flags = (t < 0.5 ? a : b)[6];
      return { ...v, x: lerp(a[0], b[0], t), y: lerp(a[1], b[1], t), heading: lerpAngle(a[2], b[2], t), speed: a[3], z: lerp(a[4], b[4], t), rollAngle: lerp(a[5], b[5], t), turretAngle: lerpAngle(a[7] || 0, b[7] || 0, t), flags, status: (flags & 64) || (this.blown && this.blown.has(v.id)) ? 'gone' : (flags & 2) ? 'wreck' : 'alive', fire: { burning: !!(flags & 1) }, air: (flags & 8) ? {} : null };
    });
  }
  update(dt) {
    this.time += dt;
    const p = this.playback;
    let pace = 1;
    if (p && !p.done) {
      const prev = p.pos;
      if (p.film) {
        p.time += dt * p.fast; p.pos = p.film.tickAt(p.time); pace = Math.max(0.2, Math.min(1.25, p.film.rateAt(p.pos) / p.film.base));
        // carry damage, dropped weapons and broken walls over each turn line without stopping
        while (p.turn < p.history.length && p.pos >= (p.turn + 1) * p.film.turnTicks) { const h = p.history[p.turn++]; this.flushEvents(p, p.turn * p.film.turnTicks); p.base = h.vehicles.map(own); this.liveCounters = (h.counters || []).slice(); this.setWalls(h.walls); }
      } else { pace = this.fx.slow || 1; p.pos = Math.min(p.tl.frames.length - 1, p.pos + p.speed * dt * pace * p.fast); }
      this.flushEvents(p, p.pos);
      const phase = Math.min(PHASES, Math.floor((p.pos - 0.001) / TICKS_PER_PHASE) + 1);
      if (phase !== p.phase && p.pos > 0) { p.phase = phase; if (p.opts.onPhase) p.opts.onPhase(phase); }
      this.layMarks(prev, p.pos);
      if (this.time - this.lastEngineUpdate > 0.1) { this.lastEngineUpdate = this.time; for (const v of this.currentVehicles()) this.audio.engine(v.id, v.speed, this.panOf(v.x, v.y), v.status === 'alive'); }
      if (p.film ? p.time >= p.film.duration : p.pos >= p.tl.frames.length - 1) { p.done = true; this.audio.enginesOff(); if (p.opts.onDone) p.opts.onDone(); }
    }
    this.pace = pace;
    this.fx.update(dt, pace);
    // the camera
    const z = this.cam.zoom;
    if (this.camMode !== 'free' || (this.time - this.userMoved > 6 && !this.cinematic)) {
      if (this.focus && this.time < this.focus.until) { this.camTarget.x = this.focus.x; this.camTarget.y = this.focus.y; this.camTarget.zoom = this.focus.zoom; }
      else if (this.camMode === 'follow' && this.followId != null) { const v = this.currentVehicles().find((x) => x.id === this.followId); if (v) { this.camTarget.x = v.x + Math.cos(v.heading) * 1.5; this.camTarget.y = v.y + Math.sin(v.heading) * 1.5; this.camTarget.zoom = Math.max(this.minZoom(), Math.min(this.W, this.H) / 14); } }
      else if (this.camMode === 'overview' || (this.camMode === 'free' && !this.cinematic)) { this.fitMap(false); if (this.camMode === 'free') this.camMode = 'overview'; }
    }
    const k = 1 - Math.exp(-dt * (this.focus && this.time < this.focus.until ? 5 : 2.5));
    this.cam.x = lerp(this.cam.x, this.camTarget.x, k); this.cam.y = lerp(this.cam.y, this.camTarget.y, k); this.cam.zoom = lerp(this.cam.zoom, this.camTarget.zoom * (1 + this.fx.zoomPunch * 0.12), k);
    // ash falling over the city
    if (this.heavy && this.ash.length < 90) this.ash.push({ x: Math.random() * this.W, y: -10, vy: 12 + Math.random() * 20, vx: 5 + Math.random() * 8, s: 1 + Math.random() * 2, a: 0.2 + Math.random() * 0.3 });
    for (let i = this.ash.length - 1; i >= 0; i--) { const a = this.ash[i]; a.y += a.vy * dt; a.x += (a.vx + Math.sin(this.time + a.y * 0.02) * 10) * dt; if (a.y > this.H + 10) this.ash.splice(i, 1); }
  }
  flushEvents(p, to) { while (p.ei < p.events.length && p.events[p.ei].t <= to) { const e = p.events[p.ei++]; this.handleEvent(e, p); } }
  panOf(x) { return (x - this.cam.x) / 20; }
  kick() {} // the 3D view can bounce a car into the air
  focusOn(x, y, zoom, seconds) { if (this.cinematic) return; this.focus = { x, y, zoom: Math.max(this.minZoom(), zoom), until: this.time + seconds }; }
  layMarks(from, to) {
    const p = this.playback; if (!p || !this.mctx) return;
    this.marksDirty = true;
    const i = Math.floor(from), j = Math.min(p.tl.frames.length - 1, Math.floor(to));
    if (j <= i) return;
    for (let k = i; k < j; k++) {
      const fa = p.tl.frames[k], fb = p.tl.frames[k + 1];
      for (let n = 0; n < fa.length; n++) {
        const a = fa[n], b = fb[n], v = p.base[n];
        if (!a || !b || (b[6] & 64)) continue;
        const skidding = (b[6] & (4 | 16 | 32)) !== 0;
        const braking = Math.abs(a[3] - b[3]) >= (p.film ? 2.5 : 15);
        const turning = Math.abs(normAngle(b[2] - a[2])) > (p.film ? 0.03 : 0.05) && Math.abs(b[3]) >= 40;
        if (!skidding && !braking && !turning) continue;
        const ctx = this.mctx; ctx.strokeStyle = 'rgba(15,12,10,0.55)'; ctx.lineWidth = v.wid * 0.14; ctx.lineCap = 'round';
        for (const s of [-1, 1]) {
          const ax = a[0] - Math.cos(a[2]) * v.len * 0.3 + Math.cos(a[2] + Math.PI / 2) * s * v.wid * 0.42, ay = a[1] - Math.sin(a[2]) * v.len * 0.3 + Math.sin(a[2] + Math.PI / 2) * s * v.wid * 0.42;
          const bx = b[0] - Math.cos(b[2]) * v.len * 0.3 + Math.cos(b[2] + Math.PI / 2) * s * v.wid * 0.42, by = b[1] - Math.sin(b[2]) * v.len * 0.3 + Math.sin(b[2] + Math.PI / 2) * s * v.wid * 0.42;
          ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.stroke();
        }
      }
    }
  }
  scorch(x, y, r) { if (!this.mctx) return; this.marksDirty = true; const g = this.mctx.createRadialGradient(x, y, 0, x, y, r); g.addColorStop(0, 'rgba(10,8,6,0.85)'); g.addColorStop(1, 'rgba(10,8,6,0)'); this.mctx.fillStyle = g; this.mctx.beginPath(); this.mctx.arc(x, y, r, 0, TAU); this.mctx.fill(); }

  vehicleAt(id) { return this.currentVehicles().find((v) => v.id === id); }
  nameOf(id) { const v = this.playback ? this.playback.base.find((x) => x.id === id) : this.vehicles.find((x) => x.id === id); return v ? v.owner.name : '?'; }
  colorOf(id) { const v = this.playback ? this.playback.base.find((x) => x.id === id) : this.vehicles.find((x) => x.id === id); return v ? v.color : '#fff'; }
  handleEvent(e, p) {
    const fx = this.fx, au = this.audio, heavy = this.heavy;
    const log = (text, cls) => { if (p.opts.onLog) p.opts.onLog(text, cls, e); };
    const pan = (x, y) => this.panOf(x, y);
    const big = (x, y, zoom = 2.2, secs = 1.3) => { if (this.camMode !== 'free' && p.opts.director !== false) this.focusOn(x, y, Math.min(this.W, this.H) / zoom / 6, secs); };
    const live = (id) => p.base.find((v) => v.id === id), mine = this.myVehicleId;
    switch (e.type) {
      case 'shot': {
        const w = WEAPONS[e.w], to = this.vehicleAt(e.to), from = this.vehicleAt(e.from);
        // guns fire from the muzzle, not the middle of the car
        const aim = Math.atan2((e.hit && to ? to.y : e.y2) - e.y1, (e.hit && to ? to.x : e.x2) - e.x1), out = from ? from.len * 0.42 : 0.4;
        const x1 = e.x1 + Math.cos(aim) * out, y1 = e.y1 + Math.sin(aim) * out, x2 = to && e.hit ? to.x : e.x2, y2 = to && e.hit ? to.y : e.y2, ang = Math.atan2(y2 - y1, x2 - x1), shell = ['AC', 'ATG', 'RR'].includes(e.w);
        const onHit = () => {
          if (!e.hit) { if (e.salvo === 0) fx.text(x2, y2, 'MISS', '#aaa', 0.35, 0.7); if (w.type === 'rocket' || shell) { fx.explosion(x2, y2, 0.45, false, 0.05); au.explosion(au.now(), 0.45, pan(x2, y2)); fx.debris(x2, y2, 10, '#5a5248', 4); this.scorch(x2, y2, 0.6); } return; }
          const t = this.vehicleAt(e.to) || { x: x2, y: y2, heading: 0, len: 1, wid: 0.5, color: '#888', z: 0 }, dmg = e.dmg || 1;
          fx.impact(t.x - Math.cos(ang) * 0.3, t.y - Math.sin(ang) * 0.3, dmg, w.type === 'laser' ? '#9ff' : '#ffd27a'); if (dmg >= 4) au.clank(pan(t.x, t.y), 0.8);
          if (w.type === 'rocket' || shell) { fx.explosion(t.x, t.y, 0.5 + Math.min(0.35, dmg * 0.03), false, 0.2); au.explosion(au.now(), 0.5, pan(t.x, t.y)); }
          // bodywork flies off the side that was hit
          const side = arcOf(t, x1, y1); if (dmg >= 3) fx.shed(t, side, Math.min(4, 1 + Math.floor(dmg / 4)), 0.8 + dmg * 0.05);
          fx.text(t.x, t.y - 0.1, '-' + dmg, e.penetrated ? '#ff5c5c' : '#ffe08a', e.penetrated ? 0.6 : 0.45, 1.1);
          if (e.tire) fx.text(t.x, t.y + 0.3, 'TYRE', '#ffb347', 0.35, 0.9);
          for (const d of e.destroyed || []) { fx.text(t.x, t.y + 0.5, d.toUpperCase() + ' GONE', '#ff7a1f', 0.4, 1.4); if (d === 'Power plant') { fx.fling('engine', t, 0.25, 0.05, 1.1, { burn: 4, vz: 7 }); fx.fling('bonnet', t, 0.35, 0, 1.2, { vz: 8 }); fx.pop(t.x, t.y, 0.7); } else { const g = (live(e.to)?.weapons || []).find((q) => q.name === d); fx.fling(g ? gunPart(g) : 'gun', t, 0.2, 0.1, 1.2, { vz: 6.5 }); fx.pop(t.x, t.y, 0.4); } log(`${this.nameOf(e.to)}'s ${d} destroyed`, 'bad'); }
          if (dmg >= 6) { fx.shakeBy(0.3); this.kick(e.to, Math.min(2.6, 0.9 + dmg * 0.09)); }
        };
        if (w.type === 'laser') { fx.beam(x1, y1, x2, y2, w.w === 'HL' ? '#ff4d4d' : '#2fe6e6', 0.07, 0.42); fx.glow(x1, y1, 0.5, 'rgba(160,255,255,1)', 0.25, 0.27); au.laser(pan(x1, y1)); onHit(); for (let i = 1; i < 4; i++) fx.after(i * 0.09, () => { fx.sparks(x2, y2, 6, '#c8ffff', 4); fx.glow(x2, y2, 0.5, 'rgba(120,240,255,0.9)', 0.1); }); }
        else if (w.type === 'rocket') { fx.muzzle(x1, y1, ang, true); au.rocket(pan(x1, y1)); fx.smoke(x1 - Math.cos(ang) * 0.6, y1 - Math.sin(ang) * 0.6, 8, 'rgba(210,200,190,0.6)', 0.2, -Math.cos(ang) * 1.5, -Math.sin(ang) * 1.5); fx.rocket(x1, y1, x2, y2, 30, onHit); }
        else if (w.type === 'flame') { au.flame(pan(x1, y1)); const d = Math.hypot(x2 - x1, y2 - y1); for (let i = 0; i < 16; i++) fx.after(i * 0.03, () => { for (let j = 0; j < 3; j++) { const a = ang + (Math.random() - 0.5) * 0.16, v = d * (1.7 + Math.random() * 0.9); fx.add({ t: 'fire', x: x1, y: y1, z: 0.26, vx: Math.cos(a) * v, vy: Math.sin(a) * v, vz: (Math.random() - 0.3) * 0.7, life: 0.45 + Math.random() * 0.3, max: 0.75, size: 0.12, drag: 1.3, grow: 1, spin: Math.random() * 6 }); } fx.light(x1 + Math.cos(ang) * d * 0.5, y1 + Math.sin(ang) * d * 0.5, 0.4, 4, [2.6, 1.2, 0.3], 0.1); }); fx.after(0.2, onHit); fx.after(0.4, () => fx.smoke(x2, y2, 10, 'rgba(50,46,46,0.6)', 0.4)); }
        else { au.gun(e.w, pan(x1, y1)); fx.burst(x1, y1, x2, y2, shell ? 1 : e.w === 'VMG' ? 10 : 6, onHit, { big: shell, hit: e.hit }); if (shell) fx.shakeBy(0.2); }
        if (e.hit && e.salvo === 0) log(`${this.nameOf(e.from)} hits ${this.nameOf(e.to)} with ${w.name} for ${e.dmg}` + (e.tire ? ' (tyre)' : ''), e.to === mine ? 'bad' : e.from === mine ? 'good' : '');
        break;
      }
      case 'armor': { const v = live(e.id); if (v && v.armor) { const was = v.armor[e.side]; v.armor[e.side] = e.left; if (e.left <= 0 && was > 0) { const c = this.vehicleAt(e.id); if (c) fx.shed(c, e.side, 3, 1.3); } } break; }
      case 'collision': {
        const f = Math.min(2.2, 0.5 + e.speed / 45), a = this.vehicleAt(e.a), b = this.vehicleAt(e.b);
        fx.sparks(e.x, e.y, 24 + e.speed, '#ffd27a', 4 + f * 1.6); fx.debris(e.x, e.y, 10 + e.speed / 3, '#333', 4 + f); fx.glow(e.x, e.y, 0.7 * f, 'rgba(255,225,160,1)', 0.15, 0.25); fx.light(e.x, e.y, 0.5, 4 * f, [2.4, 1.7, 0.8], 0.2); fx.smoke(e.x, e.y, 5, 'rgba(150,140,130,0.5)', 0.25);
        if (e.speed >= 15) { if (a) fx.shed(a, e.sideA, Math.round(f * 1.6), f); if (b) fx.shed(b, e.sideB, Math.round(f * 1.6), f); }
        if (e.speed >= 35) { this.kick(e.a, 0.9 + f * 0.6); this.kick(e.b, 0.9 + f * 0.6); }
        if (e.speed >= 55 && a) fx.fling('wheel', a, 0.31, 0.3, 1.7, { vz: 6 });
        au.crashHit(e.speed, pan(e.x, e.y)); fx.shakeBy(0.3 + e.speed / 45);
        if (e.speed >= 40) { fx.ring(e.x, e.y, 2.6, 'rgba(255,235,200,0.8)', 0.1, 0.4); fx.pop(e.x, e.y, 0.4 * f); if (heavy) fx.slowmo(0.35, 0.7); fx.chroma = Math.max(fx.chroma, 0.7); big(e.x, e.y, 2.4, 1.2); }
        fx.text(e.x, e.y - 0.3, e.kind.toUpperCase().replace('-OPPOSITE', ''), '#fff', 0.45, 1);
        log(`${this.nameOf(e.a)} and ${this.nameOf(e.b)}: ${e.kind} at ${e.speed} mph (${e.dmgA}/${e.dmgB})`, e.a === mine || e.b === mine ? 'bad' : '');
        break;
      }
      case 'wall': {
        const v = this.vehicleAt(e.id); fx.sparks(e.x, e.y, 10 + e.dmg * 3, '#ffd27a', 4.5); fx.debris(e.x, e.y, 5 + e.dmg, '#5a5a5a', 3.5);
        if (e.kind !== 'scrape') { au.crashHit(e.speed || 20, pan(e.x, e.y)); fx.shakeBy(0.25 + (e.dmg || 0) * 0.03); if (v && e.dmg >= 3) fx.shed(v, e.side, Math.min(4, 1 + Math.floor(e.dmg / 5)), 1.1); for (let i = 0; i < 4; i++) fx.part('rockbit', e.x, e.y, 0.3, { vx: (Math.random() - 0.5) * 4, vy: (Math.random() - 0.5) * 4, vz: 2 + Math.random() * 3, ttl: 9 }); } else au.skid(pan(e.x, e.y), 0.3);
        if (e.kind === 'breach') { fx.explosion(e.x, e.y, 0.9, false); fx.text(e.x, e.y - 0.3, 'BREACH!', '#ffd02f', 0.6, 1.2); big(e.x, e.y, 2.2, 1.2); }
        if (e.dmg > 0) fx.text(e.x, e.y - 0.1, '-' + e.dmg, '#ffe08a', 0.4, 0.9);
        break;
      }
      case 'breach': { // the wall comes down as bricks, slabs or timber, in the direction the car was going
        this.breached.add(e.wallId); this.wallsDirty = true; const w = this.walls[e.wallId] || {}, by = e.id != null ? this.vehicleAt(e.id) : this.currentVehicles().reduce((m, v) => (Math.hypot(v.x - e.x, v.y - e.y) < Math.hypot(m.x - e.x, m.y - e.y) ? v : m)), h = by ? by.heading : 0, bw = w.w || (w.r || 0.3) * 2, bh = w.h || (w.r || 0.3) * 2;
        const bits = { shop: ['brick', 'brick', 'slab', 'plank'], ruin: ['brick', 'slab', 'brick'], peacewall: ['panel', 'slab', 'panel'], bonfire: ['plank'], tree: ['plank'], wreck: ['panel', 'shard', 'axle'], bigfish: ['panel'], barrier: ['rockbit', 'panel'] }[w.style] || ['rockbit', 'brick'];
        const n = Math.min(heavy ? 46 : 16, 6 + bw * bh * 9); for (let i = 0; i < n; i++) { const f = 1 + Math.random() * 5; fx.part(bits[i % bits.length], e.x + (Math.random() - 0.5) * Math.min(bw, 2.4), e.y + (Math.random() - 0.5) * Math.min(bh, 2.4), 0.2 + Math.random() * 0.9, { vx: Math.cos(h) * f + (Math.random() - 0.5) * 3, vy: Math.sin(h) * f + (Math.random() - 0.5) * 3, vz: 1.5 + Math.random() * 5.5, color: '#8a8f96', size: 0.8 + Math.random() * 0.8, ttl: 14 + Math.random() * 6 }); }
        fx.smoke(e.x, e.y, 26, 'rgba(165,145,120,0.65)', 0.6); au.explosion(au.now(), 0.7, pan(e.x, e.y)); fx.shakeBy(0.6); log(`${this.nameOf(e.id ?? -1) === '?' ? 'Someone' : this.nameOf(e.id)} smashed through the ${e.name}`); break; }
      case 'explode': {
        const v = this.vehicleAt(e.id); fx.explosion(e.x, e.y, 1.7, heavy); au.explosion(au.now(), 1.6, pan(e.x, e.y)); this.scorch(e.x, e.y, 2.4);
        if (v && !this.blown.has(e.id)) { this.blown.add(e.id); fx.blowApart(v, { ...v, status: 'wreck', weapons: [], tires: [], turret: null }); }
        fx.text(e.x, e.y - 0.5, 'BOOM', '#ff7a1f', 1.0, 1.5); big(e.x, e.y, 2.8, 1.8); if (p.opts.onBig) p.opts.onBig('explode', e);
        log(`${this.nameOf(e.id)} EXPLODES`, 'bad');
        break;
      }
      case 'mine': { const v = this.vehicleAt(e.id); fx.explosion(e.x, e.y, 0.95, heavy, 0.02); au.mine(pan(e.x, e.y)); this.scorch(e.x, e.y, 0.9); if (v) { fx.shed(v, 'U', 3, 1.4); this.kick(e.id, 3.2); } fx.text(e.x, e.y - 0.4, 'MINE!', '#ff7a1f', 0.6, 1.2); big(e.x, e.y, 2.4, 1); break; }
      case 'death': {
        const v = this.vehicleAt(e.id); if (v) { if (e.reason !== 'exploded') { fx.explosion(v.x, v.y, 1.05, false, 0.2); au.explosion(au.now(), 1.05, pan(v.x, v.y)); this.kick(e.id, 4.6 + Math.random() * 1.2, Math.random() < 0.5 ? 1 : -1); fx.rip(v); } fx.smoke(v.x, v.y, 20, 'rgba(30,30,30,0.7)', 0.5); fx.text(v.x, v.y - 0.8, this.nameOf(e.id).toUpperCase() + ' IS OUT', '#ff3b3b', 0.6, 2); big(v.x, v.y, 2.6, 1.6); }
        au.sting('death'); if (p.opts.onBig) p.opts.onBig('death', e);
        log(`${this.nameOf(e.id)} is out: ${e.reason}` + (e.by != null && e.by !== e.id ? ` (${this.nameOf(e.by)})` : ''), 'bad');
        break;
      }
      case 'fire': { const v = this.vehicleAt(e.id); if (v) { fx.fire(v.x, v.y, 26, 0.34); fx.pop(v.x, v.y, 0.35); fx.text(v.x, v.y - 0.4, 'ON FIRE', '#ff7a1f', 0.5, 1.3); } au.fireCrackle(); log(`${this.nameOf(e.id)} is on fire`, e.id === mine ? 'bad' : ''); break; }
      case 'fireout': { const v = this.vehicleAt(e.id); if (v) { fx.smoke(v.x, v.y, 14, 'rgba(200,200,200,0.6)', 0.3); fx.text(v.x, v.y - 0.4, 'FIRE OUT', '#9f9', 0.4, 1); } break; }
      case 'skid': case 'spin': case 'roll': case 'vault': case 'fishtail': {
        const v = this.vehicleAt(e.id); if (!v) break;
        const colors = { skid: '#fff', spin: '#ffd02f', roll: '#ff7a1f', vault: '#ff3b3b', fishtail: '#ddd' };
        fx.text(v.x, v.y - 0.4, (e.text || e.type).toUpperCase(), colors[e.type], e.type === 'vault' || e.type === 'roll' ? 0.7 : 0.4, 1.3);
        fx.smoke(v.x, v.y, 9, 'rgba(210,205,200,0.5)', 0.3); au.skid(pan(v.x, v.y), e.type === 'skid' ? 0.4 : 0.8);
        if (e.type === 'roll' || e.type === 'vault') { fx.shed(v, 'F', 2, 1.4); fx.shed(v, Math.random() < 0.5 ? 'L' : 'R', 2, 1.3); fx.sparks(v.x, v.y, 26, '#ffd27a', 5); if (heavy) fx.slowmo(0.4, 1.4); fx.chroma = Math.max(fx.chroma, 0.8); big(v.x, v.y, 2.4, 1.6); fx.shakeBy(0.5); if (p.opts.onBig) p.opts.onBig(e.type, e); }
        if (e.type === 'spin') big(v.x, v.y, 2.6, 1.2);
        log(`${this.nameOf(e.id)}: ${e.text}`, e.id === mine ? 'bad' : '');
        break;
      }
      case 'rollhit': { const v = this.vehicleAt(e.id); if (v) { fx.sparks(v.x, v.y, 26, '#ffd27a', 5); fx.debris(v.x, v.y, 9, '#333', 4); fx.smoke(v.x, v.y, 4, 'rgba(150,130,105,0.5)', 0.25); fx.shed(v, e.side, 2, 1.3); au.crashHit(25, pan(v.x, v.y)); fx.shakeBy(0.35); } break; }
      case 'jump': { const v = this.vehicleAt(e.id); if (v) { fx.text(v.x, v.y - 0.4, 'JUMP!', '#2fe6e6', 0.6, 1.2); fx.smoke(v.x, v.y, 12, 'rgba(160,150,130,0.6)', 0.3); } au.whoosh(pan(v ? v.x : 0, v ? v.y : 0)); if (heavy) fx.slowmo(0.5, 0.9); big(v ? v.x : 0, v ? v.y : 0, 2.4, 1.2); break; }
      case 'land': { const v = this.vehicleAt(e.id); if (v) { fx.smoke(v.x, v.y, 16, 'rgba(160,150,130,0.6)', 0.35); fx.sparks(v.x, v.y, 22, '#ffd27a', 4.5, 0.05); fx.shed(v, 'U', 1, 1); if (/CRASH/.test(e.text)) fx.shed(v, 'F', 2, 1.3); fx.text(v.x, v.y - 0.3, e.text.toUpperCase(), '#ddd', 0.4, 1); } au.thud(pan(v ? v.x : 0, v ? v.y : 0)); fx.shakeBy(0.5); break; }
      case 'drop': { this.liveCounters.push({ id: 'live' + Math.random(), type: e.type, x: e.x, y: e.y, w: e.w, h: e.h, angle: e.angle, ttl: -1 }); au.drop(pan(e.x, e.y)); if (e.type === 'smoke') fx.smoke(e.x, e.y, 12, 'rgba(170,170,175,0.7)', 0.35); else if (e.type === 'paint') fx.smoke(e.x, e.y, 10, 'rgba(255,0,180,0.5)', 0.3); else if (e.type === 'flamingoil') fx.fire(e.x, e.y, 10, 0.3); else fx.sparks(e.x, e.y, 4, '#ccc', 1.5); log(`${this.nameOf(e.id)} drops ${e.type}`); break; }
      case 'hazard': { const v = this.vehicleAt(e.id); if (v && e.kind !== 'offroad') fx.text(v.x, v.y - 0.4, (e.text || e.kind).toUpperCase(), '#ddd', 0.35, 0.9); if (e.kind === 'rad') au.geiger(pan(v ? v.x : 0, v ? v.y : 0)); if (e.kind === 'flamingoil' && v) fx.fire(v.x, v.y, 14, 0.3); break; }
      case 'control': { if (!e.keep) { const v = this.vehicleAt(e.id); if (v) fx.text(v.x, v.y - 0.5, 'LOSES CONTROL', '#ff3b3b', 0.45, 1.2); log(`${this.nameOf(e.id)} loses control (needed ${e.need}, rolled ${e.roll})`, e.id === mine ? 'bad' : ''); } break; }
      case 'driver': { const v = this.vehicleAt(e.id); if (v && e.text) fx.text(v.x, v.y + 0.5, e.text.toUpperCase(), e.dp <= 1 ? '#ff3b3b' : '#ff9f5c', 0.4, 1.4); log(`${this.nameOf(e.id)}: ${e.text}`, e.id === mine ? 'bad' : ''); break; }
      case 'tire': { // the wheel leaves without the car
        const v = this.vehicleAt(e.id), b = live(e.id); if (v) { fx.sparks(v.x, v.y, 16, '#ccc', 4); const f = e.tire[0] === 'F' ? 0.31 : e.tire[0] === 'B' ? -0.31 : 0, sd = e.tire.includes('L') ? -0.55 : e.tire.includes('R') ? 0.55 : 0.02; fx.fling(v.kind === 'cycle' ? 'bikewheel' : ['van', 'pickup'].includes(v.style) ? 'bigwheel' : 'wheel', v, f * v.len, sd * v.wid, 1.5, { vz: 5.5 }); fx.text(v.x, v.y + 0.4, 'TYRE BLOWN', '#ffb347', 0.4, 1.2); au.explosion(au.now(), 0.25, pan(v.x, v.y)); }
        if (b) for (const t of b.tires || []) if (t.pos === e.tire) t.dp = 0; break; }
      case 'tiredmg': { const v = this.vehicleAt(e.id); if (v) fx.sparks(v.x, v.y, 4, '#ccc', 2.4, 0.05); break; }
      case 'text': { const v = this.vehicleAt(e.id); if (v) fx.text(v.x, v.y - 0.4, e.text.toUpperCase(), '#fff', 0.4, 1.2); log(`${this.nameOf(e.id)}: ${e.text}`); break; }
      case 'burn': { const v = this.vehicleAt(e.id); if (v) fx.fire(v.x, v.y, 16, 0.36); break; }
      case 'destroyed': case 'firecheck': case 'speed': case 'maneuver': case 'crash': case 'gameover': default: break;
    }
  }

  // ------------------------------------------------------------ drawing
  draw() {
    const ctx = this.sctx, W = this.W, H = this.H, dpr = this.dpr;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = '#0b0d10'; ctx.fillRect(0, 0, W, H);
    if (!this.map) { this.present(); return; }
    const shake = this.fx.shake * (this.heavy ? 1 : 0.4);
    const sx = (Math.random() - 0.5) * shake * 18, sy = (Math.random() - 0.5) * shake * 18;
    ctx.save();
    ctx.translate(W / 2 + sx, H / 2 + sy); ctx.scale(this.cam.zoom, this.cam.zoom); ctx.translate(-this.cam.x, -this.cam.y);
    const px = this.cam.zoom;
    // ground, marks
    ctx.drawImage(this.ground, 0, 0, this.map.width, this.map.height);
    ctx.drawImage(this.marks, 0, 0, this.map.width, this.map.height);
    drawTerrainLive(ctx, this.map, this.time);
    // counters
    const counters = this.playback ? this.liveCounters : this.counters;
    for (const c of counters) if (c.ttl !== 0) drawCounter(ctx, c, this.time);
    // walls
    drawWalls(ctx, this.walls, this.time, this.breached);
    // planning overlays
    if (!this.playback) this.drawPlanning(ctx);
    // cars: wrecks, then alive, then airborne
    const vehicles = this.currentVehicles();
    const order = vehicles.filter((v) => v.status !== 'gone').sort((a, b) => (a.status === 'alive') - (b.status === 'alive') || (a.z || 0) - (b.z || 0));
    for (const v of order) {
      ctx.save(); ctx.translate(v.x, v.y); ctx.rotate(v.heading);
      if (v.id === this.myVehicleId && !this.cinematic) { ctx.strokeStyle = 'rgba(255,255,255,0.6)'; ctx.lineWidth = 0.06; ctx.setLineDash([0.12, 0.08]); ctx.strokeRect(-v.len / 2 - 0.1, -v.wid / 2 - 0.1, v.len + 0.2, v.wid + 0.2); ctx.setLineDash([]); }
      if (v.id === this.targetId && !this.cinematic) { ctx.strokeStyle = '#ff3b3b'; ctx.lineWidth = 0.06; ctx.beginPath(); ctx.arc(0, 0, v.len * 0.75, 0, TAU); ctx.stroke(); ctx.beginPath(); for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + this.time * 2; ctx.moveTo(Math.cos(a) * v.len * 0.6, Math.sin(a) * v.len * 0.6); ctx.lineTo(Math.cos(a) * v.len * 0.95, Math.sin(a) * v.len * 0.95); } ctx.stroke(); }
      drawCar(ctx, v, {});
      ctx.restore();
    }
    this.idleEffects(vehicles);
    this.fx.draw(ctx);
    drawOverhead(ctx, this.map, this.time);
    if (this.showLabels) this.drawLabels(ctx, vehicles);
    ctx.restore();
    this.present();
  }
  // things that burn, smoke and smoulder all the time
  idleEffects(vehicles) {
    const fx = this.fx, k = Math.min(1, this.pace ?? 1), R = Math.random;
    if (this.heavy) for (const w of this.walls) if (w.style === 'bonfire' && !this.breached.has(w.id)) { if (R() < 0.7 * k) fx.fire(w.x + (R() - 0.5) * 0.7, w.y + (R() - 0.5) * 0.7, 1, 0.42, 0.6 + R() * 1.1); if (R() < 0.12 * k) fx.smoke(w.x, w.y, 1, 'rgba(40,34,34,0.6)', 0.5, 0.2, 0, 2); }
    for (const v of vehicles) {
      if (v.status === 'gone' || (this.blown && this.blown.has(v.id))) continue;
      const c = Math.cos(v.heading), s = Math.sin(v.heading), z = (v.z || 0) + 0.25;
      if (v.fire && v.fire.burning) { if (R() < (this.playback ? 0.95 : 0.5) * k) fx.fire(v.x + (R() - 0.5) * v.len * 0.6, v.y + (R() - 0.5) * v.wid, this.playback ? 2 : 1, 0.26, z); if (R() < 0.35 * k) fx.smoke(v.x, v.y, 1, 'rgba(36,32,34,0.7)', 0.36, 0, 0, z + 0.2); }
      else if (v.status === 'wreck' && R() < 0.16 * k) fx.smoke(v.x + c * 0.25, v.y + s * 0.25, 1, 'rgba(44,40,42,0.6)', 0.28, 0, 0, z);
      if (v.plant && v.plant.dp <= v.plant.max / 2 && v.status === 'alive' && R() < 0.3 * k) fx.smoke(v.x + c * v.len * 0.35, v.y + s * v.len * 0.35, 1, 'rgba(60,58,62,0.6)', 0.16, 0, 0, z);
      if (!this.playback || v.status !== 'alive') continue;
      if (Math.abs(v.speed) >= 60 && this.heavy && R() < 0.5 * k) fx.smoke(v.x - c * v.len * 0.5, v.y - s * v.len * 0.5, 1, 'rgba(150,130,105,0.35)', 0.13, 0, 0, 0.05);
      if ((v.flags & 20) && !(v.flags & 8)) for (const q of [-1, 1]) if (R() < 0.8 * k) fx.smoke(v.x - c * v.len * 0.32 - s * q * v.wid * 0.45, v.y - s * v.len * 0.32 + c * q * v.wid * 0.45, 1, 'rgba(225,220,214,0.6)', 0.15, 0, 0, 0.04);
      if ((v.tires || []).some((t) => t.dp <= 0) && Math.abs(v.speed) > 10 && R() < 0.5 * k) fx.sparks(v.x - c * v.len * 0.25, v.y - s * v.len * 0.25, 2, '#ffd27a', 2.4, 0.03);
    }
  }
  drawPlanning(ctx) {
    const g = this.ghost;
    const me = this.vehicles.find((v) => v.id === this.myVehicleId);
    if (me && this.rangeRing > 0 && me.status === 'alive') { ctx.strokeStyle = 'rgba(255,255,255,0.12)'; ctx.lineWidth = 0.04; ctx.setLineDash([0.3, 0.3]); ctx.beginPath(); ctx.arc(me.x, me.y, this.rangeRing, 0, TAU); ctx.stroke(); ctx.setLineDash([]); }
    if (me && me.status === 'alive' && me.weapons) {
      // faint arcs of fire for the sides that carry guns
      const sides = new Set(me.weapons.filter((w) => w.dp > 0 && w.shots > 0 && !w.type.startsWith('drop')).map((w) => w.side));
      ctx.save(); ctx.translate(me.x, me.y); ctx.rotate(me.heading); ctx.fillStyle = 'rgba(255,208,47,0.07)';
      const R = 6, hl = me.len / 2, hw = me.wid / 2;
      if (sides.has('F')) { ctx.beginPath(); ctx.moveTo(hl, -hw); ctx.lineTo(hl + R, -hw - R); ctx.lineTo(hl + R, hw + R); ctx.lineTo(hl, hw); ctx.fill(); }
      if (sides.has('B')) { ctx.beginPath(); ctx.moveTo(-hl, -hw); ctx.lineTo(-hl - R, -hw - R); ctx.lineTo(-hl - R, hw + R); ctx.lineTo(-hl, hw); ctx.fill(); }
      if (sides.has('L')) { ctx.beginPath(); ctx.moveTo(-hl, -hw); ctx.lineTo(-hl - R, -hw - R); ctx.lineTo(hl + R, -hw - R); ctx.lineTo(hl, -hw); ctx.fill(); }
      if (sides.has('R')) { ctx.beginPath(); ctx.moveTo(-hl, hw); ctx.lineTo(-hl - R, hw + R); ctx.lineTo(hl + R, hw + R); ctx.lineTo(hl, hw); ctx.fill(); }
      if (sides.has('T')) { ctx.beginPath(); ctx.arc(0, 0, R * 0.8, 0, TAU); ctx.fill(); }
      ctx.restore();
    }
    if (!g || !me) return;
    const col = g.risk >= 7 ? '#ff3b3b' : g.risk >= 4 ? '#ff7a1f' : g.risk > 0 ? '#ffd02f' : '#7dff3a';
    ctx.save(); ctx.strokeStyle = col; ctx.lineWidth = 0.07; ctx.setLineDash([0.18, 0.12]); ctx.lineJoin = 'round';
    ctx.beginPath(); g.points.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); ctx.stroke(); ctx.setLineDash([]);
    for (const p of g.points.slice(1)) { ctx.fillStyle = col; ctx.beginPath(); ctx.arc(p.x, p.y, 0.09, 0, TAU); ctx.fill(); ctx.fillStyle = '#000'; ctx.font = 'bold 0.22px sans-serif'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText(String(p.phase), p.x, p.y); }
    const end = g.points[g.points.length - 1];
    ctx.translate(end.x, end.y); ctx.rotate(end.h); ctx.globalAlpha = 0.45; ctx.strokeStyle = col; ctx.lineWidth = 0.05; ctx.strokeRect(-me.len / 2, -me.wid / 2, me.len, me.wid); ctx.beginPath(); ctx.moveTo(me.len / 2, 0); ctx.lineTo(me.len / 2 + 0.25, 0); ctx.stroke();
    ctx.restore();
  }
  drawLabels(ctx, vehicles) {
    const s = 1 / this.cam.zoom; // keep labels at a constant pixel size
    for (const v of vehicles) {
      if (v.status === 'gone') continue;
      const fontPx = 12;
      ctx.save(); ctx.translate(v.x, v.y - v.wid - 0.35); ctx.scale(s, s);
      ctx.font = `bold ${fontPx}px Impact, "Arial Narrow Bold", sans-serif`; ctx.textAlign = 'center'; ctx.textBaseline = 'bottom';
      const name = v.owner.name;
      const w = ctx.measureText(name).width + 10;
      ctx.globalAlpha = v.status === 'alive' ? 0.9 : 0.4;
      ctx.fillStyle = 'rgba(0,0,0,0.6)'; ctx.fillRect(-w / 2, -fontPx - 9, w, fontPx + 4);
      ctx.fillStyle = v.color; ctx.fillText(name, 0, -7);
      if (v.status === 'alive' && v.armor && v.armorMax) {
        const tot = Object.values(v.armor).reduce((a, b) => a + b, 0), max = Object.values(v.armorMax).reduce((a, b) => a + b, 0) || 1;
        ctx.fillStyle = '#000'; ctx.fillRect(-w / 2, -5, w, 4); ctx.fillStyle = tot / max > 0.5 ? '#7dff3a' : tot / max > 0.25 ? '#ffd02f' : '#ff3b3b'; ctx.fillRect(-w / 2 + 1, -4, (w - 2) * Math.max(0, tot / max), 2);
        for (let i = 0; i < 3; i++) { ctx.fillStyle = i < (v.driver ? v.driver.dp : 3) ? '#fff' : '#555'; ctx.fillRect(-w / 2 + 2 + i * 5, 1, 3, 3); }
        if (v.fire && v.fire.burning) { ctx.fillStyle = '#ff7a1f'; ctx.font = 'bold 9px sans-serif'; ctx.fillText('FIRE', 0, 12); }
      } else if (v.status !== 'alive') { ctx.fillStyle = '#ff3b3b'; ctx.font = 'bold 9px sans-serif'; ctx.fillText('OUT', 0, 4); }
      ctx.restore();
    }
  }
  present() {
    const ctx = this.ctx, W = this.canvas.width, H = this.canvas.height;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1;
    ctx.drawImage(this.scene, 0, 0);
    const ch = this.fx.chroma;
    if (ch > 0.03 && this.heavy) { const d = ch * 6 * this.dpr; ctx.globalCompositeOperation = 'lighter'; ctx.globalAlpha = 0.22 * ch; ctx.drawImage(this.scene, -d, 0); ctx.drawImage(this.scene, d, 0); ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1; }
    if (this.tint && this.map) { const g = ctx.createLinearGradient(0, 0, 0, H); g.addColorStop(0, 'rgba(255,140,60,0.10)'); g.addColorStop(0.6, 'rgba(120,140,110,0.06)'); g.addColorStop(1, 'rgba(20,40,20,0.14)'); ctx.fillStyle = g; ctx.fillRect(0, 0, W, H); }
    // vignette
    const vg = ctx.createRadialGradient(W / 2, H / 2, Math.min(W, H) * 0.45, W / 2, H / 2, Math.max(W, H) * 0.75); vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(1, 'rgba(0,0,0,0.55)'); ctx.fillStyle = vg; ctx.fillRect(0, 0, W, H);
    // ash
    ctx.fillStyle = '#d8d2c4';
    for (const a of this.ash) { ctx.globalAlpha = a.a; ctx.fillRect(a.x * this.dpr, a.y * this.dpr, a.s * this.dpr, a.s * this.dpr); }
    ctx.globalAlpha = 1;
    if (this.fx.flashA > 0) { ctx.globalAlpha = Math.min(1, this.fx.flashA); ctx.fillStyle = this.fx.flashColor; ctx.fillRect(0, 0, W, H); ctx.globalAlpha = 1; }
    // film grain, cheap
    if (this.heavy) { ctx.globalAlpha = 0.035; for (let i = 0; i < 40; i++) { ctx.fillStyle = i % 2 ? '#fff' : '#000'; ctx.fillRect(Math.random() * W, Math.random() * H, 2 * this.dpr, 2 * this.dpr); } ctx.globalAlpha = 1; }
  }
}
export { arcOf, obbCorners };
