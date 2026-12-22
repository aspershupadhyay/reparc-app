// Training and food data, and the maths. Plans, targets, and formulas follow the app (lib/domain). History is sample data.
const DAY = 864e5, startOf = d => { const x = new Date(d); x.setHours(0, 0, 0, 0); return x; }, addDays = (d, n) => { const x = new Date(d); x.setDate(x.getDate() + n); return x; };
const weekOf = d => { const x = startOf(d); return addDays(x, -((x.getDay() + 6) % 7)); }, wday = d => (new Date(d).getDay() + 6) % 7 + 1;
const TODAY = startOf(new Date()), WD = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'], WDL = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const fmtDay = (d, o = { day: 'numeric', month: 'short' }) => new Date(d).toLocaleDateString('en-GB', o);
const daysApart = (a, b) => Math.round((startOf(a) - startOf(b)) / DAY), dayKey = d => fmtDay(d, { year: 'numeric', month: '2-digit', day: '2-digit' });

// name, kit, muscles (1 = main, .5 = helps), share of body weight for a trained man, share for a trained woman, step, how
const EX = {
  bench: ['Bench press', 'bar', { chest: 1, upperChest: .7, lowerChest: .7, triceps: .5, frontDelts: .5 }, .95, .55, 2.5, ['Lie with your eyes under the bar and your feet flat.', 'Lower the bar to the middle of your chest, elbows a little in.', 'Press up until your arms are straight.']],
  incline: ['Incline dumbbell press', 'db', { upperChest: 1, chest: .6, frontDelts: .5, triceps: .5 }, .34, .2, 2, ['Set the bench to about 30 degrees.', 'Lower the dumbbells beside your upper chest.', 'Press up and slightly in.']],
  dbbench: ['Dumbbell bench press', 'db', { chest: 1, triceps: .5, frontDelts: .5 }, .38, .22, 2, ['Lie back with the dumbbells at your chest.', 'Press up until your arms are straight.', 'Lower under control.']],
  fly: ['Cable fly', 'stack', { chest: 1, lowerChest: .6 }, .22, .13, 2.5, ['Stand between the cables, one foot forward.', 'Bring your hands together in a wide arc.', 'Return until you feel a stretch.']],
  pushup: ['Push-up', 'body', { chest: 1, triceps: .5, frontDelts: .5, abs: .4 }, 0, 0, 0, ['Hands just wider than your shoulders.', 'Lower as one straight line.', 'Push the floor away.']],
  dip: ['Dip', 'body', { lowerChest: 1, triceps: 1, frontDelts: .4 }, 0, 0, 0, ['Start with straight arms on the bars.', 'Lower until your upper arms are level.', 'Press back up.']],
  row: ['Barbell row', 'bar', { upperBack: 1, lats: 1, rearDelts: .5, biceps: .5, lowerBack: .4 }, .8, .48, 2.5, ['Hinge at the hips with a flat back.', 'Pull the bar to your lower ribs.', 'Lower until your arms are straight.']],
  pulldown: ['Lat pulldown', 'stack', { lats: 1, upperBack: .5, biceps: .5 }, .78, .52, 2.5, ['Sit with your thighs under the pads.', 'Pull the bar to your upper chest.', 'Let it rise until your arms are straight.']],
  cablerow: ['Seated cable row', 'stack', { upperBack: 1, lats: .8, biceps: .5 }, .72, .48, 2.5, ['Sit tall with soft knees.', 'Pull the handle to your waist.', 'Reach forward without rounding.']],
  dbrow: ['One-arm dumbbell row', 'db', { lats: 1, upperBack: .8, biceps: .5 }, .4, .24, 2, ['Put one hand and knee on the bench.', 'Pull the dumbbell to your hip.', 'Lower until you feel a stretch.']],
  pullup: ['Pull-up', 'body', { lats: 1, upperBack: .6, biceps: .6 }, 0, 0, 0, ['Hang with straight arms.', 'Pull until your chin is over the bar.', 'Lower all the way.']],
  facepull: ['Face pull', 'stack', { rearDelts: 1, traps: .6, upperBack: .4 }, .3, .2, 2.5, ['Set the rope at face height.', 'Pull to your forehead, elbows high.', 'Return slowly.']],
  ohp: ['Overhead press', 'bar', { frontDelts: 1, sideDelts: .6, triceps: .6 }, .6, .36, 2.5, ['Hold the bar at your collarbones.', 'Press straight up, head back out of the way.', 'Finish with the bar over your mid-foot.']],
  dbpress: ['Seated dumbbell press', 'db', { frontDelts: 1, sideDelts: .6, triceps: .5 }, .26, .15, 2, ['Sit tall with the dumbbells at your ears.', 'Press up without arching.', 'Lower to ear height.']],
  lateral: ['Lateral raise', 'db', { sideDelts: 1 }, .13, .08, 1, ['Stand tall with a soft bend in your elbows.', 'Raise the dumbbells to shoulder height.', 'Lower slowly.']],
  pushdown: ['Triceps pushdown', 'stack', { triceps: 1 }, .32, .2, 2.5, ['Keep your elbows at your sides.', 'Push down until your arms are straight.', 'Return to a right angle.']],
  curl: ['Dumbbell curl', 'db', { biceps: 1, forearms: .4 }, .18, .1, 1, ['Hold your elbows still at your sides.', 'Curl up without swinging.', 'Lower all the way.']],
  hammer: ['Hammer curl', 'db', { biceps: .8, forearms: .8 }, .2, .11, 1, ['Palms face each other.', 'Curl up without swinging.', 'Lower all the way.']],
  squat: ['Back squat', 'bar', { quads: 1, glutes: .8, adductors: .5, lowerBack: .4 }, 1.2, .85, 2.5, ['Set the bar on your upper back.', 'Sit down between your hips, chest up.', 'Stand up through your whole foot.']],
  goblet: ['Goblet squat', 'db', { quads: 1, glutes: .7, abs: .3 }, .36, .26, 2, ['Hold one dumbbell at your chest.', 'Sit down between your knees.', 'Stand up tall.']],
  rdl: ['Romanian deadlift', 'bar', { hamstrings: 1, glutes: .9, lowerBack: .5 }, 1, .72, 2.5, ['Soft knees, bar close to your legs.', 'Push your hips back until you feel a stretch.', 'Stand up by driving your hips forward.']],
  deadlift: ['Deadlift', 'bar', { glutes: 1, hamstrings: .8, lowerBack: .8, traps: .5, quads: .4 }, 1.45, 1, 2.5, ['Bar over the middle of your feet.', 'Flat back, arms straight, chest up.', 'Push the floor away and stand tall.']],
  legpress: ['Leg press', 'stack', { quads: 1, glutes: .6 }, 1.9, 1.5, 5, ['Feet shoulder width on the plate.', 'Lower until your knees are at a right angle.', 'Press without locking hard.']],
  legext: ['Leg extension', 'stack', { quads: 1 }, .62, .44, 2.5, ['Line your knees up with the pivot.', 'Straighten your legs.', 'Lower slowly.']],
  legcurl: ['Leg curl', 'stack', { hamstrings: 1, calves: .3 }, .55, .4, 2.5, ['Line your knees up with the pivot.', 'Curl your heels to your seat.', 'Return slowly.']],
  split: ['Bulgarian split squat', 'db', { quads: 1, glutes: .9, adductors: .4 }, .22, .16, 2, ['Rest your back foot on the bench.', 'Drop straight down.', 'Drive up through your front foot.']],
  hipthrust: ['Hip thrust', 'bar', { glutes: 1, hamstrings: .5, abductors: .4 }, 1.25, 1.15, 5, ['Upper back on the bench, bar over your hips.', 'Drive up until your body is level.', 'Hold for a moment, then lower.']],
  abduct: ['Hip abduction', 'stack', { abductors: 1, glutes: .6 }, .6, .55, 2.5, ['Sit back with the pads outside your knees.', 'Push your knees apart.', 'Return slowly.']],
  calf: ['Standing calf raise', 'stack', { calves: 1 }, .9, .7, 5, ['Balls of your feet on the step.', 'Rise as high as you can.', 'Lower to a full stretch.']],
  crunch: ['Cable crunch', 'stack', { abs: 1, lowerAbs: .5, obliques: .4 }, .5, .32, 2.5, ['Kneel with the rope beside your head.', 'Curl your ribs to your hips.', 'Return without pulling with your arms.']],
  legraise: ['Hanging leg raise', 'body', { lowerAbs: 1, abs: .6, obliques: .3 }, 0, 0, 0, ['Hang with straight arms.', 'Lift your legs without swinging.', 'Lower slowly.']],
  bwsquat: ['Tempo squat', 'body', { quads: 1, glutes: .7 }, 0, 0, 0, ['Feet shoulder width.', 'Take three seconds down.', 'Stand up tall.']],
  invrow: ['Inverted row', 'body', { upperBack: 1, lats: .7, biceps: .5 }, 0, 0, 0, ['Lie under a low bar.', 'Pull your chest to the bar.', 'Lower with a straight body.']],
  shrimp: ['Reverse lunge', 'body', { quads: 1, glutes: .8 }, 0, 0, 0, ['Stand tall.', 'Step back and drop your knee.', 'Push back up.']],
};
const X = id => { const e = EX[id]; return { id, name: e[0], kit: e[1], m: e[2], step: e[5], how: e[6] }; };
const KIT = { bar: 'Barbell', db: 'Dumbbells', stack: 'Machine or cable', body: 'Bodyweight' };
const DAYS = {
  'Upper A': ['bench', 'row', 'ohp', 'pulldown', 'curl'], 'Lower A': ['squat', 'rdl', 'legpress', 'legcurl', 'calf'], 'Upper B': ['incline', 'pulldown', 'dbpress', 'cablerow', 'pushdown'], 'Lower B': ['deadlift', 'split', 'legext', 'hipthrust', 'crunch'],
  'Full body A': ['squat', 'bench', 'row', 'lateral', 'crunch'], 'Full body B': ['rdl', 'ohp', 'pulldown', 'hipthrust', 'curl'], 'Full body C': ['legpress', 'dbbench', 'dbrow', 'legcurl', 'pushdown'],
  Push: ['bench', 'ohp', 'incline', 'lateral', 'pushdown'], Pull: ['row', 'pulldown', 'cablerow', 'facepull', 'curl'], Legs: ['squat', 'rdl', 'legext', 'legcurl', 'calf'], 'Shoulders & arms': ['ohp', 'lateral', 'facepull', 'curl', 'pushdown'],
  'Squat + bench': ['squat', 'bench', 'cablerow', 'crunch'], 'Deadlift + press': ['deadlift', 'ohp', 'pulldown', 'legcurl'], 'Squat + bench (light)': ['squat', 'bench', 'dbrow', 'crunch'], 'Bench + press': ['bench', 'ohp', 'row', 'pushdown'], 'Squat + hinge': ['squat', 'rdl', 'legcurl', 'crunch'], 'Press + bench volume': ['ohp', 'bench', 'pulldown', 'lateral'], 'Deadlift + squat volume': ['deadlift', 'squat', 'split', 'calf'],
  'Skills A': ['pushup', 'invrow', 'bwsquat', 'legraise'], 'Skills B': ['pullup', 'dip', 'shrimp', 'legraise'], 'Skills C': ['pushup', 'pullup', 'bwsquat', 'legraise'], 'Upper skills': ['pullup', 'dip', 'invrow', 'pushup'], 'Lower skills': ['bwsquat', 'shrimp', 'legraise'], 'Upper skills B': ['dip', 'invrow', 'pushup', 'legraise'], 'Lower skills B': ['shrimp', 'bwsquat', 'legraise'], 'Skill practice': ['pullup', 'pushup', 'legraise'],
  'Strength circuit A': ['goblet', 'dbbench', 'cablerow', 'crunch'], 'Strength circuit B': ['rdl', 'dbpress', 'pulldown', 'legraise'], 'Strength circuit C': ['split', 'pushup', 'dbrow', 'crunch'], 'Cardio + core': ['legraise', 'crunch', 'bwsquat'],
};
const GOALS = { bodybuilding: ['Build muscle', 'More size across the whole body', [8, 12], 90, [2, 3, 4, 5, 6]], strength: ['Get stronger', 'Heavier squat, bench, deadlift and press', [3, 6], 180, [2, 3, 4]], aesthetic: ['Look balanced', 'Shoulders, chest and back, with a lean waist', [8, 12], 90, [2, 3, 4, 5, 6]], leanFit: ['Get lean and fit', 'Full-body strength with short cardio', [10, 15], 60, [2, 3, 4, 5, 6]], calisthenics: ['Master my bodyweight', 'Push-ups to dips, rows to pull-ups', [6, 12], 90, [2, 3, 4, 5]] };
const LEVELS = { beginner: ['New to it', 'Less than 6 months of steady training'], intermediate: ['Some experience', '6 months to 2 years'], advanced: ['Experienced', 'More than 2 years'] };
const WEEKDAYS = { 2: [1, 4], 3: [1, 3, 5], 4: [1, 2, 4, 5], 5: [1, 2, 3, 5, 6], 6: [1, 2, 3, 4, 5, 6] };
const FOODGOAL = { lose: ['Lose fat', 'About 20% under what you burn', .8, 2], maintain: ['Stay the same', 'Eat what you burn', 1, 1.6], gain: ['Build muscle', 'About 10% over what you burn', 1.1, 1.8] };
const DIETS = { nonVeg: ['Everything', 'Meat, fish, eggs, dairy and plants'], eggetarian: ['Vegetarian with eggs', 'No meat or fish'], vegetarian: ['Vegetarian', 'No meat, fish or eggs'], vegan: ['Vegan', 'Plants only'] };
const ACTIVE = { sedentary: ['Mostly sitting', 'Desk job, little walking', 1.2], light: ['Lightly active', 'Train 1–3 days a week', 1.375], moderate: ['Active', 'Train 3–5 days a week', 1.55], high: ['Very active', 'Train 6–7 days a week', 1.725], athlete: ['Hard training and a physical job', '', 1.9] };
const allows = (diet, tag) => diet === 'nonVeg' || (diet === 'eggetarian' ? tag !== 'meat' && tag !== 'fish' : diet === 'vegetarian' ? tag === 'plant' || tag === 'dairy' : tag === 'plant');

