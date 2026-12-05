import 'dart:io';
import 'dart:convert';

import 'package:excel/excel.dart';
import 'package:alrif_shared/alrif_shared.dart' show formatNumber;

/// Represents a column mapping from source file to target database field.
class ColumnMapping {
  const ColumnMapping({
    required this.sourceColumn,
    required this.targetField,
    this.transform,
    this.required = false,
  });

  final String sourceColumn;
  final String targetField;
  final String Function(String)? transform;
  final bool required;

  Map<String, dynamic> toJson() => {
        'sourceColumn': sourceColumn,
        'targetField': targetField,
        'required': required,
      };

  factory ColumnMapping.fromJson(Map<String, dynamic> json) => ColumnMapping(
        sourceColumn: json['sourceColumn'] as String,
        targetField: json['targetField'] as String,
        required: json['required'] as bool? ?? false,
      );
}

/// Represents an importable entity type.
enum ImportEntityType {
  roads('roads', 'الطرق'),
  stations('stations', 'المحطات'),
  workItems('work_items', 'بنود العمل'),
  layers('layers', 'الطبقات'),
  typicalSections('typical_sections', 'المقاطع النمطية'),
  boqItems('boq_items', 'بنود جدول الكميات'),
  basins('basins', 'الأحواض'),
  projects('projects', 'المشروعات');

  const ImportEntityType(this.tableName, this.arabicName);

  final String tableName;
  final String arabicName;
}

