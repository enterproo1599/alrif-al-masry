import 'package:alrif_app/data/local/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

/// Exercises the Drift content cache against a real in-memory SQLite database:
/// project/road/WIR reads, soft-delete filtering, per-project cleanup, sync
/// cursors, draft uploads and cached profiles.
void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting();

    await db.into(db.projects).insert(ProjectsCompanion.insert(
          id: 'p1',
          code: const Value('P1'),
          nameAr: const Value('مشروع الريف'),
        ));
    await db.into(db.projects).insert(ProjectsCompanion.insert(
          id: 'p2',
          code: const Value('P2'),
          nameAr: const Value('مشروع ثانٍ'),
        ));
    await db.into(db.projects).insert(ProjectsCompanion.insert(
          id: 'p3',
          code: const Value('P3'),
          nameAr: const Value('مشروع مغلق'),
          isActive: const Value(false),
        ));

    await db.into(db.roads).insert(RoadsCompanion.insert(
          id: 'r1',
          projectId: 'p1',
          nameAr: const Value('طريق 1'),
        ));
    await db.into(db.roads).insert(RoadsCompanion.insert(
          id: 'r2',
          projectId: 'p1',
          nameAr: const Value('طريق محذوف'),
          isDeleted: const Value(true),
        ));
    await db.into(db.roads).insert(RoadsCompanion.insert(
          id: 'r3',
          projectId: 'p2',
          nameAr: const Value('طريق 2'),
        ));

    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'w1',
          reqNo: const Value('P1-C1-0001'),
          projectId: 'p1',
          roadId: const Value('r1'),
        ));
    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'w2',
          reqNo: const Value('P1-C1-0002'),
          projectId: 'p1',
          roadId: const Value('r2'),
        ));
    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'w3',
          reqNo: const Value('P2-C1-0001'),
          projectId: 'p2',
          roadId: const Value('r3'),
        ));
    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'w4',
          reqNo: const Value('P1-C1-0003'),
          projectId: 'p1',
          roadId: const Value('r1'),
          isDeleted: const Value(true),
        ));

    await db.into(db.wirSegments).insert(WirSegmentsCompanion.insert(
          id: 's1',
          wirId: 'w1',
          fromM: const Value(0.0),
          toM: const Value(20.0),
          outcomeCode: const Value('A'),
        ));
    await db.into(db.wirSegments).insert(WirSegmentsCompanion.insert(
          id: 's2',
          wirId: 'w2',
          fromM: const Value(20.0),
          toM: const Value(40.0),
          outcomeCode: const Value('B'),
        ));
    await db.into(db.wirSegments).insert(WirSegmentsCompanion.insert(
          id: 's3',
          wirId: 'w3',
          fromM: const Value(0.0),
          toM: const Value(100.0),
          outcomeCode: const Value('A'),
        ));

    await db.into(db.draftAttachments).insert(DraftAttachmentsCompanion.insert(
          id: 'd1',
          wirId: const Value('w1'),
          projectId: const Value('p1'),
          kind: const Value('PHOTO'),
          localPath: const Value('/tmp/photo.jpg'),
        ));

    await db.into(db.syncCursors).insert(SyncCursorsCompanion.insert(
          profileId: 'u1',
          projectId: 'p1',
        ));

    await db.into(db.cachedProfiles).insert(CachedProfilesCompanion.insert(
          id: 'u1',
          fullName: const Value('م. أحمد'),
          companyId: const Value('c1'),
          companyName: const Value('شركة النيل'),
          role: const Value('site_engineer'),
          isActive: const Value(true),
        ));
    await db.into(db.cachedProfiles).insert(CachedProfilesCompanion.insert(
          id: 'u2',
          fullName: const Value('م. سارة'),
          companyId: const Value('c2'),
          role: const Value('supervisor'),
          isActive: const Value(true),
        ));
  });

  tearDown(() async {
    await db.close();
  });

  test('getProjects hides inactive projects by default', () async {
    final active = await db.contentDao.getProjects();
    expect(active.map((p) => p.id).toSet(), {'p1', 'p2'});

    final all = await db.contentDao.getProjects(activeOnly: false);
    expect(all.map((p) => p.id).toSet(), {'p1', 'p2', 'p3'});
  });

  test('roads and WIRs exclude soft-deleted rows unless asked', () async {
    expect(
      (await db.contentDao.getRoadsForProject('p1')).map((r) => r.id).toList(),
      ['r1'],
    );
    expect(
      (await db.contentDao.getRoadsForProject('p1', includeDeleted: true))
          .map((r) => r.id)
          .toSet(),
      {'r1', 'r2'},
    );

    expect(
      (await db.contentDao.getWirsForRoad('r1')).map((w) => w.id).toList(),
      ['w1'],
    );
    expect(
      (await db.contentDao.getWirsForRoad('r1', includeDeleted: true))
          .map((w) => w.id)
          .toSet(),
      {'w1', 'w4'},
    );
    // w2 is still visible by its own flag; the road being soft-deleted is a
    // road-level concern handled by getRoadsForProject.
    expect(
      (await db.contentDao.getWirsForRoad('r2')).map((w) => w.id).toList(),
      ['w2'],
    );

    final segments = await db.contentDao.getWirSegments('w1');
    expect(segments.single.outcomeCode, 'A');
    expect(segments.single.fromM, 0);
    expect(segments.single.toM, 20);
  });

  test('upsertProject updates an existing cached row', () async {
    final project = await db.contentDao.getProjectById('p1');
    expect(project, isNotNull);

    await db.contentDao.upsertProject(project!.copyWith(nameAr: 'اسم محدث'));

    expect((await db.contentDao.getProjectById('p1'))!.nameAr, 'اسم محدث');
  });

  test('advanceSyncCursor moves only the matching profile/project cursor',
      () async {
    expect(await db.contentDao.getSyncCursor('u1', 'p1'), isNotNull);
    expect(await db.contentDao.getSyncCursor('u1', 'p2'), isNull);

    await db.contentDao.advanceSyncCursor('u1', 'p1', lastSeq: 42);

    expect((await db.contentDao.getSyncCursor('u1', 'p1'))!.lastSeq, 42);
  });

  test('markDraftUploaded records the remote path and synced status', () async {
    await db.contentDao.markDraftUploaded('d1', 'project/p1/wir/w1/photo.jpg');

    final stored = await (db.select(db.draftAttachments)
          ..where((t) => t.id.equals('d1')))
        .getSingle();
    expect(stored.remotePath, 'project/p1/wir/w1/photo.jpg');
    expect(stored.uploadStatus, 'synced');
    expect(stored.localPath, '/tmp/photo.jpg');

    expect((await db.contentDao.getDraftAttachments(wirId: 'w1')).length, 1);
    expect(await db.contentDao.getDraftAttachments(wirId: 'w2'), isEmpty);
  });

  test('profiles can be filtered by company and role and updated', () async {
    final byCompany = await db.contentDao.getProfiles(companyId: 'c1');
    expect(byCompany.map((p) => p.id).toList(), ['u1']);

    final byRole = await db.contentDao.getProfiles(role: 'supervisor');
    expect(byRole.map((p) => p.id).toList(), ['u2']);

    final combined =
        await db.contentDao.getProfiles(companyId: 'c1', role: 'supervisor');
    expect(combined, isEmpty);

    final u1 = await db.contentDao.getProfileById('u1');
    await db.contentDao.upsertProfile(u1!.copyWith(fullName: 'م. أحمد علي'));

    expect((await db.contentDao.getProfileById('u1'))!.fullName, 'م. أحمد علي');
    expect(
      (await db.contentDao.getProfileById('u1'))!.entityLabel,
      isNull,
      reason: 'entityLabel column must not collide with Drift TableInfo',
    );
  });

  test(
      'watch roads excludes soft-deleted roads and counts active WIRs per road',
      () async {
    final roads = await db.contentDao.watchRoadsForProject('p1').first;
    expect(roads.map((r) => r.id).toList(), ['r1']);

    final counts = await db.contentDao.watchWirCountsForProject('p1').first;
    expect(counts, {'r1': 1, 'r2': 1});

    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'w5',
          reqNo: const Value('P1-C1-0005'),
          projectId: 'p1',
          roadId: const Value('r1'),
        ));

    final updated = await db.contentDao.watchWirCountsForProject('p1').first;
    expect(updated['r1'], 2);
  });

  test('clearProjectContent removes only the requested project tree', () async {
    await db.contentDao.clearProjectContent('p1');

    expect(await db.contentDao.getProjectById('p1'), isNull);
    expect(await db.contentDao.getRoadsForProject('p1'), isEmpty);
    expect(await db.contentDao.getWirsForRoad('r1', includeDeleted: true),
        isEmpty);
    expect(await db.contentDao.getWirSegments('w1'), isEmpty);
    expect(await db.contentDao.getDraftAttachments(), isEmpty);
    expect(await db.contentDao.getSyncCursor('u1', 'p1'), isNull);
    expect(await db.contentDao.getProfileById('u1'), isNotNull,
        reason: 'cached profiles are global, not project-scoped');

    // The unrelated project is untouched.
    expect(await db.contentDao.getProjectById('p2'), isNotNull);
    expect((await db.contentDao.getRoadsForProject('p2')).single.id, 'r3');
    expect((await db.contentDao.getWirsForRoad('r3')).single.id, 'w3');
    expect((await db.contentDao.getWirSegments('w3')).single.id, 's3');
  });
}
