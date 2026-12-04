# Architecture — الريف المصرى (Al-Rif Al-Masry)

> Authority: `docs/MASTER_SPEC.md`. This describes the implemented Phase 1 system and the target
> Phase 2–6 design. Items not in the repository are marked **PLANNED**; they are not controls yet.

**Status (2026-12-04):** Phase 1 complete — 9 migrations (`0001`–`0009`), seed `0010`, 10 passing
RLS/business tests (`t01`–`t10`), RLS performance at 100k rows. Phase 2 is starting. Flutter, Dart,
Supabase CLI and Docker are absent on the build host; DB evidence uses PostgreSQL 16.15 + PostGIS
3.4.2 (see `docs/ENVIRONMENTS.md`).

## 1. Design principles

- **Arabic-first, RTL, offline-first.** Field users are contractors/surveyors on low-end Android,
  often offline.
- **Server-authoritative rules.** WIR lifecycle, overlap, prerequisites, progress, audit and sync
  are enforced in Postgres triggers/functions and Edge Functions, never client-only.
- **Default deny.** Every table has RLS; contractors are isolated by `company_id`; guests never see
  WIR detail, financial values, personnel or chat.
- **Portable backend.** Standard PostgreSQL + PostGIS and ordered SQL migrations keep self-hosting
  and migration off Supabase possible.
- **One UI codebase unless a spike proves otherwise.** ADR-003 governs the Flutter Web fallback.

## 2. Monorepo layout

```
apps/app/                  Flutter app (Android, iOS, Web dashboard)            [scaffold only]
packages/shared/           Dart: station math, BIDI, Arabic normalization,
                           parsers, constants                                   [scaffold only]
supabase/migrations/       0001…0009 ordered SQL: schema, triggers, RLS, views
supabase/seed/             0010_seed.sql — LOCAL/STAGING demo data only
supabase/rls_tests/        reset.sh, load_perf.sh, run.sh, t01…t10
supabase/edge_functions/   Deno functions: verify-qr, generate-wir-pdf, health [empty, Phase 6]
docs/                      MASTER_SPEC, spec/, decisions/, this file, COSTS, PRIVACY,
                           THREAT_MODEL, ADMIN_GUIDE, ENVIRONMENTS
.github/workflows/         CI: lint, tests, migration check, RLS tests           [empty, Phase 0]
PROJECT_STATE.md           Session recovery state (under 300 lines)
.env.example               Environment contract (no real secrets)
```

A Dart workspace is not required for R1: `apps/app` depends on `packages/shared` by path. If the
Flutter Web spike fails, ADR-003 permits adding `apps/web` (Next.js/TypeScript, RTL) with the same
backend contract.

## 3. Flutter application (Android / iOS / Web dashboard)

- **State/routing:** Riverpod; role-aware Easy / Standard / Admin shells.
- **Local DB:** Drift over SQLite, encrypted at rest; secure token storage for the Supabase session.
- **Maps:** MapLibre / `flutter_map`; PostGIS geometry is WGS84 (EPSG:4326), length/stationing is
  computed in the project CRS (DEFAULT EPSG:32636, UTM 36N).
- **Isolates:** KMZ/KML/DXF/CSV parsing, Arabic normalization, PDF preview and large lists never
  block the UI thread.
- **Evidence:** camera + GPS, compression (DEFAULT max 1600 px, quality 80), resumable upload queue.
- **Web dashboard (PLANNED):** staff screens (projects, WIR review, progress, reports, users, audit,
  branding, storage). The Phase 2 spike must prove a 5,000-row table, 10,000-vertex map and
  PDF/print preview before Flutter Web is accepted.

## 4. Supabase backend

