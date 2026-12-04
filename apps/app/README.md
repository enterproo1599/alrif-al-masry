# Al-Rif Al-Masry — Flutter app

Field QC, WIR inspection, survey and progress client for Android, iOS and Web.

## Run

```bash
cd apps/app
flutter pub get
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

Without `SUPABASE_URL`/`SUPABASE_ANON_KEY` the app starts in a clearly-labelled
configuration-error state; it never invents a session or demo user.

## Test

```bash
flutter analyze
flutter test
flutter build web --release
```

Database evidence lives at the repository root: `./supabase/rls_tests/run.sh`.

## Architecture

- `lib/core` — config, auth repository/controller, shared account model.
- `lib/ui` — theme, branding, auth and reusable UI.
- `lib/features` — admin, dashboard and future WIR/lab/report modules.
- `lib/data/local` — Drift offline cache and outbox.
- `lib/data/sync` — idempotent push/pull using server RPCs.
- `packages/shared` — pure Dart stationing, Arabic and outbox policy.

Fixed credit strings are in `lib/ui/branding` and must not be removed.
