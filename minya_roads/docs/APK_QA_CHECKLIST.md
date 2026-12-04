# APK Manual QA Checklist — مدقات غرب غرب المنيا

**Build under test:** `build/MinyaRoads.apk` · package `com.minya.roads` · versionName `1.0.0` · versionCode `1`
**Target device:** Samsung SM-T505N · Android 12 / SDK 31 · 1200×2000 · 240 dpi · Arabic (Egypt) · offline
**Tester:** ____________  **Date:** ____________  **Build SHA-256:** ________________________________
**Install method:** `adb install -r -d build/MinyaRoads.apk`  **Result:** ☐ Pass  ☐ Fail  **Blockers found:** ______

## 1) How to use this checklist

- Execute in order after the APK is built, signed, and verified. Record the build hash before testing.
- **P0 Blocker:** core function/data loss/security failure; release must stop. **P1 High:** major feature broken or wrong official figure. **P2 Medium:** workaround exists. **P3 Low:** cosmetic.
- Mark **Pass** only when the whole expected result is met; otherwise mark **Fail** and write reproduction steps in Notes.
- Attach a screenshot for visual/RTL failures and `adb logcat -d > logcat.txt` for crashes or ANRs.
- Reset state between destructive tests: Settings → “إعادة القطاعات إلى CSV”, clear app data, or reinstall.
- Record test data exactly (road, company, layer, stations, dates) so failures are reproducible.

**Data baseline:** 46 mapped roads + 3 CSV-only names (`MR8 LINK 1`, `SR2 LINK 1`, `SR2 LINK 2`); 778 sections; 7 main-network company rows (5 base companies); 4 demo tests; 7 source files.
**Official figures:** main network 153.5 km / 83.18%; form 88.93%; g1 83.25%; g2 39.86%; remaining form 16,984 m. Center 6.73 km / 30.75%. Basins 32 / 84.38% drilling / 92.19% at 1000 m³.
**KMZ baseline:** source KML 3,551,402 bytes; 6,895 Placemarks; 6,873 Folders; 18 Alignments. Export must be a valid ZIP containing `doc.kml` plus icons.
**Rules:** CBR pass at ≥30%; field density pass at ≥95% compaction; other test types auto-status pending. PIN default is `2026` unless previously changed.

## 2) Pre-install checks (PRE)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| PRE-01 | P0 | Confirm APK exists and is not truncated: `ls -lh build/MinyaRoads.apk`; compare SHA-256 with build log. | File present, 5–15 MB, hash matches, ZIP opens, no zero-byte/corrupt file. | `build/MinyaRoads.apk` | ☐ | ☐ | |
| PRE-02 | P0 | Verify signature: `apksigner verify --verbose --print-certs build/MinyaRoads.apk`. | v1/v2/v3 verified, certificate is the release cert (not Android Debug), no signer errors. | Release keystore | ☐ | ☐ | |
| PRE-03 | P0 | Dump badging: `aapt dump badging`; check package, versions, SDK, native ABI. | `com.minya.roads`, 1.0.0, versionCode 1, minSdk 24, targetSdk 31, ARM64 supported. | Tablet API 31 | ☐ | ☐ | |
| PRE-04 | P1 | Inspect manifest/permissions and network config. | No `INTERNET` permission; only fine/coarse location, vibrate, legacy storage ≤28; cleartext disabled; exported components limited to launcher. | `AndroidManifest.xml` | ☐ | ☐ | |
| PRE-05 | P0 | List APK contents: `unzip -l`; verify every required asset. | Present: `assets/index.html`, CSS, `data.js`, `core.js`, `app.js`, 3 fonts, 7 sources, KMZ icons, `classes.dex`, `resources.arsc`. | verify script list | ☐ | ☐ | |
| PRE-06 | P1 | Open the three packaged PDFs on a workstation; check page count and Arabic rendering. | `main.pdf`, `center.pdf`, `basins.pdf` open, non-zero pages, text/figures readable, correct project tables. | 3 PDFs | ☐ | ☐ | |
| PRE-07 | P1 | Validate reference data: CSV row count, KML size/parse, source names. | `sections.csv` = 778 data rows; KML = 3,551,402 bytes and parses; 7 sources listed; hash recorded. | CSV/KML sources | ☐ | ☐ | |
| PRE-08 | P2 | Check launcher icons at mdpi→xxxhdpi, round icon, logo mark, splash drawable. | All densities present, no missing resource, Arabic app label, splash has no broken image. | mipmap/drawable | ☐ | ☐ | |
| PRE-09 | P0 | Install on clean tablet; then install `-r` over the same build; launch after each. | Clean install succeeds; upgrade succeeds without signature mismatch; existing state survives upgrade; no crash on launch. | SM-T505N | ☐ | ☐ | |

