import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder, NoDefaultCupertinoThemeData;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';
import 'page_motion.dart';
import 'palette.dart';
import 'tokens.dart';
import 'under_sheet.dart';

/// The app's one typeface on every phone: Inter, as in the accepted Chalk
/// prototype (D-040, which replaces D-023).
const String appFontFamily = 'Inter';

/// Letter spacing the page gives to all text that does not set its own:
/// -0.011 em of the 16 px base, in pixels.
const double baseTracking = -0.176;

/// Text in the app's typeface. [em] is letter spacing in ems, for display
/// sizes; other text gets [baseTracking].
///
/// Inter is one variable font with two axes. `wght` follows [weight], and
/// `opsz` follows the size: at 32 and up the letters are the Display cut,
/// tighter and finer than the text cut. A browser sets `opsz` by itself.
/// Flutter does not, so it is set here.
TextStyle appText(double size, FontWeight weight, {double? height, Color? color, double? em}) => TextStyle(
  fontFamily: appFontFamily,
  fontSize: size,
  fontWeight: weight,
  fontVariations: _axes(size, weight),
  height: height,
  // Half of the extra line height above, half below.
  leadingDistribution: TextLeadingDistribution.even,
  color: color,
  letterSpacing: em == null ? baseTracking : em * size,
);

List<FontVariation> _axes(double size, FontWeight w) => [
  FontVariation.opticalSize(size.clamp(14.0, 32.0)),
  FontVariation.weight(w.value.toDouble()),
];

extension WeightStyle on TextStyle {
  /// Changes the weight and the font's weight axis.
  TextStyle weight(FontWeight w) => copyWith(fontWeight: w, fontVariations: _axes(fontSize ?? 16, w));

  /// Changes the size and the font's optical size axis.
  TextStyle sized(double size, {double? em, double? height}) => copyWith(
    fontSize: size,
    height: height,
    letterSpacing: em == null ? baseTracking : em * size,
    fontVariations: _axes(size, fontWeight ?? FontWeight.w400),
  );

  /// Uses tabular figures for data values.
  TextStyle get tabular => copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

/// Icons of the status bar and the navigation bar that show on [p]. The app
/// draws under both bars.
SystemUiOverlayStyle barsOn(Palette p) {
  final dark = p.brightness == Brightness.dark, icons = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    statusBarBrightness: p.brightness,
    statusBarIconBrightness: icons,
    systemNavigationBarIconBrightness: icons,
  );
}

ThemeData buildTheme(Palette p) {
  // The prototype's scale (handbook 3.9). Body text has 1.45 line height.
  final t = TextTheme(
    // A page's big number.
    displayLarge: appText(44, FontWeight.w700, height: 1.05, em: -0.04, color: p.ink),
    // A page title.
    displaySmall: appText(34, FontWeight.w700, height: 1.1, em: -0.032, color: p.ink),
    // A number in a row of numbers.
    headlineSmall: appText(28, FontWeight.w700, height: 1.12, em: -0.03, color: p.ink),
    // The unit beside a big number.
    headlineLarge: appText(20, FontWeight.w600, height: 1.45, em: -0.01, color: p.ink),
    // A choice in setup.
    headlineMedium: appText(21, FontWeight.w600, height: 1.2, em: -0.02, color: p.ink),
    // A section title.
    titleLarge: appText(22, FontWeight.w700, height: 1.2, em: -0.022, color: p.ink),
    titleMedium: appText(16, FontWeight.w600, height: 1.45, color: p.ink),
    titleSmall: appText(15, FontWeight.w600, height: 1.45, color: p.ink),
    bodyLarge: appText(16, FontWeight.w400, height: 1.45, color: p.ink),
    bodyMedium: appText(15, FontWeight.w400, height: 1.45, color: p.ink),
    bodySmall: appText(14, FontWeight.w400, height: 1.4, color: p.inkSoft),
    labelLarge: appText(17, FontWeight.w600, height: 1.45, color: p.ink),
    labelMedium: appText(15, FontWeight.w600, height: 1.45, color: p.ink),
    labelSmall: appText(12, FontWeight.w400, height: 1.45, color: p.inkSoft),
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
      systemOverlayStyle: barsOn(p),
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
        padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 22, vertical: Space.s)),
        elevation: WidgetStateProperty.all(0),
        textStyle: WidgetStateProperty.all(t.labelLarge),
        // The pill is painted by [_pill], so it shrinks under the finger
        // together with its words.
        backgroundBuilder: _pill(p.action),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        backgroundColor: WidgetStateProperty.all(Colors.transparent),
        foregroundColor: WidgetStateProperty.all(p.onAction),
        iconSize: WidgetStateProperty.all(20),
      ),
    ),
    // A second choice: a quiet grey pill, never an outline.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: shape,
        minimumSize: WidgetStateProperty.all(const Size(minTarget, minTarget)),
        padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 20, vertical: Space.s)),
        elevation: WidgetStateProperty.all(0),
        textStyle: WidgetStateProperty.all(t.labelMedium),
        backgroundBuilder: _pill(p.surfaceAlt),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        backgroundColor: WidgetStateProperty.all(Colors.transparent),
        foregroundColor: WidgetStateProperty.all(p.ink),
        iconSize: WidgetStateProperty.all(18),
        side: WidgetStateProperty.all(BorderSide.none),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: shape,
        minimumSize: WidgetStateProperty.all(const Size(minTarget, minTarget)),
        textStyle: WidgetStateProperty.all(t.titleMedium),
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
      showDragHandle: false,
      dragHandleColor: p.track,
      dragHandleSize: const Size(38, 5),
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
      contentTextStyle: t.bodyMedium?.weight(FontWeight.w500).copyWith(color: p.inverse),
      actionTextColor: p.inverse,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, 22),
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
        // Android: the prototype's push, and the predictive back preview
        // while the finger swipes back (owner, 2026-11-09).
        TargetPlatform.android: _ReducedMotionAware(ChalkPushBuilder()),
        TargetPlatform.iOS: _ReducedMotionAware(CupertinoPageTransitionsBuilder()),
      },
    ),
  );
}

/// The pill under a button's words. The whole button shrinks a little under
/// the finger instead of rippling, and fades when it cannot be used.
ButtonLayerBuilder _pill(Color color) =>
    (context, states, child) => Opacity(
      opacity: states.contains(WidgetState.disabled) ? 0.3 : 1,
      child: AnimatedScale(
        scale: states.contains(WidgetState.pressed) ? 0.965 : 1,
        duration: motionOf(context, Motion.quick),
        curve: Motion.glide,
        child: DecoratedBox(
          decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
          child: child,
        ),
      ),
    );

/// Uses the platform page transition, or a dissolve when the user asked
/// the system to reduce motion (handbook 3.12).
class _ReducedMotionAware extends PageTransitionsBuilder {
  const _ReducedMotionAware(this.inner);
  final PageTransitionsBuilder inner;

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final page = UnderSheet(route: route, child: child);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return FadeTransition(opacity: animation, child: page);
    }
    return inner.buildTransitions(route, context, animation, secondaryAnimation, page);
  }
}
