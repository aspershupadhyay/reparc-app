// The five tabs and the pages behind them.
const UI = { wt: 'plan', area: 'Chest', muscle: null, q: '', an: 'training', lift: null, range: 90, hist: 4, day: TODAY, fresh: false };
const TG = () => targets(S.p), rr = (n, s = 1) => Math.round(n / s) * s;
const head = (t, back, right = '') => `<div class="head">${back ? `<button class="l" data-a="back" aria-label="Back">${icon('back')}</button>` : ''}<span>${esc(t)}</span>${right}</div>`;
const joinAnd = a => a.length < 2 ? a[0] || '' : a.slice(0, -1).join(', ') + ' and ' + a.at(-1);
const cap = s => s[0].toUpperCase() + s.slice(1), low = s => s[0].toLowerCase() + s.slice(1);
const plural = (n, w) => `${int(n)} ${w}${n === 1 ? '' : 's'}`;
const MNAME = { upperChest: 'Upper chest', chest: 'Mid chest', lowerChest: 'Lower chest', lats: 'Lats', upperBack: 'Upper back', traps: 'Traps', lowerBack: 'Lower back', frontDelts: 'Front shoulders', sideDelts: 'Side shoulders', rearDelts: 'Rear shoulders', biceps: 'Biceps', triceps: 'Triceps', forearms: 'Forearms', quads: 'Quads', hamstrings: 'Hamstrings', calves: 'Calves', adductors: 'Inner thighs', glutes: 'Glutes', abductors: 'Outer hips', abs: 'Upper abs', lowerAbs: 'Lower abs', obliques: 'Obliques' };

/* ---------- what the records say ---------- */
const setsOf = h => h.ex.flatMap(e => e.sets.map(([w, r]) => ({ id: e.id, w, r })));
const volume = h => setsOf(h).reduce((a, s) => a + s.w * s.r * (EX[s.id][1] === 'db' ? 2 : 1), 0);
function seriesOf(id, upto = H.length) { const out = []; for (const h of H.slice(0, upto)) { const ss = h.ex.filter(e => e.id === id).flatMap(e => e.sets); if (!ss.length) continue; const best = ss.reduce((a, s) => (s[0] ? e1(...s) > e1(...a) : s[1] > a[1]) ? s : a); out.push({ date: h.date, h, sets: ss, best, v: best[0] ? e1(...best) : best[1] }); } return out; }
const bestOf = id => Math.max(0, ...seriesOf(id).filter(s => s.best[0]).map(s => s.v));
function suggest(id) {
  const x = X(id), s = seriesOf(id), [lo, hi] = GOALS[S.goal][2]; if (!s.length) { const w = startWeight(id, S.p, S.level); return { w, r: lo, why: w ? 'A first guess from your weight and experience. Turn the dial if it feels off.' : 'Stop when two more would be hard.' }; }
  const l = s.at(-1), top = Math.max(...l.sets.map(a => a[0])), rs = l.sets.map(a => a[1]), min = Math.min(...rs);
  if (!x.step) return { w: 0, r: min + 1, why: `Last time: ${rs.join(', ')}. Try one more.` };
  if (l.sets.every(a => a[0] === top && a[1] >= hi)) return { w: top + x.step, r: lo, up: x.step, why: `${hi} on every set last time, so add ${num(x.step)} kg.` };
  return { w: top, r: Math.min(hi, min + 1), why: `Same weight as last time. Aim for ${Math.min(hi, min + 1)} on every set.` };
}
function weekDays() { const w0 = +weekOf(TODAY), hs = H.filter(h => h.date >= w0).map(h => ({ h })), t = wday(TODAY); return PLAN.map((d, i) => { const m = hs.find(x => !x.used && x.h.name === d.name); if (m) m.used = 1; return { i, d, wd: d.wd, done: !!m, h: m?.h, now: d.wd === t, label: d.wd === t ? 'Today' : WD[d.wd] }; }); }
function nextUp() { const w = weekDays(), t = wday(TODAY), n = w.find(x => !x.done && x.wd >= t) || w.find(x => !x.done); if (n) return { ...n, when: n.wd === t ? 'Today' : n.wd === t + 1 ? 'Tomorrow' : n.wd < t ? `Missed on ${WDL[n.wd]}` : WDL[n.wd] }; return { ...w[0], done: false, all: true, when: `Next ${WDL[w[0].wd]}` }; }
const minutes = d => rr(42 + d.ex.length * 3, 5), mainLift = d => d.ex.find(e => EX[e][1] === 'bar') || d.ex.find(e => EX[e][1] === 'db') || d.ex.find(e => EX[e][1] === 'stack') || d.ex[0];
function streak() { let n = 0, w = weekOf(TODAY); const has = k => H.some(h => h.date >= +k && h.date < +addDays(k, 7)); if (has(w)) n++; for (w = addDays(w, -7); has(w); w = addDays(w, -7)) n++; return n; }
const litOf = ids => { const l = {}; ids.forEach(id => Object.entries(EX[id][2]).forEach(([m, v]) => l[m] = Math.max(l[m] || 0, v))); return l; };
const since = d => H.filter(h => h.date >= +addDays(TODAY, -d + 1));
const rigSvg = (id, w, o = {}) => { const x = X(id); return `<svg class="rig" viewBox="0 0 390 ${o.h || 168}" role="img" aria-label="${x.kit === 'bar' ? 'Bar. ' + platesText(w, S.bar, S.off) : x.name}">${rig({ kit: x.kit, w, bar: S.bar, off: S.off, best: bestOf(id), h: o.h || 168, ...o })}</svg>`; };
const setText = (id, [w, r]) => EX[id][5] ? `${num(w)} kg × ${r}` : `${r} reps`;

/* ---------- small charts beside numbers ---------- */
const sparkBars = vs => { const hi = Math.max(1, ...vs); return `<svg width="64" height="44" viewBox="0 0 64 44" aria-hidden="true">${vs.map((v, i) => `<rect x="${i * 9.3 + .5}" y="${f1(43 - 42 * v / hi)}" width="6" height="${f1(Math.max(2, 42 * v / hi))}" rx="2" fill="var(--${i === vs.length - 1 ? 'ink' : 'bar'})"/>`).join('')}</svg>`; };
const sparkLine = vs => { const lo = Math.min(...vs), hi = Math.max(...vs), P = vs.map((v, i) => [3 + 58 * i / (vs.length - 1 || 1), 38 - 32 * (v - lo) / (hi - lo || 1)]); return `<svg width="64" height="44" viewBox="0 0 64 44" aria-hidden="true"><path d="${path(P)}" fill="none" stroke="var(--bar)" stroke-width="2.4" stroke-linejoin="round" stroke-linecap="round"/><circle cx="${f1(P.at(-1)[0])}" cy="${f1(P.at(-1)[1])}" r="3.6" fill="var(--ink)"/></svg>`; };
const ghostPic = `<svg width="64" height="44" viewBox="0 0 64 44" aria-hidden="true"><path d="M3 38H61" stroke="var(--soft)" stroke-width="1.5" stroke-dasharray="4 5"/></svg>`;

const VIEW = {}, AFTER = {}, SHOWN = {}, PAGE = {};

