# PROJECT_STATE — الريف المصرى Platform

> Read this file at the start of every session. Details live in `/docs`. Keep under 300 lines.
> Last updated: 2026-12-04 (Phase 1 complete 12/12; Phase 2 shared Dart 36/36; Phase 2 app scaffold ~70%)

## [COMPLETED_MODULES]

| Module | Status | Evidence |
|---|---|---|
| Phase 0 — spec saved verbatim | DONE | `docs/MASTER_SPEC.md` matches the master prompt 23 sections |
| Phase 0 — spec split | DONE | `docs/spec/00-*.md` … `23-*.md` + index |
| Phase 0 — repo scaffold | DONE | `apps/app`, `packages/shared`, `supabase/*`, `docs/*`, `.github/workflows` |
| Phase 0 — CI workflow | DONE | `.github/workflows/ci.yml`: PostGIS service, reset/load/run, Dart and conditional Flutter jobs |
| Phase 1 — schema + migrations | DONE | 9 ordered migrations in `supabase/migrations/` applied cleanly by `reset.sh` |
| Phase 1 — RLS / company isolation | DONE | `run.sh` → PASS t01, t02, t08 |
| Phase 1 — audit append-only | DONE | `run.sh` → PASS t07 |
| Phase 1 — WIR lifecycle/RBAC | DONE | `run.sh` → PASS t03 |
| Phase 1 — segment tiling / overlap / prerequisites | DONE | `run.sh` → PASS t04, t05 |
| Phase 1 — progress views | DONE | `run.sh` → PASS t06 |
| Phase 1 — sand cone + ASTM D4718 | DONE | `run.sh` → PASS t10 with hand-calculated values |
| Phase 1 — RLS performance 100k rows | DONE | `run.sh` → PASS t09: count 100000 rows ~61 ms |
| Phase 1 — seed/demo data | DONE | `supabase/seed/0010_seed.sql` applied; demo credentials are fake |
| Phase 0 — CI workflow | DONE | `.github/workflows/ci.yml`: PostGIS service, reset/load/run, Dart and conditional Flutter jobs |
| Phase 2 — auth/activation backend | DONE | `0011_auth_profiles_admin.sql`; PASS t11 |
| Phase 2 — sync spike (server) | DONE | `0012_sync_apply.sql`; PASS t12 idempotency/version/delta |
| Phase 2 — shared Dart package | DONE | `packages/shared` stationing/Arabic/outbox + `test/run_all.dart`; `/opt/dart-sdk-arm64/bin/dart test/run_all.dart` → **RESULT: 36 passed, 0 failed** (EXIT=0), native arm64 Dart 3.5.4, no pub.dev deps |
| Phase 2 — app shell `app.dart` | DONE | `apps/app/lib/app.dart` (~13KB): AlrifApp bootstrap (settings→Supabase→auth), session routing (signOut/pending/ready/error), RTL MaterialApp ar+en, themes Day/Night/Sunlight, modes Easy/Standard/Admin, text scale, AboutScreen, sign-out, settings drawer, admin button for super_admin |
| Phase 2 — app `main.dart` | DONE | imports `app.dart`, runs `AlrifApp()` |
| Phase 2 — Drift DAOs | DONE | `data/local/daos/content_dao.dart` (153 lines: projects/roads/wirs/segments/cursors/drafts/profiles), `data/local/daos/outbox_dao.dart` (160 lines: implements `OutboxStore` — enqueue/due/markSending/markApplied/markFailure/watchCounts/listNeedsAttention) |
| Phase 2 — admin users screen | DONE | `features/admin/admin_repository.dart` (77 lines: listProfiles/updateAccount/setActivation/amIAdmin via RPCs `admin_update_account`/`admin_set_activation`), `features/admin/admin_users_screen.dart` (275 lines: profile list, activate/suspend, edit role/company/entity) |
| Phase 2 — auth screens | DONE | `ui/auth/auth_screens.dart` (Login, SignUp, Pending, GuestGate), `ui/auth/login_screen.dart` (431 lines with validation), `ui/auth/auth_widgets.dart` (1000+ lines: palette, theme, form widgets) |
| Phase 2 — branding/splash/credit | DONE | `ui/branding/splash_screen.dart`, `about_screen.dart`, `branding_models.dart` (hard-coded credit, fixed footer) |
| Phase 2 — themes/modes/settings | DONE | `core/settings/app_settings.dart` (AppMode, ThemeModeChoice, AppTheme with Day/Night/Sunlight, 48dp targets, RTL) |
| Phase 2 — core models/auth | DONE | `core/models/app_user.dart` (UserRole, ActivationStatus, Affiliation, AppUser), `core/auth/auth_repository.dart` (SupabaseAuthRepository, UnavailableAuthRepository), `core/auth/auth_controller.dart` (SessionStatus, ChangeNotifier) |
| Phase 2 — Drift schema | DONE | `data/local/tables.dart` (Projects, Roads, Wirs, WirSegments, OutboxEntries, SyncCursors, DraftAttachments, CachedProfiles), `data/local/app_database.dart` |

