/// KMZ/KML Import Screen.
///
/// Provides a complete import workflow:
/// 1. File picker (KMZ/KML)
/// 2. Preview parsed features
/// 3. Stationing reconciliation
/// 4. Confirm and upsert to roads/basins/stations + imports audit table

library;

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:alrif_shared/alrif_shared.dart'
    show formatStation, formatNumber, bidiIsolate;
import '../../data/local/app_database.dart';
import '../../data/local/tables.dart';
import 'kmz_parser.dart';
import 'kml_parser.dart';
import 'stationing_reconciler.dart';
import 'geometry_feature.dart';

/// Import screen state.
enum ImportStep { pickFile, preview, reconcile, confirm, completed, error }

/// Main import screen widget.
class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.database,
    required this.projectId,
    required this.currentUserId,
    this.onImportCompleted,
  });

  final AppDatabase database;
  final String projectId;
  final String currentUserId;
  final VoidCallback? onImportCompleted;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  ImportStep _step = ImportStep.pickFile;
  String? _errorMessage;
  PlatformFile? _pickedFile;
  Uint8List? _fileBytes;
  String? _fileHash;
  KmzParseResult? _parseResult;
  List<ImportedGeometryFeature> _importedFeatures = [];
  ReconciliationReport? _reconciliationReport;
  String? _selectedRoadId;
  String? _importBatchId;
  bool _isProcessing = false;

  // Road data for reconciliation
  List<Road> _roads = [];
  Road? _selectedRoad;

  @override
  void initState() {
    super.initState();
    _loadRoads();
  }

  Future<void> _loadRoads() async {
    final dao = widget.database.contentDao;
    _roads =
        await dao.getRoadsForProject(widget.projectId, includeDeleted: false);
    if (_roads.isNotEmpty && _selectedRoadId == null) {
      _selectedRoadId = _roads.first.id;
      _selectedRoad = _roads.first;
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['kmz', 'kml'],
        withData: true,
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        setState(() {
          _pickedFile = result.files.first;
          _fileBytes = _pickedFile!.bytes;
          _step = ImportStep.preview;
          _errorMessage = null;
        });
        await _parseFile();
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'فشل اختيار الملف: $e';
        _step = ImportStep.error;
      });
    }
  }

  Future<void> _parseFile() async {
    if (_fileBytes == null) return;

    setState(() => _isProcessing = true);

    try {
      // Compute file hash for audit
      _fileHash = _computeHash(_fileBytes!);

      // Parse KMZ or KML
      final result = await parseKmlOrKmz(_fileBytes!, parseAllKml: true);
      _parseResult = result;

      // Convert to imported features
      _importedFeatures = result.kmlResult.features
          .map((f) => f.toImportedFeature(
                projectId: widget.projectId,
                createdBy: widget.currentUserId,
                sourceFileId: _fileHash,
              ))
          .toList();

      if (result.hasErrors) {
        _errorMessage =
            'تحذيرات أثناء التحليل:\n${result.allErrors.join('\n')}';
      }

      setState(() {
        _isProcessing = false;
        if (_importedFeatures.isEmpty) {
          _errorMessage = 'لم يتم العثور على معالم جغرافية صالحة في الملف';
          _step = ImportStep.error;
        } else {
          _step = ImportStep.reconcile;
        }
      });
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _errorMessage = 'فشل تحليل الملف: $e';
        _step = ImportStep.error;
      });
    }
  }

  String _computeHash(Uint8List bytes) {
    // Simple hash for demo - in production use SHA-256
    int hash = 0;
    for (final b in bytes) {
      hash = (hash * 31 + b) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  Future<void> _runReconciliation() async {
    if (_selectedRoad == null) {
      setState(() => _errorMessage = 'الرجاء اختيار طريق للمطابقة');
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final reconciler = StationingReconciler();
      final report = reconciler.reconcile(
        importBatchId:
            _importBatchId ?? 'temp_${DateTime.now().millisecondsSinceEpoch}',
        roadId: _selectedRoad!.id,
        roadAxisCode: _selectedRoad!.axisCode,
        declaredLengthM: _selectedRoad!.declaredLengthM,
        anchorStationM: _selectedRoad!.anchorStationM,
        importedFeatures: _importedFeatures,
      );

      setState(() {
        _reconciliationReport = report;
        _isProcessing = false;
        _step = ImportStep.confirm;
      });
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _errorMessage = 'فشل المطابقة: $e';
        _step = ImportStep.error;
      });
    }
  }

  Future<void> _confirmImport() async {
    if (_reconciliationReport == null || _selectedRoad == null) return;

    setState(() => _isProcessing = true);

    try {
      final dao = widget.database.contentDao;
      final importBatchId =
          _importBatchId ?? 'import_${DateTime.now().millisecondsSinceEpoch}';

      // Create import batch record
      final importBatch = ImportsCompanion.insert(
        id: importBatchId,
        projectId: widget.projectId,
        companyId: const Value(null),
        kind: _pickedFile!.extension?.toUpperCase() == 'KMZ' ? 'KMZ' : 'KML',
        fileName: _pickedFile!.name,
        fileHash: _fileHash!,
        storagePath: const Value(null),
        status: 'CONFIRMED',
        rowCount: Value(_importedFeatures.length),
        errorCount: Value(_reconciliationReport!.errorCount),
        summaryJson:
            Value(const JsonEncoder().convert(_reconciliationReport!.toJson())),
        createdBy: widget.currentUserId,
        createdAt: DateTime.now().toUtc(),
      );

      await dao.insertImportBatch(importBatch);

      // Insert geometry features
      await dao.insertGeometryFeatures(_importedFeatures);

      // Update import batch as committed
      await dao.updateImportBatchStatus(
        importBatchId,
        'COMMITTED',
        committedAt: DateTime.now().toUtc(),
      );

      // TODO: Upsert to roads/basins/stations based on feature types
      // This would involve matching features to existing roads/basins
      // and creating stations where appropriate

      setState(() {
        _isProcessing = false;
        _step = ImportStep.completed;
        _importBatchId = importBatchId;
      });

      widget.onImportCompleted?.call();
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _errorMessage = 'فشل الحفظ: $e';
        _step = ImportStep.error;
      });
    }
  }

  void _reset() {
    setState(() {
      _step = ImportStep.pickFile;
      _pickedFile = null;
      _fileBytes = null;
      _fileHash = null;
      _parseResult = null;
      _importedFeatures = [];
      _reconciliationReport = null;
      _importBatchId = null;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('استيراد KMZ/KML'),
        leading: _step != ImportStep.pickFile
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: _step == ImportStep.completed
                    ? _reset
                    : () {
                        setState(() {
                          switch (_step) {
                            case ImportStep.preview:
                              _step = ImportStep.pickFile;
                              break;
                            case ImportStep.reconcile:
                              _step = ImportStep.preview;
                              break;
                            case ImportStep.confirm:
                              _step = ImportStep.reconcile;
                              break;
                            default:
                              _reset();
                          }
                        });
                      },
              )
            : null,
      ),
      body: _isProcessing
          ? const Center(child: CircularProgressIndicator())
          : _buildStepContent(),
    );
  }

  Widget _buildStepContent() {
    switch (_step) {
      case ImportStep.pickFile:
        return _buildPickFileStep();
      case ImportStep.preview:
        return _buildPreviewStep();
      case ImportStep.reconcile:
        return _buildReconcileStep();
      case ImportStep.confirm:
        return _buildConfirmStep();
      case ImportStep.completed:
        return _buildCompletedStep();
      case ImportStep.error:
        return _buildErrorStep();
    }
  }

  Widget _buildPickFileStep() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.file_upload_outlined,
                size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(
              'اختر ملف KMZ أو KML للاستيراد',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'يدعم الملفات المضغوطة (KMZ) وملفات KML المباشرة.\nسيتم استخراج المعالم الجغرافية ومطابقتها مع محطات الطرق.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.folder_open),
              label: const Text('اختيار ملف'),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewStep() {
    final features = _importedFeatures;
    final result = _parseResult!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // File info card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('معلومات الملف',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _InfoRow(label: 'الاسم', value: _pickedFile!.name),
                _InfoRow(
                    label: 'النوع',
                    value: _pickedFile!.extension?.toUpperCase() ?? 'KML'),
                _InfoRow(
                    label: 'الحجم', value: _formatBytes(_pickedFile!.size)),
                _InfoRow(label: 'الهاش', value: _fileHash ?? '—'),
                if (result.documentName != null)
                  _InfoRow(label: 'اسم المستند', value: result.documentName!),
                if (result.documentDescription != null)
                  _InfoRow(label: 'الوصف', value: result.documentDescription!),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Feature summary
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('المعالم المستخرجة',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _InfoRow(label: 'إجمالي المعالم', value: '${features.length}'),
                _InfoRow(
                  label: 'النقاط',
                  value:
                      '${features.where((f) => f.featureType == 'POINT').length}',
                ),
                _InfoRow(
                  label: 'الخطوط',
                  value:
                      '${features.where((f) => f.featureType == 'LINE').length}',
                ),
                _InfoRow(
                  label: 'المضلعات',
                  value:
                      '${features.where((f) => f.featureType == 'POLYGON').length}',
                ),
                _InfoRow(
                  label: 'مع محطات',
                  value: '${features.where((f) => f.stationM != null).length}',
                ),
                if (result.hasErrors) ...[
                  const SizedBox(height: 8),
                  Text(
                    'تحذيرات: ${result.allErrors.length}',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Feature list preview
        Text('معاينة المعالم (أول 20)',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: features.length.clamp(0, 20),
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final f = features[index];
            return ListTile(
              leading: _featureTypeIcon(f.featureType),
              title: Text(f.name ?? 'بدون اسم'),
              subtitle: Text(
                '${f.featureType} • ${f.attributes.length} خصائص${f.stationM != null ? ' • محطة: ${formatStation(f.stationM!)}' : ''}',
              ),
              dense: true,
            );
          },
        ),
        if (features.length > 20)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('... و ${features.length - 20} معالم أخرى',
                style: Theme.of(context).textTheme.bodySmall),
          ),

        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _runReconciliation,
          icon: const Icon(Icons.compare_arrows),
          label: const Text('مطابقة المحطات'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
        ),
      ],
    );
  }

  Widget _buildReconcileStep() {
    if (_reconciliationReport == null) {
      return const Center(child: Text('جاري المطابقة...'));
    }

    final report = _reconciliationReport!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Road selector
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('اختر الطريق للمطابقة',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedRoadId,
                  decoration: const InputDecoration(labelText: 'الطريق'),
                  items: _roads
                      .map((r) => DropdownMenuItem(
                            value: r.id,
                            child: Text('${r.axisCode} ${r.nameAr ?? ''}'),
                          ))
                      .toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedRoadId = value;
                      _selectedRoad = _roads.firstWhere((r) => r.id == value);
                      _reconciliationReport = null; // Reset report
                    });
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Reconciliation report
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('تقرير المطابقة',
                        style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    _StatusBadge(
                      isClean: report.isClean,
                      hasLengthMismatch: report.hasLengthMismatch,
                      hasUnmatchedStations: report.hasUnmatchedStations,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SelectableText(report.generateReport()),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Actions
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _step = ImportStep.preview),
                icon: const Icon(Icons.arrow_back),
                label: const Text('رجوع'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: report.isClean ||
                        report.hasLengthMismatch ||
                        report.hasUnmatchedStations
                    ? () => setState(() => _step = ImportStep.confirm)
                    : null,
                icon: const Icon(Icons.check_circle),
                label: const Text('تأكيد الاستيراد'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildConfirmStep() {
    final report = _reconciliationReport!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('تأكيد الاستيراد',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 16),
                Text(
                  'سيتم حفظ ${report.totalImportedStations} محطة و ${_importedFeatures.length} معالم '
                  'مرتبطة بالدفعة: ${_importBatchId ?? 'جديدة'}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                if (report.hasLengthMismatch) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'مطابقة الطول غير ضمن التحمل. الإجراء المقترح: ${report.lengthReconciliation.recommendedAction}',
                            style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const Text('هل تريد المتابعة؟'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _step = ImportStep.reconcile),
                icon: const Icon(Icons.arrow_back),
                label: const Text('رجوع'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: _confirmImport,
                icon: const Icon(Icons.save),
                label: const Text('حفظ والاستيراد'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompletedStep() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle,
                size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text('تم الاستيراد بنجاح',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'تم حفظ ${_importedFeatures.length} معالم جغرافية '
              'في دفعة الاستيراد $_importBatchId',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.add),
              label: const Text('استيراد ملف آخر'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorStep() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline,
                size: 64, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 16),
            Text('حدث خطأ', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'خطأ غير معروف',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.refresh),
              label: const Text('محاولة أخرى'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _featureTypeIcon(String type) {
    IconData icon;
    switch (type) {
      case 'POINT':
        icon = Icons.place;
        break;
      case 'LINE':
        icon = Icons.timeline;
        break;
      case 'POLYGON':
        icon = Icons.crop_free;
        break;
      default:
        icon = Icons.help_outline;
    }
    return CircleAvatar(child: Icon(icon, size: 20));
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.isClean,
    required this.hasLengthMismatch,
    required this.hasUnmatchedStations,
  });

  final bool isClean;
  final bool hasLengthMismatch;
  final bool hasUnmatchedStations;

  @override
  Widget build(BuildContext context) {
    if (isClean) {
      return Chip(
        label: const Text('نظيف'),
        backgroundColor: Colors.green.withValues(alpha: 0.1),
        labelStyle: TextStyle(color: Colors.green[700]),
        avatar: const Icon(Icons.check_circle, color: Colors.green, size: 16),
      );
    }

    final issues = <String>[];
    if (hasLengthMismatch) issues.add('طول');
    if (hasUnmatchedStations) issues.add('محطات');

    return Chip(
      label: Text('يحتاج مراجعة: ${issues.join('، ')}'),
      backgroundColor: Colors.orange.withValues(alpha: 0.1),
      labelStyle: TextStyle(color: Colors.orange[700]),
      avatar: const Icon(Icons.warning, color: Colors.orange, size: 16),
    );
  }
}

/// Entry point for the import flow from MapScreen or elsewhere.
Future<void> showImportScreen({
  required BuildContext context,
  required AppDatabase database,
  required String projectId,
  required String currentUserId,
  VoidCallback? onCompleted,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ImportScreen(
        database: database,
        projectId: projectId,
        currentUserId: currentUserId,
        onImportCompleted: onCompleted,
      ),
    ),
  );
}
