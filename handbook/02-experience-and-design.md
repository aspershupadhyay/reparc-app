---
title: Screens, design system, and motion
status: active
owner: product-design
updated: 2026-12-22
---

# Section 3: Screens, design system, and motion

This section describes the app in the Chalk look (D-040), as it is in the code on 2026-12-22. It has not been tested on a real phone. Screen readers, large text on a device, and frame rate are **To confirm**.

## 3.1 Navigation

Use five persistent bottom tabs in this order:

1. **Home:** the week, the next workout, and today in three lines.
2. **Workout:** the plan, the exercises, the history, and live workout logging.
3. **Meal:** the day's plate and the food log.
4. **Analytics:** progress from the user's own records.
5. **Me:** the body, the plan, the gym, food, look, connections, and data controls.

Keep the five tabs visible on the main app screens. Open detail pages inside the selected tab. Preserve each tab's scroll and navigation state when the user changes tabs.

Some pages open above the tabs, because they need the full screen or can open from more than one tab: setup (`/welcome`), the live workout (`/live/:id`), the recording screen (`/track/:id`), a metric's page (`/trend/:metric`), and the method pages (`/how`).

The Workout tab owns the exercise library, exercise details, plans, history, and live logging. Do not make users open a separate Activity tab to find them.

The Me tab owns connection controls. Keep AI connections separate from health permissions.

Open a live workout as a full-screen flow. Keep its state when the user leaves the screen or locks the phone. The user can always go back to it: Home and Workout show **Continue workout**, and Meal, Analytics, and Me show a bar above the tabs with "Workout running" (or "Paused") and the clock.

See [Product and data diagrams](13-diagrams.md) for the navigation and record flows.

### Five-tab bar

Five equal, labelled destinations, each with the app's own line icon (`AppGlyph` in `app/lib/core/icons.dart`). The bar is translucent and the page scrolls under it. The selected tab is ink, with a short line above it. The other tabs are grey, and their labels stay readable. Do not hide labels to fit the bar. Keep every item at least 48 logical pixels high.

**Motion:** The line slides to the new tab once. The bar does not bounce. With reduced motion the change is immediate.

## 3.2 Home screen

Home answers three questions, in this order. It has no greeting, no rings, no shortcuts, and no detailed charts.

1. **How is my week?** The week is a bar. Each finished workout is a coloured plate. Each planned workout still to do is an outline. The weekday is under each plate. A new plate slides on once. Below the bar: "2 of 4 this week", and chalk marks for the weeks in a row (Section 6.7).
2. **What do I do now?** The next workout: its name, when, about how long, and its first lift with the weight. One main button: **Start workout** on its day, **Start it now** on another day, or **Continue workout** when one is live. With no plan: "No plan yet", **Start workout**, and **Choose a plan**.
3. **How is today?** Three lines: food left today, steps, and body weight. Each line opens its page.

Home shows one notice at most, in this order: an app update, an AI plan to review, a backup reminder.

**Week rule:** A finished workout first takes its own weekday, then the nearest planned day that is still open. An extra workout is an extra plate. Days before the plan started are not counted. Code: `app/lib/domain/week_plan.dart`.

Setup (3.15) opens over Home once, for a user with no history, no plan, and no live workout.

## 3.3 Meal tab

The first supplied image was the layout reference for this tab. Keep the image for its idea: the day first, then the food by meal. The colours, pills, and rings of the image are not used (D-040).

![Supplied meal planner UI reference](references/meal-ui-reference.png)

The page shows a week of days, a dinner plate from above with the food on it, one large number, one bar for protein, and one line for each meal. See [Section 5](04-meals.md) for what each part does.

Do not use the image's example name, food, or values as app content or default records.

## 3.4 Workout tab

The second supplied image was the layout reference for this tab. Keep it for its idea: the next workout first, then the library.

![Supplied workout UI reference](references/workout-ui-reference.png)

The tab has three views as large words: **Plan**, **Exercises**, and **History**. See [Section 4](03-workouts.md) for each view and for the live workout.

In a live workout, show set count, set or rest time, and total time as separate values. Do not copy names, logos, people, or branded assets from a reference image.

## 3.5 Analytics screen

Six views as large words: **Today**, **Training**, **Heart**, **Sleep**, **Food**, and **Body**. Each view opens with one plain sentence, then its chart, then the details. The ranges are rolling windows that end today, so they are named "7 days", "30 days", and "90 days". Home's week is the calendar week, Monday first. The user can open a result to see the records or days behind it, and a **How** link to see the method. See [Section 6](05-analytics.md).