### Phase 1 evidence (exact commands)

```bash
cd /root/workspace
./supabase/rls_tests/reset.sh
./supabase/rls_tests/load_perf.sh
./supabase/rls_tests/run.sh
```

Result (2026-12-04, after `0012`): `RESULT: 12 passed, 0 failed`
Tests: t01_tenancy_rls, t02_company_isolation, t03_rbac_lifecycle,
t04_segment_tiling, t05_overlap_prerequisite, t06_progress,
t07_audit_immutability, t08_guest_activation, t09_performance,
t10_lab_calculations, t11_auth_activation, t12_sync_idempotency.

### Phase 2 evidence

Server-side sync contract, 2026-12-04:

```bash
cd /root/workspace
./supabase/rls_tests/reset.sh
./supabase/rls_tests/load_perf.sh
./supabase/rls_tests/run.sh
```

Result: `RESULT: 12 passed, 0 failed`. `t12_sync_idempotency` proves the
first patch applies v1→2, the same key replays with no second write, a stale
`expected_version` returns `conflict` + server version 2 without overwriting,
cross-company/guest patches are denied, delta reads are company-isolated and
staff-wide, and cursors are monotonic and per-profile.
Details/limits: `docs/spikes/phase2-sync.md`.

Shared Dart package tests, 2026-12-04:
```bash
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd /root/workspace/packages/shared && dart test/run_all.dart
```
Result: **RESULT: 36 passed, 0 failed** (EXIT=0), native arm64 Dart 3.5.4.

Dart analyze on pure-Dart core:
- `packages/shared/lib`: **0 issues** ✅
- `apps/app/lib/core`, `data/local/daos`: errors only from Drift codegen (needs `build_runner`) and missing Flutter SDK — expected.

Still unproven: real-device airplane mode, Flutter/Drift outbox, Realtime,
conflict UI, concurrent two-device races, latency, pruning. No Flutter test
has run. Flutter Web 5k spike remains `UNRUN`
(`docs/spikes/flutter-web-5k.md`).

PostgreSQL 16.15 + PostGIS local. Start command in `docs/ENVIRONMENTS.md`.

## [ACTIVE_TASK]
Phase 2: Flutter app scaffold ~70% complete (app shell, DAOs, auth, branding, themes, admin).
Remaining: Drift codegen (`build_runner` — needs Flutter SDK), sync service client, Flutter Web 5k spike.
**BLOCKED**: No arm64 Flutter SDK exists (official Linux releases are x64 only). Native arm64 Dart SDK at `/opt/dart-sdk-arm64` works (Dart 3.5.4). Flutter build/UI tests BLOCKED — do not claim Flutter results.

## [SCHEMA_DEFINITIONS]
Pointer: `/supabase/migrations/` (0001…0012). Seed: `/supabase/seed/0010_seed.sql`.
Core objects: companies, profiles, projects, project_members, permissions,
roads, sectors, stations, work_items, layers, typical_sections, boq_items, basins,
wirs, wir_segments, wir_reviews, wir_comments, wir_attachments, wir_amendments,
station_sheet_rows, pdf_versions, notifications, lab_tests, sand_cone_calibrations,
soil_tests, sieve_tests, survey_files, geometry_features, imports, import_conflicts,
audit_log, sync_changes, sync_cursors, sync_operations, admin_approvals.
Views: v_effective_approved_segments, v_item_progress, v_road_progress,
v_project_progress, v_basin_progress.

