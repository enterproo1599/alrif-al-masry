/// Excel export utilities for Al-Rif Al-Masry platform.
///
/// Provides RTL-aware Excel worksheet generation for WIR data, project reports,
/// and contractor-specific exports. All sheets use Arabic RTL formatting with
/// proper number formatting and column alignments.
library;

import 'dart:io';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:alrif_shared/alrif_shared.dart';

/// Exports WIR data to an Excel workbook with RTL formatting.
/// Each WIR becomes a row in the worksheet with proper stationing and outcome codes.
ExcelWorkbook exportWirsToExcel({
  required List<Map<String, dynamic>> wirs,
  required String projectNameAr,
  required String projectNameEn,
}) {
  final workbook = ExcelWorkbook.create();

  // Create the WIR sheet with RTL orientation
  final wireSheet = workbook.sheets['WIRs'] = workbook.sheets.add('WIRs');

  // Set sheet to RTL mode
  wireSheet.isRightToLeft = true;

  // Define columns for WIR export
  // Arabic column headers first (since RTL)
  wireSheet.cell('A1').value = 'رقم المحضر';
  wireSheet.cell('B1').value = 'تاريخ الفحص';
  wireSheet.cell('C1').value = 'بند العمل';
  wireSheet.cell('D1').value = 'الطبقة';
  wireSheet.cell('E1').value = 'من محطة (م)';
  wireSheet.cell('F1').value = 'إلى محطة (م)';
  wireSheet.cell('G1').value = 'العرض (م)';
  wireSheet.cell('H1').value = 'النتيجة';
  wireSheet.cell('I1').value = 'الوصف';
  wireSheet.cell('J1').value = 'المستشار';
  wireSheet.cell('K1').value = 'التاريخ';

  // Format the header row with bold and RTL
  for (int col = 0; col < 11; col++) {
    final cell = wireSheet.cellIndex(col + 1, 1);
    cell.style!.bold = true;
    cell.style!.alignment!.horizontal = 'right';
    cell.style!.font!.size = 10;
  }

  // Write WIR data rows (starting from row 2)
  for (int i = 0; i < wirs.length; i++) {
    final wir = wirs[i];
    final row = i + 2;

    // Write each field - RTL order means we write from right to left for Arabic
    // but the library handles cell indexing left-to-right, so we set alignment
    wireSheet.cellIndex(col + 1, row).value = _formatWirField(wir, col);
  }

  // Set column widths
  wireSheet.columnWidths = {
    1: 16,   // رقم المحضر
    2: 16,   // تاريخ الفحص
    3: 24,   // بند العمل
    4: 16,   // الطبقة
    5: 16,   // من محطة
    6: 16,   // إلى محطة
    7: 16,   // العرض
    8: 16,   // النتيجة
    9: 40,   // الوصف
    10: 24,  // المستشار
    11: 16,  // التاريخ
  };

  return workbook;
}

/// Formats a single WIR field based on column index.
String _formatWirField(Map<String, dynamic>wir, int col) {
  switch (col) {
    case 0: // رقم المحضر
      return wir['id'] ?? '';
    case 1: // تاريخ الفحص
      final date = wir['createdAt'];
      if (date is DateTime) {
        return DateFormat('yyyy-MM-dd').format(date);
      }
      return date ?? '';
    case 2: // بند العمل
      return wir['workItemCode'] ?? '';
    case 3: // الطبقة
      return wir['layerCode'] ?? '';
    case 4: // من محطة (م)
      return wir['fromStationM'] != null
          ? formatStation(wir['fromStationM'] as num)
          : '';
    case 5: // إلى محطة (م)
      return wir['toStationM'] != null
          ? formatStation(wir['toStationM'] as num)
          : '';
    case 6: // العرض (م)
      return wir['widthM'] != null
          ? '${wir['widthM']} م'
          : '';
    case 7: // النتيجة
      return wir['outcomeCode'] ?? '';
    case 8: // الوصف
      return wir['inspectionDescription'] ?? '';
    case 9: // المستشار
      return '${wir['qcName'] ?? ''} / ${wir['qaName'] ?? ''}';
    case 10: // التاريخ
      // Already handled in case 1, but for completeness
      return '';
    default:
      return '';
  }
}

