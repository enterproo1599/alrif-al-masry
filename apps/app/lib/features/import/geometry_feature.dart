/// Imported geometry feature model and DAO extensions.
///
/// This file provides the [ImportedGeometryFeature] data class and DAO methods
/// for working with geometry features linked to import batches.

import 'dart:convert';

import 'package:alrif_shared/alrif_shared.dart'
    show toWesternDigits, parseStation;
import 'package:drift/drift.dart';
import '../../data/local/app_database.dart';
import '../../data/local/tables.dart';

/// Represents a geometry feature imported from KMZ/KML.
class ImportedGeometryFeature {
  const ImportedGeometryFeature({
    required this.id,
    required this.projectId,
    this.roadId,
    required this.featureType,
    required this.geometry,
    required this.attributes,
    this.sourceFileId,
    required this.createdBy,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String projectId;
  final String? roadId;
  final String featureType; // 'POINT', 'LINE', 'POLYGON', 'TEXT'
  final Map<String, dynamic> geometry; // GeoJSON-like geometry
  final Map<String, dynamic> attributes; // Original KML attributes
  final String? sourceFileId;
  final String createdBy;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Creates from a Drift [GeometryFeature] row.
  factory ImportedGeometryFeature.fromRow(GeometryFeature row) {
    Map<String, dynamic> parseJson(String? json) {
      if (json == null || json.isEmpty) return <String, dynamic>{};
      try {
        return Map<String, dynamic>.from((json as dynamic) is String
            ? const JsonDecoder().convert(json)
            : json);
      } catch (_) {
        return <String, dynamic>{};
      }
    }

    return ImportedGeometryFeature(
      id: row.id,
      projectId: row.projectId,
      roadId: row.roadId,
      featureType: row.featureType,
      geometry: parseJson(row.geometryJson),
      attributes: parseJson(row.attributesJson),
      sourceFileId: row.sourceFileId,
      createdBy: row.createdBy,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  /// Converts to a Drift [GeometryFeaturesCompanion] for insertion.
  GeometryFeaturesCompanion toCompanion() {
    return GeometryFeaturesCompanion.insert(
      id: id,
      projectId: projectId,
      roadId: Value(roadId),
      featureType: featureType,
      geometryJson: Value(const JsonEncoder().convert(geometry)),
      attributesJson: Value(const JsonEncoder().convert(attributes)),
      sourceFileId: Value(sourceFileId),
      createdBy: createdBy,
      createdAt: createdAt,
      updatedAt: Value(updatedAt),
    );
  }

  /// Extracts station value from attributes if present.
  double? get stationM {
    const stationKeys = [
      'station',
      'Station',
      'STATION',
      'station_m',
      'Station_m'
    ];
    for (final key in stationKeys) {
      if (attributes.containsKey(key)) {
        final value = attributes[key];
        if (value is num) return value.toDouble();
        if (value is String) {
          try {
            return parseStation(value);
          } catch (_) {
            continue;
          }
        }
      }
    }
    return null;
  }

  /// Extracts road axis code from attributes if present.
  String? get axisCode {
    const axisKeys = [
      'axis',
      'Axis',
      'AXIS',
      'road',
      'Road',
      'ROAD',
      'axis_code',
      'Axis_Code'
    ];
    for (final key in axisKeys) {
      if (attributes.containsKey(key)) {
        final value = attributes[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim().toUpperCase();
        }
      }
    }
    return null;
  }

  /// Extracts name/label from attributes.
  String? get name {
    const nameKeys = [
      'name',
      'Name',
      'NAME',
      'label',
      'Label',
      'LABEL',
      'description',
      'Description'
    ];
    for (final key in nameKeys) {
      if (attributes.containsKey(key)) {
        final value = attributes[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return null;
  }
}

/// DAO extension for import-related geometry operations.
extension ImportGeometryDao on ContentDao {
  /// Inserts multiple geometry features in a batch.
  Future<int> insertGeometryFeatures(
      List<ImportedGeometryFeature> features) async {
    return batch((b) {
      for (final feature in features) {
        b.insert(geometryFeatures, feature.toCompanion());
      }
    }).then((results) => results.length);
  }

  /// Watches geometry features for a project.
  Stream<List<ImportedGeometryFeature>> watchGeometryFeaturesForProject(
      String projectId) {
    return (select(geometryFeatures)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map(ImportedGeometryFeature.fromRow).toList());
  }

  /// Gets geometry features for a specific import batch (by source file).
  Future<List<ImportedGeometryFeature>> getGeometryFeaturesBySourceFile(
      String sourceFileId) async {
    final rows = await (select(geometryFeatures)
          ..where((t) => t.sourceFileId.equals(sourceFileId)))
        .get();
    return rows.map(ImportedGeometryFeature.fromRow).toList();
  }

  /// Deletes geometry features for an import batch (for rollback).
  Future<int> deleteGeometryFeaturesBySourceFile(String sourceFileId) async {
    return (delete(geometryFeatures)
          ..where((t) => t.sourceFileId.equals(sourceFileId)))
        .go();
  }

  /// Gets geometry features linked to a specific road.
  Stream<List<ImportedGeometryFeature>> watchGeometryFeaturesForRoad(
      String roadId) {
    return (select(geometryFeatures)
          ..where((t) => t.roadId.equals(roadId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map(ImportedGeometryFeature.fromRow).toList());
  }
}

/// Extension on ContentDao for ImportBatch operations.
extension ImportBatchDao on ContentDao {
  /// Inserts an import batch record.
  Future<int> insertImportBatch(ImportsCompanion batch) {
    return into(imports).insert(batch);
  }

  /// Updates an import batch status.
  Future<bool> updateImportBatchStatus(String id, String status,
      {int? rowCount,
      int? errorCount,
      Map<String, dynamic>? summary,
      DateTime? committedAt,
      DateTime? rolledBackAt}) {
    return (update(imports)..where((t) => t.id.equals(id)))
        .write(ImportsCompanion(
      status: Value(status),
      rowCount: rowCount != null ? Value(rowCount) : const Value.absent(),
      errorCount: errorCount != null ? Value(errorCount) : const Value.absent(),
      summaryJson: summary != null
          ? Value(const JsonEncoder().convert(summary))
          : const Value.absent(),
      committedAt:
          committedAt != null ? Value(committedAt) : const Value.absent(),
      rolledBackAt:
          rolledBackAt != null ? Value(rolledBackAt) : const Value.absent(),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
  }

  /// Watches import batches for a project.
  Stream<List<ImportBatch>> watchImportBatchesForProject(String projectId) {
    return (select(imports)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map((r) => ImportBatch.fromRow(r)).toList());
  }

  /// Gets a single import batch by ID.
  Future<ImportBatch?> getImportBatch(String id) async {
    final rows = await (select(imports)..where((t) => t.id.equals(id))).get();
    return rows.isEmpty ? null : ImportBatch.fromRow(rows.first);
  }
}

/// Import batch model with helper methods.
class ImportBatch {
  const ImportBatch({
    required this.id,
    required this.projectId,
    this.companyId,
    required this.kind,
    required this.fileName,
    required this.fileHash,
    this.storagePath,
    required this.status,
    required this.rowCount,
    required this.errorCount,
    required this.summary,
    required this.createdBy,
    required this.createdAt,
    this.committedAt,
    this.rolledBackAt,
  });

  final String id;
  final String projectId;
  final String? companyId;
  final String
      kind; // 'KMZ', 'KML', 'EXCEL', 'CSV', 'PDF', 'WHATSAPP_TXT', 'STATUS_SHEET'
  final String fileName;
  final String fileHash;
  final String? storagePath;
  final String
      status; // 'UPLOADED', 'PARSING', 'RECONCILING', 'CONFIRMED', 'COMMITTED', 'ROLLED_BACK', 'FAILED'
  final int rowCount;
  final int errorCount;
  final Map<String, dynamic> summary;
  final String createdBy;
  final DateTime createdAt;
  final DateTime? committedAt;
  final DateTime? rolledBackAt;

  factory ImportBatch.fromRow(ImportBatch row) {
    Map<String, dynamic> parseJson(String? json) {
      if (json == null || json.isEmpty) return <String, dynamic>{};
      try {
        return Map<String, dynamic>.from(
            (json as dynamic) is String ? jsonDecode(json) : json);
      } catch (_) {
        return <String, dynamic>{};
      }
    }

    return ImportBatch(
      id: row.id,
      projectId: row.projectId,
      companyId: row.companyId,
      kind: row.kind,
      fileName: row.fileName,
      fileHash: row.fileHash,
      storagePath: row.storagePath,
      status: row.status,
      rowCount: row.rowCount,
      errorCount: row.errorCount,
      summary: parseJson(row.summaryJson),
      createdBy: row.createdBy,
      createdAt: row.createdAt,
      committedAt: row.committedAt,
      rolledBackAt: row.rolledBackAt,
    );
  }

  ImportsCompanion toCompanion() {
    return ImportsCompanion.insert(
      id: id,
      projectId: projectId,
      companyId: Value(companyId),
      kind: kind,
      fileName: fileName,
      fileHash: fileHash,
      storagePath: Value(storagePath),
      status: status,
      rowCount: Value(rowCount),
      errorCount: Value(errorCount),
      summaryJson: Value(jsonEncode(summary)),
      createdBy: createdBy,
      createdAt: createdAt,
      committedAt: Value(committedAt),
      rolledBackAt: Value(rolledBackAt),
    );
  }

  bool get isCommitted => committedAt != null;
  bool get isRolledBack => rolledBackAt != null;
  bool get canCommit => status == 'CONFIRMED' && !isCommitted && !isRolledBack;
}
