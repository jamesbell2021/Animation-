// Car Carnage: Belfast Edition - the PS1-style rasteriser. A tiny WebGL2 layer that brings back what the
// 1995 hardware did to 3D: a low-resolution framebuffer, vertices snapped to whole pixels (the wobble),
// affine texture mapping (the swim), per-vertex light and fog, and 15-bit colour with an ordered dither.

export const STRIDE = 9; // x y z  u v  r g b a

const VS = `#version 300 es
precision highp float;
layout(location=0) in vec3 aP; layout(location=1) in vec2 aT; layout(location=2) in vec4 aC;
uniform mat4 uM; uniform vec2 uRes; uniform float uBias, uAffine, uZ, uSnap, uLit;
uniform vec3 uFog; // near, far, strength
uniform vec4 uL[4]; uniform vec3 uLC[4];
out vec3 vT; out vec4 vC; out float vF;
void main() {
  vec3 w = vec3(aP.xy, aP.z * uZ);
  vec4 p = uM * vec4(w, 1.0);
  if (uSnap > 0.0 && p.w > 0.08) { vec2 g = uRes * 0.5 / uSnap; p.xy = floor(p.xy / p.w * g + 0.5) / g * p.w; }
  // affine mapping: cancel the perspective divide on the texture coordinates
  float q = mix(1.0, max(p.w, 0.25), uAffine);
  vT = vec3(aT * q, q);
  vec3 lit = vec3(0.0);
  for (int i = 0; i < 4; i++) { float d = distance(w, uL[i].xyz); float a = max(0.0, 1.0 - d / max(0.01, uL[i].w)); lit += uLC[i] * a * a; }
  lit *= uLit; vC = vec4(aC.rgb * (1.0 + lit) + lit * 0.12, aC.a);
  vF = clamp((p.w - uFog.x) / (uFog.y - uFog.x), 0.0, 1.0) * uFog.z;
  p.z -= uBias * p.w;
  gl_Position = p;
}`;
const FS = `#version 300 es
precision highp float;
in vec3 vT; in vec4 vC; in float vF; out vec4 o;
uniform sampler2D uTex, uMarks; uniform vec3 uFogC; uniform float uUseMarks, uStipple, uCut, uFlat;
const float B[16] = float[16](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
void main() {
  vec2 uv = vT.xy / vT.z;
  vec4 t = texture(uTex, uv);
  if (t.a < uCut) discard;
  if (uStipple < 1.0) { ivec2 i = ivec2(gl_FragCoord.xy) & 3; if ((B[i.y * 4 + i.x] + 0.5) / 16.0 > uStipple) discard; }
  if (uUseMarks > 0.5) { vec4 m = texture(uMarks, uv); t.rgb = mix(t.rgb, m.rgb / max(m.a, 0.01), m.a); }
  vec3 c = mix(t.rgb * vC.rgb, vC.rgb, uFlat);
  o = vec4(mix(c, uFogC, vF), t.a * vC.a);
}`;
const PVS = `#version 300 es
precision highp float; layout(location=0) in vec2 aP; out vec2 vU; void main() { vU = aP * 0.5 + 0.5; gl_Position = vec4(aP, 0.0, 1.0); }`;
const PFS = `#version 300 es
precision highp float; in vec2 vU; out vec4 o;
uniform sampler2D uTex; uniform vec4 uFlash; uniform float uVig, uDither, uSplit; uniform vec2 uRes;
const float B[16] = float[16](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
void main() {
  vec3 c = texture(uTex, vU).rgb;
  if (uSplit > 0.0) { float d = floor(uSplit) / uRes.x; c.r = texture(uTex, vU + vec2(d, 0.0)).r; c.b = texture(uTex, vU - vec2(d, 0.0)).b; }
  vec2 q = vU - 0.5; c *= 1.0 - uVig * smoothstep(0.25, 0.85, length(q) * 1.25);
  // over-bright light keeps its colour: orange stays orange, and only the very core burns white
  float m = max(c.r, max(c.g, c.b)); if (m > 1.0) c = mix(c / m, vec3(1.0, 0.97, 0.88), smoothstep(1.8, 6.0, m) * 0.85);
  c = mix(c, uFlash.rgb, uFlash.a);
  c = pow(c, vec3(0.94)) * 1.06;
  ivec2 i = ivec2(gl_FragCoord.xy) & 3;
  c = floor(c * 31.0 + mix(0.5, (B[i.y * 4 + i.x] + 0.5) / 16.0, uDither)) / 31.0;
  o = vec4(clamp(c, 0.0, 1.0), 1.0);
}`;

