import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/data/database.dart';
import 'package:reparc/domain/roadmap.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Upgrades a database written by schema v1 (handbook 7.5).
/// Takes a file with today's schema back to before v9.
void _beforeV9(sql.Database raw) {
  raw.execute('ALTER TABLE workout_sessions DROP COLUMN effort');
  if (raw.select("SELECT 1 FROM sqlite_master WHERE name = 'activities'").isNotEmpty) {
    raw.execute('ALTER TABLE activities DROP COLUMN effort');
  }
  raw.execute('DROP TABLE check_ins');
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('reparc-mig'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('v1 to v2 keeps every record and adds the new columns', () async {
    final file = File('${dir.path}/v1.sqlite');
    final raw = sql.sqlite3.open(file.path);
    for (final stmt in File('test/fixtures/schema_v1.sql').readAsStringSync().split(';\n')) {
      if (stmt.trim().isNotEmpty) raw.execute(stmt.endsWith(';') ? stmt : '$stmt;');
    }
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute("INSERT INTO exercises (id, created_at, updated_at, name) VALUES ('e1', '$t', '$t', 'Squat')");
    raw.execute(
      'INSERT INTO meal_slots (id, created_at, updated_at, name, position, usual_minute) VALUES '
      "('slot-breakfast', '$t', '$t', 'Breakfast', 0, 480), ('own', '$t', '$t', 'Pre-workout', 4, NULL)",
    );
    raw.execute('PRAGMA user_version = 1');
    raw.close();

    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase(file));
    final ex = await db.select(db.exercises).getSingle();
    expect(ex.name, 'Squat');
    expect(ex.catalogId, isNull);
    final slots = {for (final s in await db.select(db.mealSlots).get()) s.id: s};
    expect(slots['slot-breakfast']!.kind, 'breakfast');
    expect(slots['own']!.kind, isNull);
    expect(slots['own']!.name, 'Pre-workout');
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v2 to v3 keeps every record and adds AI proposals and health writes', () async {
    final file = File('${dir.path}/v2.sqlite');
    final raw = sql.sqlite3.open(file.path);
    for (final stmt in File('test/fixtures/schema_v2.sql').readAsStringSync().split(';\n')) {
      if (stmt.trim().isNotEmpty) raw.execute(stmt.endsWith(';') ? stmt : '$stmt;');
    }
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute(
      "INSERT INTO exercises (id, created_at, updated_at, name, catalog_id) VALUES ('e1', '$t', '$t', 'Squat', 'back-squat')",
    );
    raw.execute(
      'INSERT INTO meal_slots (id, created_at, updated_at, name, position, kind) VALUES '
      "('slot-lunch', '$t', '$t', 'Lunch', 1, 'lunch')",
    );
    raw.execute("INSERT INTO settings (key, value) VALUES ('loadUnit', 'lb')");
    raw.execute('PRAGMA user_version = 2');
    raw.close();

    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase(file));
    expect((await db.select(db.exercises).getSingle()).catalogId, 'back-squat');
    expect((await db.select(db.mealSlots).getSingle()).kind, 'lunch');
    expect((await db.select(db.settings).getSingle()).value, 'lb');
    expect(await db.select(db.aiProposals).get(), isEmpty);
    expect(await db.select(db.healthWrites).get(), isEmpty);
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v3 to v4 keeps every record and adds nutrients, roadmaps, and weights', () async {
    final file = File('${dir.path}/v3.sqlite');
    final raw = sql.sqlite3.open(file.path);
    for (final stmt in File('test/fixtures/schema_v3.sql').readAsStringSync().split(';\n')) {
      if (stmt.trim().isNotEmpty) raw.execute(stmt.endsWith(';') ? stmt : '$stmt;');
    }
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute(
      'INSERT INTO meal_slots (id, created_at, updated_at, name, position, usual_minute, kind) VALUES '
      "('slot-lunch', '$t', '$t', 'Lunch', 1, 780, 'lunch')",
    );
    raw.execute(
      'INSERT INTO meal_entries (id, created_at, updated_at, day, slot_id, name, protein_g, amount, amount_unit, '
      "source, status, time_zone_name) VALUES ('m1', '$t', '$t', '2026-03-02', 'slot-lunch', 'Rice', 2.7, 1, "
      "'serving', 'Manual entry', 'eaten', 'UTC')",
    );
    raw.execute(
      'INSERT INTO workout_sessions (id, created_at, updated_at, name, status, started_at, utc_offset_minutes, '
      "time_zone_name) VALUES ('s1', '$t', '$t', 'Legs', 'finished', '$t', 0, 'UTC')",
    );
    raw.execute('PRAGMA user_version = 3');
    raw.close();

    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase(file));
    final m = await db.select(db.mealEntries).getSingle();
    expect(m.proteinG, 2.7);
    expect(m.fiberG, isNull, reason: 'Old entries have no fibre value. Missing is not zero.');
    expect(m.sodiumMg, isNull);
    final s = await db.select(db.workoutSessions).getSingle();
    expect(s.name, 'Legs');
    expect(s.programId, isNull);
    expect(await db.select(db.programs).get(), isEmpty);
    expect(await db.select(db.bodyWeights).get(), isEmpty);
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v4 to v5 copies every old plan into programs and keeps the old tables', () async {
    final file = File('${dir.path}/v4.sqlite');
    final raw = sql.sqlite3.open(file.path);
    for (final stmt in File('test/fixtures/schema_v4.sql').readAsStringSync().split(';\n')) {
      if (stmt.trim().isNotEmpty) raw.execute(stmt.endsWith(';') ? stmt : '$stmt;');
    }
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute(
      'INSERT INTO exercises (id, created_at, updated_at, name, catalog_id) VALUES '
      "('e1', '$t', '$t', 'Back squat', 'back-squat'), ('e2', '$t', '$t', 'My curl', NULL)",
    );
    raw.execute(
      'INSERT INTO workout_templates (id, created_at, updated_at, name, note) VALUES '
      "('t1', '$t', '$t', 'Legs', 'Heavy day'), ('t2', '$t', '$t', 'Empty', NULL)",
    );
    raw.execute(
      'INSERT INTO template_exercises (id, created_at, updated_at, template_id, exercise_id, position, '
      "target_sets, target_reps) VALUES ('i2', '$t', '$t', 't1', 'e2', 1, NULL, NULL), "
      "('i1', '$t', '$t', 't1', 'e1', 0, 3, 5)",
    );
    raw.execute(
      'INSERT INTO workout_sessions (id, created_at, updated_at, template_id, name, status, started_at, '
      "utc_offset_minutes, time_zone_name) VALUES ('s1', '$t', '$t', 't1', 'Legs', 'finished', '$t', 0, 'UTC'), "
      "('s2', '$t', '$t', NULL, 'Workout', 'finished', '$t', 0, 'UTC')",
    );
    raw.execute(
      'INSERT INTO programs (id, created_at, updated_at, name, goal, level, equipment, days_per_week, active, '
      "next_day, plan) VALUES ('p1', '$t', '$t', 'Strength', 'strength', 'beginner', 'fullGym', 2, 1, 1, "
      '\'{"goal":"strength","level":"beginner","setup":"fullGym","days":[{"name":"A","items":[]}]}\')',
    );
    raw.execute('PRAGMA user_version = 4');
    raw.close();

    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase(file));
    final programs = {for (final p in await db.select(db.programs).get()) p.id: p};
    expect(programs.keys, unorderedEquals(['p1', 't1', 't2']));
    expect(programs['p1']!.active, isTrue, reason: 'The followed roadmap stays followed');
    expect(programs['p1']!.nextDay, 1);
    final legs = programs['t1']!;
    expect(legs.name, 'Legs');
    expect(legs.active, isFalse, reason: 'A copied plan is not followed');
    expect(legs.goal, 'custom');
    expect(legs.createdAt, DateTime.parse(t));
    final day = ProgramPlan.decode(legs.plan).days.single;
    expect(day.name, 'Legs');
    expect(day.focus, 'Heavy day');
    expect(day.items.map((i) => i.exerciseId), ['back-squat', 'user:e2'], reason: 'Order follows position');
    expect(day.items.first.sets, 3);
    expect(day.items.first.repsLow, 5);
    expect(day.items.last.sets, 1, reason: 'No target: one set, as before');
    expect(day.items.last.repsLow, isNull, reason: 'A missing target stays missing');
    expect(ProgramPlan.decode(programs['t2']!.plan).days.single.items, isEmpty);
    final sessions = {for (final s in await db.select(db.workoutSessions).get()) s.id: s};
    expect(sessions['s1']!.programId, 't1');
    expect(sessions['s1']!.programDay, 0);
    expect(sessions['s1']!.templateId, 't1');
    expect(sessions['s2']!.programId, isNull);
    // The old rows stay for one release as a safety net.
    expect(await db.select(db.workoutTemplates).get(), hasLength(2));
    expect(await db.select(db.templateExercises).get(), hasLength(2));
    // Running the copy again changes nothing.
    expect(await db.copyLegacyPlans(), 0);
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v5 to v6 moves plan target times out of the measured time', () async {
    final file = File('${dir.path}/v5.sqlite');
    // Build the v5 shape: today's schema without the target_sec column.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final fresh = AppDatabase(NativeDatabase(file));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sql.sqlite3.open(file.path);
    raw.execute('ALTER TABLE set_entries DROP COLUMN target_sec');
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute("INSERT INTO exercises (id, created_at, updated_at, name) VALUES ('e1', '$t', '$t', 'Plank')");
    raw.execute(
      'INSERT INTO workout_sessions (id, created_at, updated_at, name, status, started_at, utc_offset_minutes, '
      "time_zone_name, program_id, program_day) VALUES ('plan', '$t', '$t', 'Core', 'active', '$t', 0, 'UTC', 'p1', 0), "
      "('free', '$t', '$t', 'Free', 'finished', '$t', 0, 'UTC', NULL, NULL)",
    );
    raw.execute(
      'INSERT INTO session_exercises (id, created_at, updated_at, session_id, exercise_id, position) VALUES '
      "('se1', '$t', '$t', 'plan', 'e1', 0), ('se2', '$t', '$t', 'free', 'e1', 0)",
    );
    raw.execute(
      'INSERT INTO set_entries (id, created_at, updated_at, session_exercise_id, position, set_type, reps, '
      "duration_sec, completed) VALUES ('open', '$t', '$t', 'se1', 0, 'timed', NULL, 45, 0), "
      "('done', '$t', '$t', 'se1', 1, 'timed', NULL, 50, 1), "
      "('reps', '$t', '$t', 'se1', 2, 'working', 8, 30, 0), "
      "('own', '$t', '$t', 'se2', 0, 'timed', NULL, 60, 0)",
    );
    _beforeV9(raw);
    raw.execute('PRAGMA user_version = 5');
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    final sets = {for (final s in await db.select(db.setEntries).get()) s.id: s};
    expect((sets['open']!.targetSec, sets['open']!.durationSec), (45, null), reason: 'An open plan set held a target');
    expect((sets['done']!.targetSec, sets['done']!.durationSec), (null, 50), reason: 'A done set keeps its time');
    expect((sets['reps']!.targetSec, sets['reps']!.durationSec), (null, 30), reason: 'A rep set keeps its time');
    expect(
      (sets['own']!.targetSec, sets['own']!.durationSec),
      (null, 60),
      reason: 'A set outside a plan is the user\'s',
    );
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v6 to v7 keeps every record and adds GPS activities', () async {
    final file = File('${dir.path}/v6.sqlite');
    // Build the v6 shape: today's schema without the activity tables.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final fresh = AppDatabase(NativeDatabase(file));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sql.sqlite3.open(file.path);
    raw.execute('DROP TABLE activity_points');
    raw.execute('DROP TABLE activities');
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute(
      'INSERT INTO workout_sessions (id, created_at, updated_at, name, status, started_at, utc_offset_minutes, '
      "time_zone_name) VALUES ('w1', '$t', '$t', 'Push', 'finished', '$t', 330, 'IST')",
    );
    _beforeV9(raw);
    raw.execute('PRAGMA user_version = 6');
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    expect((await db.select(db.workoutSessions).getSingle()).name, 'Push');
    expect(await db.select(db.activities).get(), isEmpty);
    expect(await db.select(db.activityPoints).get(), isEmpty);
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v7 to v8 keeps GPS activities and adds steps', () async {
    final file = File('${dir.path}/v7.sqlite');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final fresh = AppDatabase(NativeDatabase(file));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sql.sqlite3.open(file.path);
    // The v7 shape: the activity table without the v8 columns.
    raw.execute('ALTER TABLE activities DROP COLUMN uses_gps');
    raw.execute('ALTER TABLE activities DROP COLUMN steps');
    raw.execute('ALTER TABLE activities DROP COLUMN distance_source');
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute(
      'INSERT INTO activities (id, created_at, updated_at, kind, name, status, started_at, utc_offset_minutes, '
      "time_zone_name, distance_m) VALUES ('a1', '$t', '$t', 'run', 'Morning run', 'finished', '$t', 330, 'IST', 5012.5)",
    );
    _beforeV9(raw);
    raw.execute('PRAGMA user_version = 7');
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    final a = await db.select(db.activities).getSingle();
    expect((a.name, a.distanceM, a.usesGps, a.steps, a.distanceSource), ('Morning run', 5012.5, true, null, null));
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });

  test('v8 to v9 keeps workouts and runs, and adds effort and check-ins', () async {
    final file = File('${dir.path}/v8.sqlite');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final fresh = AppDatabase(NativeDatabase(file));
    await fresh.customSelect('SELECT 1').get();
    await fresh.close();
    final raw = sql.sqlite3.open(file.path);
    // The v8 shape: no effort columns and no check-in table.
    _beforeV9(raw);
    const t = '2026-03-02T08:00:00.000Z';
    raw.execute(
      'INSERT INTO workout_sessions (id, created_at, updated_at, name, status, started_at, utc_offset_minutes, '
      "time_zone_name) VALUES ('w1', '$t', '$t', 'Push', 'finished', '$t', 330, 'IST')",
    );
    raw.execute(
      'INSERT INTO activities (id, created_at, updated_at, kind, name, status, started_at, utc_offset_minutes, '
      "time_zone_name, distance_m) VALUES ('a1', '$t', '$t', 'run', 'Morning run', 'finished', '$t', 330, 'IST', 5012.5)",
    );
    raw.execute('PRAGMA user_version = 8');
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    final w = await db.select(db.workoutSessions).getSingle();
    expect((w.name, w.effort), ('Push', null), reason: 'an old workout has no answer, not zero');
    final a = await db.select(db.activities).getSingle();
    expect((a.distanceM, a.effort), (5012.5, null));
    expect(await db.select(db.checkIns).get(), isEmpty);
    final v = await db.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.first, 9);
    await db.close();
  });
}