## 3) Install, first run and login (RUN)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| RUN-01 | P1 | Cold-start from fully stopped app; time splash and first usable screen. | Splash shows logo/project, no white/black flash, app reaches login/dashboard in ≤5 s, no ANR. | Cold boot | ☐ | ☐ | |
| RUN-02 | P1 | Inspect login at 1200×2000 portrait: logo, title, signature, keypad, hint, buttons. | Nothing clipped or overlapping; Cairo/Aref fonts render; keypad and both buttons reachable one-handed. | 1200×2000 | ☐ | ☐ | |
| RUN-03 | P0 | Enter `2-0-2-6` on keypad. | Auto-submits after 4th digit, opens dashboard, no error, session established. | PIN `2026` | ☐ | ☐ | |
| RUN-04 | P0 | Enter wrong PIN `1111`. | Dots shake then clear; error “رمز الدخول غير صحيح — حاول مرة أخرى”; stays on login; no session/data change. | Wrong PIN | ☐ | ☐ | |
| RUN-05 | P1 | Enter wrong PIN five times, then the correct PIN. | App remains responsive, no crash/lockout/data reset; correct PIN still opens app. | 5 attempts | ☐ | ☐ | |
| RUN-06 | P2 | Test backspace, 3-digit submit, 0 key and fast repeated digits. | Backspace removes one dot; 3 digits shows “أدخل 4 أرقام”; input capped at 4; no double submit. | Keypad | ☐ | ☐ | |
| RUN-07 | P1 | Tap “استكشاف سريع بدون رمز”. | Enters app immediately without PIN; top bar/subtitle indicates guest mode. | Guest | ☐ | ☐ | |
| RUN-08 | P1 | Login as guest, force-stop, reopen. | Login screen is required again; guest session is not persisted. | Guest restart | ☐ | ☐ | |
| RUN-09 | P0 | Login with correct PIN, force-stop, reopen. | Goes directly to dashboard without PIN; session persists across process death. | PIN `2026` | ☐ | ☐ | |
| RUN-10 | P0 | More → “تسجيل الخروج” → confirm; force-stop and reopen. | Returns to login; reopening still requires login; logout is persistent. | Settings logout | ☐ | ☐ | |
| RUN-11 | P0 | More → change PIN to `1234`; logout; try `2026`, then `1234`; restart and retry. | Old PIN fails; new PIN works; new PIN persists after restart. | New PIN `1234` | ☐ | ☐ | |
| RUN-12 | P1 | Try changing PIN to `123`, `12345`, `abcd`, blank. | Each rejected with “أدخل 4 أرقام بالضبط”; old PIN remains valid. | Invalid PINs | ☐ | ☐ | |
| RUN-13 | P2 | Use hardware/USB keyboard digits + Enter; tap biometric icon. | Digits/Enter work; biometric shows “coming soon” toast; no crash. | USB keyboard | ☐ | ☐ | |
| RUN-14 | P0 | First-run data audit: top subtitle, dashboard counts, tests, ring. | 46 mapped roads, 778 sections, 4 demo tests, ring 83.18%, official date 23/11/2026. | Fresh state | ☐ | ☐ | |