export class Batch {
  constructor(floats = 1 << 16) { this.a = new Float32Array(floats); this.n = 0; }
  clear() { this.n = 0; }
  room(k) { if (this.n + k > this.a.length) { const b = new Float32Array(Math.max(this.a.length * 2, this.n + k)); b.set(this.a.subarray(0, this.n)); this.a = b; } }
  v(x, y, z, u, v, r, g, b, a) { const A = this.a; let n = this.n; A[n++] = x; A[n++] = y; A[n++] = z; A[n++] = u; A[n++] = v; A[n++] = r; A[n++] = g; A[n++] = b; A[n++] = a; this.n = n; }
  get count() { return this.n / STRIDE; }
  // corners a b c d in order round the quad; uv = [u0, v0, u1, v1] mapped a=(u0,v0) b=(u1,v0) c=(u1,v1) d=(u0,v1)
  quad(a, b, c, d, uv, col) {
    this.room(54); const [u0, v0, u1, v1] = uv, [r, g, bl, al] = col;
    this.v(a[0], a[1], a[2], u0, v0, r, g, bl, al); this.v(b[0], b[1], b[2], u1, v0, r, g, bl, al); this.v(c[0], c[1], c[2], u1, v1, r, g, bl, al);
    this.v(a[0], a[1], a[2], u0, v0, r, g, bl, al); this.v(c[0], c[1], c[2], u1, v1, r, g, bl, al); this.v(d[0], d[1], d[2], u0, v1, r, g, bl, al);
  }
}

