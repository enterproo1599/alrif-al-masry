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

  test('watchRoadProgress sums only effective A/B segment lengths', () async {
    final road = (await db.contentDao.getRoadsForProject('p1'))
        .firstWhere((r) => r.id == 'r1');
    await db.contentDao.upsertRoad(road.copyWith(declaredLengthM: 100));

    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'prog-w1',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
          overallStatus: const Value('PARTIALLY_APPROVED'),
        ));
    await db.batch((batch) {
      batch.insertAll(db.wirSegments, [
        WirSegmentsCompanion.insert(
          id: 'prog-s1',
          wirId: 'prog-w1',
          fromM: const Value(0.0),
          toM: const Value(20.0),
          outcomeCode: const Value('A'),
        ),
        WirSegmentsCompanion.insert(
          id: 'prog-s2',
          wirId: 'prog-w1',
          fromM: const Value(20.0),
          toM: const Value(35.0),
          outcomeCode: const Value('B'),
        ),
        WirSegmentsCompanion.insert(
          id: 'prog-s3',
          wirId: 'prog-w1',
          fromM: const Value(35.0),
          toM: const Value(50.0),
          outcomeCode: const Value('C'),
        ),
        WirSegmentsCompanion.insert(
          id: 'prog-s4',
          wirId: 'prog-w1',
          fromM: const Value(50.0),
          toM: const Value(60.0),
          outcomeCode: const Value('D'),
        ),
      ]);
    });

    // A soft-deleted decided WIR must not contribute.
    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'prog-w-deleted',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
          isDeleted: const Value(true),
        ));
    await db.into(db.wirSegments).insert(WirSegmentsCompanion.insert(
          id: 'prog-s-deleted',
          wirId: 'prog-w-deleted',
          fromM: const Value(0.0),
          toM: const Value(100.0),
          outcomeCode: const Value('A'),
        ));

    final progress = await db.contentDao.watchRoadProgress('p1').first;
    final r1 = progress.firstWhere((p) => p.roadId == 'r1');
    expect(r1.approvedLengthM, 35, reason: '20 + 15 approved, C/D excluded');
    expect(r1.declaredLengthM, 100);
    expect(r1.progressPct, 35);
    expect(r1.isException, isFalse);
    expect(progress.any((p) => p.roadId == 'r2'), isFalse,
        reason: 'soft-deleted roads are excluded');
  });

  test('watchRoadProgress ignores segments superseded by a later WIR',
      () async {
    final road = (await db.contentDao.getRoadsForProject('p1'))
        .firstWhere((r) => r.id == 'r1');
    await db.contentDao.upsertRoad(road.copyWith(declaredLengthM: 100));

    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'sup-base',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
        ));
    await db.into(db.wirs).insert(WirsCompanion.insert(
          id: 'sup-later',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
          supersedesWirId: const Value('sup-base'),
          attemptNo: const Value(2),
        ));
    await db.batch((batch) {
      batch.insertAll(db.wirSegments, [
        WirSegmentsCompanion.insert(
          id: 'sup-s-base',
          wirId: 'sup-base',
          fromM: const Value(0.0),
          toM: const Value(20.0),
          outcomeCode: const Value('A'),
        ),
        WirSegmentsCompanion.insert(
          id: 'sup-s-later',
          wirId: 'sup-later',
          fromM: const Value(0.0),
          toM: const Value(20.0),
          outcomeCode: const Value('A'),
        ),
      ]);
    });

    final progress = await db.contentDao.watchRoadProgress('p1').first;
    final r1 = progress.firstWhere((p) => p.roadId == 'r1');
    expect(r1.approvedLengthM, 20,
        reason: 'the superseding segment replaces the base segment');
  });

  test('watchItemProgress derives approved length, area and volume', () async {
    await db.batch((batch) {
      batch.insertAll(db.workItems, [
        WorkItemsCompanion.insert(
          id: 'ip-wi-length',
          projectId: 'p1',
          code: const Value('FARMA'),
          nameAr: const Value('فرمة'),
          unit: const Value('m'),
          quantityBasis: const Value('LENGTH'),
          sortOrder: const Value(1),
        ),
        WorkItemsCompanion.insert(
          id: 'ip-wi-area',
          projectId: 'p1',
          code: const Value('AREA'),
          nameAr: const Value('مساحة'),
          unit: const Value('m2'),
          quantityBasis: const Value('AREA'),
          sortOrder: const Value(2),
        ),
        WorkItemsCompanion.insert(
          id: 'ip-wi-volume',
          projectId: 'p1',
          code: const Value('HAFR'),
          nameAr: const Value('حفر'),
          unit: const Value('m3'),
          quantityBasis: const Value('VOLUME'),
          sortOrder: const Value(3),
        ),
      ]);
      batch.insertAll(db.layers, [
        LayersCompanion.insert(
          id: 'ip-lay-length',
          projectId: 'p1',
          workItemId: 'ip-wi-length',
          code: const Value('L1'),
          nameAr: const Value('طبقة الطول'),
          sequenceNo: const Value(1),
        ),
        LayersCompanion.insert(
          id: 'ip-lay-area',
          projectId: 'p1',
          workItemId: 'ip-wi-area',
          code: const Value('L2'),
          nameAr: const Value('طبقة المساحة'),
          sequenceNo: const Value(1),
          defaultWidthM: const Value(4.0),
        ),
        LayersCompanion.insert(
          id: 'ip-lay-volume',
          projectId: 'p1',
          workItemId: 'ip-wi-volume',
          code: const Value('L3'),
          nameAr: const Value('طبقة الحجم'),
          sequenceNo: const Value(1),
          defaultWidthM: const Value(4.0),
          defaultThicknessM: const Value(0.5),
        ),
      ]);
    });

    await db.batch((batch) {
      batch.insertAll(db.wirs, [
        WirsCompanion.insert(
          id: 'ip-w-length',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
          layerId: const Value('ip-lay-length'),
        ),
        WirsCompanion.insert(
          id: 'ip-w-area',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
          layerId: const Value('ip-lay-area'),
        ),
        WirsCompanion.insert(
          id: 'ip-w-volume',
          projectId: 'p1',
          roadId: const Value('r1'),
          status: const Value('DECIDED'),
          layerId: const Value('ip-lay-volume'),
          widthM: const Value(5.0),
          layerDepthM: const Value(0.3),
        ),
      ]);
      batch.insertAll(db.wirSegments, [
        WirSegmentsCompanion.insert(
          id: 'ip-s-len-a',
          wirId: 'ip-w-length',
          fromM: const Value(0.0),
          toM: const Value(30.0),
          outcomeCode: const Value('A'),
        ),
        WirSegmentsCompanion.insert(
          id: 'ip-s-len-b',
          wirId: 'ip-w-length',
          fromM: const Value(30.0),
          toM: const Value(40.0),
          outcomeCode: const Value('B'),
        ),
        WirSegmentsCompanion.insert(
          id: 'ip-s-len-c',
          wirId: 'ip-w-length',
          fromM: const Value(40.0),
          toM: const Value(50.0),
          outcomeCode: const Value('C'),
        ),
        WirSegmentsCompanion.insert(
          id: 'ip-s-area',
          wirId: 'ip-w-area',
          fromM: const Value(0.0),
          toM: const Value(10.0),
          outcomeCode: const Value('A'),
        ),
        WirSegmentsCompanion.insert(
          id: 'ip-s-vol-a',
          wirId: 'ip-w-volume',
          fromM: const Value(0.0),
          toM: const Value(20.0),
          outcomeCode: const Value('A'),
        ),
        WirSegmentsCompanion.insert(
          id: 'ip-s-vol-d',
          wirId: 'ip-w-volume',
          fromM: const Value(20.0),
          toM: const Value(30.0),
          outcomeCode: const Value('D'),
        ),
      ]);
    });

    final items = await db.contentDao.watchItemProgress('r1').first;
    expect(items.map((i) => i.workItemId).toList(),
        ['ip-wi-length', 'ip-wi-area', 'ip-wi-volume']);

    final length = items.firstWhere((i) => i.workItemId == 'ip-wi-length');
    expect(length.approvedQuantity, 40, reason: '30 + 10, C excluded');
    expect(length.unit, 'm');
    expect(length.layerName, 'طبقة الطول');

    final area = items.firstWhere((i) => i.workItemId == 'ip-wi-area');
    expect(area.approvedQuantity, 40, reason: '10 m x 4 m layer width');

    final volume = items.firstWhere((i) => i.workItemId == 'ip-wi-volume');
    expect(volume.approvedQuantity, closeTo(30, 1e-9),
        reason: '20 m x 5 m x 0.3 m, D excluded');
  });

  test('watchItemProgress is empty without decided approved segments',
      () async {
    final items = await db.contentDao.watchItemProgress('r1').first;
    expect(items, isEmpty);
  });
}
