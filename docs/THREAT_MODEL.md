# Threat Model — الريف المصرى (Al-Rif Al-Masry)

> Method: STRIDE over the implemented Phase 1 backend and the planned Phase 2–6 clients/services.
> **Status legend:** DONE = implemented and tested in this repository; PARTIAL = implemented but
> not yet proven at the layer named; PLANNED = designed, not implemented. A PLANNED control must not
> be described as protection until it ships and its test passes. Authority: `docs/MASTER_SPEC.md`
> §18; related: `docs/PRIVACY.md`, `docs/ARCHITECTURE.md`, ADR-004.

## 1. Assets and impact

| Asset | Why it matters | Worst-case impact |
|---|---|---|
| Accounts and sessions | Identity, role, company isolation | Unauthorized decisions or data access |
| WIRs, segments, decisions, progress | Official QC record and payment-adjacent evidence | Fraudulent approval, disputed work, financial loss |
| BOQ `weight_value` / financial context | Commercial sensitivity | Contractor disadvantage, bid leakage |
| Photos, GPS, station sheets, signatures | Evidence and personal data | Privacy harm, forged evidence, location exposure |
| Audit log | Non-repudiation and dispute resolution | Loss of trust, inability to investigate |
| PDFs and QR tokens | Official output and public verification | Forged report or impersonated verification page |
| Branding/credit settings | Contractual attribution | Contract breach / white-label misuse |
| Availability and backups | Field operations and recovery | Lost field day, permanent data loss |

## 2. Trust boundaries

1. **Untrusted client ↔ Supabase API.** Flutter/Web is fully untrusted; no rule depends on client
   state. JWT is verified by the platform; RLS/triggers re-check every write.
2. **Edge Function ↔ Postgres.** The service-role key exists only server-side; a function must do
   one narrow job and must not expose a generic query proxy.
3. **Client ↔ Storage.** Buckets are private; paths encode project/company; access is by policy and
   short-lived signed URL; public assets are a separate branding bucket.
4. **Anonymous internet ↔ public QR page.** Only a minimal read-only projection; no session, no
   tracking, no enumeration.
5. **Admin ↔ privileged operations.** Activation, role/company changes, branding and audit export
   are guarded and audited; no impersonation.
6. **CI/developer ↔ environments.** Secrets live in env/CI; `.env` is ignored; local seed credentials
   are fake and never valid in production.
7. **Backup target ↔ production.** Encrypted, access-controlled, and restore-tested.

## 3. STRIDE threats and controls

### Spoofing

| ID | Threat | Control | Status |
|---|---|---|---|
| S1 | Credential stuffing / password brute force | Supabase Auth rate limits, strong-password policy, optional biometric unlock, configurable session timeout | PLANNED Phase 2 |
| S2 | Forged JWT or client-supplied `sub`/role | Platform verifies JWT signature; `app.auth_uid()` reads the verified `sub`; role/company are read from `profiles`, not from the request | DONE (`0007`) |
| S3 | Pending or suspended user operates | `app.is_active_user()` requires `is_active` and `activation_status='active'`; pending sees nothing | DONE, `t08` |
| S4 | Admin impersonates another user | Product rule forbids impersonation; actions are attributed to the authenticated actor; two Super Admins required | POLICY / PLANNED UI |
| S5 | Stolen phone or session | Secure token storage, optional biometric, device list + remote revoke, session timeout | PLANNED Phase 2 |

### Tampering

| ID | Threat | Control | Status |
|---|---|---|---|
| T1 | Contractor changes `company_id`, status or another company's WIR | Insert/update triggers force company from the profile; RLS `using`/`with check`; decided WIRs immutable | DONE, `t02`,`t03` |
| T2 | Segment gap/overlap or decision without reason | `validate_segment_tiling`; per-segment range check; C/D require a reason; only consultant engineer writes segments | DONE, `t04` |
| T3 | Overlapping or prerequisite-skipping WIR | `wir_overlap_conflict`, `wir_prerequisite_conflict`, approved-coverage scan; staff override with audited reason | DONE, `t05` |
| T4 | Progress inflation / double counting | Progress derives only from approved, non-superseded segments; latest attempt wins; >100% flagged as exception | DONE, `t06` |
| T5 | Audit or sync feed altered/deleted | `audit_log` DML revoked; trigger writes append-only; sync feed append-only | DONE, `t07` |
| T6 | PDF/report modified after issue | SHA-256 in `pdf_versions` (64-hex constraint), versioned rows, immutable old versions; signed storage path | PARTIAL (table DONE; generator PLANNED) |
| T7 | Applied migration edited or skipped | Ordered files, migration check in CI, never edit applied migrations, backup before production | PARTIAL (policy DONE; CI PLANNED) |

