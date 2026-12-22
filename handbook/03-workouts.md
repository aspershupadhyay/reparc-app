---
title: Gym workout logging
status: active
owner: product-and-engineering
updated: 2026-12-22
---

# Section 4: Gym workout logging

The Workout tab, the exercise pages, and the live workout were rebuilt in the Chalk look on 2026-12-22 (D-039, D-040). They are not tested on a real phone yet.

## 4.1 Purpose and the Workout tab

Help a user plan, start, record, pause, finish, review, and edit a gym workout. The core log must work offline.

The tab has three views: **Plan**, **Exercises** (4.10), and **History** (4.5). Code: `app/lib/features/workout/workout_screen.dart`.

**Plan view**, from top to bottom (`plan_view.dart`):

1. **The next workout.** Its name is the page title. Under it: when, and about how many minutes. The main lift shows as a loaded bar with the weight for the next time and one line that says why. A tap on the bar opens the exercise. When the main lift has no weight yet, the 3D body shows the muscles of the day.
2. **One main button:** **Start workout**, **Continue workout**, or **Add exercises** when the day is empty.
3. **The other lifts** of the day as lines. A tap opens the exercise page.
4. **This week** (or **Next week**): one line for each day. A check marks a finished day. A tap on it opens the saved workout. A tap on an open day shows the day in a sheet, with **Do this one now** and **Change this day**.
5. **Also here:** Run, Walk, Ride, Plate calculator, My plans, and Empty workout.

Without a plan the page says "No plan yet", and offers **Start workout**, the five goals, and **Make my own**. While a run, walk, or ride records, a line at the top goes back to it.

## 4.2 User flow

Users can add a custom exercise without leaving the workout flow. See [Screens, design system, and motion](02-experience-and-design.md) for shared motion rules. See [Product and data diagrams](13-diagrams.md) for the session state diagram.

1. Open Workout.
2. Start the next workout of the plan, another day, or an empty workout.
3. Add, or replace exercises.
4. Record each set.
5. Pause or continue the session.
6. Finish the session or save it as incomplete.
7. Review and correct the saved session.

The app must save each set locally before it tries to sync.

All start buttons use one function (`app/lib/features/workout/start_workout.dart`). If a workout is already live, they open it instead.

## 4.3 Exercise details

An exercise can have:

- A stable record ID.
- A name.
- A variation.
- Equipment.
- Target muscles, if known.
- Position in this session.
- Optional user note.
- Optional source for exercise instructions.

Let users create custom exercises. Do not require a catalog match before they can log a movement.

### Built-in catalog

The app ships 36 coached exercises in seven body areas: chest, back, shoulders, arms, legs, glutes and hamstrings, and core. They live in `app/lib/features/exercises/catalog/`. Logging a built-in exercise creates one exercise row linked by `catalogId`, so all its history stays together. Users can still create their own exercises. See decision D-016.

### Photo library

The app also bundles 873 exercises from Free Exercise DB (public domain, D-017). Data and photos live in `app/assets/exercises/`. Rebuild them with `app/tool/exercise_library/build.py`. Each movement shows once; a coached guide replaces its library twin. A library exercise links by `catalogId` = `lib:<source id>`. Everything is in the app bundle; the library makes no network requests.

### Exercise page

One page for every exercise: coached, library, or the user's own (`exercise_page.dart`).

1. Name, equipment, and muscles.
2. **The strength line:** the estimated one-rep max over time, and three facts (the heaviest weight or the most reps, the number of workouts, the days since the last one). It shows only when there is history.
3. **Next time:** the weight and reps for the next set, the plates on each side, and why (4.15, "What the dials start with").
4. **Start a workout with this**, or **Add to this workout** when one is live.
5. **How to do it:** the start and end photos as a slow repetition (3.14.1), the steps, and **More coaching** for a coached exercise: Set up, Breathing, Think about, Avoid, Easier, Harder, A good amount.
6. **Muscles:** the 3D body with the main and the helping muscles.
7. **Every set:** the last 8 workouts, with **Show older**.

A note at the end says the text is general guidance for healthy adults, not medical advice. In a live workout, **How to** opens the coaching as a sheet over the workout.

**To confirm:** Review of the coaching text by a qualified strength coach (D-016).

## 4.4 Set details

Support fields that match the set type:

- Repetitions.
- Load and load unit.
- Duration.
- Distance and distance unit.
- Rest duration.
- Effort rating, if the user enables it.
- Notes.
- Completion state.
- Set type: warm-up, working, drop, or timed.

Do not require every field. A timed set may not have load or repetitions. Keep zero separate from missing.

## 4.5 Logging behavior and history

- Save valid changes locally at once.
- Show a clear saved state.
- Use the last record as a suggestion only.
- Do not mark a suggested value as complete.
- Keep common number controls easy to reach.
- Support undo after delete or replace.
- Keep set order and timestamps.
- Keep session time and rest time separate.
- Let the user skip an exercise without creating a result.
- Let the user finish a session with incomplete exercises.
- Do not save a session with no done sets.

**Swap** (in a live or saved session): moves for the same target muscle and kind. The same group comes first (4.11), then other equipment, then hand-picked moves. Logged sets stay, and **Undo** puts the old exercise back. An exercise the user made opens the full picker instead.

**History** (`history_view.dart`) lists gym workouts, runs, walks, and rides together, by calendar week, newest first. Each week shows its number of workouts, the kilograms lifted, and the distance of runs, walks, and rides. Each line shows the weekday, the name, and the minutes (the distance for a run, walk, or ride), or "Not finished". It shows four weeks, then **Show older**.

