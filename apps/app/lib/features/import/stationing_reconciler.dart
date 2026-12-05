/// Stationing reconciliation for imported geometries.
///
/// Matches imported station points to declared road stationing, computes
/// declared vs. computed length tolerance (DEFAULT 0.5%), and generates
/// a reconciliation report with options for resolution.

library;

import 'dart:math' show sin, cos, sqrt, asin;

import 'package:alrif_shared/alrif_shared.dart'
    show formatStation, formatNumber, parseStation;
import 'geometry_feature.dart';

/// Configuration for stationing reconciliation.
class ReconciliationConfig {
  const ReconciliationConfig({
    this.lengthTolerancePct = 0.5, // 0.5% default per spec
    this.stationToleranceM = 10.0, // Max distance to snap station (meters)
    this.minStationMatchCount = 2, // Minimum stations to establish mapping
  });

  /// Maximum allowed difference between declared and computed length as percentage.
  final double lengthTolerancePct;

  /// Maximum distance (meters) to snap an imported station to a declared station.
  final double stationToleranceM;

  /// Minimum number of station matches required to compute a reliable scale factor.
  final int minStationMatchCount;
}

/// A matched pair of imported and declared stations.
class StationMatch {
  const StationMatch({
    required this.importedStationM,
    required this.declaredStationM,
    required this.distanceM,
    this.importedFeatureId,
    this.declaredFeatureId,
  });

  final double importedStationM; // Station from imported geometry
  final double declaredStationM; // Station from declared road stationing
  final double distanceM; // Distance between them
  final String? importedFeatureId;
  final String? declaredFeatureId;

  bool get isWithinTolerance => distanceM <= 10.0; // Default 10m tolerance

  @override
  String toString() {
    return 'StationMatch(imported: ${formatStation(importedStationM)}, '
        'declared: ${formatStation(declaredStationM)}, '
        'distance: ${formatNumber(distanceM, decimals: 1)}m)';
  }
}

/// Result of length reconciliation.
class LengthReconciliation {
  const LengthReconciliation({
    required this.declaredLengthM,
    required this.computedLengthM,
    required this.differenceM,
    required this.differencePct,
    required this.withinTolerance,
    this.scaleFactor,
    this.recommendedAction,
  });

  /// Declared road length from the road record (meters).
  final double declaredLengthM;

  /// Computed length from imported geometry (meters).
  final double computedLengthM;

  /// Absolute difference (meters).
  final double differenceM;

  /// Difference as percentage of declared length.
  final double differencePct;

  /// True if difference is within configured tolerance.
  final bool withinTolerance;

  /// Computed scale factor (computed / declared) if applicable.
  final double? scaleFactor;

  /// Recommended action: 'accept_declared', 'accept_computed', 'apply_scale', 'upload_csv'.
  final String? recommendedAction;

  String get summary {
    final diffStr = formatNumber(differenceM, decimals: 2);
    final pctStr = formatNumber(differencePct, decimals: 2);
    final status = withinTolerance ? '✓ ضمن التحمل' : '✗ يتجاوز التحمل';
    return 'الطول المعتمد: ${formatStation(declaredLengthM)} | '
        'الطول المحسوب: ${formatStation(computedLengthM)} | '
        'الفرق: $diffStr م ($pctStr%) | $status';
  }

  @override
  String toString() => summary;
}

/// Complete reconciliation report for an import batch.
class ReconciliationReport {
  const ReconciliationReport({
    required this.importBatchId,
    required this.roadId,
    required this.roadAxisCode,
    required this.stationMatches,
    required this.lengthReconciliation,
    required this.unmatchedImportedStations,
    required this.unmatchedDeclaredStations,
    required this.config,
    required this.generatedAt,
  });

  final String importBatchId;
  final String roadId;
  final String roadAxisCode;
  final List<StationMatch> stationMatches;
  final LengthReconciliation lengthReconciliation;
  final List<double>
      unmatchedImportedStations; // Station values from import with no match
  final List<double>
      unmatchedDeclaredStations; // Declared stations with no imported match
  final ReconciliationConfig config;
  final DateTime generatedAt;

  int get matchedCount => stationMatches.length;
  int get unmatchedImportedCount => unmatchedImportedStations.length;
  int get unmatchedDeclaredCount => unmatchedDeclaredStations.length;
  int get totalImportedStations => matchedCount + unmatchedImportedCount;
  int get totalDeclaredStations => matchedCount + unmatchedDeclaredCount;

