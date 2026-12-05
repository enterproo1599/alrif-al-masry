import 'package:alrif_shared/alrif_shared.dart'
    show
        formatNumber,
        parseStationInput,
        validateOverlap,
        validateStationRange;
import 'package:drift/drift.dart' show innerJoin;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/local/app_database.dart';
import '../../ui/common/widgets.dart';
import 'wir_status.dart';
import 'wir_warning_banner.dart';

/// Offline-first WIR draft form.
///
/// Reads layers, typical sections, and BOQ from the Drift cache. Does not
/// require network; the created draft is queued in the outbox for later sync.
class WirFormScreen extends StatefulWidget {
  const WirFormScreen({
    super.key,
    required this.database,
    required this.project,
    required this.road,
    this.initialWir,
    required this.onSaved,
  });

  final AppDatabase database;
  final Project project;
  final Road road;
  final Wir? initialWir; // for editing existing draft
  final VoidCallback onSaved;

  @override
  State<WirFormScreen> createState() => _WirFormScreenState();
}

class _WirFormScreenState extends State<WirFormScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  // Controllers
  final _fromStationCtrl = TextEditingController();
  final _toStationCtrl = TextEditingController();
  final _widthCtrl = TextEditingController();
  final _inspectionCtrl = TextEditingController();
  final _qcNameCtrl = TextEditingController();
  final _qaNameCtrl = TextEditingController();

  // Selections
  String? _selectedLayerId;
  String? _selectedWorkItemId;
  String _selectedElement = 'BOTH'; // LEFT, RIGHT, CENTER, BOTH

  // Cached data
  late final Stream<List<WorkItem>> _workItemsStream;
  late final Stream<List<Layer>> _layersStream;
  late final Stream<List<TypicalSection>> _typicalSectionsStream;
  Stream<List<({double fromM, double toM})>>? _approvedRangesStream;

  @override
  void initState() {
    super.initState();
    _workItemsStream = widget.database.contentDao.watchWorkItemsForProject(
      widget.project.id,
    );
    _layersStream = widget.database.contentDao.watchLayersForProject(
      widget.project.id,
    );
    _typicalSectionsStream =
        widget.database.contentDao.watchTypicalSectionsForRoad(
      widget.road.id,
    );

    if (widget.initialWir != null) {
      _populateFromWir(widget.initialWir!);
      final layerId = _selectedLayerId;
      if (layerId != null) {
        _approvedRangesStream = _watchApprovedRanges(
          layerId: layerId,
          element: _selectedElement,
        );
      }
    }
  }

  /// Watches approved segments (codes A/B) on the same road, layer and lane.
  ///
  /// This is a read-only local query; the DAO is intentionally untouched.
  Stream<List<({double fromM, double toM})>> _watchApprovedRanges({
    required String layerId,
    required String element,
  }) {
    final elements = <String>[element];
    if (element != 'BOTH') elements.add('BOTH');
    final query = widget.database
        .select(widget.database.wirSegments)
        .join([
          innerJoin(
            widget.database.wirs,
            widget.database.wirs.id
                .equalsExp(widget.database.wirSegments.wirId),
          ),
        ])
      ..where(
        widget.database.wirs.roadId.equals(widget.road.id) &
            widget.database.wirs.isDeleted.equals(false) &
            widget.database.wirs.layerId.equals(layerId) &
            widget.database.wirs.status.equals('DECIDED') &
            widget.database.wirs.element.isIn(elements) &
            widget.database.wirSegments.outcomeCode.isIn(const ['A', 'B']),
      );
    return query.watch().map<List<({double fromM, double toM})>>((rows) {
      final ranges = <({double fromM, double toM})>[];
      for (final row in rows) {
        final segment = row.readTable(widget.database.wirSegments);
        ranges.add((fromM: segment.fromM, toM: segment.toM));
      }
      return ranges;
    });
  }

  void _setLayer(String? layerId) {
    setState(() {
      _selectedLayerId = layerId;
      _approvedRangesStream = layerId == null
          ? null
          : _watchApprovedRanges(
              layerId: layerId,
              element: _selectedElement,
            );
    });
  }

  void _setElement(String element) {
    setState(() {
      _selectedElement = element;
      final layerId = _selectedLayerId;
      _approvedRangesStream = layerId == null
          ? null
          : _watchApprovedRanges(layerId: layerId, element: element);
    });
  }

  void _populateFromWir(Wir wir) {
    _fromStationCtrl.text = wir.fromStationM?.toString() ?? '';
    _toStationCtrl.text = wir.toStationM?.toString() ?? '';
    _widthCtrl.text = wir.widthM?.toString() ?? '';
    _inspectionCtrl.text = wir.inspectionDescription ?? '';
    _qcNameCtrl.text = wir.qcName ?? '';
    _qaNameCtrl.text = wir.qaName ?? '';
    _selectedLayerId = wir.layerId;
    _selectedElement = wir.element;
    // workItemId would need to be derived from layer; keep null for now
  }

  @override
  void dispose() {
    _fromStationCtrl.dispose();
    _toStationCtrl.dispose();
    _widthCtrl.dispose();
    _inspectionCtrl.dispose();
    _qcNameCtrl.dispose();
    _qaNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedLayerId == null) {
      setState(() => _error = 'اختر طبقة العمل أولاً');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final now = DateTime.now().toUtc();
      final id = widget.initialWir?.id ?? _generateId();
      final wir = Wir(
        id: id,
        reqNo: widget.initialWir?.reqNo ?? '',
        projectId: widget.project.id,
        companyId: widget.initialWir?.companyId ?? '',
        targetType: 'ROAD_SEGMENT',
        roadId: widget.road.id,
        basinId: widget.initialWir?.basinId,
        element: _selectedElement,
        layerId: _selectedLayerId!,
        layerDepthM: null, // could be derived from typical section
        fromStationM: parseStationInput(_fromStationCtrl.text),
        toStationM: parseStationInput(_toStationCtrl.text),
        widthM: double.tryParse(_widthCtrl.text),
        targetAreaM2: null,
        inspectionDescription: _inspectionCtrl.text.trim().isEmpty
            ? null
            : _inspectionCtrl.text.trim(),
        status: 'DRAFT',
        overallStatus: 'PENDING',
        attemptNo: widget.initialWir?.attemptNo ?? 1,
        supersedesWirId: widget.initialWir?.supersedesWirId,
        clientCapturedAt: now,
        qcName:
            _qcNameCtrl.text.trim().isEmpty ? null : _qcNameCtrl.text.trim(),
        qaName:
            _qaNameCtrl.text.trim().isEmpty ? null : _qaNameCtrl.text.trim(),
        signatoriesJson: '{}',
        qrToken: '',
        qrRevoked: false,
        createdBy: 'offline-user',
        isDeleted: false,
        version: widget.initialWir?.version ?? 1,
        createdAt: widget.initialWir?.createdAt ?? now,
        updatedAt: now,
      );

      await widget.database.contentDao.upsertWir(wir);

      // Queue outbox entry for sync
      await _enqueueWirCreate(wir);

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

  Future<void> _enqueueWirCreate(Wir wir) async {
    // TODO: use OutboxStore.enqueue with operation 'create_wir'
    // For now just persist locally; outbox wiring in next slice.
  }

  String _generateId() => 'wir_${DateTime.now().microsecondsSinceEpoch}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initialWir == null ? 'محضر جديد' : 'تعديل محضر'),
        actions: [
          if (!_saving)
            TextButton.icon(
              onPressed: _saveDraft,
              icon: const Icon(Icons.save_outlined),
              label: const Text('حفظ المسودة'),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Project / Road context
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'المشروع: ${widget.project.nameAr.isNotEmpty ? widget.project.nameAr : widget.project.code}',
                        style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text('الطريق: ${_roadName(widget.road)}',
                        style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Error banner
            if (_error != null) ...[
              ErrorState(
                  message: _error!,
                  onRetry: () => setState(() => _error = null)),
              const SizedBox(height: 16),
            ],

            // Work Item selector (determines available layers)
            StreamBuilder<List<WorkItem>>(
              stream: _workItemsStream,
              builder: (context, snapshot) {
                final items = snapshot.data ?? [];
                if (items.isEmpty) {
                  return const EmptyState(
                    icon: Icons.layers_outlined,
                    title: 'لا توجد بنود أعمال',
                    message: 'أضف بنود الأعمال من إعدادات المشروع أولاً.',
                  );
                }
                return DropdownButtonFormField<String>(
                  value: _selectedWorkItemId,
                  decoration: const InputDecoration(
                    labelText: 'بند العمل',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: items
                      .where((i) => i.isActive)
                      .map((i) => DropdownMenuItem(
                            value: i.id,
                            child: Text('${i.code} - ${i.nameAr}'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() {
                      _selectedWorkItemId = v;
                      _selectedLayerId = null;
                      _approvedRangesStream = null;
                    });
                  },
                  validator: (v) => v == null ? 'اختر بند العمل' : null,
                );
              },
            ),
            const SizedBox(height: 12),

            // Layer selector (filtered by selected work item)
            StreamBuilder<List<Layer>>(
              stream: _layersStream,
              builder: (context, snapshot) {
                var layers = snapshot.data ?? [];
                if (_selectedWorkItemId != null) {
                  layers = layers
                      .where((l) => l.workItemId == _selectedWorkItemId)
                      .toList();
                }
                layers = layers.where((l) => l.isActive).toList();
                layers.sort((a, b) => a.sequenceNo.compareTo(b.sequenceNo));

                if (layers.isEmpty) {
                  return const EmptyState(
                    icon: Icons.layers_outlined,
                    title: 'لا توجد طبقات لهذا البند',
                    message: 'أضف الطبقات من إعدادات المشروع.',
                  );
                }
                return DropdownButtonFormField<String>(
                  value: _selectedLayerId,
                  decoration: const InputDecoration(
                    labelText: 'طبقة العمل',
                    prefixIcon: Icon(Icons.layers_outlined),
                  ),
                  items: layers
                      .map((l) => DropdownMenuItem(
                            value: l.id,
                            child: Text(
                                '${l.sequenceNo}. ${l.nameAr} (${l.code})'),
                          ))
                      .toList(),
                  onChanged: _setLayer,
                  validator: (v) => v == null ? 'اختر طبقة العمل' : null,
                );
              },
            ),
            const SizedBox(height: 12),

            // Typical section info (auto-filled from road + layer + element)
            StreamBuilder<List<TypicalSection>>(
              stream: _typicalSectionsStream,
              builder: (context, snapshot) {
                final sections = snapshot.data ?? [];
                TypicalSection? match;
                if (_selectedLayerId != null) {
                  for (final s in sections) {
                    if (s.layerId == _selectedLayerId &&
                        s.element == _selectedElement &&
                        s.isActive) {
                      match = s;
                      break;
                    }
                  }
                }
                return Card(
                  margin: EdgeInsets.zero,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(Icons.straighten_outlined,
                            color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('المقطع النموذجي',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                              Text(
                                match != null
                                    ? 'عرض ${formatNumber(match!.widthM, decimals: 2)} م'
                                        '${match.thicknessM != null ? ' • سمك ${formatNumber(match!.thicknessM!, decimals: 2)} م' : ''}'
                                        ' • الجهة ${_elementLabel(_selectedElement)}'
                                    : 'لا يوجد مقطع نموذجي مطابق',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        if (match != null)
                          FilledButton.tonal(
                            onPressed: () {
                              _widthCtrl.text = match!.widthM.toString();
                            },
                            child: const Text('تعبئة العرض'),
                          )
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),

            // Element selector
            DropdownButtonFormField<String>(
              value: _selectedElement,
              decoration: const InputDecoration(
                labelText: 'الجهة',
                prefixIcon: Icon(Icons.drag_indicator_outlined),
              ),
              items: const [
                DropdownMenuItem(value: 'BOTH', child: Text('الجهتين (Both)')),
                DropdownMenuItem(value: 'LEFT', child: Text('يسار (Left)')),
                DropdownMenuItem(value: 'RIGHT', child: Text('يمين (Right)')),
                DropdownMenuItem(value: 'CENTER', child: Text('وسط (Center)')),
              ],
              onChanged: (v) => _setElement(v!),
            ),
            const SizedBox(height: 12),

            // From / To Station
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _fromStationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'من محطة (متر)',
                      prefixIcon: Icon(Icons.flag_outlined),
                    ),
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    validator: (v) {
                      if (v == null || v.trim().isEmpty)
                        return 'أدخل المحطة البداية';
                      final val = double.tryParse(v);
                      if (val == null || val < 0) return 'قيمة غير صالحة';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _toStationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'إلى محطة (متر)',
                      prefixIcon: Icon(Icons.flag_circle_outlined),
                    ),
                    keyboardType:
                        TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    validator: (v) {
                      if (v == null || v.trim().isEmpty)
                        return 'أدخل المحطة النهاية';
                      final val = double.tryParse(v);
                      if (val == null || val <= 0) return 'قيمة غير صالحة';
                      final from = double.tryParse(_fromStationCtrl.text) ?? 0;
                      if (val <= from) return 'يجب أن تكون أكبر من البداية';
                      final roadLen = widget.road.declaredLengthM;
                      if (roadLen > 0 && val > roadLen)
                        return 'تتجاوز طول الطريق';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Width (pre-filled from typical section)
            TextFormField(
              controller: _widthCtrl,
              decoration: const InputDecoration(
                labelText: 'العرض (متر)',
                prefixIcon: Icon(Icons.straighten_outlined),
              ),
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'أدخل العرض';
                final val = double.tryParse(v);
                if (val == null || val <= 0) return 'قيمة غير صالحة';
                return null;
              },
            ),
            const SizedBox(height: 12),

            // Inspection description
            TextFormField(
              controller: _inspectionCtrl,
              decoration: const InputDecoration(
                labelText: 'وصف الفحص',
                hintText: 'مثال: دمك - مساحة، طبقة أساس، ردم...',
                prefixIcon: Icon(Icons.description_outlined),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),

            // QC / QA names
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _qcNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'QC Name',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _qaNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'QA Name',
                      prefixIcon: Icon(Icons.verified_outlined),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Save button
            LoadingButton(
              label: 'حفظ المسودة',
              loading: _saving,
              icon: Icons.save_outlined,
              onPressed: _saving ? null : _saveDraft,
            ),
          ],
        ),
      ),
    );
  }

  String _roadName(Road road) {
    final arabic = road.nameAr?.trim() ?? '';
    if (arabic.isNotEmpty) return arabic;
    final axis = road.axisCode.trim();
    if (axis.isNotEmpty) return axis;
    return 'طريق بدون اسم';
  }

  String _elementLabel(String element) {
    return switch (element) {
      'LEFT' => 'يسار',
      'RIGHT' => 'يمين',
      'CENTER' => 'وسط',
      _ => 'الجهتين',
    };
  }
}