**A saved workout** (`session_detail_screen.dart`) shows its muscles, its facts, and every set, with "New best" on an exercise that made one (4.7). New bests come from one database query (`newBestsIn`), so a long history does not slow the page.

**Edit sets and note** (`session_editor.dart`) shows each set as one line. A tap opens one sheet with weight, reps, time, set type, and **Done**. Distance, rest, and the note stay folded until the user asks for them. A wrong value is named on its own field, and nothing saves until it is right. An empty field stays missing. Total weight is missing, not zero, when no set has a load and reps.

**How hard was it?** After a workout, the user can rate it from 0 to 10. The rating is optional. Analytics uses it for training load (6.4).

Supersets are not built. The database has a field for them. When built, a superset groups exercises and does not merge set records.

## 4.6 Plans and templates

A plan has one or more days (4.12). Starting a day creates a new session. Later edits to the plan must not change a saved workout.

When a day starts, each exercise gets one empty set for each target set, or one empty set when there is no target. The target is a note on the exercise, for example "Target: 3 × 5". It is never saved as a done value.

Let the user rename, copy, edit, and delete plans. Do not require a weekly training split.

## 4.7 Personal records

Every record rule must be named. The rule for **New best** (`isNewBest` in `app/lib/domain/lifts.dart`):

1. The best estimated one-rep max of the exercise, from sets of 1 to 10 reps with a weight.
2. If there is none, the heaviest weight.
3. If there is no weight, the most repetitions.

The first time on an exercise is not a new best. Warm-up sets do not count.

Do not compare unlike units or different exercise variations as the same movement. Let the user inspect the source set for each record.

## 4.8 Timer and interruption behavior

The rest timer is optional. It must not block set entry. Keep an active session after app backgrounding, screen lock, or process restart. Ask before discarding an active session.

Do not promise exact background timer behavior until it passes tests on both operating systems.

## 4.9 Limits

Do not infer exercise form, injury, or medical status. Do not estimate calories from gym sets. If a connected health source supplies energy data, label the source and time range.

## 4.10 Exercise finder

Workout → **Exercises** (`app/lib/features/exercises/exercise_finder.dart`). The same finder, without the body, opens in a sheet for **Add an exercise** and for a day of a plan.

- **The body.** A 3D body of the user's sex. A drag or **Turn** turns it. A tap on a muscle selects it, and the list below shows that muscle's moves.
- **Body areas** as words: Chest, Back, Shoulders, Arms, Legs, Glutes, Core. A screen reader uses these; the body has only a label.
- **Search.** Gym shorthand works (bi, tris, delts, db, kb, rdl, ohp). Plural forms and group names match (for example "long head"). Results put name matches first, then coached exercises and hand-picked moves, then names that start with the first word, then shorter names. The AI library tool uses the same search (`ExerciseLibrary.search`).
- **Where do you train?** Anywhere, At a gym, or At home. Home means body weight, dumbbells, kettlebells, bands, balls, foam rollers, or small kit such as a chair, a box, or a jump rope. Dumbbell and kettlebell moves are in both. The choice stays while the app is open and also filters search, adding, and swapping. Code: `Place` in `app/lib/features/exercises/library/library.dart`.
- **One list.** Hand-picked moves first, then coached exercises, strength moves, power moves, and stretches. Each line shows the equipment and the user's heaviest weight.
- **Your own** exercises, with **New exercise**.

**Equipment labels:** "Bodyweight" is the one word for no equipment. The source's "other" label is replaced by the kit the name shows (for example Pull-up bar, Weight plate, Sled, Box); what stays "Other" is rare kit. Plain stretches that the source marks "expert" show as Beginner.

**The 3D body** (D-033): two clay-grey bodies on one mesh, with 22 muscles. The app draws it on the phone, with no WebView. The asset is `app/assets/body/bodies.bin`, from MakeHuman's CC0 data. Code: `app/lib/features/exercises/body3d/`.

## 4.11 Exercise groups, plan builder, and first weights

### Muscles and groups

- Areas and muscles: Chest (upper, mid, lower chest), Back (lats, upper back, traps, lower back), Shoulders (front, side, rear), Arms (biceps, triceps, forearms), Legs (quads, hamstrings, calves, inner thighs), Glutes (glutes, outer hips), and Core (abs, lower abs, obliques).
- Groups split a muscle by what a move stresses most, for example Triceps: Lateral head, Long head, Heavy presses. Search and Swap use the groups; they are not a page of their own. They live in `app/lib/features/exercises/library/move_groups.dart`.
- The target muscle of a library exercise comes from its main muscle; delt heads, upper, mid, and lower chest, lower abs, and obliques come from the exercise name. Reverse (palms-down) curls count as forearms.

### Plan builder

Setup (3.15), a goal on Workout → Plan, **New plan**, and Me all use the same generator, `app/lib/domain/roadmap.dart`. The builder asks: goal, experience, days a week, extra work for, and where the user trains. It shows the week before the user taps **Follow this plan**. The plan in use stays in **My plans**. From Me it opens with the current answers filled in. A new plan takes the name of its goal, such as "Look balanced", with "Some experience, with a full gym" under it.

| Goal in the app | Working reps |
|---|---|
| Get stronger | 3–5 on main lifts (5 for new lifters), 5–12 on the rest |
| Build muscle, Look balanced | 6–10 on main lifts, 8–15 on the rest |
| Get lean and fit | 8–15, short rest, and a cardio finisher |
| Master my bodyweight | 5–10 on main moves, 6–15 on the rest, with a version for each level |

Rules it follows:

