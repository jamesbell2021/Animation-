// Car Carnage: Belfast Edition - effects: fireballs, sparks, bullets, beams, light, shake, slow-mo, and the
// wreckage (wheels, doors, bonnets, engines) that tears off the cars and bounces round the arena.
// Everything lives in world units (inches): x east, y south, z up. The renderer draws it.

const TAU = Math.PI * 2;
const rnd = (a, b) => a + Math.random() * (b - a);
const pick = (a) => a[(Math.random() * a.length) | 0];
const G = 10; // gravity, tuned for hang time rather than physics class

// how each part behaves: r = half height when lying flat, e = bounce, flat = resting roll angle
const PART = {
  wheel: { r: 0.1, e: 0.62, wheel: true }, bigwheel: { r: 0.118, e: 0.6, wheel: true }, bikewheel: { r: 0.085, e: 0.62, wheel: true },
  door: { r: 0.02, e: 0.42 }, bonnet: { r: 0.02, e: 0.38 }, boot: { r: 0.02, e: 0.4 }, roof: { r: 0.02, e: 0.36 }, panel: { r: 0.015, e: 0.44 }, bumper: { r: 0.03, e: 0.42 }, engine: { r: 0.085, e: 0.24, heavy: true },
  exhaust: { r: 0.02, e: 0.48 }, axle: { r: 0.02, e: 0.44 }, seat: { r: 0.065, e: 0.5 }, shard: { r: 0.01, e: 0.4 }, casing: { r: 0.01, e: 0.5 }, brick: { r: 0.04, e: 0.34 }, slab: { r: 0.05, e: 0.22, heavy: true }, plank: { r: 0.02, e: 0.4 }, rockbit: { r: 0.05, e: 0.32 },
  gun: { r: 0.03, e: 0.4 }, cannon: { r: 0.04, e: 0.34 }, rocketpod: { r: 0.05, e: 0.36 }, laser: { r: 0.03, e: 0.4 }, turret: { r: 0.05, e: 0.34, heavy: true }, hulk: { r: 0.06, e: 0.36, heavy: true },
};

export class FX {
  constructor() {
    this.p = []; this.texts = []; this.beams = []; this.rockets = []; this.rings = []; this.parts = []; this.bullets = []; this.lights = []; this.queue = [];
    this.shake = 0; this.flashA = 0; this.flashColor = '#fff'; this.chroma = 0; this.slow = 0; this.slowUntil = 0; this.zoomPunch = 0;
    this.heavy = true; this.time = 0; this.real = 0;
    // supplied by the renderer: the ground height at a point (or null over water), what solid thing is there, and a noise maker
    this.floor = () => 0; this.solid = () => null; this.sound = () => {};
  }
  clear() { for (const k of ['p', 'texts', 'beams', 'rockets', 'rings', 'parts', 'bullets', 'lights', 'queue']) this[k].length = 0; this.shake = 0; this.flashA = 0; this.chroma = 0; this.slow = 0; }
  add(o) { if (this.p.length < (this.heavy ? 2600 : 900)) { o.z = o.z || 0; o.vz = o.vz || 0; this.p.push(o); } }
  after(sec, fn) { if (sec <= 0) fn(); else this.queue.push({ t: this.time + sec, fn }); }
  light(x, y, z, r, c, life = 0.3) { this.lights.push({ x, y, z, r, c, life, max: life }); if (this.lights.length > 24) this.lights.shift(); }