/* ==================== Home ==================== */
VIEW.home = () => {
  const w = weekDays(), n = nextUp(), done = w.filter(x => x.done).length, st = streak(), items = eaten(), t = TG(), kc = total(items, 'kcal'), pr = total(items, 'protein'), id = mainLift(n.d), sg = suggest(id);
  if (UI.fresh) { const i = w.findLastIndex(x => x.done); if (i >= 0) w[i].fresh = true; }
  const left = (t.kcal || 0) - kc, W = B.W.map(x => x[1]), P = B.P.slice(-7).map(x => x[1]), d30 = B.W.filter(x => x[0] >= +addDays(TODAY, -29)), dw = d30.length > 1 ? W.at(-1) - d30[0][1] : 0;
  return head('Home') + `<p class="date">${new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' })}</p>
  ${weekBar(w)}
  <div class="under"><b>${done} of ${w.length} this week</b>${st > 1 ? `<span class="chalk">${st} weeks in a row ${tally(Math.min(st, 15))}</span>` : ''}</div>
  <h1>${n.all ? 'The week is done' : esc(n.d.name)}</h1>
  <p class="soft" style="margin:6px 0 20px">${n.all ? `${esc(n.d.name)} comes ${low(n.when)}.` : `${n.when}, ${minutes(n.d)} min. ${X(id).name} first${sg.w ? `, ${num(sg.w)}&nbsp;kg` : ''}.`}</p>
  <button class="main" data-a="start:${n.i}">${S.live ? 'Continue workout' : n.now ? 'Start workout' : 'Start it now'}</button>
  <div class="sec" style="margin-top:30px">
    <button class="stat" data-a="tab:meal">${dishPic(items, 64, S.showKcal && t.kcal ? kc / t.kcal : t.protein ? pr / t.protein : 0)}<span>${S.showKcal && t.kcal ? `<span class="lg num">${int(Math.abs(left))} <small>kcal ${left < 0 ? 'over' : 'left'}</small></span><br><span class="soft sm">Protein ${int(pr)} of ${t.protein} g</span>` : `<span class="lg num">${int(pr)} <small>${t.protein ? `of ${t.protein} g protein` : 'g protein'}</small></span><br><span class="soft sm">${items.length ? plural(items.length, 'food') + ' today' : 'Nothing logged yet'}</span>`}</span></button>
    <button class="stat" data-a="trend:steps">${P.length ? sparkBars(P) : ghostPic}<span>${P.length ? `<span class="lg num">${int(P.at(-1))} <small>steps</small></span><br><span class="soft sm">${int(P.reduce((a, b) => a + b) / P.length)} a day this week</span>` : `<b>Steps</b><br><span class="soft sm">Turn on Health to see them</span>`}</span></button>
    <button class="stat" data-a="weigh">${W.length > 1 ? sparkLine(W.slice(-14).map((_, i, a) => { const c = a.slice(Math.max(0, i - 2), i + 3); return c.reduce((x, y) => x + y, 0) / c.length; })) : ghostPic}<span>${W.at(-1) ? `<span class="lg num">${num(W.at(-1))} <small>kg</small></span><br><span class="soft sm">${W.length < 2 ? 'Log it weekly to see a line' : Math.abs(dw) < .3 ? 'Steady for 30 days' : `${dw > 0 ? 'Up' : 'Down'} ${num(Math.abs(f1(dw)))} kg in 30 days`}</span>` : '<b>Body weight</b><br><span class="soft sm">Not logged yet</span>'}</span></button>
  </div>`;
};
AFTER.home = () => { if (UI.fresh) setTimeout(() => { UI.fresh = false; }, 1200); };

/* ==================== Workout ==================== */
VIEW.workout = () => head('Workout') + textTabs('wt', [['plan', 'Plan'], ['ex', 'Exercises'], ['history', 'History']], UI.wt) + `<div id="wt">${WT[UI.wt]()}</div>`;
AFTER.workout = el => WTA[UI.wt]?.(el);
const WTA = {}, WT = {
  plan() {
    const n = nextUp(), id = mainLift(n.d), x = X(id), sg = suggest(id), bw = x.kit === 'body';
    return `<h1>${esc(n.d.name)}</h1><p class="soft" style="margin-top:6px">${n.when}, about ${minutes(n.d)} minutes</p>
    ${bw ? `<div class="bodyx" id="pbody" style="height:300px;margin:6px -20px"></div>` : `<button data-a="lift:${id}" style="display:block;width:100%;margin:14px 0 4px" aria-label="${x.name}, ${num(sg.w)} kg">${rigSvg(id, sg.w)}</button>`}
    <div style="display:flex;justify-content:space-between;align-items:baseline;gap:12px"><h2>${x.name}</h2><span class="lg num">${bw ? sg.r : num(sg.w)} <span style="font-size:16px;font-weight:500;letter-spacing:0">${bw ? 'reps' : 'kg'}</span></span></div>
    <p class="soft sm" style="margin:4px 0 18px">${sg.why}</p>
    <button class="main" data-a="start:${n.i}">${S.live ? 'Continue workout' : 'Start workout'}</button>
    <div style="margin-top:14px">${n.d.ex.filter(e => e !== id).map(e => { const s = suggest(e); return `<button class="row" data-a="lift:${e}"><span class="t">${X(e).name}</span><span class="v num">${s.w ? num(s.w) + ' kg' : s.r + ' reps'}</span></button>`; }).join('')}</div>
    <div class="sec"><h2>This week</h2>${weekDays().map(w => `<button class="row ${w.now ? 'now' : ''}" data-a="${w.done ? `recap:${w.h.id}` : `day:${w.i}`}"><span class="k">${w.label}</span><span class="t">${esc(w.d.name)}</span>${w.done ? `<span class="v num">${w.h.min} min</span><span class="done">${icon('check', 20)}</span>` : `<span class="v">${plural(w.d.ex.length, 'exercise')}</span>`}</button>`).join('')}</div>
    <div class="sec"><h2>Also here</h2><div style="display:flex;flex-wrap:wrap;gap:10px;margin-top:14px">${['Run', 'Walk', 'Ride'].map(c => `<button class="quiet" data-a="cardio:${c}">${c}</button>`).join('')}<button class="quiet" data-a="plates">Plate calculator</button></div></div>`;
  },
  ex() {
    return `<div class="bodyx" id="xbody" style="height:372px;margin:-14px -20px 0"><button class="pill" data-a="turn" style="right:20px;bottom:8px">${icon('turn', 18)}Turn</button></div>
    <div class="tabs" id="areas" style="margin:12px -20px 12px;padding:0 20px">${Object.keys(AREAS).map(a => `<button data-a="area:${a}" aria-pressed="${a === UI.area}">${a}</button>`).join('')}<i></i></div>
    <label class="find">${icon('search', 20)}<input id="xq" type="search" placeholder="Search ${Object.keys(EX).length} exercises" aria-label="Search exercises" value="${esc(UI.q)}"></label><div id="xl" style="margin-top:8px">${exList()}</div>`;
  },
  history() {
    if (!H.length) return `<h1>No workouts yet</h1><p class="soft" style="margin:8px 0 22px">Your first one shows here, with every set.</p><button class="main" data-a="start:${nextUp().i}">Start ${esc(nextUp().d.name)}</button>`;
    const weeks = []; [...H].reverse().forEach(h => { const k = +weekOf(h.date); if (weeks.at(-1)?.k !== k) weeks.push({ k, l: [] }); weeks.at(-1).l.push(h); });
    return weeks.slice(0, UI.hist).map(({ k, l }, i) => { const ago = Math.round((+weekOf(TODAY) - k) / 7 / DAY), kg = l.reduce((a, h) => a + volume(h), 0); return `<div class="sec" style="${i ? 'margin-top:34px' : 'margin-top:0'}"><h2>${ago === 0 ? 'This week' : ago === 1 ? 'Last week' : `${fmtDay(k)} to ${fmtDay(addDays(k, 6))}`}</h2><p class="soft sm" style="margin-bottom:4px">${plural(l.length, 'workout')}${kg ? `, ${int(kg)} kg lifted` : ''}</p>${l.map(h => `<button class="row" data-a="recap:${h.id}"><span class="k">${daysApart(TODAY, h.date) ? WD[wday(h.date)] : 'Today'}</span><span class="t">${esc(h.name)}</span><span class="v num">${h.min} min</span></button>`).join('')}</div>`; }).join('') + (weeks.length > UI.hist ? `<button class="quiet" style="width:100%;margin-top:24px" data-a="older">Show older</button>` : '');
  },
};
function exList() { const q = UI.q.trim().toLowerCase(); let l = Object.keys(EX); if (q) l = l.filter(e => EX[e][0].toLowerCase().includes(q) || Object.keys(EX[e][2]).some(m => MNAME[m].toLowerCase().includes(q)) || KIT[EX[e][1]].toLowerCase().includes(q)); else { const ms = UI.muscle ? [UI.muscle] : AREAS[UI.area], sc = e => Math.max(0, ...ms.map(m => EX[e][2][m] || 0)); l = l.filter(e => sc(e) >= .5).sort((a, b) => sc(b) - sc(a)); } if (!l.length) return `<p class="soft" style="padding:20px 0">Nothing matches “${esc(UI.q)}”.</p>`; return (q ? '' : `<h2 style="margin:18px 0 2px">${UI.muscle ? MNAME[UI.muscle] : UI.area}</h2>`) + l.map(e => { const b = bestOf(e), s = b ? null : seriesOf(e); return `<button class="row" data-a="lift:${e}"><span class="t">${X(e).name}<span class="soft sm">${KIT[EX[e][1]]}</span></span><span class="v num">${b ? num(rr(b, .5)) + ' kg best' : s.length ? Math.max(...s.map(x => x.v)) + ' reps best' : ''}</span></button>`; }).join(''); }
const areaLit = () => { const l = {}; AREAS[UI.area].forEach(m => l[m] = UI.muscle ? (m === UI.muscle ? 1 : .22) : 1); return l; };
WTA.plan = el => body($('#pbody', el), { lit: litOf(nextUp().d.ex), yaw: -.5, cy: .91, ch: 1.92, label: 'Muscles in this workout' });
WTA.ex = el => {
  const b = body($('#xbody', el), { lit: areaLit(), yaw: backSide(UI.area) ? Math.PI - .4 : -.4, cy: .92, ch: 1.92, label: 'Muscle map. Drag to turn, tap a muscle', onPick: m => { UI.muscle = m; UI.area = areaOf(m); UI.q = ''; $('#xq').value = ''; syncArea(); } });
  $('#xq', el).oninput = e => { UI.q = e.target.value; $('#xl').innerHTML = exList(); };
  requestAnimationFrame(() => { const on = $('#areas [aria-pressed=true]', el); if (on) $('#areas', el).scrollLeft = on.offsetLeft - 120; });
};
function syncArea() { const b = $('#xbody')?._body; b?.set({ lit: areaLit() }); $$('#areas button').forEach(x => { const on = x.textContent === UI.area; x.setAttribute('aria-pressed', on); if (on) $('#areas').scrollTo({ left: x.offsetLeft - 120, behavior: still.matches ? 'auto' : 'smooth' }); }); lineUp(tabEl('workout')); const l = $('#xl'); l.innerHTML = exList(); move(l, [{ opacity: 0, transform: 'translateY(8px)' }, { opacity: 1, transform: 'none' }], { duration: 260 }); }

