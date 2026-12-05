# Build Summary — الريف المصرى Platform

## Objective
Offline-first Field QC, WIR inspection, survey and progress platform for Egyptian
rural-road projects: Flutter app + Supabase (Postgres/PostGIS, Auth, RLS,
Realtime, Storage, Edge Functions), Arabic RTL by default, server-authoritative
business rules and Arabic PDF/QR verification.

## Stack
- **App:** Flutter (Dart 3.5+), Drift offline SQLite cache + durable outbox,
  Supabase Flutter client, RTL Arabic UI with day/night/sunlight themes.
- **Backend:** Supabase Postgres 16 + PostGIS, RLS, SECURITY DEFINER RPCs,
  audit log, delta-sync (`sync_changes`/`sync_cursors`), Edge Functions (later).
- **Monorepo:** `apps/app`, `packages/shared` (stationing/Arabic/outbox),
  `supabase/` (migrations, seed, RLS harness), `docs/` (spec, ADRs, spikes).

## Completed
- **Phase 0:** spec saved verbatim and split into `docs/spec/00…23`; repo
  scaffold; CI workflow with PostGIS service.
- **Phase 1:** migrations `0001–0009` + seed; RLS/tenancy, WIR lifecycle,
  segment tiling/overlap/prerequisites, progress views, append-only audit,
  sand-cone/ASTM D4718, 100k-row RLS perf. Harness: **12 passed, 0 failed**.
- **Phase 2 backend:** `0011_auth_profiles_admin.sql` (profiles, activation,
  admin RPCs) and `0012_sync_apply.sql` (`apply_wir_patch` idempotency,
  optimistic versioning, delta reads); t11/t12 PASS.
- **Phase 2 shared package:** stationing, Arabic text/digits, outbox policy and
  sync classification. `dart test/run_all.dart` → **36 passed, 0 failed**.
- **Phase 2 Flutter app:** app shell (bootstrap, session routing, RTL, themes,
  modes, text scale, about, admin entry), auth (login, guest gate, sign-up,
  pending), admin account management, branding/splash/credit, 8-table Drift
  schema, `ContentDao` + `OutboxDao` implementing `OutboxStore`,
  platform-conditional DB connection (native SQLite / web Drift).
- **CI (run 47463220146) — fully green:** Database Tests ✅, Dart Shared ✅,
  Flutter Analyze ✅, **30 Flutter tests ✅** (sync engine 9, outbox DAO 7,
  content DAO 7, auth UI 7), Flutter web release build ✅. CI generates Drift
  code with `build_runner` before analyze.
- **CI runs 47467317384+** (Phase 3 Slice 2+3): Flutter job stuck/slow on analyze;
  runners timing out. Local analysis passes (`dart format` clean).

## Active
- **Phase 3 Slice 1 complete** (project/road/WIR browser with live counts, 7 widget tests).
- **Phase 3 Slice 2-3 pushed**: WIR draft form (layer/typical-section selection), Segment editor (A/B/C/D codes, tiling validation, overall status auto-derivation).
- Phase 3 Slice 4 next: Comments/attachments + progress views.
- Flutter Web 5k spike hardware-blocked (`docs/spikes/flutter-web-5k.md` = **UNRUN**).

## Pending
1. Phase 3 Slice 4: Comments/attachments hooks; progress views from cached data.
2. Phase 3 Slice 5: Submit action (DRAFT → SUBMITTED) + outbox `create_wir` / `decide_wir` ops.
3. Phase 3 Slice 6: Overlap/prerequisite validation in UI; resubmission chain UI.
4. In-app "Needs attention" sync screen wired to `OutboxDao`.
5. Realtime + live-Supabase integration test for `SupabaseSyncRemote`.
6. Flutter Web 5k spike on real hardware; update ADR-003.
7. Phases 4→11; gates R1/R2/R3 with recorded evidence. R1 targets Arabic PDF +
   QR verification and offline sync.

## Evidence commands
```bash
# DB (local PostgreSQL 16 + PostGIS)
./supabase/rls_tests/reset.sh && ./supabase/rls_tests/load_perf.sh && ./supabase/rls_tests/run.sh

# Shared Dart package (native arm64 Dart 3.5.4)
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd packages/shared && dart test/run_all.dart

# Flutter (CI only; no local arm64 Flutter SDK)
cd apps/app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build web --release
```
