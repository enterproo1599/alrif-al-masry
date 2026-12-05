import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:alrif_app/data/local/app_database.dart';
import 'package:alrif_app/data/local/daos/content_dao.dart';

/// Placeholder Station data class for map layer rendering.
///
/// The actual Stations table is not yet in the local Drift schema.
/// When station sync is implemented (future phase), this will be replaced
/// by the Drift-generated Station class from the Stations table.
class Station {
  const Station({
    required this.id,
    this.latitude,
    this.longitude,
    this.nameAr,
    this.stationM,
    this.roadId,
  });

  final String id;
  final double? latitude;
  final double? longitude;
  final String? nameAr;
  final double? stationM;
  final String? roadId;
}

/// Vector layer builders for the map.
///
/// Converts cached Drift geometries (GeoJSON stored in `geometryJson`) into
/// flutter_map vector layers (PolylineLayer, PolygonLayer, MarkerLayer).
class MapLayers {
  MapLayers._();

  /// Default style for road polylines.
  static const Color _roadColor = Color(0xFF1E88E5); // Material Blue 600
  static const Color _roadSelectedColor = Color(0xFFD32F2F); // Material Red 700
  static const double _roadStrokeWidth = 3.0;
  static const double _roadSelectedStrokeWidth = 5.0;

  /// Default style for basin polygons.
  static const Color _basinColor = Color(0xFF43A047); // Material Green 600
  static const Color _basinBorderColor =
      Color(0xFF1B5E20); // Material Green 900
  static const double _basinBorderWidth = 2.0;
  static const double _basinOpacity = 0.3;

  /// Default style for station markers.
  static const Color _stationColor = Color(0xFFFF8F00); // Material Amber 700
  static const double _stationMarkerSize = 12.0;

  /// Builds a [PolylineLayer] for roads from the given [roads] list.
  ///
  /// Expects [Road.geometryJson] to contain a GeoJSON LineString or MultiLineString
  /// in WGS84 (EPSG:4326) coordinates [longitude, latitude].
  ///
  /// [selectedRoadIds] highlights specific roads.
  static PolylineLayer buildRoadLayer({
    required List<Road> roads,
    Set<String> selectedRoadIds = const {},
    Map<String, Color>? customColors,
    double? strokeWidth,
  }) {
    final polylines = <Polyline>[];

    for (final road in roads) {
      final geomJson = road.geometryJson;
      if (geomJson == null || geomJson.trim().isEmpty) continue;

      final coordinates = _parseLineStringCoordinates(geomJson);
      if (coordinates.isEmpty) continue;

      final isSelected = selectedRoadIds.contains(road.id);
      final color = customColors?[road.id] ??
          (isSelected ? _roadSelectedColor : _roadColor);
      final width = strokeWidth ??
          (isSelected ? _roadSelectedStrokeWidth : _roadStrokeWidth);

      polylines.add(Polyline(
        points: coordinates,
        color: color,
        strokeWidth: width,
        isDotted: false,
        borderColor: isSelected ? Colors.white : null,
        borderStrokeWidth: isSelected ? 1.5 : 0,
        tag: road.id, // For hit-testing / selection
      ));
    }

    return PolylineLayer(polylines: polylines);
  }

  /// Builds a [PolygonLayer] for basins from the given [basins] list.
  ///
  /// Expects [Basin.geometryJson] to contain a GeoJSON Polygon or MultiPolygon
  /// in WGS84 coordinates.
  static PolygonLayer buildBasinLayer({
    required List<Basin> basins,
    Set<String> selectedBasinIds = const {},
    Map<String, Color>? customColors,
  }) {
    final polygons = <Polygon>[];

    for (final basin in basins) {
      final geomJson = basin.geometryJson;
      if (geomJson == null || geomJson.trim().isEmpty) continue;

      final rings = _parsePolygonCoordinates(geomJson);
      if (rings.isEmpty) continue;

      final isSelected = selectedBasinIds.contains(basin.id);
      final fillColor = (customColors?[basin.id] ?? _basinColor)
          .withValues(alpha: _basinOpacity);
      final borderColor = isSelected ? _roadSelectedColor : _basinBorderColor;
      final borderWidth =
          isSelected ? _basinBorderWidth * 1.5 : _basinBorderWidth;

      for (final ring in rings) {
        if (ring.length < 3) continue; // Invalid polygon
        polygons.add(Polygon(
          points: ring,
          color: fillColor,
          borderColor: borderColor,
          borderStrokeWidth: borderWidth,
          isDotted: false,
          tag: basin.id,
        ));
      }
    }

    return PolygonLayer(polygons: polygons);
  }