## [API_ENDPOINTS]
Planned R1: Supabase PostgREST tables/RPCs + Edge Functions:
- `POST /functions/v1/verify-qr` — public read-only WIR verification page (Phase 6).
- `POST /functions/v1/generate-wir-pdf` — versioned PDF + SHA-256 (Phase 6).
- `GET  /functions/v1/health` — health check.
None implemented yet.

## [ASSUMPTIONS]
1. DEFAULT scale: 200 users, 10 contractors, 150 WIRs/day, 20k stations/project, 5 years.
2. P1 default CRS EPSG:32636 (UTM 36N); configurable per project.
3. Approval codes A/B count as progress; C/D require resubmission (`DEFAULT – verify`).
4. Station sheet columns: station, offset L/C/R, design/actual level, difference, tolerance (`DEFAULT – verify`).
5. Req. No pattern `{PROJECT}-{COMPANY}-{SEQ:4}` (`DEFAULT – verify`).
6. Station interval 20 m; declared-vs-computed length tolerance 0.5%.
7. Review order sequential Survey Consultant → Consultant Engineer (`DEFAULT`, configurable).
8. Required photos per inspection = 2 (`DEFAULT`); max 1600 px, quality 80.
9. Compaction requirement seeded 95% (`DEFAULT – verify`), admin-configurable per layer.
10. Demo users/auth are local/staging only; no real credentials.
11. Hosting: Supabase managed (free tier initially) + Sentry; standard Postgres for portability.
12. Basin progress uses `target_area_m2 × layer_depth_m` against design volume until real basin forms are supplied.

## [DECISIONS]
- ADR-001 planned: monorepo layout and toolchain.
- ADR-002: custom Postgres outbox + delta feed — **Accepted** for Phase 2 server contract (`t12` PASS); client/device items remain unproven.
- ADR-003: Flutter Web dashboard viability — **Proposed**; spike `UNRUN` (aarch64 host, no arm64 Flutter engine).
- ADR-004: SECURITY DEFINER RLS helper pattern with `(select auth.uid())`-style evaluation and pinned `search_path`.

## [KNOWN_ISSUES]
- Flutter/Dart toolchain is blocked on aarch64: no arm64 Flutter SDK exists (official Linux releases are x64 only). Native arm64 Dart SDK at `/opt/dart-sdk-arm64` works (Dart 3.5.4). Flutter build/UI tests BLOCKED — do not claim Flutter results.
- Flutter x64 SDK at `/root/flutter_sdk` was DELETED to free disk (~1.3G reclaimed; disk now ~1.6G free).
- SD card `mmcblk1p1` exists but `mount` → "Operation not permitted" (no mount privileges in container). **SD card is not usable for storage.**
- `packages/shared` `dart analyze` reports errors only in test files (missing `package:test` / `package:alrif_shared` because no pub.dev access); library source (`lib/src/*`) is clean. Tests pass via `test/run_all.dart` (Dart-only runner, no external deps).
- No Supabase project/credentials yet; local PostgreSQL is the source of truth for DB evidence.
- Overlap/prerequisite override is enforced as staff-only fields; the staff-side "override and submit" RPC is not implemented yet.
- Realtime/storage/export/AI isolation tests will be added when those layers exist.
- `dart analyze` on `apps/app/lib` shows errors only in Drift-generated code (needs `build_runner`) and Flutter-dependent files (admin screen, auth widgets) — expected.

## [PENDING_TASKS]
1. Run `dart analyze` on pure-Dart parts (`packages/shared/lib`, `apps/app/lib/core`, `apps/app/lib/data/local/daos`). **Done — clean where expected.**
2. Drift codegen (`dart run build_runner build`) — BLOCKED: needs Flutter SDK for Drift's build dependencies.
3. Implement Drift `OutboxStore` client once codegen works.
4. Flutter Web 5k-row dashboard spike; update ADR-002/ADR-003 from evidence.
5. Phases 3→11 per `docs/MASTER_SPEC.md` §21; gates R1/R2/R3 with recorded evidence.
6. `.github/workflows/ci.yml` already written; verify it still matches layout.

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
Next step: Drift codegen (when Flutter SDK available) → sync service client → Flutter Web spike → Phase 3.