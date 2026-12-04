# Environments & Local Operations — الريف المصرى

> Audience: developers and administrators. No real credentials appear in this file. Values marked
> **DEFAULT** are project defaults to verify; values marked **ASSUMPTION** are not confirmed.
> Authority: `docs/MASTER_SPEC.md` §4, `docs/spec/04-technology-hosting-cost.md`,
> `docs/spec/21-execution-phases-gates.md`, `.env.example`.

## 1. Environment matrix

| Environment | Backend | Data | Seed | Purpose |
|---|---|---|---|---|
| **local** | PostgreSQL 16.15 + PostGIS on this host (or Supabase CLI when installed) | disposable | `0010_seed.sql` fake demo | development, migrations, RLS tests |
| **staging** | dedicated Supabase project | fake/anonymized | allowed | integration, E2E smoke, client demo |
| **production** | dedicated Supabase project (or self-hosted Postgres + object storage) | real client data | **never** | live platform |

The same ordered migrations run in every environment. Only local/staging may load `0010_seed.sql`.
Demo accounts exist only in seed data and are fake (`*@example.local`).

## 2. What is installed on this build host (2026-12-04)

| Tool | State | Evidence |
|---|---|---|
| PostgreSQL | **installed** 16.15 | `psql --version`, `postgres --version` |
| PostGIS | **installed** 3.4.2 | `select postgis_full_version()` in `alrif_test` |
| `psql`, Node.js/npm, Git | installed | `psql --version`, `node -v`, `git --version` |
| Flutter | **ABSENT** | `command -v flutter` → not found |
| Dart | **ABSENT** | `command -v dart` → not found |
| Supabase CLI | **ABSENT** | `command -v supabase` → not found |
| Docker | **ABSENT** | `command -v docker` → not found |

Consequences: DB migrations, seed, RLS/business tests and performance tests are runnable now.
Flutter UI tests, the Flutter Web spike, Supabase local stack, Edge Functions and storage-policy
tests are **blocked** until Flutter/Dart, Supabase CLI and Docker are installed. Do not mark them
as passed.

## 3. Start and stop local PostgreSQL (exact command)

The workspace uses the system cluster directly (no Docker). Running as `root`, use:

```bash
# Start (the command used in this workspace / PROJECT_STATE.md recovery)
su postgres -c '/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/16/main \
  -l /tmp/opencode/pg.log \
  -o "-c config_file=/etc/postgresql/16/main/postgresql.conf -c ssl=off" start'

# Status
su postgres -c '/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/16/main status'

# Stop (fast mode)
su postgres -c '/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/16/main -m fast stop'
```

Check readiness and version:

```bash
pg_isready -h 127.0.0.1 -p 5432
PGPASSWORD=postgres psql -h 127.0.0.1 -p 5432 -U postgres -d alrif_test \
  -c "select version();" -c "select postgis_full_version();"
```

**DEFAULT local connection:** host `127.0.0.1`, port `5432`, database `alrif_test`, superuser
`postgres` / password `postgres` (local-only credential; never used in staging/production).
The Supabase CLI default DB port is `54322`, which is why `.env.example` uses `54322` for
`SUPABASE_DB_URL`; the DB-only test path intentionally uses `5432`.

## 4. Local roles and credentials

| Role | Login | Password | Use |
|---|---|---|---|
| `postgres` | yes | `postgres` | owner: create DB, run migrations, load 100k fixture |
| `authenticated` | yes | `auth` | non-owner role used by `run.sh` to exercise RLS |
| `anon` | no | — | anonymous/guest API role, no direct login |
| `service_role` | no | — | `bypassrls`; server-side only, never shipped to clients |

`supabase/rls_tests/00_local_bootstrap.sql` creates `auth.users`, `auth.uid()`, the roles above and
the `tests.ok/eq/near/expect_error/act` helpers. It is for **local PostgreSQL only**; Supabase
already provides `auth.users` and `auth.uid()`. Never run the bootstrap on Supabase.

The test database is `alrif_test` by default; override with `TEST_DB`. Scripts also accept
`PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`.

## 5. Environment variables (`.env.example` contract)

Copy `.env.example` to `.env`; `.env` is git-ignored. Fill secrets locally or in CI secrets.

| Variable | Purpose | Notes |
|---|---|---|
| `SUPABASE_URL` | API base | local CLI default `http://127.0.0.1:54321` |
| `SUPABASE_ANON_KEY` | public client key | safe to ship; RLS still applies |
| `SUPABASE_SERVICE_ROLE_KEY` | server key | **never** ship to Flutter/Web; Edge Functions/CI only |
| `SUPABASE_DB_URL` | direct DB URL | local CLI default port `54322`; DB-only tests use `5432` |
| `SEED_SUPER_ADMIN_EMAIL` | first Super Admin identity | seed/CI only; fake local value |
| `SEED_SUPER_ADMIN_PASSWORD` | first Super Admin password | set per environment; never commit |
| `SEED_BACKUP_ADMIN_EMAIL` | second Super Admin | admin continuity requirement |
| `QR_TOKEN_SECRET` | HMAC/signing secret for QR tokens | generate 32 random bytes, e.g. `openssl rand -hex 32` |
| `PDF_SIGNING_SECRET` | PDF/version signing | same generation rule; rotate with versioning |
| `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY` | push | optional; label **MOCK** when absent |
| `SENTRY_DSN` | crash/performance monitoring | PII scrubbing must be enabled |
| `AI_ENABLED`, `GEMINI_API_KEY`, `GROQ_API_KEY`, `OPENROUTER_API_KEY` | R3 AI | default `false`; server proxy only, never client |
| `APP_TIMEZONE` | display timezone | `Africa/Cairo` (tz database, never a fixed offset) |
| `DEFAULT_CRS_EPSG` | project CRS default | `32636` (UTM 36N) — **DEFAULT, verify per project** |

