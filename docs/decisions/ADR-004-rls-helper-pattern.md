# ADR-004 — RLS helper pattern and security-definer boundaries

- **Status:** Accepted
- **Date:** 2026-12-04
- **Deciders:** Lead Architect, Critic/Security
- **Related:** `docs/MASTER_SPEC.md` §4/§7/§18, `docs/THREAT_MODEL.md`, migrations `0007`–`0009`

## Context

Every table is protected by RLS (default deny). Policies must answer recurring questions: who is the
user, what is their role/company, are they active, do they belong to this project, can they view/edit
this WIR? Expressing those checks inline in every policy duplicates logic and can recurse (a policy
on `profiles` that queries `profiles`). At the same time, RLS must stay fast at 100k+ rows: predicates
must use indexes and must not re-evaluate stable identity lookups per row. Contractors must be isolated
by `company_id`; guests must never see WIR detail; service-role/server work must be explicit.

## Decision

Adopt a small, audited set of **`app.*` security-definer helpers** plus these rules:

1. **Helpers are `security definer` with a pinned search path**:
   `set search_path = public, pg_temp`. This prevents `search_path` hijacking and makes behaviour
   deterministic. Examples: `app.is_super_admin()`, `app.current_role()`,
   `app.current_company_id()`, `app.current_affiliation()`, `app.is_active_user()`,
   `app.has_project(uuid)`, `app.accessible_project_ids()`, `app.can_view_wir(uuid)`,
   `app.can_edit_wir(uuid)`.
2. **Identity comes from the verified JWT, never the request body.** `app.auth_uid()` coalesces
   `auth.uid()` with the local stub `app.uid()` (reads `request.jwt.claims ->> 'sub'`). Role,
   affiliation and company are read from `profiles` and require `is_active` and
   `activation_status='active'`.
3. **Service/server detection is explicit.** `app.is_service()` checks `session_user in
   ('postgres','service_role','supabase_admin')` or JWT `role = 'service_role'`. Service bypass is
   confined to server-side functions; the key is never shipped to the client.
4. **Policies use the stable helper result.** Helpers are `stable`, so Postgres can evaluate them
   once per statement rather than per row. When a policy calls `auth.uid()` directly, write
   `(select auth.uid())` to force an initplan-style single evaluation; never repeat a bare
   `auth.uid()` in a correlated predicate.
5. **Denormalize the tenancy keys used in hot predicates.** `wirs` carries `project_id` and
   `company_id`; `stations` carries both (filled by a trigger from `roads`); `roads`, `sectors`,
   `basins`, `boq_items` carry `company_id` where isolation needs it. Index every column used by an
   RLS predicate (`profiles.company_id`, `wirs.company_id/project_id`, `project_members.profile_id`,
   `stations.project_id`, etc.).
6. **Views are `security_invoker = true`.** Progress views (`v_item_progress`, `v_road_progress`,
   `v_project_progress`, `v_basin_progress`, `v_effective_approved_segments`) must run with the
   caller's RLS, not the view owner's rights.
7. **Internal mutating helpers are not client-callable.** `revoke execute` on `app.next_req_no`,
   `app.validate_segment_tiling`, `app.derive_wir_overall_status`, `app.audit_row`,
   `app.soil_test_calc` from `public`, `anon`, `authenticated`.
8. **Protected fields are guarded by trigger.** `app.profile_guard()` rejects changes to role,
   affiliation, company, activation, active flag, creator and entity unless service/Super Admin.
9. **Default deny everywhere.** RLS is enabled on every public table; `audit_log` has no write
   policy (append-only via the definer trigger), and `req_counters` has no policy (allocation only
   through `app.next_req_no`).

## Consequences

- One identity/membership implementation is reused by policies, triggers and tests; company isolation
  is consistent across `wirs`, segments, comments, lab/field tests and ingestion.
- Helpers are a trusted code path: a mistake can widen access. They must be reviewed like security
  code, kept small, and covered by negative tests (`t01`, `t02`, `t08`).
- `security definer` bypasses RLS inside the helper, so each helper must filter by the authenticated
  user and must never accept an arbitrary user id from the caller.
- Membership changes take effect immediately because helpers read current rows (no stale JWT role).
- Stable helpers and indexed predicates keep RLS fast; the 100k-row test guards regressions.
- Progress views remain correct for contractors because `security_invoker` preserves the caller's
  visibility.
- Adding a table requires: RLS enable, policies, grants, predicate indexes, and a negative test.

## Alternatives considered

| Alternative | Why rejected |
|---|---|
| Put role/company in JWT claims only | Claims go stale after suspension/role change and require re-issue; server must re-validate. |
| Inline `auth.uid()` and subqueries in every policy | Repetition, recursion on `profiles`, per-row evaluation, harder review. |
| A materialized membership/role table | Faster reads but stale and another sync problem; not worth it at this scale. |
| `security definer` views instead of helpers | Wider bypass surface; harder to audit; `security_invoker` is safer for progress. |
| Application-layer filtering only | Fails the "never client-only" rule and the IDOR/company-isolation tests. |

## Evidence

- `0007_functions_triggers.sql` defines the helpers, lifecycle triggers, overlap/prerequisite logic,
  segment tiling, progress derivation and audit/sync feed.
- `0008_rls_policies.sql` enables RLS on all tables, defines policies, revokes financial column
  access, and revokes execute on internal helpers.
- `0009_progress_views.sql` creates `security_invoker` views and grants select to `authenticated`.
- Passing tests: `t01_tenancy_rls`, `t02_company_isolation`, `t07_audit_immutability`,
  `t08_guest_activation`; `t09_performance` recorded ~61 ms for a 100k-row RLS count and ~78 ms for
  an indexed range (limits 1,500 ms / 200 ms) in `PROJECT_STATE.md`.
- **ASSUMPTION:** future tables follow rule 5 (denormalized `project_id`/`company_id`) so policies do
  not need deep joins; if a table cannot, add a tested helper rather than an inline recursive policy.