  /// Total number of reconciliation issues (unmatched stations + length mismatch).
  int get errorCount =>
      unmatchedImportedCount +
      unmatchedDeclaredCount +
      (hasLengthMismatch ? 1 : 0);

  bool get hasLengthMismatch => !lengthReconciliation.withinTolerance;
  bool get hasUnmatchedStations =>
      unmatchedImportedCount > 0 || unmatchedDeclaredCount > 0;
  bool get isClean => !hasLengthMismatch && !hasUnmatchedStations;

  /// Generates a human-readable Arabic report.
  String generateReport() {
    final buffer = StringBuffer();
    buffer.writeln('تقرير مطابقة المحطات — ${roadAxisCode}');
    buffer.writeln('الوقت: ${generatedAt.toIso8601String()}');
    buffer.writeln('');

    // Length reconciliation
    buffer.writeln('=== مطابقة الطول ===');
    buffer.writeln(lengthReconciliation.summary);
    buffer.writeln('');

    if (lengthReconciliation.scaleFactor != null) {
      buffer.writeln(
          'معامل القياس المقترح: ${formatNumber(lengthReconciliation.scaleFactor!, decimals: 6)}');
      buffer.writeln('');
    }

    // Station matches
    buffer.writeln('=== المحطات المتطابقة (${matchedCount}) ===');
    if (stationMatches.isEmpty) {
      buffer.writeln('لا توجد محطات متطابقة');
    } else {
      for (final match in stationMatches) {
        final status = match.isWithinTolerance ? '✓' : '⚠';
        buffer.writeln('$status ${match.toString()}');
      }
    }
    buffer.writeln('');

    // Unmatched imported
    if (unmatchedImportedStations.isNotEmpty) {
      buffer.writeln(
          '=== محطات مستوردة بدون تطابق (${unmatchedImportedCount}) ===');
      for (final s in unmatchedImportedStations) {
        buffer.writeln('  ${formatStation(s)}');
      }
      buffer.writeln('');
    }

    // Unmatched declared
    if (unmatchedDeclaredStations.isNotEmpty) {
      buffer.writeln(
          '=== محطات تصميمية بدون تطابق (${unmatchedDeclaredCount}) ===');
      for (final s in unmatchedDeclaredStations) {
        buffer.writeln('  ${formatStation(s)}');
      }
      buffer.writeln('');
    }

    // Recommendations
    buffer.writeln('=== التوصيات ===');
    if (isClean) {
      buffer.writeln('✓ الاستيراد نظيف — يمكن القبول مباشرة');
    } else {
      if (hasLengthMismatch) {
        buffer.writeln(
            '• طول الطريق: ${lengthReconciliation.recommendedAction ?? 'مراجعة مطلوبة'}');
      }
      if (hasUnmatchedStations) {
        buffer.writeln(
            '• محطات غير متطابقة: مراجعة يدوية أو رفع ملف CSV للمحطات');
      }
    }

    return buffer.toString();
  }

  /// Converts to JSON for storage in import batch summary.
  Map<String, dynamic> toJson() {
    return {
      'importBatchId': importBatchId,
      'roadId': roadId,
      'roadAxisCode': roadAxisCode,
      'stationMatches': stationMatches
          .map((m) => {
                'importedStationM': m.importedStationM,
                'declaredStationM': m.declaredStationM,
                'distanceM': m.distanceM,
                'importedFeatureId': m.importedFeatureId,
                'declaredFeatureId': m.declaredFeatureId,
                'withinTolerance': m.isWithinTolerance,
              })
          .toList(),
      'lengthReconciliation': {
        'declaredLengthM': lengthReconciliation.declaredLengthM,
        'computedLengthM': lengthReconciliation.computedLengthM,
        'differenceM': lengthReconciliation.differenceM,
        'differencePct': lengthReconciliation.differencePct,
        'withinTolerance': lengthReconciliation.withinTolerance,
        'scaleFactor': lengthReconciliation.scaleFactor,
        'recommendedAction': lengthReconciliation.recommendedAction,
      },
      'unmatchedImportedStations': unmatchedImportedStations,
      'unmatchedDeclaredStations': unmatchedDeclaredStations,
      'config': {
        'lengthTolerancePct': config.lengthTolerancePct,
        'stationToleranceM': config.stationToleranceM,
        'minStationMatchCount': config.minStationMatchCount,
      },
      'generatedAt': generatedAt.toIso8601String(),
      'summary': {
        'matchedCount': matchedCount,
        'unmatchedImportedCount': unmatchedImportedCount,
        'unmatchedDeclaredCount': unmatchedDeclaredCount,
        'hasLengthMismatch': hasLengthMismatch,
        'hasUnmatchedStations': hasUnmatchedStations,
        'isClean': isClean,
      },
    };
  }
}

