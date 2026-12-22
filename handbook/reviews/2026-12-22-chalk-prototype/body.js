// The 3D body: one mesh, two shapes (male, female), 22 muscles. Drag to turn, tap a muscle.
const MUSCLES = ['upperChest','chest','lowerChest','lats','upperBack','traps','lowerBack','frontDelts','sideDelts','rearDelts','biceps','triceps','forearms','quads','hamstrings','calves','adductors','glutes','abductors','abs','lowerAbs','obliques'];
const AREAS = {Chest:['upperChest','chest','lowerChest'],Back:['lats','upperBack','traps','lowerBack'],Shoulders:['frontDelts','sideDelts','rearDelts'],Arms:['biceps','triceps','forearms'],Legs:['quads','hamstrings','calves','adductors'],Glutes:['glutes','abductors'],Core:['abs','lowerAbs','obliques']};
const areaOf = m => Object.keys(AREAS).find(a => AREAS[a].includes(m));
const backSide = a => a === 'Back' || a === 'Glutes';

const Mesh = {
  ready: null,
  load() {
    return this.ready ??= fetch('bodies.bin').then(r => { if (!r.ok) throw Error('body ' + r.status); return r.arrayBuffer(); }).then(b => {
      const [nv, nt] = new Uint32Array(b, 0, 2); let o = 8;
      const M = new Uint16Array(b, o, nv * 3); o += nv * 6;
      const F = new Uint16Array(b, o, nv * 3); o += nv * 6;
      const u8 = () => { const a = new Uint8Array(b, o, nv); o += nv; return a; };
      const i1 = u8(), i2 = u8(), label = Int8Array.from(u8()), w1 = u8(), w2 = u8(), groove = u8(), arm = u8(), aoM = u8(), aoF = u8(); o += o % 2;
      const tri = new Uint16Array(b, o, nt * 3);
      const m = Float32Array.from(M, v => v / 65535 * 2.9 - 1), f = Float32Array.from(F, v => v / 65535 * 2.9 - 1);
      const normals = p => { const n = new Float32Array(nv * 3);
        for (let t = 0; t < tri.length; t += 3) { const a = tri[t] * 3, b = tri[t+1] * 3, c = tri[t+2] * 3;
          const ux = p[b]-p[a], uy = p[b+1]-p[a+1], uz = p[b+2]-p[a+2], vx = p[c]-p[a], vy = p[c+1]-p[a+1], vz = p[c+2]-p[a+2];
          const x = uy*vz-uz*vy, y = uz*vx-ux*vz, z = ux*vy-uy*vx;
          for (const i of [a, b, c]) { n[i] += x; n[i+1] += y; n[i+2] += z; } }
        return n; };
      const id = new Uint8Array(nv * 4), mix = new Uint8Array(nv * 4);
      for (let i = 0; i < nv; i++) { id.set([i1[i], i2[i], w1[i], w2[i]], i * 4); mix.set([groove[i], arm[i], aoM[i], aoF[i]], i * 4); }
      return { nv, m, f, nm: normals(m), nf: normals(f), label, id, mix, tri };
    });
  },
};
const VS = `attribute vec3 m,f,nm,nf;attribute vec4 id,mix_;uniform float sex,yaw,asp,cy,ch,lit[23];varying vec3 n,q;varying vec4 v;
void main(){vec3 p=mix(m,f,sex);q=p/mix(1.78,1.68,sex);n=normalize(mix(normalize(nm),normalize(nf),sex));float c=cos(yaw),s=sin(yaw);
p=vec3(c*p.x+s*p.z,p.y,c*p.z-s*p.x);n=vec3(c*n.x+s*n.z,n.y,c*n.z-s*n.x);
v=vec4(id.z*lit[int(id.x*255.+.5)]+id.w*lit[int(id.y*255.+.5)],mix_.x,mix(mix_.z,mix_.w,sex),mix_.y);
float w=1.-p.z*.16;gl_Position=vec4((p.x*2./ch)/asp,(p.y-cy)*2./ch,-p.z*.4,w);}`;
// The clothes are drawn from the height on the body: shorts for both, a sports top on the female body.
const FS = `precision highp float;varying vec3 n,q;varying vec4 v;uniform vec3 clay,ink,rim;uniform float dark,sex;
float band(float x,float a,float b,float e){return smoothstep(a-e,a+e,x)*(1.-smoothstep(b-e,b+e,x));}
void main(){vec3 N=normalize(n);float x=abs(q.x),k=v.x,g=v.y,a=v.z,skin=smoothstep(.35,.65,v.w);
float front=smoothstep(-.01,.01,q.z),neck=mix(.79,.765,front)+x*x*mix(4.,9.,front);
float shorts=band(q.y,.385+x*.12,.572,.0012);
float hole=.071+.036*smoothstep(.805,.742,q.y);
float top=band(q.y,.695,.86,.0012)*(1.-smoothstep(hole-.0012,hole+.0012,x)*step(.742,q.y))*(1.-smoothstep(neck-.0012,neck+.0012,q.y)*(1.-smoothstep(.0508,.0532,x)));
float cloth=max(shorts,top*step(.5,sex))*(1.-skin);
float hem=max(band(q.y,.562,.572,.0008),top*step(.5,sex)*band(q.y,.695,.704,.0008))*(1.-skin);
float key=max(dot(N,normalize(vec3(-.5,.75,.62))),0.),fill=max(dot(N,normalize(vec3(.8,.1,.5))),0.),sky=.5+.5*N.y;
float d=mix(.44,.4,dark)+.6*key+.16*fill+.1*sky;d*=1.-.55*a;d*=1.-.2*g*(1.-cloth*.7);
vec3 base=clay*mix(1.,mix(.72,.6,dark),cloth)*(1.-hem*.18);vec3 c=mix(base,ink,k*(1.-cloth*mix(.22,.5,dark)));
float s=pow(max(dot(N,normalize(vec3(-.35,.55,.95))),0.),28.);
vec3 o=c*d+s*mix(.05,.1,k)*(1.-a)*(1.-cloth*.8);o+=rim*pow(1.-max(N.z,0.),3.)*(1.-a);gl_FragColor=vec4(o,1.);}`;