/* ---------- exercise page ---------- */
PAGE.lift = {
  html(id) {
    const x = X(id), s = seriesOf(id), sg = suggest(id), ms = Object.entries(x.m).sort((a, b) => b[1] - a[1]), wt = !!x.step, big = s.reduce((a, q) => q.sets.reduce((c, k) => k[0] > c[0] || (k[0] === c[0] && k[1] > c[1]) ? k : c, a), [0, 0]);
    return head(x.name, true) + `<h1>${x.name}</h1><p class="soft" style="margin-top:6px">${KIT[x.kit]}. ${cap(joinAnd(ms.filter(m => m[1] >= .6).map(m => MNAME[m[0]].toLowerCase())))}.</p>
    ${s.length ? `<div style="margin-top:26px"><div class="xl"><span class="num" id="lv"></span><span style="font-size:20px;font-weight:600;letter-spacing:-.01em"> ${wt ? 'kg' : 'reps'}</span></div><p class="soft sm" id="ll"></p></div><div id="lc" style="min-height:200px"></div>
    <div class="three" style="margin-top:18px"><div><b class="num">${wt ? `${num(big[0])} kg` : big[1]}</b><div class="soft sm">${wt ? `Heaviest, for ${big[1]}` : 'Most reps'}</div></div><div><b class="num">${s.length}</b><div class="soft sm">Workouts</div></div><div><b class="num">${daysApart(TODAY, s.at(-1).date) || 'Today'}</b><div class="soft sm">${daysApart(TODAY, s.at(-1).date) ? 'Days since' : 'Last done'}</div></div></div>` : ''}
    <div class="sec"><h2>Next time</h2>${x.kit === 'body' ? '' : `<div style="margin:12px 0 6px">${rigSvg(id, sg.w, { h: 150 })}</div>`}<p><b class="num">${wt ? `${num(sg.w)} kg × ${sg.r}` : `${sg.r} reps`}</b>${x.kit === 'bar' ? `<span class="soft">. ${platesText(sg.w, S.bar, S.off)}.</span>` : ''}</p><p class="soft sm" style="margin-top:2px">${sg.why}</p></div>
    <div class="sec"><h2>How to do it</h2><ol class="steps">${x.how.map(h => `<li>${h}</li>`).join('')}</ol></div>
    <div class="sec"><h2>Muscles</h2><div class="bodyx" id="lb" style="height:340px;margin:0 -20px"></div></div>
    ${s.length ? `<div class="sec"><h2>Every set</h2>${s.slice(-8).reverse().map(q => `<button class="row" data-a="recap:${q.h.id}"><span class="k num" style="width:60px">${fmtDay(q.date)}</span><span class="t num">${wt ? `${num(Math.max(...q.sets.map(a => a[0])))} kg` : 'Bodyweight'}</span><span class="v num">${q.sets.map(a => a[1]).join(', ')}</span></button>`).join('')}</div>` : ''}`;
  },
  after(el, id) {
    const x = X(id), s = seriesOf(id), main = Object.entries(x.m).sort((a, b) => b[1] - a[1])[0][0]; body($('#lb', el), { lit: litOf([id]), yaw: ['lats', 'upperBack', 'traps', 'lowerBack', 'rearDelts', 'triceps', 'glutes', 'hamstrings', 'calves', 'abductors'].includes(main) ? Math.PI - .5 : -.5, label: 'Muscles this exercise works' });
    if (!s.length) return; const t0 = s[0].date, t1 = s.at(-1).date, pts = s.map(q => ({ x: (q.date - t0) / (t1 - t0 || 1), v: q.v, label: fmtDay(q.date) })), rd = i => { const q = s[i < 0 ? s.length - 1 : i]; roll($('#lv', el), num(rr(q.v, x.step ? .5 : 1))); $('#ll', el).textContent = i < 0 ? (x.step ? 'Estimated max for one rep' : 'Best set') + (s.length > 1 ? `, ${Math.abs(q.v - s[0].v) < .5 ? 'steady' : `${q.v > s[0].v ? 'up' : 'down'} ${num(rr(Math.abs(q.v - s[0].v), .5))} ${x.step ? 'kg' : 'reps'}`} since ${fmtDay(t0)}` : '') : `${fmtDay(q.date)}, ${setText(id, q.best)}`; };
    rd(-1); if (s.length > 1) { const c = lineChart(pts, { label: `${x.name} strength over time` }); $('#lc', el).innerHTML = c.svg; scrub($('#lc', el), c, rd); } else $('#lc', el).style.minHeight = 0;
  },
};
/* ---------- one finished workout ---------- */
const newBests = h => { const at = H.indexOf(h); return h.ex.filter(e => { const p = seriesOf(e.id, at), n = seriesOf(e.id, at + 1).at(-1); return p.length && n && n.v > Math.max(...p.map(q => q.v)) + .05; }).map(e => e.id); };
PAGE.recap = {
  html(id) { const h = H.find(x => x.id === +id); if (!h) return head('Workout', true) + '<h1>This workout is gone</h1>'; const nb = newBests(h), kg = volume(h), ns = setsOf(h).length;
    return head(h.name, true) + `<h1>${esc(h.name)}</h1><p class="soft" style="margin-top:6px">${new Date(h.date).toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' })}</p>
    <div class="three" style="margin-top:24px"><div><div class="lg num">${h.min}</div><div class="soft sm">Minutes</div></div>${h.ex.length ? `<div><div class="lg num">${ns}</div><div class="soft sm">Sets</div></div><div><div class="lg num">${kg ? int(kg) : setsOf(h).reduce((a, s) => a + s.r, 0)}</div><div class="soft sm">${kg ? 'kg lifted' : 'Reps'}</div></div>` : ''}</div>
    ${h.ex.length ? `<div class="bodyx" id="rb" style="height:320px;margin:14px -20px 0"></div><div class="sec" style="margin-top:20px">${h.ex.map(e => `<button class="row" data-a="lift:${e.id}"><span class="t">${X(e.id).name}<span class="soft sm num">${e.sets.map(s => EX[e.id][5] ? `${num(s[0])} × ${s[1]}` : s[1]).join(',  ')}</span></span>${nb.includes(e.id) ? '<b class="sm">New best</b>' : ''}</button>`).join('')}</div>` : ''}`; },
  after(el, id) { const h = H.find(x => x.id === +id); if (h?.ex.length) body($('#rb', el), { lit: litOf(h.ex.map(e => e.id)), yaw: -.5, label: 'Muscles worked' }); },
};
/* ---------- plate calculator ---------- */
let calc = null;
PAGE.plates = {
  html() { calc ??= suggest('bench').w || 60; return head('Plate calculator', true) + `<h1>Plate calculator</h1><svg class="rig" id="pr" viewBox="0 0 390 168" style="margin-top:22px" role="img" aria-label="Loaded bar"></svg><p id="pt" style="text-align:center;min-height:24px;margin:8px 0 14px;font-weight:600"></p><div id="pd"></div>
    <div class="sec"><h2>Bar</h2><div style="margin-top:12px">${seg('barw', [[20, '20 kg'], [15, '15 kg'], [10, '10 kg']], S.bar)}</div></div><div class="sec"><h2>Plates in your gym</h2><p class="soft sm">Tap one to take it off the rack.</p><div class="rack">${rack()}</div></div>`; },
  after(el) { let was = null; const show = v => { calc = v; const now = sideOf(v, S.bar, S.off).ps; $('#pr', el).innerHTML = rig({ w: v, bar: S.bar, off: S.off, best: 0, prev: was || now }); was = now; $('#pt', el).textContent = platesText(v, S.bar, S.off); }; $('#pd', el).innerHTML = ''; const d = new Dial($('#pd', el), { label: 'Total, kg', stops: range(S.bar, 300, 2.5), value: Math.max(S.bar, calc), lo: 5, hi: 500, round: .25, unit: 'kg' }); d.onChange = show; show(d.value); },
};
const rack = () => PLATES.map(p => `<button data-a="plate:${p}" aria-pressed="${!S.off[p]}" aria-label="${p} kg plates">${coin(p, !S.off[p])}</button>`).join('');