function split(goal, n, level) {
  if (goal === 'strength') return { 2: ['Squat + bench', 'Deadlift + press'], 3: ['Squat + bench', 'Deadlift + press', 'Squat + bench (light)'] }[n] || ['Bench + press', 'Squat + hinge', 'Press + bench volume', 'Deadlift + squat volume'];
  if (goal === 'calisthenics') return { 2: ['Skills A', 'Skills B'], 3: ['Skills A', 'Skills B', 'Skills C'], 4: ['Upper skills', 'Lower skills', 'Upper skills B', 'Lower skills B'] }[n] || ['Upper skills', 'Lower skills', 'Skill practice', 'Upper skills B', 'Lower skills B'];
  if (goal === 'leanFit') { const c = 'Cardio + core', a = 'Strength circuit '; return { 2: [a + 'A', a + 'B'], 3: [a + 'A', a + 'B', a + 'C'], 4: [a + 'A', c, a + 'B', a + 'C'], 5: [a + 'A', c, a + 'B', c, a + 'C'] }[n] || [a + 'A', c, a + 'B', c, a + 'C', c]; }
  const full = ['Full body A', 'Full body B', 'Full body C'], ul = ['Upper A', 'Lower A', 'Upper B', 'Lower B'], ppl = ['Push', 'Pull', 'Legs'];
  if (n === 2) return full.slice(0, 2); if (n === 3) return goal === 'bodybuilding' && level !== 'beginner' ? ppl : full; if (n === 4) return ul;
  if (goal === 'bodybuilding') return n === 5 ? ['Upper A', 'Lower A', ...ppl] : [...ppl, ...ppl];
  return n === 5 ? ['Upper A', 'Lower A', 'Shoulders & arms', 'Upper B', 'Lower B'] : [...ppl, 'Shoulders & arms', 'Upper B', 'Lower B'];
}
// One extra exercise for a chosen focus, on the days that already train near it.
const EXTRA = { Chest: 'fly', Back: 'cablerow', Shoulders: 'lateral', Arms: 'hammer', Legs: 'legext', Glutes: 'hipthrust', Core: 'legraise' };
function buildPlan(S) {
  const names = split(S.goal, S.weekdays.length, S.level), lower = d => ['squat', 'rdl', 'deadlift', 'legpress', 'goblet', 'bwsquat', 'split', 'shrimp'].some(e => DAYS[d].includes(e));
  return names.map((n, i) => { const ex = [...DAYS[n]]; for (const f of S.focus) { const e = EXTRA[f]; if (S.goal !== 'calisthenics' && !ex.includes(e) && ex.length < 7 && (['Legs', 'Glutes'].includes(f) ? lower(n) : f === 'Core' || !lower(n) || n.startsWith('Full') || n.startsWith('Strength'))) ex.push(e); } return { name: n, wd: S.weekdays[i], ex }; });
}
/* ---------- maths ---------- */
const e1 = (l, r) => r === 1 ? l : (l * (1 + r / 30) + l * 36 / (37 - r)) / 2;
const roundTo = (v, s) => s ? Math.max(s, Math.round(v / s) * s) : 0;
function targets(p) {
  const T = {}; if (p.w) T.protein = Math.round((FOODGOAL[p.food][3] + (p.diet === 'vegan' ? .2 : 0)) * p.w);
  if (p.sex && p.age && p.h && p.w) { const rest = 10 * p.w + 6.25 * p.h - 5 * p.age + (p.sex === 'm' ? 5 : -161); T.burn = rest * ACTIVE[p.activity][2]; T.kcal = Math.round(T.burn * FOODGOAL[p.food][2] / 10) * 10; T.fat = Math.round(Math.max(T.kcal * .25 / 9, .6 * p.w)); T.carbs = Math.round((T.kcal - T.protein * 4 - T.fat * 9) / 4); T.fibre = Math.round(T.kcal * .014); }
  return T;
}
function startWeight(id, p, level) { const e = EX[id], b = p.w || 68, f = p.body === 'f' ? e[4] : e[3], l = { beginner: .6, intermediate: .85, advanced: 1.05 }[level]; if (!f) return 0; return Math.max(e[1] === 'bar' ? S.bar : e[5], roundTo(b * f * l, e[5])); }