/// Target field definitions for each entity type.
class ImportTargetFields {
  static const Map<ImportEntityType, List<ImportField>> fields = {
    ImportEntityType.roads: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('project_id', 'معرف المشروع', true, type: FieldType.text),
      ImportField('axis_code', 'كود المحور', true, type: FieldType.text),
      ImportField('name_ar', 'الاسم بالعربي', false, type: FieldType.text),
      ImportField('name_en', 'الاسم بالإنجليزي', false, type: FieldType.text),
      ImportField('declared_length_m', 'الطول التصميمي (م)', false,
          type: FieldType.number),
      ImportField('geometry_json', 'هندسة JSON', false, type: FieldType.text),
      ImportField('crs_epsg', 'نظام الإسقاط (EPSG)', false,
          type: FieldType.integer, defaultValue: '32636'),
      ImportField('anchor_station_m', 'محطة الارتكاز (م)', false,
          type: FieldType.number, defaultValue: '0'),
      ImportField('anchor_point_json', 'نقطة الارتكاز JSON', false,
          type: FieldType.text),
      ImportField('company_id', 'معرف الشركة', false, type: FieldType.text),
    ],
    ImportEntityType.stations: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('road_id', 'معرف الطريق', true, type: FieldType.text),
      ImportField('station_m', 'المحطة (م)', true, type: FieldType.number),
      ImportField('station_label', 'تسمية المحطة', false, type: FieldType.text),
      ImportField('elevation_design', 'المنسوب التصميمي', false,
          type: FieldType.number),
      ImportField('elevation_actual', 'المنسوب الفعلي', false,
          type: FieldType.number),
      ImportField('offset_l', 'إزاحة يسار', false, type: FieldType.number),
      ImportField('offset_c', 'إزاحة وسط', false, type: FieldType.number),
      ImportField('offset_r', 'إزاحة يمين', false, type: FieldType.number),
    ],
    ImportEntityType.workItems: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('project_id', 'معرف المشروع', true, type: FieldType.text),
      ImportField('code', 'الكود', true, type: FieldType.text),
      ImportField('name_ar', 'الاسم بالعربي', true, type: FieldType.text),
      ImportField('name_en', 'الاسم بالإنجليزي', false, type: FieldType.text),
      ImportField('unit', 'الوحدة', true, type: FieldType.text),
      ImportField('quantity_basis', 'أساس الكمية', true, type: FieldType.text),
      ImportField('is_active', 'نشط', false,
          type: FieldType.boolean, defaultValue: 'true'),
    ],
    ImportEntityType.layers: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('project_id', 'معرف المشروع', true, type: FieldType.text),
      ImportField('work_item_id', 'معرف بند العمل', true, type: FieldType.text),
      ImportField('code', 'الكود', true, type: FieldType.text),
      ImportField('name_ar', 'الاسم بالعربي', true, type: FieldType.text),
      ImportField('name_en', 'الاسم بالإنجليزي', false, type: FieldType.text),
      ImportField('sequence', 'الترتيب', false,
          type: FieldType.integer, defaultValue: '1'),
      ImportField('compaction_pct', 'نسبة الاهداد المطلوبة (%)', false,
          type: FieldType.number, defaultValue: '95'),
      ImportField(
          'prerequisite_layer_ids', 'معرفات الطبقات السابقة (JSON)', false,
          type: FieldType.text),
    ],
    ImportEntityType.typicalSections: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('project_id', 'معرف المشروع', true, type: FieldType.text),
      ImportField('code', 'الكود', true, type: FieldType.text),
      ImportField('name_ar', 'الاسم بالعربي', true, type: FieldType.text),
      ImportField('layer_ids', 'معرفات الطبقات (JSON)', true,
          type: FieldType.text),
      ImportField('total_thickness_cm', 'السمك الكلي (سم)', false,
          type: FieldType.number),
    ],
    ImportEntityType.boqItems: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('project_id', 'معرف المشروع', true, type: FieldType.text),
      ImportField('road_id', 'معرف الطريق', false, type: FieldType.text),
      ImportField('work_item_id', 'معرف بند العمل', true, type: FieldType.text),
      ImportField('layer_id', 'معرف الطبقة', false, type: FieldType.text),
      ImportField('from_station_m', 'من محطة (م)', false,
          type: FieldType.number),
      ImportField('to_station_m', 'إلى محطة (م)', false,
          type: FieldType.number),
      ImportField('quantity', 'الكمية', true, type: FieldType.number),
      ImportField('unit', 'الوحدة', true, type: FieldType.text),
      ImportField('notes', 'ملاحظات', false, type: FieldType.text),
    ],
    ImportEntityType.basins: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('project_id', 'معرف المشروع', true, type: FieldType.text),
      ImportField('code', 'الكود', true, type: FieldType.text),
      ImportField('name_ar', 'الاسم بالعربي', true, type: FieldType.text),
      ImportField('type', 'النوع (6000/1000)', true, type: FieldType.text),
      ImportField('target_area_m2', 'المساحة المستهدفة (م2)', false,
          type: FieldType.number),
      ImportField('layer_depth_m', 'عمق الطبقة (م)', false,
          type: FieldType.number),
      ImportField('geometry_json', 'هندسة JSON', false, type: FieldType.text),
    ],
    ImportEntityType.projects: [
      ImportField('id', 'المعرف', true, type: FieldType.text),
      ImportField('code', 'الكود', true, type: FieldType.text),
      ImportField('name_ar', 'الاسم بالعربي', true, type: FieldType.text),
      ImportField('name_en', 'الاسم بالإنجليزي', false, type: FieldType.text),
      ImportField('declared_length_m', 'الطول التصميمي (م)', false,
          type: FieldType.number),
      ImportField('crs_epsg', 'نظام الإسقاط (EPSG)', false,
          type: FieldType.integer, defaultValue: '32636'),
      ImportField('station_interval_m', 'فاصل المحطات (م)', false,
          type: FieldType.number, defaultValue: '20'),
      ImportField('timezone', 'المنطقة الزمنية', false,
          type: FieldType.text, defaultValue: 'Africa/Cairo'),
    ],
  };

  static List<ImportField> getFields(ImportEntityType type) =>
      fields[type] ?? const [];
}

/// Definition of a target import field.
class ImportField {
  const ImportField(
    this.name,
    this.label,
    this.required, {
    this.type = FieldType.text,
    this.defaultValue,
    this.validationRegex,
  });

  final String name;
  final String label;
  final bool required;
  final FieldType type;
  final String? defaultValue;
  final String? validationRegex;

  String get displayLabel => required ? '$label *' : label;
}

