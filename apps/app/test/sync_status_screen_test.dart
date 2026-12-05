import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/features/sync/sync_status_screen.dart';
import 'package:alrif_shared/alrif_shared.dart' as shared;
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
      home: SyncStatusScreen(database: database),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _seed(AppDatabase db) async {
  final now = DateTime.utc(2026, 1, 1, 12);
  shared.OutboxEntry build({
    required String localId,
    required String operation,
    required shared.OutboxStatus status,
    int attempts = 0,
    String? lastError,
  }) {
    return shared.OutboxEntry(
      localId: localId,
      idempotencyKey: 'dev_$localId',
      operation: operation,
      entity: 'wir',
      payload: const <String, dynamic>{'status': 'SUBMITTED'},
      createdAt: now,
      nextAttemptAt: now,
      attempts: attempts,
      status: status,
      lastError: lastError,
      baseVersion: 3,
    );
  }

  await db.outboxDao.enqueue(
    build(
      localId: 'pending-1',
      operation: 'create_wir',
      status: shared.OutboxStatus.pending,
    ),
  );
  await db.outboxDao.enqueue(
    build(
      localId: 'sending-1',
      operation: 'decide_wir',
      status: shared.OutboxStatus.sending,
    ),
  );
  await db.outboxDao.enqueue(
    build(
      localId: 'synced-1',
      operation: 'apply_wir_patch',
      status: shared.OutboxStatus.synced,
    ),
  );
  await db.outboxDao.enqueue(
    build(
      localId: 'attention-1',
      operation: 'apply_wir_patch',
      status: shared.OutboxStatus.needsAttention,
      attempts: 3,
      lastError: 'تعارض نسخة الخادم: النسخة 4 والمتوقعة 3',
    ),
  );
}

void main() {
  testWidgets('renders live counts and the Arabic needs-attention details',
      (tester) async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);
    await _seed(db);

    await _pump(tester, db);

    expect(find.text('ملخص الطابور'), findsOneWidget);
    expect(find.text('بانتظار الإرسال'), findsOneWidget);
    expect(find.text('قيد الإرسال'), findsOneWidget);
    expect(find.text('تمت المزامنة'), findsOneWidget);
    expect(find.text('تحتاج انتباه'), findsNWidgets(2));

    expect(find.textContaining('تعديل محضر عمل'), findsOneWidget);
    expect(find.text('محاولات: 3'), findsOneWidget);
    expect(find.textContaining('تعارض نسخة الخادم'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('تجاهل'), findsOneWidget);
    expect(find.text('مسح المكتمل'), findsOneWidget);

    final context = tester.element(find.text('حالة المزامنة'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retry moves the row out of the attention list', (tester) async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);
    await _seed(db);

    await _pump(tester, db);
    expect(find.textContaining('تعارض نسخة الخادم'), findsOneWidget);

    await tester.tap(find.text('إعادة المحاولة'));
    await _settle(tester);

    expect(find.text('لا توجد عناصر تحتاج انتباه'), findsOneWidget);
    expect(find.textContaining('تعارض نسخة الخادم'), findsNothing);
    expect(find.text('محاولات: 3'), findsNothing);

    final stored = await (db.select(db.outboxEntries)
          ..where((t) => t.id.equals('attention-1')))
        .getSingle();
    expect(stored.status, OutboxStatuses.pending);
    expect(stored.attempts, 0);
    expect(stored.needsAttention, isFalse);
    expect(stored.idempotencyKey, 'dev_attention-1');
  });

  testWidgets('discard asks for confirmation and removes the row',
      (tester) async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);
    await _seed(db);

    await _pump(tester, db);

    await tester.tap(find.text('تجاهل'));
    await _settle(tester);
    expect(find.text('تجاهل العملية'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'تجاهل'));
    await _settle(tester);

    expect(find.text('لا توجد عناصر تحتاج انتباه'), findsOneWidget);
    final rows = await (db.select(db.outboxEntries)
          ..where((t) => t.id.equals('attention-1')))
        .get();
    expect(rows, isEmpty);
  });
}
