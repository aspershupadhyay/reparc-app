// Drawings: the loaded bar, the week bar, the dinner plate, foods, charts, and icons. All plain SVG.
const f1 = n => +n.toFixed(1), num = n => +(+n).toFixed(2) + '', int = n => Math.round(n).toLocaleString('en-GB');
const ICON = {
  home: '<path d="M4 11.2 12 4.5l8 6.7V19a1.5 1.5 0 0 1-1.5 1.5H15v-6H9v6H5.5A1.5 1.5 0 0 1 4 19Z"/>',
  workout: '<path d="M2.5 12h19M6.5 6.5v11M17.5 6.5v11M9.8 9v6M14.2 9v6"/>',
  meal: '<path d="M6 3v5.5a2.7 2.7 0 0 0 5.4 0V3M8.7 11.2V21M17.5 21V3c-2.7 1.2-3.7 4.3-3.7 9.2h3.7"/>',
  analytics: '<path d="M5 20v-6M12 20V5M19 20v-9.5"/>', me: '<circle cx="12" cy="8" r="4"/><path d="M4.5 20.5c.4-3.9 3.3-6.3 7.5-6.3s7.1 2.4 7.5 6.3"/>',
  back: '<path d="m15 5-7 7 7 7"/>', down: '<path d="m6 9 6 6 6-6"/>', next: '<path d="m9 5 7 7-7 7"/>', check: '<path d="m5 12.6 4.6 4.6L19.3 7.4"/>', plus: '<path d="M12 5v14M5 12h14"/>', close: '<path d="m6 6 12 12M18 6 6 18"/>',
  pause: '<path d="M9 5v14M15 5v14"/>', play: '<path d="m7.5 4.5 12 7.5-12 7.5Z"/>', search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>', turn: '<path d="M4 12c0-2.2 3.6-4 8-4s8 1.8 8 4-3.6 4-8 4"/><path d="m14.5 13.2-2.7 2.8 2.7 2.8"/>',
  swap: '<path d="M4 8h15l-3.5-3.5M20 16H5l3.5 3.5"/>', shuffle: '<path d="M3 7h3.5c5 0 6 10 11 10H21M3 17h3.5c1.7 0 2.9-1.2 3.9-2.7M13.5 9.7c1-1.5 2.2-2.7 4-2.7H21M18.5 4.5 21 7l-2.5 2.5M18.5 14.5 21 17l-2.5 2.5"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M18.4 5.6 17 7M7 17l-1.4 1.4"/>', moon: '<path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5Z"/>',
};
const icon = (n, s = 24) => `<svg class="i" width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${(ICON[n] || '').replace(/(\d)00(?=\D)/g, '$1')}</svg>`;

/* ---------- plates ---------- */
const PLATES = [25, 20, 15, 10, 5, 2.5, 1.25];
const PLATE = { 25: ['#DB4A42', 1, 17], 20: ['#3F7FE8', 1, 15], 15: ['#E9B93B', .89, 14], 10: ['#3DA35D', .74, 13], 5: ['#E6E7EA', .54, 11], 2.5: ['#94969F', .43, 9], 1.25: ['#B4B6BD', .35, 7] };
const inkOn = p => p === 25 || p === 20 || p === 10 ? '#fff' : '#111214';
/** Plates for one side. Each side takes at most the pairs the gym has. */
function sideOf(total, bar = 20, off = {}) { let r = (total - bar) / 2; const o = []; for (const p of PLATES) { if (off[p]) continue; while (r >= p - 1e-6 && o.length < 12) { o.push(p); r -= p; } } return { ps: o, short: r > 1e-6 ? r * 2 : 0 }; }
function platesText(total, bar, off) { if (total < bar) return `Lighter than the ${num(bar)} kg bar`; const { ps, short } = sideOf(total, bar, off), s = short ? `, ${num(short)} kg short` : ''; if (!ps.length) return 'Empty bar' + s; const m = new Map(); ps.forEach(p => m.set(p, (m.get(p) || 0) + 1)); return 'Each side ' + [...m].map(([p, n]) => n > 1 ? `${n} × ${p}` : p).join(' + ') + s; }
const SHADE = `<linearGradient id="cyl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity=".34"/><stop offset=".16" stop-color="#fff" stop-opacity=".2"/><stop offset=".34" stop-color="#fff" stop-opacity=".04"/><stop offset=".72" stop-color="#000" stop-opacity=".12"/><stop offset="1" stop-color="#000" stop-opacity=".42"/></linearGradient>
<linearGradient id="rod" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8b8d96"/><stop offset=".3" stop-color="#eceef1"/><stop offset=".55" stop-color="#b9bbc3"/><stop offset="1" stop-color="#6f717a"/></linearGradient>
<linearGradient id="face" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".22"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".22"/></linearGradient>`;
const defs = () => `<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>${SHADE}</defs></svg>`;

