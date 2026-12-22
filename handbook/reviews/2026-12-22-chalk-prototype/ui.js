// The shell: state, motion, tabs, pages, sheets, dials, rolling numbers, and the dinner plate.
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const still = matchMedia('(prefers-reduced-motion: reduce)'), EASE = 'cubic-bezier(.2,.8,.2,1)', SPRING = 'cubic-bezier(.22,1.2,.36,1)';
const app = $('#app'), stage = $('#stage');
const move = (el, kf, o = {}) => { if (!el || still.matches) return Promise.resolve(); const a = el.animate(kf, { duration: 420, easing: EASE, fill: 'both', ...o }); return a.finished.then(() => a.cancel(), () => {}); };
const buzz = p => { try { navigator.vibrate?.(p); } catch {} };
const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/* ---------- state ---------- */
const fresh = () => ({ onboarded: false, look: 'auto', sample: true, goal: 'bodybuilding', level: 'intermediate', weekdays: [1, 2, 4, 5], focus: [], bar: 20, off: {}, showKcal: true, voice: true, count: true, auto: true, health: true, ai: false, wifi: true, p: { sex: 'm', body: 'm', age: 27, h: 178, w: 78, food: 'gain', diet: 'eggetarian', activity: 'moderate' }, added: [], live: null });
let S = fresh();
const KEY = 'reparc-chalk-1';
try { const v = JSON.parse(localStorage.getItem(KEY) || 'null'); if (v?.p) S = { ...S, ...v, p: { ...S.p, ...v.p } }; } catch {}
if (window.claude?.hot?.data?.p) S = { ...S, ...window.claude.hot.data };
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(S)); } catch {} };
window.claude?.hot?.snapshot?.(() => S);
let H = [], F = {}, B = { W: [], P: [] }, PLAN = [];
/** Rebuilds the plan and the sample records for the person now set up. */
function rebuild() {
  PLAN = buildPlan(S); H = S.sample ? sampleHistory(S) : []; F = S.sample ? sampleFood(S) : {}; B = S.sample ? sampleBody(S) : { W: S.p.w ? [[+TODAY, S.p.w]] : [], P: [] }; if (!S.health) B.P = [];
  if (S.food) for (const k in S.food) F[k] = S.food[k];
  if (S.weights) S.weights.forEach(([d, w]) => { B.W = B.W.filter(x => dayKey(x[0]) !== dayKey(d)); B.W.push([d, w]); });
  H.push(...S.added.filter(x => x.date <= Date.now() + 1e4)); H.sort((a, b) => a.date - b.date);
}
const eaten = (d = TODAY) => F[dayKey(d)] || [];
const setEaten = (d, items) => { F[dayKey(d)] = items; (S.food ??= {})[dayKey(d)] = items; save(); };

/* ---------- look ---------- */
const sys = matchMedia('(prefers-color-scheme: dark)'), pageDark = () => { const t = document.documentElement.dataset.theme; return t ? t === 'dark' : sys.matches; };
const isDark = () => S.look === 'auto' ? pageDark() : S.look === 'dark';
let bodies = new Set();
/** Changes light and dark. The new look opens as a circle from the control that was tapped. */
function applyLook(from) {
  const d = isDark(), was = app.classList.contains('dark'); if (d === was) return deskSync();
  let ghost; if (from && !still.matches) { ghost = app.cloneNode(true); ghost.removeAttribute('id'); ghost.className = 'layer ' + (was ? 'dark' : 'light'); ghost.style.cssText = 'z-index:50;pointer-events:none;overflow:hidden;background:var(--bg)'; ghost.setAttribute('aria-hidden', 'true'); ghost.inert = true; const a = $$('canvas', app), b = $$('canvas', ghost); a.forEach((c, i) => { try { b[i].getContext('2d').drawImage(c, 0, 0); } catch {} }); app.append(ghost); const s1 = $$('.tab,.page,.sbody', app), s2 = $$('.tab,.page,.sbody', ghost); s1.forEach((e, i) => { if (s2[i]) s2[i].scrollTop = e.scrollTop; }); }
  app.classList.toggle('dark', d); app.classList.toggle('light', !d); document.documentElement.dataset.look = d ? 'dark' : 'light'; bodies.forEach(b => b.wake());
  if (ghost) { const r = from.getBoundingClientRect(), q = app.getBoundingClientRect(), k = q.width / app.offsetWidth, x = (r.left + r.width / 2 - q.left) / k, y = (r.top + r.height / 2 - q.top) / k; const g = ghost; stage.style.zIndex = 60; stage.style.clipPath = `circle(0px at ${x}px ${y}px)`; app.style.isolation = 'isolate'; stage.style.position = 'absolute'; const a = stage.animate([{ clipPath: `circle(0px at ${x}px ${y}px)` }, { clipPath: `circle(1000px at ${x}px ${y}px)` }], { duration: 620, easing: 'cubic-bezier(.4,0,.2,1)' }); a.finished.finally(() => { g.remove(); stage.style.clipPath = ''; stage.style.zIndex = ''; }); }
  deskSync();
}
sys.addEventListener('change', () => applyLook()); new MutationObserver(() => applyLook()).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });

/* ---------- rolling numbers ---------- */
function roll(el, txt) {
  if (!el) return; txt = String(txt); const old = el._t; if (old === txt) return; el._t = txt; el.classList.add('roll');
  const pat = s => s.replace(/\d/g, '0'), dig = '0\n1\n2\n3\n4\n5\n6\n7\n8\n9', y = c => `translateY(-${c * 10}%)`;
  if (old === undefined || pat(old) !== pat(txt)) { const o = (old || '').padStart(txt.length, '0').slice(-txt.length); el.innerHTML = `<span class="sr"></span>` + [...txt].map((c, i) => /\d/.test(c) ? `<i aria-hidden="true"><i style="transform:${y(old === undefined ? c : /\d/.test(o[i]) ? o[i] : 0)}">${dig}</i></i>` : `<span aria-hidden="true">${c}</span>`).join(''); el.offsetWidth; }
  el.firstChild.textContent = txt; let i = 0; const cols = $$('i>i', el); for (const c of txt) if (/\d/.test(c)) cols[i++].style.transform = y(c);
}

/* ---------- dial ---------- */
class Dial {
  constructor(host, o) {
    Object.assign(this, { sp: 78, fmt: num, lo: 0, hi: 999, round: 1 }, o, { host }); this.stops = this.withValue(o.stops, o.value);
    const el = this.el = document.createElement('div'); el.className = 'dial'; el.tabIndex = 0; el.setAttribute('role', 'slider'); el.setAttribute('aria-label', o.label); host.append(el); this.build(); this.pos = this.stops.indexOf(o.value); this.put(this.pos, true); this.listen();
  }
  withValue(st, v) { return st.includes(v) ? st : [...st, v].sort((a, b) => a - b); }
  build() { this.el.innerHTML = `<small>${this.label}</small><div class="tape">${'<b></b>'.repeat(7)}</div><div class="ticks"><i></i></div><u></u>`; this.b = $$('b', this.el); this.t = $('.ticks i', this.el); }
  put(pos, quiet) {
    this.pos = pos; const m = Math.round(pos);
    this.b.forEach((n, j) => { const i = m + j - 3, v = this.stops[i], o = i - pos, k = Math.max(0, 1 - Math.abs(o)); const s = v === undefined ? '' : this.fmt(v); if (n._s !== s) n.textContent = n._s = s; n.style.transform = `translateX(${o * this.sp}px) scale(${.5 + .5 * k})`; n.style.opacity = .42 + .58 * k; });
    this.t.style.transform = `translateX(${-(pos * this.sp) % 12}px)`;
    const v = this.stops[Math.max(0, Math.min(this.stops.length - 1, m))]; if (v !== this.value || quiet) { this.value = v; this.el.setAttribute('aria-valuenow', v); this.el.setAttribute('aria-valuetext', this.fmt(v) + (this.unit ? ' ' + this.unit : '')); if (!quiet) { buzz(4); this.onChange?.(v); } }
  }
  to(target) { cancelAnimationFrame(this.raf); target = Math.max(0, Math.min(this.stops.length - 1, Math.round(target))); if (still.matches) return this.put(target); const from = this.pos, t0 = performance.now(), d = 200 + Math.min(520, Math.abs(target - from) * 48); const go = t => { const u = Math.min(1, (t - t0) / d), e = 1 - (1 - u) ** 3; if (!this.el.isConnected) return; this.put(from + (target - from) * e); if (u < 1) this.raf = requestAnimationFrame(go); }; this.raf = requestAnimationFrame(go); }
  set(v) { cancelAnimationFrame(this.raf); this.stops = this.withValue(this.stops, v); if (this.value === v) return this.put(this.stops.indexOf(v), true); this.to(this.stops.indexOf(v)); }
  listen() {
    const el = this.el; let g = null; const k = () => el.getBoundingClientRect().width / el.offsetWidth || 1;
    el.addEventListener('pointerdown', e => { if (e.target.closest('input')) return; cancelAnimationFrame(this.raf); g = { x: e.clientX, p: this.pos, lx: e.clientX, lt: e.timeStamp, v: 0, far: 0 }; el.setPointerCapture(e.pointerId); });
    el.addEventListener('pointermove', e => { if (!g) return; const z = k(), dx = (e.clientX - g.x) / z; if (Math.abs(dx) > 4) g.far = 1; if (!g.far) return; const dt = e.timeStamp - g.lt; if (dt > 0) g.v = .65 * g.v + .35 * (e.clientX - g.lx) / z / dt; g.lx = e.clientX; g.lt = e.timeStamp; this.put(Math.max(-.35, Math.min(this.stops.length - .65, g.p - dx / this.sp))); });
    const up = e => { if (!g) return; const q = g; g = null; if (q.far) return this.to(this.pos - (Math.abs(q.v) > .2 && e.timeStamp - q.lt < 90 ? q.v * 190 / this.sp : 0)); if (e.type !== 'pointerup') return this.to(this.pos); const r = el.getBoundingClientRect(), o = Math.round((e.clientX - r.left - r.width / 2) / k() / this.sp); o ? this.to(q.p + Math.sign(o)) : this.type(); };
    el.addEventListener('pointerup', up); el.addEventListener('pointercancel', up);
    el.addEventListener('keydown', e => { if (e.target.closest('input')) return; if (e.key === 'Enter') { e.preventDefault(); return this.type(); } const s = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1, PageUp: 5, PageDown: -5 }[e.key]; if (s) { e.preventDefault(); this.to(Math.round(this.pos) + s); } });
  }
  type() { this.el.innerHTML = `<small>${this.label}</small><input inputmode="decimal" autocomplete="off" aria-label="${this.label}" value="${num(this.value)}">`; const i = $('input', this.el); i.focus(); i.select(); let end = 0; const ok = () => { if (end++) return; const v = parseFloat(i.value.replace(',', '.')); let w = this.value; if (v >= this.lo && v <= this.hi) w = Math.round(v / this.round) * this.round; w = +w.toFixed(2); this.stops = this.withValue(this.stops, w); this.build(); const ch = w !== this.value; this.put(this.stops.indexOf(w), true); if (ch) this.onChange?.(w); }; i.onblur = ok; i.onkeydown = e => { e.stopPropagation(); if (e.key === 'Enter') i.blur(); if (e.key === 'Escape') { i.value = this.value; i.blur(); } }; }
}
const range = (a, b, s = 1) => Array.from({ length: Math.round((b - a) / s) + 1 }, (_, i) => +(a + i * s).toFixed(2));