  // ------------------------------------------------------------ small stuff
  sparks(x, y, n = 10, color = '#ffd27a', speed = 4, z = 0.18) {
    n = Math.round(n * (this.heavy ? 1.3 : 0.7));
    for (let i = 0; i < n; i++) { const a = rnd(0, TAU), s = rnd(0.25, 1) * speed; this.add({ t: 'spark', x, y, z, vx: Math.cos(a) * s, vy: Math.sin(a) * s, vz: rnd(0.3, 1.1) * speed * 0.8, life: rnd(0.25, 0.8), max: 0.8, size: rnd(0.02, 0.045), color, drag: 0.7, grav: G, bounce: 0.5 }); }
  }
  smoke(x, y, n = 6, color = 'rgba(70,70,75,0.5)', size = 0.25, vx = 0, vy = 0, z = 0.12) {
    for (let i = 0; i < n; i++) { const a = rnd(0, TAU), s = rnd(0.1, 0.5); this.add({ t: 'smoke', x: x + rnd(-0.1, 0.1), y: y + rnd(-0.1, 0.1), z: z + rnd(0, 0.1), vx: Math.cos(a) * s + vx, vy: Math.sin(a) * s + vy, vz: rnd(0.3, 0.8), life: rnd(0.8, 1.8), max: 1.8, size: size * rnd(0.7, 1.4), color, drag: 1, grow: 0.38, spin: rnd(0, TAU) }); }
  }
  fire(x, y, n = 4, size = 0.18, z = 0.12) {
    for (let i = 0; i < n; i++) this.add({ t: 'fire', x: x + rnd(-0.12, 0.12), y: y + rnd(-0.12, 0.12), z: z + rnd(0, 0.08), vx: rnd(-0.25, 0.25), vy: rnd(-0.25, 0.25), vz: rnd(0.5, 1.4), life: rnd(0.25, 0.6), max: 0.6, size: size * rnd(0.7, 1.5), drag: 0.8, spin: rnd(0, TAU) });
  }
  debris(x, y, n = 8, color = '#333', speed = 3, z = 0.2) {
    for (let i = 0; i < n; i++) { const a = rnd(0, TAU), s = rnd(0.4, 1) * speed; this.add({ t: 'debris', x, y, z, vx: Math.cos(a) * s, vy: Math.sin(a) * s, vz: rnd(1.5, 5), life: rnd(0.8, 1.8), max: 1.8, size: rnd(0.02, 0.055), color, rot: rnd(0, TAU), vr: rnd(-14, 14), drag: 0.6, grav: G, bounce: 0.45 }); }
  }
  glow(x, y, size, color, life = 0.3, z = 0.2) { this.add({ t: 'glow', x, y, z, vx: 0, vy: 0, life, max: life, size, color, drag: 0 }); }
  ring(x, y, maxR = 2.5, color = 'rgba(255,220,150,0.9)', width = 0.12, life = 0.5) { this.rings.push({ x, y, r: 0.1, maxR, color, width, life, max: life }); }
  text(x, y, text, color = '#fff', size = 0.5, life = 1.2) {
    // stack texts that land on the same spot so they stay readable
    let z = 0.5; for (let guard = 0; guard < 6; guard++) { const clash = this.texts.find((t) => Math.abs(t.x - x) < 1.2 && Math.abs(t.y - t.z - (y - z)) < 0.5 && t.life > t.max * 0.4); if (!clash) break; z += 0.55; }
    this.texts.push({ x, y, z, vz: 0.8, text, color, size, life, max: life });
  }

  // ------------------------------------------------------------ weapons
  beam(x1, y1, x2, y2, color = '#ff3b3b', width = 0.08, life = 0.25) {
    this.beams.push({ x1, y1, z1: 0.26, x2, y2, z2: 0.2, color, width, life, max: life }); const c = color === '#2fe6e6' ? [0.4, 2.4, 2.6] : [2.8, 0.5, 0.4]; this.light(x1, y1, 0.4, 2.5, c, life); this.light(x2, y2, 0.4, 3, c, life);
  }
  // a stream of rounds you can see leave the gun; onHit runs when the first one arrives
  burst(x1, y1, x2, y2, n, onHit, { speed = 34, big = false, hit = true, color = '#ffe08a' } = {}) {
    const a = Math.atan2(y2 - y1, x2 - x1), d = Math.hypot(x2 - x1, y2 - y1), gap = big ? 0.09 : 0.045;
    for (let i = 0; i < n; i++) this.after(i * gap, () => {
      const j = (hit ? 0.03 : 0.07) * (i ? 1 : 0), aa = a + rnd(-j, j); this.muzzle(x1, y1, a, big, i > 0 && !big);
      this.bullets.push({ x: x1, y: y1, z: 0.26, a: aa, d: 0, len: hit ? d : d * rnd(0.85, 1.15), v: speed, big, color, vz: hit ? -0.04 / Math.max(0.05, d / speed) : -0.25 / Math.max(0.05, d / speed), end: (b) => { if (!hit) { this.smoke(b.x, b.y, 2, 'rgba(150,130,105,0.6)', 0.14); this.sparks(b.x, b.y, 3, '#ffd27a', 2, 0.04); } else this.sparks(b.x, b.y, big ? 14 : 4, '#ffe6a0', big ? 6 : 3.5, 0.24); if (i === 0 && onHit) onHit(); } });
      if (this.heavy) this.part('casing', x1 - Math.cos(a) * 0.15, y1 - Math.sin(a) * 0.15, 0.28, { vx: Math.cos(a + 1.6) * rnd(0.6, 1.4), vy: Math.sin(a + 1.6) * rnd(0.6, 1.4), vz: rnd(1.6, 2.8), ttl: 1.6, quiet: true, size: big ? 2.2 : 1 });
    });
  }
  rocket(x1, y1, x2, y2, speed = 28, onHit) {
    const d = Math.hypot(x2 - x1, y2 - y1); this.rockets.push({ x: x1, y: y1, z: 0.28, x1, y1, x2, y2, t: 0, dur: Math.max(0.16, d / (speed * 0.62)), lift: Math.min(0.9, d * 0.06), wob: rnd(0, TAU), onHit, a: Math.atan2(y2 - y1, x2 - x1), pitch: 0 });
  }
  muzzle(x, y, angle, big = false, quick = false) {
    const c = Math.cos(angle), s = Math.sin(angle);
    this.glow(x + c * 0.1, y + s * 0.1, big ? 0.7 : 0.34, big ? 'rgba(255,180,70,1)' : 'rgba(255,225,130,1)', big ? 0.14 : 0.06, 0.27); this.light(x + c * 0.3, y + s * 0.3, 0.4, big ? 4 : 2.2, [2.4, 1.6, 0.6], big ? 0.16 : 0.07);
    if (quick) return;
    this.sparks(x, y, big ? 14 : 4, '#ffd27a', big ? 5 : 2.6, 0.27); this.smoke(x + c * 0.3, y + s * 0.3, big ? 6 : 2, 'rgba(150,145,140,0.5)', 0.16, c * 0.9, s * 0.9, 0.22);
  }

