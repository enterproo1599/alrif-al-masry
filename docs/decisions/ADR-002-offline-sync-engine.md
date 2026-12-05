# ADR-002 — Offline sync engine

- **Status:** **Accepted** — custom PostgreSQL outbox + delta feed is the Phase 2 implementation.
  Acceptance covers the server contract proven by `t12` (2026-12-04: 12/12 PASS) **and** the Flutter
  client engine proven by 30 CI tests (2026-12-05: `flutter test` 30/30 PASS). Real-device airplane
  mode, live Supabase, Realtime and a conflict resolution screen remain **unproven and out of scope**
  for this acceptance.
- **Date:** 2026-12-04 (client engine evidence 2026-12-05)
- **Deciders:** Lead Architect, Flutter lead, Critic/Security
- **Related:** `docs/MASTER_SPEC.md` §16, `docs/spec/16-offline-sync.md`, ADR-001, ADR-004,
  `docs/spikes/phase2-sync.md`

## Context

Field users must work in airplane mode: view assigned data, create WIR drafts, run sand-cone tests,
capture photos/GPS, edit notes and record review decisions. The client is Flutter + Drift; the
backend is Postgres with RLS and company isolation. A retried write must not duplicate a WIR. Review
decisions carry an expected version and must never silently overwrite a newer decision.

The database has the server half of a custom design:

- `sync_operations` — idempotency key (`text not null unique`), operation, entity, payload, result,
  `applied_at`.
- `sync_changes` — append-only delta feed with `seq` identity, project/company scope and payload.
- `sync_cursors` — per `(profile_id, project_id)` high-water mark.

`0012_sync_apply.sql` adds `apply_wir_patch`, `sync_delta` and `sync_advance_cursor`. On
2026-12-04 the RLS suite ran with `RESULT: 12 passed, 0 failed`; `t12_sync_idempotency` exercises
this server contract. The Flutter client engine (`SyncEngine`, `SupabaseSyncRemote`, Drift
`OutboxDao`) now exists and passed 30 `flutter test` cases in CI run 47462246067 (2026-12-05),
including retry/backoff, terminal conflicts and safe cursor advance. There is still **no real-device
offline run, no Realtime subscription, no conflict resolution screen and no live-Supabase integration
test**. This ADR therefore accepts the server design and the unit-tested client engine without
claiming those outcomes.

## Decision

**Adopt the custom Postgres outbox + delta-feed engine** and implement the Flutter/Drift client
against it. The server contract is accepted now because it matches the existing schema, keeps every
write inside the user's RLS context, and avoids a second sync service and vendor quota.

Acceptance is scoped as follows:

1. Server-side idempotency, optimistic concurrency, conflict reporting, delta/cursor isolation and
   company-scoped RLS are accepted from `t12` evidence.
2. The Flutter client engine (push with backoff, conflict terminality, delta pull with safe cursor
   advance) is accepted from 30 CI tests. Real-device behaviour (app restart, airplane mode),
   Realtime hints, a conflict resolution screen, latency and pruning **remain open**. They do not
   block Phase 3, but must pass before field sign-off.
3. If an open item fails, treat it as a defect to fix in this design, not as silent acceptance.

Design constraints:

1. Local write + outbox row with an idempotency key generated before the first attempt.
2. Retries reuse the key; `sync_operations` deduplicates server-side.
3. Status/approval/progress are **server-authoritative**; decision payloads carry
   `expected_version`, and a mismatch becomes "Needs attention".
4. Notes/comments merge at field level; other fields are last-write-wins **with audit**.
5. Pull uses `sync_changes WHERE seq > cursor`, scoped by RLS; Realtime only hints new sequences.
6. A pruning job removes `sync_changes` older than 90 days after all active cursors pass.

## What's Implemented vs What's Not (this ADR scope)

