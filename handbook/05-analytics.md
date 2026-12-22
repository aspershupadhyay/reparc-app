---
title: Analytics and progress
status: active
owner: product-and-engineering
updated: 2026-12-22
---

# Section 6: Analytics and progress

Rebuilt 2026-12-22 (D-040, D-041, D-042). The engine and the views have automated tests. Nothing here is checked on a real phone, or with data from a real watch.

## 6.1 Purpose

Show the user's own progress from saved records and, if the user allows it, from Apple Health or Health Connect. Everything is worked out on the phone. This Analytics tab is not the team's product-use analytics.

## 6.2 The six views

The views are **Today**, **Training**, **Heart**, **Sleep**, **Food**, and **Body**. Each one opens with one plain sentence, then the chart behind it, then the details. Code: `app/lib/features/analytics/views/`.

**Today**

- The advice for today (readiness), and one line that says why.
- **Check in:** four questions from 1 to 5 (energy, sleep, muscles, mood), and "I feel unwell". One answer for each day.
- The signals. Each one shows its value on the user's own normal band.
- **Last 7 days:** workouts, strength days, and active minutes.
- **What changed:** up to five findings (6.5).

**Training**

- The estimated one-rep max of the most trained lifts, up to eight, with their change.
- **Sets a week** for each muscle, with the 3D body. An area shows the number of its most trained muscle. A tap opens its muscles and the 10 to 20 band.
- **Weight lifted** each week, for 12 weeks.
- **Training load** for 12 weeks, with the user's usual band. Up to three workouts without a rating ask "How hard was it?".
- **Your plan:** workouts done of the workouts planned.
- Chalk marks for every workout so far.

**Heart**

- **Active minutes** a week, with the goal.
- **Heart rate zones** over the last 12 weeks, and how many workouts had enough readings.
- **Resting heart rate** and **heart rate variability**, each with the user's own normal.
- **Cardio fitness,** as a range.
- **Metres for each heartbeat,** for the kind of activity the user does most.

**Sleep**

- Nights that reached the advised length, and hours for each night with the advised band.
- Usual times of falling asleep and waking, and regularity from 0 to 100.
- Stages, without a judgement.

**Food**

- Days on the protein target, and protein for each day.
- Energy eaten, unless the user hides calories, and **Energy you really use**.
- The average day for each nutrient. Today is not in the average, because the day is not over.

**Body**

- Body weight: a dot for each weigh-in and a smooth line. **Log weight.** The pace of the last four weeks, only when it is clear.
- Steps and distance.

A view that needs a health type the user has not allowed shows **Connect** for the types of that view. It shows no empty chart. It never opens the permission sheet by itself.

### Pages behind the views

- **A metric** (`/trend/:metric`, `metric_screen.dart`): steps, distance, active energy, body weight, workouts, weight lifted, energy, protein, carbs, fat, fibre, sugar, or sodium. It shows the range, the average or total, the change against the period before in plain words, the chart, and every day with data. Home opens the same page.
- **The records** behind a number (`/analytics/sources/workouts` and `/analytics/sources/meals`, `source_records_screen.dart`).
- **How it works** (`/how` and `/how/:id`, `methods_screen.dart`): one page for each method in 6.4.

## 6.3 Data rules

- Show the metric's name, unit, range, source, and coverage.
- Do not show a value that its records do not support. Say what is still needed.
- Missing is not zero. A day with no record is a gap in the line or a day without a bar.
- An average uses only days with a value, and says how many.
- Mark an estimate as an estimate. Show a range when the method has a known error.
- Do not compare unlike exercise variations, or heart rate variability between an iPhone and an Android phone.
- Do not rank users.
- Let the user open a summary and see its source records.
- A slow or failed health store never holds back the app's own records. The view shows them, and one line says that the store did not answer.
- Health values are read when a view needs them and stay in memory for some minutes. They are not saved (Section 9).

**Ranges:** 7, 30, and 90 days are rolling windows that end today. The 90-day charts of daily amounts use one bar for each week. The week charts use calendar weeks, Monday first.