## 4) Home tab (HOME)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| HOME-01 | P1 | Watch execution ring and official/date labels. | Ring animates to 83.18%, label “تنفيذ رسمي”, “الموقف حتى 23/11/2026”, no overlap. | Main total | ☐ | ☐ | |
| HOME-02 | P0 | Verify six KPI values against baseline. | 153.5 km; form 88.93%; g1 83.25%; g2 39.86%; remaining form 16,984 m; 4 tests. | Baseline above | ☐ | ☐ | |
| HOME-03 | P2 | Compare “محسوب من الاستلامات” with official pills and computed totals. | Both clearly distinguished; computed form/g1/g2 totals sum consistently; no claim that computed equals PDF. | 778 sections | ☐ | ☐ | |
| HOME-04 | P2 | Inspect weekly chart, then rotate and return. | Last 10 weeks, three layer colors, readable labels, redraws without blur/stretch. | 10 weeks | ☐ | ☐ | |
| HOME-05 | P1 | Inspect 7 company cards; tap “الخليج”. | Cards show color/percent/length; tap opens Roads tab filtered to that company; toast confirms. | الخليج | ☐ | ☐ | |
| HOME-06 | P2 | Inspect latest receipts and tap one. | Six newest receipts sorted descending; tapping opens correct road detail. | Latest receipt | ☐ | ☐ | |
| HOME-07 | P2 | Check alerts when KMZ unlinked and when CSV-only roads exist. | Unlinked warning with “اربط الآن”; no-geometry warning; official-vs-computed disclaimer visible. | Fresh state | ☐ | ☐ | |
| HOME-08 | P1 | Inspect project cards; tap each. | 154.5 km / 83.18%, 6.73 km / 30.75%, 32 basins / 84.38%; tap opens corresponding More table. | 3 projects | ☐ | ☐ | |

## 5) Map tab (MAP)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| MAP-01 | P0 | Open Map on fresh state. | Canvas fits all 46 roads, gray base network plus layer colors, legend/scale visible, no blank canvas. | 46 roads | ☐ | ☐ | |
| MAP-02 | P1 | Drag with one finger across the canvas. | Map pans smoothly, roads/labels move together, page does not scroll, no runaway inertia. | Pan gesture | ☐ | ☐ | |
| MAP-03 | P1 | Pinch in/out repeatedly. | Zoom follows fingers, clamped 0.02–14, no crash or freeze at limits. | Pinch | ☐ | ☐ | |
| MAP-04 | P2 | Tap +, −, fit and station buttons. | Zoom changes in steps; fit restores full extent; scale label updates; controls remain reachable. | Map tools | ☐ | ☐ | |
| MAP-05 | P1 | Switch modes: status, form, g1, g2, company, tests. | Each mode redraws correctly; status shows built layers plus dashed remaining; tests show markers. | All 6 modes | ☐ | ☐ | |
| MAP-06 | P1 | Select each company chip and “كل الشركات”. | Only selected company’s coverage is colored; “all” restores all companies; no stale highlight. | 5 companies | ☐ | ☐ | |
| MAP-07 | P0 | Tap a road line, then tap empty space. | Bottom sheet shows correct ID, length, layer %, remaining, companies; empty tap closes sheet; selected road highlights. | MR1 | ☐ | ☐ | |
| MAP-08 | P1 | In tests/status mode tap a test marker. | Opens correct test detail; green/red/amber indicates pass/fail/pending; “إظهار على الخريطة” works. | Demo tests | ☐ | ☐ | |
| MAP-09 | P2 | Toggle station markers and zoom in/out. | Station dots and `0+000` labels appear at usable zoom; toggle hides them without losing roads. | Stations | ☐ | ☐ | |
| MAP-10 | P1 | Tap GPS with permission allowed. | Requests permission once; blue location dot appears; map pans to position; inside/outside-project toast is accurate. | Allow location | ☐ | ☐ | |
| MAP-11 | P1 | Deny location, then retry with GPS disabled/timeout. | Shows “تعذر الوصول إلى الموقع”; no crash, no stuck spinner, map still usable. | Deny location | ☐ | ☐ | |
| MAP-12 | P1 | Open road sheet → “إضافة قطاع هنا”. | Switches to Execution with road prefilled, form focused/visible, stations empty and date today. | SR1 | ☐ | ☐ | |

