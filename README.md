# الريف المصري — Field QC, Inspection (WIR), Survey & Progress Platform

Arabic-first (RTL) offline-first platform for **شركة تنمية الريف المصري الجديد**, supervised by
**مكتب أ.د/ حسن مهدي للاستشارات الهندسية**. Created by **م/ عمرو حسين عيسى**.

![CI Status](https://img.shields.io/github/actions/workflow/status/riyalf/misr-platform/.github/workflows/ci.yml?label=CI%20pipeline&style=for-the-badge)
![Database Tests](https://img.shields.io/badge/Database-13/13- green?style=for-the-badge)
![Dart Shared](https://img.shields.io/badge/Dart-42/42- blue?style=for-the-badge)
![Flutter App](https://img.shields.io/badge/Flutter-Analyze%20%2B%20Tests- orange?style=for-the-badge)

##/repository layout

```
apps/app/                  Flutter application (Android, iOS, Web)
packages/shared/           Dart package: station math, Arabic normalization, parsers, constants
supabase/migrations/       Ordered SQL migrations (schema, triggers, RLS, views)
supabase/seed/             Local/staging seed data (fake demo credentials only)
supabase/edge_functions/   Deno Edge Functions (QR verification, PDF, ...)
supabase/rls_tests/        Executable RLS/isolation/performance tests
docs/                      Spec, ADRs, architecture, cost/privacy/threat docs
.github/workflows/         CI: lint, tests, migrations, RLS tests
```

## Local quick start

Prerequisites: Flutter 3.x, Supabase CLI, Docker, PostgreSQL 16 (for DB-only tests).

```bash
cp .env.example .env
supabase start                 # local stack
supabase db reset              # apply migrations + seed
./supabase/rls_tests/run.sh    # isolation + lifecycle + progress tests
cd apps/app && flutter pub get && flutter test
```

### DB-only test path (no Supabase CLI)

```bash
createdb alrif_test
psql -d alrif_test -f supabase/rls_tests/00_local_bootstrap.sql
for f in supabase/migrations/*.sql; do psql -v ON_ERROR_STOP=1 -d alrif_test -f "$f"; done
psql -d alrif_test -f supabase/seed/seed.sql
./supabase/rls_tests/run.sh
```

## Status

- **Phase 0–4**: Complete ✅ — Spec, schema, migrations, shared package, app shell with RTL (ar+en), themes, auth, Drift DAOs, all 13 DB tests pass, 42/42 Dart shared tests pass, Flutter analyze + test + web build all green on CI.
- **Phase 5–11**: In progress — Map/KMZ import, stationing reconciliation, offline tile regions, data importers, QR verification PDF, Edge Functions, and progressive R3 gates after Phase 11. See [`PROJECT_STATE.md`](PROJECT_STATE.md) for detailed module evidence, test results, known issues, and recovery instructions.

![Phase 0-4](https://img.shields.io/badge/Phase%200-4- success?style=for-the-badge)
![Phase 5-11](https://img.shields.io/badge/Phase%205-11- orange?style=for-the-badge)

## How to run tests

### Database tests (PostgreSQL 16 + PostGIS)

```bash
# Option A: With Supabase CLI
supabase start
supabase db reset
./supabase/rls_tests/run.sh

# Option B: DB-only (no Supabase CLI)
createdb alrif_test
psql -d alrif_test -f supabase/rls_tests/00_local_bootstrap.sql
for f in supabase/migrations/*.sql; do psql -v ON_ERROR_STOP=1 -d alrif_test -f "$f"; done
psql -d alrif_test -f supabase/seed/seed.sql
./supabase/rls_tests/run.sh
```

**Expected result**: 13/13 RLS tests pass (t01–t13).

### Dart shared package tests

```bash
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd /root/workspace/packages/shared
dart test/run_all.dart
```

**Expected result**: 42/42 tests pass.

### Flutter app tests

```bash
cd /root/workspace/apps/app
flutter pub get
flutter test           # run all widget + unit tests
flutter analyze        # static analysis (with --no-fatal-infos --no-fatal-warnings for Flutter 3.50)
flutter build web --release  # build web
```

**Expected result**: All tests green, analyze clean, web build successful.

## CI status

Latest CI run: `.github/workflows/ci.yml` on `main` branch.

- **Database Tests**: 13/13 SUCCESS
- **Dart Shared Package**: 42/42 SUCCESS (`dart analyze lib/` + `dart test/run_all.dart`)
- **Flutter App**: Analyze ✅, Tests ✅, Build web ✅

![CI Badge](https://img.shields.io/github/actions/workflow/status/riyalf/misr-platform/.github/workflows/ci.yml?label=GitHub%20Actions&style=for-the-badge)

## Known issues

- No local Flutter SDK on aarch64 (`/opt/dart-sdk-arm64` is Dart-only). Flutter analyze/test/build evidence comes from CI only.
- No Supabase project/credentials; local PostgreSQL 16 + PostGIS is the DB evidence source.
- `drift/web.dart` runtime needs `sql.js`/wasm assets; compile/build is green, full web runtime is a Phase 2 spike item.
- No real-device airplane-mode/latency test yet; concurrent two-device race unproven.
- Conflict rows are persisted and listed by the engine, but no in-app resolution screen yet.
- `packages/shared` tests use `test/run_all.dart` (no pub.dev access locally).
- GitHub Actions Flutter job intermittently slow/stuck on analyze step (runs 47467317384+).

## Next steps

- Complete Phases 5–11 per the execution plan: map/KMZ import, stationing reconciliation, offline tile regions, data importers, QR verification PDF generation, Edge Functions, and progressive gates R1/R2/R3.
- Replace demo seed credentials with env-driven secrets before any live deploy.
- Obtain x64 Flutter access for local Flutter web/build verification and update ADR-003 from measurements.
- Run Flutter web 5k spike test on real hardware (currently hardware-blocked).
- Implement comments/attachments UI hooks and Realtime subscriptions once credentials exist.

## Licensing / distribution

Private client project. Android signed APK/AAB + Play internal testing; iOS TestFlight requires an Apple Developer account; web deployment instructions in `docs/ENVIRONMENTS.md`.

*Last updated: 2026-12-05*