| Area | Implemented & Proven by `t12` (2026-12-04) | NOT Implemented / NOT Proven / Out of Scope |
|---|---|---|
| **Server schema** | `sync_operations`, `sync_changes`, `sync_cursors` tables with RLS | — |
| **Server RPCs** | `apply_wir_patch`, `sync_delta`, `sync_advance_cursor` in `0012_sync_apply.sql` | — |
| **Idempotency** | Unique key + replay returns `server_version`, leaves 1 row | Concurrent two-device race not exercised |
| **Optimistic concurrency** | Stale `expected_version` → `conflict`; fresh → applies + bumps version | Review-decision path not exercised |
| **Conflict reporting** | Machine-readable JSON `status='conflict'` + `server_version` | Conflict UI / recover flow |
| **RLS company scoping** | Cross-company write denied; delta isolation proven | Client cache / queued ops isolation |
| **Delta feed** | `sync_delta` filters by cursor + project + RLS | Realtime hints / push |
| **Cursor** | Per-profile, monotonic, isolated | Concurrent cursor writes not raced |
| **Authentication gates** | Anonymous/inactive rejected; patch allow-list | — |
| **Advisory locking** | `pg_advisory_xact_lock` serializes same key | Race under load not tested |
| **Flutter/Drift outbox** | `OutboxDao` + `OutboxStore` contract; 7 Drift tests (due ordering, idempotent enqueue, sending/applied, policy persistence, terminal conflict, counts) | App-kill/restart and background retry not run; live Supabase call not integration-tested |
| **Client sync engine** | `SyncEngine` drains `patch_wir` with backoff, terminal conflict handling and delta pull with cursor-safe apply; 9 tests | No Realtime, no conflict screen, no 100-op/3G measurement |
| **Airplane mode / real device** | — | No offline run, no photo/attachment sync |
| **Realtime** | — | No subscription implemented or tested |
| **Conflict UI** | Engine persists `needsAttention` and lists it; a future screen can read it | No in-app "Needs attention" screen or resolve flow |
| **Attachments/photos** | — | Storage upload, downsizing, outbox replay |
| **Latency / queue / pruning** | Backoff/terminality unit-tested | No 3G measurement, no 100-op queue, no queue cap, no 90-day pruning job |

## What `t12` proves (server contract)

Source: `supabase/rls_tests/t12_sync_idempotency.sql`. Command and full result:
`docs/spikes/phase2-sync.md`.

| # | Guarantee | Exact evidence in `t12` | Scope/caveat |
|---|---|---|---|
| 1 | Unique idempotency key + replay | Key `dev1_wir1_00000001` applies patch at expected version 1, WIR version 1→2. Replaying the same key returns `server_version = 2`, leaves the row at version 2 and leaves exactly **one** `sync_operations` row. | Sequential replay. The unique index is the final guard, but a true two-device race is not exercised. |
| 2 | Optimistic `expected_version` | A new key with stale `expected_version = 1` does not write; version stays 2. A fresh key with `expected_version = 2` applies and bumps version to 3. | Covers WIR patching only, not review decisions (those use a different path). |
| 3 | Machine-readable conflict result | Stale write returns JSON `status = 'conflict'`; `server_version = 2`; `expected_version` is echoed by the function. Row is unchanged. | Conflict is surfaced as data, not silently overwritten. Client handling/UI is untested. |
| 4 | RLS company scoping on write | Contractor from company 2 gets `Not allowed to modify this WIR`; a guest gets the same error. | Uses `app.can_edit_wir`; company/guest denial is proven. |
| 5 | Delta feed isolation | Contractor delta contains its own company WIR and **excludes** another company's WIR; staff delta sees both. | `sync_changes` select policy plus `sync_delta` project filter. Only one project fixture is used. |
| 6 | Cursor is per-profile and monotonic | Cursor advances 50, then a write of 25 still returns 50; another contractor sees **0** rows for the first contractor's cursor. | Single-session sequential calls; concurrent cursor writes not raced. |

Additionally, by inspection of `0012_sync_apply.sql` (not all separately asserted by `t12`):

- Anonymous and inactive accounts are rejected before any write.
- Patch keys are allow-listed; unknown fields raise `Unsupported patch field`.
- The same idempotency key is serialized with `pg_advisory_xact_lock`, and a key from another user
  or another entity is rejected on replay.
- `sync_delta` clamps the page size to 1..1000 and orders by `seq`.

## Remaining unproven — not claimed

| Area | Current state |
|---|---|
| Real device offline | No airplane-mode run, no app restart, no background retry on Android/iOS. |
| Live Supabase | `SupabaseSyncRemote` maps the three RPCs but no deployed-project integration test exists. |
| Realtime | No subscription implemented or tested; current pull is cursor polling only. |
| Conflict screen | The engine persists and lists `needsAttention`; no "Needs attention" screen or resolve flow. |
| Concurrent races | `pg_advisory_xact_lock` + unique index are designed for it, but `t12` is sequential. No two-connection race test. |
| Review-decision conflicts | `apply_wir_patch` covers WIR editable fields; approval/decision versioning is not exercised. |
| Attachments/photos | Storage upload, downsizing and outbox replay for attachments are out of scope of `0012`/`t12`. |
| Latency / queue behaviour | No 3G measurement, no 100-op queue, no backoff/cap/pruning job test. |
| 90-day pruning | Job not implemented or tested. |

## Decision criteria status

| # | Criterion | Status on 2026-12-04 |
|---|---|---|
| 1 | Company isolation | **Partially proven (server).** Cross-company/guest writes and delta reads proven; queued ops and client cache not. |
| 2 | Idempotency | **Partially proven (server).** One-key replay proven; 100-retry and concurrent-race variants not. |
| 3 | Conflict handling | **Server + engine proven.** Conflict result is lossless; the client persists it as terminal `needsAttention`; no resolution screen yet. |
| 4 | Offline completeness | **Not proven.** Requires a real device with a WIR + sand cone + 2 photos. |
| 5 | Latency | **Not measured.** p95 push+pull < 5 s on 3G for a 100-op queue. |
| 6 | Flutter support | **Partially proven.** Drift outbox + sync engine pass 30 CI tests; app-kill/background retry and live Supabase are not proven. |
| 7 | Cost/portability | **Met by design.** No mandatory vendor; standard Postgres/Supabase primitives. |
| 8 | Operations | **Not proven.** Retry/backoff, queue cap, pruning and observability still to build. |