## 6) Roads tab (ROAD)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| ROAD-01 | P0 | Open Roads with no filter. | 46 mapped road cards sorted by ID, count “46 طريق”, each shows layer progress and total; no duplicates. | Fresh state | ☐ | ☐ | |
| ROAD-02 | P1 | Search `MR1`, `mr12`, `3.0`, then clear. | Live filtering by ID/length, count updates, clear restores 46; no lag. | Search terms | ☐ | ☐ | |
| ROAD-03 | P1 | Change company filter and sort by ID/length/progress. | Filtered set and order change correctly; selecting “كل الشركات” restores all. | الخليج / length | ☐ | ☐ | |
| ROAD-04 | P2 | Search a non-existent road `ZZZ`. | Empty state with clear message; count 0; no crash or blank table. | `ZZZ` | ☐ | ☐ | |
| ROAD-05 | P0 | Open MR1 detail and verify all blocks. | Length/start/end/parts, section/test counts, layer progress and remaining, company breakdown match baseline calculations. | MR1 | ☐ | ☐ | |
| ROAD-06 | P2 | On a long road, inspect section table and “عرض كل …”. | First 36 rows shown; show-all reveals the rest; scrolling/table width usable; no freeze with 778 records. | MR1 receipts | ☐ | ☐ | |
| ROAD-07 | P1 | Edit then delete a receipt from road detail; cancel once. | Edit form opens prefilled; cancel keeps data; confirmed delete removes row and updates totals/map/remaining. | App-added row | ☐ | ☐ | |
| ROAD-08 | P1 | Open “اختبارات الطريق”, view a test, add one, then focus map. | Detail shows results/status; add prefills road; “خريطة” switches to map and centers that road. | SR1 | ☐ | ☐ | |
| ROAD-09 | P2 | Open the CSV-only warning; inspect multipart MR1/MR5/MR12 LINK 1. | Three unmapped names listed with records; multipart roads show correct part count and continuous station range. | 3 CSV-only roads | ☐ | ☐ | |

