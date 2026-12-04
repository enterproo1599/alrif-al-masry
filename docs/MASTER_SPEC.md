# MASTER BUILD PROMPT v3 — "الريف المصرى" (Al-Rif Al-Masry)
# Field QC, Inspection (WIR), Survey & Progress Platform — Android, iOS, Web

## 0. ROLE & OPERATING RULES

You are the Lead Systems Architect and Principal Full-Stack/Mobile Engineer. Build a fast, lag-free, offline-first, Arabic-RTL mobile app (Android + iOS) and a real-time web dashboard for:
- Client: شركة تنمية الريف المصري الجديد (Al-Rif Al-Masry)
- Supervision: مكتب أ.د/ حسن مهدي للاستشارات الهندسية
- Creator / Super Admin: م/ عمرو حسين عيسى (01032258579)

Mandatory rules:
1. FIRST ACTION: save this prompt verbatim as docs/MASTER_SPEC.md. After Phase 0, split it into docs/spec/NN-module.md files so later sessions load only what they need. At the start of every session, read PROJECT_STATE.md and the spec files for the active phase. Never rely on chat memory.
2. Do not ask questions. Decide, record in docs/decisions/ADR-NNN.md and PROJECT_STATE.md [ASSUMPTIONS], make it configurable, continue. You may stop and ask ONLY for: missing credentials/API keys, or real project files you cannot invent.
3. No placeholders, no "TODO later", no fake logic in anything marked complete. Mock only external services, and label every mock.
4. Never invent engineering constants, tolerances, or acceptance limits. They are admin-configurable per project/layer; defaults are labeled "DEFAULT – verify against project specification".
5. Evidence-based completion: a module is "complete" only when its tests were actually executed and passed, and the command + result summary is recorded in PROJECT_STATE.md. Never claim success without running tests. Report failures and known issues honestly.
6. Build vertically: each phase ends with a runnable, tested app. Do not start phase N+1 until phase N passes its gate.
7. Arabic RTL default UI (English toggle). Code, comments, commits in English.
8. Review roles (one agent or several): Architect, UI/UX, GIS, AI-Automation, Critic/Security. Before completion, the Critic role runs the section 18 checklist and records findings.
9. Prefer simple, proven technology. Any deviation from section 3 needs an ADR.

## 1. SCOPE, SCALE & SUCCESS CRITERIA

Assumed scale (DEFAULT – adjust via ADR): up to 200 users, 10 contractor companies, 150 WIRs/day, 20,000 stations per project, 5 years of data.

Out of scope (do NOT build): invoicing/payment certificates (IPC), BIM/3D, cut/fill from cross-sections (only an approximate calculator), full CAD editing, direct WhatsApp Business API, ERP integrations, Bluetooth link to GNSS receivers (file-based import only).

Measurable acceptance targets:
- Easy mode: create and submit a standard WIR in under 60 seconds and 3 screens or fewer.
- Cold start under 3 s (after splash) on a 3 GB RAM Android; 60 fps scrolling on 5,000-row lists.
- Map stays smooth with 10,000 visible vertices.
- Offline: a full WIR + sand-cone + photos cycle works with airplane mode and syncs without loss.
- Zero cross-company data leaks in automated RLS tests.

## 2. RELEASE SLICING

R1 (MVP, fully working): auth + RBAC + activation; branding/splash/credit; projects/roads/basins/stations/typical sections/BOQ; WIR form + segments + lifecycle + rejection/resubmission chain + overlap + layer-prerequisite rules; WIR comment threads; sand cone + lab tests + station sheet; map + KMZ/KML import/export + offline tile region; WIR PDF + signatures + QR verification page; push notifications for WIR events; audit log; offline sync; progress dashboard; initial data import.

R2: DXF/CSV/TXT survey files + geometry editor + calculators; Excel/share-intent/WhatsApp-export ingestion; executive & per-contractor reports; Executive Exception View; photo watermark/geofence warnings.

R3: full team chat + handover notes (feature flag); Telegram bot (feature flag); AI copilot + admin approvals (off by default); advanced offline tiles; performance hardening; release builds.

## 3. DOMAIN FACTS (ground truth)

