# PROJECT_STATE — الريف المصرى Platform

> Read this file at the start of every session. Details live in `/docs`. Keep under 300 lines.
> Last updated: 2026-12-05 — CI: last fully green run **47462246067** (Phase 2). Phase 3 Slices 1-6 integrated at **f78770f**.
> Database 13/13 ✅, Shared 42/42 ✅, Flutter analyze pending CI. Local tests: DB 13/13, Shared 42/42.

## [COMPLETED_MODULES]

| Module | Status | Evidence |
|---|---|---|
| Phase 0 — spec saved verbatim | DONE | `docs/MASTER_SPEC.md` = master prompt, 23 sections |
| Phase 0 — spec split | DONE | `docs/spec/00-*.md` … `23-*.md` + index |
| Phase 0 — repo scaffold | DONE | `apps/app`, `packages/shared`, `supabase/*`, `docs/*`, `.github/workflows` |
| Phase 1 — schema + migrations | DONE | 9 ordered migrations applied by `reset.sh` |
| Phase 1 — RLS / company isolation | DONE | `run.sh` → PASS t01, t02, t08 |
| Phase 1 — audit append-only | DONE | PASS t07 |
| Phase 1 — WIR lifecycle/RBAC | DONE | PASS t03 |
| Phase 1 — tiling / overlap / prerequisites | DONE | PASS t04, t05 |
| Phase 1 — progress views | DONE | PASS t06 |
| Phase 1 — sand cone + ASTM D4718 | DONE | PASS t10 with hand-calculated values |
| Phase 1 — RLS performance 100k rows | DONE | PASS t09: 100000 rows ~61 ms |
| Phase 1 — seed/demo data | DONE | `supabase/seed/0010_seed.sql`; demo credentials fake |
| Phase 2 — auth/activation backend | DONE | `0011_auth_profiles_admin.sql`; PASS t11 |
| Phase 2 — sync spike (server) | DONE | `0012_sync_apply.sql`; PASS t12 idempotency/version/delta |
| Phase 2 — shared Dart package | DONE | `packages/shared`; 36 → 42 passed / 0 failed; `dart analyze lib/` clean |
| Phase 2 — app shell `app.dart` | DONE | `AlrifApp` bootstrap, session routing, RTL MaterialApp ar+en, themes, modes, text scale, about, admin button |
| Phase 2 — Drift schema/DAOs | DONE | 8+5 tables; `ContentDao` (cache/cursors/drafts/profiles/progress) + `OutboxDao` implements `OutboxStore` |
| Phase 2 — auth screens | DONE | `login_screen.dart`, `guest_gate.dart`, `auth_screens.dart` (SignUp/Pending), `auth_widgets.dart` |
| Phase 2 — admin users | DONE | `admin_repository.dart` RPCs + `admin_users_screen.dart` role/company edit, activate/suspend |
| Phase 2 — branding/settings | DONE | splash/about/credit + `AppTheme` Day/Night/Sunlight with 48dp targets |
| Phase 2 — platform-conditional DB | DONE | `data/local/connection/{stub,native,web}.dart`; web uses `drift/web.dart` |
| Phase 2 — CI green | DONE | run **47462246067**: Database ✅, Dart Shared ✅, Flutter Analyze ✅, **30 tests ✅**, Build web ✅ |
| Phase 2 — Drift DAO tests | DONE | `content_dao_test.dart` (7+3), `outbox_dao_test.dart` (7+4), `sync_engine_test.dart` (9) |
| Phase 2 — client sync engine | DONE | `sync_engine.dart` + `supabase_sync_remote.dart`; 9 tests: backoff, terminal conflict, safe delta cursor |
| Phase 2 — auth/UI widget tests | DONE | `login_screen_test.dart` (7): RTL, validation, failure banner, guest gate, password reset |
| Phase 2 — docs/ADR evidence | DONE | `docs/spikes/phase2-sync.md` + ADR-002 updated with client test evidence |
| Phase 3 Slice 1 — Project/Road/WIR browser | DONE | `projects_screen.dart`, `project_roads_screen.dart`, `road_wirs_screen.dart`; 7 widget tests; DAO streams for counts |
| Phase 3 Slice 2 — WIR form with work-item/layer/TS selection | DONE | `wir_form_screen.dart`: station/width validation, qrToken/qrRevoked, FAB navigation |
| Phase 3 Slice 3 — Segment editor A/B/C/D, tiling, overall status | DONE | `wir_segment_editor_screen.dart`: gap/overlap validation, status derivation, new-object Wir update |
| Phase 3 Slice 4 — Progress views from cached data | DONE | `content_dao.watchRoadProgress/watchItemProgress`, `project_roads_screen` progress badge, `RoadProgressScreen` item/layer breakdown; 3 widget tests |
| Phase 3 Slice 5 — Lifecycle sync RPCs + outbox builders | DONE | `0013_wir_lifecycle_sync.sql` (create/submit/decide), `t13_lifecycle_sync.sql` 13 tests, `SyncEngine` dispatch by operation, `buildWirCreateEntry/SubmitEntry/DecideEntry` |
| Phase 3 Slice 6 — Shared validation + resubmission + sync UI | DONE | `packages/shared/wir_validation.dart` (station, tiling, overlap, prerequisite), `wir_form_screen` live warnings, `wir_resubmission.dart`, `wir_warning_banner.dart`, `sync_status_screen.dart` + AppBar badge, `outbox_dao` retry/discard/clear |

