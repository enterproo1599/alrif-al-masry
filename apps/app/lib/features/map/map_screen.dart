import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/features/map/map_controller.dart'
    show MapStateController;
import 'package:alrif_app/features/map/map_layers.dart';
import 'package:alrif_app/features/sync/sync_status_screen.dart';
import 'package:alrif_app/ui/common/widgets.dart';

/// Full-screen map screen showing project roads, basins, and stations.
///
/// Uses flutter_map with OpenStreetMap tiles. Works offline with cached
/// geometries from Drift (Road.geometryJson, Basin.geometryJson).
///
/// Arabic RTL UI with empty/error states using existing EmptyState/ErrorState.
class MapScreen extends StatefulWidget {
  const MapScreen({
    required this.database,
    super.key,
  });

  final AppDatabase database;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late final MapStateController _mapStateController;
  late final MapController _flutterMapController;
  late final ContentDao _contentDao;

  Stream<List<Project>>? _projectsStream;
  Stream<List<Road>>? _roadsStream;
  Stream<List<Basin>>? _basinsStream;
  // TODO: Add Stations table to local Drift schema when station sync is implemented
  // Stream<List<Station>>? _stationsStream;

  Project? _selectedProject;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _mapStateController = MapStateController(
      initialCenter: const LatLng(28.1825, 30.7500), // Minya, Egypt
      initialZoom: 12.0,
    );
    _flutterMapController = MapController();
    _contentDao = widget.database.contentDao;

