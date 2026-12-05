# Spike — Phase 2 sync contract

- **Date:** 2026-12-05 (server evidence 2026-12-04)
- **Status:** Server side **PASS** (`t12`); client engine **unit-tested** (30 Flutter tests);
  real-device/airplane mode, Realtime and a conflict screen remain **UNRUN**
- **Scope:** `0012_sync_apply.sql` + `t12_sync_idempotency.sql`; Flutter `SyncEngine`,
  `SupabaseSyncRemote`, Drift `OutboxDao`/`ContentDao`
- **Decision:** ADR-002 accepted for the custom outbox (server contract + client engine)

This log records what actually ran. The server section is the local PostgreSQL RLS suite. The
client section is `flutter test` in CI against real in-memory SQLite. It does **not** claim a real
device, airplane mode, Realtime, or a finished conflict screen.

## Commands

Run from the repository root (`/root/workspace`):

```bash
cd /root/workspace
./supabase/rls_tests/reset.sh
./supabase/rls_tests/load_perf.sh
./supabase/rls_tests/run.sh
```

To run only the sync test against the already-loaded test database:

```bash
PGPASSWORD=auth psql -h 127.0.0.1 -p 5432 -U authenticated -d alrif_test \
  -v ON_ERROR_STOP=1 -q -tA -f supabase/rls_tests/t12_sync_idempotency.sql
```

`run.sh` executes each `t*.sql` as the non-owner `authenticated` role with `ON_ERROR_STOP=1` and
rolls the transaction back at the end of each file.

## Result

```text
PASS t01_tenancy_rls.sql
PASS t02_company_isolation.sql
PASS t03_rbac_lifecycle.sql
PASS t04_segment_tiling.sql
PASS t05_overlap_prerequisite.sql
PASS t06_progress.sql
PASS t07_audit_immutability.sql
PASS t08_guest_activation.sql
PASS t09_performance.sql
PASS t10_lab_calculations.sql
PASS t11_auth_activation.sql
PASS t12_sync_idempotency.sql
----------------------------------------
RESULT: 12 passed, 0 failed
```

PostgreSQL 16.15 + PostGIS local. The `RESULT` line is the aggregate pass count for the suite (one
PASS per test file), not the number of assertions inside `t12`.

## What `t12` proves, step by step

Fixture: contractor 1 owns draft WIR `80000000-…-0001` at version 1; contractor 2 is a different
company; a guest is read-only; project `10000000-…-0001` holds WIRs from both companies.

1. **Baseline** — WIR starts at `version = 1`.
2. **First patch applies** — `apply_wir_patch('dev1_wir1_00000001', wir, 1, patch)` returns
   `status = 'applied'`; WIR version becomes 2; `inspection_description` is persisted.
3. **Replay is idempotent** — the same key and payload return `server_version = '2'`, the WIR stays
   at version 2, and `sync_operations` has exactly one row for that key. A retried outbox item does
   not write twice or bump the version.
4. **Stale write conflicts** — a new key with `expected_version = 1` returns `status = 'conflict'`
   and `server_version = '2'`, and the stored description is unchanged. A newer server version is
   never silently overwritten.
5. **Recovery after refresh** — a new key with the current `expected_version = 2` applies and WIR
   version becomes 3. The client can re-read the server version and retry as a new operation.
6. **Company scoping on write** — contractor 2 patching the same WIR raises
   `Not allowed to modify this WIR`. A guest gets the same denial.
7. **Delta feed scoping** — contractor 1's `sync_delta` contains its own company's WIR and returns
   zero rows for another company's WIR; staff sees both. The select policy on `sync_changes` is
   therefore applying company scope.
8. **Cursor semantics** — advancing contractor 1's cursor to 50 returns 50; writing 25 returns 50
   (never moves backwards); contractor 2 sees zero cursor rows for contractor 1 (per-profile
   isolation).

By inspection of `0012_sync_apply.sql`, beyond the assertions above:

- Unauthenticated/inactive users are rejected at the top of `apply_wir_patch`.
- Keys must be 8..128 characters; `expected_version` must be ≥ 1; the patch must be a JSON object.
- Only the allow-listed WIR fields may be patched; anything else raises `Unsupported patch field`.
- `pg_advisory_xact_lock(hashtextextended(key, 0))` serializes the same key, with the
  `sync_operations.idempotency_key` unique constraint as the final guard.