/// Main reconciler class.
class StationingReconciler {
  StationingReconciler({ReconciliationConfig? config})
      : config = config ?? const ReconciliationConfig();

  final ReconciliationConfig config;

  /// Performs full reconciliation for a road against imported features.
  ReconciliationReport reconcile({
    required String importBatchId,
    required String roadId,
    required String roadAxisCode,
    required double declaredLengthM,
    required double anchorStationM,
    required List<ImportedGeometryFeature> importedFeatures,
    List<double>? declaredStations, // Optional: explicit declared station list
  }) {
    // Extract stations from imported features
    final importedStations = _extractStationsFromFeatures(importedFeatures);

    // Generate declared stations if not provided (at configured interval)
    final effectiveDeclaredStations = declaredStations ??
        _generateDeclaredStations(anchorStationM, declaredLengthM);

    // Match stations
    final matches = _matchStations(importedStations, effectiveDeclaredStations);

    // Compute length reconciliation
    final computedLengthM = _computeLengthFromFeatures(importedFeatures);
    final lengthReconciliation = _reconcileLength(
      declaredLengthM: declaredLengthM,
      computedLengthM: computedLengthM,
      matches: matches,
    );

    // Find unmatched
    final matchedImported = matches.map((m) => m.importedStationM).toSet();
    final matchedDeclared = matches.map((m) => m.declaredStationM).toSet();

    final unmatchedImported =
        importedStations.where((s) => !matchedImported.contains(s)).toList();
    final unmatchedDeclared = effectiveDeclaredStations
        .where((s) => !matchedDeclared.contains(s))
        .toList();

    return ReconciliationReport(
      importBatchId: importBatchId,
      roadId: roadId,
      roadAxisCode: roadAxisCode,
      stationMatches: matches,
      lengthReconciliation: lengthReconciliation,
      unmatchedImportedStations: unmatchedImported,
      unmatchedDeclaredStations: unmatchedDeclared,
      config: config,
      generatedAt: DateTime.now().toUtc(),
    );
  }

  /// Extracts station values from imported geometry features.
  List<double> _extractStationsFromFeatures(
      List<ImportedGeometryFeature> features) {
    final stations = <double>[];
    for (final feature in features) {
      final station = feature.stationM;
      if (station != null && station >= 0) {
        stations.add(station);
      }
    }
    // Sort and deduplicate (within 1cm)
    stations.sort();
    final unique = <double>[];
    for (final s in stations) {
      if (unique.isEmpty || (s - unique.last).abs() > 0.01) {
        unique.add(s);
      }
    }
    return unique;
  }

  /// Generates declared stations at regular intervals from anchor to end.
  List<double> _generateDeclaredStations(
      double anchorStationM, double declaredLengthM) {
    const interval = 20.0; // Default 20m interval per domain facts
    final stations = <double>[];
    var current = anchorStationM;
    final end = anchorStationM + declaredLengthM;

    while (current <= end + 1e-6) {
      stations.add(current);
      current += interval;
    }

    // Ensure end station is included
    if ((stations.last - end).abs() > 1e-6) {
      stations.add(end);
    }

    return stations;
  }

  /// Matches imported stations to declared stations within tolerance.
  List<StationMatch> _matchStations(
    List<double> importedStations,
    List<double> declaredStations,
  ) {
    final matches = <StationMatch>[];
    final usedDeclared = <int>{};

    for (final imported in importedStations) {
      double? bestMatch;
      int bestIndex = -1;
      double bestDistance = double.infinity;

      for (var i = 0; i < declaredStations.length; i++) {
        if (usedDeclared.contains(i)) continue;
        final declared = declaredStations[i];
        final distance = (imported - declared).abs();
        if (distance < bestDistance && distance <= config.stationToleranceM) {
          bestDistance = distance;
          bestMatch = declared;
          bestIndex = i;
        }
      }

      if (bestMatch != null) {
        matches.add(StationMatch(
          importedStationM: imported,
          declaredStationM: bestMatch,
          distanceM: bestDistance,
        ));
        usedDeclared.add(bestIndex);
      }
    }

    return matches;
  }