## 7) Execution tab (EXEC)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| EXEC-01 | P0 | Add valid segment: MR1, الخليج, form, 0+000→0+200, today; save. | Toast success; record count +1; remaining form −200 m; progress/map/dashboard update; KMZ sync queued. | MR1 / form / 0+200 | ☐ | ☐ | |
| EXEC-02 | P1 | Add g1 and g2 segments on SR1. | Only the selected layer’s progress/remaining changes; other layers unaffected. | SR1 / g1 / g2 | ☐ | ☐ | |
| EXEC-03 | P0 | Submit empty station, `abc`, `-1`, `1+`, and a valid `0+000`. | Invalid inputs show clear validation errors and block save; valid format is accepted. | Invalid stations | ☐ | ☐ | |
| EXEC-04 | P0 | Submit from `0+500` to `0+400`, then equal stations. | “استيشن النهاية يجب أن يكون أكبر من البداية”; save blocked; no record created. | 0+500→0+400 | ☐ | ☐ | |
| EXEC-05 | P1 | Submit beyond road end `0+000→9+999`, and a segment crossing a part gap. | “القطاع خارج نطاق الطريق أو يقع في فجوة بين أجزائه”; save blocked. | MR1 / MR5 | ☐ | ☐ | |
| EXEC-06 | P1 | Re-enter an identical existing segment with same company/date. | Duplicate error “هذا القطاع مسجل بنفس الشركة والتاريخ بالفعل”; save blocked. | Existing row | ☐ | ☐ | |
| EXEC-07 | P1 | Add same company/layer with partial overlap but different dates. | Warning shows overlap length but save is allowed; union coverage is not double-counted. | Overlap 100 m | ☐ | ☐ | |
| EXEC-08 | P1 | Edit an app-added segment: change end 0+200→0+300 and note; save. | Form prefilled; saved values persist; remaining/progress/map/KMZ recalculate by +100 m. | Edit segment | ☐ | ☐ | |
| EXEC-09 | P0 | Delete an app-added segment; cancel first, then confirm. | Cancel keeps record; confirm removes it, updates all totals and KMZ, and closes any edit state. | Delete row | ☐ | ☐ | |
| EXEC-10 | P1 | Inspect remaining per layer; tap a remaining row; toggle “عرض الكل”. | Totals match layer sums; tap prefills road/layer/station/date; show-all expands beyond top 10. | Remaining list | ☐ | ☐ | |
| EXEC-11 | P1 | Use records search, layer/company filters, “إضافاتي/كل الاستلامات”, and “عرض المزيد”. | Search covers road/company/note; filters combine; pagination adds 60 rows; counts accurate. | MR1 / فرمة | ☐ | ☐ | |
| EXEC-12 | P1 | Export sections CSV; open in Excel/Sheets. | UTF-8 BOM, header + all sections, station format `0+000`, Arabic intact, commas/quotes escaped. | 778+ rows | ☐ | ☐ | |
| EXEC-13 | P1 | More/Settings → reset to CSV; confirm; verify tests. | Sections return to exactly 778 CSV rows; app/KMZ additions removed; tests retained; KMZ updates. | Reset | ☐ | ☐ | |

## 8) Tests tab (TEST)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| TEST-01 | P0 | Add CBR on SR1 at `0+500`, result 34, auto status. | Saves, status “مطابق”, card/donut count updates, appears in road detail and map. | CBR 34 | ☐ | ☐ | |
| TEST-02 | P1 | Add CBR 27, auto status. | Status “غير مطابق”; red badge; donut fail count +1; no false pass. | CBR 27 | ☐ | ☐ | |
| TEST-03 | P1 | Add field density 1.94 / 96.5, then 92.0. | 96.5 → pass; 92 → fail; threshold boundary at 95 behaves correctly. | Compaction 96.5 / 92 | ☐ | ☐ | |
| TEST-04 | P1 | Add Proctor 2.12 / 11.8 with auto status. | Status “قيد المراجعة” (no pass rule); values and units displayed correctly. | Proctor | ☐ | ☐ | |
| TEST-05 | P1 | Change test type across all 8 types. | Field set swaps correctly: Proctor, CBR, Sieve, Atterberg, Field Density, Specific Gravity, Chemical, Plate Load; no stale fields. | 8 types | ☐ | ☐ | |
| TEST-06 | P1 | Save one valid record of each type with all fields; inspect summary. | Each saves; summary shows field names/units; cards/list/detail agree; no console error. | 8 records | ☐ | ☐ | |
| TEST-07 | P1 | Edit CBR 34→28, then 30; use auto status. | 28 recalculates to fail; 30 recalculates to pass; edit persists after restart. | 28 / 30 | ☐ | ☐ | |
| TEST-08 | P2 | Override status manually pass/fail/pending, then return to auto. | Manual value respected; auto recalculates from current results; no stuck stale badge. | Manual override | ☐ | ☐ | |
| TEST-09 | P0 | Submit blank station, `abc`, `-1`, and no road. | Error “أدخل طريقًا واستيشنًا صالحًا (0+500)”; modal stays open; no record created. | Invalid test | ☐ | ☐ | |
| TEST-10 | P1 | Delete a test; cancel first, then confirm. | Cancel keeps; confirm removes; counts/donut/road detail/KMZ update; no orphan marker. | Delete test | ☐ | ☐ | |
| TEST-11 | P1 | Filter by type, road, status (pass/fail/pending) in combinations. | List/count narrow correctly; “الكل” resets; empty state shown when no match. | CBR / SR1 / pass | ☐ | ☐ | |
| TEST-12 | P1 | Verify donut, pass rate, average CBR and average compaction. | Counts match records; rate uses pass/(pass+fail); averages correct; “—” when no data. | Demo + new tests | ☐ | ☐ | |
| TEST-13 | P0 | Open test detail; “إظهار على الخريطة”; restart app. | Detail shows all values; map centers correct road and test mode; test persists across restart. | Demo test | ☐ | ☐ | |

