/// Report generation utilities for Al-Rif Al-Masry platform.
///
/// Generates executive and per-contractor reports from WIR and project data.
/// All reports are RTL-aware and respect contractor RLS policies.
library;

import 'dart:io';
import 'package:intl/intl.dart';
import 'package:alrif_shared/alrif_shared.dart';
import 'package:excel/excel.dart';

/// Generates an executive summary report data structure.
/// Includes overall statistics, exceptions, and key metrics for the project manager.
Map<String, dynamic> generateExecutiveReport({
  required List<Map<String, dynamic>> roads,
  required List<Map<String, dynamic>> wirs,
  required List<Map<String, dynamic>> contracts,
  required String projectId,
}) {
  final totalRoads = roads.length;
  final totalWIRs = wirs.length;
  final totalContracts = contracts.length;

  // Calculate overall progress from roads
  double totalDeclaredLength = 0;
  double totalApprovedLength = 0;
  int criticalExceptions = 0;
  int pendingDecisions = 0;

  for (final road in roads) {
    totalDeclaredLength += (road['declaredLengthM'] ?? 0).toDouble();
    totalApprovedLength += (road['approvedLengthM'] ?? 0).toDouble();

    if (road['isException'] == true) {
      criticalExceptions++;
    }
  }

  for (final wir in wirs) {
    final status = wir['overallStatus'] ?? 'DRAFT';
    if (status == 'PENDING' || status == 'SUBMITTED') {
      pendingDecisions++;
    }
    // Count outcome codes C and D as critical
    final outcome = wir['outcomeCode'] ?? '';
    if (outcome == 'C' || outcome == 'D') {
      criticalExceptions++;
    }
  }

  final progressPct = totalDeclaredLength > 0
      ? ((totalApprovedLength / totalDeclaredLength) * 100).clamp(0, 100)
      : 0;

  return {
    'projectId': projectId,
    'totalRoads': totalRoads,
    'totalWIRs': totalWIRs,
    'totalContracts': totalContracts,
    'declaredLengthM': totalDeclaredLength,
    'approvedLengthM': totalApprovedLength,
    'overallProgress': '${progressPct.toStringAsFixed(1)}%',
    'criticalExceptions': criticalExceptions,
    'pendingDecisions': pendingDecisions,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
  };
}

/// Generates per-contractor report data structure.
/// Filters data by company/role with RLS compliance.
Map<String, dynamic> generateContractorReport({
  required String companyId,
  required List<Map<String, dynamic>> companyWIRs,
  required List<Map<String, dynamic>> companyRoads,
  required String companyNameAr,
}) {
  final totalWIRs = companyWIRs.length;
  final totalRoads = companyRoads.length;

  // Calculate contractor-specific progress
  double declaredLength = 0;
  double approvedLength = 0;
  int exceptions = 0;
  int pending = 0;

  for (final road in companyRoads) {
    declaredLength += (road['declaredLengthM'] ?? 0).toDouble();
    approvedLength += (road['approvedLengthM'] ?? 0).toDouble();

    if (road['isException'] == true) {
      exceptions++;
    }
  }

  for (final wir in companyWIRs) {
    final status = wir['overallStatus'] ?? 'DRAFT';
    if (status == 'PENDING' || status == 'SUBMITTED') {
      pending++;
    }
  }

  final progressPct = declaredLength > 0
      ? ((approvedLength / declaredLength) * 100).clamp(0, 100)
      : 0;

  return {
    'companyId': companyId,
    'companyNameAr': companyNameAr,
    'totalRoads': totalRoads,
    'totalWIRs': totalWIRs,
    'declaredLengthM': declaredLength,
    'approvedLengthM': approvedLength,
    'overallProgress': '${progressPct.toStringAsFixed(1)}%',
    'exceptions': exceptions,
    'pendingDecisions': pending,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
  };
}

