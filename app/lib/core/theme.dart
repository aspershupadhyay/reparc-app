import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder, NoDefaultCupertinoThemeData;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';
import 'palette.dart';
import 'tokens.dart';

/// iPhone uses the system font (SF Pro). Other platforms use Inter, an
/// open font drawn for screens with the same proportions, so Android looks
/// and reads like the iPhone app (decision D-023).
String? get appFontFamily => defaultTargetPlatform == TargetPlatform.iOS ? null : 'Inter';

/// Inter ships as one variable font. Set the `wght` axis together with
/// [FontWeight] so every platform renders the requested weight.
TextStyle appText(double size, FontWeight weight, {double? height, Color? color, double? spacing}) {
  return TextStyle(
    fontFamily: appFontFamily,
    fontSize: size,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    height: height,
    color: color,
    letterSpacing: spacing ?? trackingFor(size, ios: appFontFamily == null),
  );
}

/// Letter spacing in logical pixels for a font size, as each typeface's
/// designer specifies it (platform design audit, 2026-11-09).
///
/// - iPhone (SF Pro): Apple's tracking table for iOS (HIG Typography,
///   "Tracking values"). Text sizes are tight; display sizes from about
///   24 pt open up slightly, which is how Apple's own large titles read.
/// - Android (Inter): Inter's dynamic metrics, tracking = -0.0223 +
///   0.185 × e^(-0.1745 × size) em (rsms.me/inter/dynmetrics). Large sizes
///   tighten; small sizes stay open.
double trackingFor(double size, {required bool ios}) {
  if (!ios) return size * (-0.0223 + 0.185 * math.exp(-0.1745 * size));
  // Points from Apple's iOS table, linear between them.
  const table = <(double, double)>[
    (11, 0.06),
    (12, 0),
    (13, -0.08),
    (14, -0.15),
    (15, -0.23),
    (16, -0.31),
    (17, -0.43),
    (20, -0.45),
    (22, -0.26),
    (24, 0.07),
    (28, 0.38),
    (34, 0.40),
    (48, 0.40),
  ];
  if (size <= table.first.$1) return table.first.$2;
  for (var i = 1; i < table.length; i++) {
    final (s1, t1) = table[i];
    if (size <= s1) {
      final (s0, t0) = table[i - 1];
      return t0 + (t1 - t0) * (size - s0) / (s1 - s0);
    }
  }
  return table.last.$2;
}

extension WeightStyle on TextStyle {
  /// Changes weight and the matching variable-font axis.
  TextStyle weight(FontWeight w) => copyWith(fontWeight: w, fontVariations: [FontVariation.weight(w.value.toDouble())]);

  /// Uses tabular figures for data values.
  TextStyle get tabular => copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

ThemeData buildTheme(Palette p) {
  final dark = p.brightness == Brightness.dark;
  // iOS text styles: Large Title 34, Title 2 22, Headline 17, Body 17,
  // Subheadline 15, Footnote 13, Caption 12.
  final t = TextTheme(
    displayLarge: appText(48, FontWeight.w700, height: 1.05, color: p.ink),
    displaySmall: appText(34, FontWeight.w700, height: 1.12, color: p.ink),
    headlineSmall: appText(28, FontWeight.w700, height: 1.15, color: p.ink),
    titleLarge: appText(22, FontWeight.w700, height: 1.25, color: p.ink),
    titleMedium: appText(17, FontWeight.w600, height: 1.3, color: p.ink),
    titleSmall: appText(15, FontWeight.w600, height: 1.35, color: p.ink),
    bodyLarge: appText(17, FontWeight.w400, height: 1.35, color: p.ink),
    bodyMedium: appText(15, FontWeight.w400, height: 1.4, color: p.ink),
    bodySmall: appText(13, FontWeight.w400, height: 1.35, color: p.inkSoft),
    labelLarge: appText(17, FontWeight.w600, height: 1.25, color: p.ink),
    labelMedium: appText(15, FontWeight.w600, height: 1.3, color: p.ink),
    labelSmall: appText(12, FontWeight.w500, height: 1.3, color: p.inkSoft),
  );

  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.action,
    onPrimary: p.onAction,
    primaryContainer: p.brandSoft,
    onPrimaryContainer: p.ink,
    secondary: p.energy,
    onSecondary: p.onEnergy,
    secondaryContainer: p.brandSoft,
    onSecondaryContainer: p.ink,
    tertiary: p.ink,
    onTertiary: p.surface,
    error: p.error,
    onError: p.surface,
    surface: p.surface,
    onSurface: p.ink,
    onSurfaceVariant: p.inkSoft,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surfaceAlt,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.surfaceAlt,
    outline: p.line,
    outlineVariant: p.line,
    inverseSurface: p.ink,
    onInverseSurface: p.surface,
    inversePrimary: p.energy,
  );

