import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/features/projects/projects_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps real asynchronous work (Drift streams) and then renders the result.
///
/// Drift resolves its first query through the real event loop; the widget test
/// fake clock does not advance that loop, so without [WidgetTester.runAsync]
/// the UI can stay on the loading spinner forever.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
  await tester.pumpAndSettle();
}

Future<void> _pump(WidgetTester tester, AppDatabase? database) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: ProjectsScreen(database: database),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _seed(AppDatabase db) async {
  await db.batch((batch) {
    batch.insertAll(db.projects, [
      ProjectsCompanion.insert(
        id: 'p1',
        code: const Value('P1'),
        nameAr: const Value('مشروع الريف الأول'),
        declaredLengthM: const Value(1200),
      ),
      ProjectsCompanion.insert(
        id: 'p2',
        code: const Value('P2'),
        nameAr: const Value('مشروع الريف الثاني'),
        declaredLengthM: const Value(500),
      ),
      ProjectsCompanion.insert(
        id: 'p3',
        code: const Value('P3'),
        nameAr: const Value('مشروع مغلق'),
        isActive: const Value(false),
      ),
    ]);
    batch.insertAll(db.roads, [
      RoadsCompanion.insert(
        id: 'r1',
        projectId: 'p1',
        axisCode: const Value('R1'),
        nameAr: const Value('طريق المزرعة'),
        declaredLengthM: const Value(600),
      ),
      RoadsCompanion.insert(
        id: 'r2',
        projectId: 'p1',
        axisCode: const Value('R2'),
        nameAr: const Value('طريق محذوف'),
        isDeleted: const Value(true),
      ),
      RoadsCompanion.insert(
        id: 'r3',
        projectId: 'p2',
        axisCode: const Value('R3'),
        nameAr: const Value('طريق الكوبري'),
        declaredLengthM: const Value(500),
      ),
      RoadsCompanion.insert(
        id: 'r4',
        projectId: 'p1',
        axisCode: const Value('R4'),
        nameAr: const Value('طريق بدون محاضر'),
      ),
    ]);
    batch.insertAll(db.wirs, [
      WirsCompanion.insert(
        id: 'w1',
        reqNo: const Value('P1-C1-0001'),
        projectId: 'p1',
        roadId: const Value('r1'),
        status: const Value('SUBMITTED'),
        fromStationM: const Value(0.0),
        toStationM: const Value(100.0),
      ),
      WirsCompanion.insert(
        id: 'w2',
        reqNo: const Value('P1-C1-0002'),
        projectId: 'p1',
        roadId: const Value('r1'),
        status: const Value('DECIDED'),
        overallStatus: const Value('PARTIALLY_APPROVED'),
        fromStationM: const Value(100.0),
        toStationM: const Value(200.0),
        attemptNo: const Value(2),
      ),
      WirsCompanion.insert(
        id: 'w3',
        reqNo: const Value('P1-C1-0003'),
        projectId: 'p1',
        roadId: const Value('r1'),
        isDeleted: const Value(true),
      ),
    ]);
  });
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting();
    await _seed(db);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('lists only active cached projects, right-to-left',
      (tester) async {
    await _pump(tester, db);

    expect(find.text('مشروع الريف الأول'), findsOneWidget);
    expect(find.text('مشروع الريف الثاني'), findsOneWidget);
    expect(find.text('مشروع مغلق'), findsNothing);
    expect(find.textContaining('EPSG:32636'), findsNWidgets(2));

    final context = tester.element(find.text('مشروع الريف الأول'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows an empty state when the cache has no projects',
      (tester) async {
    final empty = AppDatabase.forTesting();
    addTearDown(empty.close);
    await _pump(tester, empty);

    expect(find.text('لا توجد مشروعات محفوظة'), findsOneWidget);
    expect(find.textContaining('أول مزامنة'), findsOneWidget);
  });

  testWidgets('explains when the local database is unavailable',
      (tester) async {
    await _pump(tester, null);

    expect(find.text('التخزين المحلي غير متاح'), findsOneWidget);
    expect(find.text('المشروعات والطرق'), findsOneWidget);
  });

  testWidgets('opens a project and lists its active roads with WIR counts',
      (tester) async {
    await _pump(tester, db);

    await tester.tap(find.text('مشروع الريف الأول'));
    await _settle(tester);

    expect(find.text('طريق المزرعة'), findsOneWidget);
    expect(find.text('طريق محذوف'), findsNothing);
    expect(find.text('2'), findsOneWidget, reason: 'two active WIRs on R1');
  });

  testWidgets('opens a road and shows its cached WIR headers', (tester) async {
    await _pump(tester, db);
    await tester.tap(find.text('مشروع الريف الأول'));
    await _settle(tester);

    await tester.tap(find.text('طريق المزرعة'));
    await _settle(tester);

    expect(find.text('محاضر: طريق المزرعة'), findsOneWidget);
    expect(find.text('P1-C1-0001'), findsOneWidget);
    expect(find.text('P1-C1-0002'), findsOneWidget);
    expect(find.text('P1-C1-0003'), findsNothing);
    expect(find.text('مُقدَّم'), findsOneWidget);
    expect(find.text('تم القرار'), findsOneWidget);
    expect(find.textContaining('معتمد جزئيًا'), findsOneWidget);
    expect(find.textContaining('محاولة 2'), findsOneWidget);
    expect(find.textContaining('من 100 إلى 200'), findsOneWidget);
  });

  testWidgets('a road with no WIRs shows the empty WIR state', (tester) async {
    await _pump(tester, db);
    await tester.tap(find.text('مشروع الريف الأول'));
    await _settle(tester);
    await tester.tap(find.text('طريق بدون محاضر'));
    await _settle(tester);

    expect(find.text('لا توجد محاضر عمل'), findsOneWidget);
  });
}
