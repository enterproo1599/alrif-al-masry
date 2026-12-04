# ADR-003 — Flutter Web staff dashboard

- **Status:** **Proposed** (not Accepted) — no build or spike has run. Stays Proposed until measured evidence exists on a mid-range laptop.
- **Date:** 2026-12-04
- **Deciders:** Lead Architect, UI/UX, Critic/Security
- **Related:** `docs/MASTER_SPEC.md` §4, `docs/spec/04-technology-hosting-cost.md`, ADR-001,
  `docs/spikes/flutter-web-5k.md`

## Current blockers (as of 2026-12-04)

1. **No arm64 Flutter SDK exists** — Official Linux Flutter releases are x64 only. The build host is aarch64; the downloaded x64 SDK cannot execute natively.
2. **qemu-user workaround is unvalidated** — No build, no benchmark, no measurement has completed under qemu-user.
3. **Spike protocol is complete and ready to run** — `docs/spikes/flutter-web-5k.md` contains the full fixed protocol (5,000-row WIR table, cold/warm load, scroll, filter/sort, memory, print preview, map, Arabic/RTL, bundle, accessibility, deploy, security). All fields remain **UNRUN**.
4. **Decision criteria**:
   - If Flutter Web passes all blocking thresholds on a recorded **x64 mid-range laptop** → **Accepted for Flutter Web** (staff dashboard).
   - If any blocking criterion fails → **Fallback to `apps/web` (Next.js/TypeScript, RTL)** for the dashboard only; mobile stays Flutter; no backend changes.
5. **No benchmark has run** — Every field in `flutter-web-5k.md` is UNRUN. No frame rate, load time, or memory figure exists.
6. **Fallback plan is documented and ready** — Next.js/TypeScript RTL dashboard against the same Supabase/PostgREST API contract; OpenAPI/type-generation step identified; no database changes required.

## Context

The product needs a staff web dashboard alongside Android/iOS: project/road lists, WIR review,
progress, reports, users, audit, branding and storage. The default plan is one Flutter codebase
(Android, iOS, Flutter Web). The spec explicitly requires a Phase 2 spike and an ADR before accepting
Flutter Web; if it is inadequate, **only the staff dashboard** may be built in Next.js/TypeScript
(RTL) against the same Supabase backend.

As of 2026-12-04 no Flutter Web app exists, no benchmark has run and no number in this ADR is a
measurement. The previous blocker (Flutter not installed) is now a platform blocker:

- The build host is **aarch64** (`uname -m` → `aarch64`).
- The downloaded Flutter SDK is the **x64** Linux bundle, which cannot execute natively on aarch64.
- A **qemu-user** workaround is under test; it is not yet validated and has produced no build or
  benchmark result.
- Therefore the status remains **Proposed**. Do not cite a pass, a frame rate, a load time or a
  memory figure until `docs/spikes/flutter-web-5k.md` contains measured values.

## Decision / proposal

**Propose Flutter Web for the staff dashboard, conditional on passing the spike below.** If any
blocking criterion fails, add `apps/web` (Next.js + TypeScript, RTL) for the dashboard only; do not
fork the mobile app and do not change the database contract.

## Benchmark design — 5,000-row WIR/station table

Full protocol, data shape and evidence capture: `docs/spikes/flutter-web-5k.md`. The design is fixed
now so the eventual run is comparable and cannot drift into a smaller/easier demo.

### Workload

- **5,000 WIR rows** (not stations substituted for WIRs) in one project, released as a Flutter Web
  build (`flutter build web --release`).
- Row fields mirror the review list: `wir_no`, station string (`0+040`), road, company, inspection
  type, status/approval code, submitted date, days overdue, photo count.
- Mixed realistic values: Arabic descriptions, RTL layout, status distribution across
  draft/submitted/approved/rejected, and enough long text to force wrapping.
- The table is virtualized/paginated only as the app would ship; the benchmark must not quietly load
  fewer than 5,000 rows in the DOM/CanvasKit scene.
- Filter/sort is applied to the full 5,000-row dataset, then the result is rendered.

### Measurement runs

1. **Cold load:** fresh browser profile/cache disabled, authenticated dashboard route, time until the
   first 5,000-row table frame is visible.
2. **Warm load:** repeat with assets cached; report separately.
3. **Scroll:** scripted continuous scroll top→bottom→top for 30 s; capture frame timings and long
   tasks. Report dropped-frame percentage and worst frame, not just an average.
4. **Filter/sort:** apply one status filter and one date sort; time until the updated table is
   visible.