- Each muscle about twice a week.
- Every exercise gets at least 3 working sets (owner request 2026-10-08). Sets rise with experience (3; 3–4; 4–5). Reps in reserve fall with experience (3, 2, 1).
- Every day starts with 5 minutes of easy cardio and 4 joint moves for the day. Days that train the legs get the leg warm-up. The first loaded main lift gets ramp-up sets (about 50%, 70%, and 85% of the working weight; new lifters do two). Body-weight moves get none, because the shares need a working weight.
- Every exercise has a version for a full gym, dumbbells, and no weights. The user can swap to any of them or to any library exercise.
- Each plan has a progression rule and an easy-week rule by level.

**Extra work for.** The user can pick none, one, or two of Chest, Back, Shoulders, Arms, Legs, Glutes, and Core. The user chooses; the app never guesses it from sex.

- On days that already train near the area, the day gets one more exercise for it.
- When the day already has a move of that kind, that move gets one more set instead, up to 5 sets.
- A day has 7 working exercises at most. Cardio days do not change.
- With "Master my bodyweight", the extra work also uses no weights.

**Day page** (`plan_day.dart`): the working exercises with sets × reps, then **Warm-up** and **Cool-down** as one line each. A tap on an exercise changes its sets, reps, rest, and reps in reserve, or swaps it. Cool-down stretches are on this page only; they are not logged.

**Moving on.** The next day is the one after the last finished day, in plan order. Saving a workout as incomplete does not move the plan. The user can choose the next day in the plan's menu. The plan is JSON in `programs.plan`; the user can change any part.

### First weights

The app has no rule that turns body weight into a first weight, because it found no source for one (D-042). The first time on an exercise it says:

- With a bar: "Your first time. Start with the empty bar, and add weight until two or three more reps would be hard."
- Without a bar: the same, but "Start light".