## 9) More tab (MORE)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| MORE-01 | P0 | Expand main-network table; compare all rows/totals. | 7 company rows + total; 153.5 km, form 88.93%, g1 83.25%, g2 39.86%, total 83.18%; matches PDF. | Main PDF | ☐ | ☐ | |
| MORE-02 | P1 | Expand center table. | 3 companies + total 6.73 km / 30.75%; expand/collapse works; figures match PDF. | Center PDF | ☐ | ☐ | |
| MORE-03 | P1 | Expand basins table. | 4 companies + total 32 basins; drilling 84.38%; 1000 m³ 92.19%; notes visible. | Basins PDF | ☐ | ☐ | |
| MORE-04 | P1 | Inspect “المصادر والمرفقات”. | 7 sources: 3 PDF, CSV, KML, PY, HTML; correct icons/descriptions; no network requirement. | 7 sources | ☐ | ☐ | |
| MORE-05 | P0 | Open each of the 3 PDFs in native viewer; scroll/zoom; press back. | PdfActivity opens each file, pages render with Arabic/figures, zoom/scroll work, back returns to app, no crash. | 3 PDFs | ☐ | ☐ | |
| MORE-06 | P2 | Open CSV/KML/PY/HTML text sources; share one. | Modal shows text (first 30k chars with note); share sheet opens; no encoding corruption. | sections.csv | ☐ | ☐ | |
| MORE-07 | P2 | Change username, return home, restart. | Greeting updates immediately and after restart; empty name acceptable. | “م. عمرو” | ☐ | ☐ | |
| MORE-08 | P1 | Change PIN from More; verify login behavior. | Same result as RUN-11: old fails, new works, persists. | New PIN 4321 | ☐ | ☐ | |
| MORE-09 | P1 | Reset sections to CSV; confirm. | 778 CSV rows exactly; app/KMZ additions removed; tests retained; totals recomputed. | Reset | ☐ | ☐ | |
| MORE-10 | P1 | Clear all tests; confirm. | Test list empty, donut zero, road test sections empty; sections unchanged. | Clear tests | ☐ | ☐ | |
| MORE-11 | P1 | Logout from More; confirm. | Login screen shown; session cleared; reopening still logged out. | Logout | ☐ | ☐ | |
| MORE-12 | P0 | Export backup JSON; validate structure. | Valid JSON includes sections, tests, settings, meta, version; filename `minya_backup_YYYY-MM-DD.json`. | Backup export | ☐ | ☐ | |
| MORE-13 | P1 | Import backup using merge. | Summary shows section/test counts; only new IDs added; existing rows remain; no duplicates. | Backup merge | ☐ | ☐ | |
| MORE-14 | P1 | Import backup using replace. | State exactly equals backup; tables/charts/map refresh; confirmation required. | Backup replace | ☐ | ☐ | |
| MORE-15 | P1 | Import corrupt JSON and JSON with missing arrays; also cancel picker. | Clear error toast, no state change, no crash; cancel leaves data intact. | `{bad}` / `{}` | ☐ | ☐ | |
| MORE-16 | P2 | Inspect About and KML inventory. | v1.0.0, build date, 46 roads / 778 sections, client name; KML 6,895/6,873/18 / 3,551,402 bytes. | About | ☐ | ☐ | |

