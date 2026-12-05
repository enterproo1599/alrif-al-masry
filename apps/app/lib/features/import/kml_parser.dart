/// KML/XML parser for extracting geometry features from KML files.
///
/// Parses KML (Keyhole Markup Language) XML and extracts:
/// - Placemarks with Point, LineString, Polygon geometries
/// - ExtendedData attributes
/// - Name, description, style references
/// - Coordinates in WGS84 (EPSG:4326) lon,lat,alt order

library;

import 'dart:convert';
import 'package:xml/xml.dart';
import 'geometry_feature.dart';

/// Parsed KML feature with geometry and properties.
class KmlFeature {
  const KmlFeature({
    required this.id,
    required this.name,
    this.description,
    required this.geometryType,
    required this.coordinates,
    required this.attributes,
    this.styleUrl,
  });

  final String id;
  final String? name;
  final String? description;
  final String
      geometryType; // 'Point', 'LineString', 'Polygon', 'MultiGeometry'
  final List<List<double>> coordinates; // [lon, lat, alt?] arrays
  final Map<String, dynamic> attributes; // ExtendedData + basic properties
  final String? styleUrl;

  /// Converts to an [ImportedGeometryFeature] for storage.
  ImportedGeometryFeature toImportedFeature({
    required String projectId,
    required String createdBy,
    String? sourceFileId,
    String? roadId,
  }) {
    // Convert KML coordinates to GeoJSON-like structure
    final geometry = _toGeoJsonGeometry();

    return ImportedGeometryFeature(
      id: id.isEmpty ? _generateId() : id,
      projectId: projectId,
      roadId: roadId,
      featureType: _mapGeometryType(geometryType),
      geometry: geometry,
      attributes: attributes,
      sourceFileId: sourceFileId,
      createdBy: createdBy,
      createdAt: DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> _toGeoJsonGeometry() {
    switch (geometryType) {
      case 'Point':
        if (coordinates.isEmpty) return {'type': 'Point', 'coordinates': []};
        final coord = coordinates.first;
        return {
          'type': 'Point',
          'coordinates': coord.length >= 3
              ? [coord[0], coord[1], coord[2]]
              : [coord[0], coord[1]]
        };

      case 'LineString':
        return {
          'type': 'LineString',
          'coordinates': coordinates
              .map((c) => c.length >= 3 ? [c[0], c[1], c[2]] : [c[0], c[1]])
              .toList()
        };

      case 'Polygon':
        // KML polygons: first ring = outer boundary, rest = holes
        return {
          'type': 'Polygon',
          'coordinates': [
            coordinates
                .map((c) => c.length >= 3 ? [c[0], c[1], c[2]] : [c[0], c[1]])
                .toList()
          ]
        };

      case 'MultiGeometry':
        // For MultiGeometry, we store as GeometryCollection
        return {
          'type': 'GeometryCollection',
          'geometries': _splitMultiGeometry()
        };

      default:
        return {'type': 'GeometryCollection', 'geometries': []};
    }
  }

  List<Map<String, dynamic>> _splitMultiGeometry() {
    // This is a simplified split - in reality MultiGeometry would have nested geometries
    // For now, treat as LineString if multiple coordinate sets
    if (coordinates.length > 1) {
      return coordinates
          .map((c) => {
                'type': 'LineString',
                'coordinates': c.length >= 3 ? [c[0], c[1], c[2]] : [c[0], c[1]]
              })
          .toList();
    }
    return [];
  }

  String _mapGeometryType(String kmlType) {
    switch (kmlType) {
      case 'Point':
        return 'POINT';
      case 'LineString':
        return 'LINE';
      case 'Polygon':
        return 'POLYGON';
      case 'MultiGeometry':
        return 'LINE'; // Default fallback
      default:
        return 'POINT';
    }
  }

  String _generateId() {
    return 'kml_${DateTime.now().microsecondsSinceEpoch}_${name?.hashCode ?? 0}';
  }
}

/// Result of KML parsing.
class KmlParseResult {
  const KmlParseResult({
    required this.features,
    required this.errors,
    this.documentName,
    this.documentDescription,
  });

  final List<KmlFeature> features;
  final List<String> errors;
  final String? documentName;
  final String? documentDescription;

  int get featureCount => features.length;
  int get errorCount => errors.length;
  bool get hasErrors => errors.isNotEmpty;
}

/// Main KML parser entry point.
class KmlParser {
  static const _kmlNamespace = 'http://www.opengis.net/kml/2.2';
  static const _gxNamespace = 'http://www.google.com/kml/ext/2.2';

  /// Parses KML from XML string.
  static KmlParseResult parseString(String xmlString, {String? sourceFileId}) {
    final errors = <String>[];
    final features = <KmlFeature>[];
    String? documentName;
    String? documentDescription;

    try {
      final document = XmlDocument.parse(xmlString);
      final kmlElement = document.rootElement;

      // Extract document-level metadata
      documentName = _findText(kmlElement, 'name');
      documentDescription = _findText(kmlElement, 'description');

      // Find all Placemark elements (anywhere in the document)
      final placemarks = kmlElement.findAllElements('Placemark');

      for (final placemark in placemarks) {
        try {
          final feature = _parsePlacemark(placemark);
          if (feature != null) {
            features.add(feature);
          }
        } catch (e) {
          errors.add('Failed to parse placemark: $e');
        }
      }

      // Also check for Features directly under Document/Folder
      final folders = kmlElement.findAllElements('Folder');
      for (final folder in folders) {
        final folderPlacemarks = folder.findAllElements('Placemark');
        for (final placemark in folderPlacemarks) {
          try {
            final feature = _parsePlacemark(placemark);
            if (feature != null) {
              features.add(feature);
            }
          } catch (e) {
            errors.add('Failed to parse folder placemark: $e');
          }
        }
      }
    } catch (e) {
      errors.add('XML parse error: $e');
    }

    return KmlParseResult(
      features: features,
      errors: errors,
      documentName: documentName,
      documentDescription: documentDescription,
    );
  }

  /// Parses a single Placemark element.
  static KmlFeature? _parsePlacemark(XmlElement placemark) {
    final id = placemark.getAttribute('id') ?? '';
    final name = _findText(placemark, 'name');
    final description = _findText(placemark, 'description');
    final styleUrl = _findText(placemark, 'styleUrl');

    // Parse ExtendedData
    final attributes = <String, dynamic>{};
    final extendedData = placemark.findElements('ExtendedData').firstOrNull;
    if (extendedData != null) {
      _parseExtendedData(extendedData, attributes);
    }

    // Add basic properties to attributes
    if (name != null) attributes['name'] = name;
    if (description != null) attributes['description'] = description;
    if (styleUrl != null) attributes['styleUrl'] = styleUrl;

    // Parse geometry - check for Point, LineString, Polygon, MultiGeometry
    String geometryType = 'Unknown';
    final coordinates = <List<double>>[];

    // Point
    final point = placemark.findElements('Point').firstOrNull;
    if (point != null) {
      geometryType = 'Point';
      final coordText = _findText(point, 'coordinates');
      if (coordText != null) {
        coordinates.addAll(_parseCoordinates(coordText));
      }
    }

    // LineString
    final lineString = placemark.findElements('LineString').firstOrNull;
    if (lineString != null) {
      geometryType = 'LineString';
      final coordText = _findText(lineString, 'coordinates');
      if (coordText != null) {
        coordinates.addAll(_parseCoordinates(coordText));
      }
    }

    // Polygon
    final polygon = placemark.findElements('Polygon').firstOrNull;
    if (polygon != null) {
      geometryType = 'Polygon';
      // Outer boundary
      final outer = polygon.findElements('outerBoundaryIs').firstOrNull;
      if (outer != null) {
        final linearRing = outer.findElements('LinearRing').firstOrNull;
        if (linearRing != null) {
          final coordText = _findText(linearRing, 'coordinates');
          if (coordText != null) {
            coordinates.addAll(_parseCoordinates(coordText));
          }
        }
      }
      // Inner boundaries (holes)
      final inners = polygon.findAllElements('innerBoundaryIs');
      for (final inner in inners) {
        final linearRing = inner.findElements('LinearRing').firstOrNull;
        if (linearRing != null) {
          final coordText = _findText(linearRing, 'coordinates');
          if (coordText != null) {
            // For simplicity, we append inner rings to coordinates
            // In full GeoJSON they'd be separate arrays
            coordinates.addAll(_parseCoordinates(coordText));
          }
        }
      }
    }

    // MultiGeometry
    final multiGeometry = placemark.findElements('MultiGeometry').firstOrNull;
    if (multiGeometry != null) {
      geometryType = 'MultiGeometry';
      // Parse nested geometries
      final nestedPoints = multiGeometry.findAllElements('Point');
      for (final p in nestedPoints) {
        final coordText = _findText(p, 'coordinates');
        if (coordText != null) {
          coordinates.addAll(_parseCoordinates(coordText));
        }
      }
      final nestedLines = multiGeometry.findAllElements('LineString');
      for (final l in nestedLines) {
        final coordText = _findText(l, 'coordinates');
        if (coordText != null) {
          coordinates.addAll(_parseCoordinates(coordText));
        }
      }
      final nestedPolys = multiGeometry.findAllElements('Polygon');
      for (final poly in nestedPolys) {
        final outer = poly.findElements('outerBoundaryIs').firstOrNull;
        if (outer != null) {
          final linearRing = outer.findElements('LinearRing').firstOrNull;
          if (linearRing != null) {
            final coordText = _findText(linearRing, 'coordinates');
            if (coordText != null) {
              coordinates.addAll(_parseCoordinates(coordText));
            }
          }
        }
      }
    }

    if (coordinates.isEmpty && geometryType == 'Unknown') {
      return null; // No geometry found
    }

    return KmlFeature(
      id: id,
      name: name,
      description: description,
      geometryType: geometryType,
      coordinates: coordinates,
      attributes: attributes,
      styleUrl: styleUrl,
    );
  }

  /// Parses ExtendedData into a flat attribute map.
  static void _parseExtendedData(
      XmlElement extendedData, Map<String, dynamic> attributes) {
    // SchemaData
    for (final schemaData in extendedData.findAllElements('SchemaData')) {
      for (final simpleData in schemaData.findAllElements('SimpleData')) {
        final name = simpleData.getAttribute('name');
        if (name != null) {
          final value = simpleData.text.trim();
          attributes[name] = _tryParseValue(value);
        }
      }
    }

    // Data elements (untyped)
    for (final data in extendedData.findAllElements('Data')) {
      final name = data.getAttribute('name');
      if (name != null) {
        final value = _findText(data, 'value') ?? '';
        attributes[name] = _tryParseValue(value);
      }
    }
  }

  /// Attempts to parse a string value into a Dart type.
  static dynamic _tryParseValue(String value) {
    if (value.isEmpty) return value;
    // Try int
    final intVal = int.tryParse(value);
    if (intVal != null) return intVal;
    // Try double
    final doubleVal = double.tryParse(value);
    if (doubleVal != null) return doubleVal;
    // Try bool
    if (value.toLowerCase() == 'true') return true;
    if (value.toLowerCase() == 'false') return false;
    return value;
  }

  /// Parses KML coordinate string into list of [lon, lat, alt?] arrays.
  static List<List<double>> _parseCoordinates(String coordText) {
    final coords = <List<double>>[];
    final parts = coordText.trim().split(RegExp(r'\s+'));
    for (final part in parts) {
      if (part.trim().isEmpty) continue;
      final components = part.split(',');
      if (components.length >= 2) {
        final lon = double.tryParse(components[0]);
        final lat = double.tryParse(components[1]);
        if (lon != null && lat != null) {
          if (components.length >= 3) {
            final alt = double.tryParse(components[2]);
            if (alt != null) {
              coords.add([lon, lat, alt]);
            } else {
              coords.add([lon, lat]);
            }
          } else {
            coords.add([lon, lat]);
          }
        }
      }
    }
    return coords;
  }

  /// Helper to find text content of a child element.
  static String? _findText(XmlElement parent, String childName) {
    final child = parent.findElements(childName).firstOrNull;
    return child?.text.trim().isNotEmpty == true ? child!.text.trim() : null;
  }
}

/// Parses KML from bytes (UTF-8).
KmlParseResult parseKmlBytes(List<int> bytes) {
  final xmlString = utf8.decode(bytes);
  return KmlParser.parseString(xmlString);
}