/// Field data types for validation.
enum FieldType {
  text,
  number,
  integer,
  boolean,
  date,
  json,
}

/// Result of parsing an import file.
class ParsedImportData {
  const ParsedImportData({
    required this.headers,
    required this.rows,
    required this.sourceType,
    this.encoding = 'utf-8',
  });

  final List<String> headers;
  final List<List<String>> rows;
  final ImportSourceType sourceType;
  final String encoding;

  int get rowCount => rows.length;
  int get columnCount => headers.length;
}

/// Source file type for import.
enum ImportSourceType {
  csv,
  xlsx,
  xls,
}

/// Validation result for a row.
class RowValidationResult {
  const RowValidationResult({
    required this.rowIndex,
    required this.isValid,
    this.errors = const [],
    this.warnings = const [],
    this.mappedValues = const {},
  });

  final int rowIndex;
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;
  final Map<String, dynamic> mappedValues;

  bool get hasErrors => errors.isNotEmpty;
  bool get hasWarnings => warnings.isNotEmpty;
}

/// Complete import validation result.
class ImportValidationResult {
  const ImportValidationResult({
    required this.entityType,
    required this.totalRows,
    required this.validRows,
    required this.invalidRows,
    required this.rowResults,
    this.globalErrors = const [],
    this.globalWarnings = const [],
  });

  final ImportEntityType entityType;
  final int totalRows;
  final int validRows;
  final int invalidRows;
  final List<RowValidationResult> rowResults;
  final List<String> globalErrors;
  final List<String> globalWarnings;

  double get validityPercentage =>
      totalRows > 0 ? (validRows / totalRows * 100) : 0;

  bool get canImport => validRows > 0 && globalErrors.isEmpty;
}

/// Main data importer class for CSV/Excel files.
class DataImporter {
  /// Parses a CSV or Excel file and returns the headers and rows.
  static Future<ParsedImportData> parseFile(File file) async {
    final extension = file.path.split('.').last.toLowerCase();

    switch (extension) {
      case 'csv':
        return _parseCsv(file);
      case 'xlsx':
      case 'xls':
        return _parseExcel(file);
      default:
        throw ArgumentError('Unsupported file format: $extension');
    }
  }

  static Future<ParsedImportData> _parseCsv(File file) async {
    final content = await file.readAsString();
    final lines = const LineSplitter().convert(content).toList();

    if (lines.isEmpty) {
      return ParsedImportData(
        headers: [],
        rows: [],
        sourceType: ImportSourceType.csv,
      );
    }

    // Detect delimiter
    final firstLine = lines.first;
    String delimiter = ',';
    for (final d in [',', ';', '\t', '|']) {
      if (firstLine.split(d).length > firstLine.split(delimiter).length) {
        delimiter = d;
      }
    }

    final headers = firstLine.split(delimiter).map((h) => h.trim()).toList();
    final rows = lines
        .skip(1)
        .map((line) => line.split(delimiter).map((c) => c.trim()).toList())
        .where((row) => row.any((cell) => cell.isNotEmpty))
        .toList();

    return ParsedImportData(
      headers: headers,
      rows: rows,
      sourceType: ImportSourceType.csv,
    );
  }

  static Future<ParsedImportData> _parseExcel(File file) async {
    final bytes = await file.readAsBytes();
    final excel = Excel.decodeBytes(bytes);

    // Use the first sheet
    final sheetName = excel.tables.keys.first;
    final sheet = excel.tables[sheetName]!;

    if (sheet.maxRows == 0) {
      return ParsedImportData(
        headers: [],
        rows: [],
        sourceType: ImportSourceType.xlsx,
      );
    }

    final rows = sheet.rows;
    final headers =
        rows.first.map((cell) => cell?.value?.toString().trim() ?? '').toList();

    final dataRows = rows
        .skip(1)
        .map((row) =>
            row.map((cell) => cell?.value?.toString().trim() ?? '').toList())
        .where((row) => row.any((cell) => cell.isNotEmpty))
        .toList();

    return ParsedImportData(
      headers: headers,
      rows: dataRows,
      sourceType:
          extension == 'xls' ? ImportSourceType.xls : ImportSourceType.xlsx,
    );
  }

