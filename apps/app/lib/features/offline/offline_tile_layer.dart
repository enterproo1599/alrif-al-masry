import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_tile_caching/flutter_map_tile_caching.dart';
import 'package:latlong2/latlong.dart';

import 'tile_cache_manager.dart';

/// A TileLayer that serves tiles from the local MBTiles cache when offline,
/// and falls back to network tiles when online.
///
/// This layer integrates with `TileCacheManager` to provide seamless
/// offline-first map tile rendering.
class OfflineTileLayer extends TileLayer {
  OfflineTileLayer({
    required super.urlTemplate,
    required super.userAgentPackageName,
    super.subdomains,
    super.tileProvider,
    super.maxZoom = 19,
    super.minZoom = 0,
    super.tileSize = 256,
    super.retinaMode = false,
    super.backgroundColor,
    super.keepBuffer = 2,
    super.maxNativeZoom,
    super.additionalOptions,
    super.wmsOptions,
    super.tms = false,
    super.errorTileCallback,
    super.loadingTileCallback,
    super.evictErrorTileStrategy = EvictErrorTileStrategy.none,
    this.cacheManager,
  }) : super(
          tileProvider: _createTileProvider(cacheManager),
        );

  final TileCacheManager? cacheManager;

  static TileProvider _createTileProvider(TileCacheManager? cacheManager) {
    if (cacheManager == null) {
      return const NetworkTileProvider();
    }

    return _CachedTileProvider(cacheManager: cacheManager);
  }

  /// Creates an OfflineTileLayer from a cached region.
  ///
  /// Uses the cached region's bounds and zoom levels to configure the layer.
  factory OfflineTileLayer.fromCache(
    TileCacheManager cacheManager, {
    String urlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    String userAgentPackageName = 'com.alrif.almahry',
    List<String> subdomains = const ['a', 'b', 'c'],
    int maxZoom = 19,
    int minZoom = 0,
    int tileSize = 256,
  }) {
    return OfflineTileLayer(
      urlTemplate: urlTemplate,
      userAgentPackageName: userAgentPackageName,
      subdomains: subdomains,
      maxZoom: maxZoom,
      minZoom: minZoom,
      tileSize: tileSize,
      cacheManager: cacheManager,
    );
  }
}

/// Custom tile provider that checks the local MBTiles cache first,
/// then falls back to network.
class _CachedTileProvider extends TileProvider {
  _CachedTileProvider({required this.cacheManager});

  final TileCacheManager cacheManager;
  final NetworkTileProvider _networkProvider = const NetworkTileProvider();

  @override
  Future<List<int>?> getTile(TileCoordinates coordinates) async {
    // First, try to get the tile from the local cache
    final tileCoord = TileCoord(
      coordinates.z,
      coordinates.x,
      coordinates.y,
    );

    try {
      final cachedTile = await cacheManager.getCachedTile(tileCoord);
      if (cachedTile != null && cachedTile.isNotEmpty) {
        return cachedTile;
      }
    } catch (_) {
      // Cache miss or error, fall through to network
    }

    // Fall back to network
    try {
      final networkTile = await _networkProvider.getTile(coordinates);
      if (networkTile != null && networkTile.isNotEmpty) {
        // Optionally save to cache for future offline use
        _saveToCacheAsync(tileCoord, networkTile);
      }
      return networkTile;
    } catch (e) {
      // Network also failed
      return null;
    }
  }

  void _saveToCacheAsync(TileCoord coord, List<int> data) {
    // Fire and forget - don't await to avoid blocking tile rendering
    cacheManager.store.tileStore.saveTile(coord, data).catchError((_) {
      // Ignore cache save errors
    });
  }
}

/// A TileLayer widget that can be used with FlutterMap to show cached tiles.
///
/// This is a convenience widget that wraps the OfflineTileLayer and provides
/// additional UI for showing cache status.
class OfflineMapTileLayer extends StatelessWidget {
  const OfflineMapTileLayer({
    super.key,
    required this.cacheManager,
    this.urlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    this.userAgentPackageName = 'com.alrif.almahry',
    this.subdomains = const ['a', 'b', 'c'],
    this.maxZoom = 19,
    this.minZoom = 0,
    this.tileSize = 256,
    this.showCacheIndicator = true,
  });

  final TileCacheManager cacheManager;
  final String urlTemplate;
  final String userAgentPackageName;
  final List<String> subdomains;
  final int maxZoom;
  final int minZoom;
  final int tileSize;
  final bool showCacheIndicator;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: LatLng(28.5, 30.5), // Egypt center
            initialZoom: 10,
            minZoom: minZoom.toDouble(),
            maxZoom: maxZoom.toDouble(),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all,
            ),
          ),
          children: [
            OfflineTileLayer(
              urlTemplate: urlTemplate,
              userAgentPackageName: userAgentPackageName,
              subdomains: subdomains,
              maxZoom: maxZoom,
              minZoom: minZoom,
              tileSize: tileSize,
              cacheManager: cacheManager,
            ),
          ],
        ),
        if (showCacheIndicator)
          _CacheStatusIndicator(cacheManager: cacheManager),
      ],
    );
  }
}

class _CacheStatusIndicator extends StatefulWidget {
  const _CacheStatusIndicator({required this.cacheManager});

  final TileCacheManager cacheManager;

  @override
  State<_CacheStatusIndicator> createState() => _CacheStatusIndicatorState();
}

class _CacheStatusIndicatorState extends State<_CacheStatusIndicator> {
  CachedRegionInfo? _regionInfo;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadRegionInfo();
  }

  Future<void> _loadRegionInfo() async {
    try {
      final info = await widget.cacheManager.getCachedRegionInfo();
      if (mounted) {
        setState(() {
          _regionInfo = info;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _regionInfo == null || !_regionInfo!.hasRegion) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    return Positioned(
      bottom: 16,
      left: 16,
      right: 16,
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.9),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'وضع الأوفلاين نشط',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    Text(
                      'منطقة مخزنة: زوم ${_regionInfo!.minZoom}–${_regionInfo!.maxZoom} • '
                      '${_regionInfo!.tileCount ?? 0} بلاطة',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