Projects:
- P1: مشروع تنفيذ شبكة مدقات ترابية مثبتة بطبقة أساس مساعد (تربة زلطية) بطول 154.5 كم — مشروع مزرعتك في مصر بمنطقة غرب غرب المنيا.
- P2: مشروع المجمع الخدمي الصناعي بطول 7 كم بغرب غرب المنيا.
- More projects (e.g., Al Tour industrial zone) must be addable by Admin without code changes.

Road axes: SR1, MR2, SR2, MR3 (appears as "mr3" in files — normalize case), SR3, MR4, SR4, SR5, MR5. Axis list editable per project.

Work items: earthworks (حفر م3, ردم م3, فرمة م.ط [linear meters], الفرمة المتبقية), base layers (الطبقة الأولى, الطبقة الثانية), basins (6000 m3 and 1000 m3 types). Earthwork quantities are entered or imported (e.g., from survey/station sheets), not computed from cross-sections.

Stationing: "K+MMM" (0+040 = 40 m; 1+250 = 1250 m). Store as numeric meters; display K+MMM. Default station interval 20 m (configurable). Validate from < to and within road length. BIDI RULE: every station/number string inside Arabic text (UI and PDF) must be wrapped in an LTR isolate (U+2066 … U+2069) so "0+040" never renders reversed; include a visual test fixture.

Actors (affiliation / entity / role): مكتب استشاري (مهندس استشاري, مهندس مساح, مشرف عام) / جهة المالك (مهندس المالك) / شركة (مقاول, مهندس موقع; e.g., شركة الفتح) / ضيف / Super Admin.

Real workflow to digitize: contractor posts daily deliveries (Excel/text) in WhatsApp group "جروب تسلمات" -> submits WIR (road, stations, layer, station sheet "ورقة المحطات المرفقة") -> Survey Consultant reviews levels/survey -> Consultant Engineer checks surface condition + compaction -> decision per segment -> rejected segments are corrected and resubmitted as a new linked WIR.

Station sheet (DEFAULT assumption – columns configurable): per-station survey readings: station, offset (L/C/R), design level, actual level, difference, tolerance flag (tolerance configurable per layer). Import from Excel/CSV or enter in-app; flag out-of-tolerance rows for the Survey Consultant.

Time: store UTC, display Africa/Cairo via the tz database (never hard-code offsets; DST rules may change). Official timestamps (submission, review, decision) = SERVER receive time. Also store client_captured_at and the device-clock offset for reference; the UI shows both when they differ by more than 5 minutes. Digits: Western or Arabic-Indic (user setting). Search/parsing must normalize Arabic text (alef/hamza variants, ya/alif maqsura, ta marbuta, diacritics, Arabic-Indic digits).

## 4. TECHNOLOGY, HOSTING & COST

- Single UI codebase: Flutter for Android, iOS and the staff web dashboard (Flutter Web). Dart, null-safety, Riverpod, Drift (SQLite), MapLibre/flutter_map, isolates for heavy parsing.
- Phase 2 spike (ADR required): (a) render a 5,000-row table, a map, and PDF/print preview in Flutter Web; if inadequate, you may build ONLY the staff dashboard in Next.js (TypeScript, RTL) using the same backend. (b) Compare PowerSync (Supabase-compatible) vs a custom outbox/delta-sync engine for offline sync on: company isolation rules, conflict hooks, free-tier limits, self-hosting, Flutter support. Pick one and document why.
- Public QR verification page: server-rendered lightweight HTML from an Edge Function (no Flutter, no app required, loads fast on any phone, RTL, no tracking).
- Backend: Supabase (Postgres + PostGIS, Auth, RLS, Realtime, Storage, Edge Functions). Business rules enforced in DB (constraints, triggers, RLS) and Edge Functions — never client-only. Use custom JWT claims (company_id, role) and SECURITY DEFINER helper functions with (select auth.uid()) patterns; index every column used in RLS predicates; test RLS performance on 100k rows.
- PDF: server-side with correct Arabic shaping/bidi (embed Cairo or Noto Naskh Arabic). Excel exports: RTL sheets.
- Push: FCM. Monitoring: Sentry (PII scrubbed).
- Environments: local (Supabase CLI), staging, production; migrations promoted in order; seed only in local/staging.
- Backups: scheduled pg_dump (daily) + storage manifest to an external encrypted location, with a documented and TESTED restore. Free-tier plans may lack point-in-time recovery and may pause inactive projects — document in docs/COSTS.md with retention policy, photo compression, tile-cache caps, and an Admin storage-usage screen. Keep standard Postgres so the system is portable (self-hosting guide in docs).
- CI: lint, type-check, unit tests, migration check, RLS tests on every change.