export class PS1 {
  constructor() {
    this.canvas = document.createElement('canvas');
    const gl = this.gl = this.canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' });
    if (!gl) throw new Error('no webgl2');
    this.lost = false;
    this.canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); this.lost = true; });
    this.canvas.addEventListener('webglcontextrestored', () => { this.setup(); this.lost = false; if (this.onRestore) this.onRestore(); });
    this.setup();
  }
  setup() {
    const gl = this.gl;
    const prog = (vs, fs) => {
      const p = gl.createProgram();
      for (const [t, s] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) { const h = gl.createShader(t); gl.shaderSource(h, s); gl.compileShader(h); if (!gl.getShaderParameter(h, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(h)); gl.attachShader(p, h); }
      gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p));
      const u = {}; const n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS) || 0;
      for (let i = 0; i < n; i++) { const name = gl.getActiveUniform(p, i).name.replace('[0]', ''); u[name] = gl.getUniformLocation(p, name); }
      return { p, u };
    };
    this.hdr = !!gl.getExtension('EXT_color_buffer_float') || !!gl.getExtension('EXT_color_buffer_half_float'); // room for a fireball to be brighter than white
    this.main = prog(VS, FS); this.post = prog(PVS, PFS);
    this.dynBuf = gl.createBuffer(); this.dynVao = this.makeVao(this.dynBuf);
    const pb = gl.createBuffer(); this.postVao = gl.createVertexArray(); gl.bindVertexArray(this.postVao); gl.bindBuffer(gl.ARRAY_BUFFER, pb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0); gl.bindVertexArray(null);
    this.white = this.texture(null, [255, 255, 255, 255]);
    this.w = this.h = 0; this.fbo = null;
  }
  makeVao(buf) {
    const gl = this.gl, v = gl.createVertexArray(); gl.bindVertexArray(v); gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    for (const [i, n, o] of [[0, 3, 0], [1, 2, 12], [2, 4, 20]]) { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, STRIDE * 4, o); }
    gl.bindVertexArray(null); return v;
  }
  texture(src, px) {
    const gl = this.gl, t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.NEAREST], [gl.TEXTURE_MAG_FILTER, gl.NEAREST], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    if (src) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, src); else gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(px));
    return t;
  }
  updateTexture(t, src) { const gl = this.gl; gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, src); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); }
  freeTexture(t) { if (t) this.gl.deleteTexture(t); }
  mesh(batch, old) {
    const gl = this.gl; const m = old || { buf: gl.createBuffer(), vao: null, count: 0 };
    if (!m.vao) m.vao = this.makeVao(m.buf);
    gl.bindBuffer(gl.ARRAY_BUFFER, m.buf); gl.bufferData(gl.ARRAY_BUFFER, batch.a.subarray(0, batch.n), gl.STATIC_DRAW); m.count = batch.count; return m;
  }
  resize(w, h) {
    if (w === this.w && h === this.h && this.fbo) return;
    const gl = this.gl; this.w = w; this.h = h; this.canvas.width = w; this.canvas.height = h;
    if (this.fbo) { gl.deleteFramebuffer(this.fbo); gl.deleteTexture(this.colour); gl.deleteRenderbuffer(this.depth); }
    this.colour = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, this.colour); gl.texStorage2D(gl.TEXTURE_2D, 1, this.hdr ? gl.RGBA16F : gl.RGBA8, w, h);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.NEAREST], [gl.TEXTURE_MAG_FILTER, gl.NEAREST], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    this.depth = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, this.depth); gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, w, h);
    this.fbo = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.colour, 0); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, this.depth);
    if (this.hdr && gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) { this.hdr = false; this.w = 0; this.resize(w, h); }
  }
  begin(clear, matrix, fog, fogC, lights = []) {
    const gl = this.gl, u = this.main.u;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo); gl.viewport(0, 0, this.w, this.h); gl.disable(gl.CULL_FACE); gl.enable(gl.DEPTH_TEST); gl.depthMask(true); gl.depthFunc(gl.LEQUAL); gl.disable(gl.BLEND);
    gl.clearColor(clear[0], clear[1], clear[2], 1); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.useProgram(this.main.p); gl.uniformMatrix4fv(u.uM, false, matrix); gl.uniform2f(u.uRes, this.w, this.h);
    gl.uniform1i(u.uTex, 0); gl.uniform1i(u.uMarks, 1); this.fog = fog; this.fogC = fogC;
    const L = new Float32Array(16), C = new Float32Array(12);
    for (let i = 0; i < 4; i++) { const l = lights[i]; if (l) { L.set([l.x, l.y, l.z, l.r], i * 4); C.set(l.c, i * 3); } else L[i * 4 + 3] = 0.01; }
    gl.uniform4fv(u.uL, L); gl.uniform3fv(u.uLC, C);
  }
  // o: tex, marks, blend: null|'alpha'|'add', bias, affine, z, snap, stipple, cut, flat, depth: 'test'|'none'|'behind', fog: false
  draw(m, o) {
    const gl = this.gl, u = this.main.u; let count, vao;
    if (m instanceof Batch) { if (!m.n) return; gl.bindBuffer(gl.ARRAY_BUFFER, this.dynBuf); gl.bufferData(gl.ARRAY_BUFFER, m.a.subarray(0, m.n), gl.STREAM_DRAW); vao = this.dynVao; count = m.count; } else { if (!m || !m.count) return; vao = m.vao; count = m.count; }
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, o.marks || this.white); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, o.tex);
    gl.uniform1f(u.uUseMarks, o.marks ? 1 : 0); gl.uniform1f(u.uBias, o.bias || 0); gl.uniform1f(u.uAffine, o.affine ?? 0.7); gl.uniform1f(u.uZ, o.z ?? 1); gl.uniform1f(u.uSnap, o.snap ?? 1); gl.uniform1f(u.uStipple, o.stipple ?? 1); gl.uniform1f(u.uCut, o.cut ?? 0.5); gl.uniform1f(u.uFlat, o.flat || 0); gl.uniform1f(u.uLit, o.lit ?? 1);
    const f = o.fog === false ? [0, 1, 0] : this.fog; gl.uniform3f(u.uFog, f[0], f[1], f[2]);
    if (o.blend) { gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, o.blend === 'add' ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA); gl.depthMask(false); } else { gl.disable(gl.BLEND); gl.depthMask(o.depth !== 'none' && o.depth !== 'behind'); }
    if (o.blend === 'add') gl.uniform3f(u.uFogC, 0, 0, 0); else gl.uniform3f(u.uFogC, this.fogC[0], this.fogC[1], this.fogC[2]);
    gl.depthFunc(o.depth === 'none' ? gl.ALWAYS : o.depth === 'behind' ? gl.GREATER : gl.LEQUAL);
    gl.bindVertexArray(vao); gl.drawArrays(gl.TRIANGLES, 0, count); gl.bindVertexArray(null);
  }
  end(flash = [0, 0, 0, 0], vig = 0.35, dither = 1, split = 0) {
    const gl = this.gl, u = this.post.u;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, this.w, this.h); gl.disable(gl.DEPTH_TEST); gl.disable(gl.BLEND);
    gl.useProgram(this.post.p); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.colour); gl.uniform1i(u.uTex, 0); gl.uniform4f(u.uFlash, ...flash); gl.uniform1f(u.uVig, vig); gl.uniform1f(u.uDither, dither); gl.uniform1f(u.uSplit, split); gl.uniform2f(u.uRes, this.w, this.h);
    gl.bindVertexArray(this.postVao); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.bindVertexArray(null);
  }
}

