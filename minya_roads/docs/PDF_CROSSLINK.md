# PDF ↔ BASE ↔ App Crosslink

Scope: the three official progress reports in `uploads/*.pdf.txt`, `base.json`, and the
rendering in `app/assets/js/data.js` / `app/assets/js/app.js`. This document maps every
official row to its `BASE` array and to the screen where it is shown, then records every
value/name/date conflict. No app, data, or PDF file is changed by this document.

Official files:
- Main network: `uploads/Copy of موقف تنفيذي  الريف مشروع مزراعتك في مصر1-9.pdf.txt`
- Service centre: `uploads/موقف تنفيذي  الريف مشروع المجمع الخدمي بمنطقة غرب غرب المنيا.pdf.txt`
- Basins: `uploads/موقف تنفيذي  الريف   الاحواض-6.pdf.txt`

## 1) Source-of-truth policy

1. **Official PDF numbers are official.** `B.comps`, `B.ctotal`, `B.cx`, `B.cxt`, `B.bas`
   and `B.bast` are copied from the PDFs and must be displayed as issued, even when a PDF
   row is internally inconsistent. Never “fix” an official number silently.
2. **CSV numbers are computed.** Anything derived from `state.sections` (coverage,
   remaining, weekly totals, `getTotals()`) is labelled **«محسوب من الاستلامات»** and is
   not allowed to replace or overwrite an official PDF value.
3. **App additions are separate.** Sections with `source:'app'` or `source:'kmz'` are
   excluded from official totals and shown as «إضافات التطبيق».
4. **Show both when they conflict.** Official first, computed second, with the date and
   source visible. Do not collapse them into one unlabeled number.
5. **Dates are per table.** Main network and service centre are `23/11/2026`; basins are
   `05/11/2026`; CSV receptions end `2026-11-10`. A single global date is misleading.
6. **Canonical names, PDF aliases preserved.** Use the app name, but keep the PDF spelling
   in a tooltip/subtext. Do not merge the two contract rows of the same company.

## 2) BASE field map

`comps`, `ctotal`, `cx`, `cxt` (14 fields):

| Index | Meaning |
|---|---|
| 0 | company / total label |
| 1 | length, km |
| 2 / 3 | cutting total / executed, m³ |
| 4 / 5 | filling total / executed, m³ |
| 6 / 7 / 8 | form executed m.ط / form % / form remaining m.ط |
| 9 / 10 | g1 (زلطية أولى) m.ط / % |
| 11 / 12 | g2 (زلطية ثانية) m.ط / % |
| 13 | overall execution % (PDF weighted value) |

`bas`, `bast` (11 fields):

| Index | Meaning |
|---|---|
| 0 | company / total label |
| 1 / 2 | number of 6000 m³ basins / executed count |
| 3 / 4 / 5 | 6000 m³ cutting total / executed, m³ / % |
| 6 / 7 | number of 1000 m³ basins / executed count |
| 8 / 9 / 10 | 1000 m³ cutting total / executed, m³ / % |

Basin percentages are **count-based** (`24/26 = 92.31%`), not volume-based. Volumes are
stored separately (`144,040` and `132,960` m³).

## 3) Official row crosslink

Main values below are `length | form m | form % | g1 m | g1 % | g2 m | g2 % | overall %`.
Home cards = **الرئيسية → الشركات (الشبكة الرئيسية)**. Main table = **المزيد → الجداول
الرسمية → الشبكة الرئيسية**. The Roads company filter uses only `B.comps[i][0]` names.

| PDF row | BASE | Values shown | App surface |
|---|---|---|---|
| الخليج | `B.comps[0]` | 58.2 / 56,941 / 97.77 / 55,376 / 95.08 / 9,460 / 16.24 / 82.77 | Home company card; More main row 1 |
| الاندلس | `B.comps[1]` | 22.5 / 22,518 / 100 / 22,518 / 100 / 22,518 / 100 / 100 | Home card «الأندلس»; More row 2 |
| الفرماوي | `B.comps[2]` | 23.9 / 23,877 / 100 / 18,580 / 77.82 / 3,520 / 14.74 / 83.88 | Home card; More row 3 |
| فادماك | `B.comps[3]` | 12.65 / 4,880 / 38.58 / 3,020 / 23.87 / 720 / 5.69 / 40.37 | Home card; More row 4 |
| ام تي | `B.comps[4]` | 22.7 / 22,680 / 100 / 22,680 / 100 / 19,359 / 85.36 / 97.80 | Home card «ام تي ناشيونال»; More row 5 |
| الاندلس (2nd row) | `B.comps[5]` | 5.6 / 5,608 / 100 / 5,608 / 100 / 5,608 / 100 / 100 | Home card «الأندلس 2»; More row 6 |
| الفرماوي (2nd row) | `B.comps[6]` | 7.9 / 0 / 0 / 0 / 0 / 0 / 0 / 5.00 | Home card «الفرماوي 2»; More row 7 |
| الإجمالي | `B.ctotal` | 153.5 / 136,504 / 88.93 / 127,782 / 83.25 / 61,185 / 39.86 / 83.18 | Home ring, KPI grid, project card; More total row; top-bar subtitle |

