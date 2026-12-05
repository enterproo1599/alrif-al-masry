/// KMZ (zipped KML) parser.
///
/// KMZ files are ZIP archives containing a KML file (usually doc.kml) and
/// optionally referenced resources (images, models, etc.). This parser extracts
/// the KML content and delegates to [KmlParser].

library;

import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'kml_parser.dart';

/// Result of KMZ parsing.
class KmzParseResult {
  const KmzParseResult({
    required this.kmlResult,
    required this.archiveEntries,
    this.mainKmlEntryName,
    this.errors,
  });

  final KmlParseResult kmlResult;
  final List<ArchiveEntry> archiveEntries;
  final String? mainKmlEntryName;
  final List<String>? errors;

  int get featureCount => kmlResult.featureCount;
  int get errorCount => (kmlResult.errorCount) + (errors?.length ?? 0);
  bool get hasErrors => kmlResult.hasErrors || (errors?.isNotEmpty ?? false);
  List<String> get allErrors => [...kmlResult.errors, ...?errors];
}

/// Parses a KMZ file from bytes.
Future<KmzParseResult> parseKmzBytes(Uint8List bytes) async {
  final errors = <String>[];
  final archiveEntries = <ArchiveEntry>[];
  String? mainKmlEntryName;
  String? kmlContent;

  try {
    // Decode the ZIP archive
    final archive = ZipDecoder().decodeBytes(bytes);

    for (final entry in archive) {
      archiveEntries.add(entry);

      // Look for the main KML file (typically doc.kml or *.kml)
      if (entry.isFile && entry.name.toLowerCase().endsWith('.kml')) {
        mainKmlEntryName = entry.name;
        final content = entry.content as List<int>;
        kmlContent = String.fromCharCodes(content);
        break; // Use first KML file found
      }
    }

    if (kmlContent == null) {
      errors.add('No KML file found in KMZ archive');
      return KmzParseResult(
        kmlResult: KmlParseResult(
            features: [], errors: ['No KML file found in KMZ archive']),
        archiveEntries: archiveEntries,
        errors: errors,
      );
    }

    // Parse the extracted KML
    final kmlResult = KmlParser.parseString(kmlContent);

    return KmzParseResult(
      kmlResult: kmlResult,
      archiveEntries: archiveEntries,
      mainKmlEntryName: mainKmlEntryName,
      errors: errors.isEmpty ? null : errors,
    );
  } catch (e) {
    errors.add('KMZ parse error: $e');
    return KmzParseResult(
      kmlResult: KmlParseResult(features: [], errors: ['KMZ parse error: $e']),
      archiveEntries: archiveEntries,
      errors: errors,
    );
  }
}

/// Parses a KMZ file from a file path.
Future<KmzParseResult> parseKmzFile(String filePath) async {
  final file = File(filePath);
  if (!await file.exists()) {
    return KmzParseResult(
      kmlResult:
          KmlParseResult(features: [], errors: ['File not found: $filePath']),
      archiveEntries: [],
      errors: ['File not found: $filePath'],
    );
  }

  final bytes = await file.readAsBytes();
  return parseKmzBytes(bytes);
}

/// Extracts all KML files from a KMZ archive (for multiple KMLs).
Future<List<String>> extractAllKmlFromKmz(Uint8List bytes) async {
  final kmlContents = <String>[];

  try {
    final archive = ZipDecoder().decodeBytes(bytes);

    for (final entry in archive) {
      if (entry.isFile && entry.name.toLowerCase().endsWith('.kml')) {
        final content = entry.content as List<int>;
        kmlContents.add(String.fromCharCodes(content));
      }
    }
  } catch (e) {
    throw Exception('Failed to extract KML from KMZ: $e');
  }

  return kmlContents;
}

/// Parses all KML files in a KMZ and merges results.
Future<KmzParseResult> parseKmzAllKml(Uint8List bytes) async {
  final allErrors = <String>[];
  final allFeatures = <KmlFeature>[];
  String? documentName;
  String? documentDescription;
  final archiveEntries = <ArchiveEntry>[];

  try {
    final archive = ZipDecoder().decodeBytes(bytes);

    for (final entry in archive) {
      archiveEntries.add(entry);

      if (entry.isFile && entry.name.toLowerCase().endsWith('.kml')) {
        final content = entry.content as List<int>;
        final kmlString = String.fromCharCodes(content);
        final result = KmlParser.parseString(kmlString);

        allFeatures.addAll(result.features);
        allErrors.addAll(result.errors);

        // Use first document's metadata
        if (documentName == null && result.documentName != null) {
          documentName = result.documentName;
        }
        if (documentDescription == null && result.documentDescription != null) {
          documentDescription = result.documentDescription;
        }
      }
    }

    if (allFeatures.isEmpty && allErrors.isEmpty) {
      allErrors.add('No KML files found in KMZ archive');
    }

    return KmzParseResult(
      kmlResult: KmlParseResult(
        features: allFeatures,
        errors: allErrors,
        documentName: documentName,
        documentDescription: documentDescription,
      ),
      archiveEntries: archiveEntries,
      mainKmlEntryName: archiveEntries
          .where((e) => e.isFile && e.name.toLowerCase().endsWith('.kml'))
          .firstOrNull
          ?.name,
      errors: allErrors.isEmpty ? null : allErrors,
    );
  } catch (e) {
    allErrors.add('KMZ parse error: $e');
    return KmzParseResult(
      kmlResult: KmlParseResult(features: [], errors: allErrors),
      archiveEntries: archiveEntries,
      errors: allErrors,
    );
  }
}

/// Validates if a file is a valid KMZ by checking magic bytes.
bool isValidKmz(Uint8List bytes) {
  // ZIP magic bytes: PK\x03\x04 (local file header) or PK\x05\x06 (central directory) or PK\x07\x08 (archive extra)
  if (bytes.length < 4) return false;
  return bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07);
}

/// Validates if a file is a valid KML by checking XML declaration and KML root.
bool isValidKml(Uint8List bytes) {
  final content = String.fromCharCodes(bytes.take(500).toList()).trim();
  return content.startsWith('<?xml') && content.contains('<kml');
}

/// Detects file type from bytes.
enum KmlFileType { kmz, kml, unknown }

KmlFileType detectKmlFileType(Uint8List bytes) {
  if (isValidKmz(bytes)) return KmlFileType.kmz;
  if (isValidKml(bytes)) return KmlFileType.kml;
  return KmlFileType.unknown;
}

/// Unified parser that handles both KMZ and KML.
Future<KmzParseResult> parseKmlOrKmz(Uint8List bytes,
    {bool parseAllKml = false}) async {
  final type = detectKmlFileType(bytes);

  switch (type) {
    case KmlFileType.kmz:
      return parseAllKml ? parseKmzAllKml(bytes) : parseKmzBytes(bytes);
    case KmlFileType.kml:
      final kmlString = String.fromCharCodes(bytes);
      final kmlResult = KmlParser.parseString(kmlString);
      return KmzParseResult(
        kmlResult: kmlResult,
        archiveEntries: [],
        mainKmlEntryName: 'inline.kml',
      );
    case KmlFileType.unknown:
    default:
      return KmzParseResult(
        kmlResult: KmlParseResult(
            features: [],
            errors: ['Unknown file format: not a valid KML or KMZ']),
        archiveEntries: [],
        errors: ['Unknown file format: not a valid KML or KMZ'],
      );
  }
}
