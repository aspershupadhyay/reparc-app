import 'package:flutter/material.dart';

import 'palette.dart';

/// Shown in place of a part of a page that failed to build. In a release
/// Flutter draws an empty grey box there, which says nothing. The rest of
/// the page keeps working, and no record is touched.
class PartFailed extends StatelessWidget {
  const PartFailed({super.key});

  @override
  Widget build(BuildContext context) {
    // It must never fail itself, so it needs nothing from the app above it.
    final dark = (MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.light) == Brightness.dark;
    final p = dark ? Palette.dark : Palette.light;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ClipRect(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'This part did not load. Go back and open it again.',
            style: TextStyle(inherit: false, fontFamily: 'Inter', color: p.inkSoft),
          ),
        ),
      ),
    );
  }
}