// ---------------------------------------------------------------- camera maths
// World space is x east, y south, z up. GL wants a right-handed (x, up, south), so z and y swap here and nowhere else.
const norm = (v) => { const l = Math.hypot(...v) || 1; return v.map((q) => q / l); };
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export function camera(eye, look, fovDeg, aspect, near, far, roll = 0, shiftX = 0, shiftY = 0) {
  const e = [eye[0], eye[2], eye[1]], t = [look[0], look[2], look[1]];
  const f = norm([t[0] - e[0], t[1] - e[1], t[2] - e[2]]);
  let up = Math.abs(f[1]) > 0.999 ? [0, 0, -1] : [0, 1, 0];
  let r = norm(cross(f, up)); let u = cross(r, f);
  if (roll) { const c = Math.cos(roll), s = Math.sin(roll); const r2 = r.map((q, i) => q * c + u[i] * s); u = u.map((q, i) => q * c - r[i] * s); r = r2; }
  const k = 1 / Math.tan(fovDeg * Math.PI / 360), nf = 1 / (near - far);
  // view rows, then the y/z swap folded into the columns
  const V = [[r[0], r[2], r[1], -dot(r, e)], [u[0], u[2], u[1], -dot(u, e)], [-f[0], -f[2], -f[1], dot(f, e)]];
  const m = new Float32Array(16);
  for (let c = 0; c < 4; c++) { m[c * 4] = k / aspect * V[0][c] + shiftX * -V[2][c]; m[c * 4 + 1] = k * V[1][c] + shiftY * -V[2][c]; m[c * 4 + 2] = (far + near) * nf * V[2][c] + (c === 3 ? 2 * far * near * nf : 0); m[c * 4 + 3] = -V[2][c]; }
  return { m, eye: eye.slice(), right: [r[0], r[2], r[1]], up: [u[0], u[2], u[1]], fwd: [f[0], f[2], f[1]], fov: fovDeg, k, aspect, shiftX, shiftY };
}
export function project(cam, x, y, z) {
  const m = cam.m, w = m[3] * x + m[7] * y + m[11] * z + m[15];
  return [(m[0] * x + m[4] * y + m[8] * z + m[12]) / w, (m[1] * x + m[5] * y + m[9] * z + m[13]) / w, w];
}
// where the ray through normalised device coordinates meets the ground
export function unproject(cam, nx, ny, z = 0) {
  const a = (nx - cam.shiftX) * cam.aspect / cam.k, b = (ny - cam.shiftY) / cam.k;
  const d = [0, 1, 2].map((i) => cam.fwd[i] + cam.right[i] * a + cam.up[i] * b);
  if (d[2] > -1e-4) d[2] = -1e-4;
  const t = (z - cam.eye[2]) / d[2];
  return [cam.eye[0] + d[0] * t, cam.eye[1] + d[1] * t];
}