  // ------------------------------------------------------------ explosions
  // a flash, a ball of fire that boils upwards, a shock ring, a chain of smaller pops, then black smoke
  explosion(x, y, size = 1, heavy = true, z = 0.15) {
    const k = this.heavy ? 1 : 0.45;
    this.glow(x, y, 1.5 * size, 'rgba(255,240,195,0.9)', 0.1, z + 0.2); this.glow(x, y, 3 * size, 'rgba(255,120,30,0.5)', 0.4, z + 0.3);
    this.light(x, y, z + 0.7, 6.5 * size + 2, [1.7, 0.78, 0.26], 0.8 + size * 0.4);
    this.ring(x, y, 3.6 * size, 'rgba(255,150,75,0.6)', 0.2, 0.5); if (size > 0.7) this.ring(x, y, 5.5 * size, 'rgba(190,130,80,0.22)', 0.2, 0.9);
    for (let i = 0; i < 30 * size * k; i++) { const a = rnd(0, TAU), e = rnd(0, 1.4), s = rnd(1, 4.2) * Math.sqrt(size); this.add({ t: 'fire', x, y, z: z + rnd(0, 0.2), vx: Math.cos(a) * Math.cos(e) * s, vy: Math.sin(a) * Math.cos(e) * s, vz: Math.sin(e) * s + 0.8, life: rnd(0.45, 1.05), max: 1.05, size: rnd(0.26, 0.62) * Math.sqrt(size), drag: 2.4, grow: 0.4 * size, spin: rnd(0, TAU), id0: i % 3 === 0 }); }
    for (let i = 0; i < 12 * size * k; i++) { const h = i / (12 * size); this.add({ t: 'fire', x: x + rnd(-0.15, 0.15), y: y + rnd(-0.15, 0.15), z: z + h * 0.6, vx: rnd(-0.3, 0.3), vy: rnd(-0.3, 0.3), vz: 2.4 + h * 2.4 * size, life: rnd(0.6, 1.2), max: 1.2, size: 0.45 * Math.sqrt(size), drag: 1.4, grow: 0.7 * size, spin: rnd(0, TAU) }); }
    this.sparks(x, y, 34 * size, '#ffb347', 7.5 * Math.sqrt(size), z + 0.1); this.sparks(x, y, 14 * size, '#fff0b0', 10 * Math.sqrt(size), z + 0.1);
    this.debris(x, y, 14 * size, '#2b2b2b', 5 * size, z + 0.1); this.debris(x, y, 7 * size, '#ff7a1f', 4 * size, z + 0.1);
    for (let i = 0; i < 12 * size * k; i++) { const a = i / (12 * size * k) * TAU; this.add({ t: 'smoke', x, y, z: 0.1, vx: Math.cos(a) * 4 * size, vy: Math.sin(a) * 4 * size, vz: 0.25, life: rnd(0.6, 1.1), max: 1.1, size: 0.3 * size, color: 'rgba(150,128,100,0.55)', drag: 3, grow: 0.7, spin: rnd(0, TAU) }); }
    // the smoke comes up after the fire
    for (let i = 0; i < 5; i++) this.after(0.12 + i * 0.13, () => { for (let j = 0; j < 4 * size * k; j++) this.add({ t: 'smoke', x: x + rnd(-0.3, 0.3) * size, y: y + rnd(-0.3, 0.3) * size, z: z + 0.4 + rnd(0, 0.7) * size, vx: rnd(-0.4, 0.4), vy: rnd(-0.4, 0.4), vz: rnd(1.1, 2.4), life: rnd(1.4, 2.8), max: 2.8, size: rnd(0.4, 0.7) * Math.sqrt(size), color: 'rgba(34,30,32,0.75)', drag: 0.8, grow: 0.5, spin: rnd(0, TAU) }); });
    if (size >= 1) for (let i = 0; i < 4; i++) this.after(0.14 + i * rnd(0.1, 0.17), () => { const a = rnd(0, TAU), d = rnd(0.3, 1.1) * size; this.pop(x + Math.cos(a) * d, y + Math.sin(a) * d, rnd(0.35, 0.6) * size); });
    this.shakeBy(1.1 * size); this.flash('rgba(255,214,150,1)', Math.min(0.32, 0.22 * size)); this.chroma = Math.max(this.chroma, 1.1 * size);
    if (heavy) this.slowmo(0.35, 0.8 * size); this.zoomPunch = Math.max(this.zoomPunch, 0.5 * size);
  }
  pop(x, y, s) { this.glow(x, y, 1.8 * s, 'rgba(255,220,140,1)', 0.14, 0.3); this.light(x, y, 0.6, 5 * s + 1, [3, 1.5, 0.5], 0.3); this.fire(x, y, 12 * s, 0.7 * s, 0.2); this.sparks(x, y, 16 * s, '#ffc060', 6, 0.2); this.smoke(x, y, 5 * s, 'rgba(40,36,38,0.7)', 0.4 * s, 0, 0, 0.4); this.shakeBy(0.3 * s); this.sound('pop', x, y, s); }
  impact(x, y, dmg = 3, color = '#ffd27a') {
    this.sparks(x, y, 8 + dmg * 3, color, 3.5 + dmg * 0.45, 0.24); this.glow(x, y, 0.45 + dmg * 0.07, 'rgba(255,230,170,1)', 0.12, 0.25); this.light(x, y, 0.4, 2 + dmg * 0.2, [2.2, 1.5, 0.7], 0.14);
    this.debris(x, y, Math.min(14, dmg), '#444', 3); this.shakeBy(0.1 + dmg * 0.03); if (dmg >= 4) this.fire(x, y, dmg, 0.16, 0.2);
  }
  splash(x, y, s = 1) { for (let i = 0; i < 12 * s; i++) { const a = rnd(0, TAU); this.add({ t: 'spark', x, y, z: 0.05, vx: Math.cos(a) * rnd(0.3, 1.2), vy: Math.sin(a) * rnd(0.3, 1.2), vz: rnd(1.5, 4) * s, life: rnd(0.4, 0.8), max: 0.8, size: 0.05, color: '#a8e8d8', drag: 0.4, grav: G }); } this.ring(x, y, 0.9 * s, 'rgba(180,240,220,0.8)', 0.05, 0.6); }

