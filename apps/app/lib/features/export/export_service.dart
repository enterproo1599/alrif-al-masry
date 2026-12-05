/// Excel and WhatsApp export service for Al-Rif Al-Masry platform.
///
/// Provides methods to export WIR data, reports, and exception views to Excel
/// with RTL formatting, and share via WhatsApp intent.
library;

import 'dart:io';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:alrif_shared/alrif_shared.dart';
import 'package:drift/drift.dart';

import '../data/local/app_database.dart';
import 'package:alrif_app/alrif_app.dart';

/// Service for exporting various data to Excel with RTL formatting.
class ExportService {
  final AppDatabase database;
  final String projectId;
  final String companyId;

  ExportService({
    required this.database,
    required this.projectId,
    this.companyId = '',
  });

  /// Exports all WIRs for the current project to an Excel workbook.
  /// Sheets are RTL-aware with proper Arabic formatting.
  Future<ExcelWorkbook> exportWirsToExcel() async {
    // Fetch WIRs for this project/company
    final wirs = await database.contentDao.getWirsForProject(
      projectId: projectId,
      companyId: companyId.isEmpty ? null : companyId,
    );

    // Convert to map format for export
    final wirMapList = wirs.map((wir) {
      final map = <String, dynamic>{};
      map['id'] = wir.id;
      map['createdAt'] = wir.createdAt;
      map['workItemCode'] = wir.workItemCode;
      map['layerCode'] = wir.layerCode;
      map['fromStationM'] = wir.fromStationM;
      map['toStationM'] = wir.toStationM;
      map['widthM'] = wir.widthM;
      map['outcomeCode'] = wir.outcomeCode;
      map['inspectionDescription'] = wir.inspectionDescription;
      map['qcName'] = wir.qcName;
      map['qaName'] = wir.qaName;
      map['overallStatus'] = wir.overallStatus;
      return map;
    }).toList();

    return exportWirsToExcel(
      wirs: wirMapList,
      projectNameAr: wirs.isNotEmpty ?wirs.first.projectNameAr ?? '' : '',
      projectNameEn: '',
    );
  }

  /// Exports road progress report to Excel.
  Future<ExcelWorkbook> exportRoadProgressReport() async {
    final roads = await database.contentDao.getRoadsForProject(
      projectId: projectId,
      includeDeleted: false,
    );

    // Convert to map format
    final roadMapList = roads.map((road) {
      final map = <String, dynamic>{};
      map['nameAr'] = road.nameAr;
      map['axisCode'] = road.axisCode;
      map['declaredLengthM'] = road.declaredLengthM;
      map['approvedLengthM'] = road.approvedLengthM;
      map['isException'] = road.isException;
      return map;
    }).toList();

    return exportRoadProgressToExcel(
      roads: roadMapList,
      projectNameAr: '',
      projectNameEn: '',
    );
  }

  /// Exports executive summary report to Excel.
  Future<ExcelWorkbook> exportExecutiveReport() async {
    // Get all necessary data
    final roads = await database.contentDao.getRoadsForProject(
      projectId: projectId,
      includeDeleted: false,
    );
    final wirs = await database.contentDao.getWirsForProject(
      projectId: projectId,
      companyId: companyId.isEmpty ? null : companyId,
    );
    final contracts = await database.contentDao.getContractsForProject(
      projectId: projectId,
    );

    final statistics = generateExecutiveReport(
      roads: roadMapList: roads,
      wirs: wirs.map((w) => {
        'id': w.id,
        'overallStatus': w.overallStatus,
        'outcomeCode': w.outcomeCode,
      }).toList(),
      projectId: projectId,
    );

    // Get exceptions from exception view
    final referenceDate = DateTime.now();
    final exceptionView = generateExceptionView(
      wirs.map((w) => {
        'id': w.id,
        'overallStatus': w.overallStatus,
        'outcomeCode': w.outcomeCode,
        'clientCapturedAt': w.clientCapturedAt,
        'fromStationM': w.fromStationM,
        'toStationM': w.toStationM,
      }).toList(),
      referenceDate: referenceDate,
      overdueDaysThreshold: 3,
    );

    return exportExecutiveReportToExcel(
      statistics: statistics,
      exceptions: exceptionView['criticalItems'] as List,
      projectNameAr: '',
      projectNameEn: '',
    );
  }

  /// Generates the Executive Exception View identifies rejected, overdue,
  /// overlapping, critical, and stalled WIR items.
  Map<String, dynamic> generateExceptionView({
    int overdueDaysThreshold = 3,
  }) {
    // Fetch all WIRs for the project
    final wirs = database.contentDao.getWirsForProject(
      projectId: projectId,
      companyId: companyId.isEmpty ? null : companyId,
    ).toList();

    final now = DateTime.now();
    return generateExceptionView(
      wirs: wirs.map((w) {
        final map = <String, dynamic>{};
        map['id'] = w.id;
        map['overallStatus'] = w.overallStatus;
        map['outcomeCode'] = w.outcomeCode;
        map['clientCapturedAt'] = w.clientCapturedAt;
        map['fromStationM'] = w.fromStationM;
        map['toStationM'] = w.toStationM;
        map['reason'] = w.reason;
        return map;
      }).toList(),
      referenceDate: now,
      overdueDaysThreshold: overdueDaysThreshold,
    );
  }