### CI evidence (2026-12-05)

Workflow `.github/workflows/ci.yml`, run **47462246067** (commit `e424321`) — last fully green:
- **Database Tests** — SUCCESS (`reset.sh` + `load_perf.sh` + `run.sh` → 12/12).
- **Dart Shared Package** — SUCCESS (`dart analyze lib/` + `dart test/run_all.dart` → 36/36).
- **Flutter App** — SUCCESS:
  - Get dependencies ✅
  - Generate Drift code (`dart run build_runner build --delete-conflicting-outputs`) ✅
  - Analyze (`flutter analyze --no-fatal-infos --no-fatal-warnings`) ✅
  - Run tests (`flutter test`) ✅ — **🎉 30 tests passed**
  - Build web (`flutter build web --release`) ✅
- Flutter SDK on CI: `stable` (3.50.2 line). Local aarch64 host has no Flutter SDK;
  CI is the Flutter build/test runner.

### Current local verification (2026-12-05, commit f78770f)

```bash
cd /root/workspace
./supabase/rls_tests/reset.sh && ./supabase/rls_tests/load_perf.sh && ./supabase/rls_tests/run.sh
# RESULT: 13 passed, 0 failed (t01…t12 + t13_lifecycle_sync)
```

Tests: t01_tenancy_rls, t02_company_isolation, t03_rbac_lifecycle,
t04_segment_tiling, t05_overlap_prerequisite, t06_progress,
t07_audit_immutability, t08_guest_activation, t09_performance,
t10_lab_calculations, t11_auth_activation, t12_sync_idempotency, t13_lifecycle_sync.

### Shared Dart package evidence

```bash
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd /root/workspace/packages/shared && dart test/run_all.dart
# RESULT: 42 passed, 0 failed (EXIT=0)
```

Tests: station parsing/formatting, segment tiling (gaps/overlaps/coverage), overlap with approved ranges, layer prerequisites, idempotency keys, backoff, failure handling, server-authoritative responses, WIR lifecycle outbox builders (create/submit/decide).

## [SCHEMA_DEFINITIONS]

Pointer: `/supabase/migrations/` (0001…0012). Seed: `/supabase/seed/0010_seed.sql`.
Core: companies, profiles, projects, project_members, permissions, roads, sectors,
stations, work_items, layers, typical_sections, boq_items, basins, wirs, wir_segments,
wir_reviews, wir_comments, wir_attachments, wir_amendments, station_sheet_rows,
pdf_versions, notifications, lab_tests, sand_cone_calibrations, soil_tests, sieve_tests,
survey_files, geometry_features, imports, import_conflicts, audit_log, sync_changes,
sync_cursors, sync_operations, admin_approvals.
Views: v_effective_approved_segments, v_item_progress, v_road_progress,
v_project_progress, v_basin_progress.

## [API_ENDPOINTS]

Planned R1: Supabase PostgREST tables/RPCs + Edge Functions:
- `POST /functions/v1/verify-qr` — public read-only WIR verification (Phase 6).
- `POST /functions/v1/generate-wir-pdf` — versioned PDF + SHA-256 (Phase 6).
- `GET  /functions/v1/health` — health check.
Server RPCs already present: `apply_wir_patch`, `admin_update_account`,
`admin_set_activation` (plus Phase 1 WIR lifecycle RPCs).

## [ASSUMPTIONS]