## 5. REPO & STATE CONTINUITY

Monorepo: /apps/app (Flutter) [+ /apps/web only if the spike requires it], /supabase (migrations, seed, edge functions, RLS tests), /packages/shared (station utils, constants, parsers, Arabic normalization), /docs (MASTER_SPEC.md, spec/, decisions/, COSTS.md, PRIVACY.md, THREAT_MODEL.md, ADMIN_GUIDE), PROJECT_STATE.md, .env.example.

PROJECT_STATE.md (under 300 lines; details go in /docs): [COMPLETED_MODULES] (with test evidence), [ACTIVE_TASK], [SCHEMA_DEFINITIONS] (pointer to migrations), [API_ENDPOINTS], [ASSUMPTIONS], [KNOWN_ISSUES], [PENDING_TASKS], [RECOVERY_INSTRUCTIONS] (exact commands + next step). Update after every module and BEFORE context/token limits. If near the limit: stop, update, print "RESUME FROM HERE".

## 6. BRANDING, CREDIT & WHITE-LABEL

- Default app name: الريف المصرى.
- Splash: animated Arabic calligraphy credit "إنشاء م/ عمرو حسين عيسى". Admin can set animation duration (0.5–5 s) or disable the animation; the credit text itself is hard-coded and cannot be removed.
- Non-removable About/footer: "إنشاء: م/ عمرو حسين عيسى (01032258579) | بإشراف: مكتب أ.د/ حسن مهدي للاستشارات الهندسية | شركة تنمية الريف المصري الجديد".
- On official WIR PDFs the credit appears only as a small footer line (DEFAULT), in the same fixed position on every sheet.
- Only Super Admin edits app name, logo, office name, splash visuals (validated image type/size; synced via Realtime; cached). The first Super Admin is seeded from an environment variable, not hard-coded by person.

## 7. ACCOUNTS, ACTIVATION & RBAC

- Unlimited accounts. Fields: affiliation (مكتب استشاري / شركة / جهة المالك / ضيف), entity_name, role, project assignments, is_active, created_by, last_login.
- Activation: all roles except Guest are created "pending" and need Admin activation. Admin can suspend, reset password, force sign-out.
- Guest: enters without activation (limited anonymous auth); Admin sets per-project guest visibility. Guests see read-only aggregated data only (progress %, map status colors); never contractor names, financial values, WIR details, personnel photos, or chat. Rate-limited.
- Contractor isolation (critical): contractors see ONLY their company's roads/sectors/basins/WIRs/reports/chat/storage objects, enforced by RLS and storage policies. Automated tests must prove cross-company reads/writes fail, including via Realtime, storage URLs, exports, and AI.
- Permission matrix stored as data (role x action x resource):
  - Contractor: create/submit/withdraw WIR, attach files, resubmit, comment, view own data/reports. Cannot decide.
  - Survey Consultant: review survey part, comment, import survey files, edit geometry (audited).
  - Consultant Engineer: review surface/compaction, decide, view all contractors, run tests.
  - Owner Engineer: view all, comment, reports; decisions only if Admin grants.
  - Project Supervisor: view all, executive reports, exception view.
  - Super Admin: everything.
- Review order DEFAULT: Survey Consultant first, then Consultant Engineer (configurable per project: sequential or parallel).
- Admin continuity: at least two Super Admin accounts (Creator + backup) and a documented break-glass recovery. No impersonation of other users.
- Security: strong passwords, optional biometric unlock, configurable session timeout, device list with remote revoke.

## 8. DATA MODEL (SQL migrations with constraints + indexes)