/** Sets for the exercise in this place of the day. The first ones get more. */
const setsFor = (level, i) => level === 'advanced' || (level === 'intermediate' && i < 2) ? 4 : 3, range0 = n => Array.from({ length: n }, (_, i) => i);

/* ---------- sample history ---------- */
function sampleHistory(S) {
  const plan = buildPlan(S), [lo, hi] = GOALS[S.goal][2], out = [], q = seed(4242), w0 = weekOf(TODAY); let id = 1;
  for (let wk = -12; wk <= 0; wk++) plan.forEach((d, di) => {
    const at = addDays(w0, wk * 7 + d.wd - 1); if (at >= TODAY || (wk < -5 && q() < .16)) return;
    const t = (wk + 12) / 12;
    const ex = d.ex.map((e, ei) => { const top = startWeight(e, S.p, S.level), w = top ? Math.max(EX[e][1] === 'bar' ? S.bar : 0, roundTo(top * (.86 + .14 * Math.min(1, t + (di % 2) * .04)), EX[e][5])) : 0, base = top ? hi - [2, 1, 0][(wk + 12 + ei) % 3] : lo + Math.round(t * 4); return { id: e, sets: range0(setsFor(S.level, ei)).map(i => [w, Math.max(lo - 1, base - (base === hi && wk > -2 ? 0 : i && q() < .6 ? i : 0))]) }; });
    out.push({ id: id++, date: +at + 18 * 36e5, name: d.name, min: 40 + d.ex.length * 3 + Math.round(q() * 9), ex });
  });
  return out.sort((a, b) => a.date - b.date);
}
const MENUS = { nonVeg: [['Oats', 'Milk', 'Banana'], ['Chicken breast', 'Rice', 'Broccoli'], ['Greek yogurt', 'Almonds'], ['Salmon', 'Potato', 'Cucumber'], ['Omelette', 'Bread'], ['Chicken curry', 'Rice', 'Curd'], ['Whey shake', 'Apple'], ['Dal', 'Roti', 'Roti', 'Mixed veg']], eggetarian: [['Omelette', 'Bread', 'Milk'], ['Rajma', 'Rice', 'Curd'], ['Whey shake', 'Banana'], ['Palak paneer', 'Roti', 'Roti'], ['Oats', 'Milk', 'Boiled egg'], ['Dal', 'Rice', 'Mixed veg'], ['Greek yogurt', 'Almonds'], ['Paneer', 'Roti', 'Roti', 'Cucumber']], vegetarian: [['Oats', 'Milk', 'Banana'], ['Rajma', 'Rice', 'Curd'], ['Whey shake', 'Almonds'], ['Palak paneer', 'Roti', 'Roti'], ['Poha', 'Curd'], ['Dal', 'Rice', 'Mixed veg'], ['Greek yogurt', 'Apple'], ['Paneer', 'Roti', 'Roti', 'Cucumber']], vegan: [['Oats', 'Soy milk', 'Banana'], ['Rajma', 'Rice', 'Broccoli'], ['Soy protein shake', 'Almonds'], ['Tofu', 'Roti', 'Roti', 'Mixed veg'], ['Poha', 'Soy milk'], ['Chole', 'Rice', 'Cucumber'], ['Edamame', 'Apple'], ['Tofu', 'Rice', 'Broccoli']] };
const MEALS = ['Breakfast', 'Lunch', 'Snacks', 'Dinner'];
const foodBy = n => FOODS.find(f => f[0] === n);
const val = (it, k) => { const f = foodBy(it.f), i = { kcal: 5, protein: 6, carbs: 7, fat: 8, fibre: 9 }[k]; return f[i] * f[3] * it.n / 100; };
const total = (items, k) => items.filter(i => !i.plan).reduce((a, i) => a + val(i, k), 0);
/** pick chooses one of the two menus for each meal. */
function dayMenu(S, i, k = 1, pick = () => i % 2) { const M = MENUS[S.p.diet], T = targets(S.p); let items = [0, 1, 2, 3].flatMap(m => M[m + (pick(m) ? 4 : 0)].map(f => ({ f, n: 1, meal: m }))); const sum = total(items, 'kcal'), goal = (T.kcal || 2000) * k; return items.map(x => ({ ...x, n: Math.max(.5, Math.round(goal / sum * x.n * 2) / 2) })); }
function sampleFood(S) { const log = {}, q = seed(99); for (let i = 1; i <= 89; i++) { if (q() < (i < 8 ? .02 : .14)) continue; log[dayKey(addDays(TODAY, -i))] = dayMenu(S, i, .8 + q() * .36, () => q() < .5); } const now = dayMenu(S, 0, 1).filter(x => x.meal < 2); log[dayKey(TODAY)] = now; return log; }
function sampleBody(S) { const q = seed(7), w = S.p.w || 68, dir = { lose: 3.4, maintain: .4, gain: -2.2 }[S.p.food], W = [], P = []; for (let i = 84; i >= 0; i -= 3) W.push([+addDays(TODAY, -i), i ? f1(w + dir * i / 84 + (q() - .5) * .7) : w]); for (let i = 89; i >= 0; i--) P.push([+addDays(TODAY, -i), i ? Math.round(5200 + q() * 5200 + (i % 7 < 2 ? 900 : 0)) : 6420]); return { W, P }; }
