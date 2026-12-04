## 1. SCOPE, SCALE & SUCCESS CRITERIA

Assumed scale (DEFAULT – adjust via ADR): up to 200 users, 10 contractor companies, 150 WIRs/day, 20,000 stations per project, 5 years of data.

Out of scope (do NOT build): invoicing/payment certificates (IPC), BIM/3D, cut/fill from cross-sections (only an approximate calculator), full CAD editing, direct WhatsApp Business API, ERP integrations, Bluetooth link to GNSS receivers (file-based import only).

Measurable acceptance targets:
- Easy mode: create and submit a standard WIR in under 60 seconds and 3 screens or fewer.
- Cold start under 3 s (after splash) on a 3 GB RAM Android; 60 fps scrolling on 5,000-row lists.
- Map stays smooth with 10,000 visible vertices.
- Offline: a full WIR + sand-cone + photos cycle works with airplane mode and syncs without loss.
- Zero cross-company data leaks in automated RLS tests.
