/// Stationing: parse/format kilometre+metre notation and validate tilings.
///
/// Engineering stationing is stored in metres. Display uses the common
/// `km+mmm.mm` form (`1+250.00`). Arabic-Indic digits are accepted on input.
library;

import 'arabic.dart';

class StationFormatException implements Exception {
  const StationFormatException(this.message, [this.input]);
  final String message;
  final String? input;

  @override
  String toString() =>
      'StationFormatException: $message${input == null ? '' : ' (input: "$input")'}';
}

/// Round half away from zero to [decimals] places, avoiding binary drift.
double roundHalfUp(num value, [int decimals = 2]) {
  if (decimals < 0 || decimals > 8) {
    throw RangeError.range(decimals, 0, 8, 'decimals');
  }
  final factor = _pow10(decimals);
  final scaled = value.toDouble() * factor;
  final rounded = scaled >= 0 ? (scaled + 0.5).floor() : (scaled - 0.5).ceil();
  return rounded / factor;
}

int _pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

/// Parses `1+250.5`, `0+000`, `1250` or Arabic-Indic equivalents into metres.
double parseStation(String input) {
  final text = toWesternDigits(input).trim().replaceAll('\u066B', '.');
  if (text.isEmpty) {
    throw StationFormatException('Empty station', input);
  }

  final plus = text.lastIndexOf('+');
  if (plus >= 0) {
    final kmText = text.substring(0, plus).trim();
    final mText = text.substring(plus + 1).trim();
    final km = double.tryParse(kmText);
    final m = double.tryParse(mText);
    if (km == null || m == null || km < 0 || m < 0) {
      throw StationFormatException('Invalid km+metre station', input);
    }
    return km * 1000 + m;
  }

  final metres = double.tryParse(text.replaceAll(',', ''));
  if (metres == null || metres < 0) {
    throw StationFormatException('Invalid station', input);
  }
  return metres;
}

double? tryParseStation(String input) {
  try {
    return parseStation(input);
  } on StationFormatException {
    return null;
  }
}

/// Formats metres as `km+mmm` with [decimals] fractional digits.
String formatStation(num metres, {int decimals = 2, bool padKm = false}) {
  if (metres < 0) {
    return '-${formatStation(-metres, decimals: decimals, padKm: padKm)}';
  }
  final factor = _pow10(decimals);
  final total = (metres.toDouble() * factor + 0.5).floor();
  var km = total ~/ (1000 * factor);
  var remainder = total % (1000 * factor);
  if (remainder == 1000 * factor) {
    km += 1;
    remainder = 0;
  }
  final whole = remainder ~/ factor;
  final fraction = remainder % factor;
  final kmText = padKm ? km.toString().padLeft(2, '0') : km.toString();
  final mText = whole.toString().padLeft(3, '0');
  if (decimals == 0) return '$kmText+$mText';
  return '$kmText+$mText.${fraction.toString().padLeft(decimals, '0')}';
}

/// Formats a station for mixed Arabic/Latin UI with Unicode bidi isolation.
String formatStationBidi(num metres, {int decimals = 2}) =>
    bidiIsolate(formatStation(metres, decimals: decimals));

/// True when [station] lies inside the inclusive range [from, to].
bool stationInRange(num station, num from, num to) =>
    station >= from - 1e-6 && station <= to + 1e-6;

/// A decided or requested range on a linear asset.
class StationSegment {
  const StationSegment(this.from, this.to, {this.code, this.id});
  final double from;
  final double to;
  final String? code;
  final String? id;

  double get length => to - from;
  bool get isValid => to > from + 1e-6;

  @override
  String toString() =>
      '${formatStation(from)}–${formatStation(to)}${code == null ? '' : ' ($code)'}';
}

/// Returns null when [segments] tile [from, to] exactly, otherwise a
/// human-readable explanation. Segments may be in any order.
String? validateTiling(
  double from,
  double to,
  Iterable<StationSegment> segments, {
  double tolerance = 1e-6,
}) {
  final list = segments.where((s) => s.isValid).toList()
    ..sort((a, b) => a.from.compareTo(b.from));

  if (list.isEmpty) return 'No segments';

  var cursor = from;
  for (final segment in list) {
    if (segment.from > cursor + tolerance) {
      return 'Gap between ${formatStation(cursor)} and ${formatStation(segment.from)}';
    }
    if (segment.from < cursor - tolerance) {
      return 'Overlap at ${formatStation(segment.from)}';
    }
    cursor = segment.to;
  }
  if ((cursor - to).abs() > tolerance) {
    return '${cursor < to ? 'Gap' : 'Overrun'} at ${formatStation(cursor)}; expected ${formatStation(to)}';
  }
  return null;
}

/// Splits an approved range by outcome codes without leaving gaps.
List<StationSegment> splitRangeByCodes(
  double from,
  double to,
  List<({double from, double to, String code})> parts,
) {
  final segments = parts
      .map((p) => StationSegment(p.from, p.to, code: p.code))
      .toList();
  final error = validateTiling(from, to, segments);
  if (error != null) {
    throw StationFormatException(error);
  }
  return segments..sort((a, b) => a.from.compareTo(b.from));
}