/* ---------- tabs with a sliding line, and segments ---------- */
function lineUp(root = app) {
  $$('.tabs', root).forEach(t => { const on = $('[aria-selected=true],[aria-pressed=true]', t), i = $('i', t); if (!on || !i || !on.offsetWidth) return; i.style.transform = `translateX(${on.offsetLeft}px) scaleX(${on.offsetWidth})`; });
  $$('.seg', root).forEach(t => { const bs = $$('button', t), i = $('i', t), k = bs.findIndex(b => b.getAttribute('aria-pressed') === 'true'); if (!i) return; i.style.opacity = k < 0 ? 0 : 1; i.style.width = `calc((100% - 6px)/${bs.length})`; i.style.transform = `translateX(${Math.max(0, k) * 100}%)`; });
}
const textTabs = (act, list, on) => `<div class="tabs" role="group">${list.map(([k, t]) => `<button data-a="${act}:${k}" aria-pressed="${k === on}">${t}</button>`).join('')}<i></i></div>`;
const seg = (act, list, on) => `<div class="seg" role="group">${list.map(([k, t]) => `<button data-a="${act}:${k}" aria-pressed="${k === on}">${t}</button>`).join('')}<i></i></div>`;
const press = b => { $$('button', b.parentElement).forEach(x => x.setAttribute('aria-pressed', x === b)); lineUp(b.closest('.tab,.page,.sheet,.ob,.lv') || app); };

