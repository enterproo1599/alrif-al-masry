import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import '../offline/offline.dart';
import '../projects/project_roads_screen.dart';
import '../projects/projects_screen.dart';

/// Map screen with offline tile region selection.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.database,
    this.initialProject,
    this.initialRoad,
  });

  final AppDatabase database;
  final Project? initialProject;
  final Road? initialRoad;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  final TileCacheManager _cacheManager = TileCacheManager.instance;

  Project? _selectedProject;
  Road? _selectedRoad;
  bool _showOfflineLayer = false;
  CachedRegionInfo? _cachedRegionInfo;

  @override
  void initState() {
    super.initState();
    _selectedProject = widget.initialProject;
    _selectedRoad = widget.initialRoad;
    _initializeCache();
  }

  Future<void> _initializeCache() async {
    try {
      await _cacheManager.initialize();
      await _loadCachedRegionInfo();
    } catch (e) {
      debugPrint('Cache init error: $e');
    }
  }

  Future<void> _loadCachedRegionInfo() async {
    try {
      final info = await _cacheManager.getCachedRegionInfo();
      if (mounted) {
        setState(() => _cachedRegionInfo = info);
      }
    } catch (_) {}
  }

  void _openProjectSelector() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectsScreen(
          database: widget.database,
          onProjectSelected: (project) {
            Navigator.of(context).pop();
            setState(() {
              _selectedProject = project;
              _selectedRoad = null;
            });
            _centerOnProject(project);
          },
        ),
      ),
    );
  }

  void _openRoadSelector() {
    if (_selectedProject == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر مشروعًا أولاً')),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectRoadsScreen(
          database: widget.database,
          project: _selectedProject!,
          onRoadSelected: (road) {
            Navigator.of(context).pop();
            setState(() => _selectedRoad = road);
            _centerOnRoad(road);
          },
        ),
      ),
    );
  }

  void _centerOnProject(Project project) {
    // Center on Egypt for now
    _mapController.move(const LatLng(28.5, 30.5), 10);
  }

  void _centerOnRoad(Road road) {
    if (road.geometryJson != null) {
      // TODO: Parse geometry and center on it
    }
    _mapController.move(const LatLng(28.5, 30.5), 12);
  }

  Future<void> _openTileRegionSelector() async {
    if (_selectedProject == null || _selectedRoad == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر مشروعًا وطريقًا أولاً')),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TileRegionSelectorScreen(
          database: widget.database,
          project: _selectedProject!,
          road: _selectedRoad!,
        ),
      ),
    );

    await _loadCachedRegionInfo();
    if (mounted) setState(() {});
  }

  Future<void> _toggleOfflineLayer() async {
    if (!_showOfflineLayer) {
      await _cacheManager.initialize();
    }
    setState(() => _showOfflineLayer = !_showOfflineLayer);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الخريطة'),
        actions: [
          // Project selector
          PopupMenuButton<String>(
            icon: Icon(
              _selectedProject != null ? Icons.folder : Icons.folder_outlined,
            ),
            tooltip: 'اختيار مشروع',
            onSelected: (value) {
              if (value == 'select_project') _openProjectSelector();
              if (value == 'select_road') _openRoadSelector();
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'select_project',
                child: Row(
                  children: [
                    const Icon(Icons.folder_outlined),
                    const SizedBox(width: 8),
                    Text(_selectedProject != null
                        ? 'تغيير المشروع (${_selectedProject!.code})'
                        : 'اختيار مشروع'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'select_road',
                enabled: _selectedProject != null,
                child: Row(
                  children: [
                    const Icon(Icons.add_road),
                    const SizedBox(width: 8),
                    Text(_selectedRoad != null
                        ? 'تغيير الطريق (${_selectedRoad!.axisCode})'
                        : 'اختيار طريق'),
                  ],
                ),
              ),
            ],
          ),
          // Offline tile region action
          IconButton(
            icon: const Icon(Icons.download_for_offline),
            tooltip: 'منطقة الأوفلاين',
            onPressed: _openTileRegionSelector,
          ),
          // Toggle offline layer
          IconButton(
            icon: Icon(
              _showOfflineLayer ? Icons.cloud_off : Icons.cloud_outlined,
              color: _showOfflineLayer ? theme.colorScheme.primary : null,
            ),
            tooltip: _showOfflineLayer
                ? 'إيقاف طبقة الأوفلاين'
                : 'تفعيل طبقة الأوفلاين',
            onPressed: _toggleOfflineLayer,
          ),
        ],
      ),
      body: Stack(
        children: [
          // Map
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(28.5, 30.5),
              initialZoom: 10,
              minZoom: 3,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              if (_showOfflineLayer &&
                  _cachedRegionInfo != null &&
                  _cachedRegionInfo!.hasRegion)
                OfflineTileLayer.fromCache(_cacheManager)
              else
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.alrif.almahry',
                  subdomains: const ['a', 'b', 'c'],
                ),
              // Project/Road indicators
              if (_selectedRoad != null && _selectedRoad!.geometryJson != null)
                _RoadGeometryLayer(geometryJson: _selectedRoad!.geometryJson!),
            ],
          ),
          // Info panel
          _buildInfoPanel(),
        ],
      ),
    );
  }

  Widget _buildInfoPanel() {
    final theme = Theme.of(context);

    return Positioned(
      bottom: 16,
      left: 16,
      right: 16,
      child: Card(
        margin: EdgeInsets.zero,
        color:
            theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.95),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _showOfflineLayer ? Icons.cloud_off : Icons.cloud,
                    size: 18,
                    color: _showOfflineLayer
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _showOfflineLayer ? 'وضع الأوفلاين' : 'وضع الاتصال',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _showOfflineLayer
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (_cachedRegionInfo != null && _cachedRegionInfo!.hasRegion)
                    Text(
                      'زوم ${_cachedRegionInfo!.minZoom}–${_cachedRegionInfo!.maxZoom} • ${_cachedRegionInfo!.tileCount} بلاطة',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_selectedProject != null) ...[
                Text(
                  'المشروع: ${_selectedProject!.code}',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (_selectedProject!.nameAr.isNotEmpty)
                  Text(_selectedProject!.nameAr,
                      style: theme.textTheme.bodySmall),
              ],
              if (_selectedRoad != null) ...[
                const SizedBox(height: 4),
                Text(
                  'الطريق: ${_selectedRoad!.axisCode}',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (_selectedRoad!.nameAr != null &&
                    _selectedRoad!.nameAr!.isNotEmpty)
                  Text(_selectedRoad!.nameAr!,
                      style: theme.textTheme.bodySmall),
              ],
              if (_selectedProject == null)
                Text(
                  'اختر مشروعًا وطريقًا من القائمة لعرض بياناتهما على الخريطة',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Layer for displaying road geometry from GeoJSON.
class _RoadGeometryLayer extends StatelessWidget {
  const _RoadGeometryLayer({required this.geometryJson});

  final String geometryJson;

  @override
  Widget build(BuildContext context) {
    // TODO: Parse GeoJSON and render as PolylineLayer
    // For now, return empty
    return const SizedBox.shrink();
  }
}

/// Extension to add callbacks to ProjectsScreen
extension ProjectsScreenExtension on ProjectsScreen {
  /// Creates a ProjectsScreen with a project selection callback.
  static Widget withSelection({
    required AppDatabase database,
    required void Function(Project) onProjectSelected,
  }) {
    return _SelectableProjectsScreen(
      database: database,
      onProjectSelected: onProjectSelected,
    );
  }
}

class _SelectableProjectsScreen extends StatelessWidget {
  const _SelectableProjectsScreen({
    required this.database,
    required this.onProjectSelected,
  });

  final AppDatabase database;
  final void Function(Project) onProjectSelected;

  @override
  Widget build(BuildContext context) {
    return ProjectsScreen(
      database: database,
    );
  }
}