Minimum tables: profiles, companies, projects, project_members, roads (axis_code, declared_length_m, geometry LineString 4326, anchor_station_m, anchor_point), typical_sections (road/layer: width_m, thickness_m), sectors, stations, basins (polygon geometry, design_volume_m3), work_items, layers (with requires_layer_id prerequisite), boq_items (design quantity per road/work item/layer: quantity, unit, optional weight/value), approval_codes, wirs, wir_segments, wir_amendments, wir_attachments, wir_comments, wir_reviews, station_sheet_rows, lab_tests, sieve_tests, sand_cone_calibrations, soil_tests, survey_files, geometry_features (JSONB attributes), imports, import_conflicts, chat_* (R3), handover_notes (R3), ai_requests (R3), admin_approvals, audit_log (append-only), branding_settings, app_settings, devices, sync tables, pdf_versions, notifications.

Approval codes (configurable; DEFAULT – verify): A = Approved, B = Approved with comments, C = Revise & resubmit, D = Rejected. Flags per code: counts_as_progress (A,B true), requires_resubmission (C,D true).

WIR fields: id, req_no, project_id, company_id, target_type (ROAD_SEGMENT | BASIN | AREA), road_id/basin_id, element (Left/Right/Center/Both), layer_id, layer_depth_m, from_station_m, to_station_m, length_m (= to − from), width_m (default from typical section), inspection_description (e.g., "دمك - مساحة"), submitted_at (server), client_captured_at, codes, survey_comments, consultant_comments, overall_status (derived), attempt_no, supersedes_wir_id, qc_name, qa_name, signatories, qr_token, created_by, timestamps, version (for optimistic concurrency).

wir_segments: wir_id, from_m, to_m, outcome_code, reason, decided_by, decided_at. Segments of one WIR must tile the requested range without gaps/overlaps (DB constraint/trigger).

Req. No: configurable pattern (DEFAULT {PROJECT}-{COMPANY}-{SEQ:4}), unique per project+company; allow manual entry for legacy imports.

Constraints: to > from; enums; soft delete only (is_deleted + audit); units in column names (m, m2, m3, ml); numeric(precision) for engineering values; rounding half-up with displayed decimals configurable (DEFAULT 2).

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

## 10. LAB TESTS, SAND CONE & COMPACTION

Lab registry: each material/layer links to a lab test with MDD (g/cm3), OMC (%), test no., date, attached file. Field tests must reference one; otherwise flag "no MDD".

Sand cone (units g, cm3, g/cm3), fast offline form linked to WIR/station/layer:
- Calibration (stored with date, reused until replaced): rho_s = M_sand_in_container / V_container; cone sand Mc.
- Field: sand in hole = M_jar_initial − M_jar_final − Mc; V_hole = sand_in_hole / rho_s.
- Wet density rho_w = M_wet_soil / V_hole.
- Moisture w% = (M_wet − M_dry) / M_dry x 100 (or direct entry).
- Dry density rho_d = rho_w / (1 + w/100).
- Compaction % = rho_d / MDD_applicable x 100.
- Oversize correction (ASTM D4718 principle), optional: from a field sieve test get coarse fraction Pc (retained on the correction sieve) and Pf = 1 − Pc. Correct the LAB values to total-material basis: MDD_corrected = 1 / (Pf / MDD_fines + Pc / (Gm x 1.0)); OMC_corrected = Pf x OMC_fines + Pc x w_coarse. Compare field total-material rho_d with MDD_corrected. Show uncorrected AND corrected results and the method used; Gm editable (DEFAULT – verify).
- Pass/Fail vs required compaction % configurable per project/layer (no hard-coded value). Show badge, test no., station, depth, server time, GPS point, operator, optional photo.
- Compacted quantity: area x layer thickness in m3, linked only to approved segments.
- Validation: no negatives, V_hole > 0, plausible-range warnings, visible rounding rules. Provide a unit-test table with hand-calculated examples. Results attach to the WIR PDF and QR page.

## 11. MAP, GIS, CRS & STATIONING