## Alternatives compared

| Criterion | Custom Postgres outbox (accepted) | PowerSync | ElectricSQL |
|---|---|---|---|
| **Company isolation** | RLS applies to every push/pull; write/read isolation proven by `t12` | Sync rules + RLS; must prove company scoping and queued writes | Shapes/permissions; must prove per-company shapes and write path |
| **Conflict hooks** | Custom; `expected_version` + `conflict` result proven server-side | Limited built-in conflict handling; custom hooks needed for decisions | Writes go through your API; conflict logic is yours |
| **Flutter support** | Drift + HTTP/PostgREST, first-party to this codebase; **client not built** | Official Flutter SDK; strong fit | HTTP/JS ecosystem; Flutter integration is more manual |
| **Free tier / cost** | No extra vendor; only Supabase usage | Vendor free/pro tiers and per-user limits; verify current terms | Open-source self-host, but another service to run |
| **Self-hosting** | Standard Postgres + Supabase | Possible; operational overhead | Designed for self-host |
| **Schema fit** | Exact: uses `sync_changes`/`sync_operations`/`sync_cursors` | Needs sync rules and a local schema mapping | Needs shapes and a local schema mapping |
| **Offline writes** | Explicit outbox; easy to audit | Built-in queue | Depends on integration; usually API-mediated |
| **Complexity** | We own the sync engine + tests | Buy/operate a sync service | Buy/operate a sync service |
| **Maturity** | PostgreSQL primitives; client code unproven | Mature hosted product | Evolving; verify current capabilities |

All vendor claims above are **ASSUMPTION — verify against current documentation and pricing before
relying on them**. The comparison is a starting hypothesis, not a benchmark.

## Consequences

**Custom outbox is accepted:**

- Full control over RLS, conflict semantics and audit; no second data store or vendor lock-in.
- The server tables and RPCs are already in place, so the remaining work is the Flutter/Drift client
  plus the open items above — a real Phase 2 cost.
- We must build and test retries/backoff, queue caps, pruning, attachment replay, conflict UI and
  local-schema migration.
- Observability must expose per-item sync status; silent loss is unacceptable.
- Until the open items pass, treat device offline support as **in progress**, not delivered.

**If a vendor is selected later:** keep the same UX contract (visible queue, conflicts, no silent
loss), add a superseding migration ADR, and prove company isolation and conflict handling on the
vendor's sync path before use.

## Evidence

- `supabase/migrations/0006_imports_audit_sync.sql` defines `sync_changes`, `sync_cursors` and
  `sync_operations` (including the unique idempotency key).
- `0007_functions_triggers.sql` writes `sync_changes` from the audit trigger for every business row.
- `0012_sync_apply.sql` defines `apply_wir_patch`, `sync_delta`, `sync_advance_cursor`.
- `supabase/rls_tests/t12_sync_idempotency.sql` proves the server contract; suite result on
  2026-12-04: `RESULT: 12 passed, 0 failed`.
- `apps/app/lib/data/sync/sync_engine.dart`, `supabase_sync_remote.dart` and
  `apps/app/lib/data/local/daos/outbox_dao.dart` implement the client engine.
- `apps/app/test/sync_engine_test.dart`, `outbox_dao_test.dart`, `content_dao_test.dart` and
  `login_screen_test.dart` pass in CI run 47462246067 (2026-12-05): `🎉 30 tests passed`.
- `docs/spikes/phase2-sync.md` records commands, step-by-step results and limitations.
- `docs/spikes/flutter-web-5k.md` / ADR-003 cover the separate Flutter Web question.
- No real-device or live-Supabase client run exists; **no such result is claimed**.

## Revisit trigger

Re-open this ADR if any of the following occurs during the client spike or first field pilot:

- A real-device airplane-mode test loses or duplicates a WIR, sand cone or photo.
- A concurrent two-device replay applies twice despite the unique key/advisory lock.
- Decision/merge conflict rate exceeds **2%** of synced WIRs.
- p95 sync latency exceeds **10 s** on the target 3G profile, or the queue exceeds 1,000 ops.
- Maintenance of the custom engine exceeds roughly one engineer-week per quarter after stabilization.
- PowerSync or ElectricSQL adds first-class Flutter conflict hooks plus documented RLS/company
  isolation at a cost compatible with the free/Pro plan in `docs/COSTS.md`.
- Scale exceeds **500 users** or **10,000 sync operations/day** sustained.