/* ---------- tabs ---------- */
const TABS = [['home', 'Home'], ['workout', 'Workout'], ['meal', 'Meal'], ['analytics', 'Analytics'], ['me', 'Me']];
let tab = 'home', stale = new Set(TABS.map(t => t[0]));
$('#tabs').innerHTML = TABS.map(([k]) => `<section class="tab" data-t="${k}" aria-label="${k}"></section>`).join('');
$('#nav').innerHTML = TABS.map(([k, n]) => `<button data-a="tab:${k}">${icon(k)}${n}</button>`).join('') + '<i></i>';
const tabEl = k => $(`.tab[data-t=${k}]`);
function scrolls(el) { el.addEventListener('scroll', () => el.classList.toggle('scrolled', el.scrollTop > 46), { passive: true }); }
$$('.tab').forEach(scrolls);
function draw(k, keep = true) { const el = tabEl(k), y = el.scrollTop; stopBodies(el); el.innerHTML = VIEW[k](); el.scrollTop = keep ? y : 0; stale.delete(k); AFTER[k]?.(el); lineUp(el); }
/** Marks every tab for a redraw. The one on screen redraws now. */
function changed(...ks) { (ks.length ? ks : TABS.map(t => t[0])).forEach(k => stale.add(k)); if (stale.has(tab)) draw(tab); save(); }
function go(k, o = {}) {
  const was = tab, a = tabEl(was), b = tabEl(k); if (was === k && !stale.has(k) && !o.force) { b.scrollTo({ top: 0, behavior: 'smooth' }); return; }
  tab = k; if (stale.has(k)) draw(k, false); const dir = Math.sign(TABS.findIndex(t => t[0] === k) - TABS.findIndex(t => t[0] === was)) || 0;
  $$('.tab').forEach(t => t.classList.remove('on', 'old')); b.classList.add('on');
  if (was !== k && !o.quick) { a.classList.add('old'); a.style.zIndex = 0; b.style.zIndex = 1; move(a, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: `translateX(${-dir * 24}px)` }], { duration: 160 }).then(() => a.classList.remove('old')); move(b, [{ opacity: 0, transform: `translateX(${dir * 34}px)` }, { opacity: 1, transform: 'none' }], { duration: 340 }); }
  lineUp(b); navSync(); deskSync(); b.dispatchEvent(new Event('show')); SHOWN[k]?.(b);
}
function navSync() { const bs = $$('#nav button'); bs.forEach(b => { b.dataset.a === 'tab:' + tab ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'); }); const on = bs.find(b => b.hasAttribute('aria-current')); if (on) $('#nav>i').style.transform = `translateX(${on.offsetLeft + on.offsetWidth / 2 - 14}px)`; }

/* ---------- pages ---------- */
const stack = [];
function push(name, ...args) {
  const el = document.createElement('section'); el.className = 'page'; $('#pages').append(el); const pg = { el, name, args }; stack.push(pg); paintPage(pg); scrolls(el);
  const under = stack.length > 1 ? stack.at(-2).el : $('#tabs'); move(el, [{ transform: 'translateX(100%)' }, { transform: 'none' }], { duration: 460 }); move(under, [{ transform: 'none', filter: 'brightness(1)' }, { transform: 'translateX(-28%)', filter: 'brightness(.82)' }], { duration: 460 }); edge(pg); deskSync();
}
function paintPage(pg) { const y = pg.el.scrollTop; stopBodies(pg.el); pg.el.innerHTML = PAGE[pg.name].html(...pg.args); PAGE[pg.name].after?.(pg.el, ...pg.args); lineUp(pg.el); pg.el.scrollTop = y; }
const repaint = () => stack.forEach(paintPage);
function pop(from = 0) {
  const pg = stack.pop(); if (!pg) return; const under = stack.length ? stack.at(-1).el : $('#tabs'), k = 1 - from; const t = { duration: Math.max(180, 380 * k) };
  under.style.transform = ''; under.style.filter = ''; pg.el.style.transform = ''; move(under, [{ transform: `translateX(${-28 * k}%)`, filter: `brightness(${1 - .18 * k})` }, { transform: 'none', filter: 'brightness(1)' }], t); const end = () => { stopBodies(pg.el); pg.el.remove(); };
  if (still.matches) end(); else { pg.el.style.pointerEvents = 'none'; move(pg.el, [{ transform: `translateX(${from * 100}%)` }, { transform: 'translateX(102%)' }], t).then(end); } deskSync();
}
function popAll() { while (stack.length) { const p = stack.pop(); stopBodies(p.el); p.el.remove(); } $('#tabs').style.cssText = ''; }
/** Swipe from the left edge to go back. */
function edge(pg) {
  let g = null; const el = pg.el, W = () => app.getBoundingClientRect();
  el.addEventListener('pointerdown', e => { const r = W(); if ((e.clientX - r.left) / r.width < .07) { g = { x: e.clientX, y: e.clientY, on: 0, t: e.timeStamp }; } });
  el.addEventListener('pointermove', e => { if (!g) return; const r = W(), d = Math.max(0, (e.clientX - g.x) / r.width); if (!g.on && Math.abs(e.clientY - g.y) > 12) { g = null; return; } if (d > .02 && !g.on) { g.on = 1; el.setPointerCapture(e.pointerId); } if (g.on) { g.d = d; el.style.transform = `translateX(${d * 100}%)`; const u = stack.length > 1 ? stack.at(-2).el : $('#tabs'); u.style.transform = `translateX(${-28 * (1 - d)}%)`; u.style.filter = `brightness(${.82 + .18 * d})`; } });
  const up = e => { if (!g) return; const q = g; g = null; if (!q.on) return; if (q.d > .32 || (q.d > .08 && e.timeStamp - q.t < 260)) return pop(q.d); const u = stack.length > 1 ? stack.at(-2).el : $('#tabs'); u.style.transform = u.style.filter = ''; el.style.transform = ''; move(el, [{ transform: `translateX(${q.d * 100}%)` }, { transform: 'none' }], { duration: 240 }); };
  el.addEventListener('pointerup', up); el.addEventListener('pointercancel', up);
}

/* ---------- sheets ---------- */
let sheet = null;
function open(html, after, o = {}) {
  close(true); const v = document.createElement('div'); v.className = 'layer'; v.style.zIndex = 25; v.innerHTML = `<div class="veil"></div><div class="sheet" role="dialog" aria-modal="true" aria-label="${o.label || 'Panel'}"><div class="grab"></div><div class="sbody">${html}</div></div>`; $('#sheets').append(v);
  const s = $('.sheet', v), veil = $('.veil', v); sheet = { v, s, veil, onClose: o.onClose, back: document.activeElement }; veil.onclick = () => close(); if (after) after($('.sbody', v)); lineUp(s);
  s.offsetWidth; s.classList.add('in'); veil.classList.add('in'); app.classList.add('sheeted'); s.tabIndex = -1; s.focus({ preventScroll: true }); s.style.outline = 'none';
  let g = null; const top = $('.grab', v); top.onpointerdown = e => { g = { y: e.clientY, t: e.timeStamp }; s.classList.add('held'); top.setPointerCapture(e.pointerId); }; top.onpointermove = e => { if (g) { g.d = Math.max(0, (e.clientY - g.y) / (app.getBoundingClientRect().width / app.offsetWidth)); s.style.transform = `translateY(${g.d}px)`; } }; top.onpointerup = top.onpointercancel = e => { if (!g) return; s.classList.remove('held'); const d = g.d || 0, fast = d > 30 && e.timeStamp - g.t < 260; g = null; s.style.transform = ''; if (d > s.offsetHeight * .28 || fast) close(); };
}
function close(now) { if (!sheet) return; const q = sheet; sheet = null; app.classList.remove('sheeted'); q.s.classList.remove('in'); q.veil.classList.remove('in'); q.v.style.pointerEvents = 'none'; const end = () => { stopBodies(q.v); q.v.remove(); }; now === true || still.matches ? end() : setTimeout(end, 460); q.onClose?.(); try { q.back?.focus({ preventScroll: true }); } catch {} }
function toast(msg, undo) { $('.toast', app)?.remove(); const t = document.createElement('div'); t.className = 'toast'; t.setAttribute('role', 'status'); t.innerHTML = `<span>${esc(msg)}</span>${undo ? '<button>Undo</button>' : ''}`; app.append(t); move(t, [{ transform: 'translateY(90px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 380 }); const go = () => { if (t.isConnected) move(t, [{ transform: 'none', opacity: 1 }, { transform: 'translateY(90px)', opacity: 0 }], { duration: 240 }).then(() => t.remove()); }; const id = setTimeout(go, 4200); if (undo) $('button', t).onclick = () => { clearTimeout(id); undo(); go(); }; }

/* ---------- 3D body in the page ---------- */
function body(host, o) { if (!host) return null; const b = new Body(host, { sex: S.p.body === 'f' ? 1 : 0, ...o }); host._body = b; bodies.add(b); return b; }
function stopBodies(root) { $$('.bodyx', root).forEach(h => { if (h._body) { bodies.delete(h._body); h._body.stop(); h._body = null; } }); }

/* ---------- reading a chart with a finger ---------- */
function scrub(host, ch, onRead) {
  const s = $('svg', host), cur = $('.cur', s), brs = $$('.br', s); if (!s) return; host.classList.add('draw'); setTimeout(() => host.classList.remove('draw'), 1500);
  const at = e => { const r = s.getBoundingClientRect(), x = (e.clientX - r.left) / r.width * ch.W; let i = 0; ch.P.forEach((p, k) => { if (Math.abs(p[0] - x) < Math.abs(ch.P[i][0] - x)) i = k; }); if (i === s._i) return; s._i = i; buzz(3); host.classList.add('read'); if (cur) { $('line', cur).setAttribute('transform', `translate(${ch.P[i][0]} 0)`); $('circle', cur).setAttribute('transform', `translate(${ch.P[i][0]} ${ch.P[i][1]})`); } const X0 = ch.P[i][0]; brs.forEach(b => b.classList.toggle('hot', Math.abs(+b.getAttribute('x') + b.getAttribute('width') / 2 - X0) < 1)); onRead(i); };
  let down = false; s.onpointerdown = e => { down = true; s.setPointerCapture(e.pointerId); at(e); }; s.onpointermove = e => { if (down || e.pointerType === 'mouse') at(e); }; const off = () => { down = false; s._i = -1; host.classList.remove('read'); onRead(-1); }; s.onpointerup = e => { down = false; if (e.pointerType !== 'mouse') off(); }; s.onpointercancel = s.onpointerleave = off;
}

/* ---------- the dinner plate ---------- */
const R_DISH = 130;
function nodesOf(items) { const ns = items.map((it, i) => ({ it, key: it.key ??= it.f + i + Math.random().toString(36).slice(2, 6), r: Math.max(15, Math.min(46, Math.sqrt(val(it, 'kcal')) * 2.5)) })); const a = ns.reduce((x, n) => x + n.r * n.r, 0), k = Math.min(2.1, Math.sqrt(.66 * R_DISH * R_DISH / (a || 1)), 54 / Math.max(1, ...ns.map(n => n.r))); ns.forEach((n, i) => { n.r *= k; const t = i * 2.4; n.x = Math.cos(t) * (18 + i * 9); n.y = Math.sin(t) * (18 + i * 9); }); return ns; }
function settle(ns, held) { for (let i = 0; i < ns.length; i++) { const a = ns[i]; if (a !== held) { a.x -= a.x * .012; a.y -= a.y * .012; } for (let j = i + 1; j < ns.length; j++) { const b = ns[j]; let dx = b.x - a.x, dy = b.y - a.y, d = Math.hypot(dx, dy) || .01, m = a.r + b.r + 1.5 - d; if (m > 0) { dx /= d; dy /= d; const wa = a === held ? 0 : b === held ? 1 : .5; a.x -= dx * m * wa; a.y -= dy * m * wa; b.x += dx * m * (1 - wa); b.y += dy * m * (1 - wa); } } if (a !== held) { const d = Math.hypot(a.x, a.y), q = R_DISH - a.r; if (d > q) { a.x *= q / d; a.y *= q / d; } } } }
const dishBase = p => `<circle cx="175" cy="181" r="160" fill="#000" opacity=".1"/><circle cx="175" cy="175" r="164" fill="var(--dish)"/><circle cx="175" cy="175" r="164" fill="url(#face)" opacity=".5"/><circle cx="175" cy="175" r="153" fill="none" stroke="var(--track)" stroke-width="6"/><circle class="arc" cx="175" cy="175" r="153" pathLength="100" fill="none" stroke="var(--ink)" stroke-width="6" stroke-linecap="round" stroke-dasharray="100 200" stroke-dashoffset="${100 - Math.min(100, p * 100)}" transform="rotate(-90 175 175)" ${p > 0 ? '' : 'opacity="0"'}/><circle cx="175" cy="175" r="140" fill="var(--well)"/><circle cx="175" cy="175" r="139" fill="none" stroke="#000" stroke-opacity=".07" stroke-width="2"/>`;
function dishPic(items, size, p) { const ns = nodesOf(items.filter(i => !i.plan)); for (let i = 0; i < 160; i++) settle(ns); return `<svg width="${size}" height="${size}" viewBox="0 0 350 350" aria-hidden="true">${dishBase(p)}${ns.map(n => `<g transform="translate(${f1(175 + n.x - n.r)} ${f1(175 + n.y - n.r)}) scale(${(n.r / 50).toFixed(3)})">${food(foodBy(n.it.f)[1])}</g>`).join('')}</svg>`; }
/** The plate on Meal. Food can be pushed around, and pulled off the plate to remove it. */
class Dish {
  constructor(host, o) { Object.assign(this, o, { host }); this.ns = []; host.innerHTML = `<svg viewBox="0 0 350 350" role="img" aria-label="Your plate">${dishBase(0)}<g class="fds"></g></svg><div class="none"></div>`; this.g = $('.fds', host); this.arc = $('.arc', host); }
  sync(items, p, dropKey) {
    const old = new Map(this.ns.map(n => [n.key, n])), ns = nodesOf(items); ns.forEach(n => { const q = old.get(n.key); if (q) { n.x = q.x; n.y = q.y; n.s = q.s; n.el = q.el; old.delete(n.key); } else { n.s = dropKey ? 1.9 : 1; n.v = 0; n.o = dropKey ? 0 : 1; if (dropKey) { n.x = 4; n.y = -30; } } });
    if (!this.ns.length && !dropKey) for (let i = 0; i < 160; i++) settle(ns);
    old.forEach(n => { const el = n.el; if (still.matches) el.remove(); else move(el.firstChild, [{ opacity: 1 }, { opacity: 0 }], { duration: 160 }).then(() => el.remove()); });
    this.ns = ns; for (const n of ns) { if (!n.el) { n.el = document.createElementNS('http://www.w3.org/2000/svg', 'g'); n.el.innerHTML = `<g>${food(foodBy(n.it.f)[1])}</g>`; this.g.append(n.el); this.grab(n.el); } n.el._n = n; n.el.setAttribute('class', 'fd' + (n.it.plan ? ' plan' : '')); n.el.setAttribute('role', 'button'); n.el.setAttribute('tabindex', 0); n.el.setAttribute('aria-label', `${n.it.f}, ${int(val(n.it, 'kcal'))} kcal${n.it.plan ? ', planned' : ''}`); }
    $('.none', this.host).textContent = items.length ? '' : this.empty || 'Nothing on your plate yet'; this.arc.setAttribute('opacity', p > 0 ? 1 : 0); requestAnimationFrame(() => this.arc.style.strokeDashoffset = 100 - Math.min(100, p * 100)); this.arc.style.stroke = ''; this.wake();
  }
  wake() { if (!this.raf) { this.idle = 0; this.raf = requestAnimationFrame(() => this.tick()); } }
  tick() {
    this.raf = 0; let e = 0; const b = this.ns.map(n => [n.x, n.y]); settle(this.ns, this.held); settle(this.ns, this.held); this.ns.forEach((n, i) => { e += Math.abs(n.x - b[i][0]) + Math.abs(n.y - b[i][1]); const T = n === this.held ? 1.1 : 1; if (still.matches) { n.s = T; n.o = 1; } else { n.v = ((n.v || 0) + (T - n.s) * .16) * .74; n.s += n.v; if (n.o < 1) n.o = Math.min(1, n.o + .14); } e += Math.abs(n.v || 0) * 20; n.el.setAttribute('transform', `translate(${f1(175 + n.x - n.r * n.s)} ${f1(175 + n.y - n.r * n.s)}) scale(${(n.r * n.s / 50).toFixed(3)})`); n.el.style.opacity = n.o < 1 ? n.o : ''; });
    if (e < .12) this.idle++; else this.idle = 0; if ((this.idle < 4 || this.held) && this.host.isConnected) this.raf = requestAnimationFrame(() => this.tick());
  }
  grab(el) {
    let g = null; const pt = e => { const r = this.host.getBoundingClientRect(); return [(e.clientX - r.left) / r.width * 350 - 175, (e.clientY - r.top) / r.height * 350 - 175]; };
    el.addEventListener('pointerdown', e => { const [x, y] = pt(e), n = el._n; g = { x, y, dx: n.x - x, dy: n.y - y, far: 0 }; el.setPointerCapture(e.pointerId); });
    el.addEventListener('pointermove', e => { if (!g) return; const [x, y] = pt(e); if (Math.hypot(x - g.x, y - g.y) > 6 && !g.far) { g.far = 1; this.held = el._n; this.g.append(el); buzz(8); } if (g.far) { el._n.x = x + g.dx; el._n.y = y + g.dy; el.style.opacity = Math.hypot(el._n.x, el._n.y) > 158 ? .5 : ''; this.wake(); } });
    const up = e => { if (!g) return; const q = g, n = el._n; g = null; this.held = null; if (!q.far) { if (e.type === 'pointerup') this.onTap(n.it); return; } if (Math.hypot(n.x, n.y) > 158) this.onOff(n.it); else this.wake(); }; el.addEventListener('pointerup', up); el.addEventListener('pointercancel', up); el.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); this.onTap(el._n.it); } });
  }
}