  // ------------------------------------------------------------ wreckage
  part(kind, x, y, z, o = {}) {
    const P = PART[kind]; if (!P) return null;
    const q = { kind, x, y, z, vx: 0, vy: 0, vz: 0, rx: rnd(0, TAU), ry: rnd(0, TAU), rz: rnd(0, TAU), wx: rnd(-14, 14), wy: rnd(-14, 14), wz: rnd(-8, 8), size: 1, color: '#888', burn: 0, hits: 0, rest: false, age: 0, ttl: Infinity, ...o, P };
    this.parts.push(q);
    if (this.parts.length > (this.heavy ? 170 : 70)) { const i = this.parts.findIndex((w) => w.rest || w.quiet); this.parts.splice(Math.max(0, i), 1); }
    return q;
  }
  // throw a part clear of a car. f: how hard; from: where the blow came from
  fling(kind, v, dx, dy, f = 1, o = {}) {
    const c = Math.cos(v.heading), s = Math.sin(v.heading), x = v.x + c * dx - s * dy, y = v.y + s * dx + c * dy, l = Math.hypot(dx, dy) || 1, ox = (c * dx - s * dy) / l, oy = (s * dx + c * dy) / l, sp = rnd(0.7, 1.5) * 2.4 * f, cv = (v.speed || 0) * 0.035;
    return this.part(kind, x, y, (v.z || 0) + 0.24, { vx: ox * sp + c * cv + rnd(-0.7, 0.7) * f, vy: oy * sp + s * cv + rnd(-0.7, 0.7) * f, vz: rnd(2.6, 5) * Math.sqrt(f), color: v.color, ...o });
  }
  // the whole car comes apart, and the shell goes up in the air
  blowApart(v, model) {
    const L = v.len, W = v.wid, big = v.kind !== 'cycle', wheel = v.kind === 'cycle' ? 'bikewheel' : ['van', 'pickup'].includes(v.style) ? 'bigwheel' : 'wheel';
    for (const t of v.tires || []) { const fx = t.pos[0] === 'F' ? 0.31 : t.pos[0] === 'B' ? -0.31 : 0, sd = t.pos.includes('L') ? -0.5 : t.pos.includes('R') ? 0.5 : 0; this.fling(wheel, v, fx * L, sd * W, rnd(1.1, 2), { burn: Math.random() < 0.6 ? rnd(2, 5) : 0, vz: rnd(4, 9) }); }
    if (big) { for (const s of [-1, 1]) this.fling('door', v, 0, s * W * 0.5, 1.7, { burn: rnd(0, 2) }); this.fling('bonnet', v, L * 0.35, 0, 1.5, { vz: rnd(7, 10), burn: 2 }); this.fling('boot', v, -L * 0.4, 0, 1.5, { vz: rnd(5, 8) }); this.fling('roof', v, 0.02, 0.01, 0.9, { vz: rnd(8, 11) }); this.fling('bumper', v, L * 0.5, 0, 1.8); this.fling('bumper', v, -L * 0.5, 0, 1.6); this.fling('seat', v, 0, 0.05, 1, { burn: 4, vz: rnd(6, 9) }); this.fling('axle', v, -0.3 * L, 0.05, 1.3); this.fling('exhaust', v, -0.35 * L, 0.08, 1.4); }
    this.fling('engine', v, L * 0.3, 0.02, 1.2, { burn: 6, vz: rnd(6, 9) });
    for (const w of v.weapons || []) this.fling(gunPart(w), v, w.side === 'B' ? -0.4 * L : w.side === 'F' ? 0.4 * L : 0, w.side === 'L' ? -0.3 : w.side === 'R' ? 0.3 : 0.02, rnd(1, 1.7), { vz: rnd(5, 9) });
    if (v.turret) this.fling('turret', v, 0.02, 0.02, 0.8, { vz: 11, burn: 3 });
    for (let i = 0; i < (this.heavy ? 18 : 6); i++) this.fling(pick(['shard', 'shard', 'panel']), v, rnd(-0.4, 0.4) * L, rnd(-0.5, 0.5) * W, rnd(0.8, 2.2), { size: rnd(0.7, 1.5), burn: Math.random() < 0.3 ? 1.5 : 0 });
    if (big && model) this.part('hulk', v.x, v.y, (v.z || 0) + 0.12, { model, vx: Math.cos(v.heading) * (v.speed || 0) * 0.02 + rnd(-0.6, 0.6), vy: Math.sin(v.heading) * (v.speed || 0) * 0.02 + rnd(-0.6, 0.6), vz: rnd(7.4, 9), rx: 0, ry: 0, rz: v.heading, wx: rnd(4, 7) * pick([-1, 1]), wy: rnd(-3, 3), wz: rnd(-2, 2), burn: 9, color: '#333' });
  }
  // a killed car: the shell stays, but most of what was bolted to it does not
  rip(v) {
    const L = v.len, W = v.wid, cyc = v.kind === 'cycle', wheel = cyc ? 'bikewheel' : ['van', 'pickup'].includes(v.style) ? 'bigwheel' : 'wheel';
    for (const s of cyc ? [1] : [-1, 1]) this.fling(wheel, v, s * 0.31 * L, s * 0.5 * W, rnd(1.3, 2.2), { burn: rnd(2, 5), vz: rnd(5, 8.5) });
    this.fling('engine', v, 0.3 * L, 0.03, 1.1, { burn: 5, vz: rnd(6, 9) }); if (!cyc) { this.fling('bonnet', v, 0.35 * L, 0, 1.3, { vz: rnd(8, 11), burn: 1.5 }); for (const s of [-1, 1]) this.fling('door', v, 0, s * 0.5 * W, 1.6, { vz: rnd(3, 7) }); this.fling('bumper', v, 0.5 * L, 0, 1.7); this.fling('boot', v, -0.4 * L, 0, 1.4, { vz: rnd(4, 8) }); this.fling('seat', v, 0, 0.03, 1, { burn: 4, vz: rnd(5, 8) }); }
    const w = (v.weapons || [])[0]; if (w) this.fling(gunPart(w), v, 0.35 * L, 0.05, 1.3, { vz: rnd(6, 9) });
    for (let i = 0; i < (this.heavy ? 14 : 5); i++) this.fling(pick(['shard', 'panel', 'shard', 'exhaust']), v, rnd(-0.4, 0.4) * L, rnd(-0.5, 0.5) * W, rnd(0.8, 2), { size: rnd(0.7, 1.4), burn: Math.random() < 0.3 ? 1.5 : 0 });
  }
  // knock a few bits off without killing the car
  shed(v, side, n = 1, f = 1) {
    const at = { F: [0.45, 0], B: [-0.45, 0], L: [0, -0.5], R: [0, 0.5], T: [0, 0.02], U: [0, 0.02] }[side] || [0, 0.02];
    const kinds = { F: ['bumper', 'panel', 'bonnet'], B: ['bumper', 'boot', 'exhaust'], L: ['door', 'panel'], R: ['door', 'panel'], T: ['roof', 'panel'], U: ['exhaust', 'axle'] }[side] || ['panel'];
    for (let i = 0; i < n; i++) this.fling(i < kinds.length && v.kind !== 'cycle' ? kinds[i] : 'shard', v, at[0] * v.len + rnd(-0.1, 0.1), at[1] * v.wid + rnd(-0.08, 0.08), f * rnd(0.8, 1.3), { size: v.kind === 'cycle' ? 0.6 : 1 });
  }
  movePart(q, dt) {
    q.age += dt; if (q.age > q.ttl) return false;
    if (q.burn > 0) { q.burn -= dt; if (Math.random() < dt * (q.rest ? 7 : 26)) { this.fire(q.x, q.y, 1, q.kind === 'hulk' ? 0.34 : 0.15, q.z); if (Math.random() < 0.6) this.smoke(q.x, q.y, 1, 'rgba(45,40,42,0.6)', q.kind === 'hulk' ? 0.34 : 0.14, 0, 0, q.z + 0.05); } }
    if (q.rest) return true;
    const P = q.P, r = P.r * q.size;
    if (q.roll) { // a loose wheel bowling along on its own
      const sp = Math.hypot(q.vx, q.vy); q.vx *= Math.exp(-0.32 * dt); q.vy *= Math.exp(-0.32 * dt); q.turn = (q.turn || rnd(-0.5, 0.5)); const c = Math.cos(q.turn * dt), s = Math.sin(q.turn * dt), vx = q.vx * c - q.vy * s; q.vy = q.vx * s + q.vy * c; q.vx = vx;
      q.rz = Math.atan2(q.vy, q.vx); q.spin = (q.spin || 0) - sp / r * dt; q.vz -= G * dt; q.z += q.vz * dt;
      if (sp < 0.45) { q.roll = false; q.fall = true; }
    } else if (q.fall) { q.rx += (Math.PI / 2 - q.rx) * Math.min(1, dt * 7); q.z = Math.max(0.04, r * Math.cos(q.rx)); if (Math.PI / 2 - q.rx < 0.03) { q.rx = Math.PI / 2; q.rest = true; } return true; }
    else { q.vz -= G * dt; q.z += q.vz * dt; const air = Math.exp(-0.18 * dt); q.vx *= air; q.vy *= air; q.rx += q.wx * dt; q.ry += q.wy * dt; q.rz += q.wz * dt; }
    let nx = q.x + q.vx * dt, ny = q.y + q.vy * dt;
    const hit = this.solid(nx, ny, q.z);
    if (hit) { // bounce off whichever face it met
      const bx = this.solid(nx, q.y, q.z), by = this.solid(q.x, ny, q.z); if (bx || !by) q.vx *= -0.55; if (by || !bx) q.vy *= -0.55; nx = q.x; ny = q.y;
      if (Math.hypot(q.vx, q.vy) > 0.8) { this.sparks(q.x, q.y, P.heavy ? 8 : 4, '#ffd27a', 2.4, q.z); this.sound('clank', q.x, q.y, P.heavy ? 1 : 0.5); } q.wz = rnd(-10, 10);
    }
    q.x = nx; q.y = ny;
    const fl = this.floor(q.x, q.y); if (fl == null && q.z < 0.05) { this.splash(q.x, q.y, P.heavy ? 1.3 : 0.6); return false; }
    const low = (fl || 0) + r;
    if (q.z <= low && q.vz < 0) {
      const v = -q.vz; q.z = low;
      if (q.roll && v < 0.9) { q.vz = 0; return true; }
      q.hits++;
      if (!q.quiet && v > 1) { this.sparks(q.x, q.y, Math.min(16, v * (P.heavy ? 3.2 : 1.4)), '#ffcf80', 1.5 + v * 0.4, low); if (v > 2.2) this.smoke(q.x, q.y, P.heavy ? 5 : 2, 'rgba(150,130,105,0.5)', 0.16, 0, 0, 0.04); this.sound(P.heavy ? 'thud' : 'clank', q.x, q.y, Math.min(1, v / 7)); }
      if (q.kind === 'hulk') { // the shell lands, bounces, then its fuel tank goes
        this.shakeBy(0.12 * v); this.fire(q.x, q.y, 10, 0.4);
        if (q.hits >= 2) { this.explosion(q.x, q.y, 0.85, false); this.sound('boom', q.x, q.y, 0.9); for (let i = 0; i < 12; i++) this.part(pick(['panel', 'shard', 'shard', 'axle', 'exhaust']), q.x, q.y, 0.25, { vx: rnd(-4, 4), vy: rnd(-4, 4), vz: rnd(3, 8), color: '#4a4644', burn: rnd(0, 3), size: rnd(0.8, 1.5) }); return false; }
      }
      const grip = q.roll ? 0.94 : 0.8; q.vz = v * P.e * rnd(0.85, 1.1); q.vx *= grip; q.vy *= grip; q.wx = q.wx * 0.6 + rnd(-5, 5) * Math.min(1, v / 4); q.wy = q.wy * 0.6 + rnd(-5, 5) * Math.min(1, v / 4); q.wz *= 0.7;
      const sp = Math.hypot(q.vx, q.vy);
      if (P.wheel && !q.roll && (sp > 1 || q.hits > 1)) { if (sp < 1.2) { const a = rnd(0, TAU); q.vx += Math.cos(a) * 1.4; q.vy += Math.sin(a) * 1.4; } q.roll = true; q.rx = 0; q.ry = 0; q.spin = 0; }
      else if (!q.roll && q.vz < 0.75) { // settle flat
        q.vz = 0; q.rx = Math.round(q.rx / Math.PI) * Math.PI; q.ry = Math.round(q.ry / Math.PI) * Math.PI; q.wx = q.wy = q.wz = 0; q.vx *= 0.4; q.vy *= 0.4; if (Math.hypot(q.vx, q.vy) < 0.5) q.rest = true;
      }
    } else if (q.vz === 0 && q.z <= low + 0.001) { q.z = low; q.vx *= Math.exp(-5 * dt); q.vy *= Math.exp(-5 * dt); if (!q.roll && Math.hypot(q.vx, q.vy) < 0.1) q.rest = true; }
    return true;
  }

