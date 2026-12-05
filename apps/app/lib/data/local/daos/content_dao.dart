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
}
