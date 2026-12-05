import 'package:alrif_shared/alrif_shared.dart' show formatNumber;
import 'package:flutter/material.dart';

import '../../core/models/app_user.dart';
import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import '../map/map_screen.dart';
import '../progress/road_progress_screen.dart'
    hide openMapScreen; // Avoid naming conflict
import '../wir/road_wirs_screen.dart';

/// Roads of one cached project, with a live count of active WIRs per road.
class ProjectRoadsScreen extends StatelessWidget {
  const ProjectRoadsScreen({
    super.key,
    required this.database,
    required this.project,
    required this.currentUser,
  });

  final AppDatabase database;
  final Project project;
  final AppUser currentUser;

  String get _title {
    if (project.nameAr.trim().isNotEmpty) return project.nameAr;
    final english = project.nameEn?.trim();
    if (english != null && english.isNotEmpty) return english;
    return 'الطرق';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(
            icon: const Icon(Icons.map_outlined),
            tooltip: 'عرض الخريطة',
            onPressed: () => openMapScreen(
              context: context,
              database: database,
              project: project,
              currentUser: currentUser,
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<RoadProgress>>(
        stream: database.contentDao.watchRoadProgress(project.id),
        builder: (context, progressSnapshot) {
          return StreamBuilder<Map<String, int>>(
            stream: database.contentDao.watchWirCountsForProject(project.id),
            builder: (context, countSnapshot) {
              final counts = countSnapshot.data ?? const <String, int>{};
              return StreamBuilder<List<Road>>(
                stream: database.contentDao.watchRoadsForProject(project.id),
                builder: (context, snapshot) {
                  if (snapshot.hasError || progressSnapshot.hasError) {
                    return const ErrorState(
                      message: 'تعذر قراءة الطرق أو نسب الإنجاز المحفوظة '
                          'لهذا المشروع.',
                    );
                  }
                  if (!snapshot.hasData || !progressSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final roads = snapshot.data!;
                  if (roads.isEmpty) {
                    return const EmptyState(
                      icon: Icons.add_road_outlined,
                      title: 'لا توجد طرق محفوظة',
                      message: 'ستظهر طرق هذا المشروع بعد مزامنة بياناته.',
                    );
                  }
                  final progressByRoad = <String, RoadProgress>{
                    for (final progress in progressSnapshot.data!)
                      progress.roadId: progress,
                  };
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: roads.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final road = roads[index];
                      return _RoadTile(
                        database: database,
                        project: project,
                        road: road,
                        wirCount: counts[road.id] ?? 0,
                        progress: progressByRoad[road.id] ??
                            RoadProgress(
                              roadId: road.id,
                              approvedLengthM: 0.0,
                              declaredLengthM: road.declaredLengthM,
                              progressPct: 0.0,
                              isException: false,
                            ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _RoadTile extends StatelessWidget {
  const _RoadTile({
    required this.database,
    required this.project,
    required this.road,
    required this.wirCount,
    required this.progress,
  });

  final AppDatabase database;
  final Project project;
  final Road road;
  final int wirCount;
  final RoadProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = progress.progressPct;
    final progressValue = (percent / 100).clamp(0.0, 1.0).toDouble();
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RoadWirsScreen(
                database: database,
                road: road,
                project: project,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(child: Icon(Icons.add_road)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _roadName(road),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _roadSubtitle(road),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _WirCountBadge(count: wirCount),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progressValue,
                        minHeight: 8,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${formatNumber(percent, decimals: 1)}٪',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _progressCaption(progress),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: progress.isException
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => RoadProgressScreen(
                            database: database,
                            road: road,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.insights_outlined, size: 18),
                    label: const Text('تفاصيل التقدم'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _roadName(Road road) {
    final arabic = road.nameAr?.trim() ?? '';
    if (arabic.isNotEmpty) return arabic;
    final axis = road.axisCode.trim();
    if (axis.isNotEmpty) return axis;
    return 'طريق بدون اسم';
  }

  static String _roadSubtitle(Road road) {
    final parts = <String>[];
    if (road.axisCode.trim().isNotEmpty) parts.add(road.axisCode);
    final length = road.declaredLengthM;
    if (length > 0) {
      parts.add('الطول ${formatNumber(length, decimals: 0)} م');
    }
    parts.add('EPSG:${road.crsEpsg}');
    return parts.join(' • ');
  }

  static String _progressCaption(RoadProgress progress) {
    final approved = progress.approvedLengthM;
    final declared = progress.declaredLengthM;
    if (declared <= 0) {
      return 'الطول المعتمد ${formatNumber(approved, decimals: 0)} م • '
          'لا يوجد طول تصميم مسجل';
    }
    final caption = 'الطول المعتمد ${formatNumber(approved, decimals: 0)} م '
        'من ${formatNumber(declared, decimals: 0)} م';
    if (progress.isException) {
      return '$caption • تجاوز الكمية التصميمية';
    }
    return caption;
  }
}

class _WirCountBadge extends StatelessWidget {
  const _WirCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.assignment_outlined,
            size: 16,
            color: theme.colorScheme.onPrimaryContainer,
          ),
          const SizedBox(width: 5),
          Text(
            formatNumber(count, decimals: 0),
            style: TextStyle(
              color: theme.colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