- A key replayed by another user, or for another entity, is rejected.
- `sync_delta` orders by `seq` and clamps `p_limit` to 1..1000.

## Client engine evidence (2026-12-05)

CI run **47462246067** (`.github/workflows/ci.yml`, Flutter job) ran
`dart run build_runner build --delete-conflicting-outputs`, `flutter analyze`, and `flutter test`:

```text
apps/app/test/sync_engine_test.dart     9 tests  ✅
apps/app/test/outbox_dao_test.dart      7 tests  ✅
apps/app/test/content_dao_test.dart     7 tests  ✅
apps/app/test/login_screen_test.dart     7 tests  ✅
🎉 30 tests passed.
```

What the client tests prove (all against a real in-memory SQLite database through Drift):

| # | Guarantee | Test |
|---|---|---|
| 1 | A queued `patch_wir` is sent with the same idempotency key and the caller's `base_version`, and an `applied` result stores the server version | `drain sends a WIR patch…` |
| 2 | A transport error persists `pending` + attempts/backoff and the item is not due until the delay elapses | `a transport failure is retried with backoff…` |
| 3 | A server `conflict` becomes `needsAttention`, is excluded from `due()` and appears in `listNeedsAttention()` | `a server conflict becomes needsAttention…` |
| 4 | Retries stop at `maxAttempts` and are classified as a conflict, not an endless retry | `retries stop after maxAttempts…` |
| 5 | An unsupported outbox operation fails locally without calling the server | `an unsupported operation fails locally…` |
| 6 | Delta pages apply in `seq` order before the cursor advances | `pull applies every delta in order…` |
| 7 | A failing applier leaves the cursor untouched so the page replays safely | `a failing applier leaves the cursor untouched…` |
| 8 | An empty page never moves the cursor | `pull with an empty page…` |
| 9 | The patch builder rejects empty/unsupported fields and bad versions before queueing | `buildWirPatchEntry rejects…` |
| 10 | The DAO persists the policy result verbatim and never double-counts attempts | `outbox_dao_test.dart` |

`SupabaseSyncRemote` maps the same calls to the RPCs proven by `t12`
(`apply_wir_patch`, `sync_delta`, `sync_advance_cursor`). It is compiled and analyzed in CI but has
**not** been exercised against a live Supabase project.

## Limitations — not proven here

| Area | Why it is not covered |
|---|---|
| Concurrency | `t12` is a single session calling functions sequentially. The advisory lock and unique index are designed for races, but no two-connection simultaneous replay is exercised. |
| Real offline | No Android/iOS device, no airplane mode, no app kill/restart, no background retry. |
| Live Supabase | `SupabaseSyncRemote` has no integration test against a deployed project; only the wire mapping is compiled. |
| Realtime | No subscription; only cursor-based pull is tested. |
| Conflict screen | The engine persists `needsAttention` and lists it; no in-app resolution screen yet. |
| Review decisions | `apply_wir_patch` covers WIR editable fields; approval/decision versioning is not tested. |
| Attachments | Photo capture/upload/replay is not part of `0012` or `t12`. |
| Latency and queue | No 3G profile, no 100-op queue measured, no queue cap. Backoff logic is unit-tested only. |
| Pruning | The planned 90-day `sync_changes` pruning job is not implemented or tested. |
| Scale | One project fixture; no large-delta pagination or cursor-gap test. |
| Test count semantics | `RESULT: 12 passed` counts files; `t12` itself contains 27 `tests.*` assertion calls. |

## Next evidence needed

1. A two-connection replay test for the same key, plus a stale-version race.
2. A real-device airplane-mode run: WIR draft + sand cone + 2 photos, then reconnect.
3. Conflict screen path from a `needsAttention` row to user-visible recovery.
4. Realtime wake-up scoped to the user's projects.
5. p95 push+pull on a throttled 3G profile for a 100-op queue.
6. A live-Supabase integration test of `SupabaseSyncRemote`.

Update ADR-002 and `PROJECT_STATE.md` only when those produce recorded results.
