import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/features/map/map_controller.dart'
    show MapStateController;
import 'package:alrif_app/features/map/map_layers.dart';
import 'package:alrif_app/features/import/import_screen.dart';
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
    required this.project,
    required this.currentUser,
    super.key,
  });

  final AppDatabase database;
  final Project project;
  final AppUser currentUser;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late final MapStateController _mapStateController;
  late final MapController _flutterMapController;
  late final ContentDao _contentDao;

  Stream<List<Road>>? _roadsStream;
  Stream<List<Basin>>? _basinsStream;
  // TODO: Add Stations table to local Drift schema when station sync is implemented
  // Stream<List<Station>>? _stationsStream;

  bool _isLoading = true;
  bool _showRoads = true;
  bool _showBasins = true;
  bool _showStations = true;
  bool _showImported = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _mapStateController = MapStateController(
      initialCenter: const LatLng(28.1825, 30.7500), // Minya, Egypt
      initialZoom: 12.0,
    );
    _flutterMapController = MapController();
    _contentDao = widget.database.contentDao;

    _roadsStream = _contentDao.watchRoadsForProject(widget.project.id,
        includeDeleted: false);
    _basinsStream = _contentDao.watchBasinsForProject(widget.project.id);
    // _stationsStream = _contentDao.watchStationsForProject(widget.project.id); // TODO: when Stations table added
    _isLoading = false;
  }

  @override
  void dispose() {
    _mapStateController.dispose();
    super.dispose();
  }

  void _openImportScreen() {
    showImportScreen(
      context: context,
      database: widget.database,
      projectId: widget.project.id,
      currentUserId: widget.currentUser.id,
      onCompleted: () => setState(() {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<MapStateController>.value(
      value: _mapStateController,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.project.nameAr.isNotEmpty
              ? widget.project.nameAr
              : widget.project.code),
          actions: [
            // Layer toggles
            Consumer<MapStateController>(
              builder: (context, controller, _) => PopupMenuButton<String>(
                icon: const Icon(Icons.layers_outlined),
                tooltip: 'الطبقات',
                onSelected: (layerId) => controller.toggleLayer(layerId),
                itemBuilder: (context) => [
                  _buildLayerMenuItem('roads', 'الطرق', controller),
                  _buildLayerMenuItem('basins', 'الأحواض', controller),
                  _buildLayerMenuItem('stations', 'المحطات', controller),
                  _buildLayerMenuItem('imported', 'المستوردة', controller),
                ],
              ),
            ),
            // Search
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'بحث',
              onPressed: _showSearchDialog,
            ),
            // Import action
            IconButton(
              icon: const Icon(Icons.file_upload_outlined),
              tooltip: 'استيراد KMZ/KML',
              onPressed: _openImportScreen,
            ),
            // Export action (placeholder)
            IconButton(
              icon: const Icon(Icons.file_download_outlined),
              tooltip: 'تصدير KMZ/KML',
              onPressed: _showExportDialog,
            ),
          ],
        ),
        body: _buildBody(),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'map_fab',
          onPressed: _fitToProjectExtent,
          icon: const Icon(Icons.zoom_out_map),
          label: const Text('إطار المشروع'),
        ),
      ),
    );
  }

  Widget _buildBody() {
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

  void _fitToProjectExtent() {
    // Collect all road geometries and compute bounds
    // This is a simplified version; a full implementation would
    // aggregate all visible layer geometries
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

  void _showSearchDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('بحث'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'البحث عن طريق، محطة، أو WIR',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => _searchQuery = value,
              autofocus: true,
            ),
            const SizedBox(height: 16),
            if (_searchQuery.isNotEmpty) ...[
              Text('نتائج لـ "$_searchQuery":'),
              const SizedBox(height: 8),
              ..._searchResults().take(5).map((r) => ListTile(
                    title: Text(r['title']!),
                    subtitle: Text(r['subtitle']!),
                    onTap: () {
                      Navigator.pop(dialogContext);
                      _navigateToResult(r);
                    },
                  )),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  List<Map<String, String>> _searchResults() {
    final results = <Map<String, String>>[];
    final query = _searchQuery.toLowerCase();

    // We need access to current road/basin data - for now return empty
    // In a full implementation, we'd use the latest snapshot data
    return results;
  }

  void _navigateToResult(Map<String, String> result) {
    // TODO: Navigate to road/basin detail or center map on feature
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('الانتقال إلى ${result['title']} — قيد التطوير')),
    );
  }

  void _showExportDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تصدير KMZ/KML'),
        content: const Text(
          'تصدير البيانات الحالية (طرق، أحواض، محطات) إلى ملف KMZ أو KML.\n'
          'هذه الميزة قيد التطوير.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}

/// Entry point from ProjectRoadsScreen.
Future<void> openMapScreen({
  required BuildContext context,
  required AppDatabase database,
  required Project project,
  required AppUser currentUser,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MapScreen(
        database: database,
        project: project,
        currentUser: currentUser,
      ),
    ),
  );
}
