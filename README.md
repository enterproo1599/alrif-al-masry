# الريف المصرى — Field QC, Inspection (WIR), Survey & Progress Platform

Arabic-first (RTL) offline-first platform for **شركة تنمية الريف المصري الجديد**, supervised by
**مكتب أ.د/ حسن مهدي للاستشارات الهندسية**. Created by **م/ عمرو حسين عيسى**.

- Mobile: Flutter (Android + iOS)
- Web: Flutter Web staff dashboard (fallback to Next.js only if the Phase 2 spike fails)
- Backend: Supabase (PostgreSQL + PostGIS, Auth, RLS, Realtime, Storage, Edge Functions)
- Offline: custom outbox + delta sync (ADR-002)
- Docs: [`docs/MASTER_SPEC.md`](docs/MASTER_SPEC.md) is the authoritative spec.

## Repository layout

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

See [`PROJECT_STATE.md`](PROJECT_STATE.md) for completed modules with test evidence, assumptions,
known issues and recovery instructions.

## Licensing / distribution

Private client project. Android signed APK/AAB + Play internal testing; iOS TestFlight requires an
Apple Developer account; web deployment instructions in `docs/ENVIRONMENTS.md`.
# CI Test Sat Dec  5 00:03:03 UTC 2026