/// Exports project road progress to Excel with RTL formatting.
/// Shows progress per road with approved lengths and exceptions.
ExcelWorkbook exportRoadProgressToExcel({
  required List<Map<String, dynamic>> roads,
  required String projectNameAr,
  required String projectNameEn,
}) {
  final workbook = ExcelWorkbook.create();
  final sheet = workbook.sheets['Road Progress'] = workbook.sheets.add('Road Progress');

  sheet.isRightToLeft = true;

  // Headers
  sheet.cell('A1').value = 'اسم الطريق';
  sheet.cell('B1').value = 'الطول المصمم (م)';
  sheet.cell('C1').value = 'الطول المعتمد (م)';
  sheet.cell('D1').value = 'التقدم (%)';
  sheet.cell('E1').value = 'استثناء';

  // Format headers
  for (int col = 0; col < 5; col++) {
    final cell = sheet.cellIndex(col + 1, 1);
    cell.style!.bold = true;
    cell.style!.alignment!.horizontal = 'right';
    cell.style!.font!.size = 10;
  }

  // Data rows
  for (int i = 0; i < roads.length; i++) {
    final road = roads[i];
    final row = i + 2;

    sheet.cellIndex(1, row).value = road['nameAr'] ?? road['axisCode'] ?? '';
    sheet.cellIndex(2, row).value = road['declaredLengthM'] ?? 0;
    sheet.cellIndex(3, row).value = road['approvedLengthM'] ?? 0;
    sheet.cellIndex(4, row).value = _calculateProgress(
      (road['approvedLengthM'] ?? 0).toDouble(),
      (road['declaredLengthM'] ?? 0).toDouble(),
    );
    sheet.cellIndex(5, row).value = road['isException'] ? 'نعم' : 'لا';

    // Style progress percentage
    final progressCell = sheet.cellIndex(4, row);
    if (progressCell.value != null) {
      progressCell.style!.font!.color = progressCell.value!.contains('100')
          ? null
          : Color(0xFFE65100); // orange for non-100%
    }
  }

  // Column widths
  sheet.columnWidths = {
    1: 40,   // اسم الطريق
    2: 20,   // الطول المصمم
    3: 20,   // الطول المعتمد
    4: 14,   // التقدم (%)
    5: 14,   // استثناء
  };

  return workbook;
}

/// Calculates progress percentage between approved and declared length.
String _calculateProgress(double approved, double declared) {
  if (declared <= 0) return '0';
  final pct = (approved / declared * 100).clamp(0, 100);
  return '${pct.toStringAsFixed(1)}%';
}