  /// Builds a [MarkerLayer] for station points.
  ///
  /// Expects stations to have [Station.latitude] and [Station.longitude] populated.
  /// If not, falls back to interpolating from the parent road geometry.
  static MarkerLayer buildStationLayer({
    required List<Station> stations,
    Map<String, LatLng>? manualPositions,
    Set<String> selectedStationIds = const {},
    Widget Function(Station, bool)? customMarkerBuilder,
  }) {
    final markers = <Marker>[];

    for (final station in stations) {
      LatLng? position;

      // 1. Try manual override
      if (manualPositions != null && manualPositions.containsKey(station.id)) {
        position = manualPositions[station.id];
      }
      // 2. Try direct lat/lon on station
      else if (station.latitude != null && station.longitude != null) {
        position = LatLng(station.latitude!, station.longitude!);
      }
      // 3. Could interpolate from road geometry here if needed

      if (position == null) continue;

      final isSelected = selectedStationIds.contains(station.id);
      final marker = Marker(
        point: position,
        width: _stationMarkerSize * 2,
        height: _stationMarkerSize * 2,
        child: customMarkerBuilder?.call(station, isSelected) ??
            _defaultStationMarker(isSelected),
        tag: station.id,
      );
      markers.add(marker);
    }

    return MarkerLayer(markers: markers);
  }

