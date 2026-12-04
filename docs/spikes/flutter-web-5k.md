# Spike — Flutter Web 5,000-row dashboard

- **Date:** 2026-12-04
- **Status:** **UNRUN** — no build, no measurement, no result
- **Decision owner:** ADR-003 (status remains Proposed)
- **Blocking:** Flutter Web build requires an aarch64-compatible SDK; see [Blocker](#blocker)

This is the measurement protocol and log for ADR-003. Every measurement field starts as `UNRUN`.
Do not replace it with a number from a different machine, a smaller dataset, debug mode, or a
non-representative run. If a run is invalid, record it as `INVALID` with the reason.

## Question

Can a Flutter Web staff dashboard render, scroll, filter/sort and print a realistic 5,000-row WIR
table within the ADR-003 thresholds on a mid-range laptop?

## Blocker

- Build host: `aarch64` (`uname -m` → `aarch64`).
- The downloaded Flutter Linux SDK is **x64** and cannot execute natively on aarch64.
- A **qemu-user** workaround is under test. Until it produces a working `flutter build web`, the
  spike cannot run.
- A build on qemu is **not** a mid-range laptop; it may prove the build works but cannot satisfy the
  initial-render/scroll thresholds by itself.
- No Flutter test has been run in this repo. Nothing on this page is a pass.

## Data shape

Generate a deterministic fixture (fixed seed) of **exactly 5,000 WIR rows** in one project. Keep the
generator and its output hash next to the run artifacts.

| Field | Type / example | Notes |
|---|---|---|
| `wir_no` | `WIR-2026-000001` | unique, sequential |
| `station` | `0+040` | BIDI-sensitive string; include values around 0+000, 1+000, 12+345 |
| `road` | Arabic road name | RTL text |
| `company` | Arabic contractor name | mixed lengths |
| `inspection_type` | Arabic label | e.g. subbase, base, asphalt |
| `status` | `draft` / `submitted` / `approved` / `rejected` | realistic distribution, not uniform |
| `approval_code` | `A` / `B` / `C` / `D` / empty | drives progress display |
| `submitted_at` | ISO date | spread across ~12 months |
| `days_overdue` | integer / empty | some rows overdue |
| `photo_count` | 0..8 | realistic |
| `description` | Arabic text, 1–3 lines | forces wrapping |
| `segment_count` | 1..20 | optional secondary column |

Requirements:

- At least 30% of rows have multi-line Arabic descriptions.
- At least 10% are overdue/rejected so the exception styling is exercised.
- The table shows **all 5,000 rows in the dataset**; pagination/virtualization is allowed only if it
  is the shipping implementation. A page size of 50 with no way to reach/scroll the full dataset is
  not a 5,000-row test — record the effective rendered row count.

## Build and run protocol

```bash
# 1. Confirm toolchain and architecture; record exact versions.
flutter --version
uname -a
# (Chrome/Chromium version and laptop CPU/RAM also go in the run header)

# 2. Release web build — never debug mode for the recorded run.
flutter build web --release

# 3. Serve the build locally over HTTP (not file://).
cd build/web && python3 -m http.server 8080
```

Open the dashboard in a **fresh Chrome profile** for the cold run. Disable extensions that inject
scripts. Use the production API/seed data or the deterministic fixture above; do not swap in a
smaller dataset.

### Runs

| Run | Procedure |
|---|---|
| R1 Cold | New profile, cache disabled in DevTools, load dashboard route, start recording before navigation, stop when the 5,000-row table is visibly complete. Record navigation start → first complete table frame. |
| R2 Warm | Reload with cache enabled, same route, record the same interval. |
| R3 Scroll | Continuous scripted scroll top→bottom→top for 30 s. Capture a Performance profile; report dropped-frame % and worst frame duration. |
| R4 Filter | Apply one status filter to the full 5,000 rows; record until the filtered table is visible. |
| R5 Sort | Sort by submitted date or days-overdue on the filtered set; record until updated rows are visible. |
| R6 Memory | 5,000 rows loaded, open the map, wait 15 min, scroll, then read browser memory. Note whether a GC was forced (DevTools). |
| R7 Print | Open a generated WIR PDF and the browser print preview. Record time-to-preview, page size, Arabic font rendering, RTL clipping. |
| R8 Map | Roads/stations with ~10,000 visible vertices; pan/zoom for 30 s; record long tasks/jank. |
| R9 Bundle | Report compressed initial payload (gzip/br) and total build size; list lazily loaded chunks. |

Repeat each timing run **3 times** on the same machine. Report all three values and the median; do
not report only the best run. Record the CPU/GPU throttling setting if used (default: none).

## Measurements

All fields below are **UNRUN** until a real run is logged. Blank is not zero and is not a pass.

### Run header (fill before measuring)

| Field | Value |
|---|---|
| Date/time | UNRUN |
| Operator | UNRUN |
| Host CPU / RAM | UNRUN |
| OS / kernel | UNRUN |
| Browser + version | UNRUN |
| Flutter / Dart version | UNRUN |
| Build mode | UNRUN (must be `--release`) |
| Dataset seed / row count | UNRUN (must be 5,000) |
| Build artifact hash | UNRUN |
| Renderer | UNRUN (CanvasKit/HTML; whatever the release build uses) |
| Throttling | UNRUN (default none) |

### Results

| # | Metric | Run 1 | Run 2 | Run 3 | Median | Threshold | Pass/Fail |
|---|---|---|---|---|---|---|---|
| 1 | Cold initial render (s) | UNRUN | UNRUN | UNRUN | UNRUN | ≤ 2.5 s | UNRUN |
| 2 | Warm initial render (s) | UNRUN | UNRUN | UNRUN | UNRUN | report only | UNRUN |
| 3 | Scroll dropped frames (%) | UNRUN | UNRUN | UNRUN | UNRUN | ≤ 5% | UNRUN |
| 4 | Worst frame during scroll (ms) | UNRUN | UNRUN | UNRUN | UNRUN | no frame > 100 ms | UNRUN |
| 5 | Filter to updated table (ms) | UNRUN | UNRUN | UNRUN | UNRUN | < 1,000 ms | UNRUN |
| 6 | Sort to updated table (ms) | UNRUN | UNRUN | UNRUN | UNRUN | < 1,000 ms | UNRUN |
| 7 | Memory after 15 min (MB) | UNRUN | UNRUN | UNRUN | UNRUN | < 1,024 MB, no crash | UNRUN |
| 8 | Print preview open (s) | UNRUN | UNRUN | UNRUN | UNRUN | < 2 s | UNRUN |
| 9 | Print layout / Arabic / RTL | UNRUN | — | — | — | A4, embedded font, no clipped RTL | UNRUN |
| 10 | Map pan/zoom long tasks | UNRUN | UNRUN | UNRUN | UNRUN | interactive, no main-thread jank | UNRUN |
| 11 | Compressed initial payload (MB) | UNRUN | — | — | — | < 15 MB (DEFAULT) | UNRUN |
| 12 | Accessibility at 200% zoom | UNRUN | — | — | — | core actions keyboard-reachable | UNRUN |

## Pass/fail criteria (from ADR-003)

Blocking criteria — any failure sends the staff dashboard to the Next.js fallback:

- **Initial render:** median cold load **≤ 2.5 s** on the recorded mid-range laptop.
- **Scroll:** **≤ 5% dropped frames** and **no frame > 100 ms** during the 30 s run.
- **Print preview:** opens **< 2 s**, A4, embedded Arabic font, no clipped RTL.
- **Arabic/RTL:** visual fixture passes; station numbers are not reversed.

Non-blocking but recorded:

- Filter/sort **< 1 s**; memory **< 1 GB** with 5,000 rows + map for 15 min; map interactive with
  10,000 vertices; compressed bundle **< 15 MB**; usable at 200% zoom; clean bundle scan (no service
  key).

A run only counts if the toolchain, laptop, browser, build mode, dataset size and artifact hash are
recorded. A qemu build/run on the server does not satisfy the mid-range-laptop threshold.

## How to capture evidence

Store artifacts under `docs/spikes/evidence/flutter-web-5k/<YYYY-MM-DD>-<run>/` (create when the run
exists; nothing is stored yet).

1. **Build proof:** `flutter --version`, `flutter build web --release` output, `build/web` artifact
   hash, bundle size (`du -sh build/web`, plus compressed transfer size from DevTools Network).
2. **Load/scroll:** Chrome DevTools Performance profile saved as `.json`; screenshot/recording of the
   table with the row count visible. Export the trace, do not just describe it.
3. **Filter/sort:** DevTools performance trace or a recorded timestamp log for input → painted table.
4. **Memory:** DevTools Memory panel screenshot/heap snapshot with timestamp; note forced GC.
5. **Print:** screenshot of print preview (first page + a page with Arabic text), PDF artifact, and
   the time-to-preview measurement.
6. **Map:** performance trace and screenshot of the 10,000-vertex case.
7. **Environment:** `lscpu`/system info, browser `chrome://version`, screen resolution, display
   scaling.
8. **Fixture:** generator script + seed + row-count check + SHA-256 of the generated JSON/CSV.
9. **Summary:** update the tables above with the measured values and a one-line verdict. Only then
   update ADR-003 status and `PROJECT_STATE.md`.

## Current verdict

**UNRUN.** ADR-003 remains **Proposed**. No performance, bundle, memory or print claim is made.
