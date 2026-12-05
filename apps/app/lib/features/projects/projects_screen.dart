import 'package:alrif_shared/alrif_shared.dart' show formatNumber;
import 'package:flutter/material.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import 'project_roads_screen.dart';

/// Offline-first project browser.
///
/// Reads only the Drift cache: no network call is made from this screen, so it
/// works unchanged in airplane mode once a sync has populated the cache.
class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({
    super.key,
    required this.database,
    this.onProjectSelected,
  });

  /// Null when the platform has no working local database yet (for example a
  /// web build without the `sql.js` assets). The screen then explains the
  /// limitation instead of crashing.
  final AppDatabase? database;

  /// Optional callback when a project is selected (for use in selection mode).
  final void Function(Project)? onProjectSelected;

  @override
  Widget build(BuildContext context) {
    final db = database;
    return Scaffold(
      appBar: AppBar(title: const Text('المشروعات والطرق')),
      body: db == null
          ? const EmptyState(
              icon: Icons.storage_outlined,
              title: 'التخزين المحلي غير متاح',
              message: 'تعذر فتح قاعدة البيانات المحلية على هذه المنصة. '
                  'البيانات المحفوظة للعمل دون اتصال ستظهر عند تفعيل التخزين.',
            )
          : StreamBuilder<List<Project>>(
              stream: db.contentDao.watchProjects(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const ErrorState(
                    message: 'تعذر قراءة المشروعات المحفوظة على هذا الجهاز.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final projects = snapshot.data!;
                if (projects.isEmpty) {
                  return const EmptyState(
                    icon: Icons.folder_off_outlined,
                    title: 'لا توجد مشروعات محفوظة',
                    message: 'ستظهر المشروعات والطرق هنا بعد أول مزامنة ناجحة '
                        'مع الخادم، وتبقى متاحة بعد ذلك دون اتصال.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: projects.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final project = projects[index];
                    return Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          child: Text(
                            project.code.isEmpty
                                ? 'م'
                                : project.code.substring(0, 1),
                          ),
                        ),
                        title: Text(
                          _projectName(project),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(_projectSubtitle(project)),
                        trailing: onProjectSelected != null
                            ? const Icon(Icons.check_circle_outline)
                            : const Icon(Icons.chevron_left),
                        onTap: () {
                          if (onProjectSelected != null) {
                            onProjectSelected!(project);
                            Navigator.of(context).pop();
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ProjectRoadsScreen(
                                  database: db,
                                  project: project,
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  static String _projectName(Project project) {
    if (project.nameAr.trim().isNotEmpty) return project.nameAr;
    final english = project.nameEn?.trim();
    if (english != null && english.isNotEmpty) return english;
    return project.code.isEmpty ? 'مشروع بدون اسم' : project.code;
  }

  static String _projectSubtitle(Project project) {
    final parts = <String>[];
    if (project.code.trim().isNotEmpty) parts.add(project.code);
    final length = project.declaredLengthM;
    if (length != null && length > 0) {
      parts.add('الطول ${formatNumber(length, decimals: 0)} م');
    }
    parts.add('EPSG:${project.crsEpsg}');
    return parts.join(' • ');
  }
}