## 10) KMZ integration (KMZ)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| KMZ-01 | P0 | More → “ربط KMZ” → choose/create `Minya_Roads.kmz` in Downloads. | SAF picker opens; after selection chip becomes “KMZ متزامن”; file exists; initial sync occurs; name/time shown. | test.kmz | ☐ | ☐ | |
| KMZ-02 | P0 | With auto-sync on, add a segment; wait ~1 s; inspect KMZ. | File mtime/content updates automatically; new Placemark has `minya_app`, company, road, layer, from, to, date, note ExtendedData. | Added segment | ☐ | ☐ | |
| KMZ-03 | P1 | Edit and delete a segment; add/edit/delete a test. | Each change rewrites linked KMZ within ~1 s; deleted item disappears; no stale placemarks. | CRUD actions | ☐ | ☐ | |
| KMZ-04 | P1 | Tap “مزامنة الآن”. | Immediate write, success toast, last-sync timestamp updates; works even if auto-sync off. | Manual sync | ☐ | ☐ | |
| KMZ-05 | P1 | Turn auto-sync off; add a segment; turn on and add another. | Off = no file write, chip indicates linked not synced; on = subsequent change writes successfully. | Toggle | ☐ | ☐ | |
| KMZ-06 | P0 | Export KMZ from home/More; save to Downloads or share. | `Minya_Roads.kmz` valid ZIP; `doc.kml` present; icon files present; success toast; no truncation. | Export | ☐ | ☐ | |
| KMZ-07 | P1 | Open exported KMZ in Google Earth/Google Earth Pro or validate XML. | Opens without errors; 46 road folders/lines; Arabic balloons; section and test placemarks visible. | Exported KMZ | ☐ | ☐ | |
| KMZ-08 | P1 | Compare exported KMZ contents with app state. | All 778 baseline + app/KMZ sections and all tests included exactly once; no missing geometry/attributes. | Full state | ☐ | ☐ | |
| KMZ-09 | P0 | Import a KMZ with 2 new + 2 existing records; choose “دمج”. | Summary: 2 new, 2 duplicate; only 2 new added; existing untouched; tests merged too. | Merge file | ☐ | ☐ | |
| KMZ-10 | P1 | Import same file with “استبدال البيانات الحالية”. | Sections/tests exactly match imported file; previous additions removed; confirmation shown; totals refresh. | Replace file | ☐ | ☐ | |
| KMZ-11 | P1 | Test dedupe: same section with different date, then identical date; same test values. | Different date = new row; identical company/road/layer/from/to/date = duplicate; test key includes type/station/date/results. | Dedupe pairs | ☐ | ☐ | |
| KMZ-12 | P0 | Import a truncated/corrupt `.kmz`/`.kml` and a renamed non-KML file. | Error “ملف KML غير صالح” or equivalent; no crash; existing state unchanged. | corrupt.kmz | ☐ | ☐ | |
| KMZ-13 | P1 | Import a valid KML with no app sections/tests. | “لم يتم العثور على قطاعات أو اختبارات”; import modal does not open; state unchanged. | empty.kml | ☐ | ☐ | |
| KMZ-14 | P0 | Revoke SAF permission or delete/move the linked file, then edit a section/sync. | Error toast, no crash, app data intact; chip warns; re-linking restores sync. | Revoked URI | ☐ | ☐ | |
| KMZ-15 | P1 | Unlink KMZ; edit data; relink; restart app. | Unlink stops writes, existing file remains; relink resumes; link survives restart and auto-sync still works. | Unlink/relink | ☐ | ☐ | |

## 11) Platform, offline, RTL and resilience (PLAT)