/** The bar as seen from the front. o: kit, weight, bar, off, best, gap (kept open for the clock), h, prev (plates before). */
function rig(o) {
  const { kit = 'bar', w = 0, bar = 20, off = {}, best = 0, gap = 0, h = 168, prev = null, bend = null } = o, cx = 195, cy = h / 2;
  if (kit === 'bar') {
    const { ps } = sideOf(w, bar, off), effort = best ? Math.max(0, Math.min(1, (w / best - .5) / .5)) : 0, b = bend ?? 3.6 * effort * effort;
    const reach = Math.max(84, gap ? gap / 2 + 14 : 84), drop = reach * Math.tan(b * Math.PI / 180) / 2, room = 195 - reach - 36;
    const all = prev ? merge(prev, ps) : ps.map(p => [p, 'in']), tot = ps.reduce((a, p) => a + PLATE[p][2] + 1.5, 0), k = Math.min(1, room / (tot || 1)), H = Math.min(h - 12, 146);
    const g2 = gap / 2, curve = gap > 4 ? `M${g2} ${drop * (g2 / reach) ** 2}L${reach} ${drop}` : `M0 0Q${reach / 2} 0 ${reach} ${drop}`;
    let x = 6.5, q = `<path d="${curve}" fill="none" stroke="#8b8d96" stroke-width="7"/><path d="${curve}" fill="none" stroke="#dfe1e6" stroke-width="2.4" transform="translate(0 -1)"/><g transform="translate(${reach} ${drop}) rotate(${b})"><rect x="5" y="-5.5" width="${room + 22}" height="11" rx="2.5" fill="url(#rod)"/><rect x="0" y="-12" width="6" height="24" rx="2" fill="url(#rod)"/>`;
    for (const [p, st] of all) { const [c, d, t] = PLATE[p], ww = t * k, hh = H * d;
      q += `<g class="pl ${st === 'on' ? 'on' : st === 'off' ? 'off' : ''}"><rect x="${f1(x)}" y="${f1(-hh / 2)}" width="${f1(ww)}" height="${f1(hh)}" rx="${f1(Math.min(3.5, ww / 3))}" fill="${c}"/><rect x="${f1(x)}" y="${f1(-hh / 2)}" width="${f1(ww)}" height="${f1(hh)}" rx="${f1(Math.min(3.5, ww / 3))}" fill="url(#cyl)"/></g>`;
      if (st !== 'off') x += ww + 1.5 * k; }
    if (ps.length) q += `<rect class="clip" x="${f1(x)}" y="-9.5" width="9" height="19" rx="2.5" fill="url(#rod)"/>`.replace(/\.5/g, '.5');
    q += '</g>';
    const at = `translate(${cx} ${f1(cy - drop / 2)})`;
    return `<g transform="${at}">${q}</g><g transform="${at} scale(-1 1)">${q}</g>`;
  }
  if (kit === 'db') {
    const hh = 64 + 64 * Math.pow(Math.min(1, w / 50), .45), ww = Math.min(78, hh * .72), c = hh * .2, x0 = (gap ? gap / 2 + 4 : 14) + 10;
    const hd = l => `<rect x="${l < 0 ? -x0 : x0 - 14}" y="-6" width="14" height="12" fill="url(#rod)"/><g transform="translate(${f1(l < 0 ? -x0 - ww : x0)} ${f1(-hh / 2)})"><path d="M${f1(c)} 0H${f1(ww - c)}L${f1(ww)} ${f1(c)}V${f1(hh - c)}L${f1(ww - c)} ${f1(hh)}H${f1(c)}L0 ${f1(hh - c)}V${f1(c)}Z" fill="#46484F"/><path d="M${f1(c)} 0H${f1(ww - c)}L${f1(ww)} ${f1(c)}V${f1(hh * .27)}H0V${f1(c)}Z" fill="#fff" opacity=".1"/><path d="M0 ${f1(hh * .73)}H${f1(ww)}V${f1(hh - c)}L${f1(ww - c)} ${f1(hh)}H${f1(c)}L0 ${f1(hh - c)}Z" opacity=".3"/><text x="${f1(ww / 2)}" y="${f1(hh / 2 + 6)}" text-anchor="middle" fill="#fff" font-size="17" font-weight="700">${num(w)}</text></g>`;
    return `<g transform="translate(${cx} ${cy})">${gap ? '' : `<rect x="-14" y="-5" width="28" height="10" fill="url(#rod)"/>`}${hd(-1)}${hd(1)}</g>`;
  }
  if (kit === 'stack') {
    // The weight stack: the plates above the pin are the ones you lift.
    const n = 13, each = w > 130 ? 15 : w > 65 ? 10 : 5, k = Math.max(1, Math.min(n, Math.round(w / each))), ph = Math.min(8.4, (h - 40) / n), W = 58, x0 = gap ? gap / 2 + 22 : 24, up = 9, top = cy - n * ph / 2 + 2;
    const st = l => { const x = l < 0 ? -x0 - W : x0; let q = `<rect x="${x + 11}" y="${f1(top - 34)}" width="3" height="${f1(n * ph + 40)}" fill="#8b8d96"/><rect x="${x + W - 14}" y="${f1(top - 34)}" width="3" height="${f1(n * ph + 40)}" fill="#8b8d96"/><rect x="${x + W / 2 - 1}" y="${f1(top - 34)}" width="2" height="${f1(34 - up)}" fill="var(--soft)"/>`; for (let i = 0; i < n; i++) { const on = i < k, y = top + i * ph - (on ? up : 0); q += `<rect x="${x}" y="${f1(y)}" width="${W}" height="${f1(ph - 1.4)}" rx="1.6" fill="${on ? '#5A5D65' : '#8f929a'}" opacity="${on ? 1 : .38}"/>${on ? `<rect x="${x}" y="${f1(y)}" width="${W}" height="1.6" rx=".8" fill="#fff" opacity=".25"/>` : ''}`; } const y = top + (k - 1) * ph - up + ph / 2 - .7; return q + `<rect x="${l < 0 ? x + W - 4 : x - 12}" y="${f1(y - 1.6)}" width="16" height="3.2" rx="1.6" fill="#E9B93B"/><circle cx="${l < 0 ? x + W + 12 : x - 12}" cy="${f1(y)}" r="3.8" fill="#E9B93B"/>`; };
    return `<g transform="translate(${cx} ${cy})"><g transform="translate(0 ${-cy + 8})">${st(-1)}${st(1)}</g></g>`;
  }
  if (kit === 'body' && o.l !== undefined) { const t = (x, a, b) => `<text x="${x}" y="${cy + 4}" text-anchor="middle" font-size="30" font-weight="700" letter-spacing="-1" fill="var(--ink)">${a}</text><text x="${x}" y="${cy + 24}" text-anchor="middle" font-size="13" fill="var(--soft)">${b}</text>`; return t(52, o.l, 'last time') + t(338, o.r, 'to beat'); }
  return '';
}
/** Pairs the old and new plates, so new ones slide on and old ones slide off. */
function merge(a, b) { const l = [...a], out = []; for (const p of b) { const i = l.indexOf(p); if (i < 0) out.push([p, 'on']); else { l.splice(i, 1); out.push([p, 'in']); } } return [...out, ...l.map(p => [p, 'off'])]; }

