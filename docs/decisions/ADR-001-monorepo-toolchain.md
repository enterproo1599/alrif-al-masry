# ADR-001 — Monorepo layout and toolchain

- **Status:** Accepted
- **Date:** 2026-12-04
- **Deciders:** Lead Architect, Critic/Security
- **Related:** `docs/MASTER_SPEC.md` §4–§5, `docs/ARCHITECTURE.md`, ADR-003

## Context

The platform is one product with three surfaces (Android, iOS, staff web) over one Supabase backend.
The team is small, the budget is constrained, and the same domain rules (station math, Arabic
normalization, parsers, constants) are needed by every client. Database changes, client changes and
documentation must land together so a phase gate is reproducible. The repository already contains
`apps/app` (Flutter scaffold), `packages/shared` (Dart package scaffold), `supabase/{migrations,
seed,rls_tests,edge_functions}`, `docs/` and `PROJECT_STATE.md`. Flutter/Dart are not installed on
the current host, so the client toolchain is not yet exercised.

## Decision

Use a **single monorepo** with this layout and toolchain:

```
apps/app/                  Flutter application (Android, iOS, Web dashboard)
packages/shared/           Dart package: station/BIDI/Arabic/parsers/constants
supabase/migrations/       Ordered SQL; immutable once applied
supabase/seed/             Local/staging fake data only
supabase/rls_tests/        psql-executable RLS/business tests
supabase/edge_functions/   Deno Edge Functions
docs/                      Spec, ADRs, operations, privacy, threat model
.github/workflows/         CI jobs
```

- **Client:** Flutter 3.x stable / Dart 3, null safety, Riverpod, Drift (SQLite), MapLibre or
  `flutter_map`, isolates for parsing. `apps/app` depends on `packages/shared` by path.
- **Backend:** PostgreSQL 16 + PostGIS, Supabase Auth/RLS/Realtime/Storage/Edge Functions.
- **Local DB:** `psql` 16.15 + PostGIS 3.4.2 against `alrif_test` today; Supabase CLI + Docker when
  available.
- **Build orchestration:** no Nx/Turborepo/Melos for R1. CI uses separate jobs for SQL, Dart and
  (only if ADR-003 requires it) Node. One release tag covers app + migrations.
- **Migrations:** numbered files, applied in order, never edited after release.

## Consequences

- Atomic pull requests can change schema, shared Dart logic, app code and docs together.
- Shared station/Arabic/parser logic has one source of truth; no copy-paste drift.
- CI and onboarding are simpler: one clone, one `reset.sh`, one test command.
- A single release tag couples mobile and web; a hotfix needs the same disciplined promotion path.
- The repo grows and CI must avoid running Flutter jobs when only SQL changed (path filters).
- If multiple Dart packages appear, Melos or a Dart workspace becomes worthwhile (revisit).
- The current empty scaffolds do not yet prove the Flutter toolchain; that is a Phase 2 gate.

## Alternatives considered

| Alternative | Why not now |
|---|---|
| Polyrepo (app, backend, docs) | Cross-cutting changes need coordinated PRs and version skew; RLS/app contract drift. |
| Nx / Turborepo | JavaScript-centric; R1 has no JS build except an optional Next.js fallback. Adds config without benefit. |
| Melos / Dart workspace | Useful for many Dart packages; one app + one shared package does not justify it yet. |
| Separate web repo | Only if ADR-003 selects Next.js; the backend contract would still be shared. |

## Evidence

- Repository tree above is the current state; `PROJECT_STATE.md` records Phase 0 scaffold and
  Phase 1 DB completion.
- `README.md` documents the same layout and the DB-only test path.
- 9 migrations (`0001`–`0009`), seed `0010` and 10 passing tests prove the backend half of the
  monorepo works without the Flutter toolchain.
- **DEFAULT:** Flutter 3.x stable and Dart 3.x once installed; **ASSUMPTION** the team keeps a single
  release cadence per phase gate.
