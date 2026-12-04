## 21. EXECUTION PHASES & GATES

Phase 0: save MASTER_SPEC.md, split spec files, PROJECT_STATE.md, architecture summary, repo scaffold, .env.example, CI, environments.
Phase 1: schema + migrations, RLS, append-only audit, RBAC/activation, seed, RLS tests (incl. performance).
Phase 2: auth, accounts/affiliation/activation, branding + splash + credit, modes + themes, offline DB skeleton, SPIKES (Flutter Web dashboard; sync engine) with ADRs.
Phase 3: projects/roads/basins/stations/typical sections/BOQ, WIR form + segments + lifecycle + chain + overlap + prerequisites + comments + progress views + push notifications.
Phase 4: map + KMZ/KML import/export + stationing reconciliation + offline tile region + initial data importers.
Phase 5: lab tests + sand cone + sieve correction + station sheet.
Phase 6: PDF/WIR template + signatures + QR page + hashing. >>> R1 GATE: full E2E smoke passes, acceptance targets measured <<<
Phase 7: survey files + geometry editor + calculators.
Phase 8: Excel/share/WhatsApp-export ingestion + executive & per-contractor reports + exception view + photo watermark/geofence. >>> R2 GATE <<<
Phase 9: chat + handover + Telegram (flags).
Phase 10: AI copilot + admin approvals (flag, off by default).
Phase 11: performance + security audit + docs + release builds. >>> R3 GATE <<<
After each phase: run tests, Critic review, update PROJECT_STATE.md with evidence, print a 5-line summary (built / how to run / known issues / next).