  shakeBy(v) { this.shake = Math.min(2.8, this.shake + v); }
  flash(color, a) { this.flashColor = color; this.flashA = Math.max(this.flashA, a); }
  slowmo(factor, seconds) { this.slow = factor; this.slowUntil = this.real + seconds; }

  // scale: how fast the world is running, so sparks and wheels hang in the air during slow motion
  update(dt, scale = 1) {
    this.real += dt; if (this.real > this.slowUntil) this.slow = 0;
    this.shake *= Math.pow(0.03, dt); if (this.shake < 0.003) this.shake = 0;
    this.flashA = Math.max(0, this.flashA - dt * 3.2); this.chroma = Math.max(0, this.chroma - dt * 2.2); this.zoomPunch = Math.max(0, this.zoomPunch - dt * 1.8);
    dt *= scale; this.time += dt;
    if (this.queue.length) { const due = this.queue.filter((q) => q.t <= this.time); if (due.length) { this.queue = this.queue.filter((q) => q.t > this.time); for (const q of due) q.fn(); } }
    for (let i = this.p.length - 1; i >= 0; i--) {
      const q = this.p[i]; q.life -= dt;
      if (q.life <= 0) { this.p[i] = this.p[this.p.length - 1]; this.p.pop(); continue; }
      const dr = q.drag ? Math.exp(-q.drag * dt) : 1; q.vx *= dr; q.vy *= dr; q.x += q.vx * dt; q.y += q.vy * dt;
      if (q.grav) q.vz -= q.grav * dt; else q.vz *= dr;
      q.z += q.vz * dt; if (q.z < 0) { q.z = 0; q.vz = q.bounce ? -q.vz * q.bounce : 0; q.vx *= 0.7; q.vy *= 0.7; }
      if (q.vr) q.rot += q.vr * dt; if (q.grow) q.size += q.grow * dt;
    }
    for (const l of this.lights) l.life -= dt; if (this.lights.length) this.lights = this.lights.filter((l) => l.life > 0);
    for (let i = this.parts.length - 1; i >= 0; i--) { const q = this.parts[i]; if (!this.movePart(q, Math.min(dt, 0.034))) { const j = this.parts.indexOf(q); if (j >= 0) this.parts.splice(j, 1); } }
    for (let i = this.bullets.length - 1; i >= 0; i--) { const b = this.bullets[i]; const s = Math.min(b.v * dt, b.len - b.d); b.d += s; b.x += Math.cos(b.a) * s; b.y += Math.sin(b.a) * s; b.z = Math.max(0.03, b.z + b.vz * dt); if (b.d >= b.len - 1e-3) { this.bullets.splice(i, 1); b.end(b); } }
    for (let i = this.texts.length - 1; i >= 0; i--) { const t = this.texts[i]; t.life -= dt; t.z += t.vz * dt; if (t.life <= 0) this.texts.splice(i, 1); }
    for (let i = this.beams.length - 1; i >= 0; i--) { const b = this.beams[i]; b.life -= dt; if (b.life <= 0) this.beams.splice(i, 1); }
    for (let i = this.rings.length - 1; i >= 0; i--) { const r = this.rings[i]; r.life -= dt; r.r = r.maxR * (1 - (r.life / r.max) ** 2); if (r.life <= 0) this.rings.splice(i, 1); }
    for (let i = this.rockets.length - 1; i >= 0; i--) {
      const r = this.rockets[i]; r.t += dt; const f = Math.min(1, r.t / r.dur), e = f * f * 0.5 + f * 0.5, w = Math.sin(r.t * 22 + r.wob) * 0.05 * (1 - f), px = r.x, py = r.y, pz = r.z;
      r.x = r.x1 + (r.x2 - r.x1) * e - Math.sin(r.a) * w; r.y = r.y1 + (r.y2 - r.y1) * e + Math.cos(r.a) * w; r.z = 0.28 + Math.sin(f * Math.PI) * r.lift; r.pitch = Math.atan2(r.z - pz, Math.hypot(r.x - px, r.y - py) || 0.01);
      const n = Math.max(1, Math.round(Math.hypot(r.x - px, r.y - py) / 0.18)); for (let k = 0; k < n; k++) { const g = k / n; this.add({ t: 'smoke', x: px + (r.x - px) * g, y: py + (r.y - py) * g, z: pz + (r.z - pz) * g, vx: rnd(-0.1, 0.1), vy: rnd(-0.1, 0.1), vz: 0.1, life: rnd(0.5, 1.1), max: 1.1, size: 0.09, color: 'rgba(215,210,200,0.7)', drag: 1, grow: 0.22, spin: rnd(0, TAU) }); }
      this.fire(r.x - Math.cos(r.a) * 0.18, r.y - Math.sin(r.a) * 0.18, 1, 0.13, r.z); this.light(r.x, r.y, r.z, 2.6, [2.4, 1.3, 0.4], 0.05);
      if (f >= 1) { this.rockets.splice(i, 1); if (r.onHit) r.onHit(r); }
    }
  }

