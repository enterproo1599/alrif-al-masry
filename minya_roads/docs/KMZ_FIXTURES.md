# KMZ import fixtures

Small, deterministic KML/KMZ files for testing the app's import path
(`app/assets/js/core.js` → `parseKml`, then
`app/assets/js/app.js` → `handleKmzText` / `applyKmzImport`).

Generate/refresh them with:

```bash
cd /root/workspace/minya_roads
python3 tools/make_kmz_fixture.py
```

The generator uses only the Python standard library. It samples section and
test coordinates from the real road geometry in `app/assets/js/data.js`, so the
imported lines fall on the project's roads. It writes everything to
`build/fixtures/`, validates the XML/ZIP, and prints a summary.

## Generated files

| File | Purpose |
|---|---|
| `import_sample.kml` | Main valid fixture: 5 section Placemarks + 2 test Placemarks |
| `import_sample.kmz` | ZIP containing the same `doc.kml` plus `files/*.png` icons |
| `invalid.kml` | Deliberately malformed XML (must be rejected) |
| `empty.kml` | Valid KML document with no Placemarks |
| `no_extended.kml` | Valid Placemarks, but no `ExtendedData` (nothing importable) |
| `expected.json` | Machine-readable counts, dedupe result, and expected UI summaries |

`import_sample.kmz` contains `doc.kml` at the ZIP root and icons under `files/`.
If `app/assets/kmz_icons/*.png` exists those icons are copied; otherwise the
generator creates canonical 1×1 PNG fallbacks (`st_major.png`, `test_pass.png`,
`test_fail.png`, `test_pending.png`).

## Main sample contents

### Sections (`import_sample.kml`)

The three normal rows use different companies **and** different layers. Dates
are `2026-12-01` … `2026-12-04`, after the built-in `sections.csv` snapshot
(`2026-11-10`), so they do not collide with the 778 starting sections.

| # | Kind | Company | Road | Layer | From | To | Date |
|---|---|---|---|---|---|---|---|
| 1 | valid | الخليج | MR2 | `form` (الفرمة) | 0+000 | 0+250 | 2026-12-01 |
| 2 | duplicate of #1 | الخليج | MR2 | `form` | 0+000 | 0+250 | 2026-12-01 |
| 3 | valid | الأندلس | MR6 | `g1` (زلطية أولى) | 1+000 | 1+450 | 2026-12-02 |
| 4 | valid | الفرماوي | SR5 | `g2` (زلطية ثانية) | 2+400 | 2+800 | 2026-12-03 |
| 5 | out-of-range | فادماك | MR2 | `g2` | 2+900 | 3+500 | 2026-12-04 |

MR2 ends at 3+048, so row 5 is intentionally outside the road (its KML line is
clipped to the available geometry). The app's **import parser does not range
validation**; it imports all five Placemarks. The out-of-range row is retained
and is useful for testing the later add/edit validation
(`core.validateSection`, which reports `القطاع خارج نطاق الطريق...`).

The first section note intentionally contains all XML-sensitive characters:

```text
قطع عند تقاطع & مع طريق <MR3> "مراجعة"
تمت إعادة القياس بعد الردم.
```

Other notes also contain `&`, `<`, `>`, quotes, and embedded newlines. In the
file they are XML-escaped (`&amp;`, `&lt;`, `&quot;`) and must return to the
original text after parsing.

Section `ExtendedData` keys (matching the exporter and `PROJECT.md`):

```xml
<Data name="minya_app"><value>1</value></Data>
<Data name="company"><value>الخليج</value></Data>
<Data name="road"><value>MR2</value></Data>
<Data name="layer"><value>form</value></Data>
<Data name="from"><value>0+000</value></Data>
<Data name="to"><value>0+250</value></Data>
<Data name="date"><value>2026-12-01</value></Data>
<Data name="note"><value>...</value></Data>
<Data name="source"><value>app</value></Data>
```

### Tests (`import_sample.kml`)

| # | Road | Station | Type | Date | Status | Results |
|---|---|---|---|---|---|---|
| 1 | MR2 | 0+150 | `cbr` | 2026-12-01 | `pass` | `{"cbr":34.5}` (≥ 30%) |
| 2 | MR6 | 1+200 | `field` | 2026-12-02 | `fail` | `{"dryDensity":2.05,"compaction":91.2}` (< 95%) |

Test `ExtendedData` keys read by `parseKml`:

```xml
<Data name="minya_app"><value>1</value></Data>
<Data name="test"><value>1</value></Data>
<Data name="test_type"><value>cbr</value></Data>
<Data name="road"><value>MR2</value></Data>
<Data name="station"><value>0+150</value></Data>
<Data name="date"><value>2026-12-01</value></Data>
<Data name="status"><value>pass</value></Data>
<Data name="results"><value>{"cbr":34.5}</value></Data>
<Data name="notes"><value>...</value></Data>
<Data name="sample_type"><value>عينة مضطربة</value></Data>
<Data name="depth"><value>0.30</value></Data>
```

