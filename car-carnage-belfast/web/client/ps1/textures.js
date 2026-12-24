// Car Carnage: Belfast Edition - the texture page. Everything the 3D view wears is painted here at start-up
// into one 512x512 sheet of 64-pixel tiles, the way a PS1 game packed its VRAM.

const SIZE = 512, T = 64, PER = SIZE / T;
function rngOf(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

const TAU = Math.PI * 2;
let R = rngOf(1);
const fill = (c, col) => { c.fillStyle = col; c.fillRect(0, 0, T, T); };
const grain = (c, n, a, dark = '#000', light = '#fff', s = 2) => { for (let i = 0; i < n; i++) { c.globalAlpha = a * R(); c.fillStyle = R() < 0.5 ? dark : light; c.fillRect((R() * T) | 0, (R() * T) | 0, 1 + ((R() * s) | 0), 1 + ((R() * s) | 0)); } c.globalAlpha = 1; };
const streaks = (c, n, col, a) => { c.fillStyle = col; for (let i = 0; i < n; i++) { c.globalAlpha = a * R(); const x = (R() * T) | 0, y = (R() * T * 0.6) | 0; c.fillRect(x, y, 1 + ((R() * 2) | 0), (R() * 30 + 4) | 0); } c.globalAlpha = 1; };
const rect = (c, x, y, w, h, col) => { c.fillStyle = col; c.fillRect(x, y, w, h); };
const bricks = (c, base, dark, light) => { fill(c, dark); for (let y = 0; y < T; y += 4) for (let x = (y / 4) % 2 ? -4 : 0; x < T; x += 8) { const k = R(); c.fillStyle = k < 0.2 ? light : k < 0.35 ? dark : base; c.fillRect(x, y, 7, 3); } };
const blob = (c, x, y, r, stops) => { const g = c.createRadialGradient(x, y, 0, x, y, r); for (const [o, col] of stops) g.addColorStop(o, col); c.fillStyle = g; c.fillRect(0, 0, T, T); };
// hard-edged alpha: PS1 textures had one transparent colour, not a smooth channel
const quantA = (c, steps) => { const d = c.getImageData(0, 0, T, T); for (let i = 3; i < d.data.length; i += 4) d.data[i] = Math.round(d.data[i] / 255 * steps) / steps * 255; c.putImageData(d, 0, 0); };
const window_ = (c, x, y, w, h, lit) => { rect(c, x - 1, y - 1, w + 2, h + 2, '#2a2622'); rect(c, x, y, w, h, lit ? '#ffb84a' : '#14181e'); if (!lit) { c.globalAlpha = 0.35; rect(c, x, y, w / 2, h / 3, '#8fa6b8'); c.globalAlpha = 1; } rect(c, x + w / 2 - 0.5, y, 1, h, '#2a2622'); rect(c, x, y + h / 2 - 0.5, w, 1, '#2a2622'); };

const PAINT = {
  plain: (c) => { fill(c, '#fff'); },
  grit: (c) => { fill(c, '#c8c8c8'); grain(c, 500, 0.35); },
  concrete: (c) => { fill(c, '#8a8a86'); grain(c, 500, 0.25); streaks(c, 12, '#2a2a26', 0.5); rect(c, 0, 0, T, 1, '#5a5a56'); rect(c, 0, 0, 1, T, '#5a5a56'); },
  brick: (c) => { bricks(c, '#8a4a38', '#5a3028', '#a86450'); grain(c, 260, 0.3); streaks(c, 8, '#1a1210', 0.6); },
  brickwin: (c) => { bricks(c, '#8a4a38', '#5a3028', '#a86450'); window_(c, 10, 14, 16, 26, false); window_(c, 38, 14, 16, 26, R() < 0.5); rect(c, 8, 41, 20, 3, '#b0a898'); rect(c, 36, 41, 20, 3, '#b0a898'); grain(c, 200, 0.3); streaks(c, 8, '#1a1210', 0.6); },
  terrace: (c) => { bricks(c, '#93503c', '#603228', '#b06a54'); rect(c, 6, 22, 18, 42, '#1f4a3a'); rect(c, 9, 26, 12, 14, '#173629'); rect(c, 9, 44, 12, 14, '#173629'); rect(c, 20, 42, 2, 3, '#ffd02f'); rect(c, 4, 18, 22, 4, '#c8bfae'); window_(c, 34, 24, 22, 22, true); rect(c, 32, 47, 26, 3, '#c8bfae'); c.globalAlpha = 0.9; rect(c, 34, 30, 22, 5, '#7a5a38'); c.globalAlpha = 1; grain(c, 200, 0.3); },
  shop: (c) => { fill(c, '#5e5146'); rect(c, 0, 0, T, 14, '#25476a'); c.fillStyle = '#ffe9a8'; for (let x = 6; x < 56; x += 5) c.fillRect(x, 4, 3 + R() * 2, 6); rect(c, 4, 18, 36, 38, '#121820'); c.globalAlpha = 0.7; for (let i = 0; i < 4; i++) rect(c, 4, 22 + i * 9, 36, 5, '#7d5c3a'); c.globalAlpha = 1; rect(c, 44, 18, 16, 46, '#3a2a22'); rect(c, 46, 22, 12, 16, '#141a20'); grain(c, 300, 0.35); streaks(c, 10, '#111', 0.5); },
  tower: (c) => { fill(c, '#6b7480'); for (let y = 4; y < T; y += 16) for (let x = 3; x < T; x += 12) rect(c, x, y, 9, 10, R() < 0.16 ? '#ffc35c' : R() < 0.3 ? '#0c0f13' : '#22303c'); grain(c, 260, 0.3); streaks(c, 10, '#15181c', 0.6); },
  slate: (c) => { fill(c, '#3c4048'); for (let y = 0; y < T; y += 6) { rect(c, 0, y, T, 1, '#24272d'); for (let x = (y / 6) % 2 ? 0 : 4; x < T; x += 8) rect(c, x, y, 1, 6, '#24272d'); } grain(c, 260, 0.3); for (let i = 0; i < 4; i++) rect(c, (R() * 56) | 0, ((R() * 10) | 0) * 6, 8, 6, '#15171a'); },
  stone: (c) => { fill(c, '#8e8672'); for (let y = 0; y < T; y += 10) { rect(c, 0, y, T, 1, '#5a5444'); for (let x = (y / 10) % 2 ? 8 : 0; x < T; x += 16) rect(c, x, y, 1, 10, '#5a5444'); } grain(c, 420, 0.3); streaks(c, 8, '#2a261c', 0.5); },
  stonewin: (c) => { PAINT.stone(c); rect(c, 14, 10, 14, 40, '#d2c9b0'); rect(c, 38, 10, 14, 40, '#d2c9b0'); rect(c, 16, 13, 10, 35, '#10151b'); rect(c, 40, 13, 10, 35, '#10151b'); rect(c, 16, 30, 10, 2, '#d2c9b0'); rect(c, 40, 30, 10, 2, '#d2c9b0'); rect(c, 0, 60, T, 4, '#b5ac94'); },
  corrug: (c) => { for (let x = 0; x < T; x += 4) { rect(c, x, 0, 2, T, '#7a828a'); rect(c, x + 2, 0, 1, T, '#596068'); rect(c, x + 3, 0, 1, T, '#3e444b'); } streaks(c, 26, '#7a3a18', 0.85); grain(c, 200, 0.25); rect(c, 0, 31, T, 1, '#2a2e33'); },
  peace: (c) => { for (let x = 0; x < T; x += 6) { rect(c, x, 0, 4, T, '#5f7060'); rect(c, x + 4, 0, 2, T, '#3c483e'); } streaks(c, 20, '#6a3418', 0.8); const cols = ['#e8e0c8', '#d8402a', '#3a8ad8', '#f0b820']; for (let i = 0; i < 3; i++) { c.strokeStyle = cols[(R() * 4) | 0]; c.lineWidth = 3; c.beginPath(); let x = 4 + R() * 20, y = 22 + R() * 26; c.moveTo(x, y); for (let k = 0; k < 5; k++) { x += 4 + R() * 7; y += (R() - 0.5) * 22; c.lineTo(x, y); } c.stroke(); } grain(c, 220, 0.3); },
  mesh: (c) => { c.clearRect(0, 0, T, T); c.fillStyle = '#7d858c'; for (let i = 0; i < T; i += 8) { c.fillRect(i, 0, 2, T); c.fillRect(0, i, T, 2); } rect(c, 0, 0, T, 3, '#4a5056'); rect(c, 0, 0, 3, T, '#4a5056'); },
  gantry: (c) => { fill(c, '#e0a800'); grain(c, 200, 0.25); rect(c, 0, 0, T, 6, '#ffcf2a'); rect(c, 0, 58, T, 6, '#a87c00'); c.strokeStyle = '#8a6400'; c.lineWidth = 5; c.beginPath(); c.moveTo(0, 6); c.lineTo(T, 58); c.moveTo(T, 6); c.lineTo(0, 58); c.stroke(); streaks(c, 12, '#5a3000', 0.6); },
  gantrysign: (c) => { fill(c, '#f0b800'); grain(c, 160, 0.2); c.fillStyle = '#101010'; c.font = 'bold 25px Arial, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillText('H&W', T / 2, T / 2 + 1); streaks(c, 10, '#5a3000', 0.5); },
  shard: (c) => { fill(c, '#a9b8c6'); for (let y = 0; y < T; y += 8) for (let x = (y / 8) % 2 ? -8 : 0; x < T; x += 16) { const k = R(); c.fillStyle = k < 0.3 ? '#8597a6' : k < 0.6 ? '#c9d6e0' : '#a9b8c6'; c.beginPath(); c.moveTo(x, y); c.lineTo(x + 15, y); c.lineTo(x + 7, y + 7); c.fill(); } grain(c, 160, 0.2); streaks(c, 8, '#3a2a1a', 0.5); },
  copper: (c) => { fill(c, '#5f9a82'); for (let x = 0; x < T; x += 8) rect(c, x, 0, 1, T, '#3a6a58'); grain(c, 300, 0.3); streaks(c, 14, '#24483c', 0.7); },
  column: (c) => { fill(c, '#d5cdb8'); for (let x = 0; x < T; x += 16) { rect(c, x, 8, 10, 50, '#ece5d2'); rect(c, x + 8, 8, 3, 50, '#a89f88'); rect(c, x + 11, 8, 5, 50, '#2c2a26'); } rect(c, 0, 0, T, 8, '#e4dcc6'); rect(c, 0, 7, T, 1, '#8f8772'); rect(c, 0, 58, T, 6, '#bdb49c'); grain(c, 240, 0.22); streaks(c, 8, '#3a342a', 0.5); },
  rust: (c) => { fill(c, '#6a3a22'); grain(c, 600, 0.5, '#2a1208', '#b0683a', 3); streaks(c, 16, '#1c0c06', 0.7); },
  charred: (c) => { fill(c, '#2c2826'); grain(c, 600, 0.6, '#0a0808', '#6a4a38', 3); for (let i = 0; i < 6; i++) rect(c, (R() * 60) | 0, (R() * 60) | 0, 3, 2, '#7a3412'); },
  tree: (c) => { c.clearRect(0, 0, T, T); c.strokeStyle = '#3a2a1c'; const br = (x, y, a, l, w) => { if (l < 4) return; const x2 = x + Math.cos(a) * l, y2 = y + Math.sin(a) * l; c.lineWidth = w; c.beginPath(); c.moveTo(x, y); c.lineTo(x2, y2); c.stroke(); br(x2, y2, a - 0.45 - R() * 0.3, l * 0.72, w * 0.65); br(x2, y2, a + 0.45 + R() * 0.3, l * 0.68, w * 0.65); }; br(32, 64, -Math.PI / 2, 20, 6); for (let i = 0; i < 40; i++) { const a = R() * TAU, d = R() * 24; rect(c, 32 + Math.cos(a) * d, 22 + Math.sin(a) * d * 0.8, 3, 2, R() < 0.5 ? '#6a4a1c' : '#4f4a20'); } quantA(c, 1); },
  gorse: (c) => { c.clearRect(0, 0, T, T); for (let i = 0; i < 340; i++) { const a = R() * TAU, d = Math.sqrt(R()) * 28, x = 32 + Math.cos(a) * d, y = 42 + Math.sin(a) * d * 0.7; if (y > 63) continue; rect(c, x | 0, y | 0, 3, 3, R() < 0.22 ? '#e8c832' : R() < 0.5 ? '#3c4a22' : '#566a2c'); } },
  fish: (c) => { fill(c, '#3a7cc4'); for (let y = 0; y < T; y += 8) for (let x = 0; x < T; x += 8) { rect(c, x, y, 7, 7, ['#5aa0e0', '#2c66a8', '#86c0ee', '#e8e4d4'][(R() * 4) | 0]); } },
  clock: (c) => { PAINT.stone(c); c.fillStyle = '#efe6c8'; c.beginPath(); c.arc(32, 32, 24, 0, TAU); c.fill(); c.strokeStyle = '#1a1612'; c.lineWidth = 3; c.stroke(); for (let i = 0; i < 12; i++) { const a = i * TAU / 12; rect(c, 31 + Math.cos(a) * 19, 31 + Math.sin(a) * 19, 3, 3, '#1a1612'); } c.lineWidth = 4; c.beginPath(); c.moveTo(32, 32); c.lineTo(32, 16); c.moveTo(32, 32); c.lineTo(44, 38); c.stroke(); },
  barrier: (c) => { fill(c, '#d8d2c4'); for (let x = -8; x < T; x += 32) { c.fillStyle = '#c8281e'; c.beginPath(); c.moveTo(x, T); c.lineTo(x + 16, 0); c.lineTo(x + 32, 0); c.lineTo(x + 16, T); c.fill(); } grain(c, 300, 0.35); streaks(c, 10, '#1a1612', 0.5); },
  ramp: (c) => { fill(c, '#4a4640'); for (let k = -1; k < 3; k++) { c.fillStyle = '#f0c020'; c.beginPath(); const x = k * 26; c.moveTo(x, 0); c.lineTo(x + 13, 0); c.lineTo(x + 33, 32); c.lineTo(x + 13, 64); c.lineTo(x, 64); c.lineTo(x + 20, 32); c.fill(); } grain(c, 400, 0.4); },
  rock: (c) => { fill(c, '#77705f'); grain(c, 700, 0.4, '#2a261e', '#aaa28c', 4); },
  cliff: (c) => { fill(c, '#57513f'); for (let i = 0; i < 26; i++) rect(c, (R() * T) | 0, (R() * T) | 0, 2 + R() * 3, 10 + R() * 24, R() < 0.5 ? '#3a3528' : '#746c56'); grain(c, 400, 0.35); },
  tyre: (c) => { c.clearRect(0, 0, T, T); c.fillStyle = '#17171a'; c.beginPath(); c.arc(32, 32, 31, 0, TAU); c.fill(); c.fillStyle = '#2c2c31'; c.beginPath(); c.arc(32, 32, 26, 0, TAU); c.fill(); c.fillStyle = '#8c8f96'; c.beginPath(); c.arc(32, 32, 17, 0, TAU); c.fill(); c.fillStyle = '#3a3c42'; for (let i = 0; i < 5; i++) { const a = i * TAU / 5; c.beginPath(); c.arc(32 + Math.cos(a) * 10, 32 + Math.sin(a) * 10, 4.5, 0, TAU); c.fill(); } c.fillStyle = '#c9ccd2'; c.beginPath(); c.arc(32, 32, 4, 0, TAU); c.fill(); quantA(c, 1); },
  tread: (c) => { fill(c, '#1c1c20'); for (let y = 0; y < T; y += 8) { rect(c, 0, y, 28, 4, '#33333a'); rect(c, 36, y + 4, 28, 4, '#33333a'); } },
  // car skin is painted in greys and takes the driver's colour from the vertices
  carside: (c) => { fill(c, '#c9c9c9'); rect(c, 0, 0, T, 6, '#f4f4f4'); rect(c, 0, 48, T, 16, '#8c8c8c'); rect(c, 0, 27, T, 2, '#9a9a9a'); for (const x of [22, 42]) rect(c, x, 6, 1, 42, '#5a5a5a'); rect(c, 25, 20, 5, 2, '#4a4a4a'); for (let x = 3; x < T; x += 8) rect(c, x, 44, 2, 2, '#6a6a6a'); grain(c, 180, 0.22); streaks(c, 10, '#4a2a18', 0.7); },
  cartop: (c) => { fill(c, '#d6d6d6'); rect(c, 0, 26, T, 12, '#ffffff'); rect(c, 0, 25, T, 1, '#8a8a8a'); rect(c, 0, 38, T, 1, '#8a8a8a'); rect(c, 0, 0, T, 2, '#9a9a9a'); rect(c, 0, 62, T, 2, '#9a9a9a'); for (let x = 6; x < T; x += 12) { rect(c, x, 5, 2, 2, '#6a6a6a'); rect(c, x, 57, 2, 2, '#6a6a6a'); } grain(c, 180, 0.2); },
  carfront: (c) => { fill(c, '#a8a8a8'); rect(c, 14, 16, 36, 22, '#17181b'); for (let y = 18; y < 38; y += 4) rect(c, 16, y, 32, 1, '#5a5c62'); rect(c, 2, 16, 11, 13, '#fff6c8'); rect(c, 51, 16, 11, 13, '#fff6c8'); rect(c, 0, 42, T, 12, '#55585e'); rect(c, 22, 43, 20, 9, '#f2c230'); rect(c, 0, 54, T, 10, '#1c1c1e'); grain(c, 120, 0.2); },
  carrear: (c) => { fill(c, '#a8a8a8'); rect(c, 0, 14, 13, 12, '#ff2a1a'); rect(c, 51, 14, 13, 12, '#ff2a1a'); rect(c, 20, 26, 24, 10, '#f2c230'); rect(c, 0, 42, T, 12, '#55585e'); rect(c, 0, 54, T, 10, '#1c1c1e'); rect(c, 10, 52, 7, 6, '#0a0a0a'); rect(c, 47, 52, 7, 6, '#0a0a0a'); grain(c, 120, 0.2); },
  glass: (c) => { fill(c, '#1b2733'); c.fillStyle = '#6f8ca4'; c.beginPath(); c.moveTo(10, 64); c.lineTo(34, 0); c.lineTo(46, 0); c.lineTo(22, 64); c.fill(); c.fillStyle = '#45627a'; c.beginPath(); c.moveTo(28, 64); c.lineTo(52, 0); c.lineTo(56, 0); c.lineTo(32, 64); c.fill(); for (let x = 0; x < T; x += 12) rect(c, x, 0, 2, T, '#30353b'); rect(c, 0, 0, T, 3, '#30353b'); rect(c, 0, 61, T, 3, '#30353b'); },
  under: (c) => { fill(c, '#3a3a3c'); rect(c, 0, 28, T, 8, '#6a5a4a'); rect(c, 10, 0, 5, T, '#19191b'); rect(c, 48, 0, 5, T, '#19191b'); rect(c, 20, 10, 20, 14, '#55555a'); grain(c, 400, 0.4); },
  engine: (c) => { fill(c, '#55585e'); for (let x = 4; x < 60; x += 14) { rect(c, x, 6, 10, 22, '#8a8e96'); rect(c, x + 2, 8, 6, 4, '#c23a1e'); rect(c, x, 34, 10, 4, '#24262a'); } rect(c, 0, 44, T, 8, '#2c2e33'); rect(c, 8, 54, 48, 6, '#b08a3a'); grain(c, 260, 0.4); },
  gun: (c) => { fill(c, '#6c7078'); rect(c, 0, 0, T, 12, '#a4a8b0'); rect(c, 0, 46, T, 18, '#3a3d43'); for (let x = 6; x < T; x += 10) rect(c, x, 20, 4, 18, '#26282c'); grain(c, 160, 0.3); },
  hazard: (c) => { fill(c, '#1a1a1a'); for (let x = -16; x < T; x += 22) { c.fillStyle = '#ffb000'; c.beginPath(); c.moveTo(x, T); c.lineTo(x + 32, 0); c.lineTo(x + 43, 0); c.lineTo(x + 11, T); c.fill(); } grain(c, 200, 0.3); },
  wood: (c) => { fill(c, '#7a5836'); for (let y = 0; y < T; y += 8) rect(c, 0, y, T, 1, '#3c2a18'); for (let i = 0; i < 30; i++) rect(c, (R() * 50) | 0, (R() * T) | 0, 10, 1, '#5a3e24'); grain(c, 180, 0.3); },
  apron: (c) => { fill(c, '#39342c'); grain(c, 900, 0.4, '#15120e', '#6a5f4e', 5); },
  container: (c) => { for (let x = 0; x < T; x += 6) { rect(c, x, 0, 4, T, '#b4482a'); rect(c, x + 4, 0, 2, T, '#74290f'); } rect(c, 0, 0, T, 4, '#5a1e0a'); rect(c, 0, 60, T, 4, '#5a1e0a'); rect(c, 12, 22, 38, 14, '#d8c8a8'); c.fillStyle = '#74290f'; for (let x = 15; x < 46; x += 6) c.fillRect(x, 26, 4, 6); streaks(c, 16, '#2a1006', 0.7); },
  bus: (c) => { fill(c, '#7a2f86'); rect(c, 0, 8, T, 24, '#12161b'); for (let x = 0; x < T; x += 13) rect(c, x, 8, 2, 24, '#5b2164'); rect(c, 0, 36, T, 3, '#d8d0c0'); rect(c, 0, 54, T, 10, '#1a1a1c'); grain(c, 400, 0.5, '#0a0808', '#8a5a3a', 4); streaks(c, 22, '#160a06', 0.8); },
  mural: (c) => { fill(c, '#d8d0bc'); rect(c, 4, 4, 56, 56, '#2a6a9a'); rect(c, 4, 40, 56, 20, '#4a7a3a'); c.fillStyle = '#f2c230'; c.beginPath(); c.arc(46, 18, 8, 0, TAU); c.fill(); rect(c, 12, 26, 18, 16, '#d8402a'); c.fillStyle = '#f0ead8'; c.beginPath(); c.arc(21, 20, 6, 0, TAU); c.fill(); rect(c, 34, 34, 20, 5, '#1a1612'); rect(c, 36, 28, 14, 6, '#1a1612'); grain(c, 300, 0.35); streaks(c, 12, '#2a2018', 0.5); },
  // effects
  smoke: (c) => { c.clearRect(0, 0, T, T); for (let i = 0; i < 9; i++) { const a = R() * TAU, d = R() * 13; const x = 32 + Math.cos(a) * d, y = 32 + Math.sin(a) * d, r = 12 + R() * 6; const g = c.createRadialGradient(x - 4, y - 5, 0, x, y, r); g.addColorStop(0, 'rgba(255,255,255,0.8)'); g.addColorStop(0.6, 'rgba(190,190,190,0.6)'); g.addColorStop(1, 'rgba(120,120,120,0)'); c.fillStyle = g; c.fillRect(0, 0, T, T); } quantA(c, 5); },
  fire0: (c) => { c.clearRect(0, 0, T, T); blob(c, 32, 32, 30, [[0, '#fff'], [0.5, '#fff6c0'], [0.75, 'rgba(255,200,60,0.9)'], [1, 'rgba(255,120,0,0)']]); quantA(c, 4); },
  fire1: (c) => { c.clearRect(0, 0, T, T); for (let i = 0; i < 9; i++) { const a = R() * TAU, d = R() * 13; blob(c, 32 + Math.cos(a) * d, 32 + Math.sin(a) * d, 13 + R() * 6, [[0, 'rgba(255,250,190,0.95)'], [0.45, 'rgba(255,180,40,0.85)'], [1, 'rgba(240,70,0,0)']]); } quantA(c, 4); },
  fire2: (c) => { c.clearRect(0, 0, T, T); for (let i = 0; i < 9; i++) { const a = R() * TAU, d = 4 + R() * 14; blob(c, 32 + Math.cos(a) * d, 32 + Math.sin(a) * d, 10 + R() * 6, [[0, 'rgba(255,170,50,0.9)'], [0.5, 'rgba(225,70,10,0.75)'], [1, 'rgba(120,20,0,0)']]); } quantA(c, 4); },
  fire3: (c) => { c.clearRect(0, 0, T, T); for (let i = 0; i < 8; i++) { const a = R() * TAU, d = 6 + R() * 15; blob(c, 32 + Math.cos(a) * d, 32 + Math.sin(a) * d, 9 + R() * 5, [[0, 'rgba(200,60,20,0.8)'], [0.6, 'rgba(90,20,8,0.6)'], [1, 'rgba(40,10,5,0)']]); } quantA(c, 4); },
  glow: (c) => { c.clearRect(0, 0, T, T); blob(c, 32, 32, 32, [[0, 'rgba(255,255,255,1)'], [0.3, 'rgba(255,255,255,0.55)'], [1, 'rgba(255,255,255,0)']]); },
  ring: (c) => { c.clearRect(0, 0, T, T); blob(c, 32, 32, 32, [[0, 'rgba(255,255,255,0)'], [0.66, 'rgba(255,255,255,0)'], [0.86, 'rgba(255,255,255,1)'], [1, 'rgba(255,255,255,0)']]); quantA(c, 5); },
  shadow: (c) => { c.clearRect(0, 0, T, T); c.fillStyle = '#000'; c.fillRect(4, 4, 56, 56); c.clearRect(4, 4, 4, 4); c.clearRect(56, 4, 4, 4); c.clearRect(4, 56, 4, 4); c.clearRect(56, 56, 4, 4); },
  disc: (c) => { c.clearRect(0, 0, T, T); c.fillStyle = '#fff'; c.beginPath(); c.arc(32, 32, 31, 0, TAU); c.fill(); quantA(c, 1); },
  water: (c) => { fill(c, '#1d4a52'); for (let i = 0; i < 40; i++) { const y = (R() * T) | 0; rect(c, (R() * T) | 0, y, 6 + R() * 16, 1, R() < 0.35 ? '#7fd8a0' : '#2f6a70'); } grain(c, 200, 0.2); },
  arrow: (c) => { c.clearRect(0, 0, T, T); c.fillStyle = '#fff'; c.beginPath(); c.moveTo(60, 32); c.lineTo(8, 60); c.lineTo(22, 32); c.lineTo(8, 4); c.fill(); quantA(c, 1); },
};
const NAMES = Object.keys(PAINT);
if (NAMES.length > PER * PER) throw new Error('texture page is full');

// tile rectangle in the sheet, pulled in half a texel so neighbours never bleed
export const TILE = {};
NAMES.forEach((n, i) => { const x = (i % PER) * T, y = ((i / PER) | 0) * T, h = 0.5; TILE[n] = [(x + h) / SIZE, (y + h) / SIZE, (x + T - h) / SIZE, (y + T - h) / SIZE]; });
export function sub(name, u0, v0, u1, v1) { const t = TILE[name], w = t[2] - t[0], h = t[3] - t[1]; return [t[0] + w * u0, t[1] + h * v0, t[0] + w * u1, t[1] + h * v1]; }

export function paintSheet() {
  const s = document.createElement('canvas'); s.width = s.height = SIZE; const sc = s.getContext('2d');
  const t = document.createElement('canvas'); t.width = t.height = T; const c = t.getContext('2d', { willReadFrequently: true });
  NAMES.forEach((n, i) => { R = rngOf(i * 7919 + 41); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = 1; c.clearRect(0, 0, T, T); c.save(); PAINT[n](c); c.restore(); sc.drawImage(t, (i % PER) * T, ((i / PER) | 0) * T); });
  return s;
}

// The horizon: dusk over post-nuclear Belfast, wrapped once round the arena.
export function paintSky(theme) {
  const W = 1024, H = 256, s = document.createElement('canvas'); s.width = W; s.height = H; const c = s.getContext('2d'); R = rngOf(theme.length * 977 + 5);
  const g = c.createLinearGradient(0, 0, 0, H); g.addColorStop(0, '#241c2e'); g.addColorStop(0.35, '#5a3038'); g.addColorStop(0.62, '#b8542a'); g.addColorStop(0.8, '#f0983c'); g.addColorStop(1, '#c97838'); c.fillStyle = g; c.fillRect(0, 0, W, H);
  // banked cloud, flat bands of colour like a dithered backdrop
  for (let i = 0; i < 90; i++) { const x = R() * W, y = 20 + R() * 130, w = 50 + R() * 170, h = 4 + R() * 12; c.globalAlpha = 0.16 + R() * 0.2; c.fillStyle = y < 80 ? '#1a1420' : R() < 0.5 ? '#3a1c22' : '#ffb060'; for (const o of [0, W, -W]) { c.beginPath(); c.ellipse(x + o, y, w, h, 0, 0, TAU); c.fill(); } }
  c.globalAlpha = 1;
  // a smudged sun low in the west
  blobAt(c, 210, 190, 90, 'rgba(255,220,140,0.9)'); c.fillStyle = '#fff0c0'; c.beginPath(); c.arc(210, 190, 17, 0, TAU); c.fill();
  // Cave Hill with Napoleon's Nose, then the Castlereagh hills all the way round
  const hill = (col, base, f) => { c.fillStyle = col; c.beginPath(); c.moveTo(0, H); for (let x = 0; x <= W; x += 4) c.lineTo(x, base - f(x / W * TAU, x)); c.lineTo(W, H); c.fill(); };
  hill('#84452f', 214, (a) => 16 + 9 * Math.sin(a * 2 + 1) + 6 * Math.sin(a * 5));
  c.fillStyle = '#6a3a2c'; c.beginPath(); c.moveTo(430, H); c.lineTo(455, 200); c.lineTo(510, 168); c.lineTo(548, 150); c.lineTo(572, 146); c.lineTo(580, 154); c.lineTo(586, 153); c.lineTo(592, 168); c.lineTo(600, 172); c.lineTo(640, 196); c.lineTo(700, 214); c.lineTo(720, H); c.fill();
  hill('#5a3228', 226, (a) => 8 + 5 * Math.sin(a * 3) + 3 * Math.sin(a * 9 + 2));
  // broken skyline
  c.fillStyle = '#4a2a24';
  for (let x = 0; x < W;) { const w = 8 + R() * 26, h = 10 + R() * R() * 44; c.beginPath(); c.moveTo(x, H); c.lineTo(x, 232 - h); c.lineTo(x + w * 0.4, 232 - h - R() * 8); c.lineTo(x + w * 0.6, 232 - h + R() * 10); c.lineTo(x + w, 232 - h); c.lineTo(x + w, H); c.fill(); if (R() < 0.35) { c.fillStyle = '#ffb040'; for (let k = 0; k < 4; k++) c.fillRect((x + 2 + R() * (w - 5)) | 0, (236 - h + R() * h * 0.7) | 0, 2, 2); c.fillStyle = '#4a2a24'; } x += w + R() * 6; }
  // shipyard gantries and columns of smoke
  c.strokeStyle = '#4a2a24'; c.lineWidth = 4; for (const x of [830, 905]) { c.beginPath(); c.moveTo(x, 236); c.lineTo(x, 176); c.lineTo(x + 46, 176); c.lineTo(x + 46, 236); c.stroke(); }
  for (const x of [80, 350, 700, 960]) for (let i = 0; i < 22; i++) { c.globalAlpha = 0.16; c.fillStyle = '#120c10'; c.beginPath(); c.arc(x + i * 2.6 + Math.sin(i) * 4, 220 - i * 8, 6 + i * 0.9, 0, TAU); c.fill(); }
  c.globalAlpha = 1; c.fillStyle = '#7a4228'; c.fillRect(0, 244, W, 12);
  return s;
}
function blobAt(c, x, y, r, col) { const g = c.createRadialGradient(x, y, 0, x, y, r); g.addColorStop(0, col); g.addColorStop(1, 'rgba(255,160,60,0)'); c.fillStyle = g; c.fillRect(x - r, y - r, r * 2, r * 2); }