/* ==================== Meal ==================== */
let dish = null;
VIEW.meal = () => {
  const t = TG(); return head('Meal') + `<div class="days">${range(6, 0, -1).length ? [6, 5, 4, 3, 2, 1, 0].map(i => { const d = addDays(TODAY, -i); return `<button data-a="mday:${i}" aria-label="${WDL[wday(d)]} ${fmtDay(d)}" aria-pressed="${dayKey(d) === dayKey(UI.day)}">${dayRing(d)}${i ? WD[wday(d)] : 'Today'}</button>`; }).join('') : ''}</div>
  <div class="dish" id="dish"></div>
  <div style="display:flex;align-items:center;gap:12px;margin-top:14px"><div style="flex:1"><div class="xl num" id="mn"></div><div class="soft sm" id="ml"></div></div><button class="main" style="width:auto;padding:0 24px" data-a="add:-1">${icon('plus', 20)}Add food</button></div>
  <button data-a="nutrients" style="display:block;width:100%;margin-top:22px" aria-label="All nutrients"><div id="mm"></div></button>
  <div class="sec" style="margin-top:26px" id="mr"></div><div id="mp" style="margin-top:18px"></div>`;
};
function dayRing(d) { const t = TG(), it = eaten(d), p = S.showKcal && t.kcal ? total(it, 'kcal') / t.kcal : t.protein ? total(it, 'protein') / t.protein : 0; return `<svg viewBox="0 0 34 34" aria-hidden="true"><circle class="f" cx="17" cy="17" r="12" fill="none"/><circle cx="17" cy="17" r="15.4" fill="none" stroke="var(--track)" stroke-width="2.4"/>${p > .02 ? `<circle cx="17" cy="17" r="15.4" pathLength="100" fill="none" stroke="var(--ink)" stroke-width="2.4" stroke-linecap="round" stroke-dasharray="${f1(Math.min(100, p * 100))} 200" transform="rotate(-90 17 17)"/>` : ''}<text x="17" y="21.6" text-anchor="middle">${d.getDate()}</text></svg>`; }
AFTER.meal = el => { dish = new Dish($('#dish', el), { onTap: it => portion({ edit: it }), onOff: it => takeOff(it) }); mealSync(); };
function mealSync(drop) {
  const items = eaten(UI.day), t = TG(), kc = total(items, 'kcal'), pr = total(items, 'protein'), useK = S.showKcal && t.kcal, el = tabEl('meal'); if (!$('#mn', el)) return;
  dish.empty = UI.day < TODAY ? 'Nothing was logged this day' : 'Your plate is empty'; dish.sync(items, useK ? kc / t.kcal : t.protein ? pr / t.protein : 0, drop);
  if (useK) { const l = t.kcal - kc; roll($('#mn', el), int(Math.abs(l))); $('#ml', el).textContent = l < 0 ? `kcal over ${int(t.kcal)}` : `kcal left of ${int(t.kcal)}`; } else if (S.showKcal) { roll($('#mn', el), int(kc)); $('#ml', el).textContent = 'kcal today. Add your height and age for a target'; } else { roll($('#mn', el), int(pr)); $('#ml', el).textContent = t.protein ? `g protein of ${t.protein}` : 'g protein'; }
  const m = $('#mm', el), one = (k, n, u = 'g') => `<div><b class="num">${int(total(items, k))}</b><span class="soft num">${t[k] ? ` / ${t[k]}` : ''} ${u}</span><div class="soft sm">${n}</div></div>`;
  if (!m.firstChild) m.innerHTML = `<div class="pr"></div><div class="three" style="margin-top:16px"></div>`;
  if (useK) { if (!$('.bar', m)) $('.pr', m).innerHTML = `<div style="display:flex;justify-content:space-between;margin-bottom:8px"><b>Protein</b><span class="soft num"></span></div><div class="bar"><i style="transform:scaleX(0)"></i></div>`; $('.pr .num', m).textContent = `${int(pr)} of ${t.protein} g`; requestAnimationFrame(() => $('.bar i', m).style.transform = `scaleX(${Math.min(1, pr / t.protein)})`); } else $('.pr', m).innerHTML = '';
  $('.three', m).innerHTML = one('carbs', 'Carbs') + one('fat', 'Fat') + one('fibre', 'Fibre');
  $('#mr', el).innerHTML = MEALS.map((n, i) => { const l = items.filter(x => x.meal === i), pl = l.length && l.every(x => x.plan), kk = l.reduce((a, x) => a + val(x, 'kcal'), 0), gp = l.reduce((a, x) => a + val(x, 'protein'), 0); return `<button class="row" data-a="${l.length ? 'meal' : 'add'}:${i}"><span class="t"><b>${n}</b><span class="soft sm">${l.length ? cap(joinAnd([...new Set(l.map(x => x.f.toLowerCase()))])) + (pl ? ', planned' : '') : 'Nothing yet'}</span></span>${l.length ? `<span class="v num">${S.showKcal ? int(kk) : int(gp) + ' g'}</span>` : icon('plus', 20)}</button>`; }).join('');
  const planned = items.some(x => x.plan), open = [0, 1, 2, 3].filter(i => !items.some(x => x.meal === i)), y = eaten(addDays(UI.day, -1)).filter(x => !x.plan);
  $('#mp', el).innerHTML = planned ? `<div class="btns"><button class="quiet" style="flex:1" data-a="ateall">I ate all of it</button><button class="quiet" style="flex:1" data-a="unplan">Clear the plan</button></div>` : open.length && t.protein ? `<div class="btns"><button class="quiet" style="flex:1" data-a="planfood">${icon('shuffle', 18)}Plan ${items.length ? 'the rest' : 'the day'}</button>${!items.length && y.length ? `<button class="quiet" style="flex:1" data-a="sameday">Same as ${daysApart(TODAY, UI.day) ? 'day before' : 'yesterday'}</button>` : ''}</div>` : '';
  const i = daysApart(TODAY, UI.day), b = $(`.days [data-a="mday:${i}"]`, el); if (b) b.firstElementChild.outerHTML = dayRing(UI.day);
}
/** Saves the day's foods, then moves the plate, the numbers, and the other tabs. */
function eat(items, drop) { setEaten(UI.day, items); mealSync(drop); stale.add('home'); stale.add('analytics'); }
function takeOff(it) { const was = eaten(UI.day); eat(was.filter(x => x !== it)); buzz(12); toast(`${it.f} removed`, () => eat(was)); }
const nowMeal = () => { const h = new Date().getHours(); return h < 11 ? 0 : h < 15 ? 1 : h < 18 ? 2 : 3; };
const foodRow = f => `<button class="row" data-a="pickfood:${esc(f[0])}">${foodPic(f[1], 44)}<span class="t">${f[0]}<span class="soft sm">${f[4]}</span></span><span class="v num">${S.showKcal ? int(f[5] * f[3] / 100) + ' kcal' : int(f[6] * f[3] / 100) + ' g protein'}</span></button>`;
function foodSheet(meal) {
  UI.meal = meal < 0 ? nowMeal() : meal; const cnt = {}; for (let i = 0; i < 14; i++) eaten(addDays(TODAY, -i)).forEach(x => cnt[x.f] = (cnt[x.f] || 0) + 1); const often = Object.keys(cnt).sort((a, b) => cnt[b] - cnt[a]).slice(0, 6), ok = FOODS.filter(f => allows(S.p.diet, f[2]));
  const list = q => { if (q) { const l = FOODS.filter(f => f[0].toLowerCase().includes(q)); return l.length ? l.map(foodRow).join('') : `<p class="soft" style="padding:18px 0">No food called “${esc(q)}” in this sample list. The app searches its full food list.</p>`; } return (often.length ? `<h3 style="margin:16px 0 2px">You eat these often</h3>${often.map(n => foodRow(foodBy(n))).join('')}<h3 style="margin:26px 0 2px">All foods</h3>` : '') + ok.filter(f => !often.includes(f[0])).map(foodRow).join(''); };
  open(`<h2>Add to ${MEALS[UI.meal].toLowerCase()}</h2><label class="find">${icon('search', 20)}<input type="search" placeholder="Search foods" aria-label="Search foods"></label><div class="fl" style="min-height:560px">${list('')}</div>`, el => { $('input', el).oninput = e => { $('.fl', el).innerHTML = list(e.target.value.trim().toLowerCase()); }; }, { label: 'Add food' });
}
/** Choose how much. o.f is a new food; o.edit is one already on the plate. */
function portion(o) {
  const it = o.edit, f = foodBy(it ? it.f : o.f); let n = it ? it.n : 1, meal = it ? it.meal : UI.meal ?? nowMeal();
  const html = `<div style="height:168px;display:grid;place-items:center"><div class="pp">${foodPic(f[1], 150)}</div></div><h2 style="text-align:center;margin:6px 0 0">${f[0]}</h2><p class="soft sm" style="text-align:center;margin-bottom:10px">1 portion is ${f[4]}${/\bg\b/.test(f[4]) ? '' : `, ${f[3]} g`}</p><div class="dh"></div><div class="three" style="text-align:center;margin:16px 0 20px">${[['kcal', S.showKcal ? 'kcal' : null], ['protein', 'g protein'], ['carbs', 'g carbs'], ['fat', 'g fat']].filter(x => x[1]).slice(0, 3).map(([k, l]) => `<div><b class="lg" data-k="${k}"></b><div class="soft sm">${l}</div></div>`).join('')}</div>${seg('pm', MEALS.map((m, i) => [i, m]), meal)}<div class="btns" style="margin-top:16px">${it ? '<button class="quiet rm" style="min-height:56px;border-radius:28px">Remove</button>' : ''}<button class="main ok"></button></div>`;
  const after = el => { const show = () => { $$('[data-k]', el).forEach(b => roll(b, int(val({ f: f[0], n }, b.dataset.k)))); $('.pp', el).style.transform = `scale(${Math.min(1.1, .55 + .32 * Math.sqrt(n)).toFixed(3)})`; $('.ok', el).textContent = it ? it.plan ? 'I ate this' : 'Save' : `Add to ${MEALS[meal].toLowerCase()}`; }; $('.pp', el).style.transition = 'transform .25s ' + EASE; const d = new Dial($('.dh', el), { label: 'Portions', stops: [.25, .5, .75, 1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10], value: n, lo: .1, hi: 30, round: .1, sp: 70, unit: 'portions' }); d.onChange = v => { n = v; show(); }; show();
    $$('.seg button', el).forEach((b, i) => b.onclick = e => { e.stopPropagation(); meal = i; press(b); show(); }); if (it) $('.rm', el).onclick = () => { close(); takeOff(it); };
    $('.ok', el).onclick = () => { const items = eaten(UI.day); if (it) { const q = { ...it, n, meal }; delete q.plan; close(); return eat(items.map(x => x === it ? q : x)); } const q = { f: f[0], n, meal }; close(); if (tab !== 'meal') go('meal'); tabEl('meal').scrollTo({ top: 0, behavior: 'smooth' }); setTimeout(() => { eat([...items, q], 1); buzz(14); }, still.matches ? 0 : 260); }; };
  if (sheet && !it) { const b = $('.sbody', sheet.v); b.innerHTML = html; b.scrollTop = 0; after(b); lineUp(sheet.s); move(b, [{ opacity: 0, transform: 'translateX(40px)' }, { opacity: 1, transform: 'none' }], { duration: 320 }); } else open(html, after, { label: f[0] });
}
function mealSheet(i) { const l = eaten(UI.day).filter(x => x.meal === i); open(`<h2>${MEALS[i]}</h2>${l.map((x, k) => `<button class="row" data-k="${k}">${foodPic(foodBy(x.f)[1], 44)}<span class="t">${x.f}<span class="soft sm">${num(x.n)} × ${foodBy(x.f)[4]}${x.plan ? ', planned' : ''}</span></span><span class="v num">${S.showKcal ? int(val(x, 'kcal')) + ' kcal' : int(val(x, 'protein')) + ' g'}</span></button>`).join('')}<button class="main" style="margin-top:18px" data-a="add:${i}">${icon('plus', 20)}Add to ${MEALS[i].toLowerCase()}</button>`, el => $$('[data-k]', el).forEach(b => b.onclick = () => portion({ edit: l[+b.dataset.k] })), { label: MEALS[i] }); }
/** Fills the meals that are still empty, up to today's target. Planned food does not count until it is eaten. */
function planFood() { const items = eaten(UI.day), t = TG(), openM = [0, 1, 2, 3].filter(i => !items.some(x => x.meal === i)); UI.pk = (UI.pk || 0) + 1; const menu = dayMenu(S, daysApart(TODAY, UI.day) + UI.pk).filter(x => openM.includes(x.meal)), need = Math.max(300, (t.kcal || 2000) - total(items, 'kcal')), k = need / menu.reduce((a, x) => a + val(x, 'kcal'), 0); eat([...items, ...menu.map(x => ({ ...x, n: Math.max(.5, rr(x.n * k, .5)), plan: 1 }))], 1); }
PAGE.nutrients = {
  html() { const it = eaten(UI.day).filter(x => !x.plan), t = TG(), rows = [['kcal', 'Energy', 'kcal'], ['protein', 'Protein', 'g'], ['carbs', 'Carbs', 'g'], ['fat', 'Fat', 'g'], ['fibre', 'Fibre', 'g']].filter(r => S.showKcal || r[0] !== 'kcal'), by = {}; it.forEach(x => by[x.f] = (by[x.f] || 0) + val(x, 'protein')); const src = Object.entries(by).sort((a, b) => b[1] - a[1]).slice(0, 6), top = src[0]?.[1] || 1;
    return head('Nutrients', true) + `<h1>Nutrients</h1><p class="soft" style="margin-top:6px">${daysApart(TODAY, UI.day) ? fmtDay(UI.day, { weekday: 'long', day: 'numeric', month: 'long' }) : 'Today so far'}</p><div style="margin-top:24px;display:grid;gap:22px">${rows.map(([k, n, u]) => { const v = total(it, k); return `<div><div style="display:flex;justify-content:space-between;margin-bottom:8px"><b>${n}</b><span class="soft num">${int(v)}${t[k] ? ` of ${int(t[k])}` : ''} ${u}</span></div><div class="bar"><i style="transform:scaleX(${t[k] ? Math.min(1, v / t[k]).toFixed(3) : 0})"></i></div></div>`; }).join('')}</div>
    ${src.length ? `<div class="sec"><h2>Where the protein came from</h2>${src.map(([f, g]) => `<div class="row">${foodPic(foodBy(f)[1], 40)}<span class="t">${f}<span class="bar" style="display:block;margin-top:6px;height:4px"><i style="transform:scaleX(${(g / top).toFixed(3)})"></i></span></span><span class="v num">${int(g)} g</span></div>`).join('')}</div>` : ''}<p class="soft sm" style="margin-top:28px">Targets come from the Mifflin-St Jeor equation and your activity level. They are estimates, not medical advice.</p>`; },
};