| Component | Use | Current state |
|---|---|---|
| **Postgres + PostGIS** | Data, geometry, constraints, triggers, progress views | Implemented `0001`–`0009` |
| **Auth** | Email/password, JWT `sub`; optional `company_id`/`role` claims | PLANNED Phase 2 (local stub exists) |
| **RLS** | Default-deny policies; contractor/guest isolation | Implemented `0008`; `t01`,`t02`,`t08` |
| **Realtime** | Scoped WIR/notification/branding subscriptions; no polling | PLANNED Phase 3 |
| **Storage** | Private evidence, signatures, PDFs, imports; branding | PLANNED Phase 6 |
| **Edge Functions** | `verify-qr`, `generate-wir-pdf`, `health`; later AI/imports | PLANNED Phase 6 |
| **PostgREST** | Table/RPC API under the user's JWT | Provided by Supabase on deploy |

**Target buckets (PLANNED Phase 6):** `branding` (public read, Super Admin write); `wir-evidence`
(private, path `{project_id}/{company_id}/{wir_id}/…`, policy mirrors `wirs` RLS, short-lived signed
URLs); `signatures` (private per user); `pdfs` (SHA-256 in `pdf_versions`); `imports` (source files).

## 5. Offline database and outbox

The Drift schema mirrors what a user needs offline: assigned projects, roads, stations, layers/BOQ,
own WIRs and review queues, lab tests, cached map region, notifications. Writes apply locally and
queue. Server sync tables already exist:

- `sync_operations` — server-side outbox: unique `idempotency_key`, operation, entity, payload,
  result, `applied_at`. Retried mobile writes reuse the key, so each is applied once.
- `sync_changes` — append-only delta feed (`seq` identity, project/company scope, entity, op,
  payload); clients read `seq > cursor`.
- `sync_cursors` — per `(profile_id, project_id)` high-water mark.

Review decisions carry `expected_version`; a mismatch becomes a visible "Needs attention" conflict,
never a silent overwrite. See ADR-002 for the custom outbox vs PowerSync/ElectricSQL decision.

## 6. Sync flow (text diagram)

```
 FIELD DEVICE (Flutter + Drift)                 SUPABASE (Postgres + RLS)
 ─────────────────────────────                 ──────────────────────────
 1. edit WIR/sand cone/comment
 2. local row (pending) + outbox {idempotency_key, entity, payload}
      │ offline → stay queued (backoff, visible badge)
      │ online
      ▼
 3. POST/RPC under user JWT ────────────────▶ 4. auth.uid() + profile active?
                                                   │ no → 401/403, keep queued
                                                   ▼ yes
                                               5. RLS + trigger rules (company,
                                                  lifecycle, overlap, prerequisites,
                                                  segment tiling)
                                                   │ reject → error + audit
                                                   ▼ accept
                                               6. business row + audit_log
                                                  + sync_changes(seq++)
                                                  + sync_operations(result)
      ┌────────────────────────────────────────────┘
      ▼
 7. applied result/conflict → local synced or needs_attention
 8. delta pull: sync_changes WHERE seq > cursor (RLS scopes rows)
 9. apply locally, advance cursor; Realtime hints new seq for scoped entities
```

Conflict policy: server-authoritative for status/approval/progress; field-level merge for
notes/comments; last-write-wins **with audit** for other fields; unresolved items are visible.

## 7. Security boundaries

| Boundary | Trust rule |
|---|---|
| Device ↔ PostgREST/Auth | Client untrusted; every request re-validated by RLS/triggers. |
| Edge Function ↔ Postgres | Service role only inside a narrow server function; the key never ships. |
| Client ↔ Storage | Private buckets; company/project path prefixes; policies + short signed URLs. |
| Anonymous internet ↔ QR page | Minimal read-only projection; no names, phones, financials, photos or tracking. |
| Super Admin ↔ Admin UI | Guard triggers protect profile/branding fields; every admin mutation is audited; no impersonation. |
| CI/secrets ↔ environments | Secrets in env/CI only; `.env` ignored; seed credentials fake and local/staging only. |
| Backup ↔ restore | Encrypted external target; restore tested; storage manifest accompanies the dump. |