## 3.6 Me tab and data controls

The page opens with the user's body (male or female), weight, height, age, and **Change**. The groups are:

- **Your plan:** goal, training days, experience, and extra work for.
- **Your gym:** the bar, and the plates the gym has.
- **Food:** goal, diet, activity, daily target, and **Show calories**.
- **Look:** Auto, Light, or Dark. **Units.**
- **During a workout:** Coach mode, Voice, Start the next set when rest ends, and **Times and voice** (or the rest timer when Coach mode is off).
- **Connections:** **Health** and **AI connections**.
- **Your data:** Back up and restore, Export or delete, Privacy, and **App updates** (or **Version** in a store build).
- **About:** licences and support.

Do not hide data controls under a vague label such as "More". Put update controls under **Me → App updates**. Show the installed version, the latest known version, the last check, release notes, and **Check for updates**. Offer **Check automatically** (on by default for GitHub test builds, D-029). Explain that the phone's installer, or the store, does the install.

## 3.7 One design system

**Accepted style (owner, 2026-12-22, D-040): Chalk.** Black, white, and steel. Strong colour comes only from real things and from status:

- **Gym plates**, in the colours of competition plates.
- **Food**, in the drawings of the food.
- **Status:** success, warning, and error, always with a word or an icon.

One design system, with a light and a dark mode and an Auto option that follows the phone. No separate palette or font for Workout, Meal, or Analytics. The logo keeps its lime (D-034); nothing else in the app is lime.

**Font:** Inter on every phone. It is bundled as one variable font. Inter uses the SIL Open Font License; keep its licence notice. Source: https://github.com/rsms/inter

**Icons:** the app's own line icons on a 24-pixel grid for tabs and common actions (`app/lib/core/icons.dart`), and a reviewed subset of **Lucide** for the rest. Lucide uses the ISC licence. Source: https://lucide.dev/license

### Image and asset rules

Use images when they help a user choose a food, recognize an exercise, or understand a movement. Keep decorative images out of logging controls. Resize images for their displayed size. Load optional image collections only when needed. Keep the first app download small. Record the license and source for every image, exercise diagram, font, and icon. Do not reuse the people, photos, brand, or example data in the supplied references.

## 3.8 Design tokens

Define each colour and size once. Screens must use these named roles. Do not add screen-only token sets. Colours are in `app/lib/core/palette.dart`; sizes are in `app/lib/core/tokens.dart`.

### Palette

| Role | Light | Dark | Use |
|---|---|---|---|
| Background | #F6F6F7 | #0E0F11 | Every page |
| Surface | #FFFFFF | #17181B | A raised area |
| Surface, second | #EAEBED | #1E2023 | Quiet buttons, fields |
| Line | #E1E2E5 | #25272B | Lines between rows |
| Track | #DDDEE2 | #2A2C31 | The empty part of a bar |
| Bar | #C6C8CE | #45484F | Quiet chart bars |
| Ink | #111214 | #F4F5F6 | Text, main button, selection, main line of a chart |
| Ink, soft | #62656B | #9A9DA4 | Supporting text |
| On ink | #FFFFFF | #111214 | Text on the main button |
| Sheet | #FBFBFC | #17181B | Sheets |
| Success | #1E7B3C | #4CC26B | Status only |
| Warning | #9A5B00 | #E5A73B | Status only |
| Error | #C4161C | #FF6B62 | Errors and Delete only |

Four grey tones (`tones`) separate parts of one chart, such as heart zones. Each tone is at least 3:1 on the background.