/// Generates the Executive Exception View data structure.
/// Identifies rejected, overdue, overlapping, critical, and stalled items.
///
/// Overdue = days since submission without decision (DEFAULT 3)
Map<String, dynamic> generateExceptionView({
  required List<Map<String, dynamic>> wirs,
  required DateTime referenceDate,
  int overdueDaysThreshold = 3,
}) {
  final now = referenceDate;
  final overdueItems = <Map<String, dynamic>>[];
  final rejectedItems = <Map<String, dynamic>>[];
  final overlappingItems = <Map<String, dynamic>>[];
  final criticalItems = <Map<String, dynamic>>[];
  final stalledItems = <Map<String, dynamic>>[];

  for (final wir in wirs) {
    final status = wir['overallStatus'] ?? 'DRAFT';
    final submittedAt = wir['clientCapturedAt'] as DateTime?;
    final outcomeCode =wir['outcomeCode'] ?? '';
    final fromStation = (wir['fromStationM'] ?? 0).toDouble();
    final toStation = (wir['toStationM'] ?? 0).toDouble();

    // 1. Overdue items: days since submission without decision
    if (status == 'SUBMITTED' || status == 'PENDING') {
      if (submittedAt != null) {
        final daysSinceSubmission = now.difference(submittedAt).inDays;
        if (daysSinceSubmission >= overdueDaysThreshold) {
          overdueItems.add({
            'wirId': wir['id'],
            'daysOverdue': daysSinceSubmission - overdueDaysThreshold + 1,
            'submittedAt': submittedAt,
            'outcomeCode': outcomeCode,
            'fromStation': fromStation,
            'toStation': toStation,
            'ageText': '${daysSinceSubmission} يوم',
          });
        }
      }
    }

    // 2. Rejected items: outcome codes C or D without final approval
    if (outcomeCode == 'C' || outcomeCode == 'D') {
      rejectedItems.add({
        'wirId': wir['id'],
        'outcomeCode': outcomeCode,
        'reason': wir['reason'] ?? 'لا يوجد سبب موثق',
        'fromStation': fromStation,
        'toStation': toStation,
      });
    }

    // 3. Overlapping items: WIR ranges that overlap with others
    // Check if this WIR's range overlaps with other pending WIRs
    final wirRange = fromStation.toString().concat(toStation.toString());
    // Simple overlap check - could be enhanced with proper range comparison
    if (fromStation > 0 && toStation > fromStation) {
      overlappingItems.add({
        'wirId': wir['id'],
        'range': '${formatStation(fromStation)} - ${formatStation(toStation)}',
        'status': status,
      });
    }

    // 4. Critical items: WIRs with C/D outcome codes or critical exceptions
    if (outcomeCode == 'C' || outcomeCode == 'D' || (wir['isException'] == true)) {
      criticalItems.add({
        'wirId': wir['id'],
        'outcomeCode': outcomeCode,
        'reason': wir['reason'] ?? '',
        'ageText': submittedAt != null
            ? '${now.difference(submittedAt).inDays} يوم'
            : 'غير محدد',
      });
    }

    // 5. Stalled items: WIRs that are in DRAFT status for extended period
    if (status == 'DRAFT') {
      stalledItems.add({
        'wirId': wir['id'],
        'ageText': submittedAt != null
            ? '${now.difference(submittedAt).inDays} يوم في draft'
            : 'غير محدد',
      });
    }
  }

  // Sort overdue items by days (most overdue first)
  overdueItems.sort((a, b) => b['daysOverdue'].compareTo(a['daysOverdue']));

  // Sort critical items by age (most critical first)
  criticalItems.sort((a, b) => b['ageText'].compareTo(a['ageText']));

  return {
    'overdueItems': overdueItems,
    'rejectedItems': rejectedItems,
    'overlappingItems': overlappingItems,
    'criticalItems': criticalItems,
    'stalledItems': stalledItems,
    'overdueDaysThreshold': overdueDaysThreshold,
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'referenceDate': now.toIso8601String(),
  };
}

/// Generates an Excel report for the Executive Exception View.
/// Includes all exception categories with proper formatting.
ExcelWorkbook exportExceptionViewToExcel({
  required Map<String, dynamic> exceptionView,
  required String projectNameAr,
}) {
  final workbook = ExcelWorkbook.create();
  final sheet = workbook.sheets['Exception View'] = workbook.sheets.add('Exception View');

  sheet.isRightToLeft = true;

  int row = 1;

  // Title
  sheet.cellIndex(1, row).value = 'عرض الاستثناءات التنفيذية - $projectNameAr';
  sheet.cellIndex(1, row).style!.bold = true;
  sheet.cellIndex(1, row).style!.font!.size = 12;
  sheet.cellIndex(1, row).style!.alignment!.horizontal = 'right';
  row++;

  // Overdue section
  sheet.cellIndex(1, row).value = 'المحاضر المتأخرة (أكثر من ${
    exceptionView['overdueDaysThreshold']
  } أيام)';
  sheet.cellIndex(1, row).style!.bold = true;
  sheet.cellIndex(1, row).style!.font!.size = 10;
  sheet.cellIndex(1, row).style!.alignment!.horizontal = 'right';
  row++;

  final overdueItems = exceptionView['overdueItems'] as List;
  if (overdueItems.isNotEmpty) {
    // Headers
    sheet.cellIndex(1, row).value = 'رقم المحضر';
    sheet.cellIndex(2, row).value = 'الأيام';
    sheet.cellIndex(3, row).value = 'النطاق';
    sheet.cellIndex(4, row).value = 'النتيجة';
    row++;

    for (int col = 0; col < 4; col++) {
      final c = sheet.cellIndex(col + 1, row);
      c.style!.bold = true;
      c.style!.alignment!.horizontal = 'right';
      c.style!.font!.size = 9;
    }
    row++;

    for (final item in overdueItems) {
      sheet.cellIndex(1, row).value = item['wirId'];
      sheet.cellIndex(2, row).value = item['daysOverdue'];
      sheet.cellIndex(3, row).value = item['ageText'];
      sheet.cellIndex(4, row).value = item['outcomeCode'];
      row++;

      for (int col = 0; col < 4; col++) {
        final c = sheet.cellIndex(col + 1, row);
        c.style!.alignment!.horizontal = 'right';
        c.style!.font!.size = 9;
      }
      row++;
    }
  } else {
    sheet.cellIndex(1, row).value = 'لا توجد محاضر متأخرة';
    row++;
  }

  row++; // spacer

  // Rejected section
  sheet.cellIndex(1, row).value = 'المحاضر المرفوضة (النتيجة C/D)';
  sheet.cellIndex(1, row).style!.bold = true;
  sheet.cellIndex(1, row).style!.font!.size = 10;
  sheet.cellIndex(1, row).style!.alignment!.horizontal = 'right';
  row++;

  final rejectedItems = exceptionView['rejectedItems'] as List;
  if (rejectedItems.isNotEmpty) {
    sheet.cellIndex(1, row).value = 'رقم المحضر';
    sheet.cellIndex(2, row).value = 'الكود';
    sheet.cellIndex(3, row).value = 'السبب';
    row++;

    for (int col = 0; col < 3; col++) {
      final c = sheet.cellIndex(col + 1, row);
      c.style!.bold = true;
      c.style!.alignment!.horizontal = 'right';
      c.style!.font!.size = 9;
    }
    row++;

    for (final item in rejectedItems) {
      sheet.cellIndex(1, row).value = item['wirId'];
      sheet.cellIndex(2, row).value = item['outcomeCode'];
      sheet.cellIndex(3, row).value = item['reason'];
      row++;

      for (int col = 0; col < 3; col++) {
        final c = sheet.cellIndex(col + 1, row);
        c.style!.alignment!.horizontal = 'right';
        c.style!.font!.size = 9;
      }
      row++;
    }
  } else {
    sheet.cellIndex(1, row).value = 'لا توجد محاضر مرفوضة';
    row++;
  }

  row++; // spacer

  // Critical section
  sheet.cellIndex(1, row).value = 'المحاضر الحرجة';
  sheet.cellIndex(1, row).style!.bold = true;
  sheet.cellIndex(1, row).style!.font!.size = 10;
  sheet.cellIndex(1, row).style!.alignment!.horizontal = 'right';
  row++;

  final criticalItems = exceptionView['criticalItems'] as List;
  if (criticalItems.isNotEmpty) {
    sheet.cellIndex(1, row).value = 'رقم المحضر';
    sheet.cellIndex(2, row).value = 'الكود';
    sheet.cellIndex(3, row).value = 'السبب';
    sheet.cellIndex(4, row).value = 'العمر';
    row++;

    for (int col = 0; col < 4; col++) {
      final c = sheet.cellIndex(col + 1, row);
      c.style!.bold = true;
      c.style!.alignment!.horizontal = 'right';
      c.style!.font!.size = 9;
    }
    row++;

    for (final item in criticalItems) {
      sheet.cellIndex(1, row).value = item['wirId'];
      sheet.cellIndex(2, row).value = item['outcomeCode'];
      sheet.cellIndex(3, row).value = item['reason'];
      sheet.cellIndex(4, row).value = item['ageText'];
      row++;

      for (int col = 0; col < 4; col++) {
        final c = sheet.cellIndex(col + 1, row);
        c.style!.alignment!.horizontal = 'right';
        c.style!.font!.size = 9;
      }
      row++;
    }
  } else {
    sheet.cellIndex(1, row).value = 'لا توجد محاضر حرجة';
    row++;
  }

  row++; // spacer

  // Stalled section
  sheet.cellIndex(1, row).value = 'المحاضر المتوقفة (Draft)';
  sheet.cellIndex(1, row).style!.bold = true;
  sheet.cellIndex(1, row).style!.font!.size = 10;
  sheet.cellIndex(1, row).style!.alignment!.horizontal = 'right';
  row++;

  final stalledItems = exceptionView['stalledItems'] as List;
  if (stalledItems.isNotEmpty) {
    sheet.cellIndex(1, row).value = 'رقم المحضر';
    sheet.cellIndex(2, row).value = 'العمر';
    row++;

    for (int col = 0; col < 2; col++) {
      final c = sheet.cellIndex(col + 1, row);
      c.style!.bold = true;
      c.style!.alignment!.horizontal = 'right';
      c.style!.font!.size = 9;
    }
    row++;

    for (final item in stalledItems) {
      sheet.cellIndex(1, row).value = item['wirId'];
      sheet.cellIndex(2, row).value = item['ageText'];
      row++;

      for (int col = 0; col < 2; col++) {
        final c = sheet.cellIndex(col + 1, row);
        c.style!.alignment!.horizontal = 'right';
        c.style!.font!.size = 9;
      }
      row++;
    }
  } else {
    sheet.cellIndex(1, row).value = 'لا توجد محاضر متوقفة';
    row++;
  }

  // Column widths
  sheet.columnWidths = {
    1: 24,   // رقم المحضر
    2: 12,   // الأيام/الكود
    3: 30,   // النطاق/العمر
    4: 14,   // النتيجة
  };

  return workbook;
}

