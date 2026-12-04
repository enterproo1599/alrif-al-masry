## 9. WIR LIFECYCLE, SEGMENTS & PROGRESS (DB + Edge Function enforced)

States: DRAFT -> SUBMITTED -> SURVEY_REVIEW -> CONSULTANT_REVIEW -> DECIDED; plus WITHDRAWN (contractor cancels before DECIDED, with reason). Each transition: allowed roles only, mandatory reason for any non-approval or withdrawal, audit entry.

Decisions are per segment (partial approval supported): reviewer splits the requested range on a station strip, assigns an approval code to each part. overall_status is derived: all counts_as_progress = APPROVED; mixed = PARTIALLY_APPROVED; none = NOT_APPROVED.

Decided WIRs are immutable. Corrections after decision go through wir_amendments (who, why, before/after, role-restricted); progress views recompute from the amended state.

Resubmission: contractor creates a NEW WIR with supersedes_wir_id and attempt_no = previous + 1, covering ONLY ranges that were non-approved (validated). A chain view shows all attempts. Only segments with counts_as_progress=true count, and only the latest per location.

Overlap detection: on submit, block overlapping ranges on the same road/layer/element among active WIRs, with an explanation; consultant may override with reason (audited).

Layer prerequisites (configurable, DEFAULT on): a WIR for layer N is blocked unless layer N−1 has approved segments covering the same range; consultant override with reason.

Offline decisions: reviewers may record decisions offline; each carries expected_version. On sync, the server applies it if the version matches, otherwise it goes to a "Needs attention" conflict list for the reviewer. Contractors submitting offline get server submitted_at at sync time (client_captured_at retained).

Notifications (R1): push + in-app on submitted, assigned for review, decided, withdrawn, resubmitted, comment mention.

Progress calculation (SQL views + unit tests):
- Item progress % = SUM(approved non-superseded segment quantity) / BOQ design quantity. Quantity basis per item: length (m), area (m2 = length x width), or volume (m3 = length x width x thickness); basins use excavated volume entries against design volume. Display clamped at 100%; >100% is flagged as an exception.
- Road progress weighted by design quantity (DEFAULT) or BOQ value if provided; project progress rolls up. Weighting configurable.
- Tests: overlaps, partial approval, partial resubmission, re-rejection, withdrawn WIR, amendment, over-100%, deleted WIR.

Audit log: entity, entity_id, action, actor_id, actor_affiliation, actor_role, server timestamp, before_json, after_json, device/IP. Append-only (RLS + trigger); Admin can filter/export.

Comments: per-WIR thread (text, photos, mentions), visible per RLS, included in the PDF appendix optionally.
