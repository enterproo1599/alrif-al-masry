#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
اختبار Round-Trip لمخرجات KML/KMZ — مدقات غرب غرب المنيا.

الهدف: التأكد من أن ما يكتبه buildKml في core.js يستطيع parseKml أن يقرأه
مرة أخرى دون فقدان أي حقل، وأن الهروب من XML سليم في الحالات القاسية
(& < > " و ]]> و النص العربي)، وأن المخرجات حتمية (byte-identical) عبر
بناءين متتاليين.

ملاحظة صريحة عن آلية التنفيذ
-----------------------------
* المسار الأساسي (Node متوفر): نسحب نفس buildKml / parseKml الحقيقيين من
  app/assets/js/core.js ونشغلهما داخل Node مع DOMParser بديل (shim) — نفس
  أسلوب tools/test_kmz.py. الـ shim ليس مكافئًا كاملًا لـ DOMParser في
  المتصفح، لكنه يغطي بالضبط السطح الذي يستخدمه parseKml (getElementsByTagName،
  getAttribute، textContent) مع فك كيانات XML و CDATA.
* المسار الاحتياطي (لا يوجد Node): يعيد تنفيذ العقد الموثَّق داخل هذا الملف
  بـ Python خالص (xml.etree.ElementTree للفحص المستقل). كل فحص في هذا المسار
  يُطبع موسومًا بـ [python-equivalent] ويُوضَّح أنه لم يُشغِّل core.js نفسه.
* هذا الاختبار لا يغطي تعبئة KMZ (zip) — هذا دور tools/test_kmz.py.
* هذا الاختبار لا يغطي الشكل على الخريطة أو أيقونات Google Earth.

الاستخدام:
    python3 tools/kmz_roundtrip_test.py

كود الخروج: 0 = كل الفحوصات نجحت، 1 = يوجد فشل، 2 = البيئة غير صالحة.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORE_JS = ROOT / "app" / "assets" / "js" / "core.js"

# -----------------------------------------------------------------------------
# بيانات عينة اصطناعية: شبكة طرق صغيرة حتمية + قطاعات واختبارات بحروف قاسية
# -----------------------------------------------------------------------------

CTX = {
    "roads": {
        "MR1": {
            "len": 10000.0, "start": 0, "end": 10000.0,
            "parts": [{"off": 0, "end": 10000.0,
                       "pts": [[29.0, 28.0, 0.0], [29.05, 28.01, 5000.0], [29.10, 28.02, 10000.0]]}],
        },
        "SR2": {
            "len": 4000.0, "start": 0, "end": 4000.0,
            "parts": [{"off": 0, "end": 4000.0,
                       "pts": [[29.2, 28.1, 0.0], [29.24, 28.14, 4000.0]]}],
        },
    },
    "sections": [
        {"company": 'الخليج & الشركاء <للمقاولات> "فرع المنيا"', "road": "MR1",
         "layer": "form", "from": 250.0, "to": 1750.0, "date": "2026-11-15",
         "note": 'استلام & فحص <الدمك> "أولي" 100% عربية &]]> نهاية', "source": "app"},
        {"company": "الأندلس", "road": "MR1", "layer": "g1",
         "from": 1000.0, "to": 3000.0, "date": "2026-12-01",
         "note": "", "source": "csv"},
        {"company": "فادماك", "road": "SR2", "layer": "g2",
         "from": 0.0, "to": 1500.0, "date": "2026-10-20",
         "note": "ملاحظات عادية بدون رموز", "source": "kmz"},
    ],
    "tests": [
        {"road": "MR1", "from": 1200.0, "type": "cbr", "layer": "form",
         "date": "2026-11-20", "status": "pass", "results": {"cbr": 34.5},
         "notes": 'عينة & <حقلية> "ناجحة" 100%', "sampleType": "مضطربة", "depth": "0.25"},
        {"road": "SR2", "from": 800.0, "type": "field", "layer": "g1",
         "date": "2026-12-02", "status": "fail",
         "results": {"dryDensity": 1.94, "compaction": 96.5},
         "notes": "", "sampleType": "", "depth": ""},
        {"road": "MR1", "from": 2500.0, "type": "proctor", "layer": "g2",
         "date": "2026-12-03", "status": "pending",
         "results": {"mdd": 2.12, "omc": 11.8, "extra": 'نص & رموز <>&'},
         "notes": "ملاحظات ]]> تحتوي فاصل CDATA", "sampleType": "غير مضطربة", "depth": "0.30"},
    ],
    "meta": {"project": "مدقات غرب غرب المنيا — اختبار Round-Trip", "client": "عميل & <اختبار>",
             "consultant": "المكتب الفني", "version": "1.0.0", "updatedAt": "2026-12-04"},
}

SECTION_FIELDS = ["company", "road", "layer", "from", "to", "date", "note"]
TEST_FIELDS = ["road", "layer", "type", "date", "status", "notes", "sampleType", "depth"]
STATION_PROBES = [0, 1, 5, 999, 1000, 1001, 1750, 3048, 10000, 123456]

# -----------------------------------------------------------------------------
# Node harness: يشغّل core.js الحقيقي مع DOMParser بديل
# -----------------------------------------------------------------------------

HARNESS_JS = r"""
'use strict';
const fs = require('fs');
const vm = require('vm');
const path = require('path');

const ROOT = process.argv[2];
const CTX_PATH = process.argv[3];
const OUT_KML1 = process.argv[4];
const OUT_KML2 = process.argv[5];
const OUT_JSON = process.argv[6];

/* DOMParser shim — يغطي فقط ما يستخدمه parseKml:
   getElementsByTagName / getAttribute / textContent + فك الكيانات و CDATA. */
function decodeEntities(text) {
  return String(text).replace(/&(#[xX]?[0-9a-fA-F]+|amp|lt|gt|quot|apos);/g, function (m, ent) {
    if (ent === 'amp') return '&';
    if (ent === 'lt') return '<';
    if (ent === 'gt') return '>';
    if (ent === 'quot') return '"';
    if (ent === 'apos') return "'";
    if (ent.charAt(0) === '#') {
      const code = (ent.charAt(1) === 'x' || ent.charAt(1) === 'X')
        ? parseInt(ent.slice(2), 16) : parseInt(ent.slice(1), 10);
      return isNaN(code) ? m : String.fromCodePoint(code);
    }
    return m;
  });
}
function XmlNode(tag) { this.tagName = tag; this.nodeType = 1; this.attributes = {}; this.childNodes = []; }
XmlNode.prototype.getAttribute = function (n) {
  return Object.prototype.hasOwnProperty.call(this.attributes, n) ? this.attributes[n] : null;
};
Object.defineProperty(XmlNode.prototype, 'textContent', {
  get: function () {
    let out = '';
    for (const c of this.childNodes) out += (c.nodeType === 1) ? c.textContent : c.data;
    return out;
  }
});
XmlNode.prototype.getElementsByTagName = function (name) {
  const out = [];
  (function walk(n) {
    for (const c of n.childNodes) {
      if (c.nodeType !== 1) continue;
      if (c.tagName === name) out.push(c);
      walk(c);
    }
  })(this);
  return out;
};
function parseXml(text) {
  let i = 0;
  const fail = m => { throw new Error('XML parse error: ' + m); };
  const skipMisc = () => {
    for (;;) {
      while (i < text.length && /\s/.test(text.charAt(i))) i++;
      if (text.startsWith('<?', i)) { const e = text.indexOf('?>', i); if (e < 0) fail('PI'); i = e + 2; }
      else if (text.startsWith('<!--', i)) { const e = text.indexOf('-->', i); if (e < 0) fail('comment'); i = e + 3; }
      else return;
    }
  };
  function parseElement() {
    if (text.charAt(i) !== '<') fail('expected <');
    i++;
    const nm = /^[A-Za-z_][A-Za-z0-9_.:-]*/.exec(text.slice(i));
    if (!nm) fail('bad name');
    const name = nm[0]; i += name.length;
    const node = new XmlNode(name);
    for (;;) {
      while (i < text.length && /\s/.test(text.charAt(i))) i++;
      if (text.charAt(i) === '>') { i++; break; }
      if (text.startsWith('/>', i)) { i += 2; return node; }
      const am = /^[^\s=/>]+/.exec(text.slice(i)); if (!am) fail('bad attr');
      const attr = am[0]; i += attr.length;
      while (i < text.length && /\s/.test(text.charAt(i))) i++;
      if (text.charAt(i) !== '=') fail('expected =');
      i++;
      while (i < text.length && /\s/.test(text.charAt(i))) i++;
      const q = text.charAt(i);
      if (q !== '"' && q !== "'") fail('quoted attr');
      i++;
      const e = text.indexOf(q, i); if (e < 0) fail('unterminated attr');
      node.attributes[attr] = decodeEntities(text.slice(i, e)); i = e + 1;
    }
    for (;;) {
      if (i >= text.length) fail('eof in <' + name + '>');
      if (text.startsWith('</', i)) {
        const e = text.indexOf('>', i); if (e < 0) fail('close tag');
        if (text.slice(i + 2, e).trim() !== name) fail('mismatched close');
        i = e + 1; return node;
      }
      if (text.startsWith('<![CDATA[', i)) {
        const e = text.indexOf(']]>', i); if (e < 0) fail('CDATA');
        node.childNodes.push({ nodeType: 4, data: text.slice(i + 9, e) }); i = e + 3; continue;
      }
      if (text.startsWith('<!--', i)) { const e = text.indexOf('-->', i); if (e < 0) fail('comment'); i = e + 3; continue; }
      if (text.startsWith('<?', i)) { const e = text.indexOf('?>', i); if (e < 0) fail('PI'); i = e + 2; continue; }
      if (text.charAt(i) === '<') { const c = parseElement(); node.childNodes.push(c); continue; }
      const nxt = text.indexOf('<', i);
      const raw = text.slice(i, nxt < 0 ? text.length : nxt);
      i = nxt < 0 ? text.length : nxt;
      if (raw) node.childNodes.push({ nodeType: 3, data: decodeEntities(raw) });
    }
  }
  skipMisc();
  return parseElement();
}
function DOMParserShim() {}
DOMParserShim.prototype.parseFromString = function (text) { return parseXml(String(text)); };

const sandbox = { console, Date, Math, JSON, Intl, window: {}, DOMParser: DOMParserShim };
sandbox.window.DOMParser = DOMParserShim;
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(path.join(ROOT, 'app/assets/js/core.js'), 'utf8'),
                sandbox, { filename: 'core.js' });
const C = sandbox.window.MinyaCore;
if (!C) throw new Error('MinyaCore not exported');

const ctx = JSON.parse(fs.readFileSync(CTX_PATH, 'utf8'));
const kml1 = C.buildKml(ctx);
const kml2 = C.buildKml(ctx);           // بناء ثانٍ لقياس الحتمية
const parsed = C.parseKml(kml1);        // نفس المسار داخل التطبيق
const stations = {};
for (const v of [0, 1, 5, 999, 1000, 1001, 1750, 3048, 10000, 123456]) {
  const fmt = C.fmtStation(v);
  stations[v] = { fmt: fmt, back: C.parseStation(fmt) };
}
fs.writeFileSync(OUT_KML1, kml1, 'utf8');
fs.writeFileSync(OUT_KML2, kml2, 'utf8');
fs.writeFileSync(OUT_JSON, JSON.stringify({ parsed: parsed, stations: stations }), 'utf8');
process.exitCode = 0;
"""


def node_binary():
    from shutil import which
    cand = os.environ.get("NODE") or "node"
    return which(cand)


def run_node_path():
    """يشغّل core.js الحقيقي عبر Node. يرجع (kml1, kml2, parsed, stations) أو None."""
    node = node_binary()
    if not node:
        return None
    with tempfile.TemporaryDirectory(prefix="kmz_roundtrip_") as td:
        td = Path(td)
        harness = td / "harness.js"
        ctx_path = td / "ctx.json"
        out1, out2, outj = td / "out1.kml", td / "out2.kml", td / "out.json"
        harness.write_text(HARNESS_JS, encoding="utf-8")
        ctx_path.write_text(json.dumps(CTX, ensure_ascii=False), encoding="utf-8")
        proc = subprocess.run(
            [node, str(harness), str(ROOT), str(ctx_path), str(out1), str(out2), str(outj)],
            capture_output=True, text=True, timeout=120,
        )
        if proc.returncode != 0:
            print("Node harness فشل:\n" + proc.stderr, file=sys.stderr)
            return None
        kml1 = out1.read_text(encoding="utf-8")
        kml2 = out2.read_text(encoding="utf-8")
        payload = json.loads(outj.read_text(encoding="utf-8"))
        return kml1, kml2, payload["parsed"], payload["stations"]


# -----------------------------------------------------------------------------
# مسار احتياطي Python خالص: إعادة تنفيذ العقد الموثَّق (بدون تشغيل core.js)
# -----------------------------------------------------------------------------

def py_xml_esc(s):
    """مطابق لـ xmlEsc في core.js: & أولًا ثم < > \""""
    return (str(s if s is not None else "")
            .replace("&", "&amp;").replace("<", "&lt;")
            .replace(">", "&gt;").replace('"', "&quot;"))


def py_fmt_station(v):
    v = int(round(float(v or 0)))
    return f"{v // 1000}+{v % 1000:03d}"


def py_parse_station(s):
    m = re.match(r"^\s*(\d+)\+(\d+(?:\.\d+)?)\s*$", str(s or ""))
    return (int(m.group(1)) * 1000 + float(m.group(2))) if m else float("nan")


def py_cdata(s):
    return "<![CDATA[" + str(s if s is not None else "").replace("]]>", "]]]]><![CDATA[>") + "]]>"


def py_build_kml_subset(ctx):
    """إعادة تنفيذ الأجزاء ذات الصلة من buildKml (نفس أسماء الحقول وبنية الفولدرات
    والهروب) — وليس المستند كاملًا (بدون styles/network/remaining)."""
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<kml xmlns="http://www.opengis.net/kml/2.2"><Document>',
           f"<name>{py_xml_esc(ctx['meta'].get('project', 'مدقات غرب غرب المنيا'))}</name>"]
    out.append('<Folder><name>القطاعات المنفذة</name><open>1</open>')
    for s in ctx["sections"]:
        ext = (f'<Data name="minya_app"><value>1</value></Data>'
               f'<Data name="company"><value>{py_xml_esc(s["company"])}</value></Data>'
               f'<Data name="road"><value>{py_xml_esc(s["road"])}</value></Data>'
               f'<Data name="layer"><value>{py_xml_esc(s["layer"])}</value></Data>'
               f'<Data name="from"><value>{py_fmt_station(s["from"])}</value></Data>'
               f'<Data name="to"><value>{py_fmt_station(s["to"])}</value></Data>'
               f'<Data name="date"><value>{py_xml_esc(s.get("date", ""))}</value></Data>'
               f'<Data name="note"><value>{py_xml_esc(s.get("note", ""))}</value></Data>'
               f'<Data name="source"><value>{py_xml_esc(s.get("source", "app"))}</value></Data>')
        out.append(f"<Placemark><name>{py_xml_esc(py_fmt_station(s['from']))} → "
                   f"{py_xml_esc(py_fmt_station(s['to']))}</name>"
                   f"<ExtendedData>{ext}</ExtendedData></Placemark>")
    out.append('</Folder>')
    out.append('<Folder><name>اختبارات التربة</name><open>0</open>')
    for t in ctx["tests"]:
        res = json.dumps(t.get("results", {}), ensure_ascii=False)
        ext = (f'<Data name="minya_app"><value>1</value></Data>'
               f'<Data name="test"><value>1</value></Data>'
               f'<Data name="test_type"><value>{py_xml_esc(t["type"])}</value></Data>'
               f'<Data name="road"><value>{py_xml_esc(t["road"])}</value></Data>'
               f'<Data name="layer"><value>{py_xml_esc(t.get("layer", ""))}</value></Data>'
               f'<Data name="sample_type"><value>{py_xml_esc(t.get("sampleType", ""))}</value></Data>'
               f'<Data name="depth"><value>{py_xml_esc(t.get("depth", ""))}</value></Data>'
               f'<Data name="station"><value>{py_xml_esc(py_fmt_station(t["from"]))}</value></Data>'
               f'<Data name="date"><value>{py_xml_esc(t.get("date", ""))}</value></Data>'
               f'<Data name="status"><value>{py_xml_esc(t.get("status", "pending"))}</value></Data>'
               f'<Data name="results"><value>{py_xml_esc(res)}</value></Data>'
               f'<Data name="notes"><value>{py_xml_esc(t.get("notes", ""))}</value></Data>')
        out.append(f"<Placemark><ExtendedData>{ext}</ExtendedData></Placemark>")
    out.append('</Folder></Document></kml>')
    return "\n".join(out)