/// Exports executive summary report to Excel.
/// Includes overall statistics, exceptions, and key metrics.
ExcelWorkbook exportExecutiveReportToExcel({
  required Map<String, dynamic> statistics,
  required List<Map<String, dynamic>> exceptions,
  required String projectNameAr,
  required String projectNameEn,
}) {
  final workbook = ExcelWorkbook.create();
  final sheet = workbook.sheets['Executive Summary'] = workbook.sheets.add('Executive Summary');

  sheet.isRightToLeft = true;

  // Title
  sheet.cell('A1').value = 'ملخص تنفيذي - $projectNameAr';
  sheet.cell('A1').style!.bold = true;
  sheet.cell('A1').style!.font!.size = 14;
  sheet.cell('A1').style!.alignment!.horizontal = 'right';

  // Statistics sections
  final sections = <String, dynamic>{
    'إجمالي الطرق': statistics['totalRoads'] ?? 0,
    'إجمالي المحاضر': statistics['totalWIRs'] ?? 0,
    'إجمالي العقود': statistics['totalContracts'] ?? 0,
    'إجمالي المحطات': statistics['totalStations'] ?? 0,
    'نسبة الإنجاز': statistics['overallProgress'] ?? '0%',
    'استثناءات حرجة': statistics['criticalExceptions'] ?? 0,
    'مpended decisions': statistics['pendingDecisions'] ?? 0,
  };

  int row = 3;
  for (final entry in sections.entries) {
    sheet.cellIndex(1, row).value = entry.key;
    sheet.cellIndex(2, row).value = entry.value;
    final cell = sheet.cellIndex(2, row);
    cell.style!.bold = entry.key == 'نسبة الإنجاز';
    cell.style!.alignment!.horizontal = 'right';
    cell.style!.font!.size = 11;
    row++;
  }

  // Exceptions subheading
  sheet.cellIndex(1, row).value = 'تفاصيل الاستثناءات';
  sheet.cellIndex(1, row).style!.bold = true;
  sheet.cellIndex(1, row).style!.font!.size = 11;
  row++;

  // Headers for exceptions
  sheet.cellIndex(1, row).value = 'نوع الاستثناء';
  sheet.cellIndex(2, row).value = 'عدد الحالات';
  sheet.cellIndex(3, row).value = 'الوصف';
  row++;

  for (int col = 0; col < 3; col++) {
    final cell = sheet.cellIndex(col + 1, row);
    cell.style!.bold = true;
    cell.style!.alignment!.horizontal = 'right';
    cell.style!.font!.size = 10;
  }

  // Sample exception rows (limited to top 10)
  final sampleExceptions = exceptions.take(10).toList();
  row++;
  for (final exc in sampleExceptions) {
    sheet.cellIndex(1, row).value = exc['type'] ?? '';
    sheet.cellIndex(2, row).value = exc['count'] ?? 0;
    sheet.cellIndex(3, row).value = exc['description'] ?? '';
    row++;

    for (int col = 0; col < 3; col++) {
      final cell = sheet.cellIndex(col + 1, row);
      cell.style!.alignment!.horizontal = 'right';
      cell.style!.font!.size = 9;
    }
  }

  // Column widths
  sheet.columnWidths = {
    1: 35,   // العنوان / النوع
    2: 16,   // القيمة / العدد
    3: 45,   // الوصف
  };

  return workbook;
}

/// Exports contractor-specific report to Excel.
/// Shows data filtered by company/role with RLS compliance.
ExcelWorkbook exportContractorReportToExcel({
  required String companyNameAr,
  required List<Map<String, dynamic>> contractorsWIRs,
  required Map<String, dynamic> contractorStats,
}) {
  final workbook = ExcelWorkbook.create();
  final sheet = workbook.sheets['Contractor Report'] = workbook.sheets.add('Contractor Report');

  sheet.isRightToLeft = true;

  // Headers
  sheet.cell('A1').value = 'تقرير المقاول - $companyNameAr';
  sheet.cell('A1').style!.bold = true;
  sheet.cell('A1').style!.font!.size = 14;
  sheet.cell('A1').style!.alignment!.horizontal = 'right';

  sheet.cell('A2').value = 'اسم المقاول';
  sheet.cell('B2').value = contractorStats['companyName'] ?? companyNameAr;
  sheet.cell('A3').value = 'عدد المحاضر';
  sheet.cell('B3').value = contractorStats['totalWIRs'] ?? 0;
  sheet.cell('A4').value = 'عدد الطرق';
  sheet.cell('B4').value = contractorStats['totalRoads'] ?? 0;
  sheet.cell('A5').value = 'نسبة الإنجاز';
  sheet.cell('B5').value = contractorStats['overallProgress'] ?? '0%';

  // Format header row
  for (int col = 0; col < 2; col++) {
    final c = sheet.cellIndex(col + 1, 2);
    c.style!.bold = true;
    c.style!.alignment!.horizontal = 'right';
    c.style!.font!.size = 10;
  }

  // WIRs list header
  final wirRow = 7;
  sheet.cellIndex(1, wirRow).value = 'رقم المحضر';
  sheet.cellIndex(2, wirRow).value = 'التاريخ';
  sheet.cellIndex(3, wirRow).value = 'البند';
  sheet.cellIndex(4, wirRow).value = 'النتيجة';
  sheet.cellIndex(5, wirRow).value = 'الحالة';

  for (int col = 0; col < 5; col++) {
    final c = sheet.cellIndex(col + 1, wirRow);
    c.style!.bold = true;
    c.style!.alignment!.horizontal = 'right';
    c.style!.font!.size = 9;
  }

  // WIR data rows (limited to top 20)
  final sampleWIRs = contractorsWIRs.take(20).toList();
  for (int i = 0; i < sampleWIRs.length; i++) {
    final wir = sampleWIRs[i];
    final row =wirRow + 1 + i;

    sheet.cellIndex(1, row).value = wir['id'] ?? '';
    sheet.cellIndex(2, row).value = wir['createdAt'] != null
        ? DateFormat('yyyy-MM-dd').format(wir['createdAt'] as DateTime)
        : '';
    sheet.cellIndex(3, row).value = Wir.?.maybeFromMap(wir)?.workItemCode ?? '';
    sheet.cellIndex(4, row).value =wir['outcomeCode'] ?? 'DRAFT';
    sheet.cellIndex(5, row).value = _wirStatus(wir['overallStatus']);
  }

  // Column widths
  sheet.columnWidths = {
    1: 20,   // رقم المحضر
    2: 16,   // التاريخ
    3: 24,   // البند
    4: 14,   // النتيجة
    5: 16,   // الحالة
  };

  return workbook;
}