### Repudiation

| ID | Threat | Control | Status |
|---|---|---|---|
| R1 | User denies submitting/deciding | Server timestamps (`submitted_at`, `decided_at`), `wir_reviews`, `audit_log` before/after, actor role/affiliation/IP | DONE |
| R2 | Offline user backdates or forges clock | Official time is server receive time; `client_captured_at` + clock offset retained for reference only | DONE schema |
| R3 | Admin denies changing a user or branding | `profile_guard`, branding admin-only, `audit_log` on every mutation | DONE (DB) / PLANNED UI |

### Information disclosure

| ID | Threat | Control | Status |
|---|---|---|---|
| I1 | Cross-company read/write of roads, WIRs, tests, comments | RLS `company_id` predicates, `app.can_view_wir`, `app.current_company_id`; test proves failures | DONE, `t01`,`t02` |
| I2 | Guest sees WIR detail, names, financials, photos | Guest policies restrict to public-project aggregates; BOQ/WIR/companies count = 0 in tests | DONE, `t01`,`t08` |
| I3 | Contractor reads BOQ `weight_value` | Column-level `revoke select`; grants only non-financial columns | DONE, `t01` |
| I4 | Storage object guessed or URL shared | Private buckets, `{project_id}/{company_id}/…` paths, bucket policy mirroring RLS, short signed URLs | PLANNED Phase 6 |
| I5 | Realtime leaks another company's rows | Project/company-scoped channels; RLS applies to Realtime; isolation test | PLANNED Phase 3 |
| I6 | Public QR exposes PII/photos | Minimal projection only (status, chain, test summary, hash); EXIF/GPS stripped; no names/phones/financials/tracking | PLANNED Phase 6 |
| I7 | PII in Sentry/logs | PII scrubbing before send; structured logs exclude tokens, phones, names, file contents | PLANNED |
| I8 | Backup or export intercepted | TLS in transit, encryption at rest, encrypted delivery channel, access limited to named admins | PARTIAL (procedure DONE, tooling PLANNED) |
| I9 | Verbose error reveals internal state | Generic auth errors; detailed business errors only to authorized roles; no SQL text to clients | PARTIAL |

### Denial of service

| ID | Threat | Control | Status |
|---|---|---|---|
| D1 | Auth/AI/import flooding | Provider auth limits; per-user AI quotas; import size caps; backoff | PARTIAL (limits planned) |
| D2 | Guest enumerates QR/public data | 30 requests/min default per guest (`app_settings.guest_rate_limit_per_min`); QR revocation; minimal response | PARTIAL (seed DONE; enforcement PLANNED) |
| D3 | Huge KMZ/DXF/photo blocks the app or functions | Type/size allowlist, isolate parsing in chunks, vertex/size warnings, resumable uploads | PLANNED Phase 4/6 |
| D4 | Expensive RLS scans | Indexes on RLS predicate columns, `security definer` stable helpers, `security_invoker` views, 100k-row test (`~61 ms` count, `~78 ms` range) | DONE, `t09` |
| D5 | Realtime notification storm | Scoped subscriptions, no polling, debounce/backoff, cursor pagination | PLANNED Phase 3 |

### Elevation of privilege

| ID | Threat | Control | Status |
|---|---|---|---|
| E1 | User self-promotes role/company/activation | `profile_guard` trigger rejects protected-field changes unless service/Super Admin | DONE |
| E2 | Client calls an internal mutating helper | `revoke execute` on `next_req_no`, `validate_segment_tiling`, `derive_wir_overall_status`, `audit_row`, `soil_test_calc` from `anon`/`authenticated` | DONE |
| E3 | `search_path` hijack in a definer function | Every `security definer` helper uses `set search_path = public, pg_temp` | DONE |
| E4 | Service-role key shipped in client | Key only in Edge Functions/CI; never in Flutter/Web; rotate on exposure | POLICY / PLANNED deployment check |
| E5 | SQL injection through filters/RPC | Parameterized PostgREST/RPC; no user input concatenated into dynamic SQL; trigger DDL uses static table names | DONE design |
| E6 | Storage path traversal / overwrite | Canonical path validation and company prefix; object policy checks ownership; immutable PDF names | PLANNED Phase 6 |
| E7 | RLS recursion or helper bypass | Helpers are `stable security definer` and read only identity/membership; no policy writes | DONE, ADR-004 |

