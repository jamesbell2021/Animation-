// Renders the itch.io art from the game itself with Playwright and Chromium:
//   node launch/make_art.mjs            cover, banner and one 1280x720 shot per arena, into launch/out/
//   node launch/make_art.mjs clip       also launch/out/replay.mp4, a whole end-of-match film (needs ffmpeg)
// The page runs on a stepped clock, so every frame is drawn in full however slow this machine is.
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { spawn, execFileSync } from 'node:child_process';
const __dirname = path.dirname(fileURLToPath(import.meta.url));
let chromium;
try { ({ chromium } = await import('playwright')); } catch { ({ chromium } = await import('/opt/node-tools/node_modules/playwright/index.mjs')); }
const OUT = path.join(__dirname, 'out'); fs.mkdirSync(OUT, { recursive: true });
const PORT = 8098;
const server = spawn(process.execPath, [path.join(__dirname, '..', 'server.js'), String(PORT)], { stdio: 'ignore' });
await new Promise((r) => setTimeout(r, 800));
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });

async function stage(w, h) {
  const page = await browser.newPage({ viewport: { width: w, height: h } });
  await page.addInitScript(() => { let t = 1000; const q = []; performance.now = () => t; window.requestAnimationFrame = (f) => { q.push(f); return q.length; }; window.step = (sec, fps = 30) => { for (let i = 0, n = Math.max(1, Math.round(sec * fps)); i < n; i++) { t += 1000 / fps; for (const f of q.splice(0)) f(t); } }; });
  await page.goto(`http://localhost:${PORT}/`); await page.waitForTimeout(500); await page.evaluate(() => step(0.05));
  return page;
}
// bots play a whole match out in the engine, then its film opens
const film = (page, mapId, seed) => page.evaluate(async ([mapId, seed]) => {
  const E = await import('/shared/engine.js'), A = await import('/shared/ai.js'), D = await import('/shared/data.js'), copy = (o) => JSON.parse(JSON.stringify(o)), map = ccb.getMap(mapId);
  if (ccb.app.attract) { ccb.app.attract.close(); ccb.app.attract = null; } ccb.renderer.attract = false; for (const e of document.querySelectorAll('.screen')) e.classList.add('hidden');
  const names = ['Big Sadie', 'Wee Davy', 'Mad Dog McCann', 'The Doc', 'Sammy Sparks', 'Rab the Rocket', 'Aggie', 'Lagan Lil'];
  const players = names.map((name, i) => { const d = D.STOCK[(i * 3) % D.STOCK.length]; return { id: 'p' + i, name, color: D.PLAYER_COLORS[i], bot: true, skill: 0, def: { ...d, color: D.PLAYER_COLORS[i] } }; });
  const st = E.createMatch(map, players, { ...D.DEFAULT_OPTIONS, startSpeed: 30 }, seed), start = copy(st.vehicles.map(E.vehicleSummary)), history = [];
  while (!st.over) { const o = {}; for (const v of st.vehicles) if (v.status === 'alive') o[v.owner.id] = A.botOrders(st, map, v, seed + st.turn); const tl = E.resolveTurn(st, o, map); history.push(copy({ turn: tl.turn, timeline: tl, vehicles: st.vehicles.map(E.vehicleSummary), counters: st.counters, walls: st.walls.map((w) => ({ id: w.id, dp: w.dp, breached: w.breached })) })); }
  ccb.renderer.setMap(map); ccb.cinematic.start(history, start, players, st.standings, () => {}); const f = ccb.cinematic.film;
  return { duration: f.duration, beats: f.shots.filter((s) => s.beat).map((s) => ({ t: s.beat.t, w: s.beat.w, type: s.beat.type })) };
}, [mapId, seed]);
// photograph the film a moment after each big hit and keep the busiest frame
async function best(page, file, mapId, seed, delay = 0.38) {
  const f = await film(page, mapId, seed); let t = 0, top = -1;
  for (const b of f.beats.filter((q) => q.w >= 5 && q.t > 2.8).slice(0, 7)) { const at = b.t + delay; if (at <= t) continue; await page.evaluate((s) => step(s), at - t); t = at; const n = await page.evaluate(() => { const p = ccb.fx.p, big = p.filter((q) => q.t === 'fire').length, parts = ccb.fx.parts.filter((q) => !q.rest && !q.quiet).length; return Math.min(big, 90) + parts * 3; }); if (n > top) { top = n; await page.screenshot({ path: path.join(OUT, file) }); } }
  console.log(file, 'score', top);
}

const only = process.argv[2];
if (only !== 'clip-only') {
  for (const [id, seed] of [['titanic', 39], ['cityhall', 33], ['lagan', 7], ['peaceline', 7], ['cavehill', 8], ['stormont', 37], ['gaol', 7]]) { const page = await stage(1280, 720); await page.addStyleTag({ content: '#cinematic { display: none !important; } #toast { display: none; }' }); await best(page, `shot_${id}.png`, id, seed); await page.close(); }
  for (const [w, h, file, id, seed, logo, css] of [[630, 500, 'cover_630x500.png', 'peaceline', 7, 112, 'top: 18px; left: 0; right: 0; text-align: center;'], [1920, 480, 'banner_1920x480.png', 'peaceline', 7, 150, 'top: 90px; left: 60px;']]) {
    const page = await stage(w, h); await page.addStyleTag({ content: `#cinematic { display: none !important; } #art { position: fixed; z-index: 9; ${css} } #art .logo { font-size: ${logo}px; } #art .sub { font-size: ${logo * 0.36}px; letter-spacing: 8px; }` });
    await page.evaluate(() => { const d = document.createElement('div'); d.id = 'art'; d.innerHTML = '<h1 class="logo"><span>CAR</span> <span class="red">CARNAGE</span></h1><div class="sub">BELFAST EDITION</div>'; document.body.append(d); }); await best(page, file, id, seed); await page.close();
  }
}
if (only === 'clip' || only === 'clip-only') {
  const W = 1280, H = 720, page = await stage(W, H), tmp = fs.mkdtempSync('/tmp/clip-'); await page.addStyleTag({ content: '#btn-cine-skip { display: none !important; }' });
  const f = await film(page, process.argv[3] || 'stormont', +(process.argv[4] || 37)), len = Math.min(f.duration, +(process.argv[5] || 1e9)), n = Math.floor(len * 30);
  for (let i = 0; i < n; i++) { await page.evaluate(() => step(1 / 30)); await page.screenshot({ path: path.join(tmp, String(i).padStart(5, '0') + '.jpg'), type: 'jpeg', quality: 92 }); }
  const src = ['-y', '-loglevel', 'error', '-framerate', '30', '-i', path.join(tmp, '%05d.jpg')];
  execFileSync('ffmpeg', [...src, '-c:v', 'libx264', '-vf', 'scale=960:540:flags=area', '-crf', '27', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', path.join(OUT, 'replay.mp4')]);
  fs.rmSync(tmp, { recursive: true }); console.log('replay.mp4', len.toFixed(1) + 's');
}
await browser.close(); server.kill(); console.log('written to', OUT);
