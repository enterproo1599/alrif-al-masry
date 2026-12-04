#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
check_assets.py - offline integrity check for the Minya Roads APK.

Only the Python standard library is used.  The script inspects the packaged
assets inside build/MinyaRoads.apk (it does not need the app sources):

  * every required HTML/CSS/JS/font/PDF/CSV/KML/PY source and KMZ icon exists
  * each required asset has a plausible, non-truncated size
  * every packaged PNG starts with the PNG signature
  * data.js still contains the 778 baseline sections (and sections.csv agrees)
  * local <script src> and <link href> references in index.html resolve to a
    file that is actually inside the APK
  * no private keys, keystores or high-confidence plaintext credentials leaked
    into the package

Output is one PASS/FAIL line per check.  Exit code is 1 if any real check fails.

Usage:
    python3 tools/check_assets.py [path/to/MinyaRoads.apk]
"""

from __future__ import annotations

import csv
import io
import json
import posixpath
import re
import sys
import urllib.parse
import zipfile
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_APK = ROOT / "build" / "MinyaRoads.apk"

INDEX_HTML = "assets/index.html"
DATA_JS = "assets/js/data.js"
SECTIONS_CSV = "assets/sources/sections.csv"
EXPECTED_SECTIONS = 778

# (asset path, minimum bytes, maximum bytes)
REQUIRED_ASSETS = (
    (INDEX_HTML, 2_000, 500_000),
    ("assets/css/app.css", 5_000, 2_000_000),
    ("assets/js/app.js", 20_000, 2_000_000),
    ("assets/js/core.js", 5_000, 1_000_000),
    (DATA_JS, 20_000, 5_000_000),
    ("assets/fonts/ArefRuqaa-Bold.ttf", 20_000, 5_000_000),
    ("assets/fonts/ArefRuqaa-Regular.ttf", 20_000, 5_000_000),
    ("assets/fonts/Cairo.ttf", 20_000, 5_000_000),
    ("assets/sources/main.pdf", 20_000, 20_000_000),
    ("assets/sources/center.pdf", 20_000, 20_000_000),
    ("assets/sources/basins.pdf", 20_000, 20_000_000),
    (SECTIONS_CSV, 1_000, 5_000_000),
    ("assets/sources/all_roads.kml", 1_000_000, 50_000_000),
    ("assets/sources/build_kmz.py", 2_000, 1_000_000),
    ("assets/sources/original.html", 5_000, 5_000_000),
    ("assets/kmz_icons/st_major.png", 200, 1_000_000),
    ("assets/kmz_icons/test_fail.png", 200, 1_000_000),
    ("assets/kmz_icons/test_pass.png", 200, 1_000_000),
    ("assets/kmz_icons/test_pending.png", 200, 1_000_000),
)

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"

TEXT_SUFFIXES = {
    ".html", ".htm", ".css", ".js", ".json", ".csv", ".kml", ".py",
    ".txt", ".xml", ".md", ".properties", ".ini", ".cfg", ".conf",
    ".yaml", ".yml", ".svg",
}

KEY_FILE_SUFFIXES = (
    ".keystore", ".jks", ".p12", ".pfx", ".pem", ".key", ".ppk",
)

# PEM/PuTTY private-key containers.  A certificate (.RSA/.DSA) is not a key.
PRIVATE_KEY_PATTERNS = (
    ("PEM private key", re.compile(rb"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----")),
    ("PuTTY private key", re.compile(rb"PuTTY-User-Key-File-[0-9]+:")),
)

# Well-known credential formats; deliberately high-confidence to avoid flagging
# ordinary UI strings or sample data.
TOKEN_PATTERNS = (
    ("AWS access key", re.compile(r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("Google API key", re.compile(r"\bAIza[0-9A-Za-z_-]{35}\b")),
    ("GitHub token", re.compile(
        r"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b")),
    ("Slack token", re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b")),
    ("Stripe secret key", re.compile(r"\bsk_(?:live|test)_[A-Za-z0-9]{10,}\b")),
    ("OpenAI key", re.compile(r"\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}\b")),
)

CREDENTIAL_ASSIGNMENT = re.compile(
    r"""(?ix)
    \b(password|passwd|pwd|secret|api[_-]?key|apikey|access[_-]?key|
       auth[_-]?token|access[_-]?token)\b
    \s*[:=]\s*
    ["']([^"'\r\n]{8,})["']
    """
)

PLACEHOLDER_VALUES = re.compile(
    r"""(?ix)
    ^(?:
        x+|0+|\.+|\*+|change(?:me)?|example|sample|placeholder|dummy|
        your[_-]?(?:key|token|secret|password)?|redacted|none|null|
        <[^>]*>|\$\{[^}]*\}|%[A-Za-z_]+%
    )$
    """
)


class Checker:
    def __init__(self) -> None:
        self.passed = 0
        self.failed = 0

    def ok(self, message: str) -> None:
        self.passed += 1
        print("PASS  " + message)

    def fail(self, message: str) -> None:
        self.failed += 1
        print("FAIL  " + message)

    def summary(self) -> int:
        if self.failed:
            print("\nRESULT: FAIL (%d passed, %d failed)" % (self.passed, self.failed))
            return 1
        print("\nRESULT: PASS (%d checks passed)" % self.passed)
        return 0


class HtmlRefParser(HTMLParser):
    """Collect <script src> and <link href> references."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.refs = []

    def handle_starttag(self, tag, attrs):
        tag = tag.lower()
        if tag not in ("script", "link"):
            return
        attr_name = "src" if tag == "script" else "href"
        for name, value in attrs:
            if name.lower() == attr_name and value:
                self.refs.append((tag, value.strip()))


