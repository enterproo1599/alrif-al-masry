# KMZ → Google Earth → Re-import — Manual Test Plan

**App:** مدقات غرب غرب المنيا (Minya Roads)
**Scope:** Exported `Minya_Roads.kmz` opened in Google Earth Pro/Web, then edited and re-imported into the app.
**Out of scope:** Code changes, native build verification, automated ZIP/KML unit tests.

## 1. Prerequisites

- Release APK installed on the test tablet/phone, with at least one project loaded (46 roads, ~778 sections).
- Google Earth Pro on desktop **and** Google Earth Web in Chrome (test at least one fully; note which).
- A file manager that shows timestamps, and a text editor for KML edits.
- Test data: one company, one road, one layer with a known section; one pass, one fail, one pending soil test.
- Record the app's totals before export (sections, tests, executed m per layer, remaining m).

## 2. Open the file and inspect structure

1. Export from the app (`المزيد → KMZ → تصدير`) and confirm the toast. Locate `Minya_Roads.kmz` in **Downloads**.
2. Copy it to the desktop if testing Pro. Open in Google Earth (Pro: File → Open; Web: Projects → Import KML file).
3. In Places, expand the document and record the tree:

```text
Document: <project name, e.g. مدقات غرب غرب المنيا>
├─ ℹ معلومات المشروع
├─ الشبكة الكاملة (مرجع)
├─ القطاعات المنفذة
│  ├─ <company> (n طريق)
│  │  └─ <road>
│  │     ├─ الفرمة (n)
│  │     ├─ زلطية أولى (n)
│  │     └─ زلطية ثانية (n)
├─ المتبقي (محسوب)
│  ├─ الفرمة / زلطية أولى / زلطية ثانية
│  │  └─ <road> — <length> م
├─ اختبارات التربة
└─ الاستيشنات الرئيسية
```

- [ ] Document name equals the app project name, not `doc.kml` or a blank name.
- [ ] All six top-level folders exist and are spelled as above; no empty `القطاعات المنفذة` when sections exist.
- [ ] Every section sits under company → road → layer; the folder count matches the number of placemarks inside.
- [ ] No XML parse error, no "invalid KML", no missing `xmlns` warning.

## 3. Styles and colours

Check the three executed layers, the reference network, remaining work, and test icons.

- [ ] **form / الفرمة** lines are **orange** (`#ff8000`), width visually heavier than the base network.
- [ ] **g1 / زلطية أولى** lines are **gold** (`#ffd700`).
- [ ] **g2 / زلطية ثانية** lines are **green** (`#22c55e`).
- [ ] **base / الشبكة الكاملة** lines are **gray**, thin, and visibly behind the coloured sections.
- [ ] **remaining / المتبقي** is **dashed** and translucent (if solid-only, record a deviation; it must still be visually distinct from executed work).
- [ ] Test icons differ: pass = green/check, fail = red/cross, pending = amber/clock. If all are default yellow pins, icons are missing (see §7).
- [ ] Styles survive zoom and folder toggles (no colour bleed between companies/layers).

## 4. Section placemarks and balloons

Click 3 sections: one form, one g1, one g2, from different companies.

- [ ] Placemark name follows `from → to` station format (e.g. `0+000 → 0+120`).
- [ ] Balloon table contains: **company, road, layer, from, to, length, date, note, source**.
- [ ] `source` reads `sections.csv`, `KMZ`, or "إضافة من التطبيق" as appropriate.
- [ ] Arabic text is correct RTL, no `Ø`/`Ù` mojibake, no broken table borders.
- [ ] Geometry lies on the correct road in the Minya / west Nile corridor — not in the sea, at 0,0, or on a parallel road.
- [ ] Start/end of the highlighted line match the stated chainages when compared with nearby station labels.

## 5. Folder toggles, measurement, stations

- [ ] Toggling each company/road/layer hides and shows only its own placemarks (radio-folder behaviour is acceptable if documented).
- [ ] Toggling `المتبقي` hides remaining lines without hiding executed sections.
- [ ] Use Ruler → Path on one section; measured length ≈ `to − from` (tolerance: ±3% or ±15 m, whichever is larger).
- [ ] `الاستيشنات الرئيسية` shows labels such as `MR1 0+000`; labels are on the road, upright, and not duplicated at the same point.
- [ ] Station spacing is 1000 m plus road start/end/part boundaries; no station appears on the wrong road.

## 6. Soil test placemarks