/** One plate seen at an angle, for the week bar and the setup. x is the middle of its near face. */
function disc(x, cy, r, c, o = {}) {
  const rx = r * .2, t = o.t ?? 24, id = o.ghost;
  if (id) return `<g class="ghost"><path d="M${x - t} ${cy - r}A${rx} ${r} 0 0 0 ${x - t} ${cy + r}H${x}A${rx} ${r} 0 0 0 ${x} ${cy - r}Z" fill="none" stroke="var(--soft)" stroke-width="1.5" stroke-dasharray="4 5"/><ellipse cx="${x}" cy="${cy}" rx="${rx}" ry="${r}" fill="none" stroke="var(--soft)" stroke-width="1.5" stroke-dasharray="4 5"/></g>`;
  return `<path d="M${x - t} ${cy - r}A${rx} ${r} 0 0 0 ${x - t} ${cy + r}H${x}V${cy - r}Z" fill="${c}"/><path d="M${x - t} ${cy - r}A${rx} ${r} 0 0 0 ${x - t} ${cy + r}H${x}V${cy - r}Z" fill="url(#cyl)"/>
  <ellipse cx="${x}" cy="${cy}" rx="${rx}" ry="${r}" fill="${c}"/><ellipse cx="${x}" cy="${cy}" rx="${rx}" ry="${r}" fill="url(#face)"/><ellipse cx="${x}" cy="${cy}" rx="${f1(rx * .86)}" ry="${f1(r * .86)}" fill="none" stroke="#000" stroke-opacity=".22" stroke-width="2"/><ellipse cx="${x}" cy="${cy}" rx="${f1(rx * .4)}" ry="${f1(r * .4)}" fill="#000" fill-opacity=".16"/><ellipse cx="${x}" cy="${cy}" rx="${f1(rx * .26)}" ry="${f1(r * .26)}" fill="url(#rod)"/>`;
}
const DAYC = ['#DB4A42', '#3F7FE8', '#E9B93B', '#3DA35D', '#DB4A42', '#3F7FE8'];
/** The week as one end of a bar: a plate for each workout. days: [{label, done, now}] */
function weekBar(days, o = {}) {
  const W = 390, h = o.h || 214, cy = h / 2 - 12, r = Math.min(88, cy - 4), n = days.length, x0 = 86, pitch = Math.min(74, (W - x0 - 30) / Math.max(1, n - 1 || 1)), P = n > 4 ? (W - x0 - 34) / (n - 1) : pitch;
  let s = `<rect x="-10" y="${cy - 8}" width="60" height="16" fill="url(#rod)"/><rect x="44" y="${cy - 26}" width="12" height="52" rx="3" fill="url(#rod)"/><rect x="54" y="${cy - 11}" width="${W - 54 - 12}" height="22" rx="4" fill="url(#rod)"/>`;
  days.forEach((d, i) => { const x = f1(x0 + i * P), t = n > 5 ? 18 : 24; s += `<g class="wp ${d.fresh ? 'fresh' : ''}" style="--i:${i}">${disc(x, cy, r, DAYC[i % 6], { ghost: !d.done, t })}${d.done ? `<path d="M${x} ${cy - 11}H${Math.min(W - 12, x + P - t - r * .2)}V${cy + 11}H${x}A4.5 11 0 0 0 ${x} ${cy - 11}Z" fill="url(#rod)"/>`.replace('4.5', '4.5') : ''}</g><text x="${x - t / 2}" y="${h - 6}" text-anchor="middle" font-size="13" font-weight="${d.now ? 700 : 500}" fill="var(--${d.now ? 'ink' : 'soft'})">${d.label}</text>`; });
  return `<svg class="week" viewBox="0 0 ${W} ${h}" role="img" aria-label="${days.filter(d => d.done).length} of ${n} workouts done this week">${s}</svg>`;
}
/** A plate from the front, for the plates your gym has. */
const coin = (p, on) => { const [c, d] = PLATE[p], r = 20 + 22 * d; return `<svg viewBox="0 0 88 88" aria-hidden="true"><g ${on ? '' : 'class="ghost"'}><circle cx="44" cy="44" r="${f1(r)}" fill="${on ? c : 'none'}" ${on ? '' : 'stroke="var(--soft)" stroke-width="1.5" stroke-dasharray="4 5"'}/>${on ? `<circle cx="44" cy="44" r="${f1(r)}" fill="url(#face)"/><circle cx="44" cy="44" r="${f1(r * .84)}" fill="none" stroke="#000" stroke-opacity=".2" stroke-width="1.5"/><circle cx="44" cy="44" r="6.5" fill="var(--bg)"/>` : ''}<text x="44" y="${f1(44 - r * .42)}" text-anchor="middle" font-size="${p < 2 ? 10 : 12}" font-weight="700" fill="${on ? inkOn(p) : 'var(--soft)'}">${p}</text></g></svg>`; };

