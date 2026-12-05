import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Simple bounds class for tile region calculations.
///
/// latlong2 doesn't export LatLngBounds, so we define a minimal version here.
class LatLngBounds {
  const LatLngBounds({
    required this.north,
    required this.south,
    required this.east,
    required this.west,
  });

  final double north;
  final double south;
  final double east;
  final double west;
}

/// Stub for offline tile caching management.
///
/// LIMITATION: Full offline tile caching requires `sql.js` (WASM SQLite) which is
/// not available in this build configuration. The web platform uses `drift/web.dart`
/// which requires `sql.js` assets in `web/` for persistence. Without it:
///
/// - Native (Android/iOS): Tiles can be cached to local filesystem using
///   `flutter_map_tile_caching` or custom `TileProvider` implementations.
/// - Web: Tile caching is NOT available; tiles are fetched from network only.
///   Service Worker caching via `flutter_map` + `workbox` is a future enhancement.
///
/// This class provides the API surface for future implementation. Currently all
/// methods are no-ops that return appropriate "not supported" results.
class OfflineTileManager {
  OfflineTileManager._();

  static final OfflineTileManager _instance = OfflineTileManager._();

  /// Singleton instance.
  static OfflineTileManager get instance => _instance;

  /// Whether offline tile caching is supported on the current platform.
  ///
  /// Returns `true` on native platforms (Android/iOS) where filesystem access
  /// is available. Returns `false` on web without `sql.js`/WASM.
  bool get isSupported {
    // TODO: Detect platform properly when flutter_map_tile_caching is added
    return false; // Conservative default until native caching is implemented
  }

  /// Estimated storage size for a tile region in bytes.
  ///
  /// Calculation: `tiles * avgTileSize` where avgTileSize ≈ 15 KB for OSM.
  /// This is an approximation; actual size varies by zoom and imagery.
  static int estimateTileRegionSize({
    required LatLngBounds bounds,
    required int minZoom,
    required int maxZoom,
    int avgTileSizeBytes = 15000,
  }) {
    int totalTiles = 0;
    for (int z = minZoom; z <= maxZoom; z++) {
      final tileCount = _tilesInBounds(bounds, z);
      totalTiles += tileCount;
    }
    return totalTiles * avgTileSizeBytes;
  }

  /// Starts downloading tiles for the given region and zoom range.
  ///
  /// Returns a [Stream] of progress events (0.0 to 1.0) and completes with
  /// the number of tiles downloaded, or throws if unsupported.
  ///
  /// Current implementation: throws [UnsupportedError].
  Stream<double> downloadRegion({
    required LatLngBounds bounds,
    required int minZoom,
    required int maxZoom,
    String tileServerUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    Map<String, String>? headers,
    void Function(int downloaded, int total)? onProgress,
  }) async* {
    throw UnsupportedError(
      'Offline tile caching not implemented. '
      'Requires flutter_map_tile_caching package and platform-specific setup. '
      'Web platform additionally requires sql.js/WASM assets.',
    );
  }

  /// Checks if a region is fully cached for the zoom range.
  ///
  /// Current implementation: always returns `false`.
  Future<bool> isRegionCached({
    required LatLngBounds bounds,
    required int minZoom,
    required int maxZoom,
  }) async {
    return false;
  }

  /// Removes cached tiles for a region.
  ///
  /// Current implementation: no-op.
  Future<void> clearRegion({
    required LatLngBounds bounds,
    required int minZoom,
    required int maxZoom,
  }) async {
    // No-op
  }

  /// Clears all cached tiles.
  ///
  /// Current implementation: no-op.
  Future<void> clearAll() async {
    // No-op
  }

  /// Gets total cache size in bytes.
  ///
  /// Current implementation: returns 0.
  Future<int> getCacheSize() async {
    return 0;
  }

  /// Calculates number of tiles covering bounds at a given zoom.
  static int _tilesInBounds(LatLngBounds bounds, int zoom) {
    final n = 1 << zoom; // 2^zoom
    final minX = _lonToTileX(bounds.west, zoom);
    final maxX = _lonToTileX(bounds.east, zoom);
    final minY = _latToTileY(bounds.north, zoom); // Note: north = smaller Y
    final maxY = _latToTileY(bounds.south, zoom); // south = larger Y

    final xCount = (maxX - minX + 1).clamp(0, n);
    final yCount = (maxY - minY + 1).clamp(0, n);

    return xCount * yCount;
  }

  static int _lonToTileX(double lon, int zoom) {
    final n = 1 << zoom;
    return ((lon + 180) / 360 * n).floor().clamp(0, n - 1);
  }

  static int _latToTileY(double lat, int zoom) {
    final n = 1 << zoom;
    final latRad = lat * math.pi / 180;
    // Web Mercator projection: y = floor((1 - ln(tan(latRad) + sec(latRad)) / π) / 2 * n)
    final mercatorY = math.log(math.tan(latRad) + 1 / math.cos(latRad));
    return ((1 - mercatorY / math.pi) / 2 * n).floor().clamp(0, n - 1);
  }
}