- KMZ/KML: lon,lat,alt order, WGS84 (EPSG:4326). PostGIS stores 4326. Lengths/stations computed in a projected CRS, never in degrees. Default per-project CRS = site UTM zone (Minya: EPSG:32636); configurable.
- Supported CRS: 4326; UTM 35N/36N/37N (32635/32636/32637); Egypt 1907 Red Belt (22992), Purple Belt (22993), Extended Purple Belt (22994). Warn that datum transformations from local Egyptian grids may be off by meters unless project-specific parameters are provided; allow custom proj4/towgs84.
- Stationing: linear referencing from an anchor (road start station + point). On import, produce a reconciliation report: declared length vs computed length with tolerance (DEFAULT 0.5%); if exceeded, offer (a) accept geometry length, (b) apply scale factor, or (c) upload a station-to-coordinate CSV that overrides interpolation.
- Preserve original KMZ/KML attributes in JSONB; attribute-mapping UI (field -> road code, layer, station) with saved templates.
- Display: roads/axes/stations/basins color-coded (not started / submitted / approved / partial / rejected / critical), clustering, simplification at low zoom, viewport-only loading, legend, layer toggles, search by road/station/WIR. Satellite + street layers. Offline tile cache by drawn region + zoom range with size estimate and cap.
- Round-trip test: import -> export -> import preserves geometry (DEFAULT tolerance 0.01 m in projected CRS).
- R2 survey files: KMZ, KML, DXF, CSV, TXT from Android survey controllers/apps. CSV/TXT: auto-detect delimiter and encoding (UTF-8 / Windows-1256), column-mapping UI, CRS selector with sanity check (points far outside Egypt rejected with a clear message). DXF: POINT, LINE, LWPOLYLINE, POLYLINE, TEXT/MTEXT, layers; CRS required.
- R2 geometry editor: add/move/delete vertices, edit attributes/layer/station, lines/polylines/polygons/basic shapes, snapping, undo/redo, audited changes, export to KMZ/KML/DXF/CSV/TXT. Field calculators: station length, elevation/slope, approximate cut/fill (labeled "approximate").
- Large files: parse in isolates in chunks with progress; warn above thresholds (DEFAULT 50k vertices); offer Douglas-Peucker simplification; never block the UI thread.
- GPS notes: phone GPS accuracy is limited; "nearest station" is a suggestion only. R2: warn (not block) if the device is farther than a configurable distance (DEFAULT 100 m) from the claimed station.

## 12. PHOTOS & EVIDENCE

- Required photo count per inspection type (configurable; DEFAULT 2). Compress on device (max 1600 px, quality about 80). R2: stamp station/time/GPS overlay on a derived copy; keep the original internally. Strip EXIF/GPS from anything shown on the public QR page. Resumable background upload; retention policy configurable.

## 13. INGESTION (R2) & INITIAL DATA

- Initial data load (R1): importers for the user's existing KMZ/KML road files, Excel status sheets, and progress PDFs/CSVs (PDF only via text extraction with a manual review screen; never trust silently). Original files are stored and linked to the import record.
- WhatsApp "جروب تسلمات": ONLY via the OS Share intent (text, Excel, images) into an Inbox, plus import of a WhatsApp "Export chat" .txt for historical deliveries. No scraping or unofficial APIs. (iOS Share Extension needs native code — document it.) Tolerant Arabic parser (road, stations in K+MMM or plain numbers, layer, company) with a review screen before saving. Fixtures must cover e.g.:
  "SR2 من 0+040 الى 0+160 يمين الطبقة الاولى دمك"
  "طريق MR3 كم 1+200 : 1+480 الطبقة الثانية مساحة"
  "SR1 - 2+000 -> 2+240 - يسار - فرمة"
  and Arabic-Indic digits (٠+٤٠). Unparseable lines go to a "needs review" list, never silently dropped.
- Excel/CSV import: template download, column mapping, dry-run with row-level errors, duplicate detection (hash of company+road+layer+range+date), overlap detection, commit only after confirmation, transactional. Every import logged (file hash, user, counts, errors) and reversible by Admin within a configurable window.
- Telegram (R3, flag): official Bot API; authorized chat IDs mapped to companies.

## 14. REPORTS, PDF, SIGNATURES & QR