5. **Memory:** load 5,000 rows, open the map, wait 15 min, scroll, then read browser memory.
6. **Print preview:** open a generated WIR PDF and the browser print preview; verify A4, embedded
   Arabic font and no clipped RTL.

### Acceptance thresholds

| Area | Criterion | Threshold |
|---|---|---|
| Initial render (blocking) | 5,000-row table visible on a mid-range laptop | **≤ 2.5 s** cold load |
| Scroll (blocking) | Continuous 30 s scroll of 5,000 rows | No long freeze; report dropped-frame %. Pass = **≤ 5% dropped frames** and **no frame > 100 ms** |
| Filter/sort | Full-dataset filter then sort | **< 1 s** to updated table |
| Memory | 5,000 rows + map open, 15 min | **< 1 GB** browser memory; no crash |
| Print preview (blocking) | WIR PDF + print preview | Opens **< 2 s**; A4; embedded Arabic font; no clipped RTL |
| Map | Roads/stations with 10,000 visible vertices | Pan/zoom interactive; no main-thread jank |
| Arabic/RTL | Full mirroring, BIDI station strings ("0+040") | Visual fixture passes; no reversed numbers |
| Bundle | Release web build | **DEFAULT** < 15 MB compressed initial payload; lazy-load heavy screens |
| Accessibility | Keyboard, focus, zoom, contrast | Usable at 200% zoom; core actions keyboard-reachable |
| Deploy | Static hosting + HTTPS + SPA routing | Reproducible build artifact and rollback |
| Security | No service key in the bundle; tokens handled safely | Bundle scan clean; sign-out clears state |

"Mid-range laptop" must be recorded with CPU, RAM, OS, browser version and Flutter/Chrome versions in
the spike log. A run on the build server (if qemu works) is **not** a mid-range laptop and cannot
satisfy the initial-render threshold by itself.

## Consequences

**If Flutter Web passes:**

- One UI codebase, one design system, shared models/validation with mobile; lower long-term cost.
- Staff can reuse the same RTL/Arabic components; no duplicate permission logic in a second language.
- Risks: large CanvasKit/bundle, weaker text selection/accessibility than DOM, print/PDF quirks,
  browser memory on huge tables; mitigations are lazy loading, pagination and virtualized lists.
- Web is an authenticated dashboard, so SEO is irrelevant; public QR verification remains a separate
  lightweight server-rendered page and is **not** built in Flutter.

**If Flutter Web fails:**

- Add `apps/web` (Next.js/TypeScript, RTL) for staff only; mobile stays Flutter.
- Duplicate view models/validation must be avoided by keeping business rules in Postgres/Edge
  Functions and sharing only the API contract; a small OpenAPI/type-generation step may be added.
- Two UI toolchains increase CI, design and hiring cost; the benefit must be a materially better
  table/print/accessibility experience.

## Alternatives considered

| Alternative | Assessment |
|---|---|
| **Flutter Web (proposed)** | Best code reuse and RTL consistency; must prove tables, map, PDF/print and accessibility. |
| **Next.js dashboard only** | Best DOM tables/print/accessibility and web hiring pool; duplicates UI/models and adds a second toolchain. |
| **React-admin / low-code admin** | Fast CRUD screens but weak map/PDF/RTL customization; not a fit for WIR review. |
| **Server-rendered HTMX** | Small and fast, but a second UI paradigm and limited offline/desktop feel; not chosen. |
| **No web dashboard (mobile only)** | Fails the staff/reporting requirement; rejected. |

## Evidence

- `docs/MASTER_SPEC.md` §4/§21 mandates the spike and an ADR before Phase 2 closes.
- `README.md` names Flutter Web as the default with Next.js as the fallback.
- `apps/app` has no web build; no benchmark, bundle or print test exists.
- `uname -m` on the build host is `aarch64`; the downloaded Flutter x64 SDK cannot run natively.
  qemu-user is under test. **No spike result exists.**
- The DB contract is UI-agnostic (PostgREST + RPC + RLS), so the fallback does not require backend
  changes; this is the key de-risking property.
- `docs/spikes/flutter-web-5k.md` is the measurement log; all fields are currently `UNRUN`.

## Revisit trigger

Move this ADR to **Accepted** only when `docs/spikes/flutter-web-5k.md` records measured values that
meet the blocking thresholds on a recorded mid-range laptop. Re-run the decision if any blocking
criterion fails, if the web build exceeds the bundle/memory budget after optimization, if browser
support requirements expand, or if a future dashboard needs DOM-heavy features (complex spreadsheet
editing, rich text, embedded third-party widgets) that Flutter Web handles poorly. Record the
measured spike results in `PROJECT_STATE.md` either way.
