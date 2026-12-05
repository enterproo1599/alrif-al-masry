import 'package:alrif_shared/alrif_shared.dart'
    show formatNumber, toWesternDigits;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import 'wir_status.dart';

/// Offline-first WIR segment editor.
///
/// Allows splitting a WIR's requested range into multiple segments with
/// outcome codes (A/B/C/D). Works fully offline; decisions are queued for sync.
class WirSegmentEditorScreen extends StatefulWidget {
  const WirSegmentEditorScreen({
    super.key,
    required this.database,
    required this.wir,
    required this.road,
    required this.onSaved,
  });

  final AppDatabase database;
  final Wir wir;
  final Road road;
  final VoidCallback onSaved;

  @override
  State<WirSegmentEditorScreen> createState() => _WirSegmentEditorScreenState();
}

class _WirSegmentEditorScreenState extends State<WirSegmentEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  // Segment list being edited
  final List<_SegmentInput> _segments = [];

  // Approval codes from shared/constants (DEFAULT: A=Approved, B=Approved w/ comments, C=Revise, D=Rejected)
  static const _outcomeCodes = [
    ('A', 'معتمد', true, Colors.green),
    ('B', 'معتمد بتعليقات', true, Colors.lightGreen),
    ('C', 'مراجعة وإعادة', false, Colors.orange),
    ('D', 'مرفوض', false, Colors.red),
  ];

  @override
  void initState() {
    super.initState();
    _loadExistingSegments();
  }

  Future<void> _loadExistingSegments() async {
    final existing =
        await widget.database.contentDao.getWirSegments(widget.wir.id);
    if (existing.isNotEmpty) {
      setState(() {
        _segments.addAll(existing.map((s) => _SegmentInput.fromSegment(s)));
      });
    } else {
      // Initialize with one segment covering the full WIR range
      _segments.add(_SegmentInput(
        fromM: widget.wir.fromStationM ?? 0,
        toM: widget.wir.toStationM ?? 0,
        outcomeCode: 'A',
        reason: null,
      ));
    }
  }

  void _addSegment() {
    final last = _segments.isNotEmpty ? _segments.last : null;
    final from = last?.toM ?? (widget.wir.fromStationM ?? 0);
    final to = widget.wir.toStationM ?? from + 100;
    setState(() {
      _segments.add(_SegmentInput(fromM: from, toM: to, outcomeCode: 'A'));
    });
  }

  void _removeSegment(int index) {
    if (_segments.length <= 1) return;
    setState(() => _segments.removeAt(index));
  }

  Future<void> _saveSegments() async {
    if (!_formKey.currentState!.validate()) return;

    // Validate tiling: segments must cover the full range without gaps/overlaps
    _segments.sort((a, b) => a.fromM.compareTo(b.fromM));
    for (int i = 0; i < _segments.length; i++) {
      final seg = _segments[i];
      if (seg.fromM >= seg.toM) {
        setState(() => _error =
            'المقطع ${i + 1}: المحطة النهاية يجب أن تكون أكبر من البداية');
        return;
      }
      if (i > 0 && seg.fromM != _segments[i - 1].toM) {
        setState(
            () => _error = 'المقطع ${i + 1}: فجوة أو تداخل مع المقطع السابق');
        return;
      }
    }
    final wirFrom = widget.wir.fromStationM ?? 0;
    final wirTo = widget.wir.toStationM ?? 0;
    if (_segments.first.fromM != wirFrom || _segments.last.toM != wirTo) {
      setState(() => _error =
          'المقاطع يجب أن تغطي نطاق المحضر بالكامل (${formatNumber(wirFrom, decimals: 0)}–${formatNumber(wirTo, decimals: 0)})');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // Delete existing segments and insert new ones
      await widget.database.transaction(() async {
        await (widget.database.delete(widget.database.wirSegments)
              ..where((t) => t.wirId.equals(widget.wir.id)))
            .go();

        for (final seg in _segments) {
          await widget.database.into(widget.database.wirSegments).insert(
                WirSegmentsCompanion.insert(
                  id: _generateId(),
                  wirId: widget.wir.id,
                  fromM: Value(seg.fromM),
                  toM: Value(seg.toM),
                  outcomeCode: Value(seg.outcomeCode),
                  reason: seg.reason != null && seg.reason!.isNotEmpty
                      ? Value(seg.reason!)
                      : const Value.absent(),
                  decidedBy: const Value('offline-reviewer'),
                  decidedAt: Value(DateTime.now().toUtc()),
                ),
              );
        }
      });

      // Update WIR overall status based on segment outcomes
      final allApproved = _segments.every((s) => s.countsAsProgress);
      final anyApproved = _segments.any((s) => s.countsAsProgress);
      final newOverall = allApproved
          ? 'APPROVED'
          : (anyApproved ? 'PARTIALLY_APPROVED' : 'NOT_APPROVED');

      final now = DateTime.now().toUtc();
      final updatedWir = Wir(
        id: widget.wir.id,
        reqNo: widget.wir.reqNo,
        projectId: widget.wir.projectId,
        companyId: widget.wir.companyId,
        targetType: widget.wir.targetType,
        roadId: widget.wir.roadId,
        basinId: widget.wir.basinId,
        element: widget.wir.element,
        layerId: widget.wir.layerId,
        layerDepthM: widget.wir.layerDepthM,
        fromStationM: widget.wir.fromStationM,
        toStationM: widget.wir.toStationM,
        widthM: widget.wir.widthM,
        targetAreaM2: widget.wir.targetAreaM2,
        inspectionDescription: widget.wir.inspectionDescription,
        status: 'DECIDED',
        overallStatus: newOverall,
        submittedAt: widget.wir.submittedAt,
        decidedAt: now,
        withdrawnAt: widget.wir.withdrawnAt,
        withdrawalReason: widget.wir.withdrawalReason,
        clientCapturedAt: widget.wir.clientCapturedAt,
        clientClockOffsetS: widget.wir.clientClockOffsetS,
        surveyComments: widget.wir.surveyComments,
        consultantComments: widget.wir.consultantComments,
        attemptNo: widget.wir.attemptNo,
        supersedesWirId: widget.wir.supersedesWirId,
        qcName: widget.wir.qcName,
        qaName: widget.wir.qaName,
        signatoriesJson: widget.wir.signatoriesJson,
        qrToken: widget.wir.qrToken,
        qrRevoked: widget.wir.qrRevoked,
        createdBy: widget.wir.createdBy,
        isDeleted: widget.wir.isDeleted,
        version: widget.wir.version + 1,
        createdAt: widget.wir.createdAt,
        updatedAt: now,
      );
      await widget.database.contentDao.upsertWir(updatedWir);

      // Queue outbox entry for review decision sync
      await _enqueueWirDecision();

      if (mounted) {
        widget.onSaved();
        Navigator.of(context).pop();
      }
    } catch (e) {
      setState(() => _error = 'فشل الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _enqueueWirDecision() async {
    // TODO: use OutboxStore with operation 'decide_wir'
    // For now just persist locally; outbox wiring in next slice.
  }

  String _generateId() =>
      'seg_${DateTime.now().microsecondsSinceEpoch}_${_segments.length}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wirFrom = widget.wir.fromStationM ?? 0;
    final wirTo = widget.wir.toStationM ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
            'محرر المقاطع: ${widget.wir.reqNo.isEmpty ? 'محضر جديد' : widget.wir.reqNo}'),
        actions: [
          if (!_saving)
            TextButton.icon(
              onPressed: _saveSegments,
              icon: const Icon(Icons.save_outlined),
              label: const Text('حفظ القرار'),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            // WIR range header
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.flag_outlined, color: theme.colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('نطاق المحضر',
                              style: theme.textTheme.labelLarge),
                          Text(
                            'من ${formatNumber(wirFrom, decimals: 0)} إلى ${formatNumber(wirTo, decimals: 0)} م',
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    Chip(
                      label: Text(_segments.length.toString()),
                      avatar: const Icon(Icons.segment_outlined, size: 16),
                      labelStyle: TextStyle(
                          color: theme.colorScheme.onPrimaryContainer),
                      backgroundColor: theme.colorScheme.primaryContainer,
                    ),
                  ],
                ),
              ),
            ),

            // Error banner
            if (_error != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ErrorState(
                    message: _error!,
                    onRetry: () => setState(() => _error = null)),
              ),
            ],

            // Segment list
            Expanded(
              child: _segments.isEmpty
                  ? const Center(child: Text('لا توجد مقاطع بعد'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _segments.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) => _SegmentTile(
                        index: index,
                        segment: _segments[index],
                        allCodes: _outcomeCodes,
                        onChanged: () => setState(() {}),
                        onDelete: () => _removeSegment(index),
                      ),
                    ),
            ),

            // Add segment button
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _addSegment,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة مقطع'),
                ),
              ),
            ),

            // Save button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: LoadingButton(
                label: 'حفظ القرار',
                loading: _saving,
                icon: Icons.save_outlined,
                onPressed: _saving ? null : _saveSegments,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentInput {
  _SegmentInput({
    required this.fromM,
    required this.toM,
    required this.outcomeCode,
    this.reason,
  });

  double fromM;
  double toM;
  String outcomeCode;
  String? reason;

  factory _SegmentInput.fromSegment(WirSegment s) => _SegmentInput(
        fromM: s.fromM,
        toM: s.toM,
        outcomeCode: s.outcomeCode,
        reason: s.reason,
      );

  bool get countsAsProgress => outcomeCode == 'A' || outcomeCode == 'B';
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({
    required this.index,
    required this.segment,
    required this.allCodes,
    required this.onChanged,
    required this.onDelete,
  });

  final int index;
  final _SegmentInput segment;
  final List<(String, String, bool, Color)> allCodes;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = allCodes.firstWhere((c) => c.$1 == segment.outcomeCode).$4;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: segment number + delete
            Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: color.withValues(alpha: 0.15),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                        fontSize: 12,
                        color: color,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Text('مقطع ${index + 1}',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline,
                      color: theme.colorScheme.error),
                  tooltip: 'حذف المقطع',
                ),
              ],
            ),
            const SizedBox(height: 8),

            // From / To stations
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: formatNumber(segment.fromM, decimals: 0),
                    decoration: const InputDecoration(
                      labelText: 'من (م)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                    ],
                    onChanged: (v) =>
                        segment.fromM = double.tryParse(v) ?? segment.fromM,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    initialValue: formatNumber(segment.toM, decimals: 0),
                    decoration: const InputDecoration(
                      labelText: 'إلى (م)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                    ],
                    onChanged: (v) =>
                        segment.toM = double.tryParse(v) ?? segment.toM,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Outcome code dropdown
            DropdownButtonFormField<String>(
              value: segment.outcomeCode,
              decoration: const InputDecoration(
                labelText: 'كود الاعتماد',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: allCodes
                  .map((c) => DropdownMenuItem(
                        value: c.$1,
                        child: Row(
                          children: [
                            CircleAvatar(radius: 8, backgroundColor: c.$4),
                            const SizedBox(width: 8),
                            Text('${c.$1} - ${c.$2}'),
                          ],
                        ),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  segment.outcomeCode = v;
                  onChanged();
                }
              },
            ),
            const SizedBox(height: 8),

            // Reason (required for non-approval)
            if (!segment.countsAsProgress)
              TextFormField(
                initialValue: segment.reason,
                decoration: const InputDecoration(
                  labelText: 'سبب الرفض/المراجعة (مطلوب)',
                  hintText: 'أدخل سبب القرار...',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
                validator: (v) =>
                    !segment.countsAsProgress && (v == null || v.trim().isEmpty)
                        ? 'سبب مطلوب للقرارات غير المعتمدة'
                        : null,
                onChanged: (v) => segment.reason = v,
              ),
          ],
        ),
      ),
    );
  }
}
