# Next Steps - When You Have x64 Flutter Access

## ✅ Already Complete (Ready to Build)

### Database & Backend (100%)
- ✅ 12/12 RLS tests passing
- ✅ 12 migrations applied (0001-0012)
- ✅ Phase 2 migrations: 0011 (auth/activation), 0012 (sync)
- ✅ Server sync contract proven (t12 PASS)

### Shared Dart Package (100%)
- ✅ 36/36 tests PASS on native arm64 Dart 3.5.4
- ✅ Stationing, Arabic normalization, Outbox policy
- ✅ Zero analyze issues on pure-Dart code

### Phase 2 App Scaffold (~70%)
| Component | Status |
|-----------|--------|
| App shell (`app.dart`, `main.dart`) | ✅ Done |
| Auth screens (Login/SignUp/Pending/GuestGate) | ✅ Done |
| Branding (Splash, About, Credit) | ✅ Done |
| Themes (Day/Night/Sunlight) + Modes | ✅ Done |
| Settings (AppSettings) | ✅ Done |
| Admin Users Screen + RPCs | ✅ Done |
| Drift DAOs (content_dao, outbox_dao) | ✅ Done |
| Drift Schema (tables.dart) | ✅ Done |
| CI/CD (`.github/workflows/ci.yml`) | ✅ Ready for x64 |

### Web Build Ready
- ✅ `web/index.html` with RTL Arabic support
- ✅ `web/manifest.json` (PWA)
- ✅ `web/flutter_bootstrap.js` (loader)
- ✅ `web/icons/` (SVG icons)
- ✅ `build_web.sh` build script

---

## 🚀 When You Get x64 Access (CI, Gitpod, x64 Machine)

### 1. Quick Test (5 minutes)
```bash
cd /root/workspace/apps/app
flutter pub get
flutter build web --release --web-renderer canvaskit
```

### 2. Full Build & Test (15 minutes)
```bash
cd /root/workspace
./build_web.sh
```

### 3. CI Pipeline (Automatic)
```bash
git push origin main
# GitHub Actions runs on x64 runners automatically
```

---

## 📋 After Flutter Web Build Passes

### 1. Verify Flutter Web Spike (ADR-003)
Open `build/web/` and verify:
- [ ] 5,000-row table renders < 2.5s (cold)
- [ ] Scroll: ≤5% dropped frames, no frame >100ms
- [ ] Filter/sort < 1s
- [ ] Print preview works with Arabic RTL
- [ ] Memory < 1GB after 15 min

### 4. Update ADR-003
```markdown
# ADR-003 Status: Accepted (or Failed)
- Date: 2026-XX-XX
- Evidence: [link to CI run / local measurements]
```

### 5. Generate Drift Code
```bash
cd apps/app
dart run build_runner build --delete-conflicting-outputs
```

### 5. Run Full Test Suite
```bash
flutter test
flutter analyze
```

### 6. Build Mobile
```bash
flutter build apk --release      # Android
flutter build ios --release       # iOS (needs macOS)
```

---

## 📁 Key Files for Reference

| File | Purpose |
|------|---------|
| `PROJECT_STATE.md` | Complete project status |
| `.github/workflows/ci.yml` | CI for x64 runners |
| `docs/decisions/ADR-003.md` | Flutter Web decision |
| `apps/app/web/` | Flutter Web assets |
| `build_web.sh` | Local build script |
| `supabase/rls_tests/run.sh` | DB tests |

---

## 🔑 Key Commands Reference

```bash
# Start PostgreSQL
su postgres -c '/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/16/main -l /tmp/opencode/pg.log -o "-c config_file=/etc/postgresql/16/main/postgresql.conf -c ssl=off" start'

# Run DB tests
cd /root/workspace && ./supabase/rls_tests/reset.sh && ./supabase/rls_tests/load_perf.sh && ./supabase/rls_tests/run.sh

# Run Dart tests
export PATH="/opt/dart-sdk-arm64/bin:$PATH"
cd /root/workspace/packages/shared && dart test/run_all.dart

# Flutter web build (needs x64)
cd /root/workspace/apps/app && flutter build web --release

# Drift codegen (needs Flutter SDK)
cd apps/app && dart run build_runner build --delete-conflicting-outputs
```

---

## 📞 Next Human Action Required

**You only need to do ONE thing:**
1. Get x64 Flutter access (GitHub Actions, Gitpod, or x64 machine)
2. Run the build
3. Report results

Everything else is **ready and waiting**.