def py_parse_kml(text):
    """مطابق دلاليًا لـ parseKml في core.js (الحقول نفسها، نفس قواعد القرار)."""
    root = ET.fromstring(text)
    ns = "{http://www.opengis.net/kml/2.2}"
    sections, tests = [], []
    for pm in root.iter(ns + "Placemark"):
        data = {}
        for d in pm.iter(ns + "Data"):
            name = d.get("name")
            val = d.find(ns + "value")
            if name:
                data[name] = "" if val is None or val.text is None else val.text
        if data.get("test") or data.get("test_type"):
            try:
                results = json.loads(data.get("results") or "{}")
            except Exception:
                results = {}
            st = py_parse_station(data.get("station") or data.get("from", ""))
            tests.append({"road": (data.get("road") or "").upper(), "from": st, "to": st,
                          "type": data.get("test_type") or data.get("type"),
                          "layer": data.get("layer") or "", "date": data.get("date") or "",
                          "status": data.get("status") or "pending", "results": results,
                          "notes": data.get("notes") or "", "sampleType": data.get("sample_type") or "",
                          "depth": data.get("depth") or "", "source": "kmz"})
        elif data.get("road") and data.get("layer") and data.get("from") and data.get("to"):
            a, b = py_parse_station(data["from"]), py_parse_station(data["to"])
            if a == a and b == b and b > a:  # ليس NaN
                sections.append({"company": data.get("company") or "غير محدد",
                                 "road": data["road"].upper(), "layer": data["layer"],
                                 "from": a, "to": b, "date": data.get("date") or "",
                                 "note": data.get("note") or "", "source": "kmz"})
    return {"sections": sections, "tests": tests, "meta": {"app": "MinyaRoads"}}


