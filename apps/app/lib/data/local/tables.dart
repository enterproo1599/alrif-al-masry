import 'package:drift/drift.dart';

/// Local mirror of the server project row.
///
/// Only fields needed to render the offline project picker and to interpret
/// stationing are kept. Server-only columns live in [settingsJson] when they
/// are required by the UI.
@DataClassName('Project')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get code => text().withDefault(const Constant(''))();
  TextColumn get nameAr => text().withDefault(const Constant(''))();
  TextColumn get nameEn => text().nullable()();
  RealColumn get declaredLengthM => real().nullable()();
  IntColumn get crsEpsg => integer().withDefault(const Constant<int>(32636))();
  RealColumn get stationIntervalM =>
      real().withDefault(const Constant<double>(20))();
  TextColumn get timezone =>
      text().withDefault(const Constant('Africa/Cairo'))();
  TextColumn get reviewMode =>
      text().withDefault(const Constant('sequential'))();
  BoolColumn get layerPrereqEnabled =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get overlapOverrideAllowed =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get guestVisibility =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get settingsJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local mirror of a road belonging to a cached project.
@TableIndex(name: 'roads_project_idx', columns: {#projectId})
@DataClassName('Road')
class Roads extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get axisCode => text().withDefault(const Constant(''))();
  TextColumn get nameAr => text().nullable()();
  RealColumn get declaredLengthM =>
      real().withDefault(const Constant<double>(0))();
  TextColumn get geometryJson => text().nullable()();
  IntColumn get crsEpsg => integer().withDefault(const Constant<int>(32636))();
  RealColumn get anchorStationM =>
      real().withDefault(const Constant<double>(0))();
  TextColumn get anchorPointJson => text().nullable()();
  TextColumn get companyId => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant<int>(1))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local mirror of a work item (earthworks, base layer, basin, etc.).
@TableIndex(name: 'work_items_project_idx', columns: {#projectId})
@DataClassName('WorkItem')
class WorkItems extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get code => text().withDefault(const Constant(''))();
  TextColumn get nameAr => text().withDefault(const Constant(''))();
  TextColumn get unit =>
      text().withDefault(const Constant('m'))(); // m, m2, m3, ml, count
  TextColumn get quantityBasis =>
      text().withDefault(const Constant('length'))(); // length, area, volume
  IntColumn get sortOrder => integer().withDefault(const Constant<int>(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local mirror of a layer (belongs to a work item, has sequence, prerequisites).
@TableIndex(name: 'layers_project_idx', columns: {#projectId})
@TableIndex(name: 'layers_work_item_idx', columns: {#workItemId})
@DataClassName('Layer')
class Layers extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get workItemId =>
      text().references(WorkItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get code => text().withDefault(const Constant(''))();
  TextColumn get nameAr => text().withDefault(const Constant(''))();
  IntColumn get sequenceNo => integer().withDefault(const Constant<int>(1))();
  TextColumn get requiresLayerId => text().nullable()();
  RealColumn get defaultWidthM => real().nullable()();
  RealColumn get defaultThicknessM => real().nullable()();
  RealColumn get compactionRequiredPct => real().nullable()();
  RealColumn get toleranceM => real().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local mirror of a typical section (road + layer + element -> width/thickness).
@TableIndex(name: 'typical_sections_road_idx', columns: {#roadId})
@DataClassName('TypicalSection')
class TypicalSections extends Table {
  TextColumn get id => text()();
  TextColumn get roadId =>
      text().references(Roads, #id, onDelete: KeyAction.cascade)();
  TextColumn get layerId =>
      text().references(Layers, #id, onDelete: KeyAction.cascade)();
  TextColumn get element =>
      text().withDefault(const Constant('BOTH'))(); // LEFT, RIGHT, CENTER, BOTH
  RealColumn get widthM => real().withDefault(const Constant<double>(0))();
  RealColumn get thicknessM => real().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local mirror of a BOQ item (design quantity per road/work-item/layer/element).
@TableIndex(name: 'boq_items_project_idx', columns: {#projectId})
@TableIndex(name: 'boq_items_road_idx', columns: {#roadId})
@DataClassName('BoqItem')
class BoqItems extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get roadId => text().nullable()();
  TextColumn get workItemId =>
      text().references(WorkItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get layerId => text().nullable()();
  TextColumn get element => text().withDefault(const Constant('BOTH'))();
  RealColumn get designQuantity =>
      real().withDefault(const Constant<double>(0))();
  TextColumn get unit => text().withDefault(const Constant('m'))();
  RealColumn get weightValue => real().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local mirror of a basin.
@TableIndex(name: 'basins_project_idx', columns: {#projectId})
@DataClassName('Basin')
class Basins extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get code => text().withDefault(const Constant(''))();
  TextColumn get nameAr => text().nullable()();
  TextColumn get basinType => text().nullable()();
  RealColumn get designVolumeM3 =>
      real().withDefault(const Constant<double>(0))();
  TextColumn get geometryJson => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant<int>(1))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local WIR header. Version is kept for optimistic review decisions.
@TableIndex(
  name: 'wirs_project_updated_idx',
  columns: {#projectId, #updatedAt},
)
@DataClassName('Wir')
class Wirs extends Table {
  TextColumn get id => text()();
  TextColumn get reqNo => text().withDefault(const Constant(''))();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get companyId => text().withDefault(const Constant(''))();
  TextColumn get targetType =>
      text().withDefault(const Constant('ROAD_SEGMENT'))();
  TextColumn get roadId =>
      text().nullable().references(Roads, #id, onDelete: KeyAction.setNull)();
  TextColumn get basinId => text().nullable()();
  TextColumn get element => text().withDefault(const Constant('BOTH'))();
  TextColumn get layerId => text().nullable()();
  RealColumn get layerDepthM => real().nullable()();
  RealColumn get fromStationM => real().nullable()();
  RealColumn get toStationM => real().nullable()();
  RealColumn get widthM => real().nullable()();
  RealColumn get targetAreaM2 => real().nullable()();
  TextColumn get inspectionDescription => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('DRAFT'))();
  TextColumn get overallStatus =>
      text().withDefault(const Constant('PENDING'))();
  DateTimeColumn get submittedAt => dateTime().nullable()();
  DateTimeColumn get decidedAt => dateTime().nullable()();
  DateTimeColumn get withdrawnAt => dateTime().nullable()();
  TextColumn get withdrawalReason => text().nullable()();
  DateTimeColumn get clientCapturedAt => dateTime().nullable()();
  IntColumn get clientClockOffsetS => integer().nullable()();
  TextColumn get surveyComments => text().nullable()();
  TextColumn get consultantComments => text().nullable()();
  IntColumn get attemptNo => integer().withDefault(const Constant<int>(1))();
  TextColumn get supersedesWirId =>
      text().nullable().references(Wirs, #id, onDelete: KeyAction.setNull)();
  TextColumn get qcName => text().nullable()();
  TextColumn get qaName => text().nullable()();
  TextColumn get signatoriesJson => text().withDefault(const Constant('{}'))();
  TextColumn get qrToken => text().withDefault(const Constant(''))();
  BoolColumn get qrRevoked => boolean().withDefault(const Constant(false))();
  TextColumn get createdBy => text().withDefault(const Constant(''))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant<int>(1))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Decided WIR segments are cached so progress and overlap checks stay usable
/// offline.
@TableIndex(
  name: 'wir_segments_wir_from_idx',
  columns: {#wirId, #fromM},
)
@DataClassName('WirSegment')
class WirSegments extends Table {
  TextColumn get id => text()();
  TextColumn get wirId =>
      text().references(Wirs, #id, onDelete: KeyAction.cascade)();
  RealColumn get fromM => real().withDefault(const Constant<double>(0))();
  RealColumn get toM => real().withDefault(const Constant<double>(0))();
  TextColumn get outcomeCode => text().withDefault(const Constant(''))();
  TextColumn get reason => text().nullable()();
  TextColumn get decidedBy => text().nullable()();
  DateTimeColumn get decidedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Durable client outbox. The idempotency key is generated once by the client
/// and reused on every retry; the server de-duplicates on the same value.
@TableIndex(
  name: 'outbox_status_next_attempt_idx',
  columns: {#status, #nextAttemptAt},
)
@DataClassName('OutboxEntry')
class OutboxEntries extends Table {
  TextColumn get id => text()();
  TextColumn get idempotencyKey => text()();
  TextColumn get operation => text()();
  TextColumn get entity => text()();
  TextColumn get entityId => text().nullable()();
  TextColumn get payloadJson => text().withDefault(const Constant('{}'))();
  IntColumn get baseVersion => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant<int>(0))();
  DateTimeColumn get nextAttemptAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  BoolColumn get needsAttention =>
      boolean().withDefault(const Constant(false))();
  TextColumn get lastError => text().nullable()();
  TextColumn get serverResultJson => text().nullable()();
  IntColumn get serverVersion => integer().nullable()();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get appliedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {idempotencyKey},
      ];
}

/// One delta-sync cursor per profile and project.
@DataClassName('SyncCursor')
class SyncCursors extends Table {
  TextColumn get profileId => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  IntColumn get lastSeq => integer().withDefault(const Constant<int>(0))();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {profileId, projectId};
}

/// Photos, documents, GPS and notes captured before a WIR exists remotely.
///
/// [wirId] intentionally has no foreign key: a draft attachment must be
/// insertable before the parent WIR is cached or created on the server.
@DataClassName('DraftAttachment')
class DraftAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get wirId => text().nullable()();
  TextColumn get projectId => text()
      .nullable()
      .references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text().withDefault(const Constant('PHOTO'))();
  TextColumn get localPath => text().withDefault(const Constant(''))();
  TextColumn get remotePath => text().nullable()();
  TextColumn get mimeType => text().withDefault(const Constant(''))();
  IntColumn get sizeBytes => integer().withDefault(const Constant<int>(0))();
  RealColumn get gpsLatitude => real().nullable()();
  RealColumn get gpsLongitude => real().nullable()();
  RealColumn get gpsAccuracyM => real().nullable()();
  DateTimeColumn get capturedAt => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get uploadStatus =>
      text().withDefault(const Constant('pending'))();
  TextColumn get outboxEntryId => text().nullable()();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached profile/company data used by the offline UI and review permissions.
@DataClassName('CachedProfile')
class CachedProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get fullName => text().withDefault(const Constant(''))();
  TextColumn get email => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get affiliation => text().withDefault(const Constant('guest'))();
  TextColumn get entityLabel => text().nullable()();
  TextColumn get companyId => text().nullable()();
  TextColumn get companyName => text().nullable()();
  TextColumn get role => text().withDefault(const Constant('guest'))();
  TextColumn get activationStatus =>
      text().withDefault(const Constant('pending'))();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();
  TextColumn get locale => text().withDefault(const Constant('ar'))();
  TextColumn get digits => text().withDefault(const Constant('western'))();
  TextColumn get settingsJson => text().withDefault(const Constant('{}'))();
  TextColumn get signaturePath => text().nullable()();
  TextColumn get stampPath => text().nullable()();
  DateTimeColumn get lastLoginAt => dateTime().nullable()();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Import batch audit log (mirrors server `imports` table).
@TableIndex(
  name: 'imports_project_idx',
  columns: {#projectId, #createdAt},
)
@DataClassName('ImportBatch')
class Imports extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get companyId => text().nullable();
  TextColumn get kind => text().withDefault(const Constant('KMZ'))();
  TextColumn get fileName => text().withDefault(const Constant(''))();
  TextColumn get fileHash => text().withDefault(const Constant(''))();
  TextColumn get storagePath => text().nullable();
  TextColumn get status => text().withDefault(const Constant('UPLOADED'))();
  IntColumn get rowCount => integer().withDefault(const Constant<int>(0))();
  IntColumn get errorCount => integer().withDefault(const Constant<int>(0))();
  TextColumn get summaryJson => text().withDefault(const Constant('{}'))();
  TextColumn get createdBy => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get committedAt => dateTime().nullable();
  DateTimeColumn get rolledBackAt => dateTime().nullable();

  @override
  Set<Column> get primaryKey => {id};
}

/// Imported geometry features (mirrors server `geometry_features` table).
@TableIndex(
  name: 'geometry_features_project_idx',
  columns: {#projectId},
)
@DataClassName('GeometryFeature')
class GeometryFeatures extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get roadId =>
      text().nullable().references(Roads, #id, onDelete: KeyAction.setNull)();
  TextColumn get featureType => text().withDefault(const Constant('POINT'))();
  TextColumn get geometryJson => text().withDefault(const Constant('{}'))();
  TextColumn get attributesJson => text().withDefault(const Constant('{}'))();
  TextColumn get sourceFileId => text().nullable();
  TextColumn get createdBy => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Import conflicts for reconciliation (mirrors server `import_conflicts` table).
@TableIndex(
  name: 'import_conflicts_import_idx',
  columns: {#importId},
)
@DataClassName('ImportConflict')
class ImportConflicts extends Table {
  TextColumn get id => text()();
  TextColumn get importId =>
      text().references(Imports, #id, onDelete: KeyAction.cascade)();
  IntColumn get rowNo => integer().withDefault(const Constant<int>(0))();
  TextColumn get rawJson => text().withDefault(const Constant('{}'))();
  TextColumn get error => text().withDefault(const Constant(''))();
  BoolColumn get resolved => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();

  @override
  Set<Column> get primaryKey => {id};
}
