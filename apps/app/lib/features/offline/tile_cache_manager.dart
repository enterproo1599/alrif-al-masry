import 'dart:async';
import 'dart:io';

import 'package:flutter_map_tile_caching/flutter_map_tile_caching.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Manages offline tile caching using MBTiles storage via flutter_map_tile_caching.
///
/// The cache is stored in the app's application support directory under
/// `tile_cache/tiles.mbtiles`. This class provides a high-level API for
/// downloading tile regions, checking cache status, and serving tiles
/// from the local MBTiles database when offline.
class TileCacheManager {
  TileCacheManager._internal();

  static final TileCacheManager instance = TileCacheManager._internal();

  static const String _cacheDirName = 'tile_cache';
  static const String _mbtilesFileName = 'tiles.mbtiles';
  static const String _storeId = 'offline_tiles';

  FMTCStore? _store;
  Database? _db;
  bool _initialized = false;

  /// Initializes the tile cache store and MBTiles database.
  ///
  /// Must be called before using any other methods. Safe to call multiple times.
  Future<void> initialize() async {
    if (_initialized) return;

    final appDir = await getApplicationSupportDirectory();
    final cacheDir = Directory(p.join(appDir.path, _cacheDirName));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }

    final mbtilesPath = p.join(cacheDir.path, _mbtilesFileName);

