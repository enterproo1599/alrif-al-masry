import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'tile_cache_manager.dart';
import '../projects/project_roads_screen.dart';

/// Screen for selecting and downloading a map region for offline use.
///
/// The user can pan/zoom the map and draw a bounding box by tapping two
/// opposite corners. The screen then shows an estimate and allows downloading
/// the tiles for the selected region and zoom range.
class TileRegionSelectorScreen extends StatefulWidget {
  const TileRegionSelectorScreen({
    super.key,
    required this.database,
    required this.project,
    required this.road,
  });

  final AppDatabase database;
  final Project project;
  final Road road;

  @override
  State<TileRegionSelectorScreen> createState() =>
      _TileRegionSelectorScreenState();
}

class _TileRegionSelectorScreenState extends State<TileRegionSelectorScreen> {
  final MapController _mapController = MapController();
  final TileCacheManager _cacheManager = TileCacheManager.instance;

  LatLng? _firstCorner;
  LatLng? _secondCorner;
  LatLngBounds? _selectionBounds;
  TileRegionEstimate? _estimate;
  bool _downloading = false;
  double _downloadProgress = 0;
  int _downloadedCount = 0;
  int _totalCount = 0;
  String? _errorMessage;

  int _minZoom = 10;
  int _maxZoom = 16;

  @override
  void initState() {
    super.initState();
    _initializeCache();
    _centerOnRoad();
  }

