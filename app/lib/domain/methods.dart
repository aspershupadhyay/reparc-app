/// How each number is worked out, its limits, and the studies behind it.
/// Every analytics page links to its entry here (handbook 6).
library;

class Source {
  const Source(this.label, this.url);
  final String label;
  final String url;
}

class Method {
  const Method({
    required this.id,
    required this.title,
    required this.how,
    required this.limits,
    this.sources = const [],
    this.ownRule = false,
  });
  final String id;
  final String title;

  /// How it is worked out, in plain words.
  final String how;

  /// What it cannot tell you.
  final String limits;
  final List<Source> sources;

  /// True when part of it is the app's own cautious choice, not a published
  /// rule.
  final bool ownRule;
}

const methods = [
  Method(
    id: 'readiness',
    title: 'Readiness',
    how:
        'Up to five signals are compared with your own normal: how you feel, sleep, heart rate variability, '
        'resting heart rate, and training load. If heart rate variability is low, or two signals are low, the advice '
        'is an easy day. If one is low, train with 2 to 3 reps left in each set. If you feel unwell, rest.',
    limits:
        'There is no score, because no study gives a formula for one. Only the rule for heart rate variability comes '
        'from studies. The other rules are cautious choices by RepArc. This is not medical advice.',
    ownRule: true,
    sources: [
      Source(
        'Saw et al. 2016, how athletes feel and training load',
        'https://pmc.ncbi.nlm.nih.gov/articles/PMC4789708',
      ),
      Source('Buchheit 2014, heart rate measures', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188'),
    ],
  ),
  Method(
    id: 'hrv',
    title: 'Heart rate variability',
    how:
        'The average of the last 7 days, compared with your own 60 days before that. Normal is half a standard '
        'deviation each side. It needs 14 earlier days and 3 readings this week.',
    limits:
        'One night says little. Android and iPhone measure it in different ways (RMSSD and SDNN), so never compare '
        'your number with someone on another phone.',
    sources: [
      Source('Buchheit 2014', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188'),
      Source('Plews et al. 2014, three readings a week', 'https://www.pubmed.gov/24334285/'),
      Source(
        'Australian Institute of Sport, HRV guide',
        'https://www.ais.gov.au/__data/assets/pdf_file/0013/1130260/HRV-BPG_FINAL.pdf',
      ),
    ],
  ),
  Method(
    id: 'resting',
    title: 'Resting heart rate',
    how:
        'The average of the last 7 days, compared with your own 60 days before that. The normal range is at least one '
        'beat wide each side.',
    limits: 'Heat, alcohol, caffeine, illness, and medicine change it too. It cannot say which one it was.',
    ownRule: true,
    sources: [Source('Buchheit 2014', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188')],
  ),
  Method(
    id: 'sleep',
    title: 'Sleep length',
    how:
        'Time asleep from your watch or phone, without the time awake. The goal is 7 hours or more for adults, '
        '8 to 10 for ages 13 to 17, and 7 to 8 from 65. If two devices recorded a night, one is used.',
    limits:
        'Devices find sleep well but count some time awake as sleep, and they are less sure about stages. So stages '
        'are shown without a judgement.',
    sources: [
      Source(
        'AASM and Sleep Research Society, adults',
        'https://aasm.org/advocacy/position-statements/adult-sleep-duration-health-advisory/',
      ),
      Source('AASM 2016, teenagers', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC4877308'),
      Source('National Sleep Foundation 2015', 'https://pubmed.ncbi.nlm.nih.gov/29073412/'),
      Source('Chinoy et al. 2021, accuracy of trackers', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC8120339'),
    ],
  ),
  Method(
    id: 'regularity',
    title: 'Sleep regularity',
    how:
        'The Sleep Regularity Index: how often you are in the same state, asleep or awake, at the same time on two '
        'days in a row. 100 is the same every day. 0 is random sleep. It uses the last 14 days.',
    limits:
        'In a study of about 61,000 people, regular sleepers died less often in the years after. That is a link, not '
        'proof that a new bedtime makes you live longer.',
    sources: [
      Source('Fischer et al. 2021, the index', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC8503839'),
      Source('Windred et al. 2024', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC10782501'),
    ],
  ),
  Method(
    id: 'load',
    title: 'Training load',
    how:
        'Minutes × how hard it felt from 0 to 10, added up over 7 days. Your usual range is the four weeks before, '
        'one standard deviation each side.',
    limits:
        'A workout with no answer is not counted, and the app says so. Load does not predict injury: RepArc does not '
        'use the acute to chronic ratio, because researchers have shown it is unreliable.',
    sources: [
      Source(
        'Haddad et al. 2017, session effort review',
        'https://www.frontiersin.org/articles/10.3389/fnins.2017.00612/full',
      ),
      Source('Impellizzeri et al. 2020, against the ratio', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7534938'),
    ],
  ),
  Method(
    id: 'zones',
    title: 'Heart rate zones',
    how:
        'Five zones, each a tenth of your highest heart rate from 50% up. The highest rate is the highest one your '
        'watch measured. Without one, it is 208 − 0.7 × your age.',
    limits:
        'The age formula can be off by about 10 beats. A wrist sensor can lose the pulse when you grip a bar, so zones '
        'show only when 70% of the workout has readings.',
    sources: [
      Source('Tanaka et al. 2001, highest heart rate', 'https://pubmed.ncbi.nlm.nih.gov/11153730/'),
    ],
  ),
  Method(
    id: 'minutes',
    title: 'Active minutes',
    how:
        'Moderate is 64 to 76% of your highest heart rate and vigorous is 77% or more. Without a heart rate, runs and '
        'rides count by speed. A vigorous minute counts twice. The goal is 150 to 300 a week, and strength work on 2 days. Under 18 it is 60 minutes a day.',
    limits: 'Only activities you record here or share from a watch are counted. Housework and stairs are not.',
    sources: [
      Source('WHO 2020 guidelines', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7719906/'),
      Source('CDC, heart rate ranges', 'https://www.cdc.gov/physicalactivity/basics/measuring/heartrate.htm'),
      Source('2011 Compendium of Physical Activities', 'https://pubmed.ncbi.nlm.nih.gov/21681120/'),
    ],
  ),
  Method(
    id: 'fitness',
    title: 'Cardio fitness',
    how: '15.3 × your highest heart rate ÷ your resting heart rate. It estimates VO2 max, in ml/kg/min.',
    limits:
        'The formula comes from tests on well-trained men, so it can be further off for everyone else. Read the '
        'range, and watch the direction over months.',
    sources: [
      Source('Uth et al. 2004', 'https://link.springer.com/doi/10.1007/s00421-003-0988-y'),
    ],
  ),
  Method(
    id: 'strength',
    title: 'Estimated one-rep max',
    how:
        'The middle of the Epley and Brzycki formulas, from your best set of 1 to 10 reps that day. An exercise you '
        'always do for more than 10 reps shows its heaviest weight instead. A change is called up or down only when it '
        'is larger than the scatter of your days.',
    limits: 'An estimate is not a test. It is less exact as the reps go up, so sets over 10 reps are left out.',
    sources: [
      Source(
        'Reynolds et al. 2006, one-rep max from sets of 5, 10, and 20',
        'https://www.unm.edu/~rrobergs/478RMStrengthPrediction.pdf',
      ),
      Source('Mayhew et al. 2008, prediction before and after training', 'https://pubmed.ncbi.nlm.nih.gov/18714230/'),
    ],
  ),
  Method(
    id: 'volume',
    title: 'Sets for each muscle',
    how:
        'A set counts as one for the muscles an exercise trains directly and as a half for the muscles that help. '
        'Warm-ups do not count. 10 to 20 a week suits most people who want to grow.',
    limits:
        'More sets grow more muscle, but each extra set adds less. The best number for you can be outside the range.',
    sources: [
      Source('Pelland et al. 2025, preprint', 'https://sportrxiv.org/index.php/server/preprint/view/460'),
      Source('Schoenfeld et al. 2017', 'https://www.pubmed.gov/27433992/'),
    ],
  ),
  Method(
    id: 'protein',
    title: 'Protein',
    how:
        'Grams for each kilogram of body weight. Muscle gain levels off near 1.6 g/kg a day, so the app aims for '
        '1.6 to 2.0. Spread over the day, about 0.4 g/kg in a meal is enough for most people.',
    limits: 'With kidney disease, ask a doctor before you eat more protein.',
    sources: [
      Source('Morton et al. 2018', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/'),
      Source('Schoenfeld and Aragon 2018, protein in a meal', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5828430'),
    ],
  ),
  Method(
    id: 'maintenance',
    title: 'Energy you really use',
    how:
        'The energy you ate, less what your weight change stands for (7,700 kcal a kilogram). It needs 14 logged days '
        'and 6 weigh-ins over two weeks or more.',
    limits:
        'Food you did not log makes the number too low. The 7,700 rule is rough, and less exact for lean people, so '
        'read the range.',
    sources: [
      Source('Hall 2008, energy in weight change', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC2376744'),
    ],
  ),
  Method(
    id: 'weight',
    title: 'Body weight',
    how:
        'Dots are your weigh-ins. The line is an average of the readings around each one. The pace is a straight line '
        'through four weeks, and it shows only when it is clearer than the daily ups and downs.',
    limits: 'Water, salt, and food in your stomach move the scale by a kilogram or more in a day. That is not fat.',
    sources: [
      Source('Garthe et al. 2011, slower weight loss', 'https://pubmed.ncbi.nlm.nih.gov/21558571/'),
    ],
  ),
  Method(
    id: 'energy',
    title: 'Energy target',
    how:
        'The Mifflin-St Jeor formula for your resting energy, times how active you are. Then 20% less to lose fat or '
        '10% more to build muscle.',
    limits:
        'It is a starting point. It never goes under 1,200 kcal for women or 1,500 for men, never plans weight loss '
        'for someone who is underweight, and is not shown under 18.',
    sources: [
      Source('2013 AHA/ACC/TOS guideline', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5819889/table/T4'),
      Source('WHO, underweight in adults', 'https://apps.who.int/nutrition/landscape/help.aspx?helpid=392'),
    ],
  ),
  Method(
    id: 'steps',
    title: 'Steps',
    how:
        'Daily totals from Apple Health or Health Connect. In a study of 15 groups of people, the benefit levelled off '
        'near 8,000 to 10,000 steps a day under 60, and 6,000 to 8,000 from 60.',
    limits: 'It is a link in large groups, not a rule for one person. Fewer steps than that still help.',
    sources: [
      Source('Paluch et al. 2022', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC9289978'),
    ],
  ),
  Method(
    id: 'race',
    title: 'Predicted times',
    how: 'Your best time × (new distance ÷ old distance) to the power 1.06, the Riegel formula.',
    limits:
        'It suits distances up to a half marathon, after training for that distance. For the marathon it is too fast '
        'for most people, so the app does not show one.',
    sources: [
      Source('Study of recreational runners, 2016', 'https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5000509/'),
    ],
  ),
  Method(
    id: 'efficiency',
    title: 'Metres for each heartbeat',
    how: 'Distance ÷ heartbeats in a run, walk, or ride of 1 km or more.',
    limits: 'Hills, heat, and wind change it. Compare the same kind of route.',
    ownRule: true,
  ),
  Method(
    id: 'route',
    title: 'Distance, pace, and climb',
    how:
        'The phone notes its position about once a second. Positions that are vague or impossible are left out, and '
        'the rest are smoothed. Distance is the length of that line. Moving time leaves out stops and pauses. Pace is '
        'moving time ÷ distance. Climb counts rises of more than 3 m. A best effort is the fastest stretch without a '
        'pause, by the clock.',
    limits:
        'GPS drifts under trees, between tall buildings, and indoors. Its height is rough, so climb is an estimate. '
        'Without GPS, distance is steps × a step length from your height, and there is no route.',
    ownRule: true,
  ),
  Method(
    id: 'burn',
    title: 'Energy on a run, walk, or ride',
    how:
        'METs × your weight in kg × hours of moving time. METs compare an activity with sitting still, and come from '
        'the 2024 Compendium of Physical Activities for your average speed on level ground.',
    limits:
        'The values are averages for groups of adults, so yours can be well above or below. Hills, wind, and heat are '
        'not counted. It includes the energy you use at rest, so do not add it to a daily target.',
    sources: [
      Source('2024 Compendium, running', 'https://pacompendium.com/running/'),
      Source('2024 Compendium, walking', 'https://pacompendium.com/walking/'),
      Source('2024 Compendium, bicycling', 'https://pacompendium.com/bicycling/'),
      Source('Byrne et al. 2005, limits of the MET', 'https://pubmed.ncbi.nlm.nih.gov/15831804/'),
    ],
  ),
];

Method methodOf(String id) => methods.firstWhere((m) => m.id == id);
