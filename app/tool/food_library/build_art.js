// The food drawings, seen from above in a 100 box. The art is the accepted
// prototype's (handbook/reviews/2026-12-22-chalk-prototype/draw.js), with a
// few more kinds for the app's own foods.
//
//   node tool/food_library/build_art.js   writes lib/features/meal/food_art_data.dart
//
// Run it again after a change to assets/foods/foods.json (test/food_art_test.dart
// checks this).
//
// Two colours can be passed to some kinds; in the output they are %1 and %2.
const f1 = n => +n.toFixed(1);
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
  berries: (c = '#33437A', d2 = '#6B7DB8') => { let s = ''; for (let i = 0; i < 14; i++) { const a = i * 2.4, d = 38 * Math.sqrt((i + .4) / 14), x = f1(50 + d * Math.cos(a)), y = f1(50 + d * Math.sin(a)); s += `<circle cx="${x}" cy="${y}" r="11.5" fill="${c}"/><circle cx="${x - 3}" cy="${y - 3}" r="4" fill="${d2}"/>`.replace('11.5', '11.5'); } return s; },
  nuts: () => { let s = ''; for (let i = 0; i < 11; i++) { const a = i * 2.4, d = 37 * Math.sqrt((i + .4) / 11), x = f1(50 + d * Math.cos(a)), y = f1(50 + d * Math.sin(a)); s += `<g transform="rotate(${i * 47} ${x} ${y})"><path d="M${x} ${y - 14}c11 6 11 20 0 28-11-8-11-22 0-28Z" fill="#A9682E"/><path d="M${x} ${y - 9}v17" stroke="#7E4A1C" stroke-width="2"/></g>`; } return s; },
  cubes: (c, d) => [[16, 14], [46, 10], [70, 30], [20, 44], [48, 42], [34, 70], [64, 66]].map(([x, y], i) => `<g transform="rotate(${i * 13 - 30} ${x + 11} ${y + 11})"><rect x="${x}" y="${y + 3}" width="24" height="24" rx="3" fill="${d}"/><rect x="${x}" y="${y}" width="24" height="23" rx="3" fill="${c}"/></g>`).join(''),
  glass: c => `<circle cx="50" cy="50" r="46" fill="#D5DADF"/><circle cx="50" cy="50" r="46" fill="url(#face)"/><circle cx="50" cy="50" r="40" fill="#A8AEB5"/><circle cx="50" cy="51" r="38" fill="${c}"/><path d="M19 42a33 33 0 0 1 42-24" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="4" stroke-linecap="round"/>`,
  // Added for the app's own food list, in the same style.
  tomato: () => [[34, 34], [68, 40], [44, 69]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="25" fill="#B8382C"/><circle cx="${x}" cy="${y}" r="21" fill="#E0604A"/>${[0, 1, 2, 3, 4].map(i => `<ellipse cx="${f1(x + 12 * Math.cos(i * 1.257))}" cy="${f1(y + 12 * Math.sin(i * 1.257))}" rx="5.4" ry="4" transform="rotate(${Math.round(i * 72)} ${f1(x + 12 * Math.cos(i * 1.257))} ${f1(y + 12 * Math.sin(i * 1.257))})" fill="#F2A07C"/>`).join('')}`).join(''),
  carrot: () => [[30, 30], [66, 26], [47, 55], [80, 58], [22, 66], [58, 82]].map(([x, y], i) => `<circle cx="${x}" cy="${y}" r="${17 - i % 3}" fill="#D9701F"/><circle cx="${x}" cy="${y}" r="${13.5 - i % 3}" fill="#EE8F3C"/><circle cx="${x}" cy="${y}" r="5" fill="#F5AE62"/>`).join(''),
  leaves: (c = '#3F7A35', d = '#5B9A48') => [[30, 34, -30], [64, 28, 25], [48, 54, 0], [74, 62, 50], [26, 68, -55], [52, 80, 10]].map(([x, y, a], i) => `<g transform="rotate(${a} ${x} ${y})"><path d="M${x} ${y - 24}C${x + 21} ${y - 14} ${x + 18} ${y + 14} ${x} ${y + 24}C${x - 18} ${y + 14} ${x - 21} ${y - 14} ${x} ${y - 24}Z" fill="${i % 2 ? c : d}"/><path d="M${x} ${y - 17}V${y + 21}" stroke="#A9C973" stroke-width="2.2" fill="none"/></g>`).join(''),
  samosa: (c = '#D59A4C', d = '#B87A32') => [[28, 36, -14], [66, 58, 20]].map(([x, y, a]) => `<g transform="rotate(${a} ${x} ${y})"><path d="M${x} ${y - 30}Q${x + 6} ${y - 30} ${x + 10} ${y - 22}L${x + 28} ${y + 16}Q${x + 30} ${y + 24} ${x + 21} ${y + 24}H${x - 21}Q${x - 30} ${y + 24} ${x - 28} ${y + 16}L${x - 10} ${y - 22}Q${x - 6} ${y - 30} ${x} ${y - 30}Z" fill="${d}"/><path d="M${x} ${y - 24}L${x + 21} ${y + 17}H${x - 21}Z" fill="${c}"/></g>`).join(''),
  balls: (c = '#D9953A', d = '#F0BE6C') => [[32, 34], [66, 32], [49, 63]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="21" fill="${c}"/><circle cx="${x - 6}" cy="${y - 7}" r="8" fill="${d}"/>`).join(''),
  rings: (c = '#B9733A', d = '#DDA365') => [[33, 35], [67, 37], [49, 69]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="15" fill="none" stroke="${c}" stroke-width="14"/><circle cx="${x}" cy="${y}" r="16" fill="none" stroke="${d}" stroke-width="6"/>`).join(''),
  sticks: (c = '#5B8F3E', d = '#82B45C') => [[12, 22, 78, 14], [18, 40, 88, 32], [10, 56, 80, 54], [20, 72, 90, 70], [16, 88, 76, 86]].map(([a, b, e, f]) => `<path d="M${a} ${b}Q50 ${(b + f) / 2 + 8} ${e} ${f}" stroke="${c}" stroke-width="11" stroke-linecap="round" fill="none"/><path d="M${a + 2} ${b - 1}Q50 ${(b + f) / 2 + 6} ${e - 2} ${f - 1}" stroke="${d}" stroke-width="4" stroke-linecap="round" fill="none"/>`).join(''),
  wedge: (c = '#EE9A33', d = '#D9701F') => [[8, 40], [22, 66]].map(([x, y]) => `<path d="M${x} ${y}Q${x + 34} ${y + 34} ${x + 68} ${y - 18}Q${x + 36} ${y - 2} ${x} ${y}Z" fill="${d}"/><path d="M${x + 6} ${y + 2}Q${x + 34} ${y + 24} ${x + 62} ${y - 12}Q${x + 34} ${y + 3} ${x + 6} ${y + 2}Z" fill="${c}"/>`).join(''),
};

const foods = JSON.parse(require('fs').readFileSync(require('path').join(__dirname, '../../assets/foods/foods.json'), 'utf8')).foods;
const twoColours = ['bowl', 'cubes', 'berries', 'leaves', 'samosa', 'balls', 'rings', 'sticks', 'wedge'], oneColour = ['glass'];
const out = Object.entries(ART).map(([k, fn]) => {
  const svg = twoColours.includes(k) ? fn('%1', '%2') : oneColour.includes(k) ? fn('%1') : fn();
  if (/undefined|NaN/.test(svg)) throw new Error(`${k} has a missing value`);
  return `  '${k}':\n      '${svg.replace(/\n\s*/g, '')}',`;
});
require('fs').writeFileSync(require('path').join(__dirname, '../../lib/features/meal/food_art_data.dart'), `// Written by tool/food_library/build_art.js. Do not edit by hand.

/// The food drawings as SVG shapes in a 100 box. %1 and %2 stand for the
/// colours of one food.
const foodArtShapes = <String, String>{
${out.join('\n')}
};

/// The id of every food in the app's list by its name, so a logged food gets
/// its own drawing before the list is loaded.
const foodIds = <String, String>{
${foods.map(f => `  ${JSON.stringify(f.name).replace(/'/g, "\\'").replace(/^"|"$/g, "'")}: '${f.id}',`).join('\n')}
};
`);
console.log(out.length, 'drawings,', foods.length, 'foods');