  /// Computes total length from imported line features.
  double _computeLengthFromFeatures(List<ImportedGeometryFeature> features) {
    double totalLength = 0.0;

    for (final feature in features) {
      if (feature.featureType == 'LINE' &&
          feature.geometry['type'] == 'LineString') {
        final coords = feature.geometry['coordinates'] as List<dynamic>?;
        if (coords != null && coords.length >= 2) {
          totalLength += _computeLineStringLength(coords.cast<List<dynamic>>());
        }
      } else if (feature.featureType == 'LINE' &&
          feature.geometry['type'] == 'GeometryCollection') {
        // Handle MultiGeometry as GeometryCollection
        final geometries = feature.geometry['geometries'] as List<dynamic>?;
        if (geometries != null) {
          for (final geom in geometries) {
            if (geom['type'] == 'LineString') {
              final coords = geom['coordinates'] as List<dynamic>?;
              if (coords != null && coords.length >= 2) {
                totalLength +=
                    _computeLineStringLength(coords.cast<List<dynamic>>());
              }
            }
          }
        }
      }
    }

    return totalLength;
  }

  /// Computes length of a LineString in meters (approximate using Haversine).
  double _computeLineStringLength(List<List<dynamic>> coords) {
    double length = 0.0;
    for (var i = 1; i < coords.length; i++) {
      final p1 = coords[i - 1];
      final p2 = coords[i];
      if (p1.length >= 2 && p2.length >= 2) {
        final lon1 = (p1[0] as num).toDouble();
        final lat1 = (p1[1] as num).toDouble();
        final lon2 = (p2[0] as num).toDouble();
        final lat2 = (p2[1] as num).toDouble();
        length += _haversineDistance(lat1, lon1, lat2, lon2);
      }
    }
    return length;
  }

  /// Haversine distance between two WGS84 points in meters.
  double _haversineDistance(
      double lat1, double lon1, double lat2, double lon2) {
    const R = 6371000.0; // Earth radius in meters
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final sinDLat2 = sin(dLat / 2);
    final sinDLon2 = sin(dLon / 2);
    final a = sinDLat2 * sinDLat2 +
        cos(_deg2rad(lat1)) * cos(_deg2rad(lat2)) * sinDLon2 * sinDLon2;
    final c = 2 * asin(sqrt(a));
    return R * c;
  }

  double _deg2rad(double deg) => deg * 3.141592653589793 / 180.0;

  /// Reconciles declared vs computed length.
  LengthReconciliation _reconcileLength({
    required double declaredLengthM,
    required double computedLengthM,
    required List<StationMatch> matches,
  }) {
    final differenceM = computedLengthM - declaredLengthM;
    final differencePct =
        declaredLengthM > 0 ? (differenceM / declaredLengthM).abs() * 100 : 0.0;
    final withinTolerance = differencePct <= config.lengthTolerancePct;

    double? scaleFactor;
    String? recommendedAction;

    if (!withinTolerance) {
      if (matches.length >= config.minStationMatchCount) {
        // Can compute scale factor from matched stations
        scaleFactor = computedLengthM / declaredLengthM;
        recommendedAction = 'apply_scale';
      } else {
        // Not enough matches for reliable scale factor
        recommendedAction = 'upload_csv';
      }
    } else {
      recommendedAction = 'accept_declared';
    }

    return LengthReconciliation(
      declaredLengthM: declaredLengthM,
      computedLengthM: computedLengthM,
      differenceM: differenceM.abs(),
      differencePct: differencePct,
      withinTolerance: withinTolerance,
      scaleFactor: scaleFactor,
      recommendedAction: recommendedAction,
    );
  }

  /// Generates a reconciliation report from existing data (for review).
  ReconciliationReport generateReportFromData({
    required String importBatchId,
    required String roadId,
    required String roadAxisCode,
    required double declaredLengthM,
    required double anchorStationM,
    required List<ImportedGeometryFeature> importedFeatures,
    List<double>? declaredStations,
  }) {
    return reconcile(
      importBatchId: importBatchId,
      roadId: roadId,
      roadAxisCode: roadAxisCode,
      declaredLengthM: declaredLengthM,
      anchorStationM: anchorStationM,
      importedFeatures: importedFeatures,
      declaredStations: declaredStations,
    );
  }
}