Identity helpers (`app.auth_uid`, `current_role`, `current_company_id`, `is_super_admin`,
`has_project`) are `SECURITY DEFINER` with `set search_path = public, pg_temp`. Internal mutating
helpers are revoked from `anon`/`authenticated`. See ADR-004.

## 8. Module map to spec sections

| Spec | Module | Location | Status |
|---|---|---|---|
| §3 | Domain facts, stationing, BIDI | `packages/shared`, projects/roads/stations | DB done; Dart PLANNED |
| §4 | Technology/hosting/cost | this file, ENVIRONMENTS, COSTS | Documented |
| §6 | Branding/splash/credit | `branding_settings`, `app_settings` | DB done; UI PLANNED |
| §7 | Accounts/activation/RBAC | `profiles`, `project_members`, `permissions`, `devices` | DB done; Auth/UI PLANNED |
| §8 | Data model | `0001`–`0006`, seed `0010` | Done |
| §9 | WIR lifecycle/segments/progress | `0004`, `0007`, `0009` | Done; `t03`–`t06` |
| §10 | Lab/sand cone/compaction | `0005`, `0007` calc triggers | Done; `t10` |
| §11 | Map/GIS/CRS/stationing | roads/basins/stations/geometry_features + PostGIS | DB done; app PLANNED |
| §12 | Photos/evidence | attachment tables + Storage plan | Tables done; Storage PLANNED |
| §13 | Ingestion | `imports`, `import_conflicts`, `survey_files` | Tables done; importers PLANNED |
| §14 | PDF/signatures/QR | `pdf_versions`, `wirs.qr_token`, Edge Functions | Table done; functions PLANNED |
| §15 | Chat/handover/AI (R3) | `admin_approvals`; chat/AI tables PLANNED | Flagged off |
| §16 | Offline/sync | `sync_changes`, `sync_cursors`, `sync_operations` | Server done; client PLANNED |
| §17 | UX modes/screens | Flutter app | PLANNED Phase 2–3 |
| §18 | Security/privacy | THREAT_MODEL, PRIVACY, RLS/tests | DB controls done |
| §19 | Observability/release | Sentry/FCM/CI plan | PLANNED |
| §20 | Testing/quality gates | `supabase/rls_tests`, CI | DB tests done (10/10) |
| §21 | Phases/gates | `PROJECT_STATE.md` | Phase 1 gate passed |

## 9. Deployment topology

```
 Android APK/AAB / iOS TestFlight / staff browser
                     │ HTTPS + JWT
                     ▼
        Supabase project: Auth · PostgREST · Realtime · Storage ·
        Edge Functions · Postgres 16 + PostGIS
                │                         │
        Sentry (PII scrubbed)       FCM push (mobile)
                │
        Encrypted backup: daily pg_dump + storage manifest
```

- **Local:** PostgreSQL 16.15 + PostGIS on `127.0.0.1:5432`, database `alrif_test`; Supabase CLI
  stack PLANNED once Docker/CLI exist. Commands: `docs/ENVIRONMENTS.md`.
- **Staging:** separate Supabase project, fake seed allowed, real credentials never reused.
- **Production:** Supabase Pro (or self-hosted Postgres + object storage); daily backup, Sentry,
  FCM, signed builds. Free-tier pause/PITR limits are in `docs/COSTS.md`.
- **Web dashboard:** Flutter Web static hosting behind HTTPS; an ADR-003 Next.js fallback adds only
  `apps/web`, with the Supabase contract unchanged.

## 10. Known architectural gaps

- No Flutter/Dart code yet; `apps/app` and `packages/shared` are empty scaffolds.
- No real Supabase project, Auth users, Realtime channels, Storage buckets or Edge Functions.
- Storage policies, signed URLs, PDF hashing and QR signing are designed but **not implemented**.
- `.github/workflows` is empty; Phase 0 CI is pending. Realtime/storage/export/AI isolation tests
  cannot run until those layers exist.
