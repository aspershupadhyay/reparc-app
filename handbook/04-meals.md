---
title: Meal planning and logging
status: active
owner: product-and-engineering
updated: 2026-12-22
---

# Section 5: Meal planning and logging

The Meal tab was rebuilt in the Chalk look on 2026-12-22 (D-040). It is not tested on a real phone yet.

## 5.1 Purpose

Help a user plan meals and record food. Show the source and limits of each nutrition value.

## 5.2 The Meal tab

Code: `app/lib/features/meal/`. From top to bottom:

1. **The week.** Seven days that end today. The ring around a day shows how much of its target is eaten. A swipe shows other weeks, and **Back to today** returns.
2. **The plate.** A dinner plate from above, with the food of the day on it. A tap on a food opens its amount. The user can drag a food off the plate to remove it, with **Undo**. An empty day says "Your plate is empty".
3. **One large number:** the energy left, for example "1,351 kcal left of 2,990". See 5.5 for the other cases.
4. **Add food,** the one main button.
5. **Protein** as one bar, with carbs, fat, and fibre under it. A tap opens the nutrients page.
6. **The meals,** one line each, with their foods. "Nothing yet" shows a plus. A planned meal says "planned".
7. **The plan:** **Plan the day** (or **Plan the rest**) and **Same as yesterday**. When food is planned: **I ate all of it** and **Clear the plan**. A future day has no **I ate all of it**. Each action has **Undo**.

The **More** menu has **Choose a day**, **Meal times**, and **Your targets**.

### Add food

The sheet says where the food goes ("Add to dinner"). Without a chosen meal, the app picks the meal nearest to the time of day.

1. Search, or pick from **You eat these often** (from the last 14 days), **Your foods**, or **All foods**.
2. Set the amount with a dial. A tap on the measure changes it: a portion, grams, or millilitres. The picture grows with the amount, and energy, protein, and carbs change with it.
3. Pick another meal if needed, and save.

**Enter a food yourself** is always there, and works offline. A food for a future day is saved as planned.

### Nutrients page

For one day: energy, protein, carbs, fat, fibre, sugar, and sodium, each against its target. A limit says "at most". The page also says how many foods have no value for a nutrient, which foods the protein came from, and where the values come from ("5 foods from USDA, 2 estimates, 1 entered by you").

## 5.3 Food and serving data

A food entry can contain:

- Name and optional brand.
- Amount eaten.
- Unit used for that amount.
- Nutrient values that are known.
- Source of each value.
- Date the source was checked.
- Optional notes.

Keep the amount eaten separate from the source serving size. Keep missing values as missing. Do not store a missing value as zero.

Each food can record energy (kcal), protein, carbs, fibre, fat, sugar (g), and sodium (mg).

## 5.4 Food sources

The app has manual entry, the user's own foods, and a bundled list (5.10). Add an online food database or barcode lookup only after review of:

- Data quality and coverage.
- Data license and attribution.
- Provider cost and service limits.
- User privacy and data sent to the provider.
- How users correct bad values.

Do not copy a food database without permission.

## 5.5 Nutrition display and targets

Show energy and nutrient values only when the record has those values. Mark estimates as estimates. When a food has no energy value, the page says that it is not counted.

**The large number** depends on what the app knows:

| Case | Number |
|---|---|
| Energy target | Energy left, or "over" |
| No energy target | Energy eaten |
| Calories hidden | Protein, in grams |

**Hide calories.** Me → **Show calories** off hides energy in Meal, Home, Analytics, Me, and on runs. Protein takes its place.

**Targets** show only when the user turns them on (**Show targets in Meal**). Setup turns them on when the user gives the details for them. The rules are in Me → Body and goals, with the reason for each target. Code: `app/lib/domain/targets.dart`.

| Target | Rule | Source |
|---|---|---|
| Energy | Mifflin-St Jeor resting energy × activity (1.2, 1.375, 1.55, 1.725, or 1.9); −20% to lose fat, +10% to build muscle | Mifflin et al. 1990; see also 6.4 |
| Protein | 1.6 g/kg to stay the same, 1.8 to build, 2.0 to lose fat; +0.2 g/kg vegan; the user can set 1.2–2.4 | Morton et al. 2018; ISSN 2017 |
| Fibre | 14 g per 1,000 kcal | Dietary Guidelines for Americans 2020–2025 |
| Fat | About 25% of energy, at least 0.6 g/kg | Dietary Reference Intakes (AMDR 20–35%) |
| Carbs | The energy left after protein and fat | AMDR 45–65% |
| Sugar | Stay under 10% of energy (labels include fruit and milk sugar, so this is a loose guide) | WHO 2015 |
| Sodium | Stay under 2,000 mg | WHO 2023 |

