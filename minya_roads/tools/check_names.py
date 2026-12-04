#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""check_names.py — read-only naming audit for the Minya Roads project.

Audits road IDs across:
  1. app/assets/js/data.js            -> window.BASE.roads
  2. app/assets/js/data.js            -> window.BASE.secs
  3. app/assets/sources/sections.csv  -> the receptions CSV
  4. app/assets/sources/all_roads.kml -> folder / alignment / text-label names

Normalization (applied to every road ID before comparison):
  * Unicode NFKC, trim, collapse runs of whitespace
  * uppercase (case-insensitive matching)
  * "M.R(6)" / "M.R ( 6 )" / "S.R(10)" -> "MR6" / "SR10"
  * "LINK2", "link   2" -> "LINK 2"

The script also reports:
  * IDs that appear in exactly one source
  * company aliases (BASE.comps "… 2" rows + core.js COMPANY_ALIASES)
  * layer keys and any case/whitespace/unknown variants
  * the CSV roads that have no BASE.roads geometry

Output: a readable text report followed by a JSON document.
Only Python's standard library is used.
"""

from __future__ import annotations

import argparse
import csv
import datetime as _dt
import json
import re
import sys
import unicodedata
import xml.etree.ElementTree as ET
from collections import Counter, defaultdict
from pathlib import Path

KML_NS = {"k": "http://www.opengis.net/kml/2.2"}

# Road labels that appear in the Civil 3D export, e.g. "M.R(5) LINK 1" or "S.R(10)".
ROAD_LABEL_RE = re.compile(
    r"^[MS]\s*\.?\s*R\s*\(\s*\d+\s*\)(?:\s*LINK\s*\d+)?$", re.IGNORECASE
)
LINK_SUFFIX_RE = re.compile(r"^(?P<base>.+?)\s+LINK\s+(?P<n>\d+)$", re.IGNORECASE)

CANONICAL_LAYERS = ("form", "g1", "g2")
SOURCE_ORDER = ("geometry", "secs", "csv", "kml")
SOURCE_LABELS = {
    "geometry": "data.js BASE.roads",
    "secs": "data.js BASE.secs",
    "csv": "sources/sections.csv",
    "kml": "all_roads.kml",
}


# --------------------------------------------------------------------------- #
# normalization
# --------------------------------------------------------------------------- #
def clean(raw: object) -> str:
    """NFKC + trim + collapse whitespace, without changing case."""
    s = unicodedata.normalize("NFKC", "" if raw is None else str(raw))
    s = s.replace("\u00a0", " ").replace("\u200b", "")
    return re.sub(r"\s+", " ", s).strip()


def normalize_road_id(raw: object) -> str:
    """Canonical, comparable form of a road ID (uppercase, no dotted prefix)."""
    s = clean(raw)
    if not s:
        return ""
    # M.R(5) / S.R(10) -> MR5 / SR10, tolerating spaces around '.' and '('.
    s = re.sub(r"([MS])\s*\.\s*R\s*\(\s*(\d+)\s*\)", r"\1R\2", s, flags=re.IGNORECASE)
    # Also tolerate "M R(5)" (no dot).
    s = re.sub(r"\b([MS])\s+R\s*\(\s*(\d+)\s*\)", r"\1R\2", s, flags=re.IGNORECASE)
    # "LINK2" / "link   2" -> " LINK 2" (also fixes missing space).
    s = re.sub(
        r"\s*LINK\s*(\d+)\b",
        lambda m: " LINK " + str(int(m.group(1))),
        s,
        flags=re.IGNORECASE,
    )
    return re.sub(r"\s+", " ", s).strip().upper()


def normalize_layer(raw: object) -> str:
    return clean(raw).lower()


def normalize_company(raw: object) -> str:
    return clean(raw)


def road_base(road_id: str) -> str:
    m = LINK_SUFFIX_RE.match(road_id)
    return m.group("base").strip() if m else road_id


def has_link_suffix(road_id: str) -> bool:
    return bool(LINK_SUFFIX_RE.match(road_id))


# --------------------------------------------------------------------------- #
# loaders
# --------------------------------------------------------------------------- #
def load_base(data_js: Path) -> dict:
    text = data_js.read_text(encoding="utf-8")
    m = re.search(r"window\.BASE\s*=\s*", text)
    if not m:
        raise SystemExit(f"window.BASE not found in {data_js}")
    obj, _ = json.JSONDecoder().raw_decode(text[m.end():])
    for key in ("roads", "secs", "comps"):
        if key not in obj:
            raise SystemExit(f"BASE.{key} missing in {data_js}")
    return obj


def load_csv(csv_path: Path) -> list[dict]:
    with csv_path.open(encoding="utf-8-sig", newline="") as fh:
        reader = csv.DictReader(fh)
        if not reader.fieldnames:
            raise SystemExit(f"empty CSV: {csv_path}")
        missing = {"company", "road", "layer"} - set(reader.fieldnames)
        if missing:
            raise SystemExit(f"CSV missing columns {sorted(missing)}: {csv_path}")
        return list(reader)


def load_kml(kml_path: Path) -> dict:
    """Collect road IDs from KML folder names, alignment metadata and text labels."""
    tree = ET.parse(str(kml_path))
    root = tree.getroot()
    folders = root.findall(".//k:Folder", KML_NS)
    placemarks = root.findall(".//k:Placemark", KML_NS)

    by_role: dict[str, set[str]] = {"folder": set(), "alignment": set(), "label": set()}
    raw_by_norm: dict[str, set[str]] = defaultdict(set)
    raw_by_role: dict[str, set[str]] = defaultdict(set)

    # 1) Folder names (currently generic "Text [HEX]" etc., but scan anyway).
    for folder in folders:
        name = clean(folder.findtext("k:name", default="", namespaces=KML_NS))
        if name and ROAD_LABEL_RE.match(name):
            nid = normalize_road_id(name)
            if nid:
                by_role["folder"].add(nid)
                raw_by_norm[nid].add(name)
                raw_by_role["folder"].add(name)

    # 2) Alignment placemarks: the road ID lives in the description "Name" row.
    # 3) Text labels: the placemark name itself is a road label (M.R(n) / S.R(n)).
    alignment_placemarks = 0
    unparsed_alignments = 0
    for pm in placemarks:
        name = clean(pm.findtext("k:name", default="", namespaces=KML_NS))
        if "AECC_ALIGNMENT" in name.upper():
            alignment_placemarks += 1
            desc = pm.findtext("k:description", default="", namespaces=KML_NS) or ""
            mm = re.search(
                r"Name</td>\s*<td>([^<]*)</td>", desc, re.IGNORECASE
            )
            raw = clean(mm.group(1)) if mm else ""
            if not raw:
                unparsed_alignments += 1
            if raw:
                nid = normalize_road_id(raw)
                if nid:
                    by_role["alignment"].add(nid)
                    raw_by_norm[nid].add(raw)
                    raw_by_role["alignment"].add(raw)
        if ROAD_LABEL_RE.match(name):
            nid = normalize_road_id(name)
            if nid:
                by_role["label"].add(nid)
                raw_by_norm[nid].add(name)
                raw_by_role["label"].add(name)

    union = set().union(*by_role.values())
    return {
        "folders": len(folders),
        "placemarks": len(placemarks),
        "alignment_placemarks": alignment_placemarks,
        "unparsed_alignments": unparsed_alignments,
        "by_role": {role: sorted(ids) for role, ids in by_role.items()},
        "raw_by_role": {role: sorted(raw) for role, raw in raw_by_role.items()},
        "raw_by_norm": raw_by_norm,
        "union": union,
    }


def read_core_aliases(core_path: Path) -> dict[str, str]:
    """Read COMPANY_ALIASES from core.js when present; never required."""
    if not core_path.exists():
        return {}
    text = core_path.read_text(encoding="utf-8", errors="replace")
    m = re.search(r"const\s+COMPANY_ALIASES\s*=\s*\{([^}]*)\}", text)
    if not m:
        return {}
    pairs = re.findall(
        r"['\"]([^'\"]+)['\"]\s*:\s*['\"]([^'\"]+)['\"]", m.group(1)
    )
    return {normalize_company(a): normalize_company(b) for a, b in pairs}


# --------------------------------------------------------------------------- #
# helpers
# --------------------------------------------------------------------------- #
def collect_ids(raw_values):
    """Return (set_of_normalized_ids, {normalized: {raw variants}})."""
    by_norm: dict[str, set[str]] = defaultdict(set)
    for raw in raw_values:
        nid = normalize_road_id(raw)
        if nid:
            by_norm[nid].add(clean(raw))
    return set(by_norm), by_norm


def normalize_changes(by_norm: dict[str, set[str]]) -> dict[str, list[str]]:
    out = {}
    for nid, raws in by_norm.items():
        if any(r != nid for r in raws):
            out[nid] = sorted(raws)
    return dict(sorted(out.items()))


def layer_block(raw_values) -> tuple[Counter, dict[str, list[str]]]:
    counts = Counter(normalize_layer(v) for v in raw_values if clean(v))
    variants: dict[str, set[str]] = defaultdict(set)
    for raw in raw_values:
        if clean(raw):
            variants[normalize_layer(raw)].add(clean(raw))
    changed = {
        key: sorted(vals)
        for key, vals in variants.items()
        if any(v != key for v in vals)
    }
    return counts, dict(sorted(changed.items()))


def counts_dict(counter: Counter) -> dict[str, int]:
    return dict(sorted(counter.items()))


def add_finding(findings, severity, code, title, detail, fix):
    findings.append(
        {
            "severity": severity,
            "code": code,
            "title": title,
            "detail": detail,
            "recommended_fix": fix,
        }
    )


# --------------------------------------------------------------------------- #
# audit
# --------------------------------------------------------------------------- #
def build_audit(root: Path) -> dict:
    data_js = root / "app" / "assets" / "js" / "data.js"
    core_js = root / "app" / "assets" / "js" / "core.js"
    csv_path = root / "app" / "assets" / "sources" / "sections.csv"
    kml_path = root / "app" / "assets" / "sources" / "all_roads.kml"

    for path in (data_js, csv_path, kml_path):
        if not path.exists():
            raise SystemExit(f"missing input: {path}")

    base = load_base(data_js)
    csv_rows = load_csv(csv_path)
    kml = load_kml(kml_path)

    # ---- road ID sets -----------------------------------------------------
    geom_set, geom_raw = collect_ids(base["roads"].keys())
    secs_raw_values = [str(row[1]) for row in base["secs"]]
    secs_set, secs_raw = collect_ids(secs_raw_values)
    csv_raw_values = [row["road"] for row in csv_rows]
    csv_set, csv_raw = collect_ids(csv_raw_values)
    kml_set = set(kml["union"])

    source_sets = {
        "geometry": geom_set,
        "secs": secs_set,
        "csv": csv_set,
        "kml": kml_set,
    }
    source_raw = {
        "geometry": geom_raw,
        "secs": secs_raw,
        "csv": csv_raw,
    }
    union = set().union(*source_sets.values())
    presence = {
        rid: [src for src in SOURCE_ORDER if rid in source_sets[src]]
        for rid in union
    }
    only_one = {
        src: sorted(rid for rid, present in presence.items() if present == [src])
        for src in SOURCE_ORDER
    }

    csv_without_geometry = sorted(csv_set - geom_set)
    csv_counts_by_road = Counter(normalize_road_id(r["road"]) for r in csv_rows)
    csv_without_geometry_detail = [
        {
            "road": rid,
            "csv_rows": csv_counts_by_road.get(rid, 0),
            "layers": counts_dict(
                Counter(
                    normalize_layer(r["layer"])
                    for r in csv_rows
                    if normalize_road_id(r["road"]) == rid
                )
            ),
        }
        for rid in csv_without_geometry
    ]

    diff = {
        "geometry_only_vs_csv": sorted(geom_set - csv_set),
        "csv_only_vs_geometry": sorted(csv_set - geom_set),
        "geometry_only_vs_secs": sorted(geom_set - secs_set),
        "secs_only_vs_geometry": sorted(secs_set - geom_set),
        "kml_only_vs_all": sorted(kml_set - geom_set - csv_set - secs_set),
        "kml_missing_from_geometry": sorted(kml_set - geom_set),
        "geometry_missing_from_kml": sorted(geom_set - kml_set),
        "kml_covered_geometry_ids": sorted(geom_set & kml_set),
    }

    # ---- companies --------------------------------------------------------
    csv_company_counts = Counter(normalize_company(r["company"]) for r in csv_rows)
    secs_company_counts = Counter(
        normalize_company(row[0]) for row in base["secs"]
    )
    canonical_companies = sorted(set(csv_company_counts) | set(secs_company_counts))
    comp_names = [normalize_company(row[0]) for row in base["comps"]]

    alias_map: dict[str, dict] = {}
    for name in comp_names:
        m = re.match(r"^(.*?)\s+(\d+)$", name)
        if m:
            base_name = m.group(1).strip()
            if base_name in canonical_companies:
                alias_map.setdefault(
                    name, {"canonical": base_name, "sources": set()}
                )["sources"].add("BASE.comps")
    for alias, canonical in read_core_aliases(core_js).items():
        entry = alias_map.setdefault(
            alias, {"canonical": canonical, "sources": set()}
        )
        entry["sources"].add("core.js")
    company_aliases = [
        {
            "alias": alias,
            "canonical": info["canonical"],
            "sources": sorted(info["sources"]),
        }
        for alias, info in sorted(alias_map.items())
    ]

    # ---- layers -----------------------------------------------------------
    csv_layer_counts, csv_layer_variants = layer_block(
        [r["layer"] for r in csv_rows]
    )
    secs_layer_counts, secs_layer_variants = layer_block(
        [row[2] for row in base["secs"]]
    )
    layer_keys = {
        "canonical": list(CANONICAL_LAYERS),
        "csv": counts_dict(csv_layer_counts),
        "secs": counts_dict(secs_layer_counts),
        "variants": {
            "csv": csv_layer_variants,
            "secs": secs_layer_variants,
        },
        "unknown": sorted(
            (set(csv_layer_counts) | set(secs_layer_counts))
            - set(CANONICAL_LAYERS)
        ),
        "counts_match": csv_layer_counts == secs_layer_counts,
    }

    # ---- normalization changes -------------------------------------------
    norm_changes = {
        src: normalize_changes(raw) for src, raw in source_raw.items()
    }
    norm_changes["kml"] = normalize_changes(kml["raw_by_norm"])

    # ---- findings ---------------------------------------------------------
    findings: list[dict] = []

    if csv_without_geometry_detail:
        add_finding(
            findings,
            "medium",
            "CSV_ROADS_WITHOUT_GEOMETRY",
            "CSV roads without BASE.roads geometry",
            "; ".join(
                f"{item['road']} ({item['csv_rows']} rows: "
                + ", ".join(f"{k}={v}" for k, v in item["layers"].items())
                + ")"
                for item in csv_without_geometry_detail
            ),
            "Keep them as table-only rows (already flagged) or add geometry to "
            "BASE.roads; do not silently drop their receptions.",
        )

    # KML "LINK n" labels that disagree with the geometry link number.
    link_mismatches = []
    for kid in diff["kml_only_vs_all"]:
        if not has_link_suffix(kid):
            continue
        kbase = road_base(kid)
        geom_same_base = sorted(
            gid
            for gid in geom_set
            if road_base(gid) == kbase and has_link_suffix(gid)
        )
        if geom_same_base:
            link_mismatches.append({"kml_id": kid, "geometry_ids": geom_same_base})
    if link_mismatches:
        add_finding(
            findings,
            "medium",
            "KML_LINK_NUMBER_MISMATCH",
            "KML link-number mismatch against geometry",
            "; ".join(
                f"{m['kml_id']} vs {', '.join(m['geometry_ids'])}"
                for m in link_mismatches
            ),
            "Confirm which link is correct and align the KML label or the "
            "BASE.roads key so name-based matching cannot pick the wrong part.",
        )

    # KML base label where geometry splits the same road into LINK parts.
    base_label_mismatches = []
    for kid in diff["kml_only_vs_all"]:
        if has_link_suffix(kid):
            continue
        links = sorted(
            gid
            for gid in geom_set
            if road_base(gid) == kid and has_link_suffix(gid)
        )
        if links:
            base_label_mismatches.append({"kml_id": kid, "geometry_ids": links})
    if base_label_mismatches:
        add_finding(
            findings,
            "low",
            "KML_BASE_LABEL_VS_LINK_GEOMETRY",
            "KML base label where geometry is split into links",
            "; ".join(
                f"{m['kml_id']} vs {', '.join(m['geometry_ids'])}"
                for m in base_label_mismatches
            ),
            "Treat the KML base label as a drawing annotation, or map it to the "
            "correct SR6 LINK n in import/export code.",
        )

    # Case-only oddities (e.g. alignment description "mr3").
    case_only = []
    for nid, raws in norm_changes["kml"].items():
        for raw in raws:
            if raw != nid and clean(raw).upper() == nid:
                case_only.append({"raw": raw, "normalized": nid})
    if case_only:
        add_finding(
            findings,
            "low",
            "KML_CASE_INCONSISTENCY",
            "KML road ID case inconsistency",
            "; ".join(f"{c['raw']} -> {c['normalized']}" for c in case_only),
            "The audit normalizes case, but fix the source alignment name so "
            "all consumers see the same uppercase ID.",
        )

    if diff["geometry_only_vs_csv"]:
        add_finding(
            findings,
            "info",
            "GEOMETRY_ONLY",
            "Geometry IDs with no reception rows",
            ", ".join(diff["geometry_only_vs_csv"]),
            "Expected for un-started roads; keep them visible on the map and "
            "show zero coverage rather than hiding them.",
        )

    if kml["unparsed_alignments"]:
        add_finding(
            findings,
            "medium",
            "KML_UNPARSED_ALIGNMENTS",
            "Alignment placemarks without a readable Name row",
            f"{kml['unparsed_alignments']} of {kml['alignment_placemarks']} "
            "AECC_ALIGNMENT placemarks had no 'Name</td><td>…' value in the "
            "description and were skipped.",
            "Check the KML description template; export the Name row as plain "
            "text or extend the parser regex before relying on alignment IDs.",
        )

    if company_aliases:
        add_finding(
            findings,
            "info",
            "COMPANY_ALIASES",
            "Company alias rows",
            "; ".join(
                f"{c['alias']} -> {c['canonical']} "
                f"({', '.join(c['sources'])})"
                for c in company_aliases
            ),
            "Keep the alias map in one place (core.js COMPANY_ALIASES) and apply "
            "it before matching company names in UI, charts and KMZ export.",
        )

    if layer_keys["unknown"] or any(layer_keys["variants"].values()):
        add_finding(
            findings,
            "medium",
            "LAYER_KEY_VARIANTS",
            "Unknown or non-canonical layer keys",
            "unknown="
            + (", ".join(layer_keys["unknown"]) or "none")
            + "; variants="
            + json.dumps(layer_keys["variants"], ensure_ascii=False),
            "Normalize layers to form/g1/g2 at load time and reject unknown keys.",
        )
    else:
        add_finding(
            findings,
            "info",
            "LAYER_KEYS_OK",
            "Layer keys are canonical",
            "form={form}, g1={g1}, g2={g2}; CSV and BASE.secs counts match.".format(
                **layer_keys["secs"]
            ),
            "No action needed; keep the form/g1/g2 contract.",
        )

    add_finding(
        findings,
        "info",
        "KML_PARTIAL",
        "The KML is a partial Civil 3D export",
        f"{kml['alignment_placemarks']} alignment placemarks, "
        f"{len(kml_set)} distinct normalized road IDs, "
        f"covering {len(diff['kml_covered_geometry_ids'])} of "
        f"{len(geom_set)} geometry IDs; {len(diff['geometry_missing_from_kml'])} "
        "geometry IDs are not in the KML.",
        "Do not treat the KML as the source of truth for the full network; use "
        "it for alignment spot-checks only.",
    )

    audit = {
        "generated_utc": _dt.datetime.now(_dt.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        ),
        "root": str(root),
        "inputs": {
            "geometry": str(data_js.relative_to(root)) + " (window.BASE.roads)",
            "secs": str(data_js.relative_to(root)) + " (window.BASE.secs)",
            "csv": str(csv_path.relative_to(root)),
            "kml": str(kml_path.relative_to(root)),
        },
        "normalization": {
            "rules": [
                "NFKC + trim + collapse whitespace",
                "uppercase (case-insensitive comparison)",
                "M.R(n) / S.R(n) -> MRn / SRn",
                "LINK n spacing normalized to 'LINK n'",
            ],
        },
        "counts": {
            **{src: len(source_sets[src]) for src in SOURCE_ORDER},
            "union": len(union),
        },
        "road_ids": {
            src: sorted(source_sets[src]) for src in SOURCE_ORDER
        },
        "only_in_one_source": only_one,
        "present_in": {
            "all_four": sorted(rid for rid, p in presence.items() if len(p) == 4),
            "two_or_more": sorted(rid for rid, p in presence.items() if len(p) >= 2),
        },
        "diff": diff,
        "csv_roads_without_geometry": csv_without_geometry_detail,
        "company_aliases": company_aliases,
        "companies": {
            "canonical": canonical_companies,
            "csv": counts_dict(csv_company_counts),
            "secs": counts_dict(secs_company_counts),
            "comps_rows": comp_names,
        },
        "layer_keys": layer_keys,
        "normalization_changes": norm_changes,
        "kml": {
            "folders": kml["folders"],
            "placemarks": kml["placemarks"],
            "alignment_placemarks": kml["alignment_placemarks"],
            "unparsed_alignments": kml["unparsed_alignments"],
            "alignment_roads": kml["by_role"]["alignment"],
            "label_roads": kml["by_role"]["label"],
            "folder_roads": kml["by_role"]["folder"],
            "union": sorted(kml_set),
        },
        "findings": findings,
    }
    return audit


# --------------------------------------------------------------------------- #
# report
# --------------------------------------------------------------------------- #
def print_report(audit: dict) -> None:
    print("=== Minya Roads — Road ID / Naming Audit ===")
    print(f"Generated (UTC): {audit['generated_utc']}")
    print(f"Root: {audit['root']}")
    print("\nInputs and normalized ID counts:")
    for src in SOURCE_ORDER:
        print(f"  {src:<8} {audit['inputs'][src]:<52} {audit['counts'][src]:>3}")
    print(f"  {'union':<8} {'':<52} {audit['counts']['union']:>3}")

    print("\nNormalization: " + "; ".join(audit["normalization"]["rules"]))

    kml_changes = audit["normalization_changes"]["kml"]
    print(f"\nKML names normalized ({len(kml_changes)} canonical IDs):")
    if kml_changes:
        for nid, raws in kml_changes.items():
            print(f"  {', '.join(raws):<28} -> {nid}")
    else:
        print("  none")

    print("\nIDs present in only one source:")
    for src in SOURCE_ORDER:
        ids = audit["only_in_one_source"][src]
        text = ", ".join(ids) if ids else "none"
        print(f"  {src:<8} ({len(ids)}): {text}")

    print("\nCSV roads without BASE.roads geometry:")
    if audit["csv_roads_without_geometry"]:
        for item in audit["csv_roads_without_geometry"]:
            layers = ", ".join(
                f"{k}={v}" for k, v in item["layers"].items()
            )
            print(f"  {item['road']:<14} rows={item['csv_rows']:<2} layers={layers}")
    else:
        print("  none")

    print("\nCompany aliases:")
    if audit["company_aliases"]:
        for item in audit["company_aliases"]:
            print(
                f"  {item['alias']} -> {item['canonical']} "
                f"[{', '.join(item['sources'])}]"
            )
    else:
        print("  none")

    lk = audit["layer_keys"]
    print("\nLayer keys (canonical: " + ", ".join(lk["canonical"]) + "):")
    print("  csv     : " + ", ".join(f"{k}={v}" for k, v in lk["csv"].items()))
    print("  secs    : " + ", ".join(f"{k}={v}" for k, v in lk["secs"].items()))
    print("  variants: " + (json.dumps(lk["variants"], ensure_ascii=False)
                            if any(lk["variants"].values()) else "none"))
    print("  unknown : " + (", ".join(lk["unknown"]) if lk["unknown"] else "none"))
    print(f"  counts_match: {lk['counts_match']}")

    print("\nFindings (severity):")
    for finding in audit["findings"]:
        print(f"  [{finding['severity'].upper()}] {finding['title']}")
        print(f"      {finding['detail']}")
        print(f"      fix: {finding['recommended_fix']}")

    print("\n--- JSON ---")
    print(json.dumps(audit, ensure_ascii=False, indent=2))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Audit road IDs, company aliases and layer keys (read-only)."
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="project root (default: parent of this script's directory)",
    )
    parser.add_argument(
        "--json-only",
        action="store_true",
        help="print only the JSON document",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="exit 1 when a high/medium finding is present",
    )
    args = parser.parse_args(argv)

    audit = build_audit(args.root.resolve())
    if args.json_only:
        print(json.dumps(audit, ensure_ascii=False, indent=2))
    else:
        print_report(audit)

    if args.strict and any(
        f["severity"] in ("high", "medium") for f in audit["findings"]
    ):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
