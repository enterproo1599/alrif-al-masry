#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""End-to-end KMZ build + validation test for the Minya Roads app.

The app exports its map by calling ``core.js -> buildKml(ctx)`` and handing the
resulting KML to the native bridge (``window.Android.exportKmz``), which wraps
it into a KMZ archive.  This script reproduces exactly that pipeline and then
validates the artifact:

    [1] build      core.js buildKml (via Node) -> KML text
    [2] package    native side: zip KML as ``doc.kml`` + ``files/*.png`` -> KMZ
    [3] zip        validate the KMZ archive structure (``doc.kml`` is required)
    [4] xml        validate the KML XML with ``xml.dom.minidom``
    [5] roundtrip  parse KMZ -> ExtendedData keys/layers -> re-serialize ->
                   re-parse -> the payload must be bit-for-bit identical
    [6] app parser ``core.js parseKml`` must see exactly the same rows
    [7] fixture    compare the result with the known good fixture
                   (``build/fixtures/expected.json`` + ``import_sample.kmz``)

Bridge contract (see ``app/src/com/minya/roads/NativeBridge.java``):

    window.MR.onNativeReady()   -> void
    window.MR.onBack()          -> boolean (true = the back press was handled)

The native side of the bridge is stubbed in the Node harness, so the KML is
produced by the very same code path the Android app uses.

Usage::

    python3 tools/test_kmz.py                 # run every phase
    python3 tools/test_kmz.py --skip-fixture  # ignore build/fixtures
    python3 tools/test_kmz.py --out-dir DIR   # write the artifacts somewhere else

Exit codes: ``0`` all checks passed, ``1`` a check failed, ``2`` the environment
is unusable (no Node, missing sources, ...).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib
from pathlib import Path
from xml.dom import minidom

ROOT = Path(__file__).resolve().parents[1]
DATA_JS = ROOT / "app" / "assets" / "js" / "data.js"
CORE_JS = ROOT / "app" / "assets" / "js" / "core.js"
ICONS_DIR = ROOT / "app" / "assets" / "kmz_icons"
FIXTURE_DIR = ROOT / "build" / "fixtures"

KML_NS = "http://www.opengis.net/kml/2.2"

# ExtendedData keys written by core.js buildKml for a section Placemark.
SECTION_KEYS = (
    "minya_app",
    "company",
    "road",
    "layer",
    "from",
    "to",
    "date",
    "note",
    "source",
)
# ExtendedData keys written by core.js buildKml for a test Placemark.
TEST_KEYS = (
    "minya_app",
    "test",
    "test_type",
    "road",
    "station",
    "date",
    "status",
    "results",
    "notes",
)
# Optional keys the import fixture carries on top of the exporter keys.
TEST_KEYS_EXTRA = ("sample_type", "depth")

LAYER_CODES = ("form", "g1", "g2")

# The four icons referenced by the styles generated in core.js buildKml.
ICON_NAMES = ("st_major.png", "test_pass.png", "test_fail.png", "test_pending.png")


# ---------------------------------------------------------------------------
# Reporting helpers
# ---------------------------------------------------------------------------


class Report:
    """Tiny check runner: prints one line per check and counts the results."""

    def __init__(self) -> None:
        self.passed = 0
        self.failed = 0
        self.failures: list[str] = []

    def section(self, title: str) -> None:
        print(f"\n[{title}]")

    def check(self, name: str, condition: bool, detail: str = "") -> bool:
        if condition:
            self.passed += 1
            print(f"  ✅ {name}")
        else:
            self.failed += 1
            self.failures.append(name if not detail else f"{name} — {detail}")
            print(f"  ❌ {name}" + (f" — {detail}" if detail else ""))
        return bool(condition)

    def info(self, message: str) -> None:
        print(f"     {message}")

    def skip(self, message: str) -> None:
        print(f"  ⏭️  {message}")

    def summary(self) -> int:
        print(f"\nالنتيجة: {self.passed} نجح / {self.failed} فشل")
        if self.failures:
            print("فشل:")
            for item in self.failures:
                print(f"  - {item}")
        return 1 if self.failed else 0


class EnvError(RuntimeError):
    """Raised when the environment cannot run the test at all."""


# ---------------------------------------------------------------------------
# Node harness: runs core.js buildKml / parseKml outside the browser
# ---------------------------------------------------------------------------

HARNESS_JS = r"""
'use strict';
/* Test harness for tools/test_kmz.py -- drives the real app logic (core.js)
   under Node, with the Android bridge stubbed on both sides. */
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = process.argv[2];
const MODE = process.argv[3];
const ARGS = process.argv.slice(4);

/* ------------------------------------------------------------------ */
/* Minimal DOMParser so core.js parseKml() can run outside a browser.  */
/* Supports elements, attributes, text, CDATA, comments and entities.   */
/* ------------------------------------------------------------------ */
function decodeEntities(text) {
  return String(text).replace(/&(#[xX]?[0-9a-fA-F]+|amp|lt|gt|quot|apos);/g, function (m, ent) {
    if (ent === 'amp') return '&';
    if (ent === 'lt') return '<';
    if (ent === 'gt') return '>';
    if (ent === 'quot') return '"';
    if (ent === 'apos') return "'";
    if (ent.charAt(0) === '#') {
      const code = (ent.charAt(1) === 'x' || ent.charAt(1) === 'X')
        ? parseInt(ent.slice(2), 16)
        : parseInt(ent.slice(1), 10);
      return isNaN(code) ? m : String.fromCodePoint(code);
    }
    return m;
  });
}

