---
title: HealthKit and Health Connect
status: active
owner: mobile-engineering-and-privacy
updated: 2026-12-22
---

# Section 9: HealthKit and Health Connect

**Built:** D-020 (2026-10-06), D-041 (2026-12-22). The Dart side has automated tests. **Not tested on a real phone or with a real watch.** The Android native code for daily totals and sleep was not compiled in the session that wrote it; a CI build must prove it. Code: `app/lib/health/`, the Android channel `app.reparc/health` in `MainActivity`.

## 9.1 Purpose

Use HealthKit on iPhone and Health Connect on Android only for a named feature. Every value is optional. The app works in full for logging without any of them.

## 9.2 When the app asks

The app asks in three places, and never by itself:

1. **After setup.** One page asks "What may RepArc use?" (3.15). The row "Sleep, heart and steps" opens one system sheet for all types the app reads. It asks for no write type.
2. **Me → Health.** **Allow all**, or one switch for each type. Each switch names the type and its use before the system sheet opens. Writing is chosen only here.
3. **In Analytics.** A view that needs a type shows **Connect** for the types of that view (6.2).

Rules:

- Name every type, and say read or write, before the system sheet opens. Do not copy the system sheet.
- The user can untick any type in the system sheet.
- Continue without the feature if the user declines. Do not ask again by itself.
- Android switches on only the types that Health Connect reports as granted. iPhone switches on all, because Apple does not tell apps about read access.
- Provide a link to the platform's settings, and say how to turn it off.

**The Me → Health page** says "Everything here is optional.", shows how many types are on, lists them, and has **Live steps**, what the app writes, and how to turn it off.

## 9.3 Data types

| Type | Use in the app | AI tools can read it |
|---|---|---|
| Read steps | Your day on Home, and your step line | Yes, if shared |
| Read distance | How far you moved, next to your steps | Yes, if shared |
| Read active energy | The energy you burned by moving | Yes, if shared |
| Read body weight | Your weight line, with the weights you log | Yes, if shared |
| Read sleep | How long and how regularly you sleep, and readiness | **Never** |
| Read resting heart rate | Your week against your own normal, for readiness | **Never** |
| Read heart rate variability | Your week against your own normal, for readiness | **Never** |
| Read heart rate | Zones in your workouts, runs, walks, and rides | **Never** |
| Write workouts | Finished workouts, runs, walks, and rides, with their times | – |
| Write meals | Meals marked as eaten: energy, protein, carbs, and fat | – |

The list of types that AI tools can read is `aiReadable` in `app/lib/health/health_service.dart`. A new type is not in it unless the owner decides so.

**Not requested:** location, distance and routes of a workout, blood values, cycle data, clinical records, and workouts from other apps. Each needs a separate product decision and review. (Location for GPS activities was decided in D-037; it does not come from Health Connect or Apple Health. See 4.14.)

## 9.4 Platform behavior

Apple uses fine-grained permission. The app must request only the data types it needs. Apple does not tell the app whether read access was denied. An empty result does not prove denial.

Health Connect uses permission for each data type. It is part of Android 14 and later. Android 9 to 13 need the Health Connect app and Google Play services. Check service availability before showing a connect action.

## 9.5 How values are read and written

- **On demand.** The app reads a value when a page needs it. It keeps it in memory for about 5 minutes (heart rate during workouts: 20 minutes). It does not save it to the database, so it is not in a backup or an export.
- **Each type alone.** One failure never hides the other types, or the app's own records. The page then says, for example, "Health Connect did not answer. Your own records still show."
- **Missing is not zero.** A day with no data is left out.
- **Daily totals from the store.** Steps, distance, and active energy for each day come from the health store's own totals, not from adding up raw readings. Android: Health Connect `aggregateGroupByPeriod` with one-day periods in local time (native code in `MainActivity`, because the plugin's interval query fails on Android). iPhone: HealthKit statistics collection queries through the plugin, one bucket a day; a day with a clock change gets its own 23- or 25-hour bucket (`dayRuns`). Both count a moment once when the phone and a watch both recorded it, and split a reading that crosses midnight.
- **Distance** in Health Connect also includes cycling and other distance that apps record.
- **Sleep.** Stretches with their stages and their source. The app uses one source for each night (6.4).
- **Heart rate variability.** Android gives RMSSD and iPhone gives SDNN. The two are different measures. The app never compares them. The value of a day is the average of the readings between midnight and noon.
- **Heart rate** is read for the time of a workout or an activity, as averages of one minute.
- **History limit.** Health Connect lets an app read only 30 days before its first permission was granted, so older days can be gaps. The 60-day normal needs time to fill.
- **Live steps** (switch, off by default, shown when Steps is on): while RepArc is open, the phone's step sensor (`pedometer` 4.2.0, MIT) counts steps after the last store read and adds them on screen. It needs "Physical activity" on Android 10+ (asked only when the switch is turned on) or "Motion & Fitness" on iPhone. The store's total is read again every 5 minutes and when the app comes back (every minute without Live steps), and the number never goes down within a day, because the apps that write steps to the store do it in batches. Nothing from the sensor is stored. Code: `app/lib/health/live_steps.dart`.
- **Vehicles (from 0.5.0):** Live steps does not add sensor steps while Android (Google Play services activity recognition) or iPhone (Core Motion) says, with at least 50% confidence, that the user is in a vehicle or on a bicycle. Home says "Paused while you are in a vehicle". It uses the same Physical activity or Motion & Fitness permission, reads only while RepArc is open, and saves nothing. The plugin's own health-type foreground service is removed from the Android manifest. The store's total itself is not changed: if the app that writes steps there counted bumps, RepArc cannot tell.

### Writing

- Do not write app workouts or meals unless the user enables this.
- Write each record once (`health_writes`), and only records saved after the switch was turned on. An edit after a write is not sent.
- A gym workout is written as strength training. A run, walk, or ride is written as that kind. Both have only a start and an end; no distance and no route.
- Do not read in the background.
- Show the source for values from the health store.

## 9.6 App-store review

Before release, re-check current Apple and Google rules. Match app permissions, store declarations, privacy policy, and actual data use. The four new read permissions of D-041 need a new Google Play health declaration (17.10).

Official guidance:

- Apple: https://developer.apple.com/documentation/HealthKit/authorizing-access-to-health-data
- Apple design guidance: https://developer.apple.com/design/human-interface-guidelines/healthkit/
- Android permissions: https://developer.android.com/health-and-fitness/health-connect/ui/permissions
- Google Play health publication: https://developer.android.com/health-and-fitness/health-connect/publish
- Google Play health-data policy: https://support.google.com/googleplay/android-developer/answer/18258653

## 9.7 AI context

- **Purpose:** Read only data that a feature in the app shows.
- **When to ask:** One page after setup, Me → Health, and **Connect** in Analytics. Never a sheet by itself.
- **Minimum access:** Request only types a built feature uses.
- **Fallback:** Manual logging, the check-in, and training load work without health data.
- **Never:** Infer denial from an empty query, save health values, or give sleep and heart data to an AI tool.
- **Chosen:** `health` 13.3.2 and `pedometer` 4.2.0.
- **To confirm:** Behaviour on real devices and watches, and store declarations before submission.
