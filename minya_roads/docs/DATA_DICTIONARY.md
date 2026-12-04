# Data Dictionary — Minya Roads

Scope: `base.json`, the embedded `window.BASE` in `app/assets/js/data.js`, the pure
logic in `app/assets/js/core.js`, `uploads/sections.csv`, and the v3 state in
`app/assets/js/app.js`. `data.js` is generated; its `BASE` is byte-for-byte
equivalent (as JSON) to `base.json`. Do not hand-edit either.

## 1. Snapshot facts

| Item | Value |
|---|---|
| Roads / parts / vertices | 46 / 50 / 100 |
| Sum of `roads[*].len` | 154,116.1 m |
| Receptions (`secs`) | 778 |
| Reception date range | 2026-05-18 → 2026-11-10 |
| CSV companies | الأندلس 176, الخليج 291, الفرماوي 154, ام تي ناشيونال 130, فادماك 27 |
| CSV layers | form 522, g1 199, g2 57 |
| CSV distinct roads | 47 (44 mapped, 3 unmapped) |
| Official network length | 153.5 km (`ctotal`) |
| Official as-of dates | network/center 23/11/2026; basins 05/11/2026; receptions 2026-11-10 |

Top-level `BASE` keys: `roads`, `secs`, `comps`, `ctotal`, `cx`, `cxt`, `bas`,
`bast`, `asOf`, `cxAsOf`, `basAsOf`, `secsAsOf`.

## 2. `BASE.roads` — geometry by road ID

`roads` is an object keyed by road ID (`MR1`, `SR22`, `MR5 LINK 2`, …), not an
array. IDs are uppercase; spaces are significant. Object insertion order is not
display order — use `core.roadSort()` (MR first, then SR, numeric part).

```js
roads[roadId] = {
  len:   Number,  // physical length, metres: sum(end - off) over parts, gaps excluded
  start: Number,  // first station, currently 0 for every road
  end:   Number,  // last station envelope: max(part.end), gaps included
  parts: [{
    off: Number,             // part start station, metres, absolute on the road
    end: Number,             // part end station, metres
    pts: [[lon, lat, cum]]   // WGS84 lon, lat, cumulative station in metres
  }]
}
```

- `pts` order is `[longitude, latitude, station]`; station starts at `part.off`
  and ends at `part.end`. Every part currently has exactly two points (a straight
  segment), but interpolation supports more.
- `len === end` for single-part roads. They differ only for the three gapped
  roads: `MR1` (0–4863, 4947–7940; len 7856, end 7940), `MR5 LINK 2`
  (0–961, 1045–2895, 2979–3940; len 3772, end 3940), `MR12 LINK 1`
  (0–2887, 2971–5964; len 5880, end 5964).
- A station in a gap is not part of the road; see clipping below.

## 3. `BASE.secs` — reception rows

Each element is a 7-item array, exactly in source-CSV order:

`[company, road, layer, from, to, date, note]`

- `company`, `road`, `layer`, `date`, `note`: strings; `from`, `to`: numbers in
  metres (already joined from `0+120` form).
- Order is not globally sorted. It is grouped by company in the sequence
  الأندلس (176), الخليج (291), الفرماوي (154), ام تي ناشيونال (130), فادماك (27),
  preserving each company's source row order. Dates inside a group are not
  monotonic. `csv-<i>` IDs depend on this order (0-based), so reordering changes IDs.

## 4. Official aggregate rows

### `comps` (7 rows), `ctotal` (1 row), `cx` (3), `cxt` (1)
All use the same 14 positions, numbers stored as numbers, percentages 0–100:

| Index | Field | Meaning |
|---:|---|---|
| 0 | name | company or `الإجمالي` |
| 1 | length_km | contracted length, km |
| 2 | cut_total_m3 | total excavation |
| 3 | cut_done_m3 | executed excavation |
| 4 | fill_total_m3 | total fill |
| 5 | fill_done_m3 | executed fill |
| 6 | form_done_m | form executed, m |
| 7 | form_pct | form percentage |
| 8 | form_remaining_m | form remaining, m |
| 9 | g1_done_m | first gravel executed, m |
| 10 | g1_pct | first gravel percentage |
| 11 | g2_done_m | second gravel executed, m |
| 12 | g2_pct | second gravel percentage |
| 13 | overall_pct | weighted overall percentage |

`comps` rows: الخليج 58.2 / 82.77%, الأندلس 22.5 / 100%, الفرماوي 23.9 /
83.88%, فادماك 12.65 / 40.37%, ام تي ناشيونال 22.7 / 97.8%, `الأندلس 2`
5.6 / 100% (alias row), `الفرماوي 2` 7.9 / 5.0% (alias row).
`ctotal = ["الإجمالي",153.5,157394,148178,149198,134404,136504,88.93,16984,127782,83.25,61185,39.86,83.18]`.
`cx`/`cxt` are the service-center snapshot (3 companies, total 6.73 km, 30.75%).
These are published PDF figures, not recomputed from `secs`; display them as-is.