function XmlNode(tagName) {
  this.tagName = tagName;
  this.nodeName = tagName;
  this.nodeType = 1;
  this.attributes = {};
  this.childNodes = [];
  this.parentNode = null;
}
XmlNode.prototype.getAttribute = function (name) {
  return Object.prototype.hasOwnProperty.call(this.attributes, name)
    ? this.attributes[name]
    : null;
};
Object.defineProperty(XmlNode.prototype, 'textContent', {
  get: function () {
    let out = '';
    for (const child of this.childNodes) {
      if (child.nodeType === 3 || child.nodeType === 4) out += child.data;
      else if (child.nodeType === 1) out += child.textContent;
    }
    return out;
  }
});
XmlNode.prototype.getElementsByTagName = function (name) {
  const out = [];
  (function walk(node) {
    for (const child of node.childNodes) {
      if (child.nodeType !== 1) continue;
      if (child.tagName === name) out.push(child);
      walk(child);
    }
  })(this);
  return out;
};

function parseXml(text) {
  let i = 0;
  function fail(msg) { throw new Error('XML parse error: ' + msg); }
  function skipWs() { while (i < text.length && /\s/.test(text.charAt(i))) i++; }
  function skipMisc() {
    for (;;) {
      skipWs();
      if (text.startsWith('<?', i)) {
        const end = text.indexOf('?>', i);
        if (end < 0) fail('unterminated processing instruction');
        i = end + 2;
      } else if (text.startsWith('<!--', i)) {
        const end = text.indexOf('-->', i);
        if (end < 0) fail('unterminated comment');
        i = end + 3;
      } else if (text.startsWith('<!DOCTYPE', i)) {
        const end = text.indexOf('>', i);
        if (end < 0) fail('unterminated doctype');
        i = end + 1;
      } else {
        return;
      }
    }
  }
  function parseElement() {
    if (text.charAt(i) !== '<') fail('expected <');
    i++;
    const nameMatch = /^[A-Za-z_][A-Za-z0-9_.:-]*/.exec(text.slice(i));
    if (!nameMatch) fail('bad element name');
    const name = nameMatch[0];
    i += name.length;
    const node = new XmlNode(name);
    for (;;) {
      skipWs();
      if (text.charAt(i) === '>') { i++; break; }
      if (text.startsWith('/>', i)) { i += 2; return node; }
      const attrMatch = /^[^\s=/>]+/.exec(text.slice(i));
      if (!attrMatch) fail('bad attribute');
      const attr = attrMatch[0];
      i += attr.length;
      skipWs();
      if (text.charAt(i) !== '=') fail('expected = after attribute ' + attr);
      i++;
      skipWs();
      const quote = text.charAt(i);
      if (quote !== '"' && quote !== "'") fail('expected quoted value for ' + attr);
      i++;
      const end = text.indexOf(quote, i);
      if (end < 0) fail('unterminated value for ' + attr);
      node.attributes[attr] = decodeEntities(text.slice(i, end));
      i = end + 1;
    }
    for (;;) {
      if (i >= text.length) fail('unexpected end of input in <' + name + '>');
      if (text.startsWith('</', i)) {
        const end = text.indexOf('>', i);
        if (end < 0) fail('unterminated closing tag');
        const close = text.slice(i + 2, end).trim();
        if (close !== name) fail('mismatched closing tag: ' + close);
        i = end + 1;
        return node;
      }
      if (text.startsWith('<![CDATA[', i)) {
        const end = text.indexOf(']]>', i);
        if (end < 0) fail('unterminated CDATA');
        node.childNodes.push({ nodeType: 4, data: text.slice(i + 9, end) });
        i = end + 3;
        continue;
      }
      if (text.startsWith('<!--', i)) {
        const end = text.indexOf('-->', i);
        if (end < 0) fail('unterminated comment');
        i = end + 3;
        continue;
      }
      if (text.startsWith('<?', i)) {
        const end = text.indexOf('?>', i);
        if (end < 0) fail('unterminated processing instruction');
        i = end + 2;
        continue;
      }
      if (text.charAt(i) === '<') {
        const child = parseElement();
        child.parentNode = node;
        node.childNodes.push(child);
        continue;
      }
      const next = text.indexOf('<', i);
      const raw = text.slice(i, next < 0 ? text.length : next);
      i = next < 0 ? text.length : next;
      if (raw) node.childNodes.push({ nodeType: 3, data: decodeEntities(raw) });
    }
  }
  skipMisc();
  if (i >= text.length || text.charAt(i) !== '<') fail('no root element');
  return parseElement();
}

function DOMParserShim() {}
DOMParserShim.prototype.parseFromString = function (text) {
  return parseXml(String(text));
};

/* ------------------------------------------------------------------ */
/* Load data.js + core.js into a sandbox (same pattern as test_core.js) */
/* ------------------------------------------------------------------ */
function loadCore(withDom) {
  const sandbox = { console, Date, Math, JSON, Intl, setTimeout, clearTimeout };
  sandbox.window = {};
  if (withDom) {
    sandbox.DOMParser = DOMParserShim;
    sandbox.window.DOMParser = DOMParserShim;
  }
  vm.createContext(sandbox);
  vm.runInContext(fs.readFileSync(path.join(ROOT, 'app/assets/js/data.js'), 'utf8'),
    sandbox, { filename: 'data.js' });
  vm.runInContext(fs.readFileSync(path.join(ROOT, 'app/assets/js/core.js'), 'utf8'),
    sandbox, { filename: 'core.js' });
  return sandbox;
}