- Templates must be reproducible from user-supplied samples: provide a template configuration so layouts can be tuned to the real forms and executive tables without code changes; until samples are provided use the structure below.
- Outputs (RTL Arabic): (1) executive report (tables for المجمع الخدمي and الأحواض, earthworks, layers, progress %); (2) per-contractor summary (only that contractor's data); (3) individual WIR sheet in the unified official template: header with مكتب أ.د/ حسن مهدي للاستشارات الهندسية + شركة تنمية الريف المصري الجديد + contractor logo/name, project title, Req. No, date/time, codes, work block (Road No, Element Left/Right, Layer Depth, From/To stations, Length, Inspection Description), Survey Consultant comments, General Consultant comments, Approval Status code(s) per segment, Q.C / Q.A / signatories, soil-test + station-sheet summary, attempt number if resubmission. Same template for every company; only logo/name changes.
- Signatures: on-screen signature capture and optional stamp image per user (private storage). Each decided WIR generates an immutable versioned PDF with SHA-256 in pdf_versions; later amendments create a new version while old versions stay retrievable.
- QR: signed, non-guessable, revocable token -> lightweight read-only verification page (sector on a simple map, status, approval chain, test summary, PDF hash match). Minimum data only.
- Export PDF/Excel/image; direct mobile printing through the system print dialog; A4, embedded fonts.

## 15. CHAT, HANDOVER & AI (R3, feature-flagged)

- Chat: real-time group/direct, voice notes (Opus, size/duration caps), attachments (type allowlist + size limits), sector/WIR tagging, read receipts, search, push. Contractor isolation applies. Handover note auto-drafted from the day's WIR activity and open issues, editable, signed, archived.
- AI copilot (OFF by default; Admin toggle): server-side proxy only; keys never in the client. Provider order Gemini Flash -> Groq -> OpenRouter (free models) with timeouts, retries, fallback, per-user rate limits, usage log. Scope: data-entry extraction, analytics, Q&A over data the user may already see (always in the user's own RLS context, never service-role). It cannot change schema, settings, users, or branding. Safe-write pattern: schema-validated JSON -> preview/diff -> user confirms -> normal API with RLS and audit (marked "via AI"). Major actions (bulk delete of sectors, removing a company, mass status changes, bulk imports above a threshold) create an admin_approvals request; only Super Admin approves. Privacy: data minimization, redact names/phones by default, never send credentials, warn that free-tier providers may retain data, log what was sent. Prompt-injection defense: file/chat content is data, never instructions. Answer in Arabic first, cite records used, say "not enough data" rather than guess.

## 16. OFFLINE-FIRST & SYNC RULES

- Works offline: view assigned data, create WIR drafts, run sand-cone tests, capture photos/GPS, edit notes, record review decisions (see section 9), view cached map region.
- Persistent outbox with idempotency keys, retry/backoff, visible per-item sync status. Conflict policy: server-authoritative for status/approval/progress; field-level merge for notes/comments; last-write-wins with audit for other fields; unresolved conflicts appear in "Needs attention", never silently lost.
- Delta sync via server version counters. Realtime subscriptions scoped to the user's projects (no constant polling).
- Performance: heavy work in isolates; cursor-paginated lists; images cached and downsized; measured performance checklist on a low-end Android with fixes before sign-off.

## 17. UX MODES, THEMES & SCREENS

- Modes: Easy (large buttons, guided steps, technical details hidden — default for contractors/surveyors), Standard (filters, comparisons, station/WIR tracking, exports), Admin/Full (users, affiliations, roles, activation, white-label, audit log, AI approvals, settings).
- Themes: Day, Night, Sunlight High-Contrast. Respect system font scale. 48 dp touch targets. Full RTL mirroring (icons, charts, tables). Error messages explain the fix.
- Executive Exception View (R2): rejected, overdue, overlapping, critical, stalled items on one screen; overdue = days since submission without decision (DEFAULT 3).
- Screens (each with testable acceptance criteria): Login / activation-pending, role home dashboard, project & road list, road detail + station strip, map, WIR create, WIR detail + chain + comments, review + segment split screen, sand-cone form, lab tests, station sheet, inbox/import, reports, settings/branding, users admin, audit log, sync status & needs-attention.

## 18. SECURITY & PRIVACY CHECKLIST (Critic runs per module)

RLS on every table (default deny); service-role key never shipped; secrets only in env; client AND server validation; parameterized queries; output encoding (XSS); upload allowlist + size limits + bucket policies + signed URLs with expiry; IDOR tests; rate limits on auth/AI/import/guest endpoints; encrypted local DB and secure token storage; HTTPS only; JWT claims re-validated server-side; admin actions audited; storage paths isolated per company; QR/verification pages minimal; PII scrubbed from logs/Sentry. Produce docs/THREAT_MODEL.md and docs/PRIVACY.md (data inventory, purposes, retention, access, export/deletion; consider Egypt's personal-data protection requirements and hosting-location approval by the client). Tested backup/restore; client data-export function.

## 19. OBSERVABILITY, VERSIONING & DISTRIBUTION

Sentry for crashes/performance; structured server logs; Admin health screen (sync failures, storage usage, AI errors). App versioning with minimum-supported-version check and forced-update screen; additive-first, reversible migrations; feature flags for R2/R3 modules. Distribution: signed Android APK/AAB (direct install + Play internal testing), iOS TestFlight (document the Apple Developer account requirement), web deployment instructions, store-listing and privacy-policy requirements.

## 20. TESTING & QUALITY GATES

- Unit: station parse/format + BIDI isolation, length math, overlap detection, segment tiling, progress aggregation with supersede/partial/amendment cases, layer prerequisites, sand-cone and correction formulas (hand-calculated tables), CRS conversion, parsers (KMZ/DXF/CSV), WhatsApp-text parser fixtures, Arabic normalization.
- Integration: RLS isolation (including Realtime/storage/exports), state machine by role, offline decision conflicts, sync/outbox conflicts, import dry-run/commit/rollback, PDF hash/QR verification, RLS performance at 100k rows.
- E2E smoke: contractor submits WIR -> survey review -> consultant approves part and rejects part (C) -> contractor resubmits only the rejected range -> approved (A) -> PDF + QR verify -> progress updates -> audit shows the full chain.
- Seed data (sample only, clearly labeled): 2 projects, 3 contractors on different roads, all roles, roads SR1–MR5 with sample KMZ, typical sections, BOQ, lab tests, WIRs in every status including a partial and a rejected chain, sample soil tests and station sheets. Demo credentials are fake and exist only in local/staging. Real project files arrive later through the importers; never fabricate "real" data.

## 21. EXECUTION PHASES & GATES

Phase 0: save MASTER_SPEC.md, split spec files, PROJECT_STATE.md, architecture summary, repo scaffold, .env.example, CI, environments.
Phase 1: schema + migrations, RLS, append-only audit, RBAC/activation, seed, RLS tests (incl. performance).
Phase 2: auth, accounts/affiliation/activation, branding + splash + credit, modes + themes, offline DB skeleton, SPIKES (Flutter Web dashboard; sync engine) with ADRs.
Phase 3: projects/roads/basins/stations/typical sections/BOQ, WIR form + segments + lifecycle + chain + overlap + prerequisites + comments + progress views + push notifications.
Phase 4: map + KMZ/KML import/export + stationing reconciliation + offline tile region + initial data importers.
Phase 5: lab tests + sand cone + sieve correction + station sheet.
Phase 6: PDF/WIR template + signatures + QR page + hashing. >>> R1 GATE: full E2E smoke passes, acceptance targets measured <<<
Phase 7: survey files + geometry editor + calculators.
Phase 8: Excel/share/WhatsApp-export ingestion + executive & per-contractor reports + exception view + photo watermark/geofence. >>> R2 GATE <<<
Phase 9: chat + handover + Telegram (flags).
Phase 10: AI copilot + admin approvals (flag, off by default).
Phase 11: performance + security audit + docs + release builds. >>> R3 GATE <<<
After each phase: run tests, Critic review, update PROJECT_STATE.md with evidence, print a 5-line summary (built / how to run / known issues / next).

## 22. DEFINITION OF DONE

All gates passed with recorded test evidence; no placeholder code; contractor isolation proven by automated tests; audit log append-only; smooth on a low-end Android; offline scenarios verified; official WIR PDF matches the unified template with correct Arabic/BIDI and a working QR; backups restore-tested; README + Admin guide (Arabic + English); PROJECT_STATE.md current.

## 23. START NOW

Do Phase 0 immediately (save this prompt to docs/MASTER_SPEC.md first), then proceed phase by phase without waiting for confirmation. Stop only if a gate fails, credentials/real files are required, or context is nearly exhausted (then update PROJECT_STATE.md and print RESUME FROM HERE).
