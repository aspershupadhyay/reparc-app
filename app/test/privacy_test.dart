import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/data/data_controls.dart';
import 'package:reparc/domain/sleep.dart';
import 'package:reparc/features/me/health_screen.dart';
import 'package:reparc/features/me/privacy_screen.dart';
import 'package:reparc/health/health_service.dart';

import 'ai_tools_test.dart' show AiFixture;
import 'demo_data.dart';
import 'helpers.dart';

/// The privacy texts say what the code does. These tests hold the two
/// together: a new health type, a new AI answer, or a longer time on the
/// gateway fails here until the texts change too.
void main() {
  final site = File('../site/privacy.html').readAsStringSync();
  final fact = {for (final (title, text) in privacyFacts) title: text};
  final reads = HealthFeature.values.where((f) => !f.writes);

  test('every type the app can read is named on the privacy page and in the policy', () {
    for (final f in reads) {
      expect(fact['Health'], contains(f.label.toLowerCase()), reason: f.name);
      final inPolicy = f == HealthFeature.activeEnergy ? 'active calories' : f.label.toLowerCase();
      expect(site, contains(inPolicy), reason: f.name);
      expect(healthPurpose(f), isNotEmpty);
    }
    // One permission for each type, and no other health permission.
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final asked = RegExp(r'android\.permission\.health\.(\w+)"').allMatches(manifest).map((m) => m.group(1)).toSet();
    expect(asked.where((p) => p!.startsWith('READ_')), hasLength(reads.length));
    expect(asked.where((p) => p!.startsWith('WRITE_')), hasLength(HealthFeature.values.length - reads.length));
    expect(asked.where((p) => p!.contains('BACKGROUND') || p.contains('HISTORY')), isEmpty);
  });

  test('the policy no longer denies what the app does', () {
    expect(site, isNot(contains('for heart rate, sleep')));
    expect(site, isNot(contains('one data type at a time')));
    expect(site, isNot(contains('Me → Health apps')));
  });

  group('AI connections', () {
    test('can never be given sleep or heart data', () {
      expect(HealthFeature.values.where((f) => f.aiReadable), {
        HealthFeature.steps,
        HealthFeature.distance,
        HealthFeature.activeEnergy,
        HealthFeature.weight,
      });
    });

    test('get no sleep or heart data with every type and every switch on', () async {
      final f = AiFixture();
      addTearDown(f.db.close);
      await f.share(['gym', 'meal', 'health', 'plans']);
      for (final x in HealthFeature.values) {
        await f.settings.setHealth(x.name, true);
      }
      f.health
        ..steps = {'2026-03-10': 1200}
        ..resting = {'2026-03-10': 51.25}
        ..variability = {'2026-03-10': 63.75}
        ..sleepSpans = [SleepSpan(DateTime(2026, 3, 9, 23), DateTime(2026, 3, 10, 7), SleepStage.asleep, 'Watch')];
      final r = await f.call('get_health_summary', {'from': '2026-03-09', 'to': '2026-03-10'});
      final said = jsonEncode(r.data).toLowerCase();
      expect(said, contains('1200'), reason: 'The answer holds what is allowed');
      expect(said, isNot(matches('sleep|heart|resting|variab|51.25|63.75')));
      // No other tool reads them either.
      final source = File('lib/ai/tools.dart').readAsStringSync();
      expect(source, isNot(matches(r'health\.(sleep|heart|dailyResting|dailyVariability)\(')));
    });
  });

  test('sleep and heart data are not copied into the database or an export', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final now = DateTime(2026, 3, 4, 18, 20);
    await Demo(db, now, weeks: 2).fill();
    final columns = {
      for (final t in db.allTables)
        for (final c in t.$columns) '${t.actualTableName}.${c.name}',
    };
    // The one "sleep" column is the user's own answer in the check-in.
    expect(columns.where((c) => c.contains('sleep')), ['check_ins.sleep']);
    expect(columns.where((c) => RegExp('heart|hrv|variab|resting').hasMatch(c)), isEmpty);
    final json = await DataControls(db, () => now).exportJson(appVersion: 'test');
    final tables = (jsonDecode(json) as Map).keys.join(' ').toLowerCase();
    expect(tables, isNot(matches('heart|sleep|variab')));
  });

  test('the gateway keeps what the texts say, for as long as they say', () {
    final relay = File('../gateway/src/relay.ts').readAsStringSync();
    expect(relay, contains('QUEUE_TTL_MS = 60_000'), reason: '"expire within a minute"');
    expect(relay, contains('ltrim(K.activity, 0, 49)'), reason: '"the last 50 requests"');
    expect(relay, contains('7 * 24 * 3600_000'), reason: '"for up to 7 days"');
    expect(
      relay,
      contains('JSON.stringify({ at_ms: Date.now(), client, tool, outcome })'),
      reason: 'No question or answer',
    );
    for (final text in [fact['The online gateway']!, site]) {
      expect(text, contains('last 50 requests'));
      expect(text, contains('up to 7 days'));
      expect(text, contains('within a minute'));
    }
  });
}
