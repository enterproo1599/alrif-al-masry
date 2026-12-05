/// Offline WIR validation shared by the Flutter UI and the Dart test runner.
///
/// The rules mirror the server-side functions in
/// `supabase/migrations/0007_functions_triggers.sql`:
///
/// * `app.validate_segment_tiling` — segments must tile the requested range
///   exactly, without gaps or overlaps, and stay inside it.
/// * `app.wir_overlap_conflict` — a new range may not overlap approved work.
/// * `app.wir_prerequisite_conflict` — the previous layer must be approved for
///   the same range when the project enables prerequisites.
///
/// This library is pure Dart (no Flutter imports) and deterministic: the same
/// inputs always produce the same issues, in the same order.
library;

import 'arabic.dart';
import 'station.dart';

/// Tolerance used when comparing adjacent stations and range endpoints.
///
/// One micrometre is far below any survey precision, but large enough to
/// absorb binary floating-point drift from parsing user input.
const double wirStationTolerance = 1e-6;

/// Tolerance used for total-length comparisons, matching the server's 1 mm.
const double wirCoverageTolerance = 0.001;

/// How seriously the UI should treat a [WirValidationIssue].
enum WirValidationSeverity { error, warning }

/// A single structured validation issue with a stable key and Arabic message.
class WirValidationIssue {
  const WirValidationIssue({
    required this.code,
    required this.message,
    this.severity = WirValidationSeverity.error,
    this.fromM,
    this.toM,
  });

  /// Stable reason key (English) for programmatic handling and tests.
  final String code;

  /// Arabic message ready for display.
  final String message;

  /// Whether this issue blocks the action or is informational.
  final WirValidationSeverity severity;

  /// Affected range start in metres, when the issue concerns a range.
  final double? fromM;

  /// Affected range end in metres, when the issue concerns a range.
  final double? toM;

  bool get isError => severity == WirValidationSeverity.error;

  @override
  String toString() => '$code: $message';
}

/// The outcome of a validation call.
class WirValidationResult {
  const WirValidationResult(this.issues);

  const WirValidationResult.valid() : issues = const <WirValidationIssue>[];

  /// All issues, in deterministic order.
  final List<WirValidationIssue> issues;

  /// True when no issue has [WirValidationSeverity.error].
  bool get isValid =>
      issues.every((issue) => issue.severity != WirValidationSeverity.error);

  bool get hasErrors => !isValid;

  bool get hasWarnings =>
      issues.any((issue) => issue.severity == WirValidationSeverity.warning);

  List<WirValidationIssue> get errors => issues
      .where((issue) => issue.severity == WirValidationSeverity.error)
      .toList(growable: false);

  List<WirValidationIssue> get warnings => issues
      .where((issue) => issue.severity == WirValidationSeverity.warning)
      .toList(growable: false);

  WirValidationIssue? get firstIssue => issues.isEmpty ? null : issues.first;

  WirValidationIssue? get firstError {
    for (final issue in issues) {
      if (issue.isError) return issue;
    }
    return null;
  }

  String? get firstMessage => firstIssue?.message;

  /// Ranges carried by the issues, preserving order.
  ///
  /// For overlap checks this is the list of intersecting approved ranges.
  List<({double fromM, double toM})> get affectedRanges {
    final ranges = <({double fromM, double toM})>[];
    for (final issue in issues) {
      final from = issue.fromM;
      final to = issue.toM;
      if (from != null && to != null) {
        ranges.add((fromM: from, toM: to));
      }
    }
    return ranges;
  }
}

/// Parses a user-entered station value.
///
/// Accepts Western and Arabic-Indic/Persian digits (via [toWesternDigits]),
/// the Arabic decimal separator, plain metres and the `km+mmm` form. Returns
/// null for empty or invalid input.
double? parseStationInput(String? input) {
  if (input == null) return null;
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;
  return tryParseStation(trimmed);
}

/// Formats an inclusive station range as `from – to` in `km+mmm` form.
String formatStationRange(double fromM, double toM, {int decimals = 2}) =>
    '${formatStation(fromM, decimals: decimals)} – '
    '${formatStation(toM, decimals: decimals)}';

/// Bidi-safe station-range text for mixed Arabic/RTL labels.
String formatStationRangeBidi(double fromM, double toM, {int decimals = 2}) =>
    bidiIsolate(formatStationRange(fromM, toM, decimals: decimals));