- [ ] Each test sits at the stated road/station point, not at the road start or project centre.
- [ ] Balloon shows road, station, type, date, sample, depth, status, result parameters, notes.
- [ ] Pass/fail/pending icon matches the app status; pending balloon shows the description (not a literal `[description]`).
- [ ] Results match the app record exactly (values and units).

## 7. Export, SAF link, edit, and re-import round trip

1. In the app, link the exported file: `المزيد → KMZ → ربط KMZ` → pick `Minya_Roads.kmz` in Downloads → allow persistent access. Confirm the chip reads `KMZ متزامن` and the linked filename.
2. Note the file timestamp/size in the file manager.
3. Add a new section in the app (known road/layer/from/to/date/note), wait ≥2 s, then re-check the file.
   - [ ] File timestamp changes and the size grows; `آخر مزامنة` updates.
   - [ ] Reopening the KMZ shows the new placemark with every balloon field correct.
4. Import test: unzip a copy, edit one section's `<Data name="note">` and one test's `<Data name="status">`, rezip as `edited.kmz`.
   - [ ] App → `استيراد` accepts the file; summary reports imported/skipped counts.
   - [ ] **Merge** adds only new records and skips duplicates; **Replace** replaces the current data; no duplicate IDs.
   - [ ] Edited note/status appear in the app list and in a fresh export.
5. Negative test: revoke the SAF permission (or delete the linked file), add a section, and verify the app reports a sync failure and offers re-link instead of silently losing data.

## 8. Common issues to watch for

| Symptom | Likely cause | Check / action |
|---|---|---|
| "Could not parse KML" | Wrong/missing `xmlns="http://www.opengis.net/kml/2.2"`, unescaped `&` | Validate XML; confirm root `<kml>` and `<Document>` |
| Yellow default pins | `files/*.png` missing from ZIP, case-sensitive paths | `unzip -l Minya_Roads.kmz` must list `doc.kml` + `files/test_*.png` |
| `Ø£Ø¨` / `????` text | File not saved as UTF-8 | Open with UTF-8; check `<name>` and balloons |
| Very slow / freezes | ~778 sections + stations + network | Wait; hide network/remaining folders; test Web separately |
| Old content after re-export | Google Earth cache holds same-named file | Clear cache / restart GE / import under a new filename |
| Sync stops | SAF permission revoked or file moved | Re-link; verify chip and last-sync time |
| Duplicate sections | Import mode Merge vs Replace | Use Merge for additive, Replace for clean restore |

## 9. Acceptance criteria

All **critical** checks below must pass, with no data loss or coordinate errors. Non-critical failures may be logged as defects but must have a workaround. A release is accepted only if the round trip (export → link → add → import) reproduces the app state in Google Earth and back.

## 10. Pass/fail table

| ID | Check | Expected | Critical | Result |
|---|---|---|---|---|
| K01 | Open KMZ | Opens in GE Pro/Web, no parse error | ★ | |
| K02 | Document name | Matches app project name | ★ | |
| K03 | Folder tree | Info/network/sections/remaining/tests/stations all present | ★ | |
| K04 | Grouping | Company → road → layer counts correct |  | |
| K05 | form colour | Orange lines | ★ | |
| K06 | g1/g2 colour | Gold / green lines | ★ | |
| K07 | Base/remaining | Gray base, dashed translucent remaining |  | |
| K08 | Test icons | Pass/fail/pending visually distinct | ★ | |
| K09 | Balloon fields | Company/road/layer/from/to/date/note/source all present | ★ | |
| K10 | Coordinates | Sections on correct road and chainage | ★ | |
| K11 | Toggles | Folders hide/show only their content |  | |
| K12 | Measurement | Ruler length within tolerance |  | |
| K13 | Stations | Labels `road 0+000`, on-road, 1000 m spacing |  | |
| K14 | Tests | Correct point, status, results in balloon | ★ | |
| K15 | Export | `Minya_Roads.kmz` saved to Downloads and opens | ★ | |
| K16 | SAF link | Persistent link, chip shows synced |  | |
| K17 | Auto-sync | Timestamp/content change after adding a section | ★ | |
| K18 | Import | Merge/Replace works, no duplicates | ★ | |
| K19 | Arabic | UTF-8 RTL, no mojibake | ★ | |
| K20 | Recovery | Cache/permission issues recover without data loss |  | |

**Critical checks: 13 (K01–K03, K05–K06, K08–K10, K14–K15, K17–K19). Total checks: 20.**
