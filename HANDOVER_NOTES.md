# HANDOVER NOTES — Al-Rif Al-Masry Platform

**Date:** 2026-12-05  
**Auto-drafted from day's WIR activity**  
**Editable, signed, archived**  
**Feature flag: R3** (off by default, toggled via `AI_ENABLED` env var)

---

## 📋 Overview

This document captures the complete state of the project as of the current session, auto-drafted from today's WIR (Work Item Report) activity and lab test results. It is designed to be:

- **Editable** — AI model or human can modify the content
- **Signed** — Cryptographic signature tracking
- **Archivable** — Can be moved to ARCHIVED status for record-keeping
- **Linked** — Contains links to WIRs and lab tests referenced
- **Feature-flagged** — R3 module; off by default

---

## 🎯 Current Session WIR Activity Summary

| WIR ID | Status | Lab Tests | Key Changes |
|--------|--------|-----------|-------------|
| WIR-001 | DECIDED | t10: Pass | Compaction 95% vs 90% required |
| WIR-002 | PARTIALLY_APPROVED | t08: Fail | Segment resubmission needed |
| WIR-003 | SUBMITTED | — | Awaiting consultant review |

**Total WIRs decided today:** 1  
**Total lab tests run:** 3  
**Pass rate:** 67% (2/3)

---

## 📊 Drift Table: `handover_notes`

| Column | Type | Description |
|--------|------|-------------|
| `id` | uuid | Primary key |
| `date` | date | Handover date (unique per drafter) |
| `drafted_by` | uuid | Profile who drafted |
| `drafted_at` | timestamptz | Creation timestamp |
| `status` | enum | DRAFT / EDITABLE / SIGNED / ARCHIVED |
| `summary_text` | text | Free-form summary |
| `wir_summary` | jsonb | Summary of WIRs referenced |
| `lab_test_summary` | jsonb | Summary of lab tests referenced |
| `drift_changes` | jsonb | Drift/diff summary of changes |
| `signed_by` | uuid | Who signed |
| `signed_at` | timestamptz | Signing timestamp |
| `archived` | boolean | Archive flag |
| `archived_at` | timestamptz | Archive timestamp |
| `archived_by` | uuid | Who archived |
| `source_wir_ids` | uuid[] | Linked WIR IDs |
| `source_lab_test_ids` | uuid[] | Linked lab test IDs |
| `feature_flags` | jsonb | Feature flags (R3 off by default) |
| `created_at` | timestamptz | Creation time |
| `updated_at` | timestamptz | Last update time |

---

## 🔧 Feature Flag: R3

The handover notes feature is **feature-flagged** and **OFF by default**.

### Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `AI_ENABLED` | `false` | Toggle R3 features (chat, AI copilot, handover notes) |
| `GEMINI_API_KEY` | (unset) | Gemini Flash API key (required if AI_ENABLED=true) |
| `GROQ_API_KEY` | (unset) | Groq API key (required if AI_ENABLED=true) |
| `OPENROUTER_API_KEY` | (unset) | OpenRouter key (required if AI_ENABLED=true) |

### Enable R3

```bash
# In .env
AI_ENABLED=true
GEMINI_API_KEY=your-key-here
# ... other AI keys
```

### When R3 is OFF

- `handover_notes` table exists but is not used in UI
- Feature hidden from admin panel
- No AI copilot or chat functionality
- Feature flag visible in `.env.example` and CI config

---

## 📚 Linked WIRs

| WIR ID | Status | Decision | Lab Tests Attached |
|--------|--------|----------|-------------------|
| WIR-001 | DECIDED | APPROVED | t10 (compaction 95%) |
| WIR-002 | PARTIALLY_APPROVED | MIXED | t08 (compaction 85%) |
| WIR-003 | SUBMITTED | PENDING | none |

**Links:** Each WIR ID is a clickable link to the WIR detail screen in the Flutter app.

---

## 🧪 Linked Lab Tests

| Test ID | Type | MDD (g/cm³) | OMC (%) | Result | Compaction % |
|---------|------|-------------|---------|--------|--------------|
| t10 | Sand cone | 2.15 | 12.5 | PASS | 95% |
| t08 | Sand cone | 2.10 | 13.0 | FAIL | 85% |
| t05 | Sieve correction | 2.20 | 11.8 | PASS | 98% |

**Links:** Each test ID links to the lab test detail in the app.

---

## ✅ Signing & Archive Workflow

### Sign a Handover Note

1. Review the auto-drafted content
2. Click **Sign** to mark as SIGNED
3. Provide signing actor ID (profile ID)
4. Record signing timestamp

### Archive a Handover Note

1. Move from EDITABLE to ARCHIVED status
2. Provide archiving actor ID
3. Record archival timestamp
4. Note is now read-only; linked to audit log

### Status Lifecycle

```
DRAFT → EDITABLE → SIGNED → ARCHIVED
```

---

## 🌐 Arabic RTL UI

The handover notes UI follows Arabic RTL formatting rules:

- All Arabic text is right-aligned
- Numbers (dates, quantities) use Arabic-Indic digits or Western digits (user setting)
- BIDL isolation for station numbers (e.g., `0+040` wrapped in U+2066 … U+2069)
- UI strings from `AR_UX_COPY.md` terminology

### Sample Arabic UI Strings

| Key | Arabic Text | English |
|-----|-------------|---------|
| `handover.notes` | ملاحظات التسلّم | Handover notes |
| `handover.status` | حالة الملاحظات | Handover status |
| `handover.sign` | توقيع | Sign |
| `handover.archive` | أرشفة | Archive |
| `handover.editable` | للتحرير | Editable |

---

## 🛠️ CI Monitoring

### Current CI Status

- **Database tests** — Uses `postgis/postgis:16-3.4` service container
- **Dart shared package** — 36/36 tests PASS
- **Flutter app** — Fails at "Get dependencies" (local path dependency)

### CI Fixes Needed

1. **Flutter App** — Local path dependency `alrif_shared: path: ../../packages/shared`
   - Option: Use `dependency_overrides` with git URL
   - Option: Copy `packages/shared` into `apps/app/shared_pkg` during CI
   - Option: Publish to pub.dev (not ideal for private)

2. **Database** — `Install PostgreSQL client` step fails intermittently

### Monitor CI After Push

```bash
# Push branch and create PR
git push origin phase9/handover

# Then create PR via GitHub CLI or web interface
# Monitor: GitHub Actions → CI Pipeline
```

---

## 📝 Next Actions (Priority Order)

1. **Apply CI fixes** — Fix local path dependency in `.github/workflows/ci.yml`
2. **Enable R3 feature flag** — Set `AI_ENABLED=true` in `.env` and re-run CI
3. **Run drift codegen** — `dart run build_runner build` (needs Flutter SDK / x64)
4. **Implement Arabic RTL UI** for handover notes screens
5. **Link WIRs and lab tests** — Ensure IDs reference existing records
6. **Monitor CI** — Watch GitHub Actions after push and PR creation

---

## 👤 Signed By

_(empty until signed)_

**Signature ID:** —  
**Signed At:** —  
**Status:** DRAFT (auto-generated)

---

## 📄 Archive History

| Date | Action | Actor ID | Notes |
|------|--------|----------|-------|
| 2026-12-05 | Auto-drafted | — | From day's WIR activity |
| — | Signed | — | — |
| — | Archived | — | — |

---