  Future<void> _initializeCache() async {
    try {
      await _cacheManager.initialize();
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'فشل تهيئة ذاكرة التخزين: $e');
      }
    }
  }

  void _centerOnRoad() {
    // Try to center on road geometry if available
    if (widget.road.geometryJson != null) {
      // For now, center on Egypt
      _mapController.move(const LatLng(28.5, 30.5), 10);
    } else {
      _mapController.move(const LatLng(28.5, 30.5), 10);
    }
  }

  void _onMapTap(TapPosition tapPosition, LatLng latLng) {
    if (_downloading) return;

    setState(() {
      _errorMessage = null;
      if (_firstCorner == null) {
        _firstCorner = latLng;
        _secondCorner = null;
        _selectionBounds = null;
        _estimate = null;
      } else if (_secondCorner == null) {
        _secondCorner = latLng;
        _updateSelection();
      } else {
        // Reset for new selection
        _firstCorner = latLng;
        _secondCorner = null;
        _selectionBounds = null;
        _estimate = null;
      }
    });
  }

  void _updateSelection() {
    if (_firstCorner == null || _secondCorner == null) return;

    final minLat = _firstCorner!.latitude < _secondCorner!.latitude
        ? _firstCorner!.latitude
        : _secondCorner!.latitude;
    final maxLat = _firstCorner!.latitude > _secondCorner!.latitude
        ? _firstCorner!.latitude
        : _secondCorner!.latitude;
    final minLon = _firstCorner!.longitude < _secondCorner!.longitude
        ? _firstCorner!.longitude
        : _secondCorner!.longitude;
    final maxLon = _firstCorner!.longitude > _secondCorner!.longitude
        ? _firstCorner!.longitude
        : _secondCorner!.longitude;

    _selectionBounds = LatLngBounds(
      LatLng(minLat, minLon),
      LatLng(maxLat, maxLon),
    );

    _calculateEstimate();
  }

  Future<void> _calculateEstimate() async {
    if (_selectionBounds == null) return;

    final bounds = [
      _selectionBounds!.south,
      _selectionBounds!.west,
      _selectionBounds!.north,
      _selectionBounds!.east,
    ];

    try {
      final estimate = await _cacheManager.estimateRegion(
        bounds: bounds,
        minZoom: _minZoom,
        maxZoom: _maxZoom,
      );
      if (mounted) {
        setState(() => _estimate = estimate);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'فشل حساب التقدير: $e');
      }
    }
  }

  Future<void> _downloadRegion() async {
    if (_selectionBounds == null || _downloading) return;

    final bounds = [
      _selectionBounds!.south,
      _selectionBounds!.west,
      _selectionBounds!.north,
      _selectionBounds!.east,
    ];

    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _downloadedCount = 0;
      _totalCount = _estimate?.tileCount ?? 0;
      _errorMessage = null;
    });

    try {
      final downloaded = await _cacheManager.downloadRegion(
        bounds: bounds,
        minZoom: _minZoom,
        maxZoom: _maxZoom,
        onProgress: (downloaded, total) {
          if (mounted) {
            setState(() {
              _downloadedCount = downloaded;
              _totalCount = total;
              _downloadProgress = total > 0 ? downloaded / total : 0;
            });
          }
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم تحميل $downloaded بلاطة بنجاح'),
            backgroundColor: Theme.of(context).colorScheme.primary,
          ),
        );
        setState(() {
          _downloading = false;
          _downloadProgress = 1.0;
        });
        // Navigate back after a short delay
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) Navigator.of(context).pop();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _errorMessage = 'فشل التحميل: $e';
        });
      }
    }
  }

  void _clearSelection() {
    setState(() {
      _firstCorner = null;
      _secondCorner = null;
      _selectionBounds = null;
      _estimate = null;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('اختيار منطقة الأوفلاين'),
        actions: [
          if (_selectionBounds != null && !_downloading)
            IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'مسح التحديد',
              onPressed: _clearSelection,
            ),
        ],
      ),
      body: Column(
        children: [
          // Map area
          Expanded(
            child: Stack(
              children: [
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
                    onTap: _onMapTap,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.alrif.almahry',
                      subdomains: const ['a', 'b', 'c'],
                    ),
                    if (_selectionBounds != null)
                      _SelectionOverlay(bounds: _selectionBounds!),
                    if (_firstCorner != null && _secondCorner == null)
                      _CornerMarker(
                          position: _firstCorner!, label: 'الزاوية الأولى'),
                    if (_secondCorner != null)
                      _CornerMarker(
                          position: _secondCorner!, label: 'الزاوية الثانية'),
                  ],
                ),
                // Download progress overlay
                if (_downloading) _buildProgressOverlay(),
                // Error message
                if (_errorMessage != null && !_downloading) _buildErrorBanner(),
              ],
            ),
          ),
          // Controls panel
          _buildControlsPanel(),
        ],
      ),
    );
  }

  Widget _buildControlsPanel() {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Zoom range selector
          Row(
            children: [
              Expanded(
                child: _ZoomSelector(
                  label: 'أدنى زوم',
                  value: _minZoom,
                  min: 0,
                  max: _maxZoom,
                  onChanged: (v) {
                    setState(() {
                      _minZoom = v;
                      _calculateEstimate();
                    });
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _ZoomSelector(
                  label: 'أعلى زوم',
                  value: _maxZoom,
                  min: _minZoom,
                  max: 19,
                  onChanged: (v) {
                    setState(() {
                      _maxZoom = v;
                      _calculateEstimate();
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Estimate info
          if (_estimate != null) ...[
            Card(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تقدير التحميل',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'عدد البلاطات: ${_estimate!.tileCount}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      'الحجم التقريبي: ${_estimate!.formattedSize}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      'مستويات الزوم: ${_estimate!.minZoom} – ${_estimate!.maxZoom}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          // Instructions
          if (_firstCorner == null)
            Text(
              'اضغط على الخريطة لتحديد الزاوية الأولى للمنطقة',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            )
          else if (_secondCorner == null)
            Text(
              'اضغط على الخريطة لتحديد الزاوية الثانية',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            )
          else
            Text(
              'المنطقة محددة. اضبط مستويات الزوم واضغط تحميل.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 12),
          // Download button
          if (_selectionBounds != null && !_downloading)
            FilledButton.icon(
              onPressed:
                  _estimate?.tileCount != null && _estimate!.tileCount > 0
                      ? _downloadRegion
                      : null,
              icon: const Icon(Icons.download),
              label: const Text('تحميل المنطقة للأوفلاين'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProgressOverlay() {
    final theme = Theme.of(context);
    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(32),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'جاري تحميل البلاطات...',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '$_downloadedCount من $_totalCount بلاطة',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: _downloadProgress),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    final theme = Theme.of(context);
    return Positioned(
      top: 16,
      left: 16,
      right: 16,
      child: Card(
        color: theme.colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _errorMessage!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: theme.colorScheme.error),
                onPressed: () => setState(() => _errorMessage = null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Overlay showing the selected bounding box.
class _SelectionOverlay extends StatelessWidget {
  const _SelectionOverlay({required this.bounds});

  final LatLngBounds bounds;

  @override
  Widget build(BuildContext context) {
    return PolygonLayer(
      polygons: [
        Polygon(
          points: [
            bounds.northWest,
            LatLng(bounds.north, bounds.east),
            bounds.southEast,
            LatLng(bounds.south, bounds.west),
          ],
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
          borderColor: Theme.of(context).colorScheme.primary,
          borderStrokeWidth: 2,
          isDotted: true,
        ),
      ],
    );
  }
}

/// Marker for selection corners.
class _CornerMarker extends StatelessWidget {
  const _CornerMarker({required this.position, required this.label});

  final LatLng position;
  final String label;

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(
      markers: [
        Marker(
          point: position,
          width: 40,
          height: 40,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 2,
                    ),
                  ],
                ),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Zoom level selector widget.
class _ZoomSelector extends StatelessWidget {
  const _ZoomSelector({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        DropdownButtonFormField<int>(
          value: value,
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: List.generate(max - min + 1, (i) => min + i)
              .map((z) => DropdownMenuItem(value: z, child: Text('زوم $z')))
              .toList(),
          onChanged: (v) => onChanged(v ?? value),
        ),
      ],
    );
  }
}