  final shape = WidgetStateProperty.all(const StadiumBorder());
  final size = WidgetStateProperty.all(const Size(minTarget, 52));
  final pad = WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.m));

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: scheme,
    extensions: [p],
    fontFamily: appFontFamily,
    textTheme: t,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    // iOS controls dim when pressed; they do not ripple.
    splashFactory: NoSplash.splashFactory,
    highlightColor: p.ink.withValues(alpha: 0.06),
    hoverColor: Colors.transparent,
    cupertinoOverrideTheme: NoDefaultCupertinoThemeData(primaryColor: p.brand, brightness: p.brightness),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: t.titleMedium,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(borderRadius: Radii.large),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: shape,
        minimumSize: WidgetStateProperty.all(const Size(minTarget, 56)),
        padding: pad,
        elevation: WidgetStateProperty.all(0),
        textStyle: WidgetStateProperty.all(t.labelLarge),
        backgroundBuilder: _press,
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? p.surfaceAlt : p.action,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? p.inkSoft : p.onAction,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: shape,
        minimumSize: size,
        padding: pad,
        textStyle: WidgetStateProperty.all(t.labelLarge),
        foregroundColor: WidgetStateProperty.all(p.ink),
        side: WidgetStateProperty.all(BorderSide(color: p.line, width: 1.5)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: shape,
        minimumSize: WidgetStateProperty.all(const Size(minTarget, minTarget)),
        textStyle: WidgetStateProperty.all(t.labelMedium),
        foregroundColor: WidgetStateProperty.all(p.brand),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(minTarget, minTarget)),
        iconSize: WidgetStateProperty.all(IconSizes.m),
        foregroundColor: WidgetStateProperty.all(p.ink),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 14),
      labelStyle: t.bodyMedium?.copyWith(color: p.inkSoft),
      floatingLabelStyle: t.bodySmall?.copyWith(color: p.brand),
      hintStyle: t.bodyLarge?.copyWith(color: p.inkSoft.withValues(alpha: 0.7)),
      suffixStyle: t.bodyMedium?.copyWith(color: p.inkSoft),
      border: OutlineInputBorder(
        borderRadius: Radii.medium,
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: Radii.medium,
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: Radii.medium,
        borderSide: BorderSide(color: p.brand, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: Radii.medium,
        borderSide: BorderSide(color: p.error),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      selectedColor: p.ink,
      secondarySelectedColor: p.ink,
      side: BorderSide(color: p.line),
      // Selected chips are ink-filled, so their label flips to the surface
      // colour. Chips resolve only the label *colour* by state; a
      // WidgetStateTextStyle reads as an empty style and drops the font and
      // colour (blank selected chips, 2026-10-09). So the style is plain and
      // only its colour is state-aware.
      labelStyle: t.labelMedium!.copyWith(
        color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? p.surface : p.ink),
      ),
      secondaryLabelStyle: t.labelMedium?.copyWith(color: p.surface),
      shape: const StadiumBorder(),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.s),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ink : p.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.surface : p.ink),
        side: WidgetStateProperty.all(BorderSide(color: p.line)),
        textStyle: WidgetStateProperty.all(t.labelMedium),
        minimumSize: WidgetStateProperty.all(const Size(minTarget, minTarget)),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.sheet,
      modalBarrierColor: Colors.black.withValues(alpha: 0.42),
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.track,
      dragHandleSize: const Size(36, 5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Radii.large),
      titleTextStyle: t.titleLarge,
      contentTextStyle: t.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      contentTextStyle: t.bodyMedium?.copyWith(color: p.inverse),
      actionTextColor: p.inverse,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: Radii.large),
    ),
    listTileTheme: ListTileThemeData(
      minVerticalPadding: Space.m,
      titleTextStyle: t.bodyLarge?.weight(FontWeight.w600),
      subtitleTextStyle: t.bodySmall,
      iconColor: p.ink,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ink : p.track),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.inverse : const Color(0xFFFFFFFF),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.brand),
    datePickerTheme: DatePickerThemeData(backgroundColor: p.surface, surfaceTintColor: Colors.transparent),
    timePickerTheme: TimePickerThemeData(backgroundColor: p.surface),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Radii.medium),
      textStyle: t.bodyMedium,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Android: the predictive back transition, so the back swipe previews
        // the page below (Android predictive back; owner, 2026-11-09).
        TargetPlatform.android: _ReducedMotionAware(PredictiveBackPageTransitionsBuilder()),
        TargetPlatform.iOS: _ReducedMotionAware(CupertinoPageTransitionsBuilder()),
      },
    ),
  );
}

/// A main button shrinks a little under the finger instead of rippling.
Widget _press(BuildContext context, Set<WidgetState> states, Widget? child) => AnimatedScale(
  scale: states.contains(WidgetState.pressed) ? 0.97 : 1,
  duration: motionOf(context, Motion.quick),
  curve: Motion.glide,
  child: child,
);

/// Uses the platform page transition, or a dissolve when the user asked
/// the system to reduce motion (handbook 3.12).
class _ReducedMotionAware extends PageTransitionsBuilder {
  const _ReducedMotionAware(this.inner);
  final PageTransitionsBuilder inner;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return FadeTransition(opacity: animation, child: child);
    }
    return inner.buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}