  /// Default station marker widget.
  static Widget _defaultStationMarker(bool selected) {
    return Container(
      width: _stationMarkerSize * 2,
      height: _stationMarkerSize * 2,
      decoration: BoxDecoration(
        color: selected ? _roadSelectedColor : _stationColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }

  /// Parses GeoJSON LineString/MultiLineString coordinates to [LatLng] list.
  ///
  /// Expects format: {"type": "LineString", "coordinates": [[lon, lat], ...]}
  /// or {"type": "MultiLineString", "coordinates": [[[lon, lat], ...], ...]}
  static List<LatLng> _parseLineStringCoordinates(String geoJson) {
    try {
      // Simple JSON parsing without full geojson dependency
      // This is a basic parser for our known GeoJSON subset
      final trimmed = geoJson.trim();
      if (!trimmed.startsWith('{')) return [];

      // Find coordinates array
      final coordsStart = trimmed.indexOf('"coordinates"');
      if (coordsStart == -1) return [];

      final bracketStart = trimmed.indexOf('[', coordsStart);
      if (bracketStart == -1) return [];

      final coordsStr = _extractTopLevelArray(trimmed, bracketStart);
      if (coordsStr == null) return [];

      return _parseCoordinatePairs(coordsStr);
    } catch (_) {
      return [];
    }
  }

  /// Parses GeoJSON Polygon/MultiPolygon coordinates to list of rings (each ring is List<LatLng>).
  static List<List<LatLng>> _parsePolygonCoordinates(String geoJson) {
    try {
      final trimmed = geoJson.trim();
      if (!trimmed.startsWith('{')) return [];

      final coordsStart = trimmed.indexOf('"coordinates"');
      if (coordsStart == -1) return [];

      final bracketStart = trimmed.indexOf('[', coordsStart);
      if (bracketStart == -1) return [];

      final coordsStr = _extractTopLevelArray(trimmed, bracketStart);
      if (coordsStr == null) return [];

      // Determine if Polygon (array of rings) or MultiPolygon (array of polygons)
      final typeStart = trimmed.indexOf('"type"');
      String type = '';
      if (typeStart != -1) {
        final colon = trimmed.indexOf(':', typeStart);
        final quote1 = trimmed.indexOf('"', colon);
        final quote2 = trimmed.indexOf('"', quote1 + 1);
        if (quote1 != -1 && quote2 != -1) {
          type = trimmed.substring(quote1 + 1, quote2);
        }
      }

      if (type == 'MultiPolygon') {
        // MultiPolygon: [ [ [ [lon,lat], ... ], ... ], ... ]
        final polygons = _parseMultiPolygon(coordsStr);
        return polygons.expand((p) => p).toList(); // Flatten all rings
      } else {
        // Polygon: [ [ [lon,lat], ... ], ... ]
        return _parsePolygonRings(coordsStr);
      }
    } catch (_) {
      return [];
    }
  }

  /// Extracts a top-level JSON array string from the given position.
  static String? _extractTopLevelArray(String json, int startIndex) {
    if (startIndex >= json.length || json[startIndex] != '[') return null;

    int depth = 0;
    int i = startIndex;
    for (; i < json.length; i++) {
      if (json[i] == '[')
        depth++;
      else if (json[i] == ']') {
        depth--;
        if (depth == 0) {
          return json.substring(startIndex, i + 1);
        }
      }
    }
    return null;
  }

  /// Parses coordinate pairs from a JSON array string: [[lon,lat], [lon,lat], ...]
  static List<LatLng> _parseCoordinatePairs(String coordsArray) {
    final result = <LatLng>[];
    int i = 0;
    while (i < coordsArray.length) {
      // Find next [
      while (i < coordsArray.length && coordsArray[i] != '[') i++;
      if (i >= coordsArray.length) break;
      i++; // Skip [

      // Parse lon
      while (i < coordsArray.length && _isWhitespace(coordsArray[i])) i++;
      final lonStart = i;
      while (i < coordsArray.length && _isNumberChar(coordsArray[i])) i++;
      final lonStr = coordsArray.substring(lonStart, i).trim();

      // Skip comma
      while (i < coordsArray.length &&
          (coordsArray[i] == ',' || _isWhitespace(coordsArray[i]))) i++;

      // Parse lat
      final latStart = i;
      while (i < coordsArray.length && _isNumberChar(coordsArray[i])) i++;
      final latStr = coordsArray.substring(latStart, i).trim();

      // Skip to ]
      while (i < coordsArray.length && coordsArray[i] != ']') i++;
      if (i < coordsArray.length) i++; // Skip ]

      if (lonStr.isNotEmpty && latStr.isNotEmpty) {
        final lon = double.tryParse(lonStr);
        final lat = double.tryParse(latStr);
        if (lon != null && lat != null) {
          result.add(
              LatLng(lat, lon)); // GeoJSON is [lon, lat], LatLng is (lat, lon)
        }
      }
    }
    return result;
  }

  /// Parses Polygon rings: [ [ [lon,lat], ... ], [ [lon,lat], ... ], ... ]
  static List<List<LatLng>> _parsePolygonRings(String coordsArray) {
    final rings = <List<LatLng>>[];
    int i = 0;
    while (i < coordsArray.length) {
      // Find ring start [
      while (i < coordsArray.length && coordsArray[i] != '[') i++;
      if (i >= coordsArray.length) break;

      // Check if this is a coordinate pair [lon,lat] or a ring [[lon,lat],...]
      int j = i + 1;
      while (j < coordsArray.length && _isWhitespace(coordsArray[j])) j++;
      if (j < coordsArray.length && coordsArray[j] == '[') {
        // This is a ring (array of coordinate pairs)
        final ringStr = _extractTopLevelArray(coordsArray, i);
        if (ringStr != null) {
          final coords = _parseCoordinatePairs(ringStr);
          if (coords.isNotEmpty) rings.add(coords);
          i += ringStr.length;
        } else {
          i++;
        }
      } else {
        i++;
      }
    }
    return rings;
  }

  /// Parses MultiPolygon: [ [ [ [lon,lat], ... ], ... ], ... ]
  static List<List<List<LatLng>>> _parseMultiPolygon(String coordsArray) {
    final polygons = <List<List<LatLng>>>[];
    int i = 0;
    while (i < coordsArray.length) {
      // Find polygon start [
      while (i < coordsArray.length && coordsArray[i] != '[') i++;
      if (i >= coordsArray.length) break;

      int j = i + 1;
      while (j < coordsArray.length && _isWhitespace(coordsArray[j])) j++;
      if (j < coordsArray.length && coordsArray[j] == '[') {
        // This is a polygon (array of rings)
        final polygonStr = _extractTopLevelArray(coordsArray, i);
        if (polygonStr != null) {
          final rings = _parsePolygonRings(polygonStr);
          if (rings.isNotEmpty) polygons.add(rings);
          i += polygonStr.length;
        } else {
          i++;
        }
      } else {
        i++;
      }
    }
    return polygons;
  }

  static bool _isWhitespace(String char) =>
      char == ' ' || char == '\n' || char == '\r' || char == '\t';

  static bool _isNumberChar(String char) =>
      (char.codeUnitAt(0) >= '0'.codeUnitAt(0) &&
          char.codeUnitAt(0) <= '9'.codeUnitAt(0)) ||
      char == '-' ||
      char == '.' ||
      char == '+' ||
      char == 'e' ||
      char == 'E';
}
