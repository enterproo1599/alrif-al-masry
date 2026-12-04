#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
فحص سلامة ملف app/assets/sources/sections.csv

الفحوصات:
  1) الهيدر (الترويسة) مطابقة للمتوقع: company,road,layer,from,to,date,note
  2) عدد الصفوف (يُطبع، والصفر يُعتبر فشلًا)
  3) layer ∈ {form, g1, g2}
  4) from و to بتنسيق محطة صالح (K+MMM) وقيمتها الرقمية from < to
  5) التاريخ بصيغة YYYY-MM-DD ويمثل تاريخًا حقيقيًا ومعقولًا (2000–2100)
  6) company و road غير فارغين
  7) ترتيب المحطات: من-محطة غير متناقصة داخل كل مجموعة (الشركة، الطريق، الطبقة) — يُبلَّغ عنها ولا تُفشل
  8) التكرارات التامة (كل الحقول متطابقة) — تُبلَّغ ولا تُفشل
  9) تداخلات المقاطع داخل نفس (الشركة، الطريق، الطبقة)، مع تمييز التداخل الاحتوائي (subset) — تُبلَّغ ولا تُفشل
 10) الطرق الموجودة في CSV وغير موجودة في هندسة data.js — تُدرج كمعلومة (INFO) لا كفشل