| ID | Sev | Test / steps | Expected result | Test data | Pass | Fail | Notes |
|---|---|---|---|---|---|---|---|
| PLAT-01 | P0 | Enable airplane mode and disable Wi-Fi; cold start; visit every tab; open PDFs; export/import. | Everything works offline; no error dialogs or blank screens; no dependency on network. | Airplane mode | ☐ | ☐ | |
| PLAT-02 | P1 | Inspect manifest and logcat/proxy during a session. | No `INTERNET` permission; no outbound HTTP requests; WebView loads only `file:///android_asset`. | Manifest/logcat | ☐ | ☐ | |
| PLAT-03 | P1 | Rotate portrait↔landscape on every tab and inside modal/sheet. | No crash; layout reflows; data/form input retained; map/chart redraw; back stack sane. | Rotation | ☐ | ☐ | |
| PLAT-04 | P1 | Background app 10 min via Home, then resume; also lock/unlock screen. | App resumes with same tab/scroll/data; no reload, logout, or state loss. | Background | ☐ | ☐ | |
| PLAT-05 | P1 | Press system Back from modal → sheet → road detail → non-home tab → home. | Closes top layer first, then detail, then returns home; does not exit unexpectedly. | Back chain | ☐ | ☐ | |
| PLAT-06 | P2 | Press Back on login screen; reopen app. | App exits cleanly (or stays login); reopen shows login; no crash. | Back at login | ☐ | ☐ | |
| PLAT-07 | P1 | Fill storage to <100 MB; try open/app update/export/backup/sync. | Clear error message, no ANR, no partial/corrupt file, app remains usable after freeing space. | Low storage | ☐ | ☐ | |
| PLAT-08 | P1 | Load 778 + 300 app sections and 200 tests; scroll, search, chart, map, KMZ export. | Interactions remain responsive (target ≤3 s), no OOM/ANR, totals consistent, export completes. | 1,078 sections | ☐ | ☐ | |
| PLAT-09 | P0 | Full RTL audit: nav order, tables, forms, filters, bottom sheet, mixed Arabic/English. | Home is rightmost; table columns read right-to-left; labels align right; `MR1`, `0+000`, numbers stay LTR without punctuation reversal. | Arabic locale | ☐ | ☐ | |
| PLAT-10 | P1 | Inspect Cairo in UI, Aref in signature/headings, Arabic ligatures and PDF text. | No tofu/missing glyphs; signature “اعداد م عمرو” correct; headings/body readable at 240 dpi. | Fonts | ☐ | ☐ | |
| PLAT-11 | P2 | Set font size/display size to large; enter long note and long company/road text. | No clipped buttons/fields; text wraps or truncates with ellipsis; tables remain scrollable. | Font scale 1.3/1.5 | ☐ | ☐ | |
| PLAT-12 | P1 | Kill process (`adb shell am force-stop`) during save/export/sync; reopen. | State loads intact, no corrupt JSON/KMZ, no duplicate rows; interrupted export can be retried. | Force-stop | ☐ | ☐ | |

## 12) Summary and sign-off

| Area | Tests | P0 | P1 | P2 | P3 |
|---|---:|---:|---:|---:|---:|
| PRE — Pre-install | 9 | 5 | 3 | 1 | 0 |
| RUN — Install/login | 14 | 6 | 6 | 2 | 0 |
| HOME — Dashboard | 8 | 1 | 3 | 4 | 0 |
| MAP — Map | 12 | 2 | 8 | 2 | 0 |
| ROAD — Roads | 9 | 2 | 4 | 3 | 0 |
| EXEC — Execution | 13 | 4 | 9 | 0 | 0 |
| TEST — Soil tests | 13 | 3 | 9 | 1 | 0 |
| MORE — Tables/sources/settings | 16 | 3 | 10 | 3 | 0 |
| KMZ — KMZ integration | 15 | 6 | 9 | 0 | 0 |
| PLAT — Platform/resilience | 12 | 2 | 8 | 2 | 0 |
| **TOTAL** | **121** | **34** | **69** | **18** | **0** |

**Release gate:** all 34 P0 tests must pass; no open P0/P1 data-loss, signature, login, KMZ sync, PDF, or official-figure defect. P1 failures need owner + accepted workaround before release.
**Sign-off:** QA ____________  **Date** ____________  **Build hash** ______________________________  **Decision:** ☐ Release  ☐ Conditional  ☐ Reject
