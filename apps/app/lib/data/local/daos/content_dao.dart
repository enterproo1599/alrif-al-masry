import 'package:drift/drift.dart';

part of 'app_database.dart';

/// DAO for cached server content used by the offline UI.
///
/// Mirrors Projects, Roads, Wirs, WirSegments, SyncCursors,
/// DraftAttachments and CachedProfiles from the Supabase schema.
@DriftAccessor(tables: [
  Projects,
  Roads,
  Wirs,
  WirSegments,
  SyncCursors,
  DraftAttachments,
  CachedProfiles,
])
class ContentDao extends DatabaseAccessor<_$AppDatabase> with _$ContentDaoMixin {
  ContentDao(super.db);

  // ── Projects ──────────────────────────────────────────────────────────

  Future<List<Project>> getProjects({bool activeOnly = true}) {
    final query = select(projects);
    if (activeOnly) query.where(projects.isActive.equals(true));
    return query.get();
  }

  Stream<List<Project>> watchProjects({bool activeOnly = true}) {
    final query = select(projects);
    if (activeOnly) query.where(projects.isActive.equals(true));
    return query.watch();
  }

  Future<Project?> getProjectById(String id) =>
      (select(projects)..where(projects.id.equals(id))).get().then((List<ProjectData> rows) {
        return rows.isEmpty ? null : rows.first;
      });

  Future<int> upsertProject(Project project) => into(projects).insertOnConflictUpdate(project);

  Future<List<Road>> getRoadsForProject(String projectId, {bool includeDeleted = false}) {
    final query = select(roads)..where(roads.projectId.equals(projectId));
    if (!includeDeleted) query.where(roads.isDeleted.equals(false));
    return query.get();
  }

  Future<int> upsertRoad(Road road) => into(roads).insertOnConflictUpdate(road);

  // ── Wirs ──────────────────────────────────────────────────────────────

  Future<List<Wir>> getWirsForRoad(String roadId, {bool includeDeleted = false}) {
    final query = select(wirs)..where(wirs.roadId.equals(roadId));
    if (!includeDeleted) query.where(wirs.isDeleted.equals(false));
    return query.get();
  }

  Stream<List<Wir>> watchWirsForRoad(String roadId, {bool includeDeleted = false}) {
    final query = select(wirs)..where(wirs.roadId.equals(roadId));
    if (!includeDeleted) query.where(wirs.isDeleted.equals(false));
    return query.watch();
  }

  Future<int> upsertWir(Wir wir) => into(wirs).insertOnConflictUpdate(wir);

  Future<List<WirSegment>> getWirSegments(String wirId) =>
      (select(wirSegments)
            ..where(wirSegments.wirId.equals(wirId)))
          .get();

  Future<int> upsertWirSegment(WirSegment segment) =>
      into(wirSegments).insertOnConflictUpdate(segment);

  // ── Sync cursors ──────────────────────────────────────────────────────

  Future<SyncCursor?> getSyncCursor(String profileId, String projectId) =>
      (select(syncCursors)
            ..where(
              syncCursors.profileId.equals(profileId) &
              syncCursors.projectId.equals(projectId),
            ))
          .get()
          .then((List<SyncCursorData> rows) => rows.isEmpty ? null : rows.first);

  Future<int> upsertSyncCursor(SyncCursor cursor) =>
      into(syncCursors).insertOnConflictUpdate(cursor);

  Future<int> advanceSyncCursor(
    String profileId,
    String projectId, {
    required int lastSeq,
  }) {
    return (update(syncCursors)
          ..where(
            syncCursors.profileId.equals(profileId) &
            syncCursors.projectId.equals(projectId),
          ))
        .write(SyncCursor(
          profileId: profileId,
          projectId: projectId,
          lastSeq: lastSeq,
          updatedAt: DateTime.now().toUtc(),
        ));
  }

  // ── Draft attachments ─────────────────────────────────────────────────

  Future<List<DraftAttachment>> getDraftAttachments({String? wirId}) {
    final query = select(draftAttachments);
    if (wirId != null) query.where(draftAttachments.wirId.equals(wirId));
    return query.get();
  }

  Future<int> upsertDraftAttachment(DraftAttachment attachment) =>
      into(draftAttachments).insertOnConflictUpdate(attachment);

  Future<int> markDraftUploaded(String attachmentId, String remotePath) {
    return (update(draftAttachments)..where(draftAttachments.id.equals(attachmentId)))
        .write(draftAttachments.recompose(
          remotePath: remotePath,
          uploadStatus: const Constant('synced'),
          updatedAt: DateTime.now().toUtc(),
        ));
  }

  // ── Cached profiles ───────────────────────────────────────────────────

  Future<CachedProfile?> getProfileById(String id) =>
      (select(cachedProfiles)..where(cachedProfiles.id.equals(id))).get().then((List<CachedProfileData> rows) {
        return rows.isEmpty ? null : rows.first;
      });

  Future<List<CachedProfile>> getProfiles({String? companyId, String? role}) {
    final query = select(cachedProfiles);
    if (companyId != null) query.where(cachedProfiles.companyId.equals(companyId));
    if (role != null) query.where(cachedProfiles.role.equals(role));
    return query.get();
  }

  Future<int> upsertProfile(CachedProfile profile) =>
      into(cachedProfiles).insertOnConflictUpdate(profile);

  /// Removes all cached content for a project (used on sign-out / reset).
  Future<int> clearProjectContent(String projectId) async {
    await (delete(wirSegments)..where(wirSegments.id.in(
      (select(wirs)..where(wirs.projectId.equals(projectId))).map((WirData w) => w.id),
    ))).go();
    await (delete(wirs)..where(wirs.projectId.equals(projectId))).go();
    await (delete(roads)..where(roads.projectId.equals(projectId))).go();
    await (delete(projects)..where(projects.id.equals(projectId))).go();
    return 1;
  }
}
