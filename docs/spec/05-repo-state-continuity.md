## 5. REPO & STATE CONTINUITY

Monorepo: /apps/app (Flutter) [+ /apps/web only if the spike requires it], /supabase (migrations, seed, edge functions, RLS tests), /packages/shared (station utils, constants, parsers, Arabic normalization), /docs (MASTER_SPEC.md, spec/, decisions/, COSTS.md, PRIVACY.md, THREAT_MODEL.md, ADMIN_GUIDE), PROJECT_STATE.md, .env.example.

PROJECT_STATE.md (under 300 lines; details go in /docs): [COMPLETED_MODULES] (with test evidence), [ACTIVE_TASK], [SCHEMA_DEFINITIONS] (pointer to migrations), [API_ENDPOINTS], [ASSUMPTIONS], [KNOWN_ISSUES], [PENDING_TASKS], [RECOVERY_INSTRUCTIONS] (exact commands + next step). Update after every module and BEFORE context/token limits. If near the limit: stop, update, print "RESUME FROM HERE".
