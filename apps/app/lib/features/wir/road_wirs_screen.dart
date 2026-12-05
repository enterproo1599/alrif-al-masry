import 'package:alrif_shared/alrif_shared.dart' show formatNumber;
import 'package:flutter/material.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import 'wir_form_screen.dart';
import 'wir_segment_editor_screen.dart';
import 'wir_status.dart';

/// Cached WIR headers for one road.
///
/// This is a read-only list for Phase 3 slice 1; opening a WIR form and editing
/// segments is the next slice.
class RoadWirsScreen extends StatelessWidget {
  const RoadWirsScreen({
    super.key,
    required this.database,
    required this.road,
    this.project, // needed for WIR form
  });

  final AppDatabase database;
  final Road road;
  final Project? project;

  String get _title {
    final arabic = road.nameAr?.trim() ?? '';
    if (arabic.isNotEmpty) return arabic;
    final axis = road.axisCode.trim();
    if (axis.isNotEmpty) return axis;
    return 'محاضر العمل';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('محاضر: $_title')),
      floatingActionButton: project != null
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WirFormScreen(
                    database: database,
                    project: project!,
                    road: road,
                    onSaved: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('محضر جديد'),
            )
          : null,
      body: StreamBuilder<List<Wir>>(
        stream: database.contentDao.watchWirsForRoad(road.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const ErrorState(
              message: 'تعذر قراءة محاضر العمل المحفوظة لهذا الطريق.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final wirs = snapshot.data!;
          if (wirs.isEmpty) {
            return const EmptyState(
              icon: Icons.assignment_outlined,
              title: 'لا توجد محاضر عمل',
              message: 'ستظهر محاضر العمل الخاصة بهذا الطريق بعد مزامنتها.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: wirs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _WirTile(
              wir: wirs[index],
              database: database,
              road: road,
              project: project!,
            ),
          );
        },
      ),
    );
  }
}

class _WirTile extends StatelessWidget {
  const _WirTile(
      {required this.wir,
      required this.database,
      required this.road,
      required this.project});

  final Wir wir;
  final AppDatabase database;
  final Road road;
  final Project project;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = _statusColor(theme, wir.status);
    final canEditSegments = wir.status != 'DRAFT' && wir.status != 'WITHDRAWN';
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: statusColor.withValues(alpha: 0.12),
          child: Icon(Icons.assignment_outlined, color: statusColor),
        ),
        title: Text(
          wir.reqNo.trim().isEmpty ? 'محضر بدون رقم' : wir.reqNo,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(_subtitle(wir)),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            wirStatusLabel(wir.status),
            style: TextStyle(
              color: statusColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        onTap: canEditSegments
            ? () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WirSegmentEditorScreen(
                      database: database,
                      wir: wir,
                      road: road,
                      onSaved: () => Navigator.of(context).pop(),
                    ),
                  ),
                );
              }
            : null,
      ),
    );
  }

  static String _subtitle(Wir wir) {
    final parts = <String>[];
    final from = wir.fromStationM;
    final to = wir.toStationM;
    if (from != null && to != null) {
      parts.add('من ${formatNumber(from, decimals: 0)}'
          ' إلى ${formatNumber(to, decimals: 0)} م');
    }
    if (wir.attemptNo > 1) parts.add('محاولة ${wir.attemptNo}');
    final overall = wirOverallStatusLabel(wir.overallStatus);
    if (wir.overallStatus != 'PENDING') parts.add(overall);
    if (parts.isEmpty) parts.add('بيانات المحضر غير مكتملة');
    return parts.join(' • ');
  }

  static Color _statusColor(ThemeData theme, String status) {
    return switch (status) {
      'DECIDED' => const Color(0xFF1E6B4F),
      'WITHDRAWN' => theme.colorScheme.error,
      'DRAFT' => theme.colorScheme.outline,
      'SUBMITTED' ||
      'SURVEY_REVIEW' ||
      'CONSULTANT_REVIEW' =>
        theme.colorScheme.primary,
      _ => theme.colorScheme.secondary,
    };
  }
}