Protein needs only body weight. The rest needs sex, age, height, weight, and activity.

**Safety limits:**

- Under 18 there is no energy target, only a protein target.
- No weight-loss target for a user with a body mass index under 18.5.
- The energy target never goes under 1,200 kcal for women or 1,500 kcal for men.
- Without a sex, there is no energy target. The app does not guess.

Do not claim exactness without evidence from the source. Do not present a target as medical advice.

## 5.6 Meal times and planned food

**Meal times** lets users add, rename, and remove meals, and set the usual time of each. Food in a removed meal stays in the day.

A plan is not a food log. Planned food does not count in totals, targets, or Analytics until the user marks it as eaten. The page always says "planned" on it.

## 5.7 Plan the day

**Plan the day** proposes food for the meals that are empty, for the user's diet and for what is left of the targets. It scales portions, and adds lean protein when protein is short. The user can shuffle. Nothing is saved until the user taps **Add**. Then the food goes in as **planned**. Code: `app/lib/domain/meal_plan.dart`, `plan_day_sheet.dart`.

**Same as yesterday** copies the food of the day before as planned food.

AI plans arrive as proposals (D-019). Do not turn a food image into a saved record without review. Do not send meal records to an AI provider without clear consent.

## 5.8 Limits

The app is not a dietitian or medical service. It must not give treatment advice. Do not use food logs to infer a medical condition.

## 5.9 AI context

- **Purpose:** Plan and record meals without hiding uncertainty.
- **Flow:** Choose a day, add food, set the amount, save, edit.
- **Data:** Keep serving, unit, source, and checked date.
- **AI:** Ask before a suggestion changes a record.
- **Safety:** Unknown is not zero. An estimate is not a fact. Keep the limits in 5.5.
- **Done when:** A custom food can be logged offline and edited later.
- **To confirm:** Barcode or online food database; a dietitian's review of the meal ideas, the recipe estimates, and the target rules.

## 5.10 Foods by country

The bundled list has 84 common foods from USDA FoodData Central SR Legacy and 87 India foods, per 100 g, with an FDC ID or a recipe as the source. The list respects the user's diet. Build: `app/tool/food_library/build.py [cache-folder]`, with the India list in `app/tool/food_library/india.py`.

**Owner direction (2026-10-10):** Grow the food list country by country, not as one global list. Each food carries the country (or countries) it belongs to, with that country's household portions. The user sees their own country's foods first, and can still search every food.

- **Data:** 87 India foods join the 84 common foods. Dishes come from USDA FNDDS (October 2024 release; roti, paratha, puri, naan, idli, dosa, upma, vada, sambar, dal, khichdi, biryani, curries, palak paneer, chana saag, samosa, pakora, ladoo, curd, chaas, chai) and ingredients from USDA SR Legacy (dals, atta, sooji, millets, makhana, Indian fruit, oils, mutton). Both are public domain. Dishes USDA does not have (poha, chole, rajma, dal makhani, kheer, egg curry, tandoori chicken, paneer bhurji, and others) are recipe estimates computed from USDA ingredients and a cooked weight; the recipe is stored in `foods.json`. A food whose values come from a close USDA food is marked the same way, with the reason: paneer uses queso fresco, because USDA's paneer entry lists 22 g sugar per 100 g; soya chunks use defatted soy flour. Estimates show an **Estimate** tag and an "Estimate: ..." source. Recipes add no salt, so their sodium is left out (missing, not zero); paneer's sodium is left out too, because queso fresco is salted.
- **Portions:** each India food has household sizes, the usual one first: katori (150 g), roti, idli, dosa, piece, glass, and so on. FNDDS gram weights are used where USDA gives them (a medium roti 40 g, an idli 38 g, a puri 36 g).
- **Country:** search shows the user's country first, then common foods, then other countries' foods. The country is the phone's region: on Android the mobile network's country, else the SIM's, else the language setting's country (no location, no permission). The user can change it in Me → Body and goals (phone region, India, or no country).
- **Not done:** about 300 India staples were proposed; this is 87. A qualified dietitian has not checked the recipe estimates. Other countries come later.