الخروج بصفر (PASS) طالما لا توجد أعطال بنيوية (فساد حقيقي). التحذيرات والملاحظات لا تغيّر كود الخروج.
الاستخدام: python3 tools/check_csv.py [--csv PATH] [--data-js PATH] [--max-list N]
"""

import argparse
import csv
import json
import re
import sys
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path

EXPECTED_HEADER = ["company", "road", "layer", "from", "to", "date", "note"]
VALID_LAYERS = {"form", "g1", "g2"}
STATION_RE = re.compile(r"^(\d+)\+(\d{3})$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
MIN_YEAR, MAX_YEAR = 2000, 2100

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CSV = REPO_ROOT / "app" / "assets" / "sources" / "sections.csv"
DEFAULT_DATA_JS = REPO_ROOT / "app" / "assets" / "js" / "data.js"

failures = []   # أعطال بنيوية → FAIL + exit 1
warnings = []   # ملاحظات ترتيب/جودة — لا تؤثر على كود الخروج
infos = []      # معلومات فقط — لا تؤثر على كود الخروج


def station_to_m(s):
    m = STATION_RE.match((s or "").strip())
    if not m:
        return None
    return int(m.group(1)) * 1000 + int(m.group(2))


def parse_data_js_roads(path: Path):
    """يعيد مجموعة أسماء الطرق الموجودة في window.BASE داخل data.js، أو يرمي استثناء."""
    src = path.read_text(encoding="utf-8")
    m = re.search(r"window\.BASE\s*=\s*", src)
    if not m:
        raise ValueError("لم يُعثر على window.BASE داخل data.js")
    data, _ = json.JSONDecoder().raw_decode(src[m.end():])
    roads = data.get("roads")
    if not isinstance(roads, dict):
        raise ValueError("window.BASE.roads ليس كائنًا (object)")
    return set(roads.keys())


def show(title, items, max_list, indent="    "):
    print(f"  {title} ({len(items)}):")
    for line in items[:max_list]:
        print(indent + str(line))
    if len(items) > max_list:
        print(f"{indent}… و {len(items) - max_list} أخرى")


def main():
    ap = argparse.ArgumentParser(description="فحص سلامة sections.csv")
    ap.add_argument("--csv", default=str(DEFAULT_CSV), help="مسار ملف sections.csv")
    ap.add_argument("--data-js", default=str(DEFAULT_DATA_JS), help="مسار ملف data.js")
    ap.add_argument("--max-list", type=int, default=15, help="أقصى عدد أسطر مفصلة لكل قسم")
    args = ap.parse_args()

    csv_path = Path(args.csv)
    data_js_path = Path(args.data_js)
    max_list = args.max_list

    print("=" * 64)
    print("فحص sections.csv — تقرير التحقق")
    print("=" * 64)
    print(f"الملف: {csv_path}")

    # ---------- 1) وجود الملف وقراءته ----------
    if not csv_path.is_file():
        failures.append(f"الملف غير موجود: {csv_path}")
        print_summary(0)
        return 1
    raw_bytes = csv_path.read_bytes()
    has_bom = raw_bytes.startswith(b"\xef\xbb\xbf")
    print(f"BOM (UTF-8): {'موجود' if has_bom else 'غير موجود'}")
    try:
        text = raw_bytes.decode("utf-8-sig")
    except UnicodeDecodeError as e:
        failures.append(f"تعذر فك ترميز UTF-8: {e}")
        print_summary(0)
        return 1

    lines = text.splitlines()
    if not lines:
        failures.append("الملف فارغ تمامًا (لا توجد حتى ترويسة)")
        print_summary(0)
        return 1

    # ---------- 2) الترويسة ----------
    header_raw = next(csv.reader([lines[0]]))
    header = [h.strip() for h in header_raw]
    print(f"الترويسة: {header}")
    if header != EXPECTED_HEADER:
        failures.append(f"الترويسة غير مطابقة. المتوقع {EXPECTED_HEADER} والموجود {header}")
    else:
        print("  ✓ الترويسة مطابقة")

    rows = list(csv.DictReader(text.splitlines()))
    row_count = len(rows)
    print(f"عدد الصفوف (بدون الترويسة): {row_count}")
    if row_count == 0:
        failures.append("لا توجد أي صفوف بيانات")

    # صفوف غير متسقة الأعمدة (DictReader يضع الزائد تحت مفتاح None والناقص كـ None)
    ragged = [i + 2 for i, r in enumerate(rows) if None in r or any(v is None for v in r.values())]
    if ragged:
        failures.append(f"صفوف بعدد أعمدة غير مطابق للترويسة (أسطر: {ragged[:20]})")

    # ---------- 3)–6) فحص كل صف ----------
    bad_layer, bad_station, bad_from_to, bad_date, bad_company, bad_road = [], [], [], [], [], []
    for i, r in enumerate(rows):
        line = i + 2  # رقم السطر في الملف (1-based + الترويسة)
        layer = (r.get("layer") or "").strip()
        road = (r.get("road") or "").strip()
        company = (r.get("company") or "").strip()
        f_raw, t_raw = (r.get("from") or "").strip(), (r.get("to") or "").strip()
        d_raw = (r.get("date") or "").strip()

        if layer not in VALID_LAYERS:
            bad_layer.append((line, layer))
        f_m, t_m = station_to_m(f_raw), station_to_m(t_raw)
        if f_m is None or t_m is None:
            bad_station.append((line, f_raw, t_raw))
        elif f_m >= t_m:
            bad_from_to.append((line, f_raw, t_raw))
        if not DATE_RE.match(d_raw):
            bad_date.append((line, d_raw, "الصيغة ليست YYYY-MM-DD"))
        else:
            try:
                d = date.fromisoformat(d_raw)
                if not (MIN_YEAR <= d.year <= MAX_YEAR):
                    bad_date.append((line, d_raw, f"السنة خارج المدى {MIN_YEAR}–{MAX_YEAR}"))
            except ValueError:
                bad_date.append((line, d_raw, "تاريخ غير حقيقي"))
        if not company:
            bad_company.append(line)
        if not road:
            bad_road.append(line)

    if bad_layer:
        failures.append(f"قيم layer غير مسموحة (المسموح: form/g1/g2): {bad_layer[:20]}")
    if bad_station:
        failures.append(f"محطات من/إلى غير صالحة (التنسيق K+MMM): {bad_station[:20]}")
    if bad_from_to:
        failures.append(f"صفوف where from >= to: {bad_from_to[:20]}")
    if bad_date:
        failures.append(f"تواريخ غير سليمة: {bad_date[:20]}")
    if bad_company:
        failures.append(f"صفوف بدون شركة (company فارغ) — الأسطر: {bad_company[:20]}")
    if bad_road:
        failures.append(f"صفوف بدون طريق (road فارغ) — الأسطر: {bad_road[:20]}")

    if not (bad_layer or bad_station or bad_from_to or bad_date or bad_company or bad_road):
        print("  ✓ layer ∈ {form,g1,g2} لكل الصفوف")
        print("  ✓ كل المحطات بالصيغة K+MMM و from < to رقميًا")
        print("  ✓ كل التواريخ بصيغة YYYY-MM-DD وتواريخ حقيقية معقولة")
        print("  ✓ company و road غير فارغين في كل الصفوف")

    # ---------- إحصائيات الطبقات والشركات ----------
    print("\nإحصائيات:")
    print(f"  الطبقات: {dict(Counter((r.get('layer') or '').strip() for r in rows))}")
    print(f"  الشركات: {dict(Counter((r.get('company') or '').strip() for r in rows))}")

    # ---------- 7) ترتيب المحطات داخل (الشركة، الطريق، الطبقة) ----------
    groups = defaultdict(list)
    for i, r in enumerate(rows):
        key = ((r.get("company") or "").strip(), (r.get("road") or "").strip(), (r.get("layer") or "").strip())
        groups[key].append((i + 2, station_to_m((r.get("from") or "").strip())))
    order_issues = []
    for key, items in groups.items():
        prev = None
        for line, f_m in items:
            if f_m is None:
                continue
            if prev is not None and f_m < prev[1]:
                order_issues.append(f"السطر {line}: محطة البداية {f_m} أصغر من السابقة {prev[1]} — {key}")
            prev = (line, f_m)
    print("\n[7] ترتيب المحطات داخل (الشركة، الطريق، الطبقة):")
    if order_issues:
        warnings.extend(order_issues)
        show("مخالفات ترتيب (غير قاتلة)", order_issues, max_list)
    else:
        print("  ✓ الترتيب غير متناقص في كل المجموعات")

    # ---------- 8) التكرارات التامة ----------
    exact_counts = Counter(tuple((r.get(c) or "").strip() for c in EXPECTED_HEADER) for r in rows)
    exact_dups = [(k, v) for k, v in exact_counts.items() if v > 1]
    print("\n[8] التكرارات التامة (كل الحقول متطابقة):")
    if exact_dups:
        dup_lines = [f"{v}× {dict(zip(EXPECTED_HEADER, k))}" for k, v in exact_dups]
        warnings.extend([f"تكرار تام: {d}" for d in dup_lines])
        show("صفوف مكررة تمامًا (غير قاتلة)", dup_lines, max_list)
    else:
        print("  ✓ لا توجد تكرارات تامة")

    # ---------- 9) تداخلات المقاطع (مع تمييز subset) ----------
    overlap_lines, subset_lines = [], []
    for key, items in groups.items():
        ivs = []
        for i, r in enumerate(rows):
            k = ((r.get("company") or "").strip(), (r.get("road") or "").strip(), (r.get("layer") or "").strip())
            if k != key:
                continue
            f_m, t_m = station_to_m((r.get("from") or "").strip()), station_to_m((r.get("to") or "").strip())
            if f_m is not None and t_m is not None:
                ivs.append((f_m, t_m, i + 2))
        for i in range(len(ivs)):
            a1, b1, l1 = ivs[i]
            for j in range(i + 1, len(ivs)):
                a2, b2, l2 = ivs[j]
                if a1 < b2 and a2 < b1:  # تداخل فعلي
                    is_subset = (a1 <= a2 and b2 <= b1) or (a2 <= a1 and b1 <= b2)
                    msg = f"الأسطر {l1} و {l2}: [{a1}–{b1}] × [{a2}–{b2}] — {key}" + (" (احتواء subset)" if is_subset else "")
                    (subset_lines if is_subset else overlap_lines).append(msg)
    print("\n[9] تداخلات المقاطع داخل (الشركة، الطريق، الطبقة):")
    all_overlap_notes = subset_lines + overlap_lines
    if all_overlap_notes:
        warnings.extend([f"تداخل مقاطع: {m}" for m in all_overlap_notes])
        show(f"تداخلات احتوائية/جزئية (غير قاتلة) — احتواء: {len(subset_lines)}، جزئي: {len(overlap_lines)}",
             all_overlap_notes, max_list)
    else:
        print("  ✓ لا توجد تداخلات")

    # ---------- 10) طرق موجودة في CSV وغير موجودة في هندسة data.js ----------
    print("\n[10] طرق CSV بدون هندسة في data.js (معلومة فقط):")
    csv_roads = sorted({(r.get("road") or "").strip() for r in rows if (r.get("road") or "").strip()})
    try:
        js_roads = parse_data_js_roads(data_js_path)
        missing = [r for r in csv_roads if r not in js_roads]
        if missing:
            for r in missing:
                infos.append(f"INFO: الطريق «{r}» موجود في CSV ولا توجد له هندسة في data.js")
            print(f"  INFO — طرق بدون هندسة ({len(missing)}): {', '.join(missing)}")
        else:
            print("  ✓ كل طرق CSV لها هندسة في data.js")
    except Exception as e:
        warnings.append(f"تعذر قراءة/تحليل {data_js_path}: {e}")
        print(f"  تحذير: تعذر تحليل data.js ({e})")

    print_summary(row_count)
    return 1 if failures else 0


def print_summary(row_count):
    print("\n" + "=" * 64)
    print("الملخص:")
    print(f"  الصفوف المفحوصة: {row_count}")
    print(f"  أعطال بنيوية (FAIL): {len(failures)}")
    for f in failures:
        print(f"    ✗ {f}")
    print(f"  تحذيرات (لا تُسقط الفحص): {len(warnings)}")
    print(f"  ملاحظات INFO: {len(infos)}")
    for i in infos:
        print(f"    {i}")
    if failures:
        print("النتيجة: FAIL — توجد أعطال حقيقية في الملف")
    else:
        print("النتيجة: PASS — لا توجد أعطال بنيوية (التحذيرات/المعلومات للعلم فقط)")
    print("=" * 64)


if __name__ == "__main__":
    sys.exit(main())