## Expected counts

From `build/fixtures/expected.json`:

```text
Sections: 5 parsed = 3 valid in-range + 1 duplicate + 1 out-of-range
          4 unique after merge-style dedupe
Tests:    2 parsed = 1 pass + 1 fail
          2 unique
```

### Merge (fresh app baseline)

The starting state has **778 sections** from `data.js` and no tests. The merge
path (`applyKmzImport(false)`) ignores duplicates against both the existing
state and earlier rows in the same import:

| Metric | Value |
|---|---|
| Found in file | 5 sections / 2 tests |
| New sections added | **4** (3 valid + the out-of-range row) |
| Duplicate sections skipped | **1** (the in-file duplicate) |
| New tests added | **2** |
| Resulting sections | **782** (778 + 4) |
| Resulting tests | **2** |

Expected modal summary:

```text
تم العثور على 5 قطاعًا و2 اختبارًا. جديد: 4 قطاع / 2 اختبار — مكرر: 1.
```

### Merge again (same file)

After the first merge, all importable rows already exist. A second merge shows:

```text
Found: 5 sections / 2 tests
New: 0 sections / 0 tests
Skipped duplicate: 5 sections / 2 tests (7 total)
```

### Replace

`applyKmzImport(true)` copies the parsed arrays **without deduplication**. This
is the current app behavior:

| Metric | Value |
|---|---|
| Sections after replace | **5** (duplicate and out-of-range included) |
| Tests after replace | **2** |

This is expected, not a bug in the fixtures. Use merge to exercise duplicate
handling; use replace to verify wholesale state replacement.

## Invalid and empty fixtures

| Fixture | What it tests | Expected result |
|---|---|---|
| `invalid.kml` | malformed XML | XML parse error / toast `ملف KML غير صالح`; state unchanged |
| `empty.kml` | valid document, zero Placemarks | toast `لم يتم العثور على قطاعات أو اختبارات في الملف`; state unchanged |
| `no_extended.kml` | valid Placemarks without `ExtendedData` | same “nothing found” message; state unchanged |

`empty.kml` is intentionally a well-formed, empty KML document (not a zero-byte
file) so it tests the “no importable data” branch rather than the XML-error
branch.

## Manual test procedure

1. Start the app with its normal state (778 sections, no tests).
2. Open **الاستيراد / KMZ** and choose `build/fixtures/import_sample.kml`.
3. Confirm the modal reports 5 sections, 2 tests, 4 new sections, 1 duplicate.
4. Choose **دمج (تجاهل المكرر)**.
   - Sections should become **782**; tests **2**.
   - The duplicate `0+000 → 0+250` (الخليج / `form`) must appear only once.
   - The out-of-range row (`2+900 → 3+500`, MR2) is retained after import.
5. Import the same file again, merge, and confirm **0 new / 7 duplicates**.
6. To test replace, import again and choose **استبدال البيانات الحالية**:
   - Sections become **5**, tests **2** (duplicate and out-of-range included).
   - Restore/reset state afterwards if needed.
7. Repeat steps 2–4 with `build/fixtures/import_sample.kmz`; results must match
   the `.kml` because both contain identical `doc.kml` text.
8. Import `invalid.kml`, `empty.kml`, and `no_extended.kml` one at a time and
   confirm the expected error/empty messages without changing state.
9. Optional: import the sample, then edit the out-of-range section in the app's
   add/edit form. Validation should reject it as outside the MR2 range.

## Verification with Python

The generator self-checks XML, the parser-like counts, the duplicate, the
out-of-range row, the ZIP contents, PNG signatures, and `expected.json`.
To inspect the output manually:

```bash
python3 - <<'PY'
import json, zipfile
from xml.etree import ElementTree as ET

sample = 'build/fixtures/import_sample.kml'
root = ET.parse(sample).getroot()
placemarks = [e for e in root.iter() if e.tag.endswith('Placemark')]
print('placemarks:', len(placemarks))
print('extended:', sum(1 for e in root.iter() if e.tag.endswith('ExtendedData')))

with zipfile.ZipFile('build/fixtures/import_sample.kmz') as zf:
    print('zip test:', zf.testzip())
    print('entries:', zf.namelist())
    ET.fromstring(zf.read('doc.kml'))

print(json.load(open('build/fixtures/expected.json', encoding='utf-8'))[
    'import_sample.kml']['merge'])
PY
```

Expected: 7 Placemarks, 7 `ExtendedData` blocks, a clean ZIP, and
`newSections: 4`, `skippedDuplicateSections: 1`, `newTests: 2`.