Never commit `.env`. Do not put real values in docs, seed files, tests or screenshots.

## 6. Run migrations, seed and tests (DB-only path)

From the repository root:

```bash
# 1. Recreate alrif_test, bootstrap auth stub, apply 0001–0009, apply seed 0010
./supabase/rls_tests/reset.sh

# 2. Optional 100k-station fixture for the RLS performance test
./supabase/rls_tests/load_perf.sh

# 3. Run t01…t10 as the non-owner `authenticated` role (password `auth`)
./supabase/rls_tests/run.sh
```

Expected result (2026-12-04): `RESULT: 10 passed, 0 failed`.
Test order: `t01_tenancy_rls`, `t02_company_isolation`, `t03_rbac_lifecycle`,
`t04_segment_tiling`, `t05_overlap_prerequisite`, `t06_progress`, `t07_audit_immutability`,
`t08_guest_activation`, `t09_performance`, `t10_lab_calculations`.

Post-check: `select count(*) from projects` = 2, `select count(*) from wirs` = 6 on the seeded DB.
Green facts used by the docs: P1 declared length **154,500 m (154.5 km)**, P2 **7,000 m (7 km)**;
9 migrations; seed `0010`; 10/10 tests; 100k-row RLS count ~61 ms and indexed range ~78 ms
(recorded in `PROJECT_STATE.md`).

## 7. Supabase local stack (when CLI + Docker are installed)

```bash
cp .env.example .env            # fill SUPABASE_ANON_KEY / SERVICE_ROLE_KEY from `supabase start`
supabase start                  # local Postgres (54322), Auth, Storage, Realtime, Edge runtime
supabase db reset               # apply migrations + seed in order
./supabase/rls_tests/run.sh     # DB-level tests still run through psql
cd apps/app && flutter pub get && flutter test
```

The CLI stack is **not available on this host today**. Do not claim Supabase Auth, Realtime,
Storage or Edge Function tests until it is installed and the tests actually run.

## 8. Staging and production setup

1. Create a separate Supabase project per environment (staging ≠ production). Record the reference
   and region in the project register; obtain client approval for data residency.
2. Store `SUPABASE_SERVICE_ROLE_KEY`, `QR_TOKEN_SECRET`, `PDF_SIGNING_SECRET`, Sentry and FCM
   credentials in the CI secret store / Supabase dashboard — never in git.
3. Apply reviewed migrations in filename order (`supabase db push`, or `psql -v ON_ERROR_STOP=1`
   for self-hosted Postgres).
4. Seed staging only with fake data. Never run `0010_seed.sql` in production; create the first two
   Super Admins from environment variables through an audited bootstrap procedure.
5. Enable backups (daily dump + storage manifest) and verify a restore before go-live. Free tier has
   no PITR and pauses inactive projects — see `docs/COSTS.md`.
6. Configure HTTPS-only access, Sentry PII scrubbing, FCM and minimum-supported-app-version. Run
   the RLS suite against staging and record the command + result in `PROJECT_STATE.md`.

## 9. Promotion rules

- **Order:** local → staging → production. Never promote an untested migration.
- **Immutability:** never edit an applied migration; add a new numbered migration. Additive-first,
  reversible where possible; destructive changes require a backup and an explicit rollback note.
- **Seed:** local/staging only. Production data arrives through reviewed importers, never SQL seed.
- **Evidence:** a release is promotable only when lint, unit tests, migration check and the 10 RLS
  tests pass in the lower environment; record exact commands and results.
- **Backup first:** take a verified backup before every production migration. **DEFAULT** RPO ≤ 24 h
  (daily dump) and RTO ≤ 4 h; verify with a timed restore. Assume no PITR unless purchased.
- **Secrets:** separate per environment; rotate on staff change; never reuse local values.
- **Manual prod SQL:** avoid; if unavoidable, use a reviewed change record, run in a transaction,
  and confirm the `audit_log` entry.
- **Rollback:** feature flags for R2/R3; schema rollback via a new compensating migration, not by
  editing history. Restore from backup is the last resort and must be restore-tested.
- **Hosting:** **DEFAULT** is Supabase managed + Sentry (self-hosting is the portability path); the
  region is chosen for latency and client data-residency approval and is not asserted here.

## 10. Common local failures

| Symptom | Cause / fix |
|---|---|
| `connection refused` on 5432 | PostgreSQL not started; run the start command in §3. |
| `role "authenticated" does not exist` | Bootstrap not applied; run `reset.sh`. |
| `permission denied for table ...` | Wrong role; `run.sh` uses `authenticated`, setup uses `postgres`. |
| `postgis_full_version()` missing | PostGIS not created in that DB; run `reset.sh` (`0001` creates it). |
| RLS test sees 0 rows unexpectedly | Check `activation_status='active'`, `is_active`, `project_members`; call `tests.act(uuid)` first. |
| `t09` says fixture missing | Run `./supabase/rls_tests/load_perf.sh` before `run.sh`. |
| Flutter/Supabase commands not found | Toolchain absent on this host (§2); install before UI/Edge tests. |