  /// Exports the Executive Exception View to Excel.
  Future<ExcelWorkbook> exportExceptionViewExcel({
    int overdueDaysThreshold = 3,
  }) async {
    final exceptionView = generateExceptionView(
      overdueDaysThreshold: overdueDaysThreshold,
    );

    return exportExceptionViewToExcel(
      exceptionView: exceptionView,
      projectNameAr: '',
    );
  }

  /// Exports per-contractor report to Excel.
  Future<ExcelWorkbook> exportContractorReportExcel({
    required String contractorNameAr,
  }) async {
    // Fetch contractor's WIRs and roads
    final wirs = await database.contentDao.getWirsForProject(
      projectId: projectId,
      companyId: companyId.isEmpty ? null : companyId,
    );

    final roads = await database.contentDao.getRoadsForProject(
      projectId: projectId,
      includeDeleted: false,
    );

    // Filter by company if RLS is applied
    final companyWIRs =wirs.where((wir) {
      // Check if WIR belongs to this company
      return wir.companyId == companyId || companyId.isEmpty;
    }).toList();

    final companyRoads = roads.where((road) {
      // Check if road belongs to this company
      return road.companyId == companyId || companyId.isEmpty;
    }).toList();

    final report = generateContractorReport(
      companyId: companyId,
      companyWIRs: companyWIRs.map((w) {
        final map = <String, dynamic>{};
        map['id'] = w.id;
        map['overallStatus'] = w.overallStatus;
        map['outcomeCode'] = w.outcomeCode;
        return map;
      }).toList(),
      companyRoads: companyRoads.map((r) {
        final map = <String, dynamic>{};
        map['nameAr'] = r.nameAr;
        map['declaredLengthM'] = r.declaredLengthM;
        map['approvedLengthM'] = r.approvedLengthM;
        map['isException'] = r.isException;
        return map;
      }).toList(),
      companyNameAr: contractorNameAr,
    );

    return exportContractorReportToExcel(
      companyNameAr: contractorNameAr,
      contractorStats: report,
    );
  }

  /// Shares WIR data via WhatsApp text intent.
  Future<void> shareWIRsViaWhatsAppText({
    required String message,
    String? title,
  }) async {
    await shareViaWhatsAppText(
      message: message,
      title: title,
    );
  }

  /// Shares WIR Excel export via WhatsApp intent.
  Future<void> shareWIRsViaWhatsAppExcel({
    required String fileName,
    required String title,
    required Map<String, dynamic> context,
  }) async {
    // Generate the Excel workbook
    final workbook = await exportWirsToExcel();

    await shareViaWhatsAppExcel(
      workbook: workbook,
      fileName: fileName,
      title: title,
      context: context,
    );
  }

  /// Shares a photo via WhatsApp intent with optional watermark caption.
  Future<void> sharePhotoViaWhatsAppImage({
    required String imagePath,
    required String caption,
    required Map<String, dynamic> projectContext,
  }) async {
    await shareViaWhatsAppImage(
      imagePath: imagePath,
      caption: caption,
      projectContext: projectContext,
    );
  }

  /// Shares a complete WIR report via WhatsApp (Excel + text summary).
  Future<void> shareWirReportViaWhatsApp({
    required String projectNameAr,
    required String? selectedImagePath,
  }) async {
    // Fetch WIRs for the project
    final wirs = await database.contentDao.getWirsForProject(
      projectId: projectId,
      companyId: companyId.isEmpty ? null : companyId,
    );

    // Generate statistics
    final statistics = <String, dynamic>{};
    if (wirs.isNotEmpty) {
      statistics['totalWIRs'] = wirs.length;
      // Calculate simple stats
      int submitted = 0;
      for (final wir in wirs) {
        if (wir.overallStatus == 'SUBMITTED' || wir.overallStatus == 'PENDING') {
          submitted++;
        }
      }
      statistics['submittedWIRs'] = submitted;
      statistics['overallProgress'] = '${(wir.length /wirs.length * 100).toStringAsFixed(1)}%';
    }

    await shareWirReportViaWhatsApp(
      projectNameAr: projectNameAr,
      wirs:wirs.map((w) {
        final map = <String, dynamic>{};
        map['id'] = w.id;
        map['createdAt'] = w.createdAt;
        map['overallStatus'] = w.overallStatus;
        map['outcomeCode'] = w.outcomeCode;
        return map;
      }).toList(),
      statistics: statistics,
      selectedImagePath: selectedImagePath,
    );
  }
}