### `bas` (4 rows) / `bast` (1 row) — basins
Eleven positions, percentages 0–100:

| Index | Field |
|---:|---|
| 0 | name |
| 1 | count_6000_planned |
| 2 | count_6000_done |
| 3 | dig_6000_total_m3 |
| 4 | dig_6000_done_m3 |
| 5 | dig_6000_pct |
| 6 | count_1000_planned |
| 7 | count_1000_done |
| 8 | dig_1000_total_m3 |
| 9 | dig_1000_done_m3 |
| 10 | dig_1000_pct |

`bast = ["الإجمالي",32,27,177280,149580,84.38,192,177,202752,186912,92.19]`.
Rows: العلا, الخليج, جمعة بدر, سيفن ستار.

## 5. Section state v3 (`state.sections[]`)

Persisted under localStorage key `minya.state.v3` and via the Android bridge.
`normalizeState()` coerces every value on load.

| Field | Type | Rules / source |
|---|---|---|
| `id` | string | `csv-<i>`, `app-<base36-time>-<base36-rand>`, `kmz-…`, `test-<i>` for normalized tests |
| `company` | string | exact company name; not trimmed by all paths |
| `road` | string | uppercased (`MR5 LINK 2`) |
| `layer` | string | `form` \| `g1` \| `g2` only |
| `from` | number | start station, metres, `>= 0` |
| `to` | number | end station, metres, must be `> from` |
| `date` | string | reception date, `YYYY-MM-DD` (may be `''` in imported KML) |
| `note` | string | free text; may contain Arabic commas |
| `source` | string | `csv` \| `app` \| `kmz`; KML export defaults missing to `app`, state normalization defaults to `csv` |
| `createdAt` | string | CSV: equals `date`; app: ISO timestamp; KMZ: absent until reload, then equals `date` or `''` |

`state` also has `version: 3`, `tests[]`, `settings`
(`autoSync` boolean, `linkedName` string, `lastSync` localized Arabic string,
`userName` string, `pin` string), and `meta`
(`updatedAt` `YYYY-MM-DD`, `kmzVersion` string). `PROJECT.md` says `pinSet`;
the implemented field is `pin`.

## 6. Codes and formats

Layers (`core.LAYERS`): `form` = الفرمة `#ff8000` / KML `ff0080ff`;
`g1` = زلطية أولى `#ffd700` / `ff00d7ff`; `g2` = زلطية ثانية
`#22c55e` / `ff00b050`.

Company colors (`core.CCOL`): الخليج `#dc143c`, الأندلس `#4169e1`,
فادماك `#ff901e`, ام تي ناشيونال `#7832cd`, الفرماوي `#9acd32`; unknown →
`#3b82f6`. Aliases: `الأندلس 2` → `الأندلس`, `الفرماوي 2` → `الفرماوي`
(used by `companyBase`/`companyColor`, not by `buildIndex` or `cover`).
Center/basin names (الفتح, سيفن ستار, المصرية, العلا, جمعة بدر) have no color entry.

Stations: stored as metres. `parseStation("1+250.5") = 1250.5`; input may be a
number. It rejects commas, spaces around the plus, negative values, and returns
`NaN` on failure. `fmtStation(1250.5)` rounds to whole metres and pads three
digits: `1+251`; `0` → `0+000`. CSV uses `N+NNN`, KML `from`/`to` use the same.

Dates: `secs`/section `date` use ISO `YYYY-MM-DD`; aggregate `*AsOf` use
`DD/MM/YYYY`; state `meta.updatedAt` uses ISO date; `settings.lastSync` is a
locale string, not sortable ISO.

## 7. Derived calculations (`core.js`)

- `mergeIntervals(iv)`: drop `b <= a`, sort by start, merge when
  `a <= currentEnd` (touching intervals merge), extend to `max` end.
- `clipParts(road, iv)`: for each part, intersect every interval with
  `[off, end]`; keep `hi > lo`; merge the result. Pieces outside all parts or in
  gaps are discarded; a section crossing a gap is split.
- `buildIndex(sections)`: `index[road][layer][company] = [[from,to],…]`; road is
  uppercased, company/layer kept exact, `from||0`, `to||0`.
