// Car Carnage: Belfast Edition - plays the film of the match (built in film.js) from the first second to the
// last without a break. Anyone can skip it.

import { buildFilm } from './film.js';

export class Cinematic {
  constructor(renderer, fx, audio, ui) { this.r = renderer; this.fx = fx; this.audio = audio; this.ui = ui; this.active = false; }
  start(history, startVehicles, players, standings, onDone) {
    const r = this.r; this.onDone = onDone; this.vehicles = startVehicles;
    this.film = buildFilm(history, startVehicles, r.map, { standings });
    this.active = true; r.cinematic = true; r.camMode = 'cine'; r.attract = false; this.shot = -1; this.said = 0; this.captionTimer = 0;
    // wind the arena back to how it was at the start
    this.fx.clear(); r.breached = new Set(); r.counters = []; for (const w of r.walls) w.dp = w.maxDp; if (r.vis) r.vis.clear();
    if (r.mctx) { r.mctx.clearRect(0, 0, 1e4, 1e4); r.marksDirty = true; }
    this.ui.show(true); this.ui.caption(''); this.ui.title(r.map.name.toUpperCase());
    this.titleTimer = 2.6;
    r.playFilm(this.film, startVehicles, history, { cinematic: true, director: false, onDone: () => this.finish() });
    this.aim(0);
  }
  skip() { if (this.active) this.finish(); }
  finish() {
    this.active = false; const r = this.r; r.cinematic = false; r.pose = null; r.stopPlayback(); this.ui.show(false); this.ui.title(''); this.ui.caption(''); this.ui.tag('', '');
    r.camMode = 'overview'; r.fitMap(true); this.fx.clear();
    if (this.onDone) this.onDone();
  }
  aim(t) {
    const p = this.film.poseAt(t), r = this.r;
    if (r.is3D) r.pose = p; else { r.camTarget.x = p.look[0]; r.camTarget.y = p.look[1]; r.camTarget.zoom = Math.max(r.minZoom(), Math.min(r.W, r.H) / 13); }
    if (p.index !== this.shot) { this.shot = p.index; const v = this.vehicles.find((q) => q.id === p.shot.id); this.ui.tag(v ? v.owner.name.toUpperCase() : '', v ? v.color : '#fff'); }
  }
  update(dt) {
    if (!this.active || !this.r.playback) return;
    const t = this.r.playback.time; this.aim(t);
    const cap = this.film.captions; while (this.said < cap.length && cap[this.said].t <= t) { this.ui.caption(cap[this.said].text, cap[this.said].final); this.captionTimer = cap[this.said].final ? 99 : 2.4; this.said++; }
    if (this.titleTimer > 0) { this.titleTimer -= dt; if (this.titleTimer <= 0) this.ui.title(''); }
    if (this.captionTimer > 0) { this.captionTimer -= dt; if (this.captionTimer <= 0) this.ui.caption(''); }
  }
}
