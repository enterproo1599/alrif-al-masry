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

Future<void> _pump(WidgetTester tester, AppDatabase database) async {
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
        nameAr: const Value('مشروع التقدم'),
        declaredLengthM: const Value(1000.0),
      ),
    ]);
    batch.insertAll(db.roads, [
      RoadsCompanion.insert(
        id: 'r1',
        projectId: 'p1',
        axisCode: const Value('PR1'),
        nameAr: const Value('طريق التقدم'),
        declaredLengthM: const Value(100.0),
      ),
      RoadsCompanion.insert(
        id: 'r2',
        projectId: 'p1',
        axisCode: const Value('PR2'),
        nameAr: const Value('طريق بلا اعتماد'),
        declaredLengthM: const Value(50.0),
      ),
    ]);
    batch.insertAll(db.workItems, [
      WorkItemsCompanion.insert(
        id: 'wi-length',
        projectId: 'p1',
        code: const Value('FARMA'),
        nameAr: const Value('فرمة'),
        unit: const Value('m'),
        quantityBasis: const Value('LENGTH'),
        sortOrder: const Value(1),
      ),
      WorkItemsCompanion.insert(
        id: 'wi-volume',
        projectId: 'p1',
        code: const Value('BASE1'),
        nameAr: const Value('الطبقة الأولى'),
        unit: const Value('m3'),
        quantityBasis: const Value('VOLUME'),
        sortOrder: const Value(2),
      ),
    ]);
    batch.insertAll(db.layers, [
      LayersCompanion.insert(
        id: 'l1',
        projectId: 'p1',
        workItemId: 'wi-length',
        code: const Value('L-F'),
        nameAr: const Value('طبقة الفرمة'),
        sequenceNo: const Value(1),
      ),
      LayersCompanion.insert(
        id: 'l2',
        projectId: 'p1',
        workItemId: 'wi-volume',
        code: const Value('L-B'),
        nameAr: const Value('طبقة الأساس'),
        sequenceNo: const Value(1),
        defaultWidthM: const Value(4.0),
        defaultThicknessM: const Value(0.25),
      ),
    ]);
    batch.insertAll(db.wirs, [
      WirsCompanion.insert(
        id: 'w1',
        projectId: 'p1',
        roadId: const Value('r1'),
        layerId: const Value('l1'),
        status: const Value('DECIDED'),
        overallStatus: const Value('PARTIALLY_APPROVED'),
      ),
      WirsCompanion.insert(
        id: 'w2',
        projectId: 'p1',
        roadId: const Value('r1'),
        layerId: const Value('l2'),
        status: const Value('DECIDED'),
        overallStatus: const Value('PARTIALLY_APPROVED'),
        widthM: const Value(5.0),
        layerDepthM: const Value(0.3),
      ),
      WirsCompanion.insert(
        id: 'w3',
        projectId: 'p1',
        roadId: const Value('r1'),
        status: const Value('DECIDED'),
        isDeleted: const Value(true),
      ),
    ]);
    batch.insertAll(db.wirSegments, [
      WirSegmentsCompanion.insert(
        id: 's1',
        wirId: 'w1',
        fromM: const Value(0.0),
        toM: const Value(40.0),
        outcomeCode: const Value('A'),
      ),
      WirSegmentsCompanion.insert(
        id: 's2',
        wirId: 'w1',
        fromM: const Value(40.0),
        toM: const Value(60.0),
        outcomeCode: const Value('B'),
      ),
      WirSegmentsCompanion.insert(
        id: 's3',
        wirId: 'w1',
        fromM: const Value(60.0),
        toM: const Value(70.0),
        outcomeCode: const Value('C'),
      ),
      WirSegmentsCompanion.insert(
        id: 's4',
        wirId: 'w2',
        fromM: const Value(70.0),
        toM: const Value(90.0),
        outcomeCode: const Value('A'),
      ),
      WirSegmentsCompanion.insert(
        id: 's5',
        wirId: 'w2',
        fromM: const Value(90.0),
        toM: const Value(100.0),
        outcomeCode: const Value('D'),
      ),
      WirSegmentsCompanion.insert(
        id: 's6',
        wirId: 'w3',
        fromM: const Value(0.0),
        toM: const Value(10.0),
        outcomeCode: const Value('A'),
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

  testWidgets('road list shows approved percentage and keeps the WIR count',
      (tester) async {
    await _pump(tester, db);
    await tester.tap(find.text('مشروع التقدم'));
    await _settle(tester);

    expect(find.text('طريق التقدم'), findsOneWidget);
    expect(find.text('80.0٪'), findsOneWidget);
    expect(find.textContaining('الطول المعتمد 80 م من 100 م'), findsOneWidget);
    expect(find.text('2'), findsOneWidget, reason: 'two active WIRs on PR1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('progress detail lists approved item and layer quantities',
      (tester) async {
    await _pump(tester, db);
    await tester.tap(find.text('مشروع التقدم'));
    await _settle(tester);

    final card = find.ancestor(
      of: find.text('طريق التقدم'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: card, matching: find.text('تفاصيل التقدم')),
    );
    await _settle(tester);

    expect(find.text('تقدم: طريق التقدم'), findsOneWidget);
    expect(find.text('80.0٪'), findsOneWidget);
    expect(find.text('فرمة'), findsOneWidget);
    expect(find.textContaining('طبقة الفرمة'), findsOneWidget);
    expect(find.text('60.00 م'), findsOneWidget);
    expect(find.text('الطبقة الأولى'), findsOneWidget);
    expect(find.textContaining('طبقة الأساس'), findsOneWidget);
    expect(find.text('30.00 م³'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a road without approved progress shows an Arabic empty state',
      (tester) async {
    await _pump(tester, db);
    await tester.tap(find.text('مشروع التقدم'));
    await _settle(tester);

    final card = find.ancestor(
      of: find.text('طريق بلا اعتماد'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: card, matching: find.text('تفاصيل التقدم')),
    );
    await _settle(tester);

    expect(find.text('تقدم: طريق بلا اعتماد'), findsOneWidget);
    expect(find.text('لا يوجد تقدم معتمد بعد'), findsOneWidget);
    expect(find.textContaining('الطول المعتمد 0 م من 50 م'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