/* ---------- foods, seen from above, in a 100 box ---------- */
const seed = s => () => (s = (s * 16807) % 2147483647) / 2147483647;
const dots = (n, r, R, c, k = 7) => { const q = seed(k * 97 + n); let s = ''; for (let i = 0; i < n; i++) { const a = i * 2.4, d = R * Math.sqrt((i + .5) / n); s += `<ellipse cx="${f1(50 + d * Math.cos(a) + q() * 3)}" cy="${f1(50 + d * Math.sin(a) + q() * 3)}" rx="${r}" ry="${f1(r * (.6 + q() * .4))}" transform="rotate(${Math.round(q() * 180)} ${f1(50 + d * Math.cos(a))} ${f1(50 + d * Math.sin(a))})" fill="${c}"/>`; } return s; };
const ART = {
  bowl: (c, g) => `<circle cx="50" cy="50" r="48" fill="#C9CCD2"/><circle cx="50" cy="50" r="48" fill="url(#face)"/><circle cx="50" cy="50" r="42" fill="#8d9098"/><circle cx="50" cy="50.5" r="40" fill="${c}"/><path d="M14 42a37 37 0 0 1 60-21" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="3" stroke-linecap="round"/>${dots(13, 4.2, 30, g)}`,
  roti: () => `<circle cx="50" cy="50" r="47" fill="#DDB27A"/><circle cx="50" cy="50" r="47" fill="url(#face)"/><circle cx="50" cy="50" r="41" fill="#E6C08B"/>${dots(15, 4.6, 34, '#A9713A', 3)}${dots(9, 2, 38, '#7A4A22', 5)}`,
  rice: () => `<circle cx="50" cy="50" r="46" fill="#ECEAE2"/>${dots(70, 3.4, 42, '#FFFEFA', 2)}${dots(40, 3, 42, '#DEDACD', 9)}`,
  idli: () => [[34, 36], [66, 38], [49, 67]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="24" fill="#E4DFD0"/><circle cx="${x - 1}" cy="${y - 1.5}" r="22" fill="#F8F5EC"/>`).join(''),
  dosa: () => `<path d="M8 62C20 24 60 8 92 14 88 46 56 86 18 84 10 80 6 72 8 62Z" fill="#D59A4C"/><path d="M14 66C28 34 60 18 86 20 78 48 50 76 22 78Z" fill="#E3B063"/><path d="M20 72C36 46 60 28 84 22" stroke="#B87A32" stroke-width="2" fill="none"/>`,
  bread: () => `<path d="M14 34c0-14 14-20 36-20s36 6 36 20c0 8-5 11-5 14v30c0 5-3 8-8 8H27c-5 0-8-3-8-8V48c0-3-5-6-5-14Z" fill="#A9713A"/><path d="M20 35c0-9 11-15 30-15s30 6 30 15c0 6-5 8-5 12v28c0 3-2 5-5 5H30c-3 0-5-2-5-5V47c0-4-5-6-5-12Z" fill="#DDB681"/>${dots(18, 1.7, 26, '#B98A50', 4)}`,
  pasta: () => `<circle cx="50" cy="50" r="45" fill="#E9CE86"/>${[...Array(8)].map((_, i) => `<path d="M${50 + 38 * Math.cos(i * .8)} ${50 + 38 * Math.sin(i * .8)}Q50 50 ${50 + 36 * Math.cos(i * .8 + 2.1)} ${50 + 36 * Math.sin(i * .8 + 2.1)}" stroke="${i % 2 ? '#F6E2A6' : '#D2B05F'}" stroke-width="5" fill="none" stroke-linecap="round"/>`).join('')}`,
  egg: () => `<ellipse cx="50" cy="50" rx="36" ry="45" fill="#E9E6DD"/><ellipse cx="49" cy="49" rx="33" ry="42" fill="#FFFDF7"/><circle cx="50" cy="55" r="18" fill="#EDB02E"/><circle cx="46" cy="51" r="6" fill="#F7CE66"/>`,
  omelette: () => `<path d="M6 54C6 30 34 14 62 18s34 26 30 42-24 26-48 24S6 74 6 54Z" fill="#DDA431"/><path d="M12 52C14 34 38 22 60 24s28 20 25 33-20 21-41 19-33-10-32-24Z" fill="#F0C253"/>${dots(10, 3, 26, '#5F8F3E', 6)}`,
  chicken: () => `<path d="M20 78C4 62 10 28 38 14s50 2 50 26-20 34-38 42c-12 6-22 4-30-4Z" fill="#B9733A"/><path d="M24 72C12 58 18 32 41 21s39 3 39 21-17 28-33 35c-9 4-17 2-23-5Z" fill="#DDA365"/><path d="M34 34 56 60M46 27 68 53M27 46 45 68" stroke="#8E5122" stroke-width="4" stroke-linecap="round"/>`,
  salmon: () => `<path d="M8 40C30 14 74 12 94 34c2 18-10 40-34 48S10 74 8 40Z" fill="#E8764F"/>${[0, 1, 2, 3].map(i => `<path d="M${24 + i * 16} ${28 - i}q10 22 ${-2} ${48 - i * 3}" stroke="#F7B79C" stroke-width="3.5" fill="none"/>`.replace('3.5', '3.5')).join('')}`,
  broccoli: () => `${[[32, 34], [62, 30], [48, 56], [74, 56], [26, 62]].map(([x, y]) => `<path d="M${x} ${y}L52 88" stroke="#8DB35C" stroke-width="8"/>`).join('')}${[[32, 34], [62, 30], [48, 54], [74, 56], [26, 60]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="18" fill="#3F7A35"/><circle cx="${x - 5}" cy="${y - 5}" r="9" fill="#5B9A48"/><circle cx="${x + 7}" cy="${y + 1}" r="6" fill="#4E8B3F"/>`).join('')}`,
  cucumber: () => [[30, 32], [64, 28], [44, 62], [76, 62]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="21" fill="#4E8B3F"/><circle cx="${x}" cy="${y}" r="18" fill="#DDEBBE"/><circle cx="${x}" cy="${y}" r="9" fill="#C6DB9C"/>`).join(''),
  avocado: () => `<path d="M50 5c16 0 18 22 26 38s8 52-26 52-34-36-26-52S34 5 50 5Z" fill="#3E5B2A"/><path d="M50 11c12 0 14 20 21 35s6 43-21 43-28-28-21-43S38 11 50 11Z" fill="#CBD977"/><circle cx="50" cy="64" r="16" fill="#7A4A22"/><circle cx="45" cy="59" r="5" fill="#A87444"/>`,
  potato: () => `<path d="M8 54C8 30 32 16 58 18s36 20 34 38-22 28-46 28S8 76 8 54Z" fill="#B98A50"/><path d="M26 50q24-14 48 0-24 16-48 0Z" fill="#F4E3A8"/>${dots(9, 1.6, 34, '#8A6233', 8)}`,
  banana: () => `<path d="M12 28c6 34 34 52 70 44 5-1 8 4 4 8C54 100 6 78 4 34c0-8 7-12 8-6Z" fill="#E7BF33"/><path d="M12 30c8 34 36 50 70 44" stroke="#C79A1B" stroke-width="3" fill="none"/><path d="M5 30l6-8 5 7ZM83 74l9-3 1 6-7 5Z" fill="#5E4318"/>`,
  apple: () => `<path d="M50 24c12-10 42-6 42 26 0 24-18 44-42 44S8 74 8 50c0-32 30-36 42-26Z" fill="#C63D35"/><path d="M20 46c0-12 8-18 16-18" stroke="#F0958D" stroke-width="5" stroke-linecap="round" fill="none"/><path d="M50 26q-2-12 5-19" stroke="#5E4318" stroke-width="4" stroke-linecap="round" fill="none"/><path d="M56 15q14-8 22 2-12 8-22-2Z" fill="#5B9A48"/>`,
  orange: () => `<circle cx="50" cy="50" r="45" fill="#E08A25"/><circle cx="50" cy="50" r="39" fill="#F8E7C9"/>${[...Array(9)].map((_, i) => `<path d="M50 50 ${f1(50 + 35 * Math.cos(i * .698))} ${f1(50 + 35 * Math.sin(i * .698))}A35 35 0 0 1 ${f1(50 + 35 * Math.cos(i * .698 + .6))} ${f1(50 + 35 * Math.sin(i * .698 + .6))}Z" fill="#F2A23C"/>`).join('')}`,
  berries: () => { let s = ''; for (let i = 0; i < 14; i++) { const a = i * 2.4, d = 38 * Math.sqrt((i + .4) / 14), x = f1(50 + d * Math.cos(a)), y = f1(50 + d * Math.sin(a)); s += `<circle cx="${x}" cy="${y}" r="11.5" fill="#33437A"/><circle cx="${x - 3}" cy="${y - 3}" r="4" fill="#6B7DB8"/>`.replace('11.5', '11.5'); } return s; },
  nuts: () => { let s = ''; for (let i = 0; i < 11; i++) { const a = i * 2.4, d = 37 * Math.sqrt((i + .4) / 11), x = f1(50 + d * Math.cos(a)), y = f1(50 + d * Math.sin(a)); s += `<g transform="rotate(${i * 47} ${x} ${y})"><path d="M${x} ${y - 14}c11 6 11 20 0 28-11-8-11-22 0-28Z" fill="#A9682E"/><path d="M${x} ${y - 9}v17" stroke="#7E4A1C" stroke-width="2"/></g>`; } return s; },
  cubes: (c, d) => [[16, 14], [46, 10], [70, 30], [20, 44], [48, 42], [34, 70], [64, 66]].map(([x, y], i) => `<g transform="rotate(${i * 13 - 30} ${x + 11} ${y + 11})"><rect x="${x}" y="${y + 3}" width="24" height="24" rx="3" fill="${d}"/><rect x="${x}" y="${y}" width="24" height="23" rx="3" fill="${c}"/></g>`).join(''),
  glass: c => `<circle cx="50" cy="50" r="46" fill="#D5DADF"/><circle cx="50" cy="50" r="46" fill="url(#face)"/><circle cx="50" cy="50" r="40" fill="#A8AEB5"/><circle cx="50" cy="51" r="38" fill="${c}"/><path d="M19 42a33 33 0 0 1 42-24" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="4" stroke-linecap="round"/>`,
};
const food = art => { const [k, a, b] = art.split(':'); return (ART[k] || ART.roti)(a, b).replace(/(\.\d)00(?=\D)/g, '$1'); };
const foodPic = (art, s = 44) => `<svg class="food" width="${s}" height="${s}" viewBox="0 0 100 100" aria-hidden="true">${food(art)}</svg>`;

/* ---------- charts ---------- */
const path = pts => pts.map(([x, y], i) => (i ? 'L' : 'M') + f1(x) + ' ' + f1(y)).join('');
/** A smooth line that never goes above or below the real points (monotone cubic). */
function curve(P) { const n = P.length; if (n < 3) return path(P); const d = [], m = []; for (let i = 0; i < n - 1; i++) d.push((P[i + 1][1] - P[i][1]) / (P[i + 1][0] - P[i][0] || 1)); m[0] = d[0]; m[n - 1] = d[n - 2]; for (let i = 1; i < n - 1; i++) m[i] = d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]); let s = `M${f1(P[0][0])} ${f1(P[0][1])}`; for (let i = 0; i < n - 1; i++) { const h = (P[i + 1][0] - P[i][0]) / 3; s += `C${f1(P[i][0] + h)} ${f1(P[i][1] + m[i] * h)} ${f1(P[i + 1][0] - h)} ${f1(P[i + 1][1] - m[i + 1] * h)} ${f1(P[i + 1][0])} ${f1(P[i + 1][1])}`; } return s; }
/** A line that starts at the screen edge. pts: [{x: 0..1, v, label}] */
function lineChart(pts, o = {}) {
  const W = 390, h = o.h || 200, vs = pts.map(p => p.v), lo0 = Math.min(...vs), hi0 = Math.max(...vs), pad = Math.max((hi0 - lo0) * .16, hi0 * .01, .5), lo = lo0 - pad, hi = hi0 + pad, Y = v => h - 34 - (v - lo) / (hi - lo) * (h - 52);
  // With o.trend the line is the average of nearby readings, and each reading is a small dot.
  const P = pts.map(p => [p.x * (W - 24), Y(p.v)]), L = o.trend ? P.map(([x], i) => { const l = P.slice(Math.max(0, i - 2), i + 3); return [x, l.reduce((a, q) => a + q[1], 0) / l.length]; }) : P, last = L.at(-1);
  return { svg: `<svg class="chart" viewBox="0 0 ${W} ${h}" role="img" aria-label="${o.label || ''}">${o.trend ? P.map(([x, y]) => `<circle cx="${f1(x)}" cy="${f1(y)}" r="2.6" fill="var(--bar)"/>`).join('') : ''}<path class="ln" pathLength="1" d="${curve(L)}" fill="none" stroke="var(--ink)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><circle class="end" cx="${f1(last[0])}" cy="${f1(last[1])}" r="6" fill="var(--ink)" stroke="var(--bg)" stroke-width="3"/><g class="cur"><line y1="4" y2="${h - 26}" stroke="var(--ink)" stroke-width="1" opacity=".35" x1="0" x2="0"/><circle r="7" fill="var(--ink)" stroke="var(--bg)" stroke-width="3" cy="0"/></g><text x="20" y="${h - 6}" class="ax">${pts[0].label}</text><text x="${W - 20}" y="${h - 6}" class="ax" text-anchor="end">${pts.at(-1).label}</text></svg>`, P, W };
}
/** Bars: the newest is in ink, the rest lighter. target draws one line. */
function barChart(pts, o = {}) {
  const W = 390, h = o.h || 180, hi = Math.max(...pts.map(p => p.v || 0), o.target || 0) * 1.08 || 1, n = pts.length, step = (W - 40) / n, w = Math.max(3, step * (n > 20 ? .6 : .68)), Y = v => h - 26 - v / hi * (h - 40), P = pts.map((p, i) => [20 + step * (i + .5), Y(p.v || 0)]);
  return { svg: `<svg class="chart" viewBox="0 0 ${W} ${h}" role="img" aria-label="${o.label || ''}">${pts.map((p, i) => p.v ? `<rect class="br" style="--i:${i / n}" x="${f1(P[i][0] - w / 2)}" y="${f1(P[i][1])}" width="${f1(w)}" height="${f1(h - 26 - P[i][1])}" rx="${f1(Math.min(4, w / 3))}" fill="${i === n - 1 ? 'var(--ink)' : 'var(--bar)'}"/>` : `<circle cx="${f1(P[i][0])}" cy="${h - 28}" r="1.5" fill="var(--soft)"/>`).join('')}${o.target ? `<line x1="20" x2="${W - 20}" y1="${f1(Y(o.target))}" y2="${f1(Y(o.target))}" stroke="var(--ink)" stroke-width="1.5" stroke-dasharray="2 5" stroke-linecap="round"/>` : ''}<text x="20" y="${h - 6}" class="ax">${pts[0].label}</text><text x="${W - 20}" y="${h - 6}" class="ax" text-anchor="end">${pts.at(-1).label}</text></svg>`, P, W };
}
/** Chalk tally marks, a little uneven, as drawn by hand. */
function tally(n, o = {}) { const q = seed(n * 31 + (o.k || 7)); let s = '', x = 4; for (let g = 0; g < Math.ceil(n / 5); g++) { const c = Math.min(5, n - g * 5), x0 = x; for (let i = 0; i < Math.min(4, c); i++) { s += `<path class="tk" style="--i:${g * 5 + i}" pathLength="1" d="M${f1(x + q() * 1.6)} ${f1(3 + q() * 2)}L${f1(x + q() * 2 - 1)} ${f1(25 + q() * 2)}"/>`; x += 7.5; } if (c === 5) s += `<path class="tk" style="--i:${g * 5 + 4}" pathLength="1" d="M${f1(x0 - 4)} ${f1(21 + q() * 2)}L${f1(x - 2)} ${f1(5 + q() * 2)}"/>`; x += 7; } return `<svg class="tally" width="${x}" height="30" viewBox="0 0 ${x} 30" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" aria-hidden="true">${s}</svg>`; }
/** The logo: a loaded bar that rises in the middle. */
const LOGO = (s = 72) => `<svg class="logo" width="${s}" height="${s * .56}" viewBox="0 36 128 68" aria-hidden="true"><path pathLength="1" class="lb" d="M3 70H35C48 70 49 53 64 53S80 70 93 70H125" fill="none" stroke="currentColor" stroke-width="11" stroke-linecap="round"/><g fill="currentColor"><rect class="lp" x="7" y="53" width="10" height="34" rx="5"/><rect class="lp" x="20" y="40" width="15" height="60" rx="7.5"/><rect class="lp" x="93" y="40" width="15" height="60" rx="7.5"/><rect class="lp" x="111" y="53" width="10" height="34" rx="5"/></g></svg>`;