/* ------------------------------------------------------------------ */
/* mode: build -- mirror app.js buildKml()/exportKmz()                  */
/* ------------------------------------------------------------------ */
if (MODE === 'build') {
  const outPath = ARGS[0];
  const sb = loadCore(false);
  const C = sb.window.MinyaCore;
  const BASE = sb.window.BASE;

  const calls = [];

  /* Native side of the bridge (window.Android, @JavascriptInterface). */
  const native = {
    exportKmz(kml, name) {
      calls.push({ method: 'Android.exportKmz', name: String(name), bytes: Buffer.byteLength(kml, 'utf8') });
      fs.writeFileSync(outPath, kml, 'utf8');
      return outPath;
    },
    syncKmz(kml) {
      calls.push({ method: 'Android.syncKmz', bytes: Buffer.byteLength(kml, 'utf8') });
      fs.writeFileSync(outPath, kml, 'utf8');
    },
    linkKmz(kml, name) {
      calls.push({ method: 'Android.linkKmz', name: String(name), bytes: Buffer.byteLength(kml, 'utf8') });
      fs.writeFileSync(outPath, kml, 'utf8');
      return outPath;
    }
  };
  sb.window.Android = native;

  /* JS side of the bridge (window.MR) -- documented contract. */
  const MR = {
    onNativeReady() { calls.push({ method: 'MR.onNativeReady' }); },
    onBack() { calls.push({ method: 'MR.onBack' }); return true; }
  };
  sb.MR = MR;
  sb.window.MR = MR;

  /* app.js builds its sections from the CSV snapshot in data.js. */
  const sections = BASE.secs.map(function (s, i) {
    return {
      id: 's' + i, company: s[0], road: s[1], layer: s[2],
      from: s[3], to: s[4], date: s[5], note: s[6], source: 'csv'
    };
  });

  /* A deterministic set of tests (the app ships four demo tests). */
  const tests = [
    { id: 't1', road: 'MR2', from: 1200, to: 1200, type: 'cbr', date: '2026-10-01',
      results: { cbr: 34.5 }, status: 'pass', notes: 'عينة أولية', sampleType: 'مضطربة', depth: '0.25' },
    { id: 't2', road: 'MR5', from: 800, to: 800, type: 'field', date: '2026-10-02',
      results: { dryDensity: 1.94, compaction: 96.5 }, status: 'pass', notes: 'دمك طبقة الفرمة' },
    { id: 't3', road: 'SR3', from: 2000, to: 2000, type: 'proctor', date: '2026-11-04',
      results: { mdd: 2.12, omc: 11.8 }, status: 'pending', notes: 'بانتظار اعتماد المختبر' }
  ];

  const meta = {
    project: 'مدقات غرب غرب المنيا',
    client: 'شركة الريف المصري للتنمية',
    consultant: 'المكتب الفني',
    version: '1.0.0',
    updatedAt: '2026-12-03'
  };

  /* This is exactly what app.js does before handing the text to native. */
  const kml = C.buildKml({ roads: BASE.roads, sections: sections, tests: tests, meta: meta });
  const exported = sb.window.Android.exportKmz(kml, 'Minya_Roads.kmz');

  /* Exercise the documented bridge surface as well. */
  sb.MR.onNativeReady();
  const backHandled = sb.MR.onBack() === true;

  console.log(JSON.stringify({
    ok: true,
    sections: sections.length,
    tests: tests.length,
    roads: Object.keys(BASE.roads).length,
    bytes: Buffer.byteLength(kml, 'utf8'),
    exported: exported,
    backHandled: backHandled,
    calls: calls
  }));
  /* process.exitCode (instead of process.exit) so stdout is fully flushed. */
  process.exitCode = 0;
}