def read_base_sections(blob: bytes) -> int:
    """Return len(window.BASE.secs) from the generated data.js."""
    text = blob.decode("utf-8-sig")
    match = re.search(r"window\.BASE\s*=\s*", text)
    if not match:
        raise ValueError("window.BASE assignment not found")
    base, _ = json.JSONDecoder().raw_decode(text[match.end():].lstrip())
    secs = base.get("secs") if isinstance(base, dict) else None
    if not isinstance(secs, list):
        raise ValueError("window.BASE.secs is not a list")
    return len(secs)


def resolve_html_ref(ref: str) -> str | None:
    """Map a local HTML reference to its packaged path, or None if external."""
    if ref.startswith("#"):
        return None
    parsed = urllib.parse.urlsplit(ref)
    if parsed.scheme or ref.startswith("//"):
        return None
    path = urllib.parse.unquote(parsed.path)
    if not path:
        return None
    if path.startswith("/"):
        return posixpath.normpath("assets/" + path.lstrip("/"))
    return posixpath.normpath(posixpath.join(posixpath.dirname(INDEX_HTML), path))


def is_external_ref(ref: str) -> bool:
    parsed = urllib.parse.urlsplit(ref)
    return bool(parsed.scheme) or ref.startswith("//")


def scan_secrets(zf, names, checks: Checker) -> None:
    key_files = [name for name in names if name.lower().endswith(KEY_FILE_SUFFIXES)]
    if key_files:
        for name in key_files:
            checks.fail("private key/keystore file packaged: " + name)
    else:
        checks.ok("no keystore or private-key files packaged")

    findings = []
    for name in names:
        try:
            blob = zf.read(name)
        except Exception as exc:  # CRC/encryption errors are reported elsewhere
            checks.fail("could not read %s while scanning for secrets: %s" % (name, exc))
            continue

        for label, pattern in PRIVATE_KEY_PATTERNS:
            if pattern.search(blob):
                findings.append((name, label))

        suffix = Path(name).suffix.lower()
        if suffix not in TEXT_SUFFIXES:
            continue
        text = blob.decode("utf-8", errors="replace")

        for label, pattern in TOKEN_PATTERNS:
            if pattern.search(text):
                findings.append((name, label))

        for match in CREDENTIAL_ASSIGNMENT.finditer(text):
            value = match.group(2).strip()
            if not PLACEHOLDER_VALUES.match(value):
                findings.append((name, "plaintext %s assignment" % match.group(1)))

    if findings:
        for name, label in findings[:20]:
            checks.fail("possible %s in %s" % (label, name))
        if len(findings) > 20:
            checks.fail("%d additional secret-like findings" % (len(findings) - 20))
    else:
        checks.ok("no private keys or high-confidence plaintext credentials found")


