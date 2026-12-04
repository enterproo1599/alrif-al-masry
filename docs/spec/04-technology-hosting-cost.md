## 4. TECHNOLOGY, HOSTING & COST

- Single UI codebase: Flutter for Android, iOS and the staff web dashboard (Flutter Web). Dart, null-safety, Riverpod, Drift (SQLite), MapLibre/flutter_map, isolates for heavy parsing.
- Phase 2 spike (ADR required): (a) render a 5,000-row table, a map, and PDF/print preview in Flutter Web; if inadequate, you may build ONLY the staff dashboard in Next.js (TypeScript, RTL) using the same backend. (b) Compare PowerSync (Supabase-compatible) vs a custom outbox/delta-sync engine for offline sync on: company isolation rules, conflict hooks, free-tier limits, self-hosting, Flutter support. Pick one and document why.
- Public QR verification page: server-rendered lightweight HTML from an Edge Function (no Flutter, no app required, loads fast on any phone, RTL, no tracking).
- Backend: Supabase (Postgres + PostGIS, Auth, RLS, Realtime, Storage, Edge Functions). Business rules enforced in DB (constraints, triggers, RLS) and Edge Functions — never client-only. Use custom JWT claims (company_id, role) and SECURITY DEFINER helper functions with (select auth.uid()) patterns; index every column used in RLS predicates; test RLS performance on 100k rows.
- PDF: server-side with correct Arabic shaping/bidi (embed Cairo or Noto Naskh Arabic). Excel exports: RTL sheets.
- Push: FCM. Monitoring: Sentry (PII scrubbed).
- Environments: local (Supabase CLI), staging, production; migrations promoted in order; seed only in local/staging.
- Backups: scheduled pg_dump (daily) + storage manifest to an external encrypted location, with a documented and TESTED restore. Free-tier plans may lack point-in-time recovery and may pause inactive projects — document in docs/COSTS.md with retention policy, photo compression, tile-cache caps, and an Admin storage-usage screen. Keep standard Postgres so the system is portable (self-hosting guide in docs).
- CI: lint, type-check, unit tests, migration check, RLS tests on every change.