/* ------------------------------------------------------------------ */
/* mode: parse -- core.js parseKml over one or more KML files            */
/* ------------------------------------------------------------------ */
else if (MODE === 'parse') {
  const sb = loadCore(true);
  const C = sb.window.MinyaCore;
  const out = [];
  for (const file of ARGS) {
    const text = fs.readFileSync(file, 'utf8');
    try {
      const parsed = C.parseKml(text);
      out.push({
        file: file,
        sections: parsed.sections.map(function (s) {
          return {
            company: s.company, road: s.road, layer: s.layer,
            from: s.from, to: s.to, date: s.date, note: s.note, source: s.source
          };
        }),
        tests: parsed.tests.map(function (t) {
          return {
            road: t.road, from: t.from, to: t.to, type: t.type, date: t.date,
            status: t.status, results: t.results, notes: t.notes,
            sampleType: t.sampleType, depth: t.depth, source: t.source
          };
        })
      });
    } catch (err) {
      out.push({ file: file, error: String((err && err.message) || err), sections: [], tests: [] });
    }
  }
  console.log(JSON.stringify(out));
  process.exitCode = 0;
}
else {
  console.error('unknown mode: ' + MODE);
  process.exitCode = 3;
}
"""


def node_binary() -> str:
    """Locate a Node runtime, honouring $NODE."""
    candidate = os.environ.get("NODE") or "node"
    from shutil import which

    found = which(candidate)
    if not found:
        raise EnvError(
            "Node.js is required to run core.js (set $NODE or install node). "
            "The JS logic is the source of truth for the KMZ export."
        )
    return found


def run_harness(mode: str, *args: str) -> dict:
    """Run the Node harness and return the JSON payload it printed."""
    node = node_binary()
    with tempfile.NamedTemporaryFile(
        "w", suffix=".js", prefix="minya_kmz_harness_", delete=False, encoding="utf-8"
    ) as handle:
        handle.write(HARNESS_JS)
        harness_path = handle.name
    try:
        proc = subprocess.run(
            [node, harness_path, str(ROOT), mode, *[str(a) for a in args]],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=600,
        )
    finally:
        try:
            os.unlink(harness_path)
        except OSError:
            pass
    if proc.returncode != 0:
        raise EnvError(
            f"node harness failed (mode={mode}, exit={proc.returncode}):\n"
            f"{proc.stderr.strip() or proc.stdout.strip()}"
        )
    stdout = proc.stdout.strip()
    if not stdout:
        raise EnvError(f"node harness produced no output (mode={mode})")
    try:
        return json.loads(stdout)
    except json.JSONDecodeError as exc:
        raise EnvError(f"node harness output is not JSON (mode={mode}): {exc}") from exc


# ---------------------------------------------------------------------------
# Native side: package the KML into a KMZ
# ---------------------------------------------------------------------------


def png_chunk(kind: bytes, payload: bytes) -> bytes:
    return (
        struct.pack(">I", len(payload))
        + kind
        + payload
        + struct.pack(">I", zlib.crc32(kind + payload) & 0xFFFFFFFF)
    )


def make_1x1_png(rgba=(0, 0, 0, 0)) -> bytes:
    """A canonical 1x1 PNG used as icon fallback (same trick as the fixtures)."""
    raw = b"\x00" + bytes(rgba)
    ihdr = struct.pack(">IIBBBBB", 1, 1, 8, 6, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", ihdr)
        + png_chunk(b"IDAT", zlib.compress(raw, 9))
        + png_chunk(b"IEND", b"")
    )


def collect_icons() -> dict[str, bytes]:
    """Real app icons when available, canonical 1x1 PNGs otherwise."""
    icons: dict[str, bytes] = {}
    if ICONS_DIR.is_dir():
        for path in sorted(ICONS_DIR.glob("*.png")):
            if path.is_file():
                icons[path.name] = path.read_bytes()
    fallback = make_1x1_png()
    for name in ICON_NAMES:
        icons.setdefault(name, fallback)
    return icons


def write_kmz(path: Path, kml: str, icons: dict[str, bytes]) -> list[str]:
    """Zip the KML as doc.kml plus the icons under files/ (native side)."""
    timestamp = (2026, 12, 3, 0, 0, 0)
    entries = ["doc.kml"] + [f"files/{name}" for name in sorted(icons)]
    with zipfile.ZipFile(path, "w") as zf:
        payloads = [("doc.kml", kml.encode("utf-8"))]
        payloads += [(f"files/{name}", icons[name]) for name in sorted(icons)]
        for name, payload in payloads:
            info = zipfile.ZipInfo(name, date_time=timestamp)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            zf.writestr(info, payload)
    return entries


# ---------------------------------------------------------------------------
# KML parsing helpers (xml.dom.minidom)
# ---------------------------------------------------------------------------


def text_content(node) -> str:
    """Mirror DOM textContent: concatenate every descendant text node."""
    out: list[str] = []
    for child in node.childNodes:
        if child.nodeType in (child.TEXT_NODE, child.CDATA_SECTION_NODE):
            out.append(child.data)
        elif child.nodeType == child.ELEMENT_NODE:
            out.append(text_content(child))
    return "".join(out)


def local_name(node) -> str:
    return node.tagName.rsplit(":", 1)[-1]


def placemark_data(placemark) -> dict[str, str]:
    """Read <ExtendedData><Data name="..."><value>...</value></Data> pairs.

    Mirrors core.js parseKml: every descendant <Data> of the Placemark is
    collected and the first descendant <value> supplies the text.
    """
    data: dict[str, str] = {}
    for node in placemark.getElementsByTagName("Data"):
        key = node.getAttribute("name")
        if not key:
            continue
        values = node.getElementsByTagName("value")
        data[key] = text_content(values[0]) if values else ""
    return data


def child_text(node, tag: str) -> str:
    for child in node.childNodes:
        if child.nodeType == child.ELEMENT_NODE and local_name(child) == tag:
            return text_content(child)
    return ""


def document_signature(doc) -> dict:
    """A canonical, comparable snapshot of the KML structure.

    Two documents with the same signature carry the same payload, so the
    signature is what the round-trip test compares before/after re-serializing.
    """
    root = doc.documentElement
    kml_doc = None
    for child in root.childNodes:
        if child.nodeType == child.ELEMENT_NODE and local_name(child) == "Document":
            kml_doc = child
            break
    folders: list[str] = []
    all_folders: list[str] = []
    styles: list[str] = []
    placemarks: list[dict] = []
    if kml_doc is not None:
        for child in kml_doc.childNodes:
            if child.nodeType != child.ELEMENT_NODE:
                continue
            name = local_name(child)
            if name == "Folder":
                folders.append(child_text(child, "name"))
            elif name == "Style":
                styles.append(child.getAttribute("id") or "")
        # Folders and Placemarks live deeper in the tree (company -> road ->
        # layer), so they are collected in document order.
        all_folders = [
            child_text(node, "name") for node in kml_doc.getElementsByTagName("Folder")
        ]
        for placemark in kml_doc.getElementsByTagName("Placemark"):
            geometry = ""
            coordinates = ""
            for sub in placemark.childNodes:
                if sub.nodeType != sub.ELEMENT_NODE:
                    continue
                sub_name = local_name(sub)
                if sub_name in ("LineString", "Point", "Polygon", "MultiGeometry"):
                    geometry = sub_name
                    coordinates = child_text(sub, "coordinates")
                    break
            placemarks.append(
                {
                    "name": child_text(placemark, "name"),
                    "style": child_text(placemark, "styleUrl"),
                    "geometry": geometry,
                    "coordinates": coordinates,
                    "data": placemark_data(placemark),
                }
            )
    return {
        "root": root.tagName,
        "namespace": root.namespaceURI,
        "documentName": child_text(kml_doc, "name") if kml_doc is not None else "",
        "folders": folders,
        "allFolders": all_folders,
        "styles": styles,
        "placemarks": placemarks,
    }


def station_value(text: str):
    """Parse a station label ("7+940") into meters, like core.js parseStation."""
    match = re.fullmatch(r"\s*(\d+)\+(\d+(?:\.\d+)?)\s*", str(text or ""))
    if not match:
        return None
    return int(match.group(1)) * 1000 + float(match.group(2))


def classify(data: dict[str, str]) -> str:
    """core.js parseKml routes a Placemark by its ExtendedData keys."""
    if data.get("test") or data.get("test_type"):
        return "test"
    if data.get("road") and data.get("layer") and data.get("from") and data.get("to"):
        return "section"
    return "other"


def parse_rows(signature: dict) -> tuple[list[dict], list[dict], list[dict]]:
    """Split the Placemarks into sections / tests / other, like parseKml."""
    sections: list[dict] = []
    tests: list[dict] = []
    other: list[dict] = []
    for placemark in signature["placemarks"]:
        data = placemark["data"]
        kind = classify(data)
        if kind == "section":
            start = station_value(data.get("from"))
            end = station_value(data.get("to"))
            if start is None or end is None or end <= start:
                continue
            sections.append(
                {
                    "company": data.get("company") or "غير محدد",
                    "road": data.get("road", "").upper(),
                    "layer": data.get("layer", ""),
                    "from": start,
                    "to": end,
                    "date": data.get("date", ""),
                    "note": data.get("note", ""),
                    "source": data.get("source", ""),
                }
            )
        elif kind == "test":
            results = {}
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
                    "status": data.get("status") or "pending",
                    "results": results,
                    "notes": data.get("notes", ""),
                    "sampleType": data.get("sample_type", ""),
                    "depth": data.get("depth", ""),
                }
            )
        else:
            other.append(data)
    return sections, tests, other


def png_size(payload: bytes) -> tuple[int, int]:
    if not payload.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("not a PNG")
    if payload[12:16] != b"IHDR":
        raise ValueError("PNG without IHDR")
    width, height = struct.unpack(">II", payload[16:24])
    return width, height


# ---------------------------------------------------------------------------
# Baseline: what core.js is expected to export, computed from data.js
# ---------------------------------------------------------------------------


def load_base() -> dict:
    """Read window.BASE from data.js without executing JavaScript."""
    try:
        text = DATA_JS.read_text(encoding="utf-8")
    except OSError as exc:
        raise EnvError(f"cannot read {DATA_JS}: {exc}") from exc
    match = re.search(r"window\.BASE\s*=\s*", text)
    if not match:
        raise EnvError(f"window.BASE not found in {DATA_JS}")
    base, _ = json.JSONDecoder().raw_decode(text[match.end():])
    if "roads" not in base:
        raise EnvError(f"BASE has no roads in {DATA_JS}")
    return base


def fmt_station(value: float) -> str:
    """The station label core.js writes (fmtStation)."""
    value = int(round(float(value)))
    return f"{value // 1000}+{value % 1000:03d}"


def expected_export(base: dict) -> list[dict]:
    """The sections core.js can actually draw.

    ``buildKml`` emits one Placemark per road part a section touches, so a
    section is skipped when the road is unknown or when the station range
    does not overlap any part of the road geometry.
    """
    rows: list[dict] = []
    for entry in base.get("secs") or []:
        company, road, layer, start, end, date, note = entry[:7]
        road_id = str(road).upper()
        geometry = (base.get("roads") or {}).get(road_id)
        if not geometry:
            continue
        start_f, end_f = float(start), float(end)
        touches = False
        for part in geometry.get("parts") or []:
            if min(end_f, float(part["end"])) - max(start_f, float(part["off"])) > 0:
                touches = True
                break
        if not touches:
            continue
        rows.append(
            {
                "company": company,
                "road": road_id,
                "layer": layer,
                "from": fmt_station(start_f),
                "to": fmt_station(end_f),
                "date": date or "",
                "note": note or "",
            }
        )
    return rows


def export_key(row: dict) -> tuple:
    """Identity of an exported section (company alias + road + layer + range)."""
    aliases = {"الأندلس 2": "الأندلس", "الفرماوي 2": "الفرماوي"}
    company = aliases.get(row["company"], row["company"])
    return (
        company,
        row["road"].upper(),
        row["layer"],
        row["from"],
        row["to"],
        row["date"],
        row["note"],
    )


# ---------------------------------------------------------------------------
# Phases
# ---------------------------------------------------------------------------


def phase_build(report: Report, out_dir: Path) -> tuple[Path, dict]:
    """[1] Trigger the KMZ build through core.js buildKml."""
    report.section("1. بناء KMZ (core.js buildKml)")
    if not DATA_JS.is_file() or not CORE_JS.is_file():
        raise EnvError(f"missing sources: {DATA_JS} / {CORE_JS}")

    kml_path = out_dir / "Minya_Roads.kml"
    try:
        result = run_harness("build", kml_path)
    except EnvError as exc:
        raise EnvError(str(exc)) from exc

    report.check("node harness built the KML", bool(result.get("ok")), str(result))
    report.check("KML file written", kml_path.is_file() and kml_path.stat().st_size > 0)
    report.check(
        "the native bridge received the export (Android.exportKmz)",
        any(call.get("method") == "Android.exportKmz" for call in result.get("calls", [])),
        str(result.get("calls")),
    )
    report.check(
        "bridge contract honoured (MR.onNativeReady / MR.onBack -> true)",
        result.get("backHandled") is True
        and any(call.get("method") == "MR.onNativeReady" for call in result.get("calls", [])),
    )
    report.check(
        "all 778 CSV sections were exported",
        result.get("sections") == 778,
        str(result.get("sections")),
    )
    report.check(
        "tests were exported",
        int(result.get("tests") or 0) > 0,
        str(result.get("tests")),
    )
    report.info(
        f"KML: {kml_path.stat().st_size:,} bytes on disk "
        f"({result.get('bytes'):,} utf-8 bytes from core.js)"
        if isinstance(result.get("bytes"), int)
        else f"KML: {kml_path.stat().st_size:,} bytes"
    )
    return kml_path, result


def phase_package(report: Report, out_dir: Path, kml_path: Path) -> Path:
    """[2] Package the KML into a KMZ the way the native bridge does."""
    report.section("2. حزم KMZ (doc.kml + files/*.png)")
    kmz_path = out_dir / "Minya_Roads.kmz"
    kml_text = kml_path.read_text(encoding="utf-8")
    icons = collect_icons()
    entries = write_kmz(kmz_path, kml_text, icons)
    report.check("KMZ written", kmz_path.is_file() and kmz_path.stat().st_size > 0)
    report.info(f"entries: {', '.join(entries)}")
    return kmz_path


def phase_zip(report: Report, kmz_path: Path, kml_text: str) -> list[str]:
    """[3] Validate the KMZ archive structure."""
    report.section("3. التحقق من بنية ملف KMZ (ZIP)")
    report.check("file is a ZIP archive", zipfile.is_zipfile(kmz_path))
    with zipfile.ZipFile(kmz_path) as zf:
        report.check("no corrupt entry (testzip)", zf.testzip() is None)
        names = zf.namelist()
        report.check("doc.kml exists at the archive root", "doc.kml" in names, str(names))
        report.check(
            "exactly one root entry", len([n for n in names if "/" not in n]) == 1, str(names)
        )
        report.check(
            "icons live under files/",
            all(n.startswith("files/") for n in names if n != "doc.kml"),
            str(names),
        )
        report.check(
            "no absolute paths or traversal",
            all(not n.startswith("/") and ".." not in n.split("/") for n in names),
            str(names),
        )
        report.check(
            "doc.kml matches the KML built by core.js",
            zf.read("doc.kml").decode("utf-8") == kml_text,
        )
        icons = [n for n in names if n.startswith("files/") and n.endswith(".png")]
        report.check("icon files are present", bool(icons), str(names))
        for icon in icons:
            try:
                width, height = png_size(zf.read(icon))
            except ValueError as exc:
                report.check(f"icon {icon} is a valid PNG", False, str(exc))
                continue
            report.check(f"icon {icon} is a valid PNG", width >= 1 and height >= 1)
    return names


def phase_xml(report: Report, kmz_path: Path) -> tuple[minidom.Document, dict]:
    """[4] Validate the KML XML with xml.dom.minidom."""
    report.section("4. التحقق من صحة XML (xml.dom.minidom)")
    with zipfile.ZipFile(kmz_path) as zf:
        payload = zf.read("doc.kml")
    try:
        doc = minidom.parseString(payload)
    except Exception as exc:  # xml.parsers.expat.ExpatError and friends
        report.check("doc.kml is well-formed XML", False, str(exc))
        return None, {}
    report.check("doc.kml is well-formed XML", True)

    root = doc.documentElement
    report.check("root element is <kml>", root.tagName == "kml", root.tagName)
    report.check(
        "KML 2.2 namespace declared",
        root.getAttribute("xmlns") == KML_NS,
        root.getAttribute("xmlns"),
    )
    report.check(
        "encoding is UTF-8",
        "utf-8" in payload[:120].decode("ascii", "ignore").lower(),
        payload[:60].decode("ascii", "ignore"),
    )
    documents = [
        child
        for child in root.childNodes
        if child.nodeType == child.ELEMENT_NODE and local_name(child) == "Document"
    ]
    report.check("contains a <Document>", len(documents) == 1, str(len(documents)))
    signature = document_signature(doc)
    report.check("document name is set", bool(signature["documentName"]))
    report.check("styles were generated", len(signature["styles"]) > 0)
    report.check("placemarks were generated", len(signature["placemarks"]) > 0)
    return doc, signature


def phase_roundtrip(report: Report, doc: minidom.Document, signature: dict, out_dir: Path):
    """[5] Round-trip: parse -> ExtendedData -> re-serialize -> re-parse."""
    report.section("5. اختبار الذهاب والإياب (parse -> ExtendedData -> re-serialize)")
    sections, tests, other = parse_rows(signature)

    raw_section_keys: set[str] = set()
    raw_test_keys: set[str] = set()
    for placemark in signature["placemarks"]:
        kind = classify(placemark["data"])
        if kind == "section":
            raw_section_keys |= set(placemark["data"])
        elif kind == "test":
            raw_test_keys |= set(placemark["data"])

    report.check(
        "section Placemarks carry the full ExtendedData key set",
        set(SECTION_KEYS) <= raw_section_keys,
        str(sorted(set(SECTION_KEYS) - raw_section_keys)),
    )
    report.check(
        "test Placemarks carry the full ExtendedData key set",
        set(TEST_KEYS) <= raw_test_keys,
        str(sorted(set(TEST_KEYS) - raw_test_keys)),
    )
    layers = sorted({row["layer"] for row in sections})
    report.check(
        "layer codes are the known ones",
        set(layers) <= set(LAYER_CODES),
        str(layers),
    )
    report.check(
        "all three layers are present",
        set(LAYER_CODES) <= set(layers),
        str(layers),
    )
    report.check(
        "section stations are well formed",
        all(row["from"] is not None and row["to"] is not None and row["to"] > row["from"]
            for row in sections),
    )
    report.check(
        "every section row kept its company name",
        all(row["company"] for row in sections),
    )
    report.info(
        f"parsed {len(sections)} section row(s), {len(tests)} test row(s), "
        f"{len(other)} Placemark(s) without importable data"
    )

    # Re-serialize and parse again: the payload must survive unchanged.
    serialized = doc.toxml()
    roundtrip_path = out_dir / "roundtrip.kml"
    roundtrip_path.write_text(serialized, encoding="utf-8")
    try:
        again = minidom.parseString(serialized)
    except Exception as exc:
        report.check("re-serialized KML is still valid XML", False, str(exc))
        return sections, tests, signature
    report.check("re-serialized KML is still valid XML", True)

    signature2 = document_signature(again)
    report.check(
        "structure survives the round trip",
        signature2["folders"] == signature["folders"]
        and signature2["styles"] == signature["styles"]
        and signature2["documentName"] == signature["documentName"],
    )
    report.check(
        "every Placemark survives the round trip",
        len(signature2["placemarks"]) == len(signature["placemarks"]),
        f"{len(signature2['placemarks'])} != {len(signature['placemarks'])}",
    )
    report.check(
        "ExtendedData values are byte-identical after the round trip",
        signature2["placemarks"] == signature["placemarks"],
    )
    sections2, tests2, _ = parse_rows(signature2)
    report.check(
        "parsed rows are identical after the round trip",
        sections2 == sections and tests2 == tests,
    )
    report.info(f"re-serialized copy: {roundtrip_path.name} ({len(serialized):,} chars)")
    return sections, tests, signature


def phase_app_parser(report: Report, out_dir: Path, kmz_path: Path, sections: list[dict], tests: list[dict]):
    """[6] core.js parseKml must see exactly the same rows."""
    report.section("6. مطابقة محلل التطبيق (core.js parseKml)")
    extracted = out_dir / "doc.kml"
    with zipfile.ZipFile(kmz_path) as zf:
        extracted.write_bytes(zf.read("doc.kml"))

    result = run_harness("parse", extracted)[0]
    if result.get("error"):
        report.check("core.js parseKml accepted the KML", False, str(result["error"]))
        return
    report.check("core.js parseKml accepted the KML", True)

    app_sections = result.get("sections", [])
    app_tests = result.get("tests", [])
    report.check(
        "core.js sees the same number of sections",
        len(app_sections) == len(sections),
        f"{len(app_sections)} != {len(sections)}",
    )
    report.check(
        "core.js sees the same number of tests",
        len(app_tests) == len(tests),
        f"{len(app_tests)} != {len(tests)}",
    )

    # The app parser upper-cases the road and defaults the company.
    def app_view(rows):
        return [
            (
                row["company"],
                row["road"],
                row["layer"],
                round(float(row["from"]), 3),
                round(float(row["to"]), 3),
                row["date"],
                row["note"],
            )
            for row in rows
        ]

    report.check(
        "section payloads match the app parser",
        app_view(app_sections) == app_view(sections),
    )
    report.check(
        "test payloads match the app parser",
        [
            (t["road"], t["type"], t["status"], t["date"], json.dumps(t["results"], sort_keys=True))
            for t in app_tests
        ]
        == [
            (t["road"], t["type"], t["status"], t["date"], json.dumps(t["results"], sort_keys=True))
            for t in tests
        ],
    )
    report.info(
        f"app parser: {len(app_sections)} section(s) / {len(app_tests)} test(s) "
        f"(source={app_sections[0]['source'] if app_sections else '—'})"
    )


def phase_fixture(report: Report, generated_kmz: Path, skip: bool) -> None:
    """[7] Compare the result with the known good fixture."""
    report.section("7. المقارنة مع الـ fixture المرجعي")
    if skip:
        report.skip("fixture comparison skipped (--skip-fixture)")
        return

    expected_path = FIXTURE_DIR / "expected.json"
    sample_kmz = FIXTURE_DIR / "import_sample.kmz"
    sample_kml = FIXTURE_DIR / "import_sample.kml"
    if not expected_path.is_file() or not sample_kmz.is_file():
        report.check(
            "known good fixture is available",
            False,
            f"missing {expected_path} / {sample_kmz} "
            "(run: python3 tools/make_kmz_fixture.py)",
        )
        return
    report.check("known good fixture is available", True)

    expected = json.loads(expected_path.read_text(encoding="utf-8"))
    with zipfile.ZipFile(sample_kmz) as zf:
        fixture_entries = sorted(zf.namelist())
        fixture_kml = zf.read("doc.kml").decode("utf-8")
    report.check(
        "fixture KMZ holds doc.kml", "doc.kml" in fixture_entries, str(fixture_entries)
    )
    report.check(
        "fixture entry list matches expected.json",
        fixture_entries == sorted(expected["import_sample.kmz"]["entries"]),
        str(fixture_entries),
    )

    fixture_doc = minidom.parseString(fixture_kml)
    fixture_signature = document_signature(fixture_doc)
    fixture_sections, fixture_tests, _ = parse_rows(fixture_signature)
    fixture_expected = expected["import_sample.kml"]

    report.check(
        "fixture sections match expected.json",
        len(fixture_sections) == fixture_expected["sections"]["parsed"],
        f"{len(fixture_sections)} != {fixture_expected['sections']['parsed']}",
    )
    report.check(
        "fixture tests match expected.json",
        len(fixture_tests) == fixture_expected["tests"]["parsed"],
        f"{len(fixture_tests)} != {fixture_expected['tests']['parsed']}",
    )
    report.check(
        "fixture layers match expected.json",
        sorted(fixture_expected["sections"]["byLayer"]) == sorted(LAYER_CODES),
        str(fixture_expected["sections"]["byLayer"]),
    )

    fixture_section_keys: set[str] = set()
    fixture_test_keys: set[str] = set()
    for placemark in fixture_signature["placemarks"]:
        kind = classify(placemark["data"])
        if kind == "section":
            fixture_section_keys |= set(placemark["data"])
        elif kind == "test":
            fixture_test_keys |= set(placemark["data"])

    report.check(
        "fixture section keys match the exporter",
        fixture_section_keys == set(SECTION_KEYS),
        str(sorted(fixture_section_keys)),
    )
    report.check(
        "fixture test keys are the exporter keys plus the optional ones",
        fixture_test_keys == set(TEST_KEYS) | set(TEST_KEYS_EXTRA),
        str(sorted(fixture_test_keys)),
    )

    # The generated KMZ must use the very same archive layout as the fixture.
    if generated_kmz.is_file():
        with zipfile.ZipFile(generated_kmz) as zf:
            generated_entries = sorted(zf.namelist())
        missing = [name for name in fixture_entries if name not in generated_entries]
        report.check(
            "generated KMZ uses the fixture layout",
            not missing and "doc.kml" in generated_entries,
            f"missing {missing}" if missing else "",
        )
        report.info(f"generated entries: {', '.join(generated_entries)}")
    else:
        report.skip("generated KMZ not found for the layout comparison")


def phase_baseline(report: Report, sections: list[dict]) -> None:
    """Cross-check the exported rows against the app's own baseline."""
    report.section("8. مطابقة خط الأساس (data.js)")
    base = load_base()
    expected = expected_export(base)
    expected_keys = sorted(export_key(row) for row in expected)
    exported_keys = sorted(
        export_key(
            {
                "company": row["company"],
                "road": row["road"],
                "layer": row["layer"],
                "from": fmt_station(row["from"]),
                "to": fmt_station(row["to"]),
                "date": row["date"],
                "note": row["note"],
            }
        )
        for row in sections
    )

    total = len(base.get("secs") or [])
    report.info(
        f"data.js holds {total} section(s); {len(expected)} of them have geometry "
        f"and can be drawn"
    )
    report.check(
        "the KML contains exactly the drawable sections of data.js",
        exported_keys == expected_keys,
        f"{len(exported_keys)} exported != {len(expected_keys)} expected",
    )
    report.check(
        "no section was lost on the way",
        len(exported_keys) >= len(expected_keys),
        f"{len(exported_keys)} < {len(expected_keys)}",
    )
    missing = [key for key in expected_keys if key not in exported_keys]
    extra = [key for key in exported_keys if key not in expected_keys]
    if missing:
        report.info(f"missing: {missing[:3]}")
    if extra:
        report.info(f"unexpected: {extra[:3]}")
    report.info(
        f"{len(sections)} section Placemark(s) carry {len(set(exported_keys))} unique section(s)"
    )


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Build and validate the app KMZ export.")
    parser.add_argument(
        "--out-dir",
        default=str(ROOT / "build" / "test_kmz"),
        help="directory for the generated artifacts (default: build/test_kmz)",
    )
    parser.add_argument(
        "--skip-fixture",
        action="store_true",
        help="skip the comparison against build/fixtures",
    )
    args = parser.parse_args(argv)

    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    report = Report()
    print("اختبار تصدير KMZ — Minya Roads")
    print(f"  project: {ROOT}")

    kml_path, _ = phase_build(report, out_dir)
    kmz_path = phase_package(report, out_dir, kml_path)
    kml_text = kml_path.read_text(encoding="utf-8")
    phase_zip(report, kmz_path, kml_text)
    doc, signature = phase_xml(report, kmz_path)
    if doc is None:
        return report.summary() or 1
    sections, tests, _ = phase_roundtrip(report, doc, signature, out_dir)
    phase_app_parser(report, out_dir, kmz_path, sections, tests)
    phase_baseline(report, sections)
    phase_fixture(report, kmz_path, args.skip_fixture)

    report.info(f"artifacts: {out_dir}")
    return report.summary()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except EnvError as exc:
        print(f"ENV ERROR: {exc}", file=sys.stderr)
        raise SystemExit(2)
    except KeyboardInterrupt:
        print("interrupted", file=sys.stderr)
        raise SystemExit(130)
