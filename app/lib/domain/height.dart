// Body height in feet and inches, for people who use pounds. The app always
// stores centimetres.

const _cm = 2.54;

/// Whole inches for [cm].
int inchesOf(double cm) => (cm / _cm).round();

/// Centimetres for [inches], to one decimal.
double cmOf(num inches) => (inches * _cm * 10).round() / 10;

/// "5′10″".
String feetText(num inches) => '${inches ~/ 12}′${(inches % 12).round()}″';

/// "5 feet 10".
String feetSpoken(num inches) => '${inches ~/ 12} feet ${(inches % 12).round()}';

/// Reads a typed height as inches: "5 10", "5.10", "5′10″", "510", or "70".
/// Null when it is none of these.
double? parseFeet(String text) {
  final parts = [
    for (final m in RegExp(r'\d+').allMatches(text)) int.parse(m[0]!),
  ];
  final (feet, inches) = switch (parts) {
    [final n] when n >= 3 && n <= 8 => (n, 0),
    [final n] when n >= 100 => (n ~/ 100, n % 100),
    [final n] => (0, n),
    [final f, final i, ...] => (f, i),
    _ => (0, 0),
  };
  if (feet > 0 && inches > 11) return null;
  final all = feet * 12 + inches;
  return all == 0 ? null : all.toDouble();
}