This follows the usual way to find a trial load. Source: [Human Kinetics, warm-up and trial loads](https://us.humankinetics.com/blogs/excerpt/determine-warm-up-and-trial-loads).

### One-rep max

The estimate is the mean of the Epley and Brzycki formulas. Reps in reserve add to the reps. Above 10 reps the app warns that the estimate is less reliable. See 6.4 for sources.

**To confirm:** Coach review of the picks, plans, and warm-ups.

## 4.12 One plan for roadmaps and plans

**Status:** Accepted and built 2026-10-08 (D-030). The owner took the recommended choice for all four owner choices at the end of this section. In the app every plan is called a **plan**; "roadmap" stays only in code names, AI tool names, and file formats.

### Purpose

The app had two ways to plan training. A **plan** (`workout_templates`) is one workout. A **roadmap** (`programs`) is a training week. They used different tables, screens, and AI tools. Users had to learn both. This change made one thing: a **plan** with one or more days.

### The model

- A plan has 1–7 days. Each day is the same `PlanDay` that roadmaps use now: warm-up, exercises with targets, cool-down.
- A roadmap is a plan made by the builder. It also keeps its goal, level, and equipment.
- A plan the user makes, an old plan, and an AI plan have no goal. They usually have no warm-up.
- The user can **follow** one plan at a time. The followed plan sets Home's next workout and the "next day". Finishing a day of the followed plan moves it on, as today.
- The user can start any day of any plan at any time. That does not change the followed plan.
- All plans stay in one table, `programs`. The JSON in `programs.plan` stays the source of the days.

### User flow

1. Workout has three views: **Plan**, **Exercises**, and **History** (4.1).
2. **Plan** shows the next day and the week of the followed plan. **My plans** lists every plan and marks the one the user follows.
3. **New plan** asks: **Build one for my goal** (the plan builder, 4.11) or **Make my own** (an empty plan with one day).
4. A plan page lists its days. The user can add, rename, reorder, and remove days, choose the training days, and **Follow this plan**, copy it, stop following it, or delete it.
5. The day page (4.11) is the same for every plan. **Add exercise** also offers the user's own exercises.

### Data and migration (schema v5)

- `PlanItem.exerciseId` gets a third form: `user:<exercise id>` for an exercise the user made. Built-in guides (`bench-press`) and library moves (`lib:…`) do not change. Starting a day uses that row directly.
- `ProgramPlan.goal`, `level`, and `setup` become optional. The plan's name comes from `programs.name`, so the user can rename it. For a plan without a goal, the `goal`, `level`, and `equipment` columns hold `custom`.
- The v4 → v5 migration copies each old plan into `programs` with the same ID, one day, and `active = false`. Each exercise becomes one item: sets from `target_sets`, reps from `target_reps`. A missing target stays missing: the item gets one set and no reps, which starts exactly as today. A custom exercise gets a `user:` reference, and a built-in one keeps its `catalog_id`.
- Sessions that came from an old plan get `program_id` (the same ID) and `program_day = 0`. `template_id` stays as it is.
- The old tables stay in v5, but the app stops reading or writing them. If the copy fails, the migration stops, and nothing is lost. A later version removes the tables after the copy is proven on real phones.
- Export v5 has no template tables. Import of a v4 or older file copies its plans with the same function the migration uses.
- Encrypted backups restore through the normal migration.

### AI

- `propose_workout_plan` keeps its name and input. Approving a proposal makes **one** plan with one day for each proposed workout, not up to seven separate plans. It is saved, not followed. The user taps **Follow** if they want it.
- `list_workout_plans` returns every plan with its days. `get_roadmap` stays and returns the followed plan.
- The tool text in `app/lib/ai/contract.dart` and `gateway/src/contract.ts` changes, so the owner must redeploy the gateway.
- Proposals that are already waiting still approve, because their stored format does not change.

### States and failure paths

- **Migration failure:** The app shows the database error screen. The v4 data stays as it was. A test must prove this.
- **A plan whose exercise was archived:** The day still starts. The archived exercise is logged, as saved workouts do now.
- **Deleting the followed plan:** Ask first. Afterwards nothing is followed, and Home shows **Start workout**.
- **Deleting a plan:** Saved workouts keep their exercises and sets. `program_id` stays as a plain value.

### Build order

1. **Domain:** optional goal; `user:` references; one function that turns an old plan into a plan. Unit tests.
2. **Migration v5:** the copy, a `schema_v4.sql` fixture, and a migration test that checks every plan, item, target, and session link.
3. **Repository:** list, create, copy, rename, delete, follow, and day editing in `ProgramRepository`. Remove the template methods from `WorkoutRepository`. Export and import.
4. **AI:** proposal approval, `list_workout_plans`, tool text, gateway contract, and their tests.
5. **Screens:** the Plan section, the plan page, the new-plan choice, and the shared day page. Remove `plan_screen.dart` and the Plans section.
6. **Handbook:** 4.6, 4.11, data model (7.2, 7.5 schema history), AI (section 10), diagrams, build progress, and release notes.

Run format, analysis, generated-code checks, and all tests after each step. Test the migration on a real phone with real v4 data before release.

### Acceptance checks

- Every old plan, exercise, target, and session link survives the migration (test).
- A plan with no targets starts with one empty set for each exercise, as today.
- An AI proposal with three workouts makes one plan with three days, and nothing is followed until the user chooses.
- The Workout tab has three sections, and the user can reach every plan in two taps.
- Screen readers name each plan, day, and Follow button. Large text does not cut off day names.

### Owner choices (decided 2026-10-08: the first option of each)

1. **Name.** Call the one thing a **plan** ("Build a plan for my goal"), or call everything a **roadmap**. Recommended: plan.
2. **Old tables.** Keep `workout_templates` and `template_exercises` for one release, then remove them (recommended). Or remove them in v5.
3. **AI proposals.** Several proposed workouts become one plan with days (recommended). Or each workout becomes its own one-day plan.
4. **Following.** An approved AI plan or a new own plan is not followed until the user taps Follow (recommended). Or it is followed at once, as an imported roadmap is now.

## 4.13 Guided workout and voice cues

Built 2026-10-08 (D-031). The user calls it **Coach mode** (Me → During a workout). The timers and the voice did not change with the Chalk look; the screen did (4.15). Tested on one Android phone on 2026-10-09, before the new screen. The new screen is not tested on a phone.

**Flow.** By default the whole workout runs on its own, on times the user chooses in Me → **Times and voice**:

1. **Warm-up.** The user taps **Start warm-up**. Warm-up moves follow each other with no rest between them. A timed move (5 min on the bike) keeps its time. A move done for reps lasts **Each warm-up move** (Auto: about 3 s a rep).
2. **Rest after warm-up.** After the last warm-up move comes one rest (default 1 min).
3. **Sets.** A set lasts **Each set** (Auto: about 3 s a rep; a timed set keeps its time), then the rest starts: **Rest between sets** (Auto: the plan's rest, else 90 s). A ramp-up set rests 60 s. At the end of the rest the voice counts "Three, two, one" and the next set starts. The next exercise follows in the same way, until every set is done.
4. **Next set.** **Same** fills the next empty set with the weight and reps of the set just done. **Pyramid** adds 2.5 kg (5 lb) and takes off 2 reps (not below 1). The filled set is not marked done, and the user can change it on the dials. Missing values stay missing.
5. "Workout complete" plays when the user finishes and saves the workout, not before.

The user can still tap **Set done**, start the next set early, or add **+15 s** at any time.

**Taps at a change.** The main button changes in place when a set or a rest starts by itself. A tap in the first 0.7 s after the change is ignored, because it was meant for the button before (`GuideController.tapGuard`). This stops one late tap from ending a new set, or skipping a rest by a double tap.

**Run on its own.** Two switches: **End each set on time** and **Start the next set when rest ends**. Both are on by default. With them off, the user starts each set and taps **Set done**.

**Coach mode off.** The user logs sets by hand. A rest starts only when the user set a rest time, and it ends by the clock.

**Pause.** Pause stops the set clock and the rest. "Paused." and "Back to it." cut off any cue that still plays. On resume the rest goes on from where it was (`WorkoutRepository.resume` moves the rest start by the paused time).

**What is saved.** Only what was measured or confirmed:

- **Weight and reps:** a tap on **Set done** saves what the dials show. When a set ends on its timer, nobody confirmed the reps. The app asks for them during the rest ("Add reps").
- **Time:** the duration of a rep set is the time from its start to **Set done**. A timed set that ran to its time saves that time. A rep set that ended on a guessed time saves none.
- **Rest:** the rest really taken is saved on the set before, when the next set starts.

**Screen.** While the guide runs a live workout the screen stays on, so cues play on time (`core/screen_awake.dart`, shared with AI connections). It goes off when the workout ends or the guide is off.

**Voice.** 33 short cue clips and 95 exercise names in two ElevenLabs voices, Charlie and Matilda, bundled in `app/assets/voice/` (about 3 MB). `app/tool/voice/postprocess.py` cuts silence at both ends, sets each clip to the same loudness (mean −18 dB, peaks under −1 dBFS), and saves 96 kbps mono MP3. The app loads the clips of the chosen voice when a workout starts, and a new cue can cut off old cues. It lowers other audio, such as music, while a cue plays. No network request, and no workout data leaves the phone.

**Voice script (recorded 2026-10-08).** `app/tool/voice/phrases.json` holds the coach script for the `eleven_v3` model, with audio tags such as `[energetic]` that set the tone and are not spoken. `generate.py` makes a clip again when its text, model, or settings differ from `tool/voice/generated.json`, the record of what each bundled clip was made from. Run `python3 tool/voice/generate.py --dry-run` to see what would change. It reads the key from `ELEVENLABS_API_KEY` and never stores it.

**Exercise names.** The voice names the next exercise: "Next up: Bench press." `tool/voice/names.py` lists the coached exercises and the library exercises that plans use (95 names), with the name the plan shows. It writes `tool/voice/names.json` and `lib/domain/voice_names.dart`. Clips are in `assets/voice/<voice>/names/`. An exercise without a clip, such as one the user made, gets "Next exercise coming up."

**Cues and switches (2026-10-08).** One set of rules (`setPlan`, `restPlan`, `cueBetween` in `app/lib/domain/guide.dart`) drives both the live voice and the lock-screen alerts, so they never disagree. All cues are on by default; Me → Times and voice has a switch for each:

- **Halfway**: in a timed set of 30 s or more.
- **Ten seconds left**: in a rest of 20 s or more. When the next set is on a new exercise, the next exercise is named here.
- **3-2-1 countdown**: one word a second, before the end of a rest or a timed set of 8 s or more, with a light haptic.
- **End of rest and set**: "Time! Good set." and "Rest is up. Start when you're ready." With **Start the next set when rest ends**, the next set's cue ends the rest instead.

A cue is said only within 2 s of its time, and a late tick says only the latest cue, so nothing stale plays after the phone wakes.

**Ramp-up sets.** Their reps and share come from the exercise note ("50% × 8, 70% × 5"). The dials start at that share of the working weight, and the set time uses those reps.

**Phone locked (Speak when locked, on by default).** Who speaks depends on where the app is. On screen, the live voice speaks. When the app goes off screen (locked or another app in front), the live voice stops and the app sets the cues still to come as local notifications that play the same voice clip. When sets end and start on their own, every time ahead is known, so the app sets the whole chain: each set start ("Set two. Go!", "Last set.", "Warm-up."), countdowns, set ends, and rests, up to 150 alerts or 2 hours ahead. It stops at a set that waits for **Set done**. Back on screen, the app catches up: every set that the alerts said started, and that ended on its time, is saved as done at the time the alerts said; then the live voice goes on. A set the alerts did not announce waits for the user. Set-start clips are copies of the bundled clips (no new recordings). Back on screen, every alert is removed. On Android a quiet, ongoing card on the lock screen shows the rest or set clock (a system chronometer) and the next set. Countdown and other short alerts leave the screen after 4 s; end alerts after 2 min. The phone's silent mode and Do Not Disturb apply. Android 14 and later need **Alarms & reminders** for alerts on the second; Me → Times and voice offers it. Without it, only the end cues are set, because Android may deliver them late. The app asks for the notification permission once, on the first guided rest. Sound files: `app/android/app/src/main/res/raw/` (MP3) and `app/assets/voice/alerts/` (CAF for iPhone, copied to Library/Sounds on start), made by `app/tool/voice/alert_sounds.py`. Code: `app/lib/features/workout/lock_alerts.dart`.

**A set that ends while locked.** A timed set that ran out while the phone was locked ends at its set time, not when the app wakes: the saved time is the set time, the set is done at that instant, and the rest starts there.

**Plan time and measured time (schema v6).** A set has two time fields. `targetSec` is the time the plan asks for, such as a 45 s plank. `durationSec` is the time the set measured or the user typed. A plan day writes only `targetSec`. The time dial starts at the target. The v6 upgrade moves a target out of `durationSec` for open sets from a plan that have a time and no reps (`AppDatabase.moveTargetTimes`). Done sets keep their time.

**Settings.** Me → During a workout has **Coach mode**, **Voice**, and **Start the next set when rest ends**. **Times and voice** opens the rest: **Times** (Each warm-up move, Rest after warm-up, Each set, Rest between sets, Next set), **Run on its own** (two switches), and **Voice** (Charlie, Matilda, or Off; Speak when locked; one switch for each cue).

**Limits (To confirm).**

- The running set (its start, set time, and the last alerted set start) is saved in settings (`guide.running`), so after the app is closed and opened again, the set goes on, a timed set ends at its time, and the catch-up above runs. On start the app removes every lock-screen alert set before it closed, because those alerts no longer match the record.
- A running rest survives a restart, because it is saved on the session.
- The screen stays on during a guided workout. If the user locks the phone, the lock-screen alerts speak. They cover what is known ahead: a rep set has no set end, so its rest is set only after **Set done**.
- iPhone has no live lock-screen clock (that needs a Live Activity, a native widget extension; not built).
- On iOS, music may stay lowered after a cue. Check on a device.
- Exercises the user made are not named by the voice. A clip for each would need a network call; the app makes none.
- License: the clips were made on the owner's free ElevenLabs plan (non-commercial). A store release needs a paid plan and the clips made again (D-031).
- Screen reader: the set time has a spoken label. Check VoiceOver and TalkBack on devices.
- Code: `app/lib/domain/guide.dart` (rules), `app/lib/features/workout/guide_controller.dart`, `live_clock.dart`, `voice.dart`. Tests: `app/test/guide_test.dart`.

## 4.14 GPS runs, walks, and rides

Built 2026-10-12 (D-037, owner request: "full Strava like for running and walking and cycling"). Owner choices: GPS keeps recording with the screen off, with a notification; MapTiler free tier for maps; schema v7. New screens in the Chalk look 2026-12-22 (D-040). **Not tested on a real phone yet.**

### Purpose

Measure a run, walk, or ride (distance, pace or speed, time, route, splits, climb) as precisely as the phone's GPS allows, on the phone, with no account.

### User and trigger

- **User:** anyone who runs, walks, or cycles, with or without gym training.
- **Trigger:** Workout → Plan → **Also here** → **Run**, **Walk**, or **Ride**.
- **Preconditions:** no gym workout in progress; location allowed "while using the app"; the phone's location on.

### User flow

1. The user taps **Run**. The first time, the phone asks for location ("while using the app" only; RepArc never asks for "Allow all the time").
2. The recording screen opens. It is black while the clock runs, and light (or a lighter grey in dark mode) when paused. It shows one very large number: the clock until 10 m is measured, then the distance. Under it: time, pace now (rides: speed), and average. Then the route as one ink line, and the finished splits.
3. The user puts the phone away. Android shows the notification "Recording your run"; iPhone shows its blue location indicator. Recording goes on with the screen off or in another app. The phone gives one strong haptic for each kilometre or mile. There is no voice.
4. **Pause** turns GPS off and stops the clock. **Continue** starts a new segment, so no distance is counted across the pause (a bus ride during a pause adds nothing). The down arrow leaves the screen; recording goes on.
5. **Finish** opens a sheet: **Save run**, or **Discard run**, which asks again. With no distance yet, it offers **Keep going** or **End without saving**.
6. The activity page opens. The activity also shows in Workout → History with the gym workouts, and counts in Analytics.

### The activity page

From top to bottom: distance, moving time, and pace (rides: speed); the route, which draws itself once; and then:

- **How hard was it?** 0 to 10, optional. It counts in training load (6.4).
- **A chart along the route** with up to three tabs: Pace (or Speed), Height, and Heart rate. Height shows only when the route rises and falls by 5 m or more. Heart rate shows only when the health store has readings for at least 70% of the time.
- **Splits** for each kilometre or mile.
- **Best efforts** and **Predicted times**, for runs only. A best effort is the fastest stretch of 1 km, 1 mile, 5 km, 10 km, or a half marathon without a pause. A predicted time uses the Riegel formula (time × (new distance ÷ old distance)^1.06) from an effort of 3.5 minutes or more. It never predicts more than a half marathon, or more than about 4 times the distance that was run.
- **Heart rate zones** and metres for each heartbeat, when heart rate is there (6.4).
- **Details:** the time from start to finish, climb, the fastest 10 seconds, and energy.

**Energy** is an estimate: METs × body weight in kg × hours of moving time. METs come from the [2024 Compendium of Physical Activities](https://pacompendium.com/running/) for the average speed on level ground. It shows only with a body weight, GPS distance, and at least 5 minutes, and never when the user hides calories.

Rename and delete are in the page's menu.

### How precise it is (`app/lib/domain/track.dart`)

- Raw GPS fixes are saved as the phone gives them (about one a second). All filtering happens when numbers are worked out, so a better rule can recompute old activities.
- Fixes with poor accuracy are dropped (over 20 m for runs and walks, 25 m for rides), and so is any fix that would need a speed the activity cannot reach (over 11 m/s running, 4 m/s walking, 25 m/s riding): a GPS jump or a car.
- A Kalman filter smooths position, weighing each fix by its accuracy against how far the user could have moved. Raw GPS zig-zags a few metres to each side, which adds about 10% to a walk.
- A step counts only when it is longer than the two fixes' uncertainty, so standing still adds no distance. Each segment ends at its last raw fix, so the smoothing lag is not lost.
- Moving time leaves out stops (slower than 0.4 m/s walking, 1 m/s running, 1.5 m/s riding) and gaps over 60 s. Pace is moving time over distance. A gap in the fixes shows as a gap in the chart. Splits are interpolated to the exact point where each km or mile was reached.
- Climb uses GPS height with a 3 m dead band; it is an estimate. Top speed is over at least 10 seconds.
- Tests (`app/test/track_test.dart`): a noisy 1 km walk (±4 m on every fix, five seeds) measures within 3%; a square route keeps its corners; 10 minutes standing still adds less than 15 m; jumps and poor fixes are dropped; nothing is counted across a pause.
- **Limits:** GPS under trees, between tall buildings, and indoors is worse; with GPS only, a treadmill run measures nothing (see "Without GPS" below). Phone GPS is usually within 1–3% on an open route. **To confirm:** checks against a measured route on real phones.

### Without GPS: distance from steps (2026-11-08, schema v8)

Owner report: "run, walk and ride just finding GPS". Owner ask: make it work without the map.

- **Why GPS can fail:** with **approximate** location (Android "Approximate", iPhone "Precise: Off") fixes are hundreds of metres off and arrive rarely, so every fix fails the 20 m limit. Indoors there is often no fix at all. The app now checks for approximate location at start and asks once for precise (Android's "Change to precise" dialog; iPhone's one-session request, `NSLocationTemporaryUsageDescriptionDictionary` key `ActivityRecording`).
- **Status line:** "Searching for GPS" for 30 s, then "Still no GPS. Go outside, away from tall buildings. Steps count until then"; with a fix that is too poor, "Weak GPS, ±48 m. Needs ±20 m". "GPS ready" shows when the accuracy is half of the limit or better. It updates each second.
- **Steps next to GPS:** runs and walks also count steps with the phone's step sensor (Physical activity on Android, Motion & Fitness on iPhone; asked when a run or walk starts). Steps are saved every 3 s with the fixes, and not while paused.
- **Which distance counts** (`bestDistance` in `app/lib/domain/track.dart`): GPS, when it measured at least half the distance the steps suggest; else steps × step length (0.415 × height walking, 0.6 × height running, height from Me, 170 cm without one). Moving time is then the elapsed time. The activity page says "Estimated from N steps and your height. GPS did not measure this one." and hides the route, the chart, splits, climb, and top speed.
- **Steps only:** when location is refused, off, or approximate, Run and Walk show a **No GPS** sheet with **Record with steps**. GPS stays off; the screen shows "Steps only, no GPS", time, distance, and steps. Rides need precise GPS and show a message instead.
- **Data:** `activities.uses_gps` (false for steps only), `activities.steps`, `activities.distance_source` (`gps` or `steps`, set at Finish; null before v8). Backups from v7 restore as GPS activities.
- **Tests:** `track_test.dart` (step length, which distance wins), `activity_flow_test.dart` (steps-only run saved as an estimate; refused step sensor starts nothing), `migration_test.dart` (v7 to v8), `data_controls_test.dart` (v7 file restores).
- **To confirm:** step length against a measured route on real phones; whether the owner's phone had approximate location or no fix (test the release on the phone).

### Data

- **Create:** `activities` (kind, name, status, start, end, paused time, segment, UTC offset, time zone, distance in metres, moving seconds, climb in metres, top speed in m/s, note, and since schema v9 how hard it was) and `activity_points` (time, latitude, longitude, accuracy, altitude, altitude accuracy, segment). Schema v7 with a tested upgrade from v6.
- **Read:** the points, to draw the route and work out the numbers.
- **Update:** name and note. The summary is saved at **Finish**.
- **Delete:** one activity with its points (cascade), or everything in Me → Export or delete. Export and backup include both tables under a new `activity` scope; the AI file export leaves routes out unless the user ticks **Runs, walks, and rides**.
- **Units and time:** metres, seconds, and m/s stored; km or mi from Me → Units. UTC instants with the start's UTC offset.
- **Retention:** until the user deletes it.

### States and failure paths

- **Location refused:** nothing starts; a message says why. **Refused for good:** a **Settings** action. **Location off:** a **Turn on** action.
- **Weak or no GPS:** the status line says so; fixes that are too poor are not used.
- **GPS lost** (location switched off mid-run): "GPS lost. Is location on?" The recording waits; fixes count again when they come back.
- **App closed or the phone restarts:** fixes are saved every 3 seconds, so at most 3 seconds are lost. When RepArc opens again, recording goes on (the app shell restarts GPS); the gap is a straight line if the speed is possible, else a new start.
- **Two things at once:** a GPS activity cannot start while a gym workout runs, and only one activity records at a time.

### Privacy and security

- Routes are where the user lives and trains. They stay on the phone and are never sent to RepArc or any server.
- **Map images:** a build with a MapTiler key shows **Show map** under the route. Only that tap loads map images, and only on that page. Those requests show MapTiler roughly which area is on screen. Without the tap, or without a key, the app makes no map request and the route is a line on the page. The key is a GitHub secret (`MAPTILER_KEY`), passed at build time; it is not in the repository.
- Permissions: location while in use (`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`), a location foreground service (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`) on Android; `NSLocationWhenInUseUsageDescription` and the `location` background mode on iPhone. No background location permission.
- Logs never contain coordinates.

### Accessibility and motion

- Each large number on the recording screen reads as one phrase ("Distance 2.31 kilometres"). The route and the chart have a text label. Splits read as "Kilometre 3" with the time.
- Large text: numbers scale down to fit their box instead of cutting off.
- **Finish** and **Pause** are large buttons at the bottom, for use while moving. Haptics confirm start, pause, and finish.
- Motion: the change between black and light spreads from the finger, and the finished route draws once. Both are immediate with reduced motion.

### Analytics and reporting

- **User progress:** distance, moving time, pace, climb, and splits per activity. Analytics counts activities in active minutes, training load, heart rate zones, and the number of workouts in a week. Home puts a plate on the week's bar for each.
- **Product-use events:** none.

### Health apps

With **Workouts** on under writing in Me → Health, each finished run, walk, or ride with distance is written once to Health Connect or Apple Health as a running, walking, or biking workout with its start and end. Distance and route are not written: that needs separate write permissions RepArc does not ask for.

### Acceptance checks

- [x] Numbers from points: distance, moving time, pace, splits, climb, top speed (`track_test.dart`).
- [ ] Start, pause, resume, finish, discard, restore after restart, and refused permission (`recorder_test.dart`, `activity_flow_test.dart`). On 2026-12-22 four tests in `activity_flow_test.dart` fail, because they look for the old buttons.
- [x] v6 to v7 upgrade, export, restore, and delete (`migration_test.dart`, `activity_repository_test.dart`).
- [x] Health write of activities once each (`health_sync_test.dart`).
- [ ] On a real Android phone: a run with the screen off, the notification, battery use over an hour, and distance against a measured route.
- [ ] On an iPhone: background recording and the blue indicator.
- [ ] TalkBack and VoiceOver on the recording screen and the activity page.
- [ ] Predicted times and energy against a runner's real results.

### AI context

- **Purpose:** record GPS runs, walks, and rides on the phone, precisely, with no account.
- **Must preserve:** raw points stay raw; missing summary values stay null; nothing is counted across a pause; routes never leave the phone except in user exports; map images load only after a tap.
- **Must not:** ask for background ("all the time") location; send coordinates to any server; write routes to a health app without a new owner decision.
- **Code:** `app/lib/domain/track.dart`, `app/lib/domain/efforts.dart`, `app/lib/data/activity_repository.dart`, `app/lib/activity/`.

## 4.15 Live workout screen, dials, and plate maths

Built 2026-12-22 (D-039, D-040). Not tested on a real phone. Code: `live_session_screen.dart`, `live_stage.dart`, `loaded_bar.dart`, `live_list.dart`, `set_dock.dart`, and `live_end.dart` in `app/lib/features/workout/`; `app/lib/core/dial.dart`; `app/lib/domain/plates.dart` and `set_hints.dart`.

### The screen

The live workout fills the screen, above the tabs. It is black before the first set and while the user lifts. In a rest it is light, or a lighter grey in dark mode. So the user can see across the room if it is time to lift. The new colour spreads from the button that was tapped.

From top to bottom:

1. **Head.** A down arrow leaves the screen; the workout keeps running. The name (a tap renames it), the total time, and pause.
2. **The bar.** The bar with the real plates for this set, in their colours. It bends a little as the weight nears the user's best. A dumbbell, a weight stack, or a plain clock shows for other equipment.
3. **The clock,** in the middle of the bar, with one word: "Set 2 of 4", "Rest", "Warm-up", "Paused", or "Done". Two thin rings go around it. The outer ring has one dash for each set of the workout. The inner ring fills in a set and empties in a rest.
4. **The kit line:** "Each side 15 + 1.25", "One dumbbell in each hand", or "Set the pin". A tap opens the plates of the gym, or the coaching.
5. **The sets** of the current exercise as plain lines, with last time's result. Then **How to**, **Swap**, **Add a set**, and **Skip**.
6. **The other exercises,** one line each. The warm-up is one line, "Warm-up, 2 of 5". Then **Add an exercise** and **Finish early**.
7. **The dock** at the bottom: the dials, and one main button.

A tap on a done set opens it in the dials. The button then says **Save set 2**.

### The dials

- **Weight** and **reps** sit side by side. A timed set has a time dial instead.
- Drag or flick to change. Tap a neighbour to step to it. Tap the middle to type a number. A screen reader changes it with an up or down swipe.
- One step of the weight dial is a change the user can really load. A bar moves by its lightest pair of plates. Dumbbells move by 1 kg under 10 kg, then by 2.5 kg, or by 5 lb.
- **What the dials show is what the button saves.**

| When | Main button |
|---|---|
| No exercises | **Add an exercise** |
| Before a set | **Start warm-up**, or **Start set 1** |
| In a set | **Set done** |
| In a rest | **Start set 2**, with **+15 s** beside it |
| Every set is done | **Finish workout** |

### What the dials start with

`set_hints.dart` picks the first rule that fits:

1. A value the set already has.
2. A ramp-up set: its share of the working weight.
3. A later working set: the set before it.
4. The first working set, with a rep range in the plan and a last workout with weight (double progression):
   - Every set reached the top of the range: 2.5 kg or 5 lb more.
   - A set was under the bottom of the range: about 5% less.
   - Otherwise: the same weight and one more repetition.
5. Last time's values.
6. The plan's reps, with no weight. For a first time, see 4.11, "First weights".

A suggestion is never saved without a tap.

### Plate maths

- Plates: 25, 20, 15, 10, 5, 2.5, and 1.25 kg; or 45, 35, 25, 10, 5, and 2.5 lb. Bars: 20, 15, 10, and 7.5 kg; or 45, 35, 25, and 15 lb. A curl bar starts as 10 kg or 25 lb.
- The user turns off the plates the gym does not have: in Me → Your gym, in the plates sheet, or in the calculator.
- The app finds the fewest plates that make the weight. If no set of plates makes it, the app shows the heaviest load that is not more, and says what is missing.

**Plate calculator** (Workout → Also here → Plate calculator). One dial for the weight, the bar with its plates, the choice of bar, and the plates of the gym. **From a set you did** gives the estimated one-rep max from a weight, reps, and reps left, and a table of weights for 1 to 15 reps, rounded down to 2.5 kg or 5 lb.

### Finish

- **Finish workout**, or **Finish early**. Finish early asks "Finish with 5 of 12 sets?" with **Finish and save** or **Throw it away**, which asks again. With no done set, **Leave** ends the workout and saves nothing.
- **The end page.** The heaviest bar of the workout swings and comes to rest. It says "Done and saved", or "New best" with the lift (4.7). Then the minutes, the sets, and the kilograms lifted; **How hard was it?** (4.5); and each exercise. **Share** is there only for a new best. It makes an image with only the lifts shown. **Back to Home** ends the page.

### States and failure paths

- **The app closes:** the workout, the running set, and the rest come back (4.13).
- **A save fails:** a message says so, and the set stays open.
- **Reduced motion:** the plates, the digits, the colour, and the end bar do not move.
- **Two workouts:** not possible. A start button opens the live one.

### Acceptance checks

- [x] Plates for kg and lb, missing plates, and bars (`plates_test.dart`).
- [x] First values for ramp-up, progression, and first time (`set_hints_test.dart`).
- [x] A workout from start to finish on the new screen (`live_workout_test.dart`).
- [ ] A full workout on a real phone, with one hand.
- [ ] TalkBack, VoiceOver, and large text.
- [ ] Frame rate while the colour spreads and the plates slide.

### AI context

- **Purpose:** log a set with one tap, and show which plates to load.
- **Must preserve:** the dials and the saved values are the same; missing stays missing; the plates are always in words too.
- **Must not:** draw a bar for a machine or a cable, suggest a first weight from body weight (D-042), or make the user wait for a motion.

## 4.16 AI context for this section

- **Purpose:** Record a workout with enough detail for later review.
- **Flow:** Pick a day, start, log sets, pause, finish, review, edit.
- **Reliability:** Local save comes before sync.
- **Data:** Preserve units, order, time, and source.
- **Safety:** Do not infer form, injury, or calories from set data.
- **Done when:** A session survives offline use, app closure, and restart without losing a set.
- **Catalog:** Built-in, original, 36 exercises (D-016). Coach review is **To confirm**.
- **Plans:** Generated, then owned and edited by the user (D-025). Warm-up first, every day.
- **To confirm:** Everything in this section on a real phone, and further personal-record rules.
