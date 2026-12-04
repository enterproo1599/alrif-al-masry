#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate KML/KMZ fixtures for testing the app's KMZ import.

The fixtures are deliberately small and deterministic. Geometry is sampled from
the app's own ``data.js`` road network, so importing a fixture into the app
produces lines that sit on the real project roads.

Outputs (all under ``build/fixtures/``):

    import_sample.kml   valid sample: 3 sections, 2 tests, 1 duplicate, 1 out-of-range
    import_sample.kmz   the same doc.kml plus files/*.png icons
    invalid.kml         malformed XML
    empty.kml           valid KML document with no Placemarks
    no_extended.kml     valid Placemarks without ExtendedData
    expected.json       machine-readable expectations for tests

Run from anywhere:

    python3 tools/make_kmz_fixture.py

Only the Python standard library is used.
"""

from __future__ import annotations

import json
import re
import struct
import sys
import zipfile
import zlib
from collections import Counter
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "build" / "fixtures"
DATA_JS = ROOT / "app" / "assets" / "js" / "data.js"
ICONS_DIR = ROOT / "app" / "assets" / "kmz_icons"

KML_NS = "http://www.opengis.net/kml/2.2"

LAYER_NAMES = {
    "form": "الفرمة",
    "g1": "زلطية أولى",
    "g2": "زلطية ثانية",
}
LAYER_KML_COLORS = {
    "form": "ff0080ff",
    "g1": "ff00d7ff",
    "g2": "ff00b050",
}
COMPANY_ALIASES = {
    "الأندلس 2": "الأندلس",
    "الفرماوي 2": "الفرماوي",
}
TEST_NAMES = {
    "cbr": "نسبة تحمل كاليفورنيا (CBR)",
    "field": "كثافة حقلية",
}

# Three in-range sections. Dates are intentionally later than the current
# sections.csv snapshot (2026-11-10) so merging into a fresh app cannot collide
# with one of the 778 built-in records.
SECTIONS = [
    {
        "key": "valid_form",
        "kind": "valid",
        "company": "الخليج",
        "road": "MR2",
        "layer": "form",
        "from": 0,
        "to": 250,
        "date": "2026-12-01",
        "note": 'قطع عند تقاطع & مع طريق <MR3> "مراجعة"\nتمت إعادة القياس بعد الردم.',
    },
    {
        "key": "valid_g1",
        "kind": "valid",
        "company": "الأندلس",
        "road": "MR6",
        "layer": "g1",
        "from": 1000,
        "to": 1450,
        "date": "2026-12-02",
        "note": 'طبقة زلطية أولى — عينة "B" & مطابقة للمواصفات <30 سم>.',
    },
    {
        "key": "valid_g2",
        "kind": "valid",
        "company": "الفرماوي",
        "road": "SR5",
        "layer": "g2",
        "from": 2400,
        "to": 2800,
        "date": "2026-12-03",
        "note": "زلطية ثانية\nتم الدمك على طبقتين & اعتماد المنسوب.",
    },
    {
        "key": "out_of_range",
        "kind": "out_of_range",
        "company": "فادماك",
        "road": "MR2",
        "layer": "g2",
        "from": 2900,
        "to": 3500,  # MR2 ends at 3048; this is intentionally outside the road.
        "date": "2026-12-04",
        "note": 'قطاع خارج نطاق الطريق عمدًا لاختبار التحقق & <الحدود> "3+500".',
    },
]
DUPLICATE_OF = "valid_form"

TESTS = [
    {
        "key": "pass_cbr",
        "kind": "pass",
        "road": "MR2",
        "station": 150,
        "type": "cbr",
        "date": "2026-12-01",
        "status": "pass",
        "results": {"cbr": 34.5},
        "sample_type": "عينة مضطربة",
        "depth": "0.30",
        "notes": 'CBR أعلى من الحد الأدنى & "مطابق" <30%>.',
    },
    {
        "key": "fail_field",
        "kind": "fail",
        "road": "MR6",
        "station": 1200,
        "type": "field",
        "date": "2026-12-02",
        "status": "fail",
        "results": {"dryDensity": 2.05, "compaction": 91.2},
        "sample_type": "أسطوانة حقلية",
        "depth": "0.25",
        "notes": 'نسبة الدمك 91.2% < 95% & تحتاج "إعادة دمك"\nمع فحص الكثافة مرة أخرى.',
    },
]


# ---------------------------------------------------------------------------
# Data / geometry helpers (mirror the relevant parts of app/assets/js/core.js)
# ---------------------------------------------------------------------------


def load_base() -> dict:
    """Read window.BASE from data.js without executing JavaScript."""
    try:
        text = DATA_JS.read_text(encoding="utf-8")
    except OSError as exc:
        raise SystemExit(f"cannot read {DATA_JS}: {exc}") from exc

    match = re.search(r"window\.BASE\s*=\s*", text)
    if not match:
        raise SystemExit(f"window.BASE not found in {DATA_JS}")

    base, _ = json.JSONDecoder().raw_decode(text[match.end():])
    if "roads" not in base:
        raise SystemExit(f"BASE has no roads in {DATA_JS}")
    return base


def company_base(name: str) -> str:
    return COMPANY_ALIASES.get(name, name)


def fmt_station(value: float) -> str:
    value = int(round(float(value)))
    return f"{value // 1000}+{value % 1000:03d}"


def point_on_part(part: dict, station: float) -> list[float]:
    pts = part.get("pts") or []
    if not pts:
        raise ValueError("road part has no points")
    if station <= pts[0][2]:
        return [pts[0][0], pts[0][1]]
    for i in range(1, len(pts)):
        prev, cur = pts[i - 1], pts[i]
        span = (cur[2] - prev[2]) or 1
        if station <= cur[2]:
            t = (station - prev[2]) / span
            return [
                prev[0] + t * (cur[0] - prev[0]),
                prev[1] + t * (cur[1] - prev[1]),
            ]
    last = pts[-1]
    return [last[0], last[1]]


def point_at(road: dict, station: float):
    for part in road.get("parts", []):
        if station >= part["off"] - 0.5 and station <= part["end"] + 0.5:
            return point_on_part(part, min(max(station, part["off"]), part["end"]))
    return None


def section_lines(road: dict, start: float, end: float) -> list[list[list[float]]]:
    lines = []
    for part in road.get("parts", []):
        lo = max(start, part["off"])
        hi = min(end, part["end"])
        if hi <= lo:
            continue
        pts = [point_on_part(part, lo)]
        pts.extend([p[0], p[1]] for p in part["pts"] if lo < p[2] < hi)
        pts.append(point_on_part(part, hi))
        if len(pts) >= 2:
            lines.append(pts)
    return lines


def coord(point: list[float]) -> str:
    return f"{point[0]:.7f},{point[1]:.7f},0"


def line_coords(points: list[list[float]]) -> str:
    return " ".join(coord(p) for p in points)


# ---------------------------------------------------------------------------
# XML helpers
# ---------------------------------------------------------------------------


def xml_text(value) -> str:
    """Escape XML character data, including quotes for readable fixtures."""
    return (
        str(value)
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
        .replace("'", "&apos;")
    )


def data_tag(name: str, value) -> str:
    return f'<Data name="{name}"><value>{xml_text(value)}</value></Data>'


def section_xml(section: dict, roads: dict, duplicate: bool = False) -> str:
    road = roads.get(section["road"])
    if not road:
        raise ValueError(f"unknown road {section['road']}")
    lines = section_lines(road, section["from"], section["to"])
    if not lines:
        raise ValueError(f"no geometry for {section['key']}")

    layer_name = LAYER_NAMES[section["layer"]]
    suffix = ""
    desc_tag = ""
    if duplicate:
        suffix = " [نسخة مكررة]"
        desc_tag = " — نسخة مكررة للاختبار"
    elif section["kind"] == "out_of_range":
        suffix = " [خارج النطاق]"
        desc_tag = " — خارج نطاق الطريق للاختبار"

    name = f"{fmt_station(section['from'])} → {fmt_station(section['to'])}{suffix}"
    description = (
        f"{section['company']} | {section['road']} | {layer_name} | "
        f"{fmt_station(section['from'])} → {fmt_station(section['to'])} | "
        f"{section['date']}{desc_tag}"
    )

    parts = [
        "<Placemark>",
        f"<name>{xml_text(name)}</name>",
        f"<styleUrl>#L_{section['layer']}</styleUrl>",
        f"<description>{xml_text(description)}</description>",
        "<ExtendedData>",
        data_tag("minya_app", "1"),
        data_tag("company", section["company"]),
        data_tag("road", section["road"]),
        data_tag("layer", section["layer"]),
        data_tag("from", fmt_station(section["from"])),
        data_tag("to", fmt_station(section["to"])),
        data_tag("date", section["date"]),
        data_tag("note", section["note"]),
        data_tag("source", "app"),
        "</ExtendedData>",
    ]
    for points in lines:
        parts.append(
            "<LineString><tessellate>1</tessellate><coordinates>"
            + line_coords(points)
            + "</coordinates></LineString>"
        )
    parts.append("</Placemark>")
    return "".join(parts)


def test_xml(test: dict, roads: dict) -> str:
    road = roads.get(test["road"])
    if not road:
        raise ValueError(f"unknown road {test['road']}")
    point = point_at(road, test["station"])
    if point is None:
        raise ValueError(f"station outside road geometry for {test['key']}")

    type_name = TEST_NAMES.get(test["type"], test["type"])
    status_style = "test_pass" if test["status"] == "pass" else "test_fail"
    name = f"{test['road']} | {type_name} | {fmt_station(test['station'])} ({test['status']})"
    description = (
        f"اختبار تربة — {type_name} | {test['road']} | "
        f"{fmt_station(test['station'])} | {test['date']} | {test['status']}"
    )

    parts = [
        "<Placemark>",
        f"<name>{xml_text(name)}</name>",
        f"<styleUrl>#{status_style}</styleUrl>",
        f"<description>{xml_text(description)}</description>",
        "<ExtendedData>",
        data_tag("minya_app", "1"),
        data_tag("test", "1"),
        data_tag("test_type", test["type"]),
        data_tag("road", test["road"]),
        data_tag("station", fmt_station(test["station"])),
        data_tag("date", test["date"]),
        data_tag("status", test["status"]),
        data_tag("results", json.dumps(test["results"], ensure_ascii=False, separators=(",", ":"))),
        data_tag("notes", test["notes"]),
        data_tag("sample_type", test["sample_type"]),
        data_tag("depth", test["depth"]),
        "</ExtendedData>",
        f"<Point><coordinates>{coord(point)}</coordinates></Point>",
        "</Placemark>",
    ]
    return "".join(parts)


def build_sample_kml(base: dict) -> str:
    roads = base["roads"]
    by_key = {s["key"]: s for s in SECTIONS}
    ordered = [
        by_key["valid_form"],
        dict(by_key[DUPLICATE_OF], key="duplicate_form", kind="duplicate"),
        by_key["valid_g1"],
        by_key["valid_g2"],
        by_key["out_of_range"],
    ]

    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        f'<kml xmlns="{KML_NS}"><Document>',
        "<name>Minya Roads — import fixture (sections + tests)</name>",
        "<open>1</open>",
        "<description>ملف اختبار استيراد: 3 قطاعات + 2 اختبار + مكرر + خارج النطاق.</description>",
    ]

    for layer, color in LAYER_KML_COLORS.items():
        lines.append(
            f'<Style id="L_{layer}"><LineStyle><color>{color}</color>'
            "<width>5</width></LineStyle></Style>"
        )
    for style, icon in (
        ("test_pass", "test_pass.png"),
        ("test_fail", "test_fail.png"),
        ("st_major", "st_major.png"),
    ):
        lines.append(
            f'<Style id="{style}"><IconStyle><scale>0.9</scale>'
            f"<Icon><href>files/{icon}</href></Icon></IconStyle>"
            "<BalloonStyle><text>$[description]</text></BalloonStyle></Style>"
        )

    lines.append("<Folder><name>القطاعات المنفذة</name><open>1</open>")
    for section in ordered:
        lines.append(
            section_xml(section, roads, duplicate=(section["kind"] == "duplicate"))
        )
    lines.append("</Folder>")

    lines.append("<Folder><name>اختبارات التربة</name><open>1</open>")
    for test in TESTS:
        lines.append(test_xml(test, roads))
    lines.append("</Folder>")

    lines.append("</Document></kml>")
    return "\n".join(lines) + "\n"


def build_invalid_kml() -> str:
    return """<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="http://www.opengis.net/kml/2.2"><Document>
<name>ملف تالف عمدًا</name>
<Placemark><name>قطاع غير مكتمل</name>
<ExtendedData><Data name="road"><value>MR2</value></Data>
</Document></kml>
"""


def build_empty_kml() -> str:
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="{KML_NS}"><Document>
<name>ملف فارغ — لا يوجد Placemark</name>
<open>1</open>
</Document></kml>
"""


def build_no_extended_kml() -> str:
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="{KML_NS}"><Document>
<name>ملف بدون ExtendedData</name>
<open>1</open>
<Placemark><name>مسار بدون بيانات</name><styleUrl>#L_form</styleUrl>
<LineString><tessellate>1</tessellate><coordinates>29.8875110,28.2330240,0 29.8879070,28.2055430,0</coordinates></LineString>
</Placemark>
<Placemark><name>نقطة بدون بيانات</name>
<Point><coordinates>29.8875110,28.2330240,0</coordinates></Point>
</Placemark>
</Document></kml>
"""


# ---------------------------------------------------------------------------
# KMZ icons
# ---------------------------------------------------------------------------


def make_1x1_png(rgba=(0, 0, 0, 0)) -> bytes:
    """Return a valid 1x1 RGBA PNG generated with stdlib only."""

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + tag
            + payload
            + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", 1, 1, 8, 6, 0, 0, 0)
    raw = b"\x00" + bytes(rgba)  # one filter byte + one RGBA pixel
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def collect_icons() -> dict[str, bytes]:
    """Copy app icons when available; always provide canonical fallbacks."""
    icons: dict[str, bytes] = {}
    if ICONS_DIR.is_dir():
        for path in sorted(ICONS_DIR.glob("*.png")):
            if path.is_file():
                icons[path.name] = path.read_bytes()

    fallback = make_1x1_png()
    for name in ("st_major.png", "test_pass.png", "test_fail.png", "test_pending.png"):
        icons.setdefault(name, fallback)
    return icons


def write_kmz(path: Path, kml: str, icons: dict[str, bytes]) -> list[str]:
    timestamp = (2026, 12, 3, 0, 0, 0)
    entries = ["doc.kml"] + [f"files/{name}" for name in sorted(icons)]
    with zipfile.ZipFile(path, "w") as zf:
        for name, payload in [("doc.kml", kml.encode("utf-8"))] + [
            (f"files/{name}", icons[name]) for name in sorted(icons)
        ]:
            info = zipfile.ZipInfo(name, date_time=timestamp)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            zf.writestr(info, payload)
    return entries


# ---------------------------------------------------------------------------
# Expectations
# ---------------------------------------------------------------------------


def section_key(section: dict) -> tuple:
    return (
        company_base(section["company"]),
        section["road"].upper(),
        section["layer"],
        f"{float(section['from']):.1f}",
        f"{float(section['to']):.1f}",
        section["date"],
    )


def test_key(test: dict) -> tuple:
    return (
        test["road"].upper(),
        test["type"],
        f"{float(test['station']):.1f}",
        test["date"],
        json.dumps(test["results"], sort_keys=True, separators=(",", ":")),
    )


def counter_dict(values) -> dict:
    return dict(sorted(Counter(values).items(), key=lambda item: item[0]))


def build_expected(base: dict, kmz_entries: list[str]) -> dict:
    by_key = {s["key"]: s for s in SECTIONS}
    ordered_sections = [
        by_key["valid_form"],
        dict(by_key[DUPLICATE_OF], key="duplicate_form", kind="duplicate"),
        by_key["valid_g1"],
        by_key["valid_g2"],
        by_key["out_of_range"],
    ]

    seen = set()
    unique_sections = []
    duplicate_count = 0
    for section in ordered_sections:
        key = section_key(section)
        if key in seen:
            duplicate_count += 1
        else:
            seen.add(key)
            unique_sections.append(section)

    valid = [s for s in ordered_sections if s["kind"] == "valid"]
    out_of_range = [s for s in ordered_sections if s["kind"] == "out_of_range"]
    baseline_sections = len(base.get("secs") or [])

    seen_tests = set()
    for test in TESTS:
        key = test_key(test)
        if key in seen_tests:
            raise ValueError(f"duplicate test fixture key: {test['key']}")
        seen_tests.add(key)

    return {
        "generator": "tools/make_kmz_fixture.py",
        "baseline": {
            "source": "app/assets/js/data.js",
            "sections": baseline_sections,
            "tests": 0,
        },
        "import_sample.kml": {
            "sections": {
                "placemarks": len(ordered_sections),
                "parsed": len(ordered_sections),
                "validInRange": len(valid),
                "outOfRange": len(out_of_range),
                "duplicatesInFile": duplicate_count,
                "uniqueAfterDedupe": len(unique_sections),
                "byCompany": counter_dict(s["company"] for s in ordered_sections),
                "byLayer": counter_dict(s["layer"] for s in ordered_sections),
                "validByCompany": counter_dict(s["company"] for s in valid),
                "validByLayer": counter_dict(s["layer"] for s in valid),
            },
            "tests": {
                "placemarks": len(TESTS),
                "parsed": len(TESTS),
                "pass": sum(1 for t in TESTS if t["status"] == "pass"),
                "fail": sum(1 for t in TESTS if t["status"] == "fail"),
                "uniqueAfterDedupe": len(seen_tests),
            },
            "merge": {
                "baselineSections": baseline_sections,
                "newSections": len(unique_sections),
                "skippedDuplicateSections": duplicate_count,
                "resultSections": baseline_sections + len(unique_sections),
                "newTests": len(TESTS),
                "skippedDuplicateTests": 0,
                "resultTests": len(TESTS),
                "uiSummary": (
                    "تم العثور على 5 قطاعًا و2 اختبارًا. "
                    "جديد: 4 قطاع / 2 اختبار — مكرر: 1."
                ),
            },
            "mergeAgain": {
                "newSections": 0,
                "skippedDuplicateSections": len(ordered_sections),
                "newTests": 0,
                "skippedDuplicateTests": len(TESTS),
                "uiSummary": (
                    "تم العثور على 5 قطاعًا و2 اختبارًا. "
                    "جديد: 0 قطاع / 0 اختبار — مكرر: 7."
                ),
            },
            "replace": {
                "sections": len(ordered_sections),
                "tests": len(TESTS),
                "note": (
                    "The replace path copies parsed placemarks as-is; it does not "
                    "dedupe, so the in-file duplicate and the out-of-range section "
                    "remain in state."
                ),
            },
        },
        "import_sample.kmz": {
            "sameKmlAs": "import_sample.kml",
            "entries": kmz_entries,
            "expected": "identical import result to import_sample.kml",
        },
        "invalid.kml": {
            "xmlValid": False,
            "expectedSections": 0,
            "expectedTests": 0,
            "expectedUi": "ملف KML غير صالح",
        },
        "empty.kml": {
            "xmlValid": True,
            "expectedSections": 0,
            "expectedTests": 0,
            "expectedUi": "لم يتم العثور على قطاعات أو اختبارات في الملف",
        },
        "no_extended.kml": {
            "xmlValid": True,
            "expectedSections": 0,
            "expectedTests": 0,
            "expectedUi": "لم يتم العثور على قطاعات أو اختبارات في الملف",
        },
    }


# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------


def local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def parse_kml_like_core(text: str, roads: dict) -> tuple[list[dict], list[dict]]:
    """Small Python analogue of core.js parseKml, used only for verification."""
    root = ET.fromstring(text)
    sections, tests = [], []
    for node in root.iter():
        if local_name(node.tag) != "Placemark":
            continue
        data = {}
        for child in node.iter():
            if local_name(child.tag) != "Data":
                continue
            key = child.attrib.get("name")
            value = next(
                (c for c in child if local_name(c.tag) == "value"), None
            )
            if key:
                data[key] = value.text if value is not None else ""

        if data.get("test") or data.get("test_type"):
            try:
                results = json.loads(data.get("results") or "{}")
            except json.JSONDecodeError:
                results = {}
            tests.append(
                {
                    "road": data.get("road", "").upper(),
                    "from": station_value(data.get("station") or data.get("from")),
                    "type": data.get("test_type") or data.get("type"),
                    "date": data.get("date", ""),
                    "status": data.get("status", "pending"),
                    "results": results,
                    "notes": data.get("notes", ""),
                    "sampleType": data.get("sample_type", ""),
                    "depth": data.get("depth", ""),
                }
            )
        elif all(data.get(k) for k in ("road", "layer", "from", "to")):
            start = station_value(data["from"])
            end = station_value(data["to"])
            if start is not None and end is not None and end > start:
                sections.append(
                    {
                        "company": data.get("company", "غير محدد"),
                        "road": data["road"].upper(),
                        "layer": data["layer"],
                        "from": start,
                        "to": end,
                        "date": data.get("date", ""),
                        "note": data.get("note", ""),
                    }
                )
    return sections, tests


def station_value(text: str):
    match = re.fullmatch(r"\s*(\d+)\+(\d+(?:\.\d+)?)\s*", str(text or ""))
    if not match:
        return None
    return int(match.group(1)) * 1000 + float(match.group(2))


def is_out_of_range(section: dict, roads: dict) -> bool:
    road = roads.get(section["road"])
    if not road:
        return True
    return not any(
        section["from"] >= part["off"] - 0.001
        and section["to"] <= part["end"] + 0.001
        for part in road.get("parts", [])
    )


def png_size(payload: bytes) -> tuple[int, int]:
    if not payload.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("not a PNG")
    if payload[12:16] != b"IHDR":
        raise ValueError("PNG missing IHDR")
    width, height = struct.unpack(">II", payload[16:24])
    return width, height


def verify_outputs(base: dict, expected: dict) -> None:
    sample_path = OUT_DIR / "import_sample.kml"
    sample_text = sample_path.read_text(encoding="utf-8")
    roads = base["roads"]

    # Valid XML + parser-like counts.
    sections, tests = parse_kml_like_core(sample_text, roads)
    assert len(sections) == 5, len(sections)
    assert len(tests) == 2, len(tests)
    assert sum(1 for s in sections if not is_out_of_range(s, roads)) == 4
    assert sum(1 for s in sections if is_out_of_range(s, roads)) == 1

    keys = [section_key(s) for s in sections]
    duplicate_count = len(keys) - len(set(keys))
    assert duplicate_count == 1, duplicate_count
    assert len(set(keys)) == 4

    # Escaped characters must survive XML parsing as the original Arabic notes.
    notes = [s["note"] for s in sections]
    assert any("&" in n and "<" in n and '"' in n and "\n" in n for n in notes)
    assert any("&" in t["notes"] and "\n" in t["notes"] for t in tests)

    # ExtendedData keys used by core.js parseKml, checked on the raw XML.
    root = ET.fromstring(sample_text)
    raw_data = []
    for node in root.iter():
        if local_name(node.tag) != "Placemark":
            continue
        values = {}
        for child in node.iter():
            if local_name(child.tag) == "Data":
                value = next(
                    (c for c in child if local_name(c.tag) == "value"), None
                )
                values[child.attrib.get("name")] = (
                    value.text if value is not None else ""
                )
        raw_data.append(values)

    raw_sections = [d for d in raw_data if not (d.get("test") or d.get("test_type"))]
    raw_tests = [d for d in raw_data if d.get("test") or d.get("test_type")]
    section_keys = {"minya_app", "company", "road", "layer", "from", "to", "date", "note", "source"}
    test_keys = {
        "minya_app",
        "test",
        "test_type",
        "road",
        "station",
        "date",
        "status",
        "results",
        "notes",
        "sample_type",
        "depth",
    }
    for data in raw_sections:
        assert section_keys <= set(data), sorted(set(data))
    for data in raw_tests:
        assert test_keys <= set(data), sorted(set(data))
    assert {t["status"] for t in tests} == {"pass", "fail"}

    # Empty / no-ExtendedData fixtures are valid but contain nothing to import.
    for name in ("empty.kml", "no_extended.kml"):
        text = (OUT_DIR / name).read_text(encoding="utf-8")
        sec, tst = parse_kml_like_core(text, roads)
        assert sec == [] and tst == [], f"{name} should be empty"

    # Invalid fixture must fail XML parsing.
    try:
        ET.fromstring((OUT_DIR / "invalid.kml").read_text(encoding="utf-8"))
    except ET.ParseError:
        pass
    else:
        raise AssertionError("invalid.kml unexpectedly parsed as valid XML")

    # KMZ: valid zip, doc.kml, icon files and readable KMZ XML.
    kmz_path = OUT_DIR / "import_sample.kmz"
    with zipfile.ZipFile(kmz_path) as zf:
        assert zf.testzip() is None
        names = sorted(zf.namelist())
        assert names == sorted(expected["import_sample.kmz"]["entries"])
        assert "doc.kml" in names
        assert zf.read("doc.kml").decode("utf-8") == sample_text
        icon_names = [n for n in names if n.startswith("files/") and n.endswith(".png")]
        assert icon_names, "KMZ has no icon files"
        for icon in icon_names:
            width, height = png_size(zf.read(icon))
            assert width >= 1 and height >= 1

    # expected.json must round-trip and agree with the observed sample counts.
    on_disk = json.loads((OUT_DIR / "expected.json").read_text(encoding="utf-8"))
    assert on_disk == expected
    sample_expected = expected["import_sample.kml"]
    assert sample_expected["sections"]["parsed"] == len(sections)
    assert sample_expected["sections"]["duplicatesInFile"] == duplicate_count
    assert sample_expected["sections"]["outOfRange"] == sum(
        1 for s in sections if is_out_of_range(s, roads)
    )
    assert sample_expected["tests"]["parsed"] == len(tests)

    print("Verification passed:")
    print(f"  {sample_path.relative_to(ROOT)}: valid XML, {len(sections)} sections, {len(tests)} tests")
    print(
        "  sections: 3 valid + 1 duplicate + 1 out-of-range "
        f"=> {len(set(keys))} unique after dedupe"
    )
    print(
        f"  {kmz_path.relative_to(ROOT)}: valid ZIP, doc.kml + {len(icon_names)} PNG file(s)"
    )
    print(
        "  expected merge: "
        f"{sample_expected['merge']['newSections']} new sections, "
        f"{sample_expected['merge']['skippedDuplicateSections']} duplicate skipped, "
        f"{sample_expected['merge']['newTests']} new tests"
    )


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def main() -> int:
    base = load_base()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    sample_kml = build_sample_kml(base)
    icons = collect_icons()

    (OUT_DIR / "import_sample.kml").write_text(sample_kml, encoding="utf-8")
    kmz_entries = write_kmz(OUT_DIR / "import_sample.kmz", sample_kml, icons)
    (OUT_DIR / "invalid.kml").write_text(build_invalid_kml(), encoding="utf-8")
    (OUT_DIR / "empty.kml").write_text(build_empty_kml(), encoding="utf-8")
    (OUT_DIR / "no_extended.kml").write_text(build_no_extended_kml(), encoding="utf-8")

    expected = build_expected(base, kmz_entries)
    (OUT_DIR / "expected.json").write_text(
        json.dumps(expected, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(f"Wrote fixtures to {OUT_DIR.relative_to(ROOT)}/")
    for path in sorted(OUT_DIR.iterdir()):
        if path.is_file():
            print(f"  {path.name} ({path.stat().st_size:,} bytes)")
    print()

    verify_outputs(base, expected)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as exc:
        print(f"Fixture verification failed: {exc}", file=sys.stderr)
        raise SystemExit(1)