Service centre values use the same field order. Only the More table and the Home project
card use these rows; the Home company cards are main-network only.

| PDF row | BASE | Values shown | App surface |
|---|---|---|---|
| الفتح | `B.cx[0]` | 2.2 / 975 / 44.93 / 546 / 25.16 / 276 / 12.72 / 35.19 | More → المجمع الخدمي row 1 |
| سيفن ستار | `B.cx[1]` | 2.4 / 969 / 40.71 / 720 / 30.25 / 0 / 0 / 49.80 | More → المجمع row 2 |
| المصرية | `B.cx[2]` | 2.2 / 150 / 6.88 / 0 / 0 / 0 / 0 / 18.70 | More → المجمع row 3 |
| الإجمالي | `B.cxt` | 6.73 / 2,094 / 31.11 / 1,266 / 18.81 / 276 / 0 / 30.75 | Home project card; More total row |

Basin values are `6000 basins | executed | % | 1000 basins | executed | %`. Rows appear
only in **المزيد → الجداول الرسمية → الأحواض**; the Home project card uses the total.

| PDF row | BASE | Values shown | App surface |
|---|---|---|---|
| لا الع (PDF) / العلا | `B.bas[0]` | 26 / 24 / 92.31 / 156 / 144 / 92.31 | More → الأحواض row 1 |
| الخليج | `B.bas[1]` | 2 / 2 / 100 / 12 / 12 / 100 | More → الأحواض row 2 |
| جمعة بدر | `B.bas[2]` | 2 / 0 / 0 / 12 / 12 / 100 | More → الأحواض row 3 |
| سيفن ستار | `B.bas[3]` | 2 / 1 / 50 / 12 / 9 / 75 | More → الأحواض row 4 |
| الإجمالي | `B.bast` | 32 / 27 / 84.38 / 192 / 177 / 92.19 | Home project card; More total row |

The Roads filter and map/execution company chips use `B.comps` or `C.COS`, not the official
row values. `C.COS` has five base companies and therefore does **not** list «الأندلس 2» or
«الفرماوي 2»; that is a filter limitation, not a missing PDF row.

## 4) Discrepancies and exact UI wording

### D1 — Main network: 154.5 km title vs 153.5 km table (highest severity)
PDF title says **154.5 كم**; the table total is **153.5 كم**; the seven rows sum to
**153.45 كم** (rounds to 153.5). `B.ctotal[1]` is `153.5`, the More table shows 153.5,
but the Home project card hardcodes **154.5 كم**.
UI wording: **«طول الشبكة: 153.5 كم (إجمالي جدول PDF) — العنوان الرسمي يذكر 154.5 كم»**.
On the Home card use `B.ctotal[1]` and the short label **«153.5 كم · جدول رسمي»**, never
the bare title value.

### D2 — Service centre: 7 km title vs 6.73 km total vs 6.80 km row sum
PDF title says **7 كم**; total says **6.73 كم**; rows `2.2 + 2.4 + 2.2 = 6.80 كم`.
`B.cxt[1]` is `6.73`; both Home and More show 6.73. Do not present 6.80 as the official
total, and do not repeat the title’s 7 km as measured length.
UI wording: **«المجمع الخدمي: 6.73 كم (إجمالي الجدول) · مجموع صفوف الشركات 6.80 كم ·
العنوان يذكر 7 كم»**.

### D3 — Service centre g2: 276 m executed but 0.00% total
`B.cxt[11]=276` and `B.cxt[12]=0.00`. The Fath row has `276 m / 12.72%`, while the total
shows the same 276 m as 0.00%. Arithmetic `276 / 6,730 m = 4.10%`; even the row value
`276 / 2,200 m = 12.55%`, not 12.72%. `BASE` correctly preserves the PDF, but the UI must
not imply “zero work” when 276 m exist.
UI wording: **«زلطية ثانية: 276 م.ط منفذة — نسبة PDF الرسمية 0.00% (غير متسقة؛ المحسوب
4.1%)»**. Keep 0.00% in the official column with a footnote; show 4.1% only as computed.

### D4 — Main form remaining has a 12 m arithmetic gap
`B.ctotal[6]=136,504`, `B.ctotal[8]=16,984`, sum `153,488`, while `B.ctotal[1]=153.5 km`
(`153,500 m`). The official remaining value implies 153,488 m. Do not derive one from the
other in the UI.
UI wording: **«الفرمة المتبقية رسميًا: 16,984 م.ط (كما وردت في PDF)»**. Do not show
`153,500 − 136,504 = 16,996` as if it were official.

### D5 — Overall percentages are not simple weighted averages
Main total `83.18%` is not the length-weighted row average (`80.82%`); centre total
`30.75%` is not the row average (`35.01%`). They are the PDF’s weighted/overall values.
UI wording: **«نسبة إجمالية رسمية بأوزان التقرير: 83.18% (ليست متوسطًا حسابيًا)»** and
**«نسبة إجمالية رسمية: 30.75% (ليست متوسطًا حسابيًا)»**. Never relabel them «متوسط».