- `cover(roads,index,road,layer,company?)`: merge the selected company's
  intervals (or all companies' if omitted), then clip to the road's parts.
- `intervalsLength(iv)`: sum `b-a`.
- `roadStats`: per layer `{cov, m, p, rem}` where
  `p = 100*m/road.len` and `rem = complement(road,cov)`.
- `complement(road,iv)`: walk each part from `off`, emit gaps between clipped
  intervals; gap stations between parts always remain.
- `totals`: sum each layer's metres and every road's `len`.
- `validateSection`: rejects unknown road, bad layer/company/station,
  `to <= from`, and any section not wholly inside one part; warns on overlap
  `> 1 m` computed by the union-length delta.

Note: `cover`/`roadStats` do not normalize company aliases, so
`stats('الأندلس')` excludes rows stored as `الأندلس 2`.

## 8. CSV columns, normalization, anomalies

Header: `company,road,layer,from,to,date,note` (7 columns, no quoting).
Source file is UTF-8 with BOM and CRLF. Loader must strip BOM and `\r`, split
once into 7 fields (preserve commas in the note), uppercase `road`, convert
`from`/`to` with `parseStation`, and leave `date`/`note` as strings. Only 7 rows
have a non-empty note. Normalized rows reproduce `BASE.secs` exactly.

- 10 rows / 3 roads have no geometry and are table-only:
  `SR2 LINK 1` (5), `SR2 LINK 2` (2), `MR8 LINK 1` (3). 768 rows map to geometry.
- 2 geometry roads have no receptions: `SR20`, `MR1 LINK 2`.
- 23 rows have `to > road.end`; all are clipped, so they never add coverage
  beyond the road. 2 are `MR5` (+454, +893 m vs len 3046), 6 are `MR12`
  (+1962 … +5962 m vs len 1958), and 15 are small overruns of +0.1 … +16.5 m
  (`MR6`, `SR6 LINK 1`, `SR7`–`SR13`, `MR9 LINK 1`, etc.). No rows have
  `from >= to`, and no row crosses an internal part gap.

## 9. KMZ import IDs and dedupe keys

Section IDs are assigned by `newId(prefix)` = `prefix + '-' +
Date.now().toString(36) + '-' + random base36`; prefixes `app`, `kmz`, `kt`
(imported tests). CSV IDs are deterministic `csv-<index>`; normalized tests
without an ID become `test-<index>`; demos are `demo-1..4`. IDs are opaque and
must not be used for matching.

KMZ section dedupe key (`secKey`):
`companyBase(company)|road|layer|from.toFixed(1)|to.toFixed(1)|date`.
`note`, `source`, and `id` are excluded. Company aliases are folded, but
whitespace is not trimmed and road/layer are not case-normalized here.
0.1 m rounding means sub-decimetre differences collide; date must match exactly.
Test key (`testKey`):
`road|type|from.toFixed(1)|date|JSON.stringify(results)`; key order and number
vs string in `results` matter.

`parseKml` accepts a section when `road`, `layer`, `from`, and `to` are present
and `to > from`; `company` defaults to `غير محدد`, `date`/`note` to `''`,
`source='kmz'`. It does not require `minya_app=1`. Tests are recognized by
`test` or `test_type`; `station` is used for both `from` and `to`, `results` is
parsed as JSON. Merge keeps existing rows and appends new keys; replace discards
all existing sections/tests and regenerates IDs.

## 10. Worked examples (actual values)

**1) Union, overlap, complement — `MR1`, layer `form`, all companies.**
15 rows sum to 5714 raw metres, but union is only 4700 m because intervals
overlap (including 0–1014 within الخليج and 0–2100 shared with الأندلس):
`[[0,2100],[2500,2760],[2980,4720],[4960,5080],[7280,7400],[7580,7940]]`.
Coverage = `100*4700/7856 = 59.83%`. Remaining is 7856−4700 = 3156 m:
`[[2100,2500],[2760,2980],[4720,4863],[4947,4960],[5080,7280],[7400,7580]]`.

**2) Clipping across a gapped road — `MR5 LINK 2`, `form`.**
Rows: 2700–2900, 2900–3100, 3100–3340 (640 raw m). Parts are 0–961,
1045–2895, 2979–3940. Clipping drops 2895–2979 and trims 2900–2895, yielding
`[[2700,2895],[2979,3340]]` = 195 + 361 = 556 m = 14.74% of 3772.
Remaining 3216 m: `[[0,961],[1045,2700],[3340,3940]]`.

**3) Out-of-range rows are clipped — `MR12`, `form`.**
Rows total 3138 m, including الفرماوي 6580–6720, 6720–7120, 7620–7920 and
ام تي ناشيونال 3600–3920, while `MR12.len = 1958`. All beyond 1958 is
discarded; الأندلس alone already covers 0–1958, so coverage is
`[[0,1958]]` = 100.00% and remaining is `[]`. This example is why raw CSV row
lengths must never be summed as coverage.

## 11. Most error-prone fields

`to`/`end` vs `len` (gaps, overruns), company aliases vs exact keys, `date`
format (`DD/MM/YYYY` in aggregates, ISO in sections), station parsing, `source`
defaults, KMZ dedupe rounding/whitespace, and `pts` order
(`[lon,lat,cum]`, not lat/lon). Percentages are 0–100 numbers, not fractions.
