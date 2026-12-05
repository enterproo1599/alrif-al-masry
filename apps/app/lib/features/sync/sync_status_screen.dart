import 'package:alrif_shared/alrif_shared.dart' show OutboxStatus;
import 'package:flutter/material.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';

/// App-bar entry point for the offline queue.
///
/// The badge shows how many outbox rows need a human decision. It stays hidden
/// when the local database is unavailable; callers only mount this widget when
/// they have an [AppDatabase].
class SyncStatusAppBarAction extends StatelessWidget {
  const SyncStatusAppBarAction({super.key, required this.database});

  final AppDatabase database;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<OutboxStatus, int>>(
      stream: database.outboxDao.watchCounts(),
      builder: (context, snapshot) {
        final count = snapshot.data?[OutboxStatus.needsAttention] ?? 0;
        return IconButton(
          tooltip: count == 0
              ? 'حالة المزامنة'
              : 'حالة المزامنة: $count بحاجة إلى انتباه',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SyncStatusScreen(database: database),
            ),
          ),
          icon: Badge.count(
            count: count,
            isLabelVisible: count > 0,
            child: const Icon(Icons.sync_problem_outlined),
          ),
        );
      },
    );
  }
}

/// Sync queue status and "needs attention" resolution screen.
///
/// Reads only the local outbox so it also works in airplane mode; retrying puts
/// the row back in the automatic queue without changing its idempotency key.
class SyncStatusScreen extends StatelessWidget {
  const SyncStatusScreen({super.key, required this.database});

  /// Null when the platform cannot open the local database; the screen then
  /// explains the limitation instead of showing an empty queue.
  final AppDatabase? database;

  Future<void> _clearSynced(BuildContext context, AppDatabase db) async {
    final confirmed = await confirmAction(
      context,
      title: 'مسح المكتمل',
      message: 'سيُحذف سجل العمليات التي تمت مزامنتها بنجاح من هذا الجهاز. '
          'لن تتأثر العمليات المعلّقة أو التي تحتاج انتباه.',
      confirmLabel: 'مسح',
      destructive: true,
    );
    if (!confirmed) return;
    final removed = await db.outboxDao.clearSynced();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          removed == 0
              ? 'لا توجد عمليات مكتملة لمسحها.'
              : 'تم مسح $removed عملية مكتملة.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = database;
    return Scaffold(
      appBar: AppBar(
        title: const Text('حالة المزامنة'),
        actions: [
          if (db != null)
            TextButton(
              onPressed: () => _clearSynced(context, db),
              child: const Text('مسح المكتمل'),
            ),
        ],
      ),
      body: db == null
          ? const EmptyState(
              icon: Icons.storage_outlined,
              title: 'التخزين المحلي غير متاح',
              message: 'تعذر فتح قاعدة البيانات المحلية على هذه المنصة، '
                  'لذلك لا يمكن عرض طابور المزامنة أو حل العناصر المتعارضة.',
            )
          : _SyncBody(database: db),
    );
  }
}

class _SyncBody extends StatelessWidget {
  const _SyncBody({required this.database});

  final AppDatabase database;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: _CountsCard(database: database),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: AppSectionHeader(
            title: 'تحتاج انتباه',
            subtitle: 'عمليات لم تكتمل تلقائيًا وتنتظر قرارًا منك.',
          ),
        ),
        const SizedBox(height: 8),
        Expanded(child: _AttentionList(database: database)),
      ],
    );
  }
}

class _CountsCard extends StatelessWidget {
  const _CountsCard({required this.database});

  final AppDatabase database;

  static const List<OutboxStatus> _statuses = [
    OutboxStatus.pending,
    OutboxStatus.sending,
    OutboxStatus.synced,
    OutboxStatus.needsAttention,
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: StreamBuilder<Map<OutboxStatus, int>>(
          stream: database.outboxDao.watchCounts(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const ErrorState(
                title: 'تعذر قراءة طابور المزامنة',
                message: 'حدث خطأ أثناء قراءة حالة العمليات المحفوظة.',
              );
            }
            final counts = snapshot.data;
            if (counts == null) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ملخص الطابور',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final status in _statuses)
                      _StatusCount(
                        status: status,
                        count: counts[status] ?? 0,
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatusCount extends StatelessWidget {
  const _StatusCount({required this.status, required this.count});

  final OutboxStatus status;
  final int count;

  static String labelFor(OutboxStatus status) {
    return switch (status) {
      OutboxStatus.pending => 'بانتظار الإرسال',
      OutboxStatus.sending => 'قيد الإرسال',
      OutboxStatus.synced => 'تمت المزامنة',
      OutboxStatus.needsAttention => 'تحتاج انتباه',
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (status) {
      OutboxStatus.pending => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer
        ),
      OutboxStatus.sending => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer
        ),
      OutboxStatus.synced => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer
        ),
      OutboxStatus.needsAttention => (
          scheme.errorContainer,
          scheme.onErrorContainer
        ),
    };
    return Container(
      constraints: const BoxConstraints(minWidth: 92),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(color: foreground, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            labelFor(status),
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}

class _AttentionList extends StatelessWidget {
  const _AttentionList({required this.database});

  final AppDatabase database;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<OutboxEntry>>(
      stream: database.outboxDao.watchNeedsAttention(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const ErrorState(
            title: 'تعذر تحميل العناصر المتعارضة',
            message: 'حدث خطأ أثناء قراءة العمليات التي تحتاج انتباه '
                'من التخزين المحلي.',
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data!;
        if (rows.isEmpty) {
          return const EmptyState(
            icon: Icons.check_circle_outline,
            title: 'لا توجد عناصر تحتاج انتباه',
            message: 'كل العمليات إما مكتملة أو بانتظار دورها في الإرسال '
                'التلقائي. لا يوجد ما يستلزم تدخلك الآن.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            return _AttentionCard(database: database, row: rows[index]);
          },
        );
      },
    );
  }
}

class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.database, required this.row});

  final AppDatabase database;
  final OutboxEntry row;

  static String _operationLabel(String operation) {
    return switch (operation) {
      'apply_wir_patch' => 'تعديل محضر عمل',
      'create_wir' => 'إنشاء محضر عمل',
      'decide_wir' => 'قرار مراجعة',
      _ => operation,
    };
  }

  static String _entityLabel(String entity) {
    return switch (entity) {
      'wir' => 'محضر عمل',
      'wir_segment' => 'قطاع محضر',
      'attachment' => 'مرفق',
      _ => entity,
    };
  }

  static String _formatTimestamp(DateTime value) {
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _retry(BuildContext context) async {
    await database.outboxDao.retryNow(row.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('أُعيدت العملية إلى قائمة الإرسال التلقائي.'),
      ),
    );
  }

  Future<void> _discard(BuildContext context) async {
    final confirmed = await confirmAction(
      context,
      title: 'تجاهل العملية',
      message: 'سيُحذف هذا العنصر وبياناته المحفوظة نهائيًا من هذا الجهاز. '
          'لا يمكن التراجع عن هذا الإجراء.',
      confirmLabel: 'تجاهل',
      destructive: true,
    );
    if (!confirmed) return;
    await database.outboxDao.discard(row.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تجاهل العنصر وحذفه من الطابور.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final error = row.lastError?.trim();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: scheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_operationLabel(row.operation)} • '
                    '${_entityLabel(row.entity)}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'محاولات: ${row.attempts}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: scheme.onErrorContainer,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            if (error != null && error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'آخر خطأ: $error',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: scheme.error),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'أُنشئ في ${_formatTimestamp(row.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _retry(context),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _discard(context),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('تجاهل'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
