import '../../data/local/app_database.dart';

/// A decided WIR can be resubmitted only when its overall decision was a
/// rejection or a partial approval (spec 09).
const Set<String> wirResubmittableStatuses = {
  'NOT_APPROVED',
  'PARTIALLY_APPROVED',
};

/// True when [wir] is a decided WIR whose non-approved ranges may be corrected
/// and resubmitted as a new linked attempt.
bool canResubmitWir(Wir wir) =>
    wirResubmittableStatuses.contains(wir.overallStatus);

/// Builds the local DRAFT that supersedes [previous].
///
/// The new WIR keeps the same road/layer/element/range/width, links back with
/// `supersedes_wir_id`, and increments `attempt_no`. It starts as a fresh draft
/// so the contractor can edit it in [WirFormScreen]. No server-side ids are
/// assigned here; an empty `req_no` is filled by the server on sync.
Wir buildResubmissionDraft(
  Wir previous, {
  required String id,
  required DateTime now,
  String? createdBy,
}) {
  return Wir(
    id: id,
    reqNo: '',
    projectId: previous.projectId,
    companyId: previous.companyId,
    targetType: previous.targetType,
    roadId: previous.roadId,
    basinId: previous.basinId,
    element: previous.element,
    layerId: previous.layerId,
    layerDepthM: previous.layerDepthM,
    fromStationM: previous.fromStationM,
    toStationM: previous.toStationM,
    widthM: previous.widthM,
    targetAreaM2: previous.targetAreaM2,
    inspectionDescription: previous.inspectionDescription,
    status: 'DRAFT',
    overallStatus: 'PENDING',
    submittedAt: null,
    decidedAt: null,
    withdrawnAt: null,
    withdrawalReason: null,
    clientCapturedAt: now,
    clientClockOffsetS: previous.clientClockOffsetS,
    surveyComments: null,
    consultantComments: null,
    attemptNo: previous.attemptNo + 1,
    supersedesWirId: previous.id,
    qcName: previous.qcName,
    qaName: previous.qaName,
    signatoriesJson: '{}',
    qrToken: '',
    qrRevoked: false,
    createdBy: createdBy ?? previous.createdBy,
    isDeleted: false,
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}