  /// Validates parsed data against target entity fields and column mappings.
  static ImportValidationResult validateImport({
    required ImportEntityType entityType,
    required ParsedImportData parsedData,
    required List<ColumnMapping> mappings,
    required String projectId,
  }) {
    final targetFields = ImportTargetFields.getFields(entityType);
    final requiredFields =
        targetFields.where((f) => f.required).map((f) => f.name).toSet();
    final mappedTargetFields = mappings.map((m) => m.targetField).toSet();

    final globalErrors = <String>[];
    final globalWarnings = <String>[];
    final rowResults = <RowValidationResult>[];
    int validRows = 0;
    int invalidRows = 0;

    // Check if all required fields are mapped
    final unmappedRequired =
        requiredFields.where((f) => !mappedTargetFields.contains(f)).toList();
    if (unmappedRequired.isNotEmpty) {
      globalErrors
          .add('الحقول المطلوبة غير محددة: ${unmappedRequired.join(', ')}');
    }

    // Validate each row
    for (int i = 0; i < parsedData.rows.length; i++) {
      final row = parsedData.rows[i];
      final errors = <String>[];
      final warnings = <String>[];
      final mappedValues = <String, dynamic>{};

      // Apply mappings
      for (final mapping in mappings) {
        final sourceIndex = parsedData.headers.indexOf(mapping.sourceColumn);
        if (sourceIndex == -1) {
          errors.add(
              'العمود المصدر "${mapping.sourceColumn}" غير موجود في الملف');
          continue;
        }

        if (sourceIndex >= row.length) {
          if (mapping.required) {
            errors.add('قيمة مطلوبة مفقودة لـ "${mapping.targetField}"');
          }
          continue;
        }

        var value = row[sourceIndex];

        // Apply transform if provided
        if (mapping.transform != null) {
          try {
            value = mapping.transform!(value);
          } catch (e) {
            errors.add('فشل تحويل "${mapping.targetField}": $e');
            continue;
          }
        }

        // Validate against target field type
        final targetField = targetFields.firstWhere(
          (f) => f.name == mapping.targetField,
          orElse: () => ImportField(mapping.targetField, '', false),
        );

        final validationError = _validateFieldValue(value, targetField);
        if (validationError != null) {
          errors.add(validationError);
        } else {
          mappedValues[mapping.targetField] =
              _convertValue(value, targetField.type);
        }
      }

      // Check for required fields not in mappings but with defaults
      for (final field in targetFields) {
        if (field.required && !mappedValues.containsKey(field.name)) {
          if (field.defaultValue != null) {
            mappedValues[field.name] =
                _convertValue(field.defaultValue!, field.type);
            warnings.add('استخدام القيمة الافتراضية لـ "${field.name}"');
          } else if (!mappedTargetFields.contains(field.name)) {
            errors.add('الحقل المطلوب "${field.name}" غير محدد');
          }
        }
      }

      // Add project_id if not mapped
      if (entityType != ImportEntityType.projects &&
          !mappedValues.containsKey('project_id')) {
        mappedValues['project_id'] = projectId;
      }

      final isValid = errors.isEmpty;
      if (isValid) {
        validRows++;
      } else {
        invalidRows++;
      }

      rowResults.add(RowValidationResult(
        rowIndex: i,
        isValid: isValid,
        errors: errors,
        warnings: warnings,
        mappedValues: mappedValues,
      ));
    }

    return ImportValidationResult(
      entityType: entityType,
      totalRows: parsedData.rows.length,
      validRows: validRows,
      invalidRows: invalidRows,
      rowResults: rowResults,
      globalErrors: globalErrors,
      globalWarnings: globalWarnings,
    );
  }