/* ==================== Analytics ==================== */
VIEW.analytics = () => head('Analytics') + textTabs('an', [['training', 'Training'], ['food', 'Food'], ['body', 'Body']], UI.an) + `<div id="an">${AN[UI.an]()}</div>`;
AFTER.analytics = el => ANA[UI.an](el);
const rangeSeg = () => `<div style="margin-top:18px">${seg('range', [[7, '7 days'], [30, '30 days'], [90, '90 days']], UI.range)}</div>`;
const read = (id, unit) => `<div style="margin-top:24px"><div class="xl"><span class="num" id="${id}"></span><span style="font-size:20px;font-weight:600;letter-spacing:-.01em"> ${unit}</span></div><p class="soft sm" id="${id}l"></p></div><div id="${id}c"></div>`;
const none = (t, s) => `<h1>${t}</h1><p class="soft" style="margin-top:8px">${s}</p>`;
/** One value a day over the range, or one a week when that reads better. */
const foodDays = (k, n) => Array.from({ length: n }, (_, i) => { const d = addDays(TODAY, i - n + 1), it = eaten(d); return { d, v: it.some(x => !x.plan) ? total(it, k) : null, label: i === n - 1 ? 'Today' : fmtDay(d) }; });
/** Past a month, one bar a week (its average day) reads better than one a day. */
const byWeek = l => { if (l.length < 32) return l; const out = []; for (let i = l.length; i > 0; i -= 7) { const c = l.slice(Math.max(0, i - 7), i).filter(x => x.v !== null); out.unshift({ v: c.length ? c.reduce((a, x) => a + x.v, 0) / c.length : null, label: i === l.length ? 'Last 7 days' : `Week to ${fmtDay(l[i - 1].d)}`, more: 'average day' }); } return out; };
const weeksVol = () => { const n = 12, w0 = weekOf(TODAY); return Array.from({ length: n }, (_, i) => { const a = addDays(w0, (i - n + 1) * 7), b = addDays(a, 7), l = H.filter(h => h.date >= +a && h.date < +b); return { d: a, v: l.reduce((x, h) => x + volume(h), 0) || null, n: l.length, label: i === n - 1 ? 'This week' : fmtDay(a) }; }); };
function lifts() { const ids = [...new Set(PLAN.flatMap(d => d.ex))].filter(e => EX[e][5] && ['bar', 'db', 'stack'].includes(EX[e][1])), c = ids.map(e => ({ e, s: seriesOf(e).filter(x => x.date >= +addDays(TODAY, -UI.range)) })).filter(x => x.s.length > 1), bar = c.filter(x => EX[x.e][1] === 'bar'); const l = (bar.length > 1 ? bar : c).map(x => ({ ...x, up: x.s.at(-1).v - x.s[0].v })).sort((a, b) => b.up - a.up); if (l.length) return l; return [...new Set(PLAN.flatMap(d => d.ex))].filter(e => EX[e][1] === 'body').map(e => ({ e, s: seriesOf(e).filter(x => x.date >= +addDays(TODAY, -UI.range)) })).filter(x => x.s.length > 1).map(x => ({ ...x, up: x.s.at(-1).v - x.s[0].v })); }
function muscleSets() { const n = Math.min(UI.range, 90), l = since(n), wk = Math.max(1, n / 7), m = {}, a = Object.fromEntries(Object.keys(AREAS).map(k => [k, 0])); l.forEach(h => h.ex.forEach(e => { const w = EX[e.id][2]; Object.entries(w).forEach(([k, v]) => { if (v >= .5) m[k] = (m[k] || 0) + e.sets.length * v / wk; }); for (const [k, ms] of Object.entries(AREAS)) if (ms.some(q => (w[q] || 0) >= .6)) a[k] += e.sets.length / wk; })); return { m, a }; }
const AN = {
  training() {
    if (!H.length) return none('Nothing to show yet', 'Two workouts with the same lift draw the first line.') + `<button class="main" style="margin-top:22px" data-a="start:${nextUp().i}">Start ${esc(nextUp().d.name)}</button>`;
    const ls = lifts(), top = ls.length ? ls.reduce((a, b) => b.up > a.up ? b : a) : null; if (top && !ls.some(l => l.e === UI.lift)) UI.lift = top.e; const u = top && EX[top.e][5] ? 'kg' : 'reps', { a } = muscleSets(), bodyw = !H.some(volume);
    return `<h1>${top ? top.up >= 1 ? `${X(top.e).name} is up ${num(rr(top.up, .5))} ${u}` : 'Your lifts are holding steady' : `${plural(since(UI.range).length, 'workout')} in ${UI.range} days`}</h1>
    ${ls.length ? read('as', EX[UI.lift][5] ? 'kg' : 'reps') + `<div class="tabs" id="lifts" style="margin:10px -20px 0;padding:0 20px">${ls.map(l => `<button data-a="alift:${l.e}" aria-pressed="${l.e === UI.lift}">${X(l.e).name}</button>`).join('')}<i></i></div>` : '<p class="soft" style="margin-top:8px">Pick a longer range to see your lifts.</p>'}${rangeSeg()}
    <div class="sec"><h2>Sets a week, by muscle</h2><p class="soft sm">A set counts for each area it really works.</p><div style="display:grid;grid-template-columns:43% 1fr;align-items:center;margin:8px 0 0 -20px"><div class="bodyx" id="ab" style="height:330px"></div><div>${Object.entries(a).map(([k, v]) => `<button class="meter" style="grid-template-columns:74px 1fr 22px" data-a="toarea:${k}" aria-label="${k}, ${Math.round(v)} sets a week"><span>${k}</span><svg viewBox="0 0 100 10" preserveAspectRatio="none" style="width:100%;height:10px"><rect y="2" width="100" height="6" rx="3" fill="var(--track)"/><rect y="2" width="${f1(Math.max(1, Math.min(100, v / Math.max(12, ...Object.values(a)) * 100)))}" height="6" rx="3" fill="var(--ink)"/></svg><span class="num">${Math.round(v)}</span></button>`).join('')}</div></div></div>
    ${bodyw ? '' : `<div class="sec"><h2>Weight lifted each week</h2>${read('av', 'kg')}</div>`}
    <div class="sec"><h2>${plural(H.length, 'workout')} since ${fmtDay(H[0].date)}</h2><div class="marks draw">${tally(H.length)}</div></div>`;
  },
  food() {
    const n = Math.min(UI.range, 90), p = foodDays('protein', n), t = TG(), log = p.filter(x => x.v !== null); if (!log.length) return none('No food logged yet', 'Add what you eat on Meal, and it adds up here.') + '<button class="main" style="margin-top:22px" data-a="add:-1">Add food</button>';
    const hit = log.filter(x => x.v >= (t.protein || 0) * .9).length, avg = k => { const l = foodDays(k, n).filter(x => x.v !== null); return l.reduce((a, x) => a + x.v, 0) / l.length; };
    return `<h1>${t.protein ? `Protein on target ${hit} of ${log.length} days` : `${int(avg('protein'))} g of protein a day`}</h1>${read('fp', 'g')}${rangeSeg()}${S.showKcal ? `<div class="sec"><h2>Energy</h2>${read('fk', 'kcal')}</div>` : ''}<div class="sec"><h2>On an average day</h2>${[['carbs', 'Carbs'], ['fat', 'Fat'], ['fibre', 'Fibre']].map(([k, l]) => `<button class="row" data-a="trend:${k}"><span class="t">${l}</span><span class="v num">${int(avg(k))}${t[k] ? ` of ${t[k]}` : ''} g</span></button>`).join('')}</div>`;
  },
  body() {
    const l = B.W.filter(x => x[0] >= +addDays(TODAY, -UI.range)), d = l.length > 1 ? l.at(-1)[1] - l[0][1] : 0; const h = l.length > 1 ? Math.abs(d) < .3 ? 'Your weight is steady' : `Weight is ${d > 0 ? 'up' : 'down'} ${num(Math.abs(f1(d)))} kg` : 'One weigh-in so far';
    return `<h1>${h}</h1>${B.W.length ? read('bw', 'kg') : ''}${rangeSeg()}<button class="main" style="margin-top:16px" data-a="weigh">Log weight</button>${B.P.length ? `<div class="sec"><h2>Steps</h2>${read('bs', 'steps')}</div>` : `<div class="sec"><h2>Steps</h2><p class="soft sm">Turn on Health in Me to bring in steps.</p></div>`}`;
  },
};
/** Draws a chart under a big number, and lets a finger read it. */
function plot(el, id, pts, o) { const host = $(`#${id}c`, el); if (!host) return; const f = o.fmt || int, rd = i => { const q = pts[i]; if (i < 0) { roll($('#' + id, el), f(o.rest)); $(`#${id}l`, el).textContent = o.text; } else { roll($('#' + id, el), q.v ? f(q.v) : '0'); $(`#${id}l`, el).textContent = `${q.label}${q.v ? '' : ', nothing logged'}${q.more ? ', ' + q.more : ''}`; } }; rd(-1); if (pts.length < 2) return; const c = o.line ? lineChart(pts, o) : barChart(pts, o); host.innerHTML = c.svg; scrub(host, c, rd); }
const ANA = {
  training(el) { plotLift(el); const { m, a } = muscleSets(); body($('#ab', el), { lit: Object.fromEntries(Object.entries(m).map(([k, v]) => [k, Math.min(1, v / 14)])), yaw: -.45, ch: 1.9, cy: .9, label: 'Sets a week on the body. Drag to turn', onPick: q => ACT.toarea(areaOf(q)) }); const w = weeksVol(), i = w.findLastIndex((x, k) => x.v && k < w.length - 1); if (w.some(x => x.v)) plot(el, 'av', w.map(x => ({ ...x, more: plural(x.n, 'workout') })), { rest: w.at(-1).v || 0, text: i >= 0 ? `This week so far. Last week ${int(w.at(-2).v || 0)} kg` : 'This week so far', label: 'Weight lifted each week' }); },
  food(el) { const n = Math.min(UI.range, 90), t = TG(), p = foodDays('protein', n), k = foodDays('kcal', n), av = l => { const q = l.filter(x => x.v !== null); return q.reduce((a, x) => a + x.v, 0) / (q.length || 1); }; plot(el, 'fp', byWeek(p), { rest: av(p), text: `Protein on an average day${t.protein ? `. Target ${t.protein} g` : ''}`, target: t.protein, label: 'Protein each day' }); plot(el, 'fk', byWeek(k), { rest: av(k), text: `Average day${t.kcal ? `. Target ${int(t.kcal)} kcal` : ''}`, target: t.kcal, label: 'Energy each day' }); },
  body(el) { const l = B.W.filter(x => x[0] >= +addDays(TODAY, -UI.range)), t0 = l[0]?.[0], t1 = l.at(-1)?.[0]; if (l.length) plot(el, 'bw', l.map(([d, w]) => ({ x: (d - t0) / (t1 - t0 || 1), v: w, label: daysApart(TODAY, d) ? fmtDay(d) : 'Today' })), { line: 1, trend: l.length > 6, fmt: v => num(v), rest: l.at(-1)[1], text: 'Latest weigh-in', label: 'Body weight' }); const s = B.P.slice(-UI.range).map(([d, v]) => ({ d, v, label: daysApart(TODAY, d) ? fmtDay(d) : 'Today' })); if (s.length) plot(el, 'bs', byWeek(s), { rest: s.reduce((a, x) => a + x.v, 0) / s.length, text: 'Average day', label: 'Steps each day' }); },
};
function plotLift(el) { const s = lifts().find(l => l.e === UI.lift)?.s; if (!s) return; const t0 = s[0].date, t1 = s.at(-1).date, w = !!EX[UI.lift][5]; plot(el, 'as', s.map(q => ({ x: (q.date - t0) / (t1 - t0 || 1), v: q.v, label: fmtDay(q.date), more: setText(UI.lift, q.best) })), { line: 1, fmt: v => num(rr(v, w ? .5 : 1)), rest: s.at(-1).v, text: w ? 'Estimated max for one rep' : 'Best set', label: X(UI.lift).name + ' over time' }); }
/* ---------- every day of one metric ---------- */
const METRIC = { steps: ['Steps', 'steps', () => B.P.map(([d, v]) => ({ d, v }))], kcal: ['Energy', 'kcal'], protein: ['Protein', 'g'], carbs: ['Carbs', 'g'], fat: ['Fat', 'g'], fibre: ['Fibre', 'g'] };
const metricDays = k => (METRIC[k][2] ? METRIC[k][2]() : foodDays(k, 30)).slice(-30).map(x => ({ ...x, label: daysApart(TODAY, x.d) ? fmtDay(x.d) : 'Today' }));
PAGE.trend = {
  html(k) { const l = metricDays(k), [n, u] = METRIC[k]; return head(n, true) + `<h1>${n}</h1>${l.some(x => x.v) ? read('tr', u) + `<div class="sec"><h2>Every day</h2>${[...l].reverse().map(x => `<div class="row"><span class="t">${x.label}</span><span class="v num">${x.v === null ? 'Not logged' : `${int(x.v)} ${u}`}</span></div>`).join('')}</div>` : `<p class="soft" style="margin-top:8px">${k === 'steps' ? 'Turn on Health in Me to bring in steps.' : 'Nothing logged yet.'}</p>`}`; },
  after(el, k) { const l = metricDays(k), q = l.filter(x => x.v), t = TG()[k]; if (q.length) plot(el, 'tr', l, { rest: q.reduce((a, x) => a + x.v, 0) / q.length, text: `Average day, last 30 days${t ? `. Target ${int(t)}` : ''}`, target: t, label: METRIC[k][0] }); },
};
function weigh() { let v = B.W.at(-1)?.[1] || S.p.w || 70; open(`<h2 style="text-align:center;margin-bottom:18px">Body weight</h2><div class="dh"></div><p class="soft sm" style="text-align:center;margin:14px 0 20px">Same time of day, same scale. One reading says little; the line says a lot.</p><button class="main">Save</button>`, el => { const d = new Dial($('.dh', el), { label: 'kg today', stops: range(35, 200, .1), value: f1(v), lo: 30, hi: 300, round: .1, sp: 84, unit: 'kg' }); d.onChange = x => v = x; $('.main', el).onclick = () => { S.weights = [...(S.weights || []).filter(x => dayKey(x[0]) !== dayKey(TODAY)), [+TODAY, v]]; S.p.w = v; B.W = B.W.filter(x => dayKey(x[0]) !== dayKey(TODAY)); B.W.push([+TODAY, v]); close(); changed(); toast(`${num(v)} kg saved`); }; }, { label: 'Log weight' }); }