**Black screens.** The live workout and the recording screen are almost black (#050506) in both modes while the clock runs (`Palette.work`). During a rest in a workout, or a pause in a recording, they change to the light palette, or to a lighter grey (#2B2D32) in dark mode (`Palette.restDark`).

**Plates** (`PlateColors`):

| Plate | Colour |
|---|---|
| 25 kg | Red #DB4A42 |
| 20 kg, 45 lb | Blue #3F7FE8 |
| 15 kg, 35 lb | Yellow #E9B93B |
| 10 kg, 25 lb | Green #3DA35D |
| 5 kg, 10 lb | White #E6E7EA |
| 2.5 kg, 5 lb | Grey steel #94969F |
| 1.25 kg, 2.5 lb | Chrome #B4B6BD |

The app always says the plates in words too ("Each side 20 + 1.25"), so colour is never the only signal.

`app/test/palette_test.dart` checks the contrast of the text and icon pairs. This is a calculated check. A review on real devices is still required.

### Spacing and shape

| Token | Value |
|---|---|
| Spacing | 4, 8, 12, 16, 24, 32 logical pixels |
| Side margin of a page | 20 |
| Space above a new section | 44 |
| Corners | 10 (small), 14 (controls), 18 (large), 28 (top of a sheet) |
| Icons | 20 and 24 |
| Smallest touch target | 48 |
| Main button | 56 high, round ends |
| Widest column | 620, centred on a wide screen |

### Hierarchy rules

- **One focal point.** Each screen has one thing that the user sees first: one large number, one picture, or one main button.
- **Lines, not boxes.** Rows are plain lines with space between groups. Do not put a card in a card.
- **One large number.** The number is the reading of the chart below it. The unit is small and next to it.
- **Section titles** are 22 pixels, bold, in sentence case. Do not use small grey capitals.
- **Colour.** Ink for the main thing, soft ink for the rest. Do not use a colour to decorate.
- **One selector style.** Words with a line under the chosen one (`TextTabs`) for the views of a page. The grey segmented control (`PillTabs`) for two to four values of a setting. Round choices (`PillButton`) for a longer list.
- **Less text at once.** Show the short fact in the row. Keep the detail on the page or the sheet that the row opens.
- **The same idea looks the same everywhere:** the loaded bar, the plate, the body, and the chalk marks each have one meaning.

## 3.9 Type scale, components, and states

### Type scale

Inter, with its optical size. The text theme is in `app/lib/core/theme.dart`. Sizes are logical pixels at the phone's normal text size; they grow with the phone's text setting.

| Role | Size | Weight | Use |
|---|---:|---|---|
| displayLarge | 44 | 700 | The big number |
| displaySmall | 34 | 700 | Page title |
| headlineSmall | 28 | 700 | A number in a row |
| titleLarge | 22 | 700 | Section title |
| headlineMedium | 21 | 600 | A choice in setup |
| headlineLarge | 20 | 600 | The unit next to a big number |
| labelLarge | 17 | 600 | Main button |
| titleMedium | 16 | 600 | Row title |
| bodyLarge | 16 | 400 | Text |
| titleSmall, labelMedium | 15 | 600 | Small title, quiet button |
| bodyMedium | 15 | 400 | Text in a row |
| bodySmall | 14 | 400 | Supporting text |
| labelSmall | 12 | 400 | Chart labels |

Large sizes have tighter letter spacing. Numbers that change use figures of one width, so they do not move sideways.

### Shared components

| Part | File | What it does |
|---|---|---|
| `AppPage`, `HeadButton`, `PageTitle` | `core/chalk.dart` | The page: a large title that moves into the bar when the page scrolls |
| `LineRow`, `SwitchRow`, `PickRow`, `StepList` | `core/chalk.dart` | Rows |
| `BigNumber`, `Roll` | `core/chalk.dart` | A large number whose digits roll to the new value |
| `TextTabs`, `QuietButton`, `PillButton`, `FindField` | `core/chalk.dart` | Choices, the quiet grey button, and search |
| `FillBar`, `Tally` | `core/chalk.dart` | A bar that fills; chalk marks in fives |
| `ReadChart`, `BandTrack`, `MeterRow` | `core/charts.dart` | Charts (6.4) |
| `StepDial` | `core/dial.dart` | A dial for a number (4.15) |
| `PillTabs`, `SheetBody`, `showAppSheet`, `confirmAction`, `guardedWrite`, `EmptyState` | `core/widgets.dart` | Segmented control, sheets, questions, safe saves, empty pages |
| `LoadedBar`, `ClayBody`, `Dish` | feature folders | The bar with plates, the 3D body, the plate of food |

Do not build a shared component until at least two screens need the same behavior.

### States

Each screen and reusable component must define:

- Default, pressed, and disabled state.
- Loading, success, and error state.
- Empty state where relevant.
- Accessibility label and focus order.

Do not use color as the only status signal.

## 3.10 Motion principles

Motion must explain a state change, show a relationship, or confirm an action. Decorative motion must not delay logging.

- Keep motion short and purposeful.
- Do not autoplay a carousel.
- Do not use continuous shimmer after content has loaded.
- Do not use parallax, spinning, or large zoom effects in common flows.
- Do not move a field while the user enters a number.
- Do not make a user wait for an animation before the next action works.
- Keep animations interruptible.
- Stop repeating motion when the user leaves the screen.

The screen must remain clear when motion is disabled.

## 3.11 Motion tokens and behavior

One shared motion system, from the accepted prototype (`Motion` in `app/lib/core/tokens.dart`). The values are not yet checked on a real phone.

| Token | Duration | Use |
|---|---:|---|
| quick | 160 ms | A press |
| standard | 200 ms | A small change |
| chart | 220 ms | A chart that changes after new data |
| expanded | 280 ms | A panel that opens |
| page | 340 ms | A change of tab or view; the line under a word |
| push | 460 ms | A page or a sheet that opens |
| flood | 560 ms | A colour that spreads from the finger |
| settle | 600 ms | Rolling digits |
| fill | 700 ms | A bar or a ring that fills |
| draw | 1,000 ms | A line that draws itself |

Two curves of our own: **glide** starts fast and lands softly, for all movement. **Seat** goes a little too far and comes back, for a plate that meets its collar.

### Motion map

| Event | Motion | Rule |
|---|---|---|
| Tab change | The line slides to the tab | Labels stay visible |
| Open a page | The page slides in. On Android the back swipe shows the page below (predictive back). On iPhone the page follows the swipe | The system's own back gestures work |
| Open a sheet | The sheet rises and the page behind steps back (`app/lib/core/under_sheet.dart`) | A drag down closes it. The page behind keeps its place in the widget tree, because a screen reader lost the page when it moved |
| Light, dark, or a new phase in a workout | The new colour spreads from the finger | The clock does not stop |
| Load or unload a plate | The plate slides on and settles | The dial works at once, without a wait |
| Change a number | The digits roll | Screen readers hear the value, not each digit |
| Complete a set | One short haptic, and the set's mark fills | The next action works at once |
| Add or remove food | The food lands on the plate, or leaves it | **Undo** shows after a removal |
| Open a chart | The line draws once | Not again on scroll |
| Finish workout | The bar swings and comes to rest | No confetti. **Back to Home** works at once |
| Build the plan in setup | The bar lifts and bends into the logo | One time. Still with reduced motion |

Do not show a success animation before the local save succeeds. If saving fails, show the error state.

## 3.12 Reduced motion, haptics, and sound

Read the operating system's reduced-motion setting. Replace movement with a fade or an immediate change. The app does this in one place (`reduceMotion` in `app/lib/core/motion.dart`). Digits do not roll, plates do not slide, the exercise photos stand still, and setup does not move on by itself.

Do not require sound. The only sounds are the coach's voice cues in a workout, which the user can turn off (4.13). The app has no sound effects.

Use haptics for clear events: a detent of a dial, a completed set, a choice, and one heavy tick for each kilometre or mile. Respect system settings.

Apple advises developers to adapt motion that can cause discomfort. Flutter documents animation tools and performance checks. Sources: https://developer.apple.com/design/human-interface-guidelines/motion/ and https://docs.flutter.dev/ui/animations

## 3.13 Animation performance

Test animations in optimized profile or release builds on target devices. Use Flutter DevTools to inspect slow frames and unnecessary rebuilds.

At 60 frames per second, one frame has about 16.7 ms. At 120 frames per second, one frame has about 8.3 ms. These are frame budgets, not guaranteed app targets.

**To confirm:** Supported devices, refresh rates, and the acceptable slow-frame rate. The Chalk look has no measurement on a phone yet. Record the device and build for every measurement.

Avoid rebuilding a large screen for each animation tick. Do not animate large images or blur surfaces without profiling. Flutter's performance guidance describes common costs for opacity, clipping, and repeated widget work. Source: https://docs.flutter.dev/perf/best-practices

## 3.14 Accessibility and motion review

- Label every icon-only action for screen readers.
- Support large text and device text scaling.
- Keep workout controls easy to tap with one hand.
- Keep focus order logical after adding or deleting a row.
- Announce saved, failed, and completed states.
- Respect reduced motion.
- A dial changes with a screen reader's up and down swipe, and the user can type the value.
- A chart reads as one sentence. A picture (bar, plate of food, body) has a label in words.
- Test with VoiceOver and TalkBack.
- Test motion and focus on a real phone, not only a simulator.

**Not done yet:** a test of the Chalk screens with VoiceOver, TalkBack, and large text on a phone.

## 3.14.1 Exercise photos and the body

**Photos.** An exercise's start and end photos play as one slow repetition of 5.5 s: 1.0 s at the start, 1.3 s to the end position, 0.9 s hold, and 2.3 s back. A tap stops and starts it. With reduced motion it stands still, and a tap shows the other position.

**The body.** The app draws two clay-grey bodies, male and female (D-033, update of 2026-12-22). The body matches the user's own (Me). A drag turns it. A tap on a muscle selects it. Muscles are lit in ink tones, not in colour. It is on Workout → Exercises, on an exercise page, in setup, in Analytics → Training, and in Me. Code: `app/lib/features/exercises/body3d/`.

The Motion Lab (animated 3D exercise demos) is not in the app. It is D-038, **Proposed**.

## 3.15 First-run setup

Built 2026-12-22 (D-040, D-041). It replaces the setup of 2026-11-09. Not tested on a real phone. See diagram 1a in [Product and data diagrams](13-diagrams.md).

**Who sees it.** A user with no history, no plan, and no live workout, who has not finished or skipped setup. A user who updates the app is never sent there. **Me** does not reopen it; each answer has its own row in Me.

**Welcome.** "Seven questions. Seven plates." **Load the first plate** starts. **Skip for now** goes to Home, and setup does not come back.

**Seven questions.** Each answer slides one plate onto a bar at the top. A single choice moves on by itself after a short moment; with reduced motion the user taps **Continue**. The user can go back to any question.

| # | Question | Answers |
|---|---|---|
| 1 | What are you training for? | Build muscle, Get stronger, Look balanced, Get lean and fit, Master my bodyweight |
| 2 | How long have you trained? What can you use? | New to it, Some experience, Experienced. A full gym, Dumbbells and a bench, No weights |
| 3 | Which days suit you? | Two to six weekdays. Days are suggested from the first two answers |
| 4 | Anything to give extra work? | None, one, or two areas, on the body or as buttons |
| 5 | A little about you | Sex, age, height, weight |
| 6 | What should food do for you? | Goal for body weight, and diet |
| 7 | How active are your days? | Five levels |

- Sex can be "Rather not say". Then the app gives a protein target and no energy target, because the energy formula needs it.
- Under 18, the app gives a protein target only, and says so.
- An answer the user leaves out stays empty. It is never filled with a guess.
- Units start as kg, km, and cm. In the United States, Liberia, and Myanmar they start as lb, mi, and ft.

**Build my plan** saves all answers, the plan, and the first body weight in one database transaction. If it fails, nothing is half saved, and the user can try again.

**One access page.** After the questions, one page asks "What may RepArc use?" with the line "Pick what you want. None of it is needed." It has at most two rows:

| Row | What a tap opens |
|---|---|
| Sleep, heart and steps | One system sheet with every type the app reads. It never asks to write |
| Alerts when a rest ends | The phone's notification question |

- Nothing opens until the user taps a row.
- A row that is already allowed, or that this phone cannot use, does not show. With no rows, the page does not show.
- After a refusal the row says "Not allowed. You can turn it on later in Me." The app does not ask again by itself.
- **Continue** always works.
- Location is not here. The app asks for it when the user starts the first run, walk, or ride (4.14).

**Your plan is ready.** The loaded bar lifts and bends into the RepArc mark. The page shows the days of the plan and the daily targets. **Go to Home** slides the page up, and Home is under it.

Code: `app/lib/features/onboarding/`, `app/lib/domain/answers.dart`, `app/lib/domain/height.dart`. Tests: `app/test/setup_test.dart`.

### Visual quality gate

Before a screen is ready for release:

1. Compare it with the approved screen flow and the accepted prototype.
2. Check spacing, alignment, type, and color against shared tokens.
3. Check loading, empty, error, saved, disabled, and offline states.
4. Check large text and screen-reader behavior.
5. Check screenshots on a small phone and a large phone, in light and dark.
6. Check image and icon licenses.
7. Check that motion does not block input.
8. Record any visual difference that is intentional.

Do not accept a screen because it looks good in one simulator size. Test it on real devices.

### Update notice behavior

Check for update metadata after launch and when the app returns to the foreground. Cache the result and avoid repeated checks. Show an in-app notice when the installed version is behind. Do not interrupt a workout or meal log.

On Android, use Google Play in-app updates when the app came from Google Play. Use the flexible flow for normal releases. Use the immediate flow only for a critical update that blocks safe or essential use.

On iPhone, open the app's App Store page. The user must start the update in the App Store. Do not claim that the app can install an iOS binary itself.

Send push update alerts only to users who turn them on and grant system notification permission. If they decline push, keep the in-app update notice and the check in Me available.

## 3.16 Plain design: no generic AI look

**Accepted (owner request, 2026-11-08):** "check slopiness of our design and list all those AI slop components ... remove it and also mention in the code base for test and check so in future code sessions won't do such mistakes."

A screen made by a model without taste tends to look the same everywhere: sparkles for anything "smart", an eyebrow over every title, pastel icon circles in a rainbow, a paragraph that explains the screen before the screen, and copy that sells instead of says. RepArc avoids these. `app/test/design_rules_test.dart` checks the rules marked **(test)**; the others are for review.

### Words

1. **(test)** No marketing or chat-bot words in UI text: seamless, effortless, unlock, elevate, supercharge, empower, journey, magic, powerful, ultimate, curated, holistic, "let's", "you've got this", "level up", and the rest of the list in the test.
2. **(test)** No exclamation marks and no emoji in UI text. Confirm with a fact ("Saved. 3 sets, 2,400 kg"), not with praise.
3. Say what a control does. A button is a verb and an object ("Start workout", "Allow all"), never "Get started" or "Let's go".
4. One short sentence of help, only where the user needs it to act. If the screen already shows it, do not say it again. Do not open a settings screen with a paragraph about privacy and then repeat it in a footnote.
5. A switch's subtitle says what changes for the user. Leave it out when the title says it.
6. No greeting text that adds no fact.

### Icons and colour

7. **(test)** No sparkles, wand, robot, star, or brain icons. AI features use the icon of what they do: a plug for a connection, an inbox for a plan to review, a list for a plan.
8. Colour comes only from plates, food, and status (3.8). Do not bring back category colours for nutrients, muscles, or meals.
9. **(test)** No decorative gradients; no colours or font sizes outside `palette.dart` and the theme, except in the files the test lists with a reason.
10. Do not put an icon in a tinted circle. Most rows need no icon.

**Gradients that are allowed, and why.** Each one draws an object or data. None is a background or a button.

| File | Use |
|---|---|
| `lib/core/steel.dart` | The shading that makes a bar and its collars look round |
| `lib/core/chalk.dart` (`EdgeFade`) | The end of a list fades under the bar above or below it, so text is not cut |

### Structure

11. A title is not the same text as the button under it.
12. No tag or chip that repeats its section header.
13. Icon-only buttons need a tooltip and should be rare. Prefer a label.
14. One main action per area. Do not add a floating button when each row already has the same action.
15. Empty states show the next action, not an illustration and a slogan.

### What earlier reviews found

The reviews of 2026-11-08 and 2026-11-09 found and fixed these patterns. Do not bring them back:

- A title and a button with the same words.
- Rainbow or tinted icon circles.
- Sparkles and wand icons for plans, goals, and AI.
- "Read" and "Write" chips under a header that says the same.
- An opening paragraph of three sentences on a settings page.
- Three round icon-only buttons in one header.
- A floating "Add food" button that repeats each meal's add row.
- Rows of dashes and empty rings before the first record.
- Text that names a place in Settings, in place of a button that opens it.
- The same button in teal in light mode and lime in dark mode. D-040 closes this: the main button is ink on light and white on dark.

See [the platform design audit](reviews/2026-11-09-platform-design-audit.md) for the details.

## 3.17 AI context

- **Purpose:** Define screen behavior, shared appearance, and motion.
- **Navigation:** Home, Workout, Meal, Analytics, Me.
- **Workout tab:** Plan, Exercises, History, and live logging.
- **Me tab:** Body, plan, gym, food, look, connections, privacy, export, and deletion.
- **Reference:** The accepted Chalk prototype (`handbook/reviews/2026-12-22-chalk-prototype/`). When the app and the prototype differ in font, size, or spacing, the prototype is right, unless this handbook gives a reason.
- **Theme:** Chalk (D-040). One token set. Colour only from plates, food, and status.
- **Font:** Inter on every phone. **Icons:** `AppGlyph`, then the reviewed Lucide set.
- **Motion:** Explain changes. Never block logging. Respect reduced motion. Keep transitions brief, consistent, and interruptible.
- **Do not:** Treat image sample values as records or add motion only for decoration.
- **To confirm:** Real phones, screen readers, large text, frame rate, and minimum operating-system versions.