  static String? _validateFieldValue(String value, ImportField field) {
    if (value.isEmpty) {
      if (field.required) return 'الحقل "${field.label}" مطلوب';
      return null;
    }

    switch (field.type) {
      case FieldType.number:
        if (double.tryParse(value) == null) {
          return 'القيمة "${value}" ليست رقمًا صحيحًا لـ "${field.label}"';
        }
        break;
      case FieldType.integer:
        if (int.tryParse(value) == null) {
          return 'القيمة "${value}" ليست عددًا صحيحًا لـ "${field.label}"';
        }
        break;
      case FieldType.boolean:
        final lower = value.toLowerCase();
        if (!['true', 'false', '1', '0', 'yes', 'no', 'نعم', 'لا']
            .contains(lower)) {
          return 'القيمة "${value}" ليست قيمة منطقية لـ "${field.label}"';
        }
        break;
      case FieldType.json:
        try {
          jsonDecode(value);
        } catch (_) {
          return 'القيمة "${value}" ليست JSON صالحًا لـ "${field.label}"';
        }
        break;
      case FieldType.date:
        // Try common date formats
        if (DateTime.tryParse(value) == null) {
          return 'القيمة "${value}" ليست تاريخًا صحيحًا لـ "${field.label}"';
        }
        break;
      case FieldType.text:
        if (field.validationRegex != null) {
          final regex = RegExp(field.validationRegex!);
          if (!regex.hasMatch(value)) {
            return 'القيمة "${value}" لا تتطابق مع النمط المطلوب لـ "${field.label}"';
          }
        }
        break;
    }

    return null;
  }

  static dynamic _convertValue(String value, FieldType type) {
    switch (type) {
      case FieldType.number:
        return double.tryParse(value) ?? 0.0;
      case FieldType.integer:
        return int.tryParse(value) ?? 0;
      case FieldType.boolean:
        final lower = value.toLowerCase();
        return ['true', '1', 'yes', 'نعم'].contains(lower);
      case FieldType.json:
        try {
          return jsonDecode(value);
        } catch (_) {
          return value;
        }
      case FieldType.date:
        return DateTime.tryParse(value) ?? DateTime.now();
      case FieldType.text:
        return value;
    }
  }

  /// Generates a template CSV for the given entity type.
  static String generateTemplate(ImportEntityType entityType) {
    final fields = ImportTargetFields.getFields(entityType);
    final headers = fields.map((f) => f.name).join(',');
    final exampleRow = fields.map((f) {
      switch (f.type) {
        case FieldType.text:
          return f.defaultValue ?? 'مثال_${f.name}';
        case FieldType.number:
          return f.defaultValue ?? '0.0';
        case FieldType.integer:
          return f.defaultValue ?? '1';
        case FieldType.boolean:
          return f.defaultValue ?? 'true';
        case FieldType.json:
          return f.defaultValue ?? '{}';
        case FieldType.date:
          return f.defaultValue ??
              DateTime.now().toIso8601String().split('T').first;
      }
    }).join(',');
    return '$headers\n$exampleRow';
  }
}

/// Import audit log entry.
class ImportAuditEntry {
  ImportAuditEntry({
    required this.id,
    required this.timestamp,
    required this.entityType,
    required this.fileName,
    required this.totalRows,
    required this.importedRows,
    required this.failedRows,
    required this.userId,
    this.notes,
  });

  final String id;
  final DateTime timestamp;
  final ImportEntityType entityType;
  final String fileName;
  final int totalRows;
  final int importedRows;
  final int failedRows;
  final String userId;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'entityType': entityType.name,
        'fileName': fileName,
        'totalRows': totalRows,
        'importedRows': importedRows,
        'failedRows': failedRows,
        'userId': userId,
        'notes': notes,
      };

  factory ImportAuditEntry.fromJson(Map<String, dynamic> json) =>
      ImportAuditEntry(
        id: json['id'] as String,
        timestamp: DateTime.parse(json['timestamp'] as String),
        entityType:
            ImportEntityType.values.byName(json['entityType'] as String),
        fileName: json['fileName'] as String,
        totalRows: json['totalRows'] as int,
        importedRows: json['importedRows'] as int,
        failedRows: json['failedRows'] as int,
        userId: json['userId'] as String,
        notes: json['notes'] as String?,
      );
}