/* ==================== Me ==================== */
const sw = (k, t, sub) => `<button class="row" role="switch" aria-checked="${!!S[k]}" data-a="sw:${k}"><span class="t">${t}${sub ? `<span class="soft sm">${sub}</span>` : ''}</span><span class="sw"></span></button>`;
const link = (a, t, v = '') => `<button class="row" data-a="${a}"><span class="t">${t}</span><span class="v">${v}</span>${icon('next', 18)}</button>`;
VIEW.me = () => {
  const p = S.p, t = TG(); return head('Me') + `<div style="position:relative;height:430px;margin:-6px -20px 0"><div class="bodyx" id="mb" style="position:absolute;inset:0 0 0 24%"></div><button data-a="about" style="position:absolute;left:20px;top:78px;display:grid;gap:20px;text-align:left" aria-label="Change your details">${[[p.w ? num(p.w) : 'Not set', 'kg'], [p.h || 'Not set', 'cm'], [p.age || 'Not set', 'years old']].map(([v, u]) => `<span><span class="${v === 'Not set' ? 'soft' : 'xl num'}" style="display:block">${v}</span><span class="soft sm">${u}</span></span>`).join('')}<span style="font-weight:600;font-size:15px;min-height:44px;display:flex;align-items:center">Change</span></button></div>
  <div class="sec" style="margin-top:14px"><h2>Your plan</h2>${link('edit:goal', 'Goal', GOALS[S.goal][0])}${link('edit:days', 'Training days', S.weekdays.map(d => WD[d]).join(', '))}${link('edit:level', 'Experience', LEVELS[S.level][0])}${link('edit:focus', 'Extra work for', S.focus.join(', ') || 'Nothing extra')}</div>
  <div class="sec"><h2>Your gym</h2><p class="soft sm" style="margin-bottom:12px">Weights are worked out from this bar and these plates.</p>${seg('barw', [[20, '20 kg bar'], [15, '15 kg bar'], [10, '10 kg bar']], S.bar)}<div class="rack">${rack()}</div></div>
  <div class="sec"><h2>Food</h2>${link('edit:food', 'Goal', FOODGOAL[p.food][0])}${link('edit:diet', 'Diet', DIETS[p.diet][0])}${link('edit:activity', 'Activity', ACTIVE[p.activity][0])}${t.kcal ? `<div class="row"><span class="t">Daily target</span><span class="v num">${S.showKcal ? `${int(t.kcal)} kcal, ` : ''}${t.protein} g protein</span></div>` : ''}${sw('showKcal', 'Show calories', 'Off hides them on every screen')}</div>
  <div class="sec"><h2>Look</h2><div style="margin-top:12px">${seg('look', [['auto', 'Auto'], ['light', 'Light'], ['dark', 'Dark']], S.look)}</div></div>
  <div class="sec"><h2>During a workout</h2><p class="soft sm">This preview has no sound.</p>${sw('voice', 'Voice', 'Calls out sets and rest')}${sw('count', 'Count reps aloud')}${sw('auto', 'Start the next set when rest ends')}</div>
  <div class="sec"><h2>Connections</h2>${sw('health', 'Health', 'Reads steps and weight')}${link('info:ai', 'AI connections', 'Off')}</div>
  <div class="sec"><h2>Your data</h2><p class="soft sm">Everything is kept on this phone.</p>${link('info:backup', 'Back up and restore')}${link('info:export', 'Export or delete')}${link('info:privacy', 'Privacy')}${link('info:updates', 'App updates')}</div>
  <div class="sec"><h2>Try the prototype</h2><p class="soft sm">Only in this preview.</p>${link('onboard', 'Go through setup again')}${link('sample', S.sample ? 'See it as a new user' : 'Bring back the sample history')}${link('reset', 'Start over')}</div>`;
};
AFTER.me = el => body($('#mb', el), { lit: {}, yaw: -.45, cy: .885, ch: 1.92, label: 'Your body map. Drag to turn' });
const INFO = {
  ai: ['AI connections', 'Nothing is connected and nothing is shared. If you connect an assistant later, you choose what it can read, and it can never change a record without your yes.'],
  backup: ['Back up and restore', 'A backup is one file with your workouts, food and settings. You choose where it goes.'], export: ['Export or delete', 'Export gives you every record as a file you can open. Delete removes everything from this phone, after one more question.'],
  privacy: ['Privacy', 'Your records stay on this phone. There is no account, and no tracking.'], updates: ['App updates', 'The app tells you when a new version is ready. Nothing installs without your tap.'],
};