  // the flat view, for machines with no WebGL: ctx already carries the camera transform, height just lifts things
  draw(ctx) {
    const Y = (q) => q.y - (q.z || 0) * 0.7;
    ctx.save();
    for (const r of this.rings) { ctx.globalAlpha = Math.max(0, r.life / r.max); ctx.strokeStyle = r.color; ctx.lineWidth = r.width; ctx.beginPath(); ctx.arc(r.x, r.y, r.r, 0, TAU); ctx.stroke(); }
    ctx.globalAlpha = 1;
    for (const q of this.parts) { ctx.save(); ctx.translate(q.x, Y(q)); ctx.rotate(q.rz); ctx.fillStyle = q.P.wheel ? '#111' : q.color; if (q.P.wheel) { ctx.beginPath(); ctx.ellipse(0, 0, 0.1, 0.06, 0, 0, TAU); ctx.fill(); } else { const l = q.kind === 'hulk' ? 0.45 : q.P.heavy ? 0.1 : 0.12 * q.size, w = Math.max(0.03, l * Math.abs(Math.cos(q.rx)) * 0.6); ctx.fillRect(-l, -w, l * 2, w * 2); } ctx.restore(); }
    for (const q of this.p) {
      const f = q.life / q.max; ctx.globalAlpha = Math.min(1, f * 1.4);
      if (q.t === 'spark') { ctx.strokeStyle = q.color; ctx.lineWidth = q.size; ctx.beginPath(); ctx.moveTo(q.x, Y(q)); ctx.lineTo(q.x - q.vx * 0.04, Y(q) - q.vy * 0.04 + q.vz * 0.03); ctx.stroke(); }
      else if (q.t === 'smoke') { ctx.globalAlpha = f * 0.8; ctx.fillStyle = q.color; ctx.beginPath(); ctx.arc(q.x, Y(q), q.size, 0, TAU); ctx.fill(); }
      else if (q.t === 'debris') { ctx.fillStyle = q.color; ctx.save(); ctx.translate(q.x, Y(q)); ctx.rotate(q.rot); ctx.fillRect(-q.size, -q.size * 0.5, q.size * 2, q.size); ctx.restore(); }
      else { const g = ctx.createRadialGradient(q.x, Y(q), 0, q.x, Y(q), q.size); if (q.t === 'fire') { g.addColorStop(0, 'rgba(255,245,200,1)'); g.addColorStop(0.4, f > 0.5 ? 'rgba(255,170,40,0.9)' : 'rgba(255,80,20,0.7)'); g.addColorStop(1, 'rgba(120,20,0,0)'); } else { g.addColorStop(0, q.color); g.addColorStop(1, 'rgba(255,200,100,0)'); } ctx.fillStyle = g; ctx.beginPath(); ctx.arc(q.x, Y(q), q.size, 0, TAU); ctx.fill(); }
    }
    ctx.lineCap = 'round';
    for (const b of this.beams) { const f = b.life / b.max; for (const [w, c, a] of [[4, b.color, 0.4], [1, b.color, 1], [0.35, '#fff', 1]]) { ctx.globalAlpha = f * a; ctx.strokeStyle = c; ctx.lineWidth = b.width * w; ctx.beginPath(); ctx.moveTo(b.x1, b.y1); ctx.lineTo(b.x2, b.y2); ctx.stroke(); } }
    ctx.globalAlpha = 1;
    for (const b of this.bullets) { ctx.strokeStyle = b.color; ctx.lineWidth = b.big ? 0.09 : 0.04; ctx.beginPath(); ctx.moveTo(b.x, b.y); ctx.lineTo(b.x - Math.cos(b.a) * 0.5, b.y - Math.sin(b.a) * 0.5); ctx.stroke(); }
    for (const r of this.rockets) { ctx.save(); ctx.translate(r.x, Y(r)); ctx.rotate(r.a); ctx.fillStyle = '#ddd'; ctx.fillRect(-0.12, -0.04, 0.24, 0.08); ctx.restore(); }
    for (const t of this.texts) { ctx.globalAlpha = Math.min(1, t.life / t.max * 2); ctx.font = `bold ${t.size}px Impact, sans-serif`; ctx.textAlign = 'center'; ctx.lineWidth = t.size * 0.12; ctx.strokeStyle = '#000'; ctx.fillStyle = t.color; ctx.strokeText(t.text, t.x, Y(t)); ctx.fillText(t.text, t.x, Y(t)); }
    ctx.restore();
  }
}
export function gunPart(w) { return w.type === 'rocket' ? 'rocketpod' : w.type === 'laser' ? 'laser' : ['AC', 'ATG', 'RR'].includes(w.w) ? 'cannon' : 'gun'; }
