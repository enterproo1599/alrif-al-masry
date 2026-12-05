import 'package:alrif_shared/alrif_shared.dart' show formatNumber;
import 'package:flutter/material.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';

/// Per-road approved progress: overall declared length plus a per
/// work-item/layer breakdown derived from cached, decided WIR segments.
///
/// Everything is read from the offline Drift cache, so the screen keeps working
/// without a connection after the first sync.
class RoadProgressScreen extends StatelessWidget {
  const RoadProgressScreen({
    super.key,
    required this.database,
    required this.road,
  });

  final AppDatabase database;
  final Road road;

  String get _title {
    final arabic = road.nameAr?.trim() ?? '';
    if (arabic.isNotEmpty) return arabic;
    final axis = road.axisCode.trim();
    if (axis.isNotEmpty) return axis;
    return 'تقدم الطريق';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('تقدم: $_title')),
      body: StreamBuilder<List<ItemProgress>>(
        stream: database.contentDao.watchItemProgress(road.id),
        builder: (context, itemSnapshot) {
          return StreamBuilder<List<RoadProgress>>(
            stream: database.contentDao.watchRoadProgress(road.projectId),
            builder: (context, progressSnapshot) {
              if (itemSnapshot.hasError || progressSnapshot.hasError) {
                return const ErrorState(
                  message: 'تعذر حساب الكميات المعتمدة لهذا الطريق.',
                );
              }
              if (!itemSnapshot.hasData || !progressSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = itemSnapshot.data!;
              final progress = _progressFor(progressSnapshot.data!);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: _ProgressHeader(road: road, progress: progress),
                  ),
                  Expanded(
                    child: items.isEmpty
                        ? const EmptyState(
                            icon: Icons.insights_outlined,
                            title: 'لا يوجد تقدم معتمد بعد',
                            message: 'ستظهر الكميات المعتمدة هنا بعد اعتماد '
                                'محاضر العمل واعتماد مقاطعها.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) =>
                                _ItemProgressTile(item: items[index]),
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  RoadProgress? _progressFor(List<RoadProgress> all) {
    for (final progress in all) {
      if (progress.roadId == road.id) return progress;
    }
    return null;
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.road, required this.progress});

  final Road road;
  final RoadProgress? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = progress?.progressPct ?? 0.0;
    final approved = progress?.approvedLengthM ?? 0.0;
    final declared = progress?.declaredLengthM ?? road.declaredLengthM;
    final isException = progress?.isException ?? false;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _caption(approved, declared),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isException
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${formatNumber(percent, decimals: 1)}٪',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (percent / 100).clamp(0.0, 1.0).toDouble(),
                minHeight: 10,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
            if (isException) ...[
              const SizedBox(height: 10),
              Text(
                'الكمية المعتمدة تجاوزت الكمية التصميمية، يلزم مراجعة المدخلات.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _caption(double approved, double declared) {
    if (declared <= 0) {
      return 'الطول المعتمد ${formatNumber(approved, decimals: 0)} م • '
          'لا يوجد طول تصميم مسجل';
    }
    return 'الطول المعتمد ${formatNumber(approved, decimals: 0)} م '
        'من ${formatNumber(declared, decimals: 0)} م';
  }
}

class _ItemProgressTile extends StatelessWidget {
  const _ItemProgressTile({required this.item});

  final ItemProgress item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = item.workItemName.trim().isNotEmpty
        ? item.workItemName
        : (item.workItemCode.trim().isNotEmpty
            ? item.workItemCode
            : 'بند بدون اسم');
    final layer = item.layerName.trim().isNotEmpty
        ? item.layerName
        : (item.layerCode.trim().isNotEmpty ? item.layerCode : 'بدون طبقة');
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(
            _basisIcon(item.quantityBasis),
            color: theme.colorScheme.onPrimaryContainer,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('$layer • ${_basisLabel(item.quantityBasis)}'),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '${formatNumber(item.approvedQuantity, decimals: _decimals(item.quantityBasis))} '
            '${_unitLabel(item.unit)}',
            style: TextStyle(
              color: theme.colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  static IconData _basisIcon(String basis) {
    return switch (basis.toUpperCase()) {
      'LENGTH' => Icons.straighten,
      'AREA' => Icons.square_foot,
      'VOLUME' => Icons.view_in_ar_outlined,
      'COUNT' => Icons.numbers,
      _ => Icons.straighten,
    };
  }

  static String _basisLabel(String basis) {
    return switch (basis.toUpperCase()) {
      'LENGTH' => 'طول',
      'AREA' => 'مساحة',
      'VOLUME' => 'حجم',
      'COUNT' => 'عدد',
      _ => 'كمية',
    };
  }

  static int _decimals(String basis) {
    return basis.toUpperCase() == 'COUNT' ? 0 : 2;
  }

  static String _unitLabel(String unit) {
    return switch (unit) {
      'm' => 'م',
      'm2' => 'م²',
      'm3' => 'م³',
      'ml' => 'م.ط',
      'count' => 'عدد',
      _ => unit,
    };
  }
}
