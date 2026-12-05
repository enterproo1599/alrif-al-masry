import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import 'data_importer.dart';
import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';

/// Step-by-step wizard for importing initial project data from CSV/Excel files.
///
/// Flow:
/// 1. Select file → 2. Choose entity type → 3. Map columns → 4. Validate → 5. Import → 6. Audit log
class ImportWizardScreen extends StatefulWidget {
  const ImportWizardScreen({
    super.key,
    required this.database,
    required this.projectId,
    required this.userId,
  });

  final AppDatabase database;
  final String projectId;
  final String userId;

  @override
  State<ImportWizardScreen> createState() => _ImportWizardScreenState();
}

class _ImportWizardScreenState extends State<ImportWizardScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  // Step 1: File selection
  File? _selectedFile;
  ParsedImportData? _parsedData;
  ImportSourceType? _sourceType;

  // Step 2: Entity type
  ImportEntityType? _selectedEntityType;

  // Step 3: Column mapping
  final Map<String, ColumnMapping> _columnMappings = {};

  // Step 4: Validation
  ImportValidationResult? _validationResult;

  // Step 5: Import
  bool _importing = false;
  int _importedCount = 0;
  int _failedCount = 0;
  String? _importError;

  // Step 6: Audit
  ImportAuditEntry? _auditEntry;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_currentStep < 5) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _onPageChanged(int page) {
    setState(() => _currentStep = page);
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx', 'xls'],
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final file = File(result.files.single.path!);
        setState(() {
          _selectedFile = file;
          _parsedData = null;
          _sourceType = null;
          _validationResult = null;
        });
        await _parseFile(file);
      }
    } catch (e) {
      _showError('فشل اختيار الملف: $e');
    }
  }

  Future<void> _parseFile(File file) async {
    try {
      final parsed = await DataImporter.parseFile(file);
      setState(() {
        _parsedData = parsed;
        _sourceType = parsed.sourceType;
      });
    } catch (e) {
      _showError('فشل قراءة الملف: $e');
    }
  }

  Future<void> _validateMappings() async {
    if (_selectedEntityType == null || _parsedData == null) return;

    final mappings = _columnMappings.values.toList();
    final result = DataImporter.validateImport(
      entityType: _selectedEntityType!,
      parsedData: _parsedData!,
      mappings: mappings,
      projectId: widget.projectId,
    );

    setState(() => _validationResult = result);

    if (result.canImport) {
      _nextStep();
    } else {
      _showError('يوجد أخطاء في التحقق: ${result.globalErrors.join(', ')}');
    }
  }

  Future<void> _performImport() async {
    if (_validationResult == null || _parsedData == null) return;

    setState(() {
      _importing = true;
      _importedCount = 0;
      _failedCount = 0;
      _importError = null;
    });

    try {
      final validRows =
          _validationResult!.rowResults.where((r) => r.isValid).toList();
      final total = validRows.length;

      for (int i = 0; i < validRows.length; i++) {
        final row = validRows[i];
        try {
          await _insertRow(_selectedEntityType!, row.mappedValues);
          _importedCount++;
        } catch (e) {
          _failedCount++;
          debugPrint('Import row failed: $e');
        }

        if (mounted) {
          setState(() {});
        }
      }

      // Create audit entry
      _auditEntry = ImportAuditEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        timestamp: DateTime.now(),
        entityType: _selectedEntityType!,
        fileName: _selectedFile!.path.split('/').last,
        totalRows: _parsedData!.rows.length,
        importedRows: _importedCount,
        failedRows: _validationResult!.invalidRows + _failedCount,
        userId: widget.userId,
      );

      _nextStep();
    } catch (e) {
      setState(() => _importError = e.toString());
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  Future<void> _insertRow(
      ImportEntityType type, Map<String, dynamic> values) async {
    // This would insert into the appropriate Drift table
    // For now, we simulate the insert
    await Future.delayed(const Duration(milliseconds: 10));
    // In real implementation, use the appropriate DAO or database.insert()
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('معالج استيراد البيانات'),
        leading: _currentStep > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _previousStep,
              )
            : null,
        actions: [
          if (_currentStep > 0 && _currentStep < 5)
            TextButton(
              onPressed: _nextStep,
              child: Text(_currentStep == 4 ? 'استيراد' : 'التالي'),
            ),
        ],
      ),
      body: Column(
        children: [
          // Step indicator
          _StepIndicator(currentStep: _currentStep),
          // Page content
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: _onPageChanged,
              children: [
                _buildStep1FileSelection(),
                _buildStep2EntityType(),
                _buildStep3ColumnMapping(),
                _buildStep4Validation(),
                _buildStep5Import(),
                _buildStep6Audit(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1FileSelection() {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.upload_file,
            size: 80,
            color: theme.colorScheme.primary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 24),
          Text(
            'اختر ملف البيانات',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'يدعم الملفات: CSV، XLSX، XLS\nالترميز المقترح: UTF-8',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          if (_selectedFile == null) ...[
            FilledButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.folder_open),
              label: const Text('اختيار ملف'),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.insert_drive_file,
                            color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedFile!.path.split('/').last,
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(
                                'النوع: ${_sourceType?.name.toUpperCase() ?? 'غير معروف'}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() {
                            _selectedFile = null;
                            _parsedData = null;
                          }),
                        ),
                      ],
                    ),
                    if (_parsedData != null) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _StatChip(
                            label: 'الأعمدة',
                            value: _parsedData!.columnCount.toString(),
                          ),
                          _StatChip(
                            label: 'الصفوف',
                            value: _parsedData!.rowCount.toString(),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _parsedData != null && _parsedData!.rows.isNotEmpty
                  ? _nextStep
                  : null,
              child: const Text('التالي: اختيار نوع البيانات'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep2EntityType() {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'اختر نوع البيانات للاستيراد',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'حدد نوع الكيان الذي تريد استيراد بياناته',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.5,
              children: ImportEntityType.values.map((type) {
                final selected = _selectedEntityType == type;
                return InkWell(
                  onTap: () => setState(() => _selectedEntityType = type),
                  borderRadius: BorderRadius.circular(12),
                  child: Card(
                    color: selected
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _getEntityIcon(type),
                            size: 32,
                            color: selected
                                ? theme.colorScheme.onPrimaryContainer
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            type.arabicName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSurface,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep3ColumnMapping() {
    final theme = Theme.of(context);

    if (_parsedData == null || _selectedEntityType == null) {
      return const Center(child: Text('بيانات غير مكتملة'));
    }

    final targetFields = ImportTargetFields.getFields(_selectedEntityType!);
    final headers = _parsedData!.headers;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ربط الأعمدة',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'اختر العمود من الملف لكل حقل مطلوب',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              itemCount: targetFields.length,
              itemBuilder: (context, index) {
                final field = targetFields[index];
                final currentMapping = _columnMappings[field.name];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                field.displayLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: field.required
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            if (!field.required)
                              Chip(
                                label: Text('اختياري',
                                    style: theme.textTheme.labelSmall),
                                backgroundColor:
                                    theme.colorScheme.surfaceContainerHighest,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: currentMapping?.sourceColumn,
                          decoration: const InputDecoration(
                            labelText: 'اختر عمود من الملف',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text('— غير محدد —'),
                            ),
                            ...headers.map((h) => DropdownMenuItem(
                                  value: h,
                                  child: Text(h),
                                )),
                          ],
                          onChanged: (value) {
                            setState(() {
                              if (value == null || value.isEmpty) {
                                _columnMappings.remove(field.name);
                              } else {
                                _columnMappings[field.name] = ColumnMapping(
                                  sourceColumn: value,
                                  targetField: field.name,
                                  required: field.required,
                                );
                              }
                            });
                          },
                        ),
                        if (field.defaultValue != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'القيمة الافتراضية: ${field.defaultValue}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _columnMappings.isNotEmpty ? _validateMappings : null,
            child: const Text('التحقق والاستمرار'),
          ),
        ],
      ),
    );
  }

  Widget _buildStep4Validation() {
    final theme = Theme.of(context);

    if (_validationResult == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final result = _validationResult!;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'نتائج التحقق',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          // Summary cards
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  label: 'إجمالي الصفوف',
                  value: result.totalRows.toString(),
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryCard(
                  label: 'صفوف صحيحة',
                  value: result.validRows.toString(),
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryCard(
                  label: 'صفوف خاطئة',
                  value: result.invalidRows.toString(),
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Global errors/warnings
          if (result.globalErrors.isNotEmpty) ...[
            Text(
              'أخطاء عامة',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            ...result.globalErrors.map((e) => _ErrorItem(message: e)),
            const SizedBox(height: 16),
          ],
          if (result.globalWarnings.isNotEmpty) ...[
            Text(
              'تحذيرات عامة',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.tertiary,
              ),
            ),
            const SizedBox(height: 8),
            ...result.globalWarnings.map((w) => _WarningItem(message: w)),
            const SizedBox(height: 16),
          ],
          // Row details
          Text(
            'تفاصيل الصفوف (أول 20 صف)',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: result.rowResults.take(20).length,
              itemBuilder: (context, index) {
                final row = result.rowResults[index];
                return _RowValidationTile(row: row);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep5Import() {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_importing) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              'جاري الاستيراد...',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'تم استيراد $_importedCount من ${_validationResult?.validRows ?? 0} صف',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value:
                  _validationResult != null && _validationResult!.validRows > 0
                      ? _importedCount / _validationResult!.validRows
                      : 0,
            ),
            if (_failedCount > 0) ...[
              const SizedBox(height: 16),
              Text(
                'فشل: $_failedCount صفوف',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ] else if (_importError != null) ...[
            Icon(Icons.error_outline, size: 64, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'فشل الاستيراد',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _importError!,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => setState(() {
                _importError = null;
                _importing = false;
              }),
              child: const Text('إعادة المحاولة'),
            ),
          ] else if (_auditEntry != null) ...[
            Icon(Icons.check_circle_outline, size: 64, color: Colors.green),
            const SizedBox(height: 16),
            Text(
              'اكتمل الاستيراد بنجاح',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'تم استيراد $_importedCount صف، فشل $_failedCount صف',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _nextStep,
              child: const Text('عرض سجل التدقيق'),
            ),
          ] else ...[
            Icon(Icons.cloud_upload_outlined,
                size: 64, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              'جاهز للاستيراد',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'سيتم استيراد ${_validationResult?.validRows ?? 0} صف صحيح',
              style: theme.textTheme.bodyLarge,
            ),
            if ((_validationResult?.invalidRows ?? 0) > 0) ...[
              const SizedBox(height: 4),
              Text(
                'سيتم تخطي ${_validationResult!.invalidRows} صف خاطئ',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: _performImport,
              icon: const Icon(Icons.download),
              label: const Text('بدء الاستيراد'),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep6Audit() {
    final theme = Theme.of(context);
    final audit = _auditEntry;

    if (audit == null) {
      return const Center(child: Text('لا يوجد سجل تدقيق'));
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'سجل التدقيق',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _AuditRow(label: 'المعرف', value: audit.id),
                  _AuditRow(
                      label: 'الوقت', value: _formatDateTime(audit.timestamp)),
                  _AuditRow(
                      label: 'نوع الكيان', value: audit.entityType.arabicName),
                  _AuditRow(label: 'اسم الملف', value: audit.fileName),
                  _AuditRow(
                      label: 'إجمالي الصفوف',
                      value: audit.totalRows.toString()),
                  _AuditRow(
                    label: 'صفوف مستوردة',
                    value: audit.importedRows.toString(),
                    valueColor: Colors.green,
                  ),
                  _AuditRow(
                    label: 'صفوف فاشلة',
                    value: audit.failedRows.toString(),
                    valueColor:
                        audit.failedRows > 0 ? theme.colorScheme.error : null,
                  ),
                  _AuditRow(label: 'المستخدم', value: audit.userId),
                  if (audit.notes != null)
                    _AuditRow(label: 'ملاحظات', value: audit.notes!),
                ],
              ),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إتمام'),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    return '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  IconData _getEntityIcon(ImportEntityType type) {
    return switch (type) {
      ImportEntityType.roads => Icons.add_road,
      ImportEntityType.stations => Icons.location_on,
      ImportEntityType.workItems => Icons.construction,
      ImportEntityType.layers => Icons.layers,
      ImportEntityType.typicalSections => Icons.view_column,
      ImportEntityType.boqItems => Icons.receipt_long,
      ImportEntityType.basins => Icons.pool,
      ImportEntityType.projects => Icons.folder,
    };
  }
}

/// Step indicator widget.
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.currentStep});

  final int currentStep;

  static const _stepLabels = [
    '1. الملف',
    '2. النوع',
    '3. الأعمدة',
    '4. التحقق',
    '5. الاستيراد',
    '6. التدقيق',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_stepLabels.length, (index) {
          final isActive = index <= currentStep;
          final isCurrent = index == currentStep;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isActive
                      ? (isCurrent
                          ? theme.colorScheme.primary
                          : theme.colorScheme.primaryContainer)
                      : theme.colorScheme.surfaceContainerHighest,
                  border: Border.all(
                    color: isActive
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    width: 2,
                  ),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isActive
                          ? (isCurrent
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onPrimaryContainer)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _stepLabels[index],
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.normal,
                  color: isActive
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(value,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        Text(label,
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard(
      {required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: color.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(value,
                style: theme.textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700, color: color)),
            Text(label,
                style: theme.textTheme.labelMedium?.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _ErrorItem extends StatelessWidget {
  const _ErrorItem({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.error, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
              child: Text(message,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error))),
        ],
      ),
    );
  }
}

class _WarningItem extends StatelessWidget {
  const _WarningItem({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.warning_amber,
              size: 16, color: theme.colorScheme.tertiary),
          const SizedBox(width: 8),
          Expanded(
              child: Text(message,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.tertiary))),
        ],
      ),
    );
  }
}

class _RowValidationTile extends StatelessWidget {
  const _RowValidationTile({required this.row});

  final RowValidationResult row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      color: row.isValid
          ? Colors.green.withValues(alpha: 0.05)
          : theme.colorScheme.errorContainer.withValues(alpha: 0.3),
      child: ListTile(
        dense: true,
        leading: Icon(
          row.isValid ? Icons.check_circle : Icons.error,
          color: row.isValid ? Colors.green : theme.colorScheme.error,
        ),
        title: Text('صف ${row.rowIndex + 1}',
            style: theme.textTheme.labelMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        subtitle: row.hasErrors
            ? Text(row.errors.join('; '),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error))
            : row.hasWarnings
                ? Text(row.warnings.join('; '),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.tertiary))
                : null,
        trailing: Text('${row.mappedValues.length} حقل',
            style: theme.textTheme.labelSmall),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(
              child: Text(value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600, color: valueColor))),
        ],
      ),
    );
  }
}
