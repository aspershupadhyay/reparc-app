import 'dart:math' as math;

import 'library/library.dart';
import 'muscle_map.dart';
import 'rig/anatomy.dart';

/// How bright each muscle is on the body for these exercises: 1 for the
/// muscles they train, less for the ones that help.
Map<Muscle, double> litFor(Iterable<String?> catalogIds, ExerciseLibrary? lib) {
  final out = <Muscle, double>{};
  for (final id in catalogIds) {
    final m = musclesForCatalogId(id, lib);
    if (m == null) continue;
    for (final x in m.direct) {
      out[x] = 1;
    }
    for (final x in m.helper) {
      out[x] = math.max(out[x] ?? 0, 0.45);
    }
  }
  return out;
}

/// The turn that shows [m]: from behind for a muscle on the back.
double yawFor(Muscle? m) => m != null && m.onBack ? math.pi - 0.5 : -0.5;