class Body {
  constructor(host, o = {}) {
    Object.assign(this, { host, yaw: -.45, sex: 0, lit: {}, cy: .9, ch: 1.96, turn: true, spin: 0, onPick: null }, o);
    const c = this.c = document.createElement('canvas');
    c.setAttribute('role', 'img'); c.setAttribute('aria-label', o.label || 'Body map'); host.append(c);
    this.now = { yaw: this.yaw, sex: this.sex, cy: this.cy, ch: this.ch, lit: MUSCLES.map(m => this.lit[m] || 0) };
    this.tint = 0; this.dead = false;
    Mesh.load().then(d => { if (this.dead) return; this.d = d; this.start(); }).catch(() => { host.classList.add('nobody'); });
    if (this.turn) this.drag();
    this.ro = new ResizeObserver(() => { this.size(); this.wake(); }); this.ro.observe(host);
  }
  start() {
    const gl = this.gl = this.c.getContext('webgl', { alpha: true, antialias: true, premultipliedAlpha: true, powerPreference: 'low-power' });
    if (!gl) { this.host.classList.add('nobody'); return; }
    const sh = (t, s) => { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(x)); return x; };
    const p = gl.createProgram(); gl.attachShader(p, sh(gl.VERTEX_SHADER, VS)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, FS)); gl.linkProgram(p); gl.useProgram(p); this.p = p;
    const buf = (n, a, s, t, norm) => { gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, a, gl.STATIC_DRAW); const l = gl.getAttribLocation(p, n); gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, s, t, !!norm, 0, 0); };
    const d = this.d; buf('m', d.m, 3, gl.FLOAT); buf('f', d.f, 3, gl.FLOAT); buf('nm', d.nm, 3, gl.FLOAT); buf('nf', d.nf, 3, gl.FLOAT); buf('id', d.id, 4, gl.UNSIGNED_BYTE, true); buf('mix_', d.mix, 4, gl.UNSIGNED_BYTE, true);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, d.tri, gl.STATIC_DRAW);
    gl.enable(gl.DEPTH_TEST); gl.enable(gl.CULL_FACE); gl.clearColor(0, 0, 0, 0);
    this.u = n => gl.getUniformLocation(p, n); this.size(); this.wake(); this.c.classList.add('in');
  }
  size() { const r = Math.min(2, devicePixelRatio || 1), w = this.host.clientWidth, h = this.host.clientHeight; if (!w || !h) return; if (this.c.width !== Math.round(w*r) || this.c.height !== Math.round(h*r)) { this.c.width = Math.round(w*r); this.c.height = Math.round(h*r); } }
  set(o) { if (o.yaw !== undefined) { let y = o.yaw; const T = 2*Math.PI; y += Math.round((this.now.yaw - y) / T) * T; o = { ...o, yaw: y }; this.v = 0; } Object.assign(this, o); if (matchMedia('(prefers-reduced-motion: reduce)').matches) { Object.assign(this.now, { yaw: this.yaw, sex: this.sex, cy: this.cy, ch: this.ch, lit: MUSCLES.map(m => this.lit[m] || 0) }); } this.wake(); }
  wake() { if (!this.raf && this.gl && !this.dead) this.raf = requestAnimationFrame(t => this.frame(t)); }
  frame(t) {
    this.raf = 0; if (this.dead || !this.gl) return; const n = this.now, dt = Math.min(.05, (t - (this.lt || t)) / 1000 || .016); this.lt = t; let busy = false;
    if (this.v && !this.held) { this.yaw += this.v * dt; this.v *= Math.exp(-dt * 3.2); if (Math.abs(this.v) < .05) this.v = 0; n.yaw = this.yaw; busy = true; }
    const k = 1 - Math.exp(-dt * 9); for (const q of ['yaw', 'sex', 'cy', 'ch']) { const e = this[q] - n[q]; if (Math.abs(e) > .0008) { n[q] += e * (this.held && q === 'yaw' ? 1 : k); busy = true; } else n[q] = this[q]; }
    MUSCLES.forEach((m, i) => { const e = (this.lit[m] || 0) - n.lit[i]; if (Math.abs(e) > .004) { n.lit[i] += e * k; busy = true; } else n.lit[i] = this.lit[m] || 0; });
    this.draw(); if (busy) this.wake(); else this.lt = 0;
  }
  draw() {
    const gl = this.gl, u = this.u, n = this.now, st = getComputedStyle(this.host), rgb = v => { const h = st.getPropertyValue(v).trim(); return [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255); };
    gl.viewport(0, 0, this.c.width, this.c.height); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.uniform1f(u('sex'), n.sex); gl.uniform1f(u('yaw'), n.yaw); gl.uniform1f(u('asp'), this.c.width / this.c.height); gl.uniform1f(u('cy'), n.cy); gl.uniform1f(u('ch'), n.ch);
    gl.uniform1fv(u('lit'), Float32Array.from([...n.lit, 0])); const dark = rgb('--bg')[0] < .5;
    gl.uniform3fv(u('clay'), rgb('--clay')); gl.uniform3fv(u('ink'), rgb('--lit')); gl.uniform3fv(u('rim'), dark ? [.16, .165, .18] : [.05, .05, .055]); gl.uniform1f(u('dark'), dark ? 1 : 0);
    gl.drawElements(gl.TRIANGLES, this.d.tri.length, gl.UNSIGNED_SHORT, 0);
  }
  drag() {
    const c = this.c; let x0, y0, yaw0, lx, lt;
    c.style.touchAction = 'pan-y';
    c.addEventListener('pointerdown', e => { x0 = lx = e.clientX; y0 = e.clientY; yaw0 = this.now.yaw; lt = e.timeStamp; this.v = 0; this.held = 1; this.far = 0; c.setPointerCapture(e.pointerId); });
    c.addEventListener('pointermove', e => { if (!this.held) return; const dx = e.clientX - x0; if (Math.abs(dx) > 5) this.far = 1; if (!this.far) return; this.yaw = yaw0 + dx * .011; const dt = (e.timeStamp - lt) / 1000; if (dt > 0) this.w = .6 * (this.w || 0) + .4 * (e.clientX - lx) * .011 / dt; lx = e.clientX; lt = e.timeStamp; this.wake(); });
    const up = e => { if (!this.held) return; this.held = 0; if (this.far) { this.v = e.timeStamp - lt < 80 ? Math.max(-9, Math.min(9, this.w || 0)) : 0; this.w = 0; this.wake(); } else if (e.type === 'pointerup' && this.onPick) { const m = this.pick(e.clientX, e.clientY); if (m) this.onPick(m); } };
    c.addEventListener('pointerup', up); c.addEventListener('pointercancel', up);
  }
  pick(x, y) {
    if (!this.d) return null; const r = this.c.getBoundingClientRect(), n = this.now, d = this.d, asp = r.width / r.height, X = (x - r.left) / r.width * 2 - 1, Y = 1 - (y - r.top) / r.height * 2, c = Math.cos(n.yaw), s = Math.sin(n.yaw), P = new Float32Array(d.nv * 3);
    for (let i = 0; i < d.nv; i++) { const j = i * 3, a = d.m[j] + (d.f[j] - d.m[j]) * n.sex, b = d.m[j+1] + (d.f[j+1] - d.m[j+1]) * n.sex, e = d.m[j+2] + (d.f[j+2] - d.m[j+2]) * n.sex, z = c * e - s * a, w = 1 - z * .16; P[j] = (c * a + s * e) * 2 / n.ch / asp / w; P[j+1] = (b - n.cy) * 2 / n.ch / w; P[j+2] = z; }
    let best = -9, hit = -1, near = 1e9, nm = -1; const T = d.tri;
    for (let t = 0; t < T.length; t += 3) { const a = T[t]*3, b = T[t+1]*3, e = T[t+2]*3, ar = (P[b]-P[a])*(P[e+1]-P[a+1])-(P[e]-P[a])*(P[b+1]-P[a+1]); if (ar <= 0) continue;
      const u = ((P[b]-X)*(P[e+1]-Y)-(P[e]-X)*(P[b+1]-Y))/ar, v = ((P[e]-X)*(P[a+1]-Y)-(P[a]-X)*(P[e+1]-Y))/ar, w = 1-u-v;
      if (u >= 0 && v >= 0 && w >= 0) { const z = u*P[a+2]+v*P[b+2]+w*P[e+2]; if (z > best) { best = z; hit = d.label[T[t]]; } }
      else { const l = d.label[T[t]]; if (l >= 0) { const q = Math.hypot((P[a]-X)*asp, P[a+1]-Y); if (q < near) { near = q; nm = l; } } } }
    return hit >= 0 ? MUSCLES[hit] : best > -9 && near < .06 ? MUSCLES[nm] : null;
  }
  stop() { this.dead = true; cancelAnimationFrame(this.raf); this.ro.disconnect(); this.gl?.getExtension('WEBGL_lose_context')?.loseContext(); this.c.remove(); }
}
