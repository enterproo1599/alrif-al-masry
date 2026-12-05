# PROJECT_STATE — الريف المصرى Platform

> Read this file at the start of every session. Details live in `/docs`. Keep under 300 lines.
> Last updated: 2026-12-05 — CI **fully green** (run 47462246067): database 12/12, shared 36/36,
> Flutter analyze + **30 tests** + web build. Phase 2 backend/client + auth UI complete; Phase 3 next.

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
| Phase 2 — shared Dart package | DONE | `packages/shared`; 36 passed / 0 failed; `dart analyze lib/` clean |
| Phase 2 — app shell `app.dart` | DONE | `AlrifApp` bootstrap, session routing, RTL MaterialApp ar+en, themes, modes, text scale, about, admin button |
| Phase 2 — Drift schema/DAOs | DONE | 8 tables; `ContentDao` (cache/cursors/drafts/profiles) + `OutboxDao` implements `OutboxStore` |
| Phase 2 — auth screens | DONE | `login_screen.dart`, `guest_gate.dart`, `auth_screens.dart` (SignUp/Pending), `auth_widgets.dart` |
| Phase 2 — admin users | DONE | `admin_repository.dart` RPCs + `admin_users_screen.dart` role/company edit, activate/suspend |
| Phase 2 — branding/settings | DONE | splash/about/credit + `AppTheme` Day/Night/Sunlight with 48dp targets |
| Phase 2 — platform-conditional DB | DONE | `data/local/connection/{stub,native,web}.dart`; web uses `drift/web.dart` |
| Phase 2 — CI green | DONE | run **47462246067**: Database ✅, Dart Shared ✅, Flutter Analyze ✅, **30 tests ✅**, Build web ✅ |
| Phase 2 — Drift DAO tests | DONE | `content_dao_test.dart` (7), `outbox_dao_test.dart` (7) against in-memory SQLite |
| Phase 2 — client sync engine | DONE | `sync_engine.dart` + `supabase_sync_remote.dart`; 9 tests: backoff, terminal conflict, safe delta cursor |
| Phase 2 — auth/UI widget tests | DONE | `login_screen_test.dart` (7): RTL, validation, failure banner, guest gate, password reset |
| Phase 2 — docs/ADR evidence | DONE | `docs/spikes/phase2-sync.md` + ADR-002 updated with client test evidence |

### CI evidence (2026-12-05)

Workflow `.github/workflows/ci.yml`, run **47462246067** (commit `e424321`):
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

### Phase 1/2 DB evidence (exact commands)

```bash
cd /root/workspace
./supabase/rls_tests/reset.sh
./supabase/rls_tests/load_perf.sh
./supabase/rls_tests/run.sh
# RESULT: 12 passed, 0 failed
```

Tests: t01_tenancy_rls, t02_company_isolation, t03_rbac_lifecycle,
t04_segment_tiling, t05_overlap_prerequisite, t06_progress,
t07_audit_immutability, t08_guest_activation, t09_performance,
t10_lab_calculations, t11_auth_activation, t12_sync_idempotency.

### Shared Dart package evidence

```bash
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd /root/workspace/packages/shared && dart test/run_all.dart
# RESULT: 36 passed, 0 failed (EXIT=0)
```

## [ACTIVE_TASK]

Phase 2 is complete except the Flutter Web 5k spike, which is hardware-blocked (real browser/
mid-range laptop not available; see `docs/spikes/flutter-web-5k.md`, status **UNRUN**). The CI web
release build is green but does not measure render/scroll thresholds.

Next implementation: **Phase 3** per `docs/spec/21-execution-phases-gates.md` —
projects/roads/basins/stations/typical sections/BOQ, WIR form + segments + lifecycle + chain +
overlap + prerequisites + comments + progress views + push notifications.

Planned Phase 3 slices (each ends with CI evidence):
1. Project/road browser backed by the Drift cache (empty/offline states, Arabic RTL).
2. Stationing/typical-section/BOQ forms validated by `packages/shared`.
3. WIR draft form + segment editor calling the existing server lifecycle RPCs.
4. Comments/attachments hooks; progress views from the cached/server views.

## [NEXT_PHASE]

Phase 3 as above. Gates: R1 after Phase 6 (Arabic PDF + QR verification + offline sync),
R2 after Phase 8, R3 after Phase 11, each requiring recorded evidence.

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

## [PENDING_TASKS]

1. Phase 3: projects/roads/stationing/WIR form + progress UI (cache-first, Arabic RTL).
2. In-app "Needs attention" sync screen wired to `OutboxDao` (Phase 3/4).
3. Realtime subscriptions + live Supabase integration test once credentials exist.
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

Next step: start Phase 3 (project/road browser on the Drift cache) → then Phase 4+ per §21.