    _projectsStream = _contentDao.watchProjects(activeOnly: true);
    _subscribeToSelectedProject(null); // Will update when project selected
  }

  void _subscribeToSelectedProject(String? projectId) {
    if (projectId == null) {
      _roadsStream = null;
      _basinsStream = null;
      return;
    }

    _roadsStream =
        _contentDao.watchRoadsForProject(projectId, includeDeleted: false);
    _basinsStream = _contentDao.watchBasinsForProject(projectId);
    // _stationsStream = _contentDao.watchStationsForProject(projectId); // TODO: when Stations table added
  }

  @override
  void dispose() {
    _mapStateController.dispose();
    super.dispose();
  }

  void _onProjectSelected(Project? project) {
    setState(() {
      _selectedProject = project;
      _mapStateController.setSelectedProject(project?.id);
      _subscribeToSelectedProject(project?.id);
    });

    // Fit map to project extent if we have roads
    if (project != null && _roadsStream != null) {
      // The stream will emit, and we'll fit bounds in the builder
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<MapStateController>.value(
      value: _mapStateController,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الخريطة'),
          actions: [
            // Project selector dropdown
            StreamBuilder<List<Project>>(
              stream: _projectsStream,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                        child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2))),
                  );
                }
                final projects = snapshot.data!;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<Project>(
                      value: _selectedProject,
                      hint: const Text('اختر مشروع'),
                      isExpanded: false,
                      items: [
                        const DropdownMenuItem<Project>(
                          value: null,
                          child: Text('جميع المشروعات'),
                        ),
                        ...projects.map((p) => DropdownMenuItem<Project>(
                              value: p,
                              child:
                                  Text(p.nameAr.isNotEmpty ? p.nameAr : p.code),
                            )),
                      ],
                      onChanged: _onProjectSelected,
                      selectedItemBuilder: (context) => [
                        const Text('جميع المشروعات'),
                        ...projects.map((p) =>
                            Text(p.nameAr.isNotEmpty ? p.nameAr : p.code)),
                      ],
                    ),
                  ),
                );
              },
            ),
            // Layer toggles
            Consumer<MapStateController>(
              builder: (context, controller, _) => PopupMenuButton<String>(
                icon: const Icon(Icons.layers_outlined),
                tooltip: 'الطبقات',
                onSelected: (layerId) => controller.toggleLayer(layerId),
                itemBuilder: (context) => [
                  _buildLayerMenuItem('roads', 'الطرق', controller),
                  _buildLayerMenuItem('basins', 'الأحواض', controller),
                  // Stations layer: TODO when Stations table added to local DB
                  // _buildLayerMenuItem('stations', 'المحطات', controller),
                ],
              ),
            ),
            // Center on user location (placeholder)
            IconButton(
              icon: const Icon(Icons.my_location),
              tooltip: 'موقعي',
              onPressed: () {
                // TODO: Implement GPS location
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تحديد الموقع غير متاح حالياً')),
                );
              },
            ),
          ],
        ),
        body: _buildBody(),
        floatingActionButton: _buildFab(),
      ),
    );
  }

  Widget _buildBody() {
    if (_selectedProject == null) {
      return _buildProjectSelectorPrompt();
    }

    return StreamBuilder<List<Road>>(
      stream: _roadsStream,
      builder: (context, roadsSnapshot) {
        if (roadsSnapshot.hasError) {
          return ErrorState(
            message: 'خطأ في تحميل الطرق: ${roadsSnapshot.error}',
            onRetry: () => setState(() {}),
          );
        }

        if (roadsSnapshot.connectionState == ConnectionState.waiting &&
            _isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final roads = roadsSnapshot.data ?? [];
        _isLoading = false;

        return StreamBuilder<List<Basin>>(
          stream: _basinsStream ?? const Stream.empty(),
          builder: (context, basinsSnapshot) {
            if (basinsSnapshot.hasError) {
              return ErrorState(
                message: 'خطأ في تحميل الأحواض: ${basinsSnapshot.error}',
                onRetry: () => setState(() {}),
              );
            }

            final basins = basinsSnapshot.data ?? [];

            if (roads.isEmpty && basins.isEmpty) {
              return EmptyState(
                title: 'لا توجد بيانات مكانية',
                message: 'لم يتم العثور على طرق أو أحواض للمشروع المحدد.',
                icon: Icons.map_outlined,
              );
            }

            return Consumer<MapStateController>(
              builder: (context, controller, _) => FlutterMap(
                mapController: _flutterMapController,
                options: MapOptions(
                  initialCenter: controller.center,
                  initialZoom: controller.zoom,
                  minZoom: controller.minZoom,
                  maxZoom: controller.maxZoom,
                  onMapEvent: (event) {
                    // Handle map move events to update controller state
                    // flutter_map 7.0.0 events may have camera property with center/zoom
                    if (event is MapEventMove) {
                      // Try to extract center and zoom from event
                      final camera = (event as dynamic).camera;
                      if (camera != null) {
                        controller.setView(
                          center: camera.center as LatLng,
                          zoom: camera.zoom as double,
                        );
                      }
                    } else if (event is MapEventMoveEnd) {
                      final camera = (event as dynamic).camera;
                      if (camera != null) {
                        controller.setView(
                          center: camera.center as LatLng,
                          zoom: camera.zoom as double,
                        );
                      }
                    }
                  },
                  // interactionOptions removed in 7.0.0; rotation disabled by default
                ),
                children: [
                  _buildTileLayer(),
                  if (controller.visibleLayers.contains('roads'))
                    MapLayers.buildRoadLayer(roads: roads),
                  if (controller.visibleLayers.contains('basins'))
                    MapLayers.buildBasinLayer(basins: basins),
                  // Stations layer: TODO when Stations table added to local DB
                  _buildAttributionLayer(),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildProjectSelectorPrompt() {
    return StreamBuilder<List<Project>>(
      stream: _projectsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorState(
            message: 'خطأ في تحميل المشروعات: ${snapshot.error}',
            onRetry: () => setState(() {}),
          );
        }

        final projects = snapshot.data ?? [];

        if (projects.isEmpty) {
          return EmptyState(
            title: 'لا توجد مشروعات',
            message: 'لم يتم مزامنة أي مشروعات بعد. يرجى المزامنة أولاً.',
            icon: Icons.folder_outlined,
            action: FilledButton.icon(
              icon: const Icon(Icons.sync),
              label: const Text('فتح المزامنة'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SyncStatusScreen(database: widget.database),
                ),
              ),
            ),
          );
        }

        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.map_outlined,
                    size: 64, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text(
                  'اختر مشروعاً لعرض الخريطة',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'اضغط على قائمة المشروعات في شريط التطبيق لاختيار مشروع',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: projects
                      .map((p) => ActionChip(
                            label:
                                Text(p.nameAr.isNotEmpty ? p.nameAr : p.code),
                            onPressed: () => _onProjectSelected(p),
                            avatar: const Icon(Icons.map, size: 18),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTileLayer() {
    return TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.alrif.almasry',
      maxZoom: 19,
      tileProvider: NetworkTileProvider(),
    );
  }

  Widget _buildAttributionLayer() {
    return RichAttributionWidget(
      attributions: [
        TextSourceAttribution(
          '© OpenStreetMap contributors',
          onTap: () => _launchUrl('https://www.openstreetmap.org/copyright'),
        ),
      ],
    );
  }

  PopupMenuEntry<String> _buildLayerMenuItem(
      String layerId, String label, MapStateController controller) {
    final isVisible = controller.visibleLayers.contains(layerId);
    return CheckedPopupMenuItem<String>(
      value: layerId,
      checked: isVisible,
      child: Row(
        children: [
          Icon(
            isVisible ? Icons.check_box : Icons.check_box_outline_blank,
            size: 20,
            color: isVisible ? Theme.of(context).colorScheme.primary : null,
          ),
          const SizedBox(width: 12),
          Text(label),
        ],
      ),
    );
  }

  Widget? _buildFab() {
    if (_selectedProject == null) return null;

    return FloatingActionButton.extended(
      heroTag: 'map_fab',
      onPressed: _fitToProjectExtent,
      icon: const Icon(Icons.zoom_out_map),
      label: const Text('إطار المشروع'),
    );
  }

  void _fitToProjectExtent() {
    // Collect all road geometries and compute bounds
    // This is a simplified version; a full implementation would
    // aggregate all visible layer geometries
    final roads = _roadsStream;
    if (roads == null) return;

    // We'd need to collect from the stream - for now just center on Minya
    _mapStateController.setView(
      center: const LatLng(28.1825, 30.7500),
      zoom: 12.0,
    );
    _flutterMapController.move(
        _mapStateController.center, _mapStateController.zoom);
  }

  void _launchUrl(String url) {
    // TODO: Use url_launcher when available
    debugPrint('Launch URL: $url');
  }
}
