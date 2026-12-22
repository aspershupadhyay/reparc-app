import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/clock.dart';
import '../core/dates.dart';
import '../domain/readiness.dart';
import 'database.dart';

const _uuid = Uuid();

/// Exact pounds-to-kilograms factor (international pound, 1959).
const kgPerLb = 0.45359237;

double toKg(double value, String unit) => unit == 'lb' ? value * kgPerLb : value;
double fromKg(double kg, String unit) => unit == 'lb' ? kg / kgPerLb : kg;

/// Body weight check-ins. The value is saved in the unit the user typed.
class BodyRepository {
  BodyRepository(this.db, this.clock);
  final AppDatabase db;
  final Clock clock;

  Stream<List<BodyWeight>> watchWeights() =>
      (db.select(db.bodyWeights)..orderBy([(w) => OrderingTerm.asc(w.measuredAt)])).watch();

  Future<List<BodyWeight>> weights() =>
      (db.select(db.bodyWeights)..orderBy([(w) => OrderingTerm.asc(w.measuredAt)])).get();

  Future<String> addWeight(double value, String unit) async {
    if (value <= 0 || value.isNaN) throw StateError('Enter a weight above 0.');
    final local = clock();
    final now = local.toUtc();
    final id = _uuid.v4();
    await db
        .into(db.bodyWeights)
        .insert(
          BodyWeightsCompanion.insert(
            id: id,
            day: dayKey(dayOf(local)),
            value: value,
            unit: unit,
            measuredAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> deleteWeight(String id) => (db.delete(db.bodyWeights)..where((w) => w.id.equals(id))).go();

  /// Check-ins from [fromDay], oldest first.
  Stream<List<CheckIn>> watchCheckIns(DateTime fromDay) =>
      (db.select(db.checkIns)
            ..where((c) => c.day.isBiggerOrEqualValue(dayKey(fromDay)))
            ..orderBy([(c) => OrderingTerm.asc(c.day)]))
          .watch()
          .map((rows) => [for (final r in rows) _checkIn(r)]);

  static CheckIn _checkIn(CheckInRow r) => CheckIn(
    day: parseDayKey(r.day),
    energy: r.energy,
    sleep: r.sleep,
    soreness: r.soreness,
    mood: r.mood,
    unwell: r.unwell,
  );

  /// Saves the answers for a day. A second answer replaces the first.
  Future<void> saveCheckIn(CheckIn c) async {
    for (final v in [c.energy, c.sleep, c.soreness, c.mood]) {
      if (v < 1 || v > 5) throw StateError('A check-in answer goes from 1 to 5.');
    }
    final now = clock().toUtc();
    await db
        .into(db.checkIns)
        .insert(
          CheckInsCompanion.insert(
            id: _uuid.v4(),
            day: dayKey(c.day),
            energy: c.energy,
            sleep: c.sleep,
            soreness: c.soreness,
            mood: c.mood,
            unwell: Value(c.unwell),
            createdAt: now,
            updatedAt: now,
          ),
          onConflict: DoUpdate(
            (_) => CheckInsCompanion(
              energy: Value(c.energy),
              sleep: Value(c.sleep),
              soreness: Value(c.soreness),
              mood: Value(c.mood),
              unwell: Value(c.unwell),
              updatedAt: Value(now),
            ),
            target: [db.checkIns.day],
          ),
        );
  }

  Future<void> deleteCheckIn(DateTime day) => (db.delete(db.checkIns)..where((c) => c.day.equals(dayKey(day)))).go();
}