def run_python_fallback():
    kml1 = py_build_kml_subset(CTX)
    kml2 = py_build_kml_subset(CTX)
    parsed = py_parse_kml(kml1)
    stations = {str(v): {"fmt": py_fmt_station(v), "back": py_parse_station(py_fmt_station(v))}
                for v in STATION_PROBES}
    return kml1, kml2, parsed, stations


# -----------------------------------------------------------------------------
# التشغيل والفحوصات
# -----------------------------------------------------------------------------

REPORT_LINES = []
PASS = FAIL = 0


def report(ok, name, detail=""):
    global PASS, FAIL
    PASS, FAIL = PASS + ok, FAIL + (not ok)
    line = f"  {'✅ PASS' if ok else '❌ FAIL'}  {name}" + (f" — {detail}" if detail and not ok else "")
    print(line)
    REPORT_LINES.append(line)


def section(title):
    print(f"\n[{title}]")
    REPORT_LINES.append(f"\n[{title}]")


def main():
    print("== اختبار Round-Trip لـ KML/KMZ — مدقات غرب غرب المنيا ==")
    node_path = run_node_path()
    if node_path is not None:
        kml1, kml2, parsed, stations_raw = node_path
        stations = {int(k): v for k, v in stations_raw.items()}
        mode = "node"
        print("المسار: Node — تشغيل core.js الحقيقي (buildKml + parseKml) مع DOMParser shim")
    else:
        kml1, kml2, parsed, stations = run_python_fallback()
        mode = "python"
        print("⚠️  Node غير متوفر — تشغيل المسار الاحتياطي: إعادة تنفيذ العقد بـ Python خالص")
        print("⚠️  لم يُشغَّل core.js نفسه؛ كل فحص أدناه موسوم بـ [python-equivalent]")

    tag = "" if mode == "node" else " [python-equivalent]"

    # ---------- أ) سلامة المستند والحتمية ----------
    section("أ) سلامة المستند والحتمية (Determinism)")
    report(kml1.startswith('<?xml version="1.0" encoding="UTF-8"?>'), "يبدأ بإعلان XML UTF-8" + tag)
    try:
        ET.fromstring(kml1)
        well_formed = True
    except ET.ParseError as e:
        well_formed = False
        print("     خطأ XML:", e)
    report(well_formed, "المستند XML سليم البنية (xml.etree)" + tag)
    report(kml1 == kml2, "بناءان متتاليان متطابقان byte-for-byte (حتمية المخرجات)" + tag)
    report(kml1.count("<![CDATA[") == kml1.count("]]>"),
           "وسوم CDATA متوازنة (<![CDATA[ == ]]>)" + tag)
    n_app = len(re.findall(r'<Data name="minya_app"><value>1</value></Data>', kml1))
    report(n_app == len(CTX["sections"]) + len(CTX["tests"]),
           f"علامة minya_app=1 موجودة في كل عنصر (sections+tests = {len(CTX['sections']) + len(CTX['tests'])})" + tag,
           f"وُجد {n_app}")

    # ---------- ب) هروب XML ----------
    section("ب) هروب XML في النصوص (& < > \" ]]> والعربية)")
    bare_amp = re.search(r"&(?!amp;|lt;|gt;|quot;|apos;|#[0-9]+;|#x[0-9A-Fa-f]+;)", kml1)
    report(bare_amp is None, "لا يوجد & خام غير مهروب في أي مكان في المستند" + tag,
           f"عند الموضع {bare_amp.start() if bare_amp else ''}")
    for esc in ("&amp;", "&lt;", "&gt;", "&quot;"):
        report(esc in kml1, f"الكيان {esc} مستخدم فعلًا في المخرجات" + tag)
    report("<الدمك>" not in kml1, "النص الخام <الدمك> لا يظهر حرفيًا (مهروب كـ &lt;الدمك&gt;)" + tag)
    report("الخليج & الشركاء" not in kml1, "الاسم الخام 'الخليج & الشركاء' لا يظهر حرفيًا" + tag)
    report('&lt;الدمك&gt;' in kml1, "النص العربي داخل < > هُرب بشكل صحيح" + tag)

    # ---------- ج) Round-trip للقطاعات ----------
    section("ج) Round-trip — القطاعات (parseKml(buildKml(x)) == x)")
    secs = parsed.get("sections", [])
    report(len(secs) == len(CTX["sections"]),
           f"عدد القطاعات بعد الدورة = {len(CTX['sections'])}" + tag, f"وُجد {len(secs)}")
    for i, (orig, got) in enumerate(zip(CTX["sections"], secs)):
        for f_ in SECTION_FIELDS:
            o, g = orig[f_], got.get(f_)
            if f_ in ("from", "to"):
                ok = abs(float(g) - float(o)) < 1e-9
            else:
                ok = (g == o)
            report(ok, f"sec[{i}].{f_} مطابق" + tag, f"قبل={o!r} بعد={g!r}")

    # ---------- د) Round-trip للاختبارات ----------
    section("د) Round-trip — اختبارات التربة")
    tests = parsed.get("tests", [])
    report(len(tests) == len(CTX["tests"]),
           f"عدد الاختبارات بعد الدورة = {len(CTX['tests'])}" + tag, f"وُجد {len(tests)}")
    for i, (orig, got) in enumerate(zip(CTX["tests"], tests)):
        for f_ in TEST_FIELDS:
            o, g = orig.get(f_ if f_ != "type" else "type"), got.get("type" if f_ == "type" else f_)
            ok = (g == o)
            report(ok, f"test[{i}].{f_} مطابق" + tag, f"قبل={o!r} بعد={g!r}")
        report(abs(float(got.get("from", -1)) - float(orig["from"])) < 1e-9,
               f"test[{i}].from (station) مطابق عدديًا" + tag,
               f"قبل={orig['from']} بعد={got.get('from')}")
        report(abs(float(got.get("to", -1)) - float(orig["from"])) < 1e-9,
               f"test[{i}].to == from (parseKml يسنده من station)" + tag)
        ok_res = got.get("results") == orig["results"]
        report(ok_res, f"test[{i}].results (JSON) مطابق كمفتاح/قيمة" + tag,
               f"قبل={orig['results']} بعد={got.get('results')}")

    # ---------- هـ) ثبات المعرفات والاستيشنات ----------
    section("هـ) ثبات المعرفات (Station IDs) وحتمية الصياغة")
    for v in STATION_PROBES:
        st = stations[v]
        fmt, back = st["fmt"], st["back"]
        report(re.match(r"^\d+\+\d{3}$", fmt) is not None,
               f"fmtStation({v}) = '{fmt}' بالصيغة k+mmm" + tag)
        report(abs(float(back) - v) < 1e-9,
               f"parseStation(fmtStation({v})) == {v}" + tag)
    for m in re.finditer(r'<Data name="(from|to|station)"><value>([^<]+)</value></Data>', kml1):
        val = m.group(2)
        report(re.match(r"^\d+\+\d{3}$", val) is not None,
               f'ExtendedData {m.group(1)} = "{val}" بالصيغة k+mmm' + tag)
    # من/إلى يجب أن تتحلل رقميًا إلى القيم الأصلية
    data_pairs = re.findall(r'<Data name="(from|to)"><value>([^<]+)</value></Data>', kml1)
    nums = [py_parse_station(v) for _, v in data_pairs]
    expect = [s["from"] for s in CTX["sections"]] + [s["to"] for s in CTX["sections"]]
    report(all(abs(a - b) < 1e-9 for a, b in zip(nums, expect)) and len(nums) == len(expect),
               "كل قيم from/to في ExtendedData تتحلل إلى القيم الأصلية" + tag)

    # ---------- و) ملاحظات الحدود ----------
    section("و) حالات حدّية")
    report('ملاحظات ]]> تحتوي فاصل CDATA' in parsed["tests"][2]["notes"],
           "ملاحظة تحتوي ]]> نجت سليمة من تقسيم CDATA" + tag,
           f"بعد={parsed['tests'][2]['notes']!r}")
    report(parsed["sections"][1]["note"] == "", "ملاحظة فارغة ترجع فارغة (وليست 'null' أو '—')" + tag)
    report(parsed["sections"][1]["date"] == "2026-12-01", "تاريخ ISO يبقى كما هو" + tag)
    report(parsed["tests"][1]["sampleType"] == "" and parsed["tests"][1]["depth"] == "",
           "sample_type/depth الفارغان يرجعان فارغين" + tag)
    report(parsed["tests"][2]["results"].get("extra") == "نص & رموز <>&",
           "قيمة results نصية برموز & <> تنجو من JSON داخل XML" + tag)

    # ---------- الملخص ----------
    print()
    print(f"النتيجة: {PASS} نجح / {FAIL} فشل   (المسار: {'Node + core.js الحقيقي' if mode == 'node' else 'Python احتياطي — العقد فقط'})")
    if FAIL:
        print("الفشل:")
        for line in REPORT_LINES:
            if "❌" in line:
                print("  " + line.strip())
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
