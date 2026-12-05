import 'package:alrif_shared/alrif_shared.dart' show formatNumber;
import 'package:flutter/material.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import '../wir/road_wirs_screen.dart';

/// Roads of one cached project, with a live count of active WIRs per road.
class ProjectRoadsScreen extends StatelessWidget {
  const ProjectRoadsScreen({
    super.key,
    required this.database,
    required this.project,
  });

  final AppDatabase database;
  final Project project;

  String get _title {
    if (project.nameAr.trim().isNotEmpty) return project.nameAr;
    final english = project.nameEn?.trim();
    if (english != null && english.isNotEmpty) return english;
    return 'الطرق';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: StreamBuilder<Map<String, int>>(
        stream: database.contentDao.watchWirCountsForProject(project.id),
        builder: (context, countSnapshot) {
          final counts = countSnapshot.data ?? const <String, int>{};
          return StreamBuilder<List<Road>>(
            stream: database.contentDao.watchRoadsForProject(project.id),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const ErrorState(
                  message: 'تعذر قراءة الطرق المحفوظة لهذا المشروع.',
                );
              }
              if (!snapshot.hasData) {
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
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: roads.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final road = roads[index];
                  return Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.add_road),
                      ),
                      title: Text(
                        _roadName(road),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(_roadSubtitle(road)),
                      trailing: _WirCountBadge(count: counts[road.id] ?? 0),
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
                    ),
                  );
                },
              );
            },
          );
        },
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