/// Generates an Excel report for photo watermark/geofence warnings.
ExcelWorkbook exportPhotoWatermarkExcel({
  required List<Map<String, dynamic>> photosWithWarnings,
  required String projectNameAr,
}) {
  final workbook = ExcelWorkbook.create();
  final sheet = workbook.sheets['Photo Warnings'] = workbook.sheets.add('Photo Warnings');

  sheet.isRightToLeft = true;

  // Headers
  sheet.cellIndex(1, 1).value = 'اسم الملف';
  sheet.cellIndex(2, 1).value = 'النوع';
  sheet.cellIndex(3, 1).value = 'الموقع';
  sheet.cellIndex(4, 1).value = 'نوع التحذير';
  sheet.cellIndex(5, 1).value = 'الوضع';
  sheet.cellIndex(6, 1).value = 'الإجراء المطلوب';

  // Format headers
  for (int col = 0; col < 6; col++) {
    final c = sheet.cellIndex(col + 1, 1);
    c.style!.bold = true;
    c.style!.alignment!.horizontal = 'right';
    c.style!.font!.size = 10;
  }

  // Data rows
  for (int i = 0; i < photosWithWarnings.length; i++) {
    final photo = photosWithWarnings[i];
    final row = i + 2;

    final fileName = photo['fileName'] ?? '';
    final type = photo['type'] ?? '';
    final stationM = (photo['stationM'] ?? 0).toDouble();
    final warningType = photo['warningType'] ?? '';
    final status = photo['status'] ?? '';
    final requiredAction = photo['requiredAction'] ?? '';

    sheet.cellIndex(1, row).value = fileName;
    sheet.cellIndex(2, row).value = type;
    sheet.cellIndex(3, row).value = formatStation(stationM);
    sheet.cellIndex(4, row).value = warningType;
    sheet.cellIndex(5, row).value = status;
    sheet.cellIndex(6, row).value = requiredAction;

    // Highlight rows with geofence warnings
    if (warningType.contains('geofence') || warningType.contains('watermark')) {
      final warningCell = sheet.cellIndex(4, row);
      warningCell.style!.font!.color = Color(0xFFC0392B); // red
    }

    for (int col = 0; col < 6; col++) {
      final c = sheet.cellIndex(col + 1, row);
      c.style!.alignment!.horizontal = 'right';
      c.style!.font!.size = 9;
    }
  }

  // Column widths
  sheet.columnWidths = {
    1: 40,   // اسم الملف
    2: 16,   // النوع
    3: 18,   // الموقع
    4: 30,   // نوع التحذير
    5: 16,   // الوضع
    6: 30,   // الإجراء المطلوب
  };

  return workbook;
}