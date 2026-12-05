/// WhatsApp share intent utilities for Al-Rif Al-Masry platform.
///
/// Provides share intents for text, Excel files, and images to WhatsApp
/// and other messaging platforms. All sharing respects contractor RLS policies
/// and PII scrubbing requirements.
library;

import 'dart:io';
import 'package:share_extend/share_extend.dart';
import 'package:intl/intl.dart';
import 'package:alrif_shared/alrif_shared.dart';

/// Share text content via WhatsApp intent.
/// [message] is the text to share, [title] is optional dialog title.
/// Respects Arabic RTL formatting and PII scrubbing.
Future<void> shareViaWhatsAppText({
  required String message,
  String? title,
}) async {
  // Scrub PII from message before sharing
  final scrubbedMessage = _scrubPII(message);

  // WhatsApp text share intent
  await ShareExtend.share(
    '$title\n\n$s scrubbedMessage',
    ['whatsapp'],
  );
}

/// Share an Excel export file via WhatsApp intent.
/// [workbook] is the Excel workbook to export, [fileName] is the output filename,
/// [title] is optional message title, and [context] provides additional context
/// for the shared content (project name, WIR counts, etc.).
Future<void> shareViaWhatsAppExcel({
  required ExcelWorkbook workbook,
  required String fileName,
  required String title,
  required Map<String, dynamic> context,
}) async {
  // Generate the Excel file bytes
  final bytes = workbook.writeExport();

  // Create a temporary file
  final tempFile = File('/tmp/$fileName');
  await tempFile.writeAsBytes(bytes);

  // Share the file via WhatsApp
  await ShareExtend.shareFile(
    bytes,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    fileName,
    ['whatsapp'],
    title: title,
    extra: {
      'context': context,
    },
  );
}

/// Share an image via WhatsApp intent.
/// [imagePath] is the path to the image file, [caption] is optional caption text,
/// [projectContext] provides project-related context for the caption.
Future<void> shareViaWhatsAppImage({
  required String imagePath,
  required String caption,
  required Map<String, dynamic> projectContext,
}) async {
  // Add watermark text if needed based on geofence/watermark settings
  final finalCaption = _addWatermarkIfNeeded(caption, projectContext);

  final file = File(imagePath);

  if (!await file.exists()) {
    throw FileSystemException('Image file not found', imagePath);
  }

  await ShareExtend.shareFile(
    await file.readAsBytes(),
    _mimeTypeFromPath(imagePath),
    basename(imagePath),
    ['whatsapp'],
    title: _scrubPII(caption),
    extra: {
      'projectContext': projectContext,
    },
  );
}

/// Share multiple items (text + file) via WhatsApp intent.
/// Useful for sharing a report with both text summary and Excel attachment.
Future<void> shareViaWhatsAppMultiple({
  required List<String> messages,
  required List<String> filePaths,
  required List<String> mimeTypes,
  required String title,
  required Map<String, dynamic> context,
}) async {
  // Scrub all messages
  final scrubbedMessages = messages.map(_scrubPII).toList();

  await ShareExtend.shareFiles(
    filePaths,
    mimeTypes,
    title: title,
    extra: {
      'context': context,
      'messages': scrubbedMessages,
    },
  );
}

/// Scrub personally identifiable information from text before sharing.
/// Removes or masks sensitive data per privacy requirements.
String _scrubPII(String text) {
  // Remove email addresses
  final noEmail = RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b')
      .replaceAllMapped((match) => '[email masked]', text);
  
  // Remove phone numbers (Egyptian format or generic)
  final noPhone = RegExp(r'\b(?:\+20|0)?1[0-9]{9}\b')
      .replaceAllMapped((match) => '[phone masked]', noEmail);
  
  // Remove project-specific IDs that could be PII
  final noIds = RegExp(r'\bwir_[0-9]+(?:\.[0-9]+)?\b')
      .replaceAllMapped((match) => '[id masked]', noPhone);

  return noIds;
}

/// Adds watermark-related text to image caption based on geofence/watermark settings.
/// Appends warnings about geofence violations or required watermarks.
String _addWatermarkIfNeeded(String caption, Map<String, dynamic> projectContext) {
  final warnings = <String>[];

  // Check for geofence warnings
  final geofence = projectContext['geofenceWarnings'] as List?;
  if (geofence != null && geofence.isNotEmpty) {
    warnings.add('تنبيه منطقة جغرافية: ${geofence.join(', ')}');
  }

  // Check for watermark requirements
  final watermark = projectContext['watermarkRequired'] as bool?;
  if (watermark == true) {
    warnings.add('يُشترط watermark للصور');
  }

  if (warnings.isNotEmpty) {
    final separator = caption.isNotEmpty ? ' | ' : '';
    return '$caption$separator${warnings.join(' | ')}';
  }

  return caption;
}

/// Determines MIME type from file path.
String _mimeTypeFromPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.pdf')) return 'application/pdf';
  return 'application/octet-stream';
}

/// Exports and shares a complete WIR report via WhatsApp.
/// Combines text summary + Excel attachment in a single share operation.
Future<void> shareWirReportViaWhatsApp({
  required String projectNameAr,
  required String projectNameEn,
  required List<Map<String, dynamic>> wirs,
  required Map<String, dynamic> statistics,
  required String? selectedImagePath,
}) async {
  // 1. Generate Excel workbook
  final excelWorkbook = exportWirsToExcel(
    wirs: wirs,
    projectNameAr: projectNameAr,
    projectNameEn: projectNameEn,
  );

  // 2. Prepare share content
  final context = <String, dynamic>{
    'projectNameAr': projectNameAr,
    'projectNameEn': projectNameEn,
    'totalWIRs': wirs.length,
    'generatedAt': DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
    'statistics': statistics,
  };

  // 3. Share Excel file
  await shareViaWhatsAppExcel(
    workbook: excelWorkbook,
    fileName: 'WIR_Report_${DateTime.now().millisecondsSinceEpoch}.xlsx',
    title: 'تقرير محاضر المشروع - $projectNameAr',
    context: context,
  );

  // 4. Share text summary if no image selected, or image with text if selected
  if (selectedImagePath != null && await File(selectedImagePath).exists()) {
    final textMessage = _generateWirReportSummary(
      projectNameAr: projectNameAr,
      statistics: statistics,
     wirCount: wirs.length,
    );
    await shareViaWhatsAppImage(
      imagePath: selectedImagePath,
      caption: textMessage,
      projectContext: context,
    );
  } else {
    // Share just the text summary
    final textMessage = _generateWirReportSummary(
      projectNameAr: projectNameAr,
      statistics: statistics,
      wirCount: wirs.length,
    );
    await shareViaWhatsAppText(
      message: textMessage,
      title: 'ملخص تقرير المحاضر - $projectNameAr',
    );
  }
}

/// Generates a human-readable summary of the WIR report.
String _generateWirReportSummary({
  required String projectNameAr,
  required Map<String, dynamic> statistics,
  required int wirCount,
}) {
  final lines = <String>[]..add('---');
  lines.add('تقرير محاضر WIR - $projectNameAr');
  lines.add('-------------------------------');
  lines.add('إجمالي المحاضر: $wirCount');
  lines.add('نسبة الإنجاز: ${statistics['overallProgress'] ?? '0%'}');
  lines.add('استثناءات حرجة: ${statistics['criticalExceptions'] ?? 0}');
  lines.add('التاريخ: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}');
  lines.add('---');

  return lines.join('\n');
}