## 6.4 Methods and charts

### How each number is worked out

The app's own page for each method has the same facts (`app/lib/domain/methods.dart`). Change both together. "Own rule" means a cautious choice by RepArc, not a published rule.

**Readiness** (`readiness.dart`, own rule). Up to five signals: how the user feels, sleep, heart rate variability, resting heart rate, and training load. Each one is compared with the user's own normal. The first line that fits gives the advice:

| When | Advice |
|---|---|
| "I feel unwell" today | Rest today |
| Heart rate variability is low, or two or more signals are low | Keep today easy |
| One signal is low | Train, but keep 2 to 3 reps in hand in each set |
| Two or more signals are known and none is low | Ready to train |
| Fewer than two signals are known | Not enough to say yet |

Sleep is low when last night was more than an hour under the advised length, or the week's average is more than half an hour under it. Training load counts as a low signal when the week is above the user's usual range.

There is no score, because no study gives a formula for one (D-042). Only the rule for heart rate variability comes from studies. Sources: [Saw et al. 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4789708), [Buchheit 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188).

**Own normal.** The 60 days before this week, half a standard deviation each side. It needs 14 days with a value. This week's average needs 3 readings. The check-in starts sooner: an average answer of 2 or less is always low, and before 14 check-ins an answer under 2.5 is low.

**Heart rate variability** (`readiness.dart`). The 7-day average of the logarithms, against the user's own normal. The daily value is the average of the readings between midnight and noon. Android gives RMSSD and iPhone gives SDNN; the app never mixes them. Sources: [Buchheit 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188), [Plews et al. 2014](https://www.pubmed.gov/24334285/), [Australian Institute of Sport guide](https://www.ais.gov.au/__data/assets/pdf_file/0013/1130260/HRV-BPG_FINAL.pdf).

**Resting heart rate** (own rule for the band). The 7-day average against the user's own normal, at least 1 beat wide each side. Heat, alcohol, caffeine, illness, and medicine change it too. Source: [Buchheit 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188).

**Sleep length** (`sleep.dart`). Time asleep, without time awake.

- One source for each night: the one with stages, unless it has under 60% of the sleep of the other.
- Stretches less than 90 minutes apart are one sleep. Naps and sleeps under one hour are left out.
- Advised: 8 to 10 hours at 13 to 17, 7 hours or more for adults (the band shows 7 to 9), and 7 to 8 from 65.
- Devices count some time awake as sleep and are less sure about stages, so the app gives no advice from stages.
- Sources: [AASM, adults](https://aasm.org/advocacy/position-statements/adult-sleep-duration-health-advisory/), [AASM 2016, teenagers](https://pmc.ncbi.nlm.nih.gov/articles/PMC4877308), [National Sleep Foundation 2015](https://pubmed.ncbi.nlm.nih.gov/29073412/), [Chinoy et al. 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8120339).

**Sleep regularity.** The Sleep Regularity Index of the last 14 days, in steps of 5 minutes. 100 is the same sleep every day; 0 is random. It needs 5 pairs of days. Its link with health is a link, not proof of cause. Sources: [Fischer et al. 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8503839), [Windred et al. 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10782501).

**Training load** (`load.dart`). Minutes × how hard it felt (0 to 10), added up over 7 days, for gym workouts, runs, walks, and rides. The usual range is the average of the 4 weeks before, one standard deviation each side and at least 15%. It needs 3 complete weeks. A week is complete when at least 80% of its workouts have a rating. The app does not use the acute to chronic ratio, and does not predict injury. Sources: [Haddad et al. 2017](https://www.frontiersin.org/articles/10.3389/fnins.2017.00612/full), [Impellizzeri et al. 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7534938).

**Heart rate zones** (`heart.dart`). Five zones, each a tenth of the highest heart rate from 50% up. The highest rate is the highest one measured in a workout, when it is at or above the age estimate. Otherwise it is 208 − 0.7 × age, which can be off by about 10 beats. A reading over 220 is a sensor fault. A reading counts for 90 seconds at most. Zones show only when 70% of the workout has readings. Source: [Tanaka et al. 2001](https://pubmed.ncbi.nlm.nih.gov/11153730/).

**Active minutes** (`heart.dart`). Moderate is 64 to 76% of the highest heart rate; vigorous is 77% or more. Without heart rate, speed decides: a run from 6.4 km/h and a ride from 16 km/h are vigorous; a slower ride, a slower run, and a walk from 4 km/h are moderate. A vigorous minute counts twice. The goal is 150 a week and strength work on 2 days; under 18 it is 60 minutes a day. Sources: [WHO 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7719906/), [CDC](https://www.cdc.gov/physicalactivity/basics/measuring/heartrate.htm), [2011 Compendium](https://pubmed.ncbi.nlm.nih.gov/21681120/).

**Cardio fitness** (`heart.dart`). 15.3 × highest heart rate ÷ resting heart rate, as an estimate of VO2 max. It shows as a range: 7.8% each side with a measured highest rate. When the highest rate comes from age, the range is at least 4.7 ml/kg/min each side. It needs a resting heart rate from 30 to 110. The formula comes from well-trained men and can be further off for others. Source: [Uth et al. 2004](https://link.springer.com/doi/10.1007/s00421-003-0988-y).

**Estimated one-rep max** (`lifts.dart`). The mean of the Epley and Brzycki formulas, from the best set of 1 to 10 reps of a day. An exercise that is always done for more than 10 reps shows its heaviest weight. The app says "up" or "down" only when the trend is at least twice its error, over 14 days or more and 4 days of training or more. Sources: [Reynolds et al. 2006](https://www.unm.edu/~rrobergs/478RMStrengthPrediction.pdf), [Mayhew et al. 2008](https://pubmed.ncbi.nlm.nih.gov/18714230/).

**Sets for each muscle** (`volume.dart`). A working set counts as 1 for the main muscles of the exercise and as 0.5 for the muscles that help. Warm-ups do not count. The band is 10 to 20 a week. Sources: [Pelland et al. 2025, preprint](https://sportrxiv.org/index.php/server/preprint/view/460), [Schoenfeld et al. 2017](https://www.pubmed.gov/27433992/).

**Weight lifted.** Load × reps of working sets. Pounds are converted with 0.45359237. A set without a load or reps is not counted.

**Protein.** Grams for each kilogram of body weight. Muscle gain levels off near 1.6 g/kg a day. The app aims for 1.6 to 2.0, and says that about 0.4 g/kg in one meal is enough for most people. Sources: [Morton et al. 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/), [Schoenfeld and Aragon 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5828430).

**Energy you really use** (`body_trend.dart`). Average energy eaten, less the energy that the weight change stands for (7,700 kcal a kilogram).

- It needs 14 logged days and 6 weigh-ins over 2 weeks or more, in the last 28 days.
- A day under half of the resting energy, or under 800 kcal, is left out, because it is almost always half logged.
- It shows as a range, and does not show when the error is over 500 kcal.
- Food that is not logged makes it too low.
- Source: [Hall 2008](https://pmc.ncbi.nlm.nih.gov/articles/PMC2376744).

**Body weight pace** (`body_trend.dart`). A straight line through 28 days, shown only when it is clearer than the daily ups and downs. A loss of more than 1% a week gets a care note. Source: [Garthe et al. 2011](https://pubmed.ncbi.nlm.nih.gov/21558571/).

**Energy target.** See 5.5 for the rule and its safety limits. Sources: [2013 AHA/ACC/TOS guideline](https://pmc.ncbi.nlm.nih.gov/articles/PMC5819889/table/T4), [WHO, underweight in adults](https://apps.who.int/nutrition/landscape/help.aspx?helpid=392).

**Steps.** Daily totals from the health store. In a study of 15 groups, the benefit levelled off near 8,000 to 10,000 steps a day under 60, and 6,000 to 8,000 from 60. Source: [Paluch et al. 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9289978).

**Predicted times** (`efforts.dart`). The Riegel formula, up to a half marathon (4.14). Source: [study of recreational runners, 2016](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5000509/).

**Metres for each heartbeat** (own rule). Distance ÷ heartbeats, for 1 km or more and 8 minutes or more, with at least 5 readings. Hills, heat, and wind change it.

**Distance, pace, and climb** (own rule). See 4.14.

**Energy on a run, walk, or ride.** METs × kg × hours of moving time (4.14). Sources: 2024 Compendium, [running](https://pacompendium.com/running/), [walking](https://pacompendium.com/walking/), [bicycling](https://pacompendium.com/bicycling/); [Byrne et al. 2005](https://pubmed.ncbi.nlm.nih.gov/15831804/).

**To confirm:** Code comments also name older papers that have no link here (Foster 1998 and 2001, Edwards 1993, McLean et al. 2010, Plews et al. 2013, Phillips et al. 2017). Check each one before the app shows it as a source. A coach and a health professional have not reviewed this list.

### How charts look

- The large number above a chart is the reading. The user slides a finger along the chart to read any day, and the number changes.
- A chart runs from one screen edge to the other. It has no grid and no scale.
- The line is ink. The user's own normal is a soft grey band. A target is one thin line.
- A gap in the data is a gap in the line. The app does not draw a line across it.
- The newest bar is ink; the older bars are grey.
- Parts of one whole use grey tones, with a label for each part. No category colours.
- A chart draws once when it opens, and stands still with reduced motion.
- A screen reader hears one sentence with the metric, the range, and the last value.

Code: `app/lib/core/charts.dart`.

### Goals

A goal is optional and set by the user: a goal for training, a goal for food, and the plan's days. The app can show progress against it. Do not shame the user or describe a missed goal as failure.

## 6.5 Findings

"What changed" on Today shows up to five plain sentences (`findings.dart`). A finding that asks for care comes first.

- Each one says what it rests on, for example "Last 28 days, 11 weigh-ins", and opens its view.
- A finding does not show when the data is too thin.
- A finding never says that one thing caused another.
- A finding never gives a diagnosis or treatment.

## 6.6 Health data in Analytics

Analytics reads steps, distance, active energy, body weight, sleep, resting heart rate, heart rate variability, and heart rate, if the user allows them (Section 9). Each source loads on its own (`insight_data.dart`). Without any health data, Today still works with the check-in and the training load, and Training, Food, and Body work in full.

Sleep and heart data never go to an AI tool, a backup, or an export (D-041).

## 6.7 New best, and weeks in a row

**New best.** The end page of a workout says "New best" for a lift that beats every earlier workout (the rule is in 4.7), and offers **Share**. The shared image holds only the lifts shown. Code: `app/lib/features/workout/record_moment.dart`.

**Weeks in a row.** Home shows chalk marks for the weeks, Monday to Sunday, that reached the target: the plan's days a week less one (one missed day is forgiven), at least one, and one without a plan. The current week never breaks the row before it ends. Code: `app/lib/domain/streak.dart`.

## 6.8 Product-use measurement

Product-use analytics help the team understand app reliability and use. They are separate from personal progress. The app has none.

If added, collect the smallest set of events needed. Do not include exercise names, food names, load values, meal contents, health records, or free-text notes. Explain the choice and provide a control before collection.

## 6.9 AI context

- **Purpose:** Help the user understand their own history.
- **Separate:** Personal progress from company usage data.
- **Show:** Metric, unit, range, source, coverage, and estimate state.
- **Never:** Fill missing dates, claim a trend proves cause, show a readiness score, or predict injury.
- **A new number needs:** a method in `methods.dart` with its limits and a checked source, a unit test, and an entry in 6.4.
- **Done when:** Every summary can be traced to saved source records.
- **To confirm:** Real watch data on real phones, and a review by a coach and a health professional.
