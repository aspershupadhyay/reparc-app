import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reparc/ai/ai_controller.dart';
import 'package:reparc/data/database.dart';

AppDatabase memoryDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

/// Closes the database after a test. A failed test leaves its page open,
/// which would keep the database busy and hold up the tests after it.
Future<void> closeDb(AppDatabase db) => Future.any([db.close(), Future<void>.delayed(const Duration(seconds: 1))]);

/// A controllable clock for tests.
class FakeClock {
  FakeClock(this.now);
  DateTime now;
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

class MemorySecrets implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}

/// Scrolls the page with a finger at its left edge until [f] can be tapped,
/// so it is not under the header or the tab bar.
Future<void> bring(WidgetTester tester, Finder f, {double by = -140}) async {
  for (var i = 0; i < 30 && f.hitTestable().evaluate().isEmpty; i++) {
    await tester.dragFrom(Offset(8, tester.view.physicalSize.height / tester.view.devicePixelRatio / 2), Offset(0, by));
    await tester.pumpAndSettle();
  }
  expect(f.hitTestable(), findsOneWidget);
}