/// Validates a requested station range.
///
/// Checks that both stations are finite and non-negative, that [toM] is
/// greater than [fromM], and — when [roadLengthM] is provided — that the range
/// stays within the declared road length.
WirValidationResult validateStationRange({
  required double fromM,
  required double toM,
  double? roadLengthM,
}) {
  if (fromM.isNaN || toM.isNaN || fromM.isInfinite || toM.isInfinite) {
    return const WirValidationResult(<WirValidationIssue>[
      WirValidationIssue(
        code: 'station.range.invalid',
        message: 'قيمة محطة غير صالحة',
      ),
    ]);
  }

  final issues = <WirValidationIssue>[];
  if (fromM < 0 || toM < 0) {
    issues.add(WirValidationIssue(
      code: 'station.range.negative',
      message: 'لا يمكن أن تكون المحطة سالبة',
      fromM: fromM < 0 ? fromM : null,
      toM: toM < 0 ? toM : null,
    ));
  }
  if (toM <= fromM + wirStationTolerance) {
    issues.add(const WirValidationIssue(
      code: 'station.range.order',
      message: 'محطة النهاية يجب أن تكون أكبر من محطة البداية',
    ));
  }
  final roadLength = roadLengthM;
  if (roadLength != null &&
      roadLength > 0 &&
      (fromM > roadLength + wirStationTolerance ||
          toM > roadLength + wirStationTolerance)) {
    issues.add(WirValidationIssue(
      code: 'station.range.roadLength',
      message: 'النطاق يتجاوز طول الطريق المعلن '
          '(${formatStation(roadLength, decimals: 0)})',
      fromM: fromM,
      toM: toM,
    ));
  }

  return issues.isEmpty
      ? const WirValidationResult.valid()
      : WirValidationResult(issues);
}

/// Validates two raw station text fields.
///
/// This is a convenience wrapper used by the form validators. It reports
/// missing/invalid input separately from range-level problems.
WirValidationResult validateStationRangeInputs({
  required String? fromText,
  required String? toText,
  double? roadLengthM,
}) {
  final issues = <WirValidationIssue>[];
  final fromRaw = fromText?.trim() ?? '';
  final toRaw = toText?.trim() ?? '';
  final from = parseStationInput(fromRaw);
  final to = parseStationInput(toRaw);

  if (from == null) {
    issues.add(WirValidationIssue(
      code: fromRaw.isEmpty
          ? 'station.range.fromMissing'
          : 'station.range.fromInvalid',
      message: fromRaw.isEmpty ? 'أدخل المحطة البداية' : 'قيمة المحطة البداية غير صالحة',
    ));
  }
  if (to == null) {
    issues.add(WirValidationIssue(
      code: toRaw.isEmpty
          ? 'station.range.toMissing'
          : 'station.range.toInvalid',
      message: toRaw.isEmpty ? 'أدخل المحطة النهاية' : 'قيمة المحطة النهاية غير صالحة',
    ));
  }
  if (issues.isNotEmpty) return WirValidationResult(issues);

  return validateStationRange(
    fromM: from!,
    toM: to!,
    roadLengthM: roadLengthM,
  );
}

/// Validates that decision [segments] tile `[rangeFromM, rangeToM]` exactly.
///
/// Mirrors `app.validate_segment_tiling`: every segment must have a positive
/// length, stay inside the requested range, and together they must cover the
/// whole range once (no gaps, no overlaps). Segments may be provided in any
/// order.
WirValidationResult validateSegmentTiling({
  required double rangeFromM,
  required double rangeToM,
  required List<({double fromM, double toM})> segments,
}) {
  if (segments.isEmpty) {
    return const WirValidationResult(<WirValidationIssue>[
      WirValidationIssue(
        code: 'segment.tiling.empty',
        message: 'لا توجد مقاطع قرار لتغطية نطاق المحضر',
      ),
    ]);
  }

  final issues = <WirValidationIssue>[];
  if (rangeToM <= rangeFromM + wirStationTolerance) {
    issues.add(WirValidationIssue(
      code: 'segment.tiling.invalidRange',
      message: 'نطاق المحضر غير صالح',
      fromM: rangeFromM,
      toM: rangeToM,
    ));
  }

  final valid = <({double fromM, double toM})>[];
  var hasOutOfRange = false;
  for (var index = 0; index < segments.length; index++) {
    final segment = segments[index];
    if (segment.toM <= segment.fromM + wirStationTolerance) {
      issues.add(WirValidationIssue(
        code: 'segment.tiling.zeroLength',
        message: 'المقطع ${index + 1}: محطة النهاية يجب أن تكون أكبر من البداية',
        fromM: segment.fromM,
        toM: segment.toM,
      ));
      continue;
    }
    if (segment.fromM < rangeFromM - wirStationTolerance ||
        segment.toM > rangeToM + wirStationTolerance) {
      hasOutOfRange = true;
      issues.add(WirValidationIssue(
        code: 'segment.tiling.outOfRange',
        message: 'المقطع ${index + 1}: خارج نطاق المحضر '
            '(${formatStationRange(rangeFromM, rangeToM)})',
        fromM: segment.fromM,
        toM: segment.toM,
      ));
    }
    valid.add(segment);
  }

  if (valid.isEmpty) return WirValidationResult(issues);

  final ordered = <({double fromM, double toM})>[...valid]..sort((a, b) {
      final byFrom = a.fromM.compareTo(b.fromM);
      return byFrom != 0 ? byFrom : a.toM.compareTo(b.toM);
    });

  var hasGap = false;
  var hasOverlap = false;
  var cursor = rangeFromM;
  for (final segment in ordered) {
    if (segment.fromM > cursor + wirStationTolerance) {
      hasGap = true;
      issues.add(WirValidationIssue(
        code: 'segment.tiling.gap',
        message: 'توجد فجوة بين ${formatStation(cursor)} و '
            '${formatStation(segment.fromM)}',
        fromM: cursor,
        toM: segment.fromM,
      ));
    } else if (segment.fromM < cursor - wirStationTolerance) {
      hasOverlap = true;
      final overlapEnd = segment.toM < cursor ? segment.toM : cursor;
      issues.add(WirValidationIssue(
        code: 'segment.tiling.overlap',
        message: 'يوجد تداخل عند المحطة ${formatStation(segment.fromM)}',
        fromM: segment.fromM,
        toM: overlapEnd,
      ));
    }
    if (segment.toM > cursor) cursor = segment.toM;
  }

  final coversStart =
      (ordered.first.fromM - rangeFromM).abs() <= wirStationTolerance;
  final coversEnd =
      (ordered.last.toM - rangeToM).abs() <= wirStationTolerance;
  final totalLength = valid.fold<double>(
    0,
    (sum, segment) => sum + (segment.toM - segment.fromM),
  );
  final rangeLength = rangeToM - rangeFromM;

  if (!hasGap &&
      !hasOverlap &&
      !hasOutOfRange &&
      (!coversStart ||
          !coversEnd ||
          (totalLength - rangeLength).abs() > wirCoverageTolerance)) {
    issues.add(WirValidationIssue(
      code: 'segment.tiling.coverage',
      message: 'المقاطع يجب أن تغطي نطاق المحضر بالكامل '
          '(${formatStationRange(rangeFromM, rangeToM)})',
      fromM: rangeFromM,
      toM: rangeToM,
    ));
  }

  return issues.isEmpty
      ? const WirValidationResult.valid()
      : WirValidationResult(issues);
}

