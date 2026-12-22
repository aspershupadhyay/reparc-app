import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'core/failsafe.dart';
import 'data/database.dart';
import 'data/providers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final ofl = await rootBundle.loadString('assets/fonts/Inter-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], ofl);
    final lucide = await rootBundle.loadString('assets/licenses/lucide-ISC.txt');
    yield LicenseEntryWithLineBreaks(['Lucide icons'], lucide);
    final voice = await rootBundle.loadString('assets/licenses/elevenlabs-voice.txt');
    yield LicenseEntryWithLineBreaks(['Voice cues (ElevenLabs)'], voice);
    final body = await rootBundle.loadString('assets/licenses/makehuman-CC0.txt');
    yield LicenseEntryWithLineBreaks(['Body map mesh (MakeHuman, CC0)'], body);
  });

  // While the app is built, Flutter's own red box names the fault.
  if (kReleaseMode) ErrorWidget.builder = (_) => const PartFailed();

  final db = AppDatabase.open();
  runApp(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: ReparcApp(router: buildRouter(), intro: true),
    ),
  );
}