1. DEFAULT scale: 200 users, 10 contractors, 150 WIRs/day, 20k stations/project, 5 years.
2. P1 default CRS EPSG:32636 (UTM 36N); configurable per project.
3. Approval codes A/B count as progress; C/D require resubmission (`DEFAULT – verify`).
4. Station sheet columns: station, offset L/C/R, design/actual level, difference, tolerance.
5. Req. No pattern `{PROJECT}-{COMPANY}-{SEQ:4}` (`DEFAULT – verify`).
6. Station interval 20 m; declared-vs-computed length tolerance 0.5%.
7. Review order sequential Survey Consultant → Consultant Engineer (configurable).
8. Required photos per inspection = 2 (`DEFAULT`); max 1600 px, quality 80.
9. Compaction requirement seeded 95% (`DEFAULT – verify`), admin-configurable per layer.
10. Demo users/auth are local/staging only; no real credentials.
11. Hosting: Supabase managed + Sentry; standard Postgres for portability.
12. Basin progress uses `target_area_m2 × layer_depth_m` until real basin forms supplied.

## [DECISIONS]

- ADR-001: monorepo layout and toolchain.
- ADR-002: custom Postgres outbox + delta feed — **Accepted** (t12 PASS).
- ADR-003: Flutter Web dashboard viability — **Proposed**; build green, 5k spike `UNRUN`.
- ADR-004: SECURITY DEFINER RLS helper pattern with pinned `search_path`.
- CI: run `build_runner` before analyze; `--no-fatal-infos/--no-fatal-warnings` because
  Flutter 3.50 deprecates `package:flutter/material.dart` wholesale (`material_ui`).
- Do NOT export `PGUSER=postgres` for `run.sh`; RLS tests must run as `authenticated`.

## [KNOWN_ISSUES]

- No local Flutter SDK on aarch64 (`/opt/dart-sdk-arm64` is Dart-only). Flutter
  analyze/test/build evidence comes from CI only.
- No Supabase project/credentials; local PostgreSQL 16 + PostGIS is the DB evidence source.
  `SupabaseSyncRemote` is compiled/analyzed but not integration-tested against a live project.
- `drift/web.dart` runtime needs `sql.js`/wasm assets in `web/`; compile/build is green,
  full web runtime is a Phase 2 web-spike item.
- No real-device airplane-mode/latency test yet; concurrent two-device race unproven.
- Conflict rows are persisted and listed by the engine, but there is no in-app resolution screen yet.
- `packages/shared` tests use `test/run_all.dart` (no pub.dev access locally).
- GitHub Actions Flutter job intermittently slow/stuck on analyze step (runs 47467317384+).

## [PENDING_TASKS]

1. Comments/attachments hooks (UI + sync) — DB schema exists (`wir_comments`, `wir_attachments`).
2. Realtime subscriptions + live Supabase integration test once credentials exist.
3. Push notifications stub.
4. Flutter Web 5k spike on real hardware; update ADR-003 from measurements.
5. Phases 4→11 per §21; gates R1 (after 6), R2 (after 8), R3 (after 11) with recorded evidence.
6. Replace demo seed credentials with env-driven secrets before any live deploy.

## [RECOVERY_INSTRUCTIONS]

```bash
cd /root/workspace
cat PROJECT_STATE.md
cat docs/spec/21-execution-phases-gates.md
su postgres -c '/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/16/main -l /tmp/opencode/pg.log -o "-c config_file=/etc/postgresql/16/main/postgresql.conf -c ssl=off" start'
./supabase/rls_tests/reset.sh && ./supabase/rls_tests/load_perf.sh && ./supabase/rls_tests/run.sh
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd /root/workspace/packages/shared && dart test/run_all.dart
```

## [ACTIVE_TASK]

Phase 3 Slices 1-6 integrated at commit `f78770f`. All local DB (13/13) and Shared (42/42) tests pass. Flutter CI run in progress.

Flutter Web 5k spike still hardware-blocked (`docs/spikes/flutter-web-5k.md` = **UNRUN**).

Phase 3 remaining items for future:
- Comments/attachments hooks (UI + sync) — now DB schema exists (`wir_comments`, `wir_attachments`).
- Realtime subscriptions + live Supabase integration test once credentials exist.
- Push notifications stub.

## [NEXT_PHASE]

Phase 4: map + KMZ/KML import/export + stationing reconciliation + offline tile region + initial data importers.
Gates: R1 after Phase 6 (Arabic PDF + QR verification + offline sync), R2 after Phase 8, R3 after Phase 11, each requiring recorded evidence.