def main(argv) -> int:
    if len(argv) > 2 or (len(argv) == 2 and argv[1] in ("-h", "--help")):
        print(__doc__.strip())
        return 0 if len(argv) == 2 else 2

    apk = Path(argv[1]) if len(argv) == 2 else DEFAULT_APK
    checks = Checker()

    print("Minya Roads APK asset check")
    print("APK: %s" % apk)

    if not apk.is_file():
        checks.fail("APK not found: %s" % apk)
        return checks.summary()

    size = apk.stat().st_size
    print("Size: %s bytes" % format(size, ","))
    if 1_000_000 <= size <= 100_000_000:
        checks.ok("APK size is plausible (%s bytes)" % format(size, ","))
    else:
        checks.fail("APK size is implausible (%s bytes)" % format(size, ","))

    try:
        zf = zipfile.ZipFile(apk)
    except (zipfile.BadZipFile, OSError) as exc:
        checks.fail("APK is not a readable ZIP archive: %s" % exc)
        return checks.summary()

    with zf:
        bad_entry = zf.testzip()
        if bad_entry is None:
            checks.ok("ZIP archive and entry CRCs are valid")
        else:
            checks.fail("corrupt ZIP entry: %s" % bad_entry)

        infos = {info.filename: info for info in zf.infolist()}
        names = set(infos)
        if len(names) == len(zf.infolist()):
            checks.ok("no duplicate ZIP entry names (%d entries)" % len(names))
        else:
            checks.fail("duplicate ZIP entry names found")

        # Required assets and their sizes.
        for name, minimum, maximum in REQUIRED_ASSETS:
            if name not in names:
                checks.fail("required asset missing: %s" % name)
                continue
            asset_size = infos[name].file_size
            if minimum <= asset_size <= maximum:
                checks.ok(
                    "required asset present with plausible size: %s (%s bytes)"
                    % (name, format(asset_size, ","))
                )
            else:
                checks.fail(
                    "implausible size for %s: %s bytes (expected %s-%s)"
                    % (
                        name,
                        format(asset_size, ","),
                        format(minimum, ","),
                        format(maximum, ","),
                    )
                )

        # PNG signatures, including expected KMZ icons and launcher art.
        png_names = sorted(name for name in names if name.lower().endswith(".png"))
        if not png_names:
            checks.fail("no PNG files found in the APK")
        for name in png_names:
            try:
                header = zf.read(name)[:len(PNG_SIGNATURE)]
            except Exception as exc:
                checks.fail("could not read PNG %s: %s" % (name, exc))
                continue
            if header == PNG_SIGNATURE:
                checks.ok("valid PNG signature: %s" % name)
            else:
                checks.fail("invalid PNG signature: %s" % name)

        # data.js baseline section count.
        if DATA_JS in names:
            try:
                count = read_base_sections(zf.read(DATA_JS))
            except (KeyError, ValueError, UnicodeDecodeError, json.JSONDecodeError) as exc:
                checks.fail("could not count data.js sections: %s" % exc)
            else:
                if count == EXPECTED_SECTIONS:
                    checks.ok("data.js contains %d sections" % count)
                else:
                    checks.fail(
                        "data.js contains %d sections (expected %d)"
                        % (count, EXPECTED_SECTIONS)
                    )

        # Cross-check the CSV baseline when it is present.
        if SECTIONS_CSV in names:
            try:
                text = zf.read(SECTIONS_CSV).decode("utf-8-sig")
                rows = list(csv.reader(io.StringIO(text)))
                nonempty = [row for row in rows if any(cell.strip() for cell in row)]
                csv_count = max(0, len(nonempty) - 1)  # minus the header row
            except (UnicodeDecodeError, csv.Error) as exc:
                checks.fail("could not read sections.csv: %s" % exc)
            else:
                if csv_count == EXPECTED_SECTIONS:
                    checks.ok("sections.csv contains %d data rows" % csv_count)
                else:
                    checks.fail(
                        "sections.csv contains %d data rows (expected %d)"
                        % (csv_count, EXPECTED_SECTIONS)
                    )

        # Local HTML script/link references.
        if INDEX_HTML in names:
            try:
                html_text = zf.read(INDEX_HTML).decode("utf-8")
                parser = HtmlRefParser()
                parser.feed(html_text)
                parser.close()
            except (UnicodeDecodeError, KeyError) as exc:
                checks.fail("could not parse index.html references: %s" % exc)
            else:
                local_refs = [(tag, ref) for tag, ref in parser.refs
                              if not is_external_ref(ref)]
                if not parser.refs:
                    checks.fail("index.html has no script/link references")
                for tag, ref in parser.refs:
                    if ref.lower().startswith(("data:", "mailto:", "tel:")):
                        checks.ok("index.html %s uses offline-safe inline reference (%s:...)" % (tag, ref.split(":", 1)[0]))
                        continue
                    if is_external_ref(ref):
                        checks.fail(
                            "index.html %s reference is not inside the APK: %s"
                            % (tag, ref)
                        )
                        continue
                    target = resolve_html_ref(ref)
                    if target is None:
                        continue  # fragment-only reference
                    if target in names:
                        checks.ok(
                            "index.html %s reference resolves: %s -> %s"
                            % (tag, ref, target)
                        )
                    else:
                        checks.fail(
                            "index.html %s reference missing from APK: %s -> %s"
                            % (tag, ref, target)
                        )
                if not local_refs and parser.refs:
                    checks.fail("index.html has no local script/link references")

        # Private keys and plaintext secrets anywhere in the package.
        scan_secrets(zf, names, checks)

    return checks.summary()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