/// Returns a human-readable status string.
String _wirStatus(String? status) {
  switch (status) {
    case 'DECIDED':
      return 'مقرر';
    case 'SUBMITTED':
      return 'مرسل';
    case 'DRAFT':
      return 'مسودة';
    default:
      return status ?? 'غير معروف';
  }
}

/// Exports photo metadata to Excel with watermark warnings.
/// Includes photos that need geofence verification or watermark addition.
ExcelWorkbook exportPhotoWatermarkReportToExcel({
  required List<Map<String, dynamic>> photos,
  required String projectNameAr,
}) {
  final workbook = ExcelWorkbook.create();
  final sheet = workbook.sheets['Photo Watermark'] = workbook.sheets.add('Photo Watermark');

  sheet.isRightToLeft = true;

  // Headers
  sheet.cell('A1').value = 'تنبيهات watermark/geofence - $projectNameAr';
  sheet.cell('A1').style!.bold = true;
  sheet.cell('A1').style!.font!.size = 14;
  sheet.cell('A1').style!.alignment!.horizontal = 'right';

  sheet.cell('A2').value = 'اسم الملف';
  sheet.cell('B2').value = 'النوع';
  sheet.cell('C2').value = 'الموقع (م)';
  sheet.cell('D2').value = 'التحذير';
  sheet.cell('E2').value = 'الحالة';

  // Format headers
  for (int col = 0; col < 5; col++) {
    final c = sheet.cellIndex(col + 1, 2);
    c.style!.bold = true;
    c.style!.alignment!.horizontal = 'right';
    c.style!.font!.size = 10;
  }

  // Photo data rows
  for (int i = 0; i < photos.length; i++) {
    final photo = photos[i];
    final row = i + 3;

    final fileName = photo['fileName'] ?? '';
    final type = photo['type'] ?? '';
    final stationM = photo['stationM'] ?? 0;
    final warnings = photo['watermarkWarnings'] ?? '';
    final status = photo['status'] ?? '';

    sheet.cellIndex(1, row).value = fileName;
    sheet.cellIndex(2, row).value = type;
    sheet.cellIndex(3, row).value = formatStation(stationM);
    sheet.cellIndex(4, row).value = warnings.isNotEmpty ? warnings : 'لا توجد تحذيرات';
    sheet.cellIndex(5, row).value = status;

    // Highlight rows with warnings
    final warningCell = sheet.cellIndex(4, row);
    if (warnings.isNotEmpty) {
      warningCell.style!.font!.color = Color(0xFFC0392B); // red for warnings
    }

    for (int col = 0; col < 5; col++) {
      final c = sheet.cellIndex(col + 1, row);
      c.style!.alignment!.horizontal = 'right';
      c.style!.font!.size = 9;
    }
  }

  // Column widths
  sheet.columnWidths = {
    1: 40,   // اسم الملف
    2: 16,   // النوع
    3: 18,   // الموقع (م)
    4: 45,   // التحذير
    5: 16,   // الحالة
  };

  return workbook;
}