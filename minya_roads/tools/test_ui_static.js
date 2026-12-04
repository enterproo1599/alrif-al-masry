#!/usr/bin/env node
/*
 * test_ui_static.js — static UI/bridge consistency check (Node, no dependencies).
 *
 * Verifies, without a browser or Android device:
 *   1. every $('#id') / $$('#id ...') base id is created by index.html or an
 *      app.js template string;
 *   2. every data-act="name" has a matching A('name') registration;
 *   3. every bridge('name') / AND.name reference is exposed by
 *      NativeBridge.java (@JavascriptInterface) or is a documented fallback;
 *   4. script/css/font assets referenced from index.html and app.css exist.
 *
 * Browser-only id allowlist: BROWSER_ONLY_IDS below. Add an id only when a
 * browser/platform API creates it and neither index.html nor app.js does.
 *
 * Bridge fallbacks: BRIDGE_FALLBACKS below. app.js intentionally falls back to
 * localStorage/Blob/FileReader/WebCrypto/navigator.share when the native bridge
 * is absent. The legacy autoSync alias is used only when AND.syncKmz is missing.
 *
 * Usage: node tools/test_ui_static.js
 */
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.dirname(__dirname);
const HTML_PATH = path.join(ROOT, 'app/assets/index.html');
const APP_PATH = path.join(ROOT, 'app/assets/js/app.js');
const BRIDGE_PATH = path.join(ROOT, 'app/src/com/minya/roads/NativeBridge.java');

/* Intentionally browser/platform-provided ids (none today). */
const BROWSER_ONLY_IDS = new Set([
  // 'exampleInjectedByBrowser',
]);

/* Legacy names accepted by app.js but not exposed by the current Java bridge. */
const BRIDGE_FALLBACKS = new Map([
  ['autoSync', 'legacy alias for syncKmz (used only when AND.syncKmz is absent)'],
]);

let checks = 0;
let failures = 0;

function group(name, ok, detail) {
  checks++;
  if (!ok) failures++;
  console.log((ok ? 'PASS' : 'FAIL') + '  ' + name + (detail ? ' — ' + detail : ''));
}

function info(message) {
  console.log('INFO  ' + message);
}

function read(file) {
  if (!fs.existsSync(file)) throw new Error('missing file: ' + path.relative(ROOT, file));
  return fs.readFileSync(file, 'utf8');
}

function all(re, text) {
  const out = [];
  let match;
  re.lastIndex = 0;
  while ((match = re.exec(text)) !== null) out.push(match);
  return out;
}

function newSet(values) {
  return new Set(values);
}

function fmtMissing(items) {
  return items.length ? '; missing: ' + items.join(', ') : '';
}

let html, app, java;
try {
  html = read(HTML_PATH);
  app = read(APP_PATH);
  java = read(BRIDGE_PATH);
} catch (error) {
  group('static test setup', false, error.message);
  console.log('\nFAIL  0/' + checks + ' checks, ' + failures + ' failure');
  process.exit(1);
}

/* ------------------------------------------------------------------ ids */

