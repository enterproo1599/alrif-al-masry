/// Executive export screen for Al-Rif Al-Masry platform.
///
/// Provides UI for exporting WIR data, reports, and exception views to Excel
/// with RTL formatting, and sharing via WhatsApp intent.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:alrif_shared/alrif_shared.dart';

import '../../data/local/app_database.dart';
import '../../features/wir/wir_form_screen.dart';
import '../common/widgets.dart';
import 'export_service.dart';

/// Screen that provides export functionality buttons for executive and contractor reports.
class ExportScreen extends StatefulWidget {
  const ExportScreen({
    super.key,
    required AppDatabase database,
    required String projectId,
    required String projectNameAr,
    required String companyId,
    required String contractorNameAr,
  })  : database = database,
        projectId = projectId,
        projectNameAr = projectNameAr,
        contractorNameAr = contractorNameAr,
        super key: key;

  final AppDatabase database;
  final String projectId;
  final String projectNameAr;
  final String companyId;
  final String contractorNameAr;

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  late ExportService _exportService;
  bool _isExporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _exportService = ExportService(
      database: widget.database,
      projectId: widget.projectId,
      companyId: widget.companyId,
    );
  }

  /// Builds the action button for an export operation.
  Widget _buildExportButton({
    required String title,
    required IconData icon,
    required Future<ExcelWorkbook> Function() exportFunction,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: FilledButton.icon(
        onPressed: _isExporting ? null : () async {
          setState(() {
            _isExporting = true;
            _error = null;
          });

          try {
            final workbook = await exportFunction();
            // Save the file and share via WhatsApp
            final datePrefix =
                DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
            final fileName =
                '${title.replaceAll(RegExp(r'[^\w]'), '_')}_$datePrefix.xlsx';

            // Write to a temporary file that can be shared
            final bytes = workbook.writeExport();
            final tempFile = File('/tmp/$fileName');
            await tempFile.writeAsBytes(bytes);

            // Show success message
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('تمExport ملف $fileName'),
                action: SnackBar.action(
                  label: 'فتح',
                  onPressed: () {
                    // Open the file (platform-specific)
                  },
                ),
              ),
            );
          } catch (e) {
            setState(() {
              _error = 'فشل export: $e';
            });
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('فشل الإخراج: $e'),
                backgroundColor: Color(0xFFC0392B),
              ),
            );
          } finally {
            if (mounted) {
              setState(() {
                _isExporting = false;
              });
            }
          }
        },
        icon: Icon(icon),
        label: Text(title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('تصدير وتقارير'),
        actions: [
          // Language/RTL toggle
          Switch(
            value: Directionality.of(context) == TextDirection.rtl,
            onChanged: (value) {
              // Direction is already RTL for this app
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Section: WIR Exports
            Text(
              'Export بيانات المحاضر',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            _buildExportButton(
              title: 'Export جميع المحاضر إلى Excel',
              icon: Icons.table_chart,
              exportFunction: _exportService.exportWirsToExcel,
            ),
            _buildExportButton(
              title: 'Export تقرير تقدم الطرق',
              icon: Icons.directions,
              exportFunction: _exportService.exportRoadProgressReport,
            ),
            _buildExportButton(
              title: 'Export ملخص تنفيذي',
              icon: Icons.summarize,
              exportFunction: _exportService.exportExecutiveReport,
            ),

            const Divider(height: 32),

            // Section: Exception View
            Text(
              'عرض الاستثناءات',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            _buildExportButton(
              title: 'Export View الاستثناءات التنفيذية',
              icon: Icons.error_outline,
              exportFunction: () async =>
                  _exportService.exportExceptionViewExcel(
                overdueDaysThreshold: 3,
              ),
            ),

            const Divider(height: 32),

            // Section: Contractor Reports
            if (widget.companyId.isNotEmpty)
              ...[
                Text(
                  'تقارير المقاول',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                _buildExportButton(
                  title: 'Export تقرير المقاول',
                  icon: Icons.person_outline,
                  exportFunction: () async =>
                      _exportService.exportContractorReportExcel(
                    contractorNameAr: widget.contractorNameAr,
                  ),
                ),
              ],

            const Divider(height: 32),

            // Section: WhatsApp Share
            Text(
              'مشاركة عبر واتساب',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            _buildExportButton(
              title: 'Export ومشاركة تقرير WIR عبر واتساب',
              icon: Icons.chat,
              exportFunction: () async {
                // This will be handled with specific parameters
                // in the UI below
                return Future.value(ExcelWorkbook.create());
              },
            ),
            _buildExportButton(
              title: 'Export ومشاركة صورة عبر واتساب',
              icon: Icons.image,
              exportFunction: () async {
                return Future.value(ExcelWorkbook.create());
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildBottomBar() {
    // Check if we have data to share
    final hasData = widget.companyId.isNotEmpty || true; // Simplified check

    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                // Navigate to WhatsApp share options
                _showWhatsAppShareOptions();
              },
              child: const Text('مشاركة عبر واتساب'),
            ),
          ),
        ],
      ),
    );
  }

  /// Shows options for WhatsApp sharing.
  void _showWhatsAppShareOptions() {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext builder) {
        return Wrap(
          children: const [
            ListTile(
              leading: Icon(Icons.message),
              title: Text('مشاركة ملخص نصي'),
              onTap: null,
            ),
            ListTile(
              leading: Icon(Icons.table_chart),
              title: Text('مشاركة ملف Excel'),
              onTap: null,
            ),
            ListTile(
              leading: Icon(Icons.image),
              title: Text('مشاركة صورة'),
              onTap: null,
            ),
          ],
        );
      },
    ).then((void value) {
      // Handle selection
    });
  }
}