/// True when [ranges] cover `[fromM, toM]` continuously.
///
/// Ranges may be unordered and may overlap. This mirrors the union logic in
/// `app.range_approved`.
bool stationRangesCover({
  required double fromM,
  required double toM,
  required List<({double fromM, double toM})> ranges,
}) {
  if (toM <= fromM + wirStationTolerance) return false;

  final ordered = <({double fromM, double toM})>[...ranges]
    ..sort((a, b) {
      final byFrom = a.fromM.compareTo(b.fromM);
      return byFrom != 0 ? byFrom : a.toM.compareTo(b.toM);
    });

  var cursor = fromM;
  for (final range in ordered) {
    if (range.toM <= cursor + wirStationTolerance) continue;
    if (range.fromM > cursor + wirStationTolerance) return false;
    cursor = range.toM;
    if (cursor >= toM - wirStationTolerance) return true;
  }
  return cursor >= toM - wirStationTolerance;
}

/// Returns the approved ranges that intersect `[fromM, toM]`.
///
/// Mirrors the overlap half of `app.wir_overlap_conflict`: only approved
/// segments are passed in, and touching endpoints do not count as overlap.
WirValidationResult validateOverlap({
  required double fromM,
  required double toM,
  required List<({double fromM, double toM})> approved,
}) {
  if (toM <= fromM + wirStationTolerance) {
    return const WirValidationResult(<WirValidationIssue>[
      WirValidationIssue(
        code: 'station.range.order',
        message: 'محطة النهاية يجب أن تكون أكبر من محطة البداية',
      ),
    ]);
  }

  final ordered = <({double fromM, double toM})>[...approved]
    ..sort((a, b) {
      final byFrom = a.fromM.compareTo(b.fromM);
      return byFrom != 0 ? byFrom : a.toM.compareTo(b.toM);
    });

  final issues = <WirValidationIssue>[];
  for (final range in ordered) {
    final overlapFrom = fromM > range.fromM ? fromM : range.fromM;
    final overlapTo = toM < range.toM ? toM : range.toM;
    if (overlapTo > overlapFrom + wirStationTolerance) {
      issues.add(WirValidationIssue(
        code: 'wir.overlap.approved',
        message: 'النطاق يتداخل مع عمل معتمد من '
            '${formatStation(overlapFrom)} إلى ${formatStation(overlapTo)}',
        fromM: overlapFrom,
        toM: overlapTo,
      ));
    }
  }

  return issues.isEmpty
      ? const WirValidationResult.valid()
      : WirValidationResult(issues);
}

/// Validates the layer prerequisite for [layerSequenceNo].
///
/// When [prerequisiteEnabled] is true and this is not the first layer, the
/// immediately preceding sequence must appear in [approvedSequences] (the
/// sequences that already have approved coverage for the requested range).
WirValidationResult validatePrerequisite({
  required int layerSequenceNo,
  required Set<int> approvedSequences,
  bool prerequisiteEnabled = true,
}) {
  if (!prerequisiteEnabled || layerSequenceNo <= 1) {
    return const WirValidationResult.valid();
  }

  final requiredSequence = layerSequenceNo - 1;
  if (approvedSequences.contains(requiredSequence)) {
    return const WirValidationResult.valid();
  }

  return WirValidationResult(<WirValidationIssue>[
    WirValidationIssue(
      code: 'layer.prerequisite.missing',
      message: 'الطبقة السابقة (رقم $requiredSequence) غير معتمدة لهذا النطاق',
    ),
  ]);
}