const definedIds = new Set();
for (const match of all(/\bid\s*=\s*(["'])([A-Za-z][\w:.-]*)\1/g, html)) definedIds.add(match[2]);
for (const match of all(/\bid\s*=\s*(["'])([A-Za-z][\w:.-]*)\1/g, app)) definedIds.add(match[2]);

const idRefs = new Set();
for (const match of all(/\$\$?\(\s*(['"`])#([^'"`\s]+)\1/g, app)) {
  const base = match[2].split(/[\s>+~.:#\[]/)[0];
  if (base && /^[A-Za-z]/.test(base)) idRefs.add(base);
}

const missingIds = [...idRefs]
  .filter(id => !definedIds.has(id) && !BROWSER_ONLY_IDS.has(id))
  .sort();
group(
  'DOM ids',
  missingIds.length === 0,
  (idRefs.size - missingIds.length) + '/' + idRefs.size + ' refs resolved' + fmtMissing(missingIds)
);

/* -------------------------------------------------------------- actions */

const actionNames = new Set(
  all(/\bA\(\s*(['"])([^'"]+)\1/g, app).map(match => match[2])
);

const dataActs = new Set();
for (const text of [html, app]) {
  for (const match of all(/\bdata-act\s*=\s*(["'])([^"'<>]+)\1/g, text)) {
    if (/^[A-Za-z][\w:-]*$/.test(match[2])) dataActs.add(match[2]);
  }
}

const missingActs = [...dataActs].filter(name => !actionNames.has(name)).sort();
group(
  'data-act handlers',
  missingActs.length === 0,
  (dataActs.size - missingActs.length) + '/' + dataActs.size + ' acts handled' + fmtMissing(missingActs)
);

/* --------------------------------------------------------------- bridge */

const javaBridgeMethods = new Set(
  all(
    /@JavascriptInterface\s+(?:@[\w.]+(?:\([^)]*\))?\s+)*public\s+(?:static\s+)?(?:final\s+)?[\w<>\[\].?]+\s+(\w+)\s*\(/g,
    java
  ).map(match => match[1])
);

const bridgeNames = new Set(
  all(/\bbridge\(\s*(['"])([A-Za-z_$][\w$]*)\1/g, app).map(match => match[2])
);

const andNames = new Set(
  all(/\bAND\.([A-Za-z_$][\w$]*)/g, app).map(match => match[1])
);

function unresolved(names) {
  return [...names]
    .filter(name => !javaBridgeMethods.has(name) && !BRIDGE_FALLBACKS.has(name))
    .sort();
}

const missingBridge = unresolved(bridgeNames);
const missingAnd = unresolved(andNames);
const usedFallbacks = [...new Set([...bridgeNames, ...andNames])]
  .filter(name => !javaBridgeMethods.has(name) && BRIDGE_FALLBACKS.has(name))
  .sort();
const fallbackText = usedFallbacks.length
  ? '; fallback ' + usedFallbacks.map(name => name + ' → ' + BRIDGE_FALLBACKS.get(name)).join(', ')
  : '';

group(
  'bridge() names',
  missingBridge.length === 0,
  bridgeNames.size + ' called; ' + javaBridgeMethods.size + ' Java bridge methods' +
    fallbackText + fmtMissing(missingBridge)
);

group(
  'AND.* names',
  missingAnd.length === 0,
  andNames.size + ' referenced; ' + javaBridgeMethods.size + ' Java bridge methods' +
    fallbackText + fmtMissing(missingAnd)
);

const unusedBridge = [...javaBridgeMethods]
  .filter(name => !bridgeNames.has(name) && !andNames.has(name))
  .sort();
if (unusedBridge.length) info('NativeBridge methods not called from app.js: ' + unusedBridge.join(', '));

/* --------------------------------------------------------------- assets */

function localRef(ref) {
  const trimmed = String(ref || '').trim();
  if (!trimmed) return '';
  if (/^(?:https?:)?\/\//i.test(trimmed)) return '';
  if (/^(?:data:|#|mailto:|tel:|javascript:)/i.test(trimmed)) return '';
  return trimmed.split(/[?#]/)[0];
}

const assetRefs = [];
for (const match of all(/<(?:script|link)\b[^>]*?\b(?:src|href)\s*=\s*(["'])([^"']+)\1/gi, html)) {
  const ref = localRef(match[2]);
  if (ref) assetRefs.push({ ref, file: path.resolve(path.dirname(HTML_PATH), ref) });
}

const missingAssets = assetRefs.filter(item => !fs.existsSync(item.file));
group(
  'script/css refs',
  assetRefs.length > 0 && missingAssets.length === 0,
  (assetRefs.length - missingAssets.length) + '/' + assetRefs.length + ' exist' +
    (assetRefs.length ? '' : ' (none found)') +
    fmtMissing(missingAssets.map(item => item.ref))
);

const cssFiles = assetRefs
  .filter(item => item.ref.toLowerCase().endsWith('.css') && fs.existsSync(item.file));

const fontRefs = [];
for (const cssFile of cssFiles) {
  const css = fs.readFileSync(cssFile.file, 'utf8');
  for (const match of all(/url\(\s*(['"]?)([^)'"]+)\1\s*\)/gi, css)) {
    const ref = localRef(match[2]);
    if (ref) fontRefs.push({ ref, file: path.resolve(path.dirname(cssFile.file), ref) });
  }
}

const missingFonts = fontRefs.filter(item => !fs.existsSync(item.file));
group(
  'font refs',
  fontRefs.length > 0 && missingFonts.length === 0,
  (fontRefs.length - missingFonts.length) + '/' + fontRefs.length + ' exist' +
    (fontRefs.length ? '' : ' (none found)') +
    fmtMissing(missingFonts.map(item => item.ref))
);

/* -------------------------------------------------------------- summary */

console.log('');
console.log(
  (failures ? 'FAIL' : 'PASS') + '  ' +
  (checks - failures) + '/' + checks + ' checks, ' +
  failures + ' failure' + (failures === 1 ? '' : 's')
);
process.exit(failures ? 1 : 0);