    // Open the MBTiles database directly for queries
    _db = await openDatabase(
      mbtilesPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS tiles (
            zoom_level INTEGER NOT NULL,
            tile_column INTEGER NOT NULL,
            tile_row INTEGER NOT NULL,
            tile_data BLOB NOT NULL,
            PRIMARY KEY (zoom_level, tile_column, tile_row)
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS metadata (
            name TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE INDEX IF NOT EXISTS tile_index ON tiles (zoom_level, tile_column, tile_row)
        ''');
      },
    );

    // Initialize FMTC store
    final store = FMTCStore(_storeId);
    await store.initialize();
    _store = store;

    _initialized = true;
  }

  /// The underlying FMTC store for advanced operations.
  FMTCStore get store {
    if (!_initialized || _store == null) {
      throw StateError(
          'TileCacheManager not initialized. Call initialize() first.');
    }
    return _store!;
  }

  /// The raw SQLite database for direct MBTiles queries.
  Database get database {
    if (!_initialized || _db == null) {
      throw StateError(
          'TileCacheManager not initialized. Call initialize() first.');
    }
    return _db!;
  }

  /// Downloads tiles for the given bounding box and zoom range.
  ///
  /// [bounds] is in WGS84 (EPSG:4326) as [minLat, minLon, maxLat, maxLon].
  /// [minZoom] and [maxZoom] are inclusive.
  /// [onProgress] is called with (downloaded, total) periodically.
  ///
  /// Returns the number of tiles downloaded.
  Future<int> downloadRegion({
    required List<double> bounds,
    required int minZoom,
    required int maxZoom,
    void Function(int downloaded, int total)? onProgress,
    bool cancelOnError = true,
  }) async {
    await initialize();

    final tileStore = store.tileStore;
    final tileProvider = _createTileProvider();

    // Calculate all tile coordinates to download
    final tilesToDownload = <TileCoord>[];
    for (int zoom = minZoom; zoom <= maxZoom; zoom++) {
      final tileCoords = _getTilesInBounds(bounds, zoom);
      tilesToDownload.addAll(tileCoords);
    }

    if (tilesToDownload.isEmpty) return 0;

    int downloaded = 0;
    final total = tilesToDownload.length;

    for (final tileCoord in tilesToDownload) {
      try {
        final tileData = await tileProvider.getTile(tileCoord);
        if (tileData != null) {
          await tileStore.saveTile(tileCoord, tileData);
          downloaded++;
        }
      } catch (e) {
        if (cancelOnError) rethrow;
      }
      onProgress?.call(downloaded, total);
    }

    // Update metadata with bounds and zoom range
    await _updateMetadata(bounds, minZoom, maxZoom);

    return downloaded;
  }

  /// Estimates the number of tiles and approximate download size for a region.
  Future<TileRegionEstimate> estimateRegion({
    required List<double> bounds,
    required int minZoom,
    required int maxZoom,
  }) async {
    int tileCount = 0;
    for (int zoom = minZoom; zoom <= maxZoom; zoom++) {
      tileCount += _getTilesInBounds(bounds, zoom).length;
    }
    // Rough estimate: ~15KB per tile (varies by provider and zoom)
    final estimatedSizeBytes = tileCount * 15000;
    return TileRegionEstimate(
      tileCount: tileCount,
      estimatedSizeBytes: estimatedSizeBytes,
      minZoom: minZoom,
      maxZoom: maxZoom,
      bounds: bounds,
    );
  }

  /// Checks if a specific tile is cached.
  Future<bool> isTileCached(TileCoord coord) async {
    await initialize();
    final tileStore = store.tileStore;
    return tileStore.isTileCached(coord);
  }

  /// Gets cached tile data for the given coordinate.
  Future<List<int>?> getCachedTile(TileCoord coord) async {
    await initialize();
    final tileStore = store.tileStore;
    return tileStore.getTile(coord);
  }

  /// Gets all cached tile coordinates for a zoom level.
  Future<List<TileCoord>> getCachedTilesAtZoom(int zoom) async {
    await initialize();
    final result = await _db!.query(
      'tiles',
      columns: ['tile_column', 'tile_row'],
      where: 'zoom_level = ?',
      whereArgs: [zoom],
    );
    return result
        .map((row) => TileCoord(
              zoom,
              row['tile_column'] as int,
              row['tile_row'] as int,
            ))
        .toList();
  }

  /// Gets the cached region metadata.
  Future<CachedRegionInfo?> getCachedRegionInfo() async {
    await initialize();
    final result = await _db!.query('metadata');
    if (result.isEmpty) return null;

    final metadata = {
      for (var row in result) row['name'] as String: row['value'] as String
    };

    return CachedRegionInfo(
      minLat: double.tryParse(metadata['minLat'] ?? ''),
      minLon: double.tryParse(metadata['minLon'] ?? ''),
      maxLat: double.tryParse(metadata['maxLat'] ?? ''),
      maxLon: double.tryParse(metadata['maxLon'] ?? ''),
      minZoom: int.tryParse(metadata['minZoom'] ?? ''),
      maxZoom: int.tryParse(metadata['maxZoom'] ?? ''),
      downloadedAt: metadata['downloadedAt'] != null
          ? DateTime.tryParse(metadata['downloadedAt']!)
          : null,
      tileCount: int.tryParse(metadata['tileCount'] ?? ''),
    );
  }

  /// Clears all cached tiles and metadata.
  Future<void> clearCache() async {
    await initialize();
    final tileStore = store.tileStore;
    await tileStore.deleteAllTiles();
    await _db!.delete('metadata');
  }

  /// Deletes tiles for a specific zoom level.
  Future<int> deleteZoomLevel(int zoom) async {
    await initialize();
    final result = await _db!.delete(
      'tiles',
      where: 'zoom_level = ?',
      whereArgs: [zoom],
    );
    return result;
  }

  /// Closes the cache manager and releases resources.
  Future<void> dispose() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
    _initialized = false;
  }

  TileProvider _createTileProvider() {
    // Default to OpenStreetMap tile server
    return NetworkTileProvider(
      baseUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      headers: {
        'User-Agent': 'AlRifAlMasry/1.0 (offline tile caching)',
      },
    );
  }

  List<TileCoord> _getTilesInBounds(List<double> bounds, int zoom) {
    final minLat = bounds[0];
    final minLon = bounds[1];
    final maxLat = bounds[2];
    final maxLon = bounds[3];

    final minTile = _latLonToTile(minLat, minLon, zoom);
    final maxTile = _latLonToTile(maxLat, maxLon, zoom);

    final minX = minTile.x < maxTile.x ? minTile.x : maxTile.x;
    final maxX = minTile.x > maxTile.x ? minTile.x : maxTile.x;
    final minY = minTile.y < maxTile.y ? minTile.y : maxTile.y;
    final maxY = minTile.y > maxTile.y ? minTile.y : maxTile.y;

    final tiles = <TileCoord>[];
    for (int x = minX; x <= maxX; x++) {
      for (int y = minY; y <= maxY; y++) {
        tiles.add(TileCoord(zoom, x, y));
      }
    }
    return tiles;
  }

  _TileXY _latLonToTile(double lat, double lon, int zoom) {
    final n = 1 << zoom;
    final x = ((lon + 180) / 360 * n).floor();
    final latRad = lat * 3.141592653589793 / 180;
    final y = ((1 - (latRad).log() / 3.141592653589793) / 2 * n).floor();
    return _TileXY(x.clamp(0, n - 1), y.clamp(0, n - 1));
  }

  Future<void> _updateMetadata(
    List<double> bounds,
    int minZoom,
    int maxZoom,
  ) async {
    final now = DateTime.now().toIso8601String();
    final tileCount =
        await _db!.rawQuery('SELECT COUNT(*) as count FROM tiles');
    final count = tileCount.first['count'] as int;

    await _db!.transaction((txn) async {
      await txn.insert(
          'metadata',
          {
            'name': 'minLat',
            'value': bounds[0].toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'minLon',
            'value': bounds[1].toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'maxLat',
            'value': bounds[2].toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'maxLon',
            'value': bounds[3].toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'minZoom',
            'value': minZoom.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'maxZoom',
            'value': maxZoom.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'downloadedAt',
            'value': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'metadata',
          {
            'name': 'tileCount',
            'value': count.toString(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }
}

class _TileXY {
  final int x;
  final int y;
  _TileXY(this.x, this.y);
}

/// Estimate for a tile region download.
class TileRegionEstimate {
  const TileRegionEstimate({
    required this.tileCount,
    required this.estimatedSizeBytes,
    required this.minZoom,
    required this.maxZoom,
    required this.bounds,
  });

  final int tileCount;
  final int estimatedSizeBytes;
  final int minZoom;
  final int maxZoom;
  final List<double> bounds;

  String get formattedSize {
    if (estimatedSizeBytes < 1024) return '${estimatedSizeBytes} ب';
    if (estimatedSizeBytes < 1024 * 1024) {
      return '${(estimatedSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(estimatedSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Information about a previously cached region.
class CachedRegionInfo {
  const CachedRegionInfo({
    this.minLat,
    this.minLon,
    this.maxLat,
    this.maxLon,
    this.minZoom,
    this.maxZoom,
    this.downloadedAt,
    this.tileCount,
  });

  final double? minLat;
  final double? minLon;
  final double? maxLat;
  final double? maxLon;
  final int? minZoom;
  final int? maxZoom;
  final DateTime? downloadedAt;
  final int? tileCount;

  bool get hasRegion =>
      minLat != null && minLon != null && maxLat != null && maxLon != null;

  List<double> get bounds => [
        minLat ?? 0,
        minLon ?? 0,
        maxLat ?? 0,
        maxLon ?? 0,
      ];
}