## 4. QR token and PDF integrity

- **QR token entropy.** `wirs.qr_token` is a `uuid` defaulting to `gen_random_uuid()` (≈122 random
  bits), `unique`, with `qr_revoked` for revocation. The public page must additionally require an
  HMAC/signature derived from `QR_TOKEN_SECRET` (32 random bytes, env only) and must reject revoked
  tokens. **Entropy is DONE; signed verification is PLANNED Phase 6.**
- **PDF hashing.** On decision, the generated PDF is stored privately and its SHA-256 recorded in
  `pdf_versions.sha256` (constraint `^[0-9a-f]{64}$`), one row per version, `is_current` marks the
  latest. Verification compares the served file hash with the recorded hash and shows a match/mismatch.
  **Table is DONE; generation/signing is PLANNED Phase 6.**
- Printed QR codes can be photographed and reused; revocation, expiry/rotation policy and minimal
  data limit the impact.

## 5. Residual risks (accepted or pending)

1. **Storage policies and signed URLs are not implemented**; until Phase 6, evidence storage is out
   of scope and no bucket should be created without the policy + tests.
2. **Realtime, export and AI isolation tests do not exist yet**; only DB RLS is proven.
3. **No MFA and no device-revoke UI yet**; a stolen password is the main account risk.
4. **Super Admin is highly privileged**; a malicious or careless insider can read audit/financial
   data. Two-person continuity and audit review reduce, but do not remove, this risk.
5. **Free-tier hosting** may pause inactive projects and lacks PITR; availability/restore risk is
   mitigated by daily dumps but not eliminated.
6. **Device loss / local DB** is only partially mitigated until encrypted Drift storage and secure
   token storage are implemented.
7. **Photos may capture bystanders or personal property**; field guidance, minimum photo count and
   retention controls are required, plus consent where identifiable.
8. **GPS accuracy** (phone GNSS) is a data-quality risk, not a security boundary; the UI must label
   "nearest station" as a suggestion and warn beyond the configured distance.
9. **Sentry/vendor retention and cross-border transfer** depend on the chosen plan and DPA.
10. **AI is OFF by default**; enabling it introduces prompt-injection and provider-retention risks
    that require the R3 controls before use.

## 6. Verification checklist

- [x] RLS enabled on every public table; default deny (`0008`).
- [x] Company isolation and guest denial tested (`t01`, `t02`, `t08`).
- [x] Lifecycle, segment tiling, overlap/prerequisite and progress tested (`t03`–`t06`).
- [x] Audit append-only and admin-only read tested (`t07`).
- [x] RLS performance at 100k rows tested (`t09`).
- [x] Sand-cone/ASTM correction validated against hand calculations (`t10`).
- [ ] **Performance tests (Phase 11):**
  - [ ] Cold start <3s on 3GB RAM Android.
  - [ ] 60fps on 5000-row lists.
  - [ ] Map smooth with 10000 vertices.
  - [ ] Offline WIR+sand-cone+photos cycle.
  - [ ] 100k RLS performance <100ms.
- [ ] Storage bucket policies + signed URL tests (Phase 6).
- [ ] Realtime/export/AI isolation tests (Phases 3, 8, 10).
- [ ] Auth rate limit, session revoke and MFA tests (Phase 2).
- [ ] QR signature/revocation and PDF hash verification tests (Phase 6).
- [ ] Backup restore drill recorded with time and row/object counts (Phase 11).
- [ ] **Security audit (Phase 11):**
  - [ ] RLS on every table.
  - [ ] No service-role keys in client code.
  - [ ] PII scrubbed from logs.
  - [ ] Encrypted local DB.
  - [ ] HTTPS only.
  - [ ] JWT claims re-validated.
