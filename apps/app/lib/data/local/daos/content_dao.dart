part of 'package:alrif_app/data/local/app_database.dart';

/// DAO for cached server content used by the offline UI.
///
/// Mirrors Projects, Roads, Wirs, WirSegments, SyncCursors,
/// DraftAttachments and CachedProfiles from the Supabase schema.
@DriftAccessor(tables: [
  Projects,
  Roads,
  WorkItems,
  Layers,
  TypicalSections,
  BoqItems,
  Basins,
  Wirs,
  WirSegments,
  SyncCursors,
  DraftAttachments,
  CachedProfiles,
  Imports,
  GeometryFeatures,
  ImportConflicts,
])
class ContentDao extends DatabaseAccessor<AppDatabase> with _$ContentDaoMixin {
  ContentDao(super.db);

  // ── Projects ──────────────────────────────────────────────────────────

  Future<List<Project>> getProjects({bool activeOnly = true}) {
    final query = select(projects);
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.get();
  }

  Stream<List<Project>> watchProjects({bool activeOnly = true}) {
    final query = select(projects);
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.watch();
  }

  Future<Project?> getProjectById(String id) async {
    final rows = await (select(projects)..where((t) => t.id.equals(id))).get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> upsertProject(Project project) =>
      into(projects).insertOnConflictUpdate(project);

  // ── Roads ─────────────────────────────────────────────────────────────

  Future<List<Road>> getRoadsForProject(
    String projectId, {
    bool includeDeleted = false,
  }) {
    final query = select(roads)..where((t) => t.projectId.equals(projectId));
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    return query.get();
  }

  Stream<List<Road>> watchRoadsForProject(
    String projectId, {
    bool includeDeleted = false,
  }) {
    final query = select(roads)..where((t) => t.projectId.equals(projectId));
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    return query.watch();
  }

  Future<int> upsertRoad(Road road) => into(roads).insertOnConflictUpdate(road);

  // ── Work Items ──────────────────────────────────────────────────────────

  Future<List<WorkItem>> getWorkItemsForProject(
    String projectId, {
    bool activeOnly = true,
  }) {
    final query = select(workItems)
      ..where((t) => t.projectId.equals(projectId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.get();
  }

  Stream<List<WorkItem>> watchWorkItemsForProject(
    String projectId, {
    bool activeOnly = true,
  }) {
    final query = select(workItems)
      ..where((t) => t.projectId.equals(projectId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.watch();
  }

  Future<int> upsertWorkItem(WorkItem item) =>
      into(workItems).insertOnConflictUpdate(item);

  // ── Layers ──────────────────────────────────────────────────────────────

  Future<List<Layer>> getLayersForProject(
    String projectId, {
    bool activeOnly = true,
  }) {
    final query = select(layers)..where((t) => t.projectId.equals(projectId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.get();
  }

  Future<List<Layer>> getLayersForWorkItem(
    String workItemId, {
    bool activeOnly = true,
  }) {
    final query = select(layers)..where((t) => t.workItemId.equals(workItemId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.get();
  }

  Stream<List<Layer>> watchLayersForProject(
    String projectId, {
    bool activeOnly = true,
  }) {
    final query = select(layers)..where((t) => t.projectId.equals(projectId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.watch();
  }

  Future<Layer?> getLayerById(String id) async {
    final rows = await (select(layers)..where((t) => t.id.equals(id))).get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> upsertLayer(Layer layer) =>
      into(layers).insertOnConflictUpdate(layer);

  // ── Typical Sections ────────────────────────────────────────────────────

  Future<List<TypicalSection>> getTypicalSectionsForRoad(
    String roadId, {
    bool activeOnly = true,
  }) {
    final query = select(typicalSections)
      ..where((t) => t.roadId.equals(roadId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.get();
  }

  Stream<List<TypicalSection>> watchTypicalSectionsForRoad(
    String roadId, {
    bool activeOnly = true,
  }) {
    final query = select(typicalSections)
      ..where((t) => t.roadId.equals(roadId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.watch();
  }

  Future<int> upsertTypicalSection(TypicalSection section) =>
      into(typicalSections).insertOnConflictUpdate(section);

  // ── BOQ Items ────────────────────────────────────────────────────────────

  Future<List<BoqItem>> getBoqItemsForProject(
    String projectId, {
    bool activeOnly = true,
  }) {
    final query = select(boqItems)..where((t) => t.projectId.equals(projectId));
    if (activeOnly) query.where((t) => t.isActive.equals(true));
    return query.get();
  }

  Future<int> upsertBoqItem(BoqItem item) =>
      into(boqItems).insertOnConflictUpdate(item);

  // ── Basins ────────────────────────────────────────────────────────────────

  Future<List<Basin>> getBasinsForProject(
    String projectId, {
    bool includeDeleted = false,
  }) {
    final query = select(basins)..where((t) => t.projectId.equals(projectId));
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    return query.get();
  }

  Stream<List<Basin>> watchBasinsForProject(
    String projectId, {
    bool includeDeleted = false,
  }) {
    final query = select(basins)..where((t) => t.projectId.equals(projectId));
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    return query.watch();
  }

  Future<int> upsertBasin(Basin basin) =>
      into(basins).insertOnConflictUpdate(basin);

  // ── Wirs ──────────────────────────────────────────────────────────────

  Future<List<Wir>> getWirsForRoad(
    String roadId, {
    bool includeDeleted = false,
  }) {
    final query = select(wirs)..where((t) => t.roadId.equals(roadId));
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    return query.get();
  }

  Stream<List<Wir>> watchWirsForRoad(
    String roadId, {
    bool includeDeleted = false,
  }) {
    final query = select(wirs)..where((t) => t.roadId.equals(roadId));
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    return query.watch();
  }

  /// Live count of active (non-deleted) WIRs per road in [projectId].
  ///
  /// Used by the road list to avoid an N+1 query per tile.
  Stream<Map<String, int>> watchWirCountsForProject(String projectId) {
    final count = countAll();
    final query = selectOnly(wirs)
      ..addColumns([wirs.roadId, count])
      ..where(wirs.projectId.equals(projectId) & wirs.isDeleted.equals(false))
      ..groupBy([wirs.roadId]);
    return query.watch().map((rows) {
      final result = <String, int>{};
      for (final row in rows) {
        final roadId = row.read(wirs.roadId);
        final value = row.read(count);
        if (roadId != null && value != null) result[roadId] = value;
      }
      return result;
    });
  }

  Future<int> upsertWir(Wir wir) => into(wirs).insertOnConflictUpdate(wir);

  Future<List<WirSegment>> getWirSegments(String wirId) {
    return (select(wirSegments)..where((t) => t.wirId.equals(wirId))).get();
  }

  Future<int> upsertWirSegment(WirSegment segment) =>
      into(wirSegments).insertOnConflictUpdate(segment);

  // ── Sync cursors ──────────────────────────────────────────────────────

  Future<SyncCursor?> getSyncCursor(String profileId, String projectId) async {
    final rows = await (select(syncCursors)
          ..where((t) =>
              t.profileId.equals(profileId) & t.projectId.equals(projectId)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> upsertSyncCursor(SyncCursor cursor) =>
      into(syncCursors).insertOnConflictUpdate(cursor);

  Future<int> advanceSyncCursor(
    String profileId,
    String projectId, {
    required int lastSeq,
  }) {
    return (update(syncCursors)
          ..where((t) =>
              t.profileId.equals(profileId) & t.projectId.equals(projectId)))
        .write(SyncCursorsCompanion(
      lastSeq: Value(lastSeq),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
  }

  // ── Draft attachments ─────────────────────────────────────────────────

  Future<List<DraftAttachment>> getDraftAttachments({String? wirId}) {
    final query = select(draftAttachments);
    if (wirId != null) query.where((t) => t.wirId.equals(wirId));
    return query.get();
  }

  Future<int> upsertDraftAttachment(DraftAttachment attachment) =>
      into(draftAttachments).insertOnConflictUpdate(attachment);

  Future<int> markDraftUploaded(String attachmentId, String remotePath) {
    return (update(draftAttachments)..where((t) => t.id.equals(attachmentId)))
        .write(DraftAttachmentsCompanion(
      remotePath: Value(remotePath),
      uploadStatus: const Value('synced'),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
  }

  // ── Cached profiles ───────────────────────────────────────────────────

  Future<CachedProfile?> getProfileById(String id) async {
    final rows =
        await (select(cachedProfiles)..where((t) => t.id.equals(id))).get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<CachedProfile>> getProfiles({String? companyId, String? role}) {
    final query = select(cachedProfiles);
    if (companyId != null) query.where((t) => t.companyId.equals(companyId));
    if (role != null) query.where((t) => t.role.equals(role));
    return query.get();
  }

  Future<int> upsertProfile(CachedProfile profile) =>
      into(cachedProfiles).insertOnConflictUpdate(profile);

  /// Removes all cached content for a project (used on sign-out / reset).
  Future<int> clearProjectContent(String projectId) async {
    final wirRows =
        await (select(wirs)..where((t) => t.projectId.equals(projectId))).get();
    final wirIds = wirRows.map((w) => w.id).toList();
    if (wirIds.isNotEmpty) {
      await (delete(wirSegments)..where((t) => t.wirId.isIn(wirIds))).go();
    }
    await (delete(wirs)..where((t) => t.projectId.equals(projectId))).go();
    await (delete(roads)..where((t) => t.projectId.equals(projectId))).go();
    await (delete(workItems)..where((t) => t.projectId.equals(projectId))).go();
    await (delete(layers)..where((t) => t.projectId.equals(projectId))).go();
    final roadIds = await (select(roads)
          ..where((t) => t.projectId.equals(projectId)))
        .get()
        .then((list) => list.map((r) => r.id).toList());
    if (roadIds.isNotEmpty) {
      await (delete(typicalSections)..where((t) => t.roadId.isIn(roadIds)))
          .go();
    }
    await (delete(boqItems)..where((t) => t.projectId.equals(projectId))).go();
    await (delete(basins)..where((t) => t.projectId.equals(projectId))).go();
    return (delete(projects)..where((t) => t.id.equals(projectId))).go();
  }

  // ── Progress ──────────────────────────────────────────────────────────

  /// Approved length and declared length per road in [projectId].
  ///
  /// Reads the cached `wirs` + `wir_segments` in a single reactive query. A
  /// segment counts only when its WIR is DECIDED, not deleted, targets a road
  /// and its outcome code is A/B. Segments superseded by a later decided WIR
  /// covering the same location are skipped, mirroring the server's
  /// `v_effective_approved_segments` view.
  Stream<List<RoadProgress>> watchRoadProgress(String projectId) {
    final query = select(roads).join([
      leftOuterJoin(
        wirs,
        wirs.roadId.equalsExp(roads.id) &
            wirs.targetType.equals('ROAD_SEGMENT'),
      ),
      leftOuterJoin(wirSegments, wirSegments.wirId.equalsExp(wirs.id)),
    ])
      ..where(
          roads.projectId.equals(projectId) & roads.isDeleted.equals(false));

    return query.watch().map(_mapRoadProgress);
  }

  List<RoadProgress> _mapRoadProgress(List<TypedResult> rows) {
    final roadById = <String, Road>{};
    final wirById = <String, Wir>{};
    final segmentById = <String, WirSegment>{};
    for (final row in rows) {
      final road = row.readTable(roads);
      roadById[road.id] = road;
      final wir = row.readTableOrNull(wirs);
      if (wir != null) wirById[wir.id] = wir;
      final segment = row.readTableOrNull(wirSegments);
      if (segment != null) segmentById[segment.id] = segment;
    }

    final approvedByRoad = <String, double>{};
    for (final entry in _effectiveApprovedSegments(
      wirById.values,
      segmentById.values,
    )) {
      final roadId = entry.wir.roadId;
      if (roadId == null) continue;
      final length = entry.segment.toM - entry.segment.fromM;
      if (length <= 0) continue;
      approvedByRoad[roadId] = (approvedByRoad[roadId] ?? 0.0) + length;
    }

    final result = <RoadProgress>[];
    for (final road in roadById.values) {
      final approved = approvedByRoad[road.id] ?? 0.0;
      final declared = road.declaredLengthM;
      final rawPct = declared > 0 ? approved / declared * 100 : 0.0;
      result.add(RoadProgress(
        roadId: road.id,
        approvedLengthM: approved,
        declaredLengthM: declared,
        progressPct: rawPct > 100 ? 100.0 : rawPct,
        isException: declared > 0 && approved > declared,
      ));
    }
    result.sort((a, b) => a.roadId.compareTo(b.roadId));
    return result;
  }

  /// Approved quantity per work item/layer on [roadId].
  ///
  /// Quantities follow the server item view: length (m), area (m² = length ×
  /// width) or volume (m³ = length × width × thickness). Width/thickness are
  /// resolved from the WIR override, then the matching typical section, then
  /// the layer default, exactly like `v_effective_approved_segments`.
  Stream<List<ItemProgress>> watchItemProgress(String roadId) {
    final query = select(wirs).join([
      leftOuterJoin(wirSegments, wirSegments.wirId.equalsExp(wirs.id)),
      leftOuterJoin(layers, layers.id.equalsExp(wirs.layerId)),
      leftOuterJoin(workItems, workItems.id.equalsExp(layers.workItemId)),
      leftOuterJoin(
        typicalSections,
        typicalSections.roadId.equalsExp(wirs.roadId) &
            typicalSections.layerId.equalsExp(wirs.layerId) &
            typicalSections.element.equalsExp(wirs.element) &
            typicalSections.isActive.equals(true),
      ),
    ])
      ..where(wirs.roadId.equals(roadId));

    return query.watch().map(_mapItemProgress);
  }

  List<ItemProgress> _mapItemProgress(List<TypedResult> rows) {
    final wirById = <String, Wir>{};
    final layerById = <String, Layer>{};
    final workItemById = <String, WorkItem>{};
    final segmentById = <String, WirSegment>{};
    final typicalByKey = <String, TypicalSection>{};
    for (final row in rows) {
      final wir = row.readTable(wirs);
      wirById[wir.id] = wir;
      final segment = row.readTableOrNull(wirSegments);
      if (segment != null) segmentById[segment.id] = segment;
      final layer = row.readTableOrNull(layers);
      if (layer != null) layerById[layer.id] = layer;
      final workItem = row.readTableOrNull(workItems);
      if (workItem != null) workItemById[workItem.id] = workItem;
      final typical = row.readTableOrNull(typicalSections);
      if (typical != null) {
        final key =
            _typicalKey(typical.roadId, typical.layerId, typical.element);
        typicalByKey.putIfAbsent(key, () => typical);
      }
    }

    final totals =
        <String, ({WorkItem workItem, Layer layer, double quantity})>{};
    for (final entry in _effectiveApprovedSegments(
      wirById.values,
      segmentById.values,
    )) {
      final wir = entry.wir;
      final layerId = wir.layerId;
      if (layerId == null) continue;
      final layer = layerById[layerId];
      if (layer == null) continue;
      final workItem = workItemById[layer.workItemId];
      if (workItem == null) continue;

      final length = entry.segment.toM - entry.segment.fromM;
      if (length <= 0) continue;

      final typical =
          typicalByKey[_typicalKey(wir.roadId ?? '', layerId, wir.element)];
      final width = wir.widthM ?? typical?.widthM ?? layer.defaultWidthM ?? 0.0;
      final thickness = wir.layerDepthM ??
          typical?.thicknessM ??
          layer.defaultThicknessM ??
          0.0;
      final quantity = _approvedQuantity(
        basis: workItem.quantityBasis,
        lengthM: length,
        widthM: width,
        thicknessM: thickness,
      );
      if (quantity <= 0) continue;

      final key = '${workItem.id}|$layerId';
      final previous = totals[key];
      totals[key] = (
        workItem: workItem,
        layer: layer,
        quantity: (previous?.quantity ?? 0.0) + quantity,
      );
    }

    final entries = totals.values.toList()
      ..sort((a, b) {
        final bySort = a.workItem.sortOrder.compareTo(b.workItem.sortOrder);
        if (bySort != 0) return bySort;
        final bySequence = a.layer.sequenceNo.compareTo(b.layer.sequenceNo);
        if (bySequence != 0) return bySequence;
        return a.layer.nameAr.compareTo(b.layer.nameAr);
      });

    return [
      for (final entry in entries)
        ItemProgress(
          workItemId: entry.workItem.id,
          workItemCode: entry.workItem.code,
          workItemName: entry.workItem.nameAr,
          layerId: entry.layer.id,
          layerCode: entry.layer.code,
          layerName: entry.layer.nameAr,
          unit: entry.workItem.unit,
          quantityBasis: entry.workItem.quantityBasis,
          approvedQuantity: entry.quantity,
        ),
    ];
  }

  /// Segments that count toward progress: decided, non-deleted road WIRs with
  /// an A/B outcome that is not superseded by a later decided WIR.
  List<({Wir wir, WirSegment segment})> _effectiveApprovedSegments(
    Iterable<Wir> allWirs,
    Iterable<WirSegment> allSegments,
  ) {
    final wirById = {for (final wir in allWirs) wir.id: wir};
    final segmentsByWir = <String, List<WirSegment>>{};
    for (final segment in allSegments) {
      segmentsByWir
          .putIfAbsent(segment.wirId, () => <WirSegment>[])
          .add(segment);
    }

    bool countsAsProgress(String code) => code == 'A' || code == 'B';

    final superseding = <String, List<WirSegment>>{};
    for (final wir in wirById.values) {
      final baseId = wir.supersedesWirId;
      if (baseId == null) continue;
      if (wir.status != 'DECIDED' || wir.isDeleted) continue;
      final approved = (segmentsByWir[wir.id] ?? const <WirSegment>[])
          .where((segment) => countsAsProgress(segment.outcomeCode));
      superseding.putIfAbsent(baseId, () => <WirSegment>[]).addAll(approved);
    }

    final result = <({Wir wir, WirSegment segment})>[];
    for (final segment in allSegments) {
      final wir = wirById[segment.wirId];
      if (wir == null) continue;
      if (wir.status != 'DECIDED' || wir.isDeleted) continue;
      if (wir.targetType != 'ROAD_SEGMENT') continue;
      if (!countsAsProgress(segment.outcomeCode)) continue;
      final blockers = superseding[wir.id];
      final blocked = blockers != null &&
          blockers.any((later) =>
              later.fromM < segment.toM && later.toM > segment.fromM);
      if (blocked) continue;
      result.add((wir: wir, segment: segment));
    }
    return result;
  }

  static String _typicalKey(
    String roadId,
    String layerId,
    String element,
  ) =>
      '$roadId|$layerId|$element';

  static double _approvedQuantity({
    required String basis,
    required double lengthM,
    required double widthM,
    required double thicknessM,
  }) {
    return switch (basis.toUpperCase()) {
      'LENGTH' => lengthM,
      'AREA' => lengthM * widthM,
      'VOLUME' => lengthM * widthM * thicknessM,
      'COUNT' => 1.0,
      _ => 0.0,
    };
  }

  // ── Imports ──────────────────────────────────────────────────────────────

  Future<List<ImportBatch>> getImportsForProject(String projectId) {
    final query = select(imports)
      ..where((t) => t.projectId.equals(projectId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    return query.get();
  }

  Stream<List<ImportBatch>> watchImportsForProject(String projectId) {
    final query = select(imports)
      ..where((t) => t.projectId.equals(projectId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    return query.watch();
  }

  Future<int> upsertImportBatch(ImportBatch batch) =>
      into(imports).insertOnConflictUpdate(batch);

  Future<void> deleteImportBatch(String id) =>
      (delete(imports)..where((t) => t.id.equals(id))).go();

  // ── Geometry Features ────────────────────────────────────────────────────

  Future<List<GeometryFeature>> getGeometryFeaturesForProject(
    String projectId, {
    String? roadId,
  }) {
    final query = select(geometryFeatures)
      ..where((t) => t.projectId.equals(projectId));
    if (roadId != null) {
      query.where((t) => t.roadId.equals(roadId));
    }
    return query.get();
  }

  Stream<List<GeometryFeature>> watchGeometryFeaturesForProject(
    String projectId, {
    String? roadId,
  }) {
    final query = select(geometryFeatures)
      ..where((t) => t.projectId.equals(projectId));
    if (roadId != null) {
      query.where((t) => t.roadId.equals(roadId));
    }
    return query.watch();
  }

  Future<int> upsertGeometryFeature(GeometryFeature feature) =>
      into(geometryFeatures).insertOnConflictUpdate(feature);

  Future<void> deleteGeometryFeature(String id) =>
      (delete(geometryFeatures)..where((t) => t.id.equals(id))).go();

  Future<void> deleteGeometryFeaturesForImport(String importId) =>
      (delete(geometryFeatures)..where((t) => t.sourceFileId.equals(importId))).go();

  // ── Import Conflicts ─────────────────────────────────────────────────────

  Future<List<ImportConflict>> getImportConflicts(String importId) {
    final query = select(importConflicts)
      ..where((t) => t.importId.equals(importId))
      ..orderBy([(t) => OrderingTerm.asc(t.rowNo)]);
    return query.get();
  }

  Stream<List<ImportConflict>> watchImportConflicts(String importId) {
    final query = select(importConflicts)
      ..where((t) => t.importId.equals(importId))
      ..orderBy([(t) => OrderingTerm.asc(t.rowNo)]);
    return query.watch();
  }

  Future<int> upsertImportConflict(ImportConflict conflict) =>
      into(importConflicts).insertOnConflictUpdate(conflict);

  Future<void> markConflictResolved(String conflictId) =>
      (update(importConflicts)
            ..where((t) => t.id.equals(conflictId)))
          .write(ImportConflictsCompanion(resolved: const Value(true)));
}

/// Approved progress for one cached road, derived from decided WIR segments.
class RoadProgress {
  const RoadProgress({
    required this.roadId,
    required this.approvedLengthM,
    required this.declaredLengthM,
    required this.progressPct,
    required this.isException,
  });

  final String roadId;

  /// Sum of effective approved segment lengths (m).
  final double approvedLengthM;

  /// Design length from the cached road row (m).
  final double declaredLengthM;

  /// Approved/declared percentage, clamped to 100 for display.
  final double progressPct;

  /// True when approved length exceeds the declared design length.
  final bool isException;
}

/// Approved quantity for one work item/layer on a road.
class ItemProgress {
  const ItemProgress({
    required this.workItemId,
    required this.workItemCode,
    required this.workItemName,
    required this.layerId,
    required this.layerCode,
    required this.layerName,
    required this.unit,
    required this.quantityBasis,
    required this.approvedQuantity,
  });

  final String workItemId;
  final String workItemCode;
  final String workItemName;
  final String layerId;
  final String layerCode;
  final String layerName;
  final String unit;
  final String quantityBasis;

  /// Sum of effective approved quantities in [unit].
  final double approvedQuantity;
}