### D6 — Home basins card displays 192.00% instead of a percentage
`app.js` uses `B.bast[6]` for the Home «الأحواض» card. That field is the **total count of
1000 m³ basins (192)**, not a percentage, so the card reads **192.00%** and draws a
192%-wide bar. The correct official percentages are `B.bast[5]=84.38%` (6000 m³) and
`B.bast[10]=92.19%` (1000 m³).
UI wording: **«الأحواض: 84.38% (سعة 6000 م³) · 92.19% (سعة 1000 م³)»**. Use 84.38 for
the single progress bar or show two bars; never use `B.bast[6]` as a percent.

### D7 — “32 basins” is only the 6000 m³ group
The Home card says **«32 حوضًا · 4 شركات»**, but the PDF also has **192 basins of 1000 m³**
(`B.bast[6]`). “32” is the 6000 m³ count (`B.bast[1]`), not the total number of basins.
UI wording: **«32 حوضًا سعة 6000 م³ + 192 حوضًا سعة 1000 م³ · 4 شركات»**. If space is
tight: **«32 حوضًا كبيرًا + 192 حوضًا صغيرًا»**.

### D8 — Dates: 23/11 vs 05/11 vs 10/11
Main and centre PDFs are dated **23/11/2026**, basins **05/11/2026**, and CSV receptions
end **2026-11-10**. `BASE` stores this correctly (`asOf`, `cxAsOf`, `basAsOf`,
`secsAsOf`), but the Home header and top bar show only 23/11.
UI wording: top bar **«موقف الشبكة 23/11/2026»**; basins accordion **«الأحواض — 05/11/2026»**;
computed block **«محسوب من الاستلامات حتى 10/11/2026»**. A combined label may say:
**«الشبكة/المجمع 23/11/2026 · الأحواض 05/11/2026 · الاستلامات 10/11/2026»**.

### D9 — Company name variants
PDF uses `الاندلس` (no hamza), `ام تي`, and repeats `الاندلس` / `الفرماوي` as rows 6/7;
`BASE` uses `الأندلس`, `ام تي ناشيونال`, `الأندلس 2`, `الفرماوي 2`. Basins PDF prints
`لا الع`; `BASE` uses `العلا`. These are names only; all numeric rows match.
UI wording: **«الأندلس (في PDF: الاندلس)»**, **«الأندلس — عقد 2 (في PDF: الاندلس)»**,
**«الفرماوي — عقد 2 (في PDF: الفرماوي)»**, **«ام تي ناشيونال (في PDF: ام تي)»**,
**«العلا (في PDF: لا الع)»**. Keep the two contract rows separate; do not merge them.

### D10 — الفرماوي 2 shows 5.00% with no recorded layers
PDF row 7 has form `0 / 0%`, g1 `0 / 0%`, g2 `0 / 0%`, yet overall `5.00%`. `BASE`
copies this exactly. Footnote it rather than deriving a zero.
UI wording: **«5.00% رسمي — لا توجد كميات فرمة أو زلطية مسجلة في هذا الصف (0)»**.

### D11 — Minor PDF rounding differences (do not normalize)
Main fill total `149,198 m³` vs row sum `149,199 m³` (1 m³); main row sums `153.45 km` vs
total `153.5 km`; centre row sums `6.80 km` vs total `6.73 km`. These are rounding/source
differences, not data-entry errors in `BASE`.
UI wording: show the official total and add **«قد تختلف مجموع الصفوف عن الإجمالي بسبب
التقريب في تقرير PDF»** in the table footer.

## 5) Wiring rules for the More/Home screens

- Render every official row from its array (`B.comps`, `B.cx`, `B.bas`); never hardcode a
  row value in a card or label.
- Home «المشروعات» must use `B.ctotal[1]`, `B.cxt[1]`, `B.bast[1]`, `B.bast[5]`,
  `B.bast[6]`, `B.bast[10]`; the current hardcoded `154.5` and `B.bast[6]` are D1/D6.
- Official badges: **«رسمي — PDF»**; computed badges: **«محسوب — CSV»**; app additions:
  **«إضافة التطبيق»**.
- Do not use the main-network date for basins, and do not use `B.ctotal` for the service
  centre or basins.
- Cross-links from a company name should open the main table row; from the centre/basins
  project card, open the matching accordion (`data-key="main|center|basins"`), not the
  company cards.

## 6) Acceptance checks

- [ ] Sum of `B.comps[1]` is 153.45 and matches the seven PDF rows.
- [ ] Sum of `B.cx[1]` is 6.80 and total `B.cxt[1]` is 6.73.
- [ ] `B.cxt[11]=276` is displayed with a note about `B.cxt[12]=0.00`.
- [ ] Home basins card shows 84.38% / 92.19%, never 192%.
- [ ] Every table shows its own `asOf` date; computed totals show `secsAsOf`.
- [ ] PDF names are visible as aliases; «الأندلس» and «الأندلس 2» remain separate rows.
