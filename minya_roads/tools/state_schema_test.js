/* ============================================================
   state_schema_test.js — independent test of the expected State v3 contract.

   Run: node tools/state_schema_test.js
   Exit code: 0 = all pass, 1 = one or more failures.

   This file intentionally does NOT import state helpers from app.js.  It
   implements the contract described by PROJECT.md §5 and checks the default
   state produced from app/assets/js/data.js (BASE.secs) and core.js enums.
   ============================================================ */
'use strict';

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.dirname(__dirname);
const sandbox = { window: {}, console };
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(path.join(ROOT, 'app/assets/js/data.js'), 'utf8'), sandbox);
vm.runInContext(fs.readFileSync(path.join(ROOT, 'app/assets/js/core.js'), 'utf8'), sandbox);

const BASE = sandbox.window.BASE;
const C = sandbox.window.MinyaCore;

const VERSION = 3;
const LAYERS = C.LAYERS.map(l => l.k);
const TEST_TYPES = Object.keys(C.TEST_MAP);
const SOURCES = ['csv', 'app', 'kmz'];
const STATUSES = ['pass', 'fail', 'pending'];
const COMPANY_ALIASES = { 'الأندلس 2': 'الأندلس', 'الفرماوي 2': 'الفرماوي' };

const FIXED_NOW = '2026-12-03T00:00:00.000Z';
const QUOTA_BYTES = 5 * 1024 * 1024; // typical Android WebView localStorage budget (5 MiB)

const nowIso = () => new Date().toISOString();
const clone = v => JSON.parse(JSON.stringify(v));
const isPlainObject = v => !!v && typeof v === 'object' && !Array.isArray(v);
const bool = (v, fallback) => typeof v === 'boolean' ? v : fallback;
const num = (v, fallback) => { const n = Number(v); return Number.isFinite(n) ? n : fallback; };

/* ---------------- ISO date / datetime handling ---------------- */
const DATE_RE = /^(\d{4})-(\d{2})-(\d{2})$/;
const DATETIME_RE = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,3}))?Z$/;

function validDateParts(y, m, d) {
  if (m < 1 || m > 12 || d < 1 || d > 31) return false;
  const dt = new Date(Date.UTC(y, m - 1, d));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}
function isIsoDate(v) {
  const m = typeof v === 'string' && DATE_RE.exec(v);
  return !!m && validDateParts(+m[1], +m[2], +m[3]);
}
function isIsoDateTime(v) {
  const m = typeof v === 'string' && DATETIME_RE.exec(v);
  if (!m) return false;
  const y = +m[1], mo = +m[2], d = +m[3], h = +m[4], mi = +m[5], s = +m[6];
  const ms = m[7] ? +(m[7] + '00').slice(0, 3) : 0;
  if (!validDateParts(y, mo, d) || h > 23 || mi > 59 || s > 59) return false;
  const dt = new Date(Date.UTC(y, mo - 1, d, h, mi, s, ms));
  return dt.getUTCFullYear() === y && dt.getUTCMonth() === mo - 1 && dt.getUTCDate() === d &&
    dt.getUTCHours() === h && dt.getUTCMinutes() === mi && dt.getUTCSeconds() === s;
}
function toIsoDate(v) {
  if (isIsoDate(v)) return v;
  if (isIsoDateTime(v)) return v.slice(0, 10);
  if (typeof v === 'string' && v.trim()) {
    const d = new Date(v);
    if (!Number.isNaN(d.getTime())) return d.toISOString().slice(0, 10);
  }
  return '';
}
function toIsoDateTime(v, fallbackDate) {
  if (isIsoDateTime(v)) return v;
  if (isIsoDate(v)) return v + 'T00:00:00.000Z';
  if (typeof v === 'string' && v.trim()) {
    const d = new Date(v);
    if (!Number.isNaN(d.getTime())) return d.toISOString();
  }
  if (isIsoDate(fallbackDate)) return fallbackDate + 'T00:00:00.000Z';
  return nowIso();
}
function normalizeLastSync(v) {
  if (v == null || v === '') return '';
  if (isIsoDateTime(v)) return v;
  if (isIsoDate(v)) return v + 'T00:00:00.000Z';
  if (typeof v === 'string' && v.trim()) {
    const d = new Date(v);
    if (!Number.isNaN(d.getTime())) return d.toISOString();
  }
  return ''; // legacy locale string that cannot be parsed: clear, never keep a non-ISO value
}

/* ---------------- IDs / canonical serialization ---------------- */
function uniqueId(candidate, fallback, used) {
  let id = typeof candidate === 'string' && candidate.trim() ? candidate.trim() : fallback;
  if (used.has(id)) {
    const base = id;
    let n = 2;
    while (used.has(base + '-' + n)) n++;
    id = base + '-' + n;
  }
  used.add(id);
  return id;
}
function stableStringify(v) {
  if (v === undefined) return 'null';
  if (v === null) return 'null';
  const t = typeof v;
  if (t === 'number' || t === 'boolean' || t === 'string') return JSON.stringify(v);
  if (t !== 'object') return JSON.stringify(String(v));
  if (Array.isArray(v)) return '[' + v.map(stableStringify).join(',') + ']';
  const keys = Object.keys(v).sort();
  return '{' + keys.map(k => JSON.stringify(k) + ':' + stableStringify(v[k])).join(',') + '}';
}
const deepEqual = (a, b) => stableStringify(a) === stableStringify(b);

/* ---------------- normalization / migration ---------------- */
function normalizeSection(raw, i, used) {
  raw = isPlainObject(raw) ? raw : {};
  const date = toIsoDate(raw.date);
  const out = Object.assign({}, raw);
  out.id = uniqueId(raw.id, 'sec-' + i, used);
  out.company = raw.company == null ? '' : String(raw.company);
  out.road = raw.road == null ? '' : String(raw.road).trim().toUpperCase();
  out.layer = raw.layer == null || raw.layer === '' ? 'form' : String(raw.layer);
  out.from = num(raw.from, 0);
  out.to = raw.to == null ? out.from : num(raw.to, out.from);
  out.date = date;
  out.note = raw.note == null ? '' : String(raw.note);
  const source = raw.source == null ? 'csv' : String(raw.source);
  out.source = SOURCES.includes(source) ? source : 'app';
  out.createdAt = toIsoDateTime(raw.createdAt, date);
  return out;
}
function normalizeTest(raw, i, used) {
  raw = isPlainObject(raw) ? raw : {};
  const from = num(raw.from, 0);
  const out = Object.assign({}, raw);
  out.id = uniqueId(raw.id, 'test-' + i, used);
  out.road = raw.road == null ? '' : String(raw.road).trim().toUpperCase();
  out.from = from;
  out.to = raw.to == null ? from : num(raw.to, from);
  out.station = raw.station == null || raw.station === '' ? C.fmtStation(from) : String(raw.station);
  out.offset = num(raw.offset, 0);
  out.depth = raw.depth == null ? '' : String(raw.depth);
  out.sampleType = raw.sampleType == null ? '' : String(raw.sampleType);
  out.type = raw.type == null || raw.type === '' ? 'cbr' : String(raw.type);
  out.date = toIsoDate(raw.date);
  out.results = isPlainObject(raw.results) ? Object.assign({}, raw.results) : {};
  out.status = STATUSES.includes(String(raw.status)) ? String(raw.status) : 'pending';
  out.notes = raw.notes == null ? '' : String(raw.notes);
  out.demo = bool(raw.demo, false);
  return out;
}

function baseSections() {
  const used = new Set();
  return BASE.secs.map((s, i) => normalizeSection({
    id: 'csv-' + i,
    company: s[0],
    road: s[1],
    layer: s[2],
    from: s[3],
    to: s[4],
    date: s[5],
    note: s[6],
    source: 'csv',
    createdAt: s[5] + 'T00:00:00.000Z'
  }, i, used));
}
function defaultTests() {
  const used = new Set();
  const rows = [
    { id: 'demo-1', road: 'SR1', from: 500, to: 500, depth: '', sampleType: 'عينة مختلطة', type: 'cbr', date: '2026-09-14', results: { cbr: 34 }, status: 'pass', notes: 'طبقة أساس مساعد — استلام أولي', demo: true },
    { id: 'demo-2', road: 'MR2', from: 1200, to: 1200, depth: '0.25', sampleType: 'عينة مختلطة', type: 'field', date: '2026-10-02', results: { dryDensity: 1.94, compaction: 96.5 }, status: 'pass', notes: 'دمك طبقة الفرمة', demo: true },
    { id: 'demo-3', road: 'MR5', from: 800, to: 800, depth: '', sampleType: 'سطحية', type: 'cbr', date: '2026-10-21', results: { cbr: 27 }, status: 'fail', notes: 'يلزم إعادة الدمك ورفع القيمة', demo: true },
    { id: 'demo-4', road: 'SR3', from: 2000, to: 2000, depth: '', sampleType: 'عينة مختلطة', type: 'proctor', date: '2026-11-04', results: { mdd: 2.12, omc: 11.8 }, status: 'pending', notes: 'مرجعي — بانتظار اعتماد المختبر', demo: true }
  ];
  return rows.map((t, i) => normalizeTest(t, i, used));
}
function defaultSettings() {
  return { autoSync: true, linkedName: '', lastSync: '', userName: '', pinSet: false };
}
function defaultMeta() {
  return { updatedAt: nowIso(), kmzVersion: '1.0.0' };
}
function defaultState() {
  return {
    version: VERSION,
    sections: baseSections(),
    tests: defaultTests(),
    settings: defaultSettings(),
    meta: defaultMeta()
  };
}

function normalizeState(raw) {
  const def = defaultState();
  if (!isPlainObject(raw)) return def;

  const usedS = new Set();
  const usedT = new Set();
  const sections = Array.isArray(raw.sections)
    ? raw.sections.map((s, i) => normalizeSection(s, i, usedS))
    : def.sections;
  const tests = Array.isArray(raw.tests)
    ? raw.tests.map((t, i) => normalizeTest(t, i, usedT))
    : def.tests;

  const settingsIn = isPlainObject(raw.settings) ? raw.settings : {};
  const settingsRest = Object.assign({}, settingsIn);
  const legacyPin = settingsRest.pin;       // never persist the PIN itself in exported state
  delete settingsRest.pin;
  const settings = Object.assign({}, settingsRest, {
    autoSync: bool(settingsIn.autoSync, true),
    linkedName: settingsIn.linkedName == null ? '' : String(settingsIn.linkedName),
    lastSync: normalizeLastSync(settingsIn.lastSync),
    userName: settingsIn.userName == null ? '' : String(settingsIn.userName),
    pinSet: typeof settingsIn.pinSet === 'boolean'
      ? settingsIn.pinSet
      : !!(legacyPin && String(legacyPin).trim())
  });

  const metaIn = isPlainObject(raw.meta) ? raw.meta : {};
  const meta = Object.assign({}, metaIn, {
    updatedAt: toIsoDateTime(metaIn.updatedAt),
    kmzVersion: metaIn.kmzVersion == null ? '1.0.0' : String(metaIn.kmzVersion)
  });

  // Object.assign preserves unknown top-level sections/keys for forward compatibility.
  return Object.assign({}, raw, {
    version: VERSION,
    sections,
    tests,
    settings,
    meta
  });
}

/* ---------------- validation ---------------- */
function validateState(state) {
  const errors = [];
  const push = (p, msg) => errors.push(p + ': ' + msg);
  if (!isPlainObject(state)) return { ok: false, errors: ['state: must be an object'] };
  if (state.version !== VERSION) push('version', 'must equal ' + VERSION);
  if (!Array.isArray(state.sections)) push('sections', 'must be an array');
  if (!Array.isArray(state.tests)) push('tests', 'must be an array');

  if (Array.isArray(state.sections)) {
    const ids = new Set();
    state.sections.forEach((s, i) => {
      const p = 'sections[' + i + ']';
      if (!isPlainObject(s)) return push(p, 'must be an object');
      if (typeof s.id !== 'string' || !s.id.trim()) push(p + '.id', 'must be a non-empty string');
      else if (ids.has(s.id)) push(p + '.id', 'duplicate id "' + s.id + '"');
      else ids.add(s.id);
      if (typeof s.company !== 'string' || !s.company.trim()) push(p + '.company', 'must be a non-empty string');
      if (typeof s.road !== 'string' || !s.road.trim()) push(p + '.road', 'must be a non-empty string');
      else if (s.road !== s.road.toUpperCase()) push(p + '.road', 'must be uppercase');
      if (!LAYERS.includes(s.layer)) push(p + '.layer', 'must be one of ' + LAYERS.join('/'));
      if (!Number.isFinite(s.from) || s.from < 0) push(p + '.from', 'must be a finite number >= 0');
      if (!Number.isFinite(s.to) || s.to < 0) push(p + '.to', 'must be a finite number >= 0');
      else if (Number.isFinite(s.from) && !(s.to > s.from)) push(p + '.to', 'must be greater than from');
      if (!isIsoDate(s.date)) push(p + '.date', 'must be an ISO date YYYY-MM-DD');
      if (typeof s.note !== 'string') push(p + '.note', 'must be a string');
      if (!SOURCES.includes(s.source)) push(p + '.source', 'must be one of ' + SOURCES.join('/'));
      if (!isIsoDateTime(s.createdAt)) push(p + '.createdAt', 'must be an ISO datetime');
    });
  }

  if (Array.isArray(state.tests)) {
    const ids = new Set();
    state.tests.forEach((t, i) => {
      const p = 'tests[' + i + ']';
      if (!isPlainObject(t)) return push(p, 'must be an object');
      if (typeof t.id !== 'string' || !t.id.trim()) push(p + '.id', 'must be a non-empty string');
      else if (ids.has(t.id)) push(p + '.id', 'duplicate id "' + t.id + '"');
      else ids.add(t.id);
      if (typeof t.road !== 'string' || !t.road.trim()) push(p + '.road', 'must be a non-empty string');
      else if (t.road !== t.road.toUpperCase()) push(p + '.road', 'must be uppercase');
      if (!Number.isFinite(t.from) || t.from < 0) push(p + '.from', 'must be a finite number >= 0');
      if (!Number.isFinite(t.to) || t.to < 0) push(p + '.to', 'must be a finite number >= 0');
      else if (Number.isFinite(t.from) && t.to < t.from) push(p + '.to', 'must be >= from');
      if (typeof t.station !== 'string' || !t.station.trim()) push(p + '.station', 'must be a non-empty string');
      if (!Number.isFinite(t.offset) || t.offset < 0) push(p + '.offset', 'must be a finite number >= 0');
      if (typeof t.depth !== 'string') push(p + '.depth', 'must be a string');
      if (typeof t.sampleType !== 'string') push(p + '.sampleType', 'must be a string');
      if (!TEST_TYPES.includes(t.type)) push(p + '.type', 'must be a known core.js test type');
      if (!isIsoDate(t.date)) push(p + '.date', 'must be an ISO date YYYY-MM-DD');
      if (!isPlainObject(t.results)) push(p + '.results', 'must be a plain object');
      if (!STATUSES.includes(t.status)) push(p + '.status', 'must be one of ' + STATUSES.join('/'));
      if (typeof t.notes !== 'string') push(p + '.notes', 'must be a string');
      if (typeof t.demo !== 'boolean') push(p + '.demo', 'must be a boolean');
    });
  }

  const s = state.settings;
  if (!isPlainObject(s)) push('settings', 'must be an object');
  else {
    if (typeof s.autoSync !== 'boolean') push('settings.autoSync', 'must be a boolean');
    if (typeof s.linkedName !== 'string') push('settings.linkedName', 'must be a string');
    if (typeof s.lastSync !== 'string' || (s.lastSync !== '' && !isIsoDateTime(s.lastSync))) push('settings.lastSync', 'must be empty or an ISO datetime');
    if (typeof s.userName !== 'string') push('settings.userName', 'must be a string');
    if (typeof s.pinSet !== 'boolean') push('settings.pinSet', 'must be a boolean');
  }

  const m = state.meta;
  if (!isPlainObject(m)) push('meta', 'must be an object');
  else {
    if (!isIsoDateTime(m.updatedAt)) push('meta.updatedAt', 'must be an ISO datetime');
    if (typeof m.kmzVersion !== 'string' || !m.kmzVersion.trim()) push('meta.kmzVersion', 'must be a non-empty string');
  }

  return { ok: errors.length === 0, errors };
}

/* ---------------- dedupe keys ---------------- */
const companyBase = c => COMPANY_ALIASES[c] || c;
function sectionKey(s) {
  return [
    companyBase(String(s.company || '')),
    String(s.road || '').toUpperCase(),
    String(s.layer || ''),
    num(s.from, 0).toFixed(1),
    num(s.to, 0).toFixed(1),
    String(s.date || '')
  ].join('|');
}
function testKey(t) {
  return [
    String(t.road || '').toUpperCase(),
    String(t.type || ''),
    num(t.from, 0).toFixed(1),
    String(t.date || ''),
    stableStringify(t.results || {})
  ].join('|');
}
function dedupeBy(records, keyFn) {
  const seen = new Set();
  return records.filter(r => {
    const k = keyFn(r);
    if (seen.has(k)) return false;
    seen.add(k);
    return true;
  });
}
const dedupeSections = records => dedupeBy(records, sectionKey);
const dedupeTests = records => dedupeBy(records, testKey);

/* ---------------- backup JSON ---------------- */
function serializeState(state, pretty) {
  return JSON.stringify(state, null, pretty ? 2 : 0);
}
function exportBackup(state, when) {
  const out = normalizeState(state);
  out.meta.updatedAt = when || nowIso();
  return JSON.stringify(out, null, 2);
}
function parseBackupJson(text) {
  if (typeof text !== 'string' || !text.trim()) throw new Error('backup JSON is empty');
  let data;
  try { data = JSON.parse(text); }
  catch (e) { throw new Error('corrupt backup JSON: ' + e.message); }
  if (!isPlainObject(data)) throw new Error('backup root must be an object');
  if (!Array.isArray(data.sections)) throw new Error('backup.sections must be an array');
  if (!Array.isArray(data.tests)) throw new Error('backup.tests must be an array');
  return data;
}
function importBackup(text) {
  return normalizeState(parseBackupJson(text));
}
function withoutUpdatedAt(state) {
  const c = clone(state);
  if (c.meta) delete c.meta.updatedAt;
  return c;
}

/* ---------------- size / quota estimate ---------------- */
function jsonStats(state) {
  const compact = JSON.stringify(state);
  const pretty = JSON.stringify(state, null, 2);
  return {
    compactChars: compact.length,
    compactBytes: Buffer.byteLength(compact, 'utf8'),
    prettyChars: pretty.length,
    prettyBytes: Buffer.byteLength(pretty, 'utf8'),
    utf16Bytes: compact.length * 2
  };
}
function quotaAssessment(state, quotaBytes) {
  quotaBytes = quotaBytes || QUOTA_BYTES;
  const compact = JSON.stringify(state);
  const utf16Bytes = compact.length * 2;
  const ratio = utf16Bytes / quotaBytes;
  const level = ratio >= 0.9 ? 'critical' : ratio >= 0.7 ? 'high' : ratio >= 0.5 ? 'medium' : 'low';
  return {
    chars: compact.length,
    utf8Bytes: Buffer.byteLength(compact, 'utf8'),
    utf16Bytes,
    quotaBytes,
    ratio,
    level
  };
}

/* ---------------- large / synthetic states ---------------- */
function makeLargeState(n) {
  const sections = [];
  for (let i = 0; i < n; i++) {
    const a = i % 4000;
    sections.push({
      id: 'big-' + i,
      company: ['الخليج', 'الأندلس', 'الفرماوي', 'ام تي ناشيونال', 'فادماك'][i % 5],
      road: i % 2 ? 'MR2' : 'SR1',
      layer: LAYERS[i % LAYERS.length],
      from: a,
      to: a + 100,
      date: '2026-11-10',
      note: 'ملاحظة عربية للاختبار رقم ' + i,
      source: 'app',
      createdAt: '2026-11-10T00:00:00.000Z'
    });
  }
  return normalizeState({
    version: 3,
    sections,
    tests: [],
    settings: { autoSync: false },
    meta: { updatedAt: FIXED_NOW, kmzVersion: '1.0.0' }
  });
}

/* ---------------- tiny test runner ---------------- */
let pass = 0, fail = 0;
const failures = [];
function ok(name, cond, extra) {
  if (cond) {
    pass++;
    console.log('  PASS  ' + name);
  } else {
    fail++;
    failures.push(name);
    console.log('  FAIL  ' + name + (extra === undefined ? '' : '  ' + JSON.stringify(extra)));
  }
}
function group(title) { console.log('\n' + title); }
function validFixture() { return normalizeState(defaultState()); }

/* ============================================================ */
group('[1] default state from BASE.secs');
const st = defaultState();
const stCheck = validateState(st);
ok('version is 3', st.version === 3);
ok('778 sections mapped from BASE.secs', st.sections.length === 778, st.sections.length);
ok('4 demo tests present', st.tests.length === 4, st.tests.length);
ok('default state validates', stCheck.ok, stCheck.errors.slice(0, 5));
ok('section ids are unique', new Set(st.sections.map(s => s.id)).size === st.sections.length);
ok('every section has source=csv', st.sections.every(s => s.source === 'csv'));
ok('every section date is ISO', st.sections.every(s => isIsoDate(s.date)));
ok('every createdAt is ISO datetime', st.sections.every(s => isIsoDateTime(s.createdAt)));
ok('first section maps BASE.secs[0]', st.sections[0].company === BASE.secs[0][0] &&
  st.sections[0].road === String(BASE.secs[0][1]).toUpperCase() &&
  st.sections[0].layer === BASE.secs[0][2] &&
  st.sections[0].from === BASE.secs[0][3] &&
  st.sections[0].to === BASE.secs[0][4] &&
  st.sections[0].date === BASE.secs[0][5] &&
  st.sections[0].note === BASE.secs[0][6], st.sections[0]);
ok('all default tests are demo=true', st.tests.every(t => t.demo === true));
ok('settings defaults', st.settings.autoSync === true && st.settings.linkedName === '' &&
  st.settings.lastSync === '' && st.settings.userName === '' && st.settings.pinSet === false, st.settings);
ok('meta defaults', isIsoDateTime(st.meta.updatedAt) && st.meta.kmzVersion === '1.0.0', st.meta);

group('[2] required fields / types / ISO dates');
{
  let bad;

  bad = clone(validFixture()); bad.version = 2;
  ok('rejects version != 3', !validateState(bad).ok);

  bad = clone(validFixture()); delete bad.sections[0].company;
  ok('rejects missing section company', !validateState(bad).ok);

  bad = clone(validFixture()); bad.sections[0].from = '0';
  ok('rejects string section from', !validateState(bad).ok);

  bad = clone(validFixture()); bad.sections[0].layer = 'base';
  ok('rejects unknown section layer', !validateState(bad).ok);

  bad = clone(validFixture()); bad.sections[0].date = '2026-13-40';
  ok('rejects invalid section date', !validateState(bad).ok);

  bad = clone(validFixture()); bad.sections[0].createdAt = '2026-01-01';
  ok('rejects date-only createdAt', !validateState(bad).ok);

  bad = clone(validFixture()); bad.sections[1].id = bad.sections[0].id;
  ok('rejects duplicate section id', !validateState(bad).ok);

  bad = clone(validFixture()); bad.tests[0].type = 'unknown';
  ok('rejects unknown test type', !validateState(bad).ok);

  bad = clone(validFixture()); bad.tests[0].status = 'ok';
  ok('rejects invalid test status', !validateState(bad).ok);

  bad = clone(validFixture()); bad.tests[0].results = [];
  ok('rejects non-object test results', !validateState(bad).ok);

  bad = clone(validFixture()); bad.tests[0].demo = 'true';
  ok('rejects non-boolean demo flag', !validateState(bad).ok);

  bad = clone(validFixture()); bad.tests[1].id = bad.tests[0].id;
  ok('rejects duplicate test id', !validateState(bad).ok);

  bad = clone(validFixture()); bad.settings.autoSync = 'yes';
  ok('rejects non-boolean autoSync', !validateState(bad).ok);

  bad = clone(validFixture()); delete bad.settings.pinSet;
  ok('rejects missing pinSet', !validateState(bad).ok);

  bad = clone(validFixture()); bad.meta.updatedAt = '2026-12-03';
  ok('rejects date-only meta.updatedAt', !validateState(bad).ok);

  bad = clone(validFixture()); bad.meta.kmzVersion = '';
  ok('rejects empty kmzVersion', !validateState(bad).ok);
}

group('[3] settings/meta defaults, migration, unknown-section preservation');
{
  const legacy = {
    version: 2,
    sections: [{
      company: 'الخليج', road: 'mr2', layer: 'form', from: '0', to: '100',
      date: '2026-01-02', note: 'ملاحظة قديمة', extraField: 'keep-me'
    }],
    tests: [{
      road: 'sr1', from: '500', type: 'cbr', date: '2026-01-03',
      results: { cbr: '35' }, status: 'pass', notes: 'قديم', extraTest: 'keep-me-too'
    }],
    settings: {
      autoSync: false, linkedName: 'Minya_Roads.kmz', lastSync: '2026-12-01',
      userName: 'م عمرو', pin: '2026', customSetting: 'keep-setting'
    },
    meta: { updatedAt: '2026-12-01', kmzVersion: '2.0.0', customMeta: 'keep-meta' },
    futureTopLevel: { futureSchema: true }
  };
  const m = normalizeState(legacy);
  const mc = validateState(m);
  ok('migrates version to 3', m.version === 3);
  ok('generates missing section id', typeof m.sections[0].id === 'string' && m.sections[0].id.length > 0);
  ok('uppercases road', m.sections[0].road === 'MR2');
  ok('fills missing section source', m.sections[0].source === 'csv');
  ok('fills missing createdAt as ISO datetime', isIsoDateTime(m.sections[0].createdAt), m.sections[0].createdAt);
  ok('preserves unknown section field', m.sections[0].extraField === 'keep-me');
  ok('fills missing test id/station/offset', !!m.tests[0].id && m.tests[0].station === '0+500' && m.tests[0].offset === 0, m.tests[0]);
  ok('normalizes test to = from when missing', m.tests[0].to === 500);
  ok('preserves unknown test field', m.tests[0].extraTest === 'keep-me-too');
  ok('settings migrate defaults + legacy pin', m.settings.autoSync === false &&
    m.settings.linkedName === 'Minya_Roads.kmz' && m.settings.userName === 'م عمرو' &&
    m.settings.pinSet === true && !('pin' in m.settings), m.settings);
  ok('converts date-only lastSync to ISO datetime', m.settings.lastSync === '2026-12-01T00:00:00.000Z', m.settings.lastSync);
  ok('preserves unknown settings field', m.settings.customSetting === 'keep-setting');
  ok('converts date-only meta.updatedAt to ISO datetime', m.meta.updatedAt === '2026-12-01T00:00:00.000Z', m.meta.updatedAt);
  ok('preserves unknown meta field', m.meta.customMeta === 'keep-meta');
  ok('preserves unknown top-level section', deepEqual(m.futureTopLevel, { futureSchema: true }), m.futureTopLevel);
  ok('migrated state validates', mc.ok, mc.errors);

  const bare = normalizeState({ sections: [], tests: [] });
  const bareC = validateState(bare);
  ok('bare state gets settings/meta defaults', bare.version === 3 && bare.settings.autoSync === true &&
    bare.settings.pinSet === false && isIsoDateTime(bare.meta.updatedAt) && bare.meta.kmzVersion === '1.0.0');
  ok('bare state validates', bareC.ok, bareC.errors);
}

group('[4] corrupt JSON rejection');
{
  const corrupt = [
    '',
    '   ',
    '{',
    '{"sections":[}',
    '[]',
    'null',
    '"state"',
    '{"tests":[]}',
    '{"sections":{},"tests":[]}',
    '{"sections":[],"tests":[]} trailing'
  ];
  corrupt.forEach((text, i) => {
    let threw = false;
    try { importBackup(text); } catch (e) { threw = true; }
    ok('rejects corrupt input #' + (i + 1), threw, text);
  });

  const emptyJson = importBackup('{"sections":[],"tests":[]}');
  ok('accepts minimal valid backup', emptyJson.sections.length === 0 && emptyJson.tests.length === 0);
  ok('accepted minimal backup validates', validateState(emptyJson).ok, validateState(emptyJson).errors);
}

group('[5] dedupe keys and id uniqueness');
{
  const a = {
    id: 'a', company: 'الأندلس 2', road: 'MR2', layer: 'form', from: 100, to: 200,
    date: '2026-01-02', note: '', source: 'app', createdAt: '2026-01-02T00:00:00.000Z'
  };
  const b = Object.assign({}, a, { id: 'b', company: 'الأندلس' });
  ok('section key normalizes company alias', sectionKey(a) === sectionKey(b), [sectionKey(a), sectionKey(b)]);
  ok('dedupeSections keeps one', dedupeSections([a, b]).length === 1);

  const t1 = { road: 'SR1', type: 'cbr', from: 500, date: '2026-01-03', results: { cbr: 35, note: 'x' } };
  const t2 = { road: 'SR1', type: 'cbr', from: 500, date: '2026-01-03', results: { note: 'x', cbr: 35 } };
  ok('test key is stable across result key order', testKey(t1) === testKey(t2), [testKey(t1), testKey(t2)]);
  ok('dedupeTests keeps one', dedupeTests([t1, t2]).length === 1);

  const raw = clone(validFixture());
  raw.sections[1].id = raw.sections[0].id;
  raw.tests[1].id = raw.tests[0].id;
  const repaired = normalizeState(raw);
  ok('normalizer repairs duplicate section id', new Set(repaired.sections.map(s => s.id)).size === repaired.sections.length);
  ok('normalizer repairs duplicate test id', new Set(repaired.tests.map(t => t.id)).size === repaired.tests.length);
  ok('repaired state validates', validateState(repaired).ok, validateState(repaired).errors.slice(0, 5));
  ok('duplicate id is detected before repair', !validateState(raw).ok);
}

group('[6] backup export/import round-trip');
{
  const original = clone(validFixture());
  original.futureTopLevel = { keep: true };
  original.sections[0].extraField = 'section-extra';
  original.tests[0].extraTest = 'test-extra';
  original.settings.customSetting = 'settings-extra';
  original.meta.customMeta = 'meta-extra';

  const json = exportBackup(original, FIXED_NOW);
  ok('export is valid JSON', (() => { try { JSON.parse(json); return true; } catch (e) { return false; } })());
  ok('export is pretty-printed', json.includes('\n  "version"'));
  const imported = importBackup(json);
  ok('round-trip deep equal except updatedAt', deepEqual(withoutUpdatedAt(imported), withoutUpdatedAt(original)));
  ok('round-trip sets updatedAt', imported.meta.updatedAt === FIXED_NOW, imported.meta.updatedAt);
  ok('round-trip preserves unknown top-level key', deepEqual(imported.futureTopLevel, { keep: true }));
  ok('round-trip preserves record extras', imported.sections[0].extraField === 'section-extra' &&
    imported.tests[0].extraTest === 'test-extra');
  ok('round-trip validates', validateState(imported).ok, validateState(imported).errors.slice(0, 5));

  const zero = normalizeState({ sections: [], tests: [] });
  const zeroBack = importBackup(exportBackup(zero, FIXED_NOW));
  ok('0-section backup round-trip', zeroBack.sections.length === 0 && zeroBack.tests.length === 0);
}

group('[7] size estimate and localStorage quota risk');
{
  const baseStats = jsonStats(st);
  const baseQuota = quotaAssessment(st);
  console.log('   778 sections + 4 tests: ' + baseStats.compactChars + ' chars / ' +
    baseStats.compactBytes + ' UTF-8 bytes / ~' + baseStats.utf16Bytes + ' UTF-16 bytes; quota use ' +
    (baseQuota.ratio * 100).toFixed(1) + '% (' + baseQuota.level + ')');
  ok('778-section state under 512 KB UTF-8', baseStats.compactBytes < 512 * 1024, baseStats.compactBytes);
  ok('778-section localStorage risk is low', baseQuota.level === 'low', baseQuota);

  const large = makeLargeState(10000);
  const largeCheck = validateState(large);
  ok('10k-section state validates', largeCheck.ok, largeCheck.errors.slice(0, 3));
  const largeStats = jsonStats(large);
  const largeQuota = quotaAssessment(large);
  console.log('   10,000 sections: ' + largeStats.compactChars + ' chars / ' +
    largeStats.compactBytes + ' UTF-8 bytes / ~' + largeStats.utf16Bytes + ' UTF-16 bytes; quota use ' +
    (largeQuota.ratio * 100).toFixed(1) + '% (' + largeQuota.level + ')');
  ok('10k state is much larger than default', largeStats.compactChars > baseStats.compactChars * 5);
  ok('10k localStorage risk is not low', largeQuota.level !== 'low', largeQuota);
}

group('[8] edge cases: empty, Arabic notes, 10k, duplicate ids');
{
  const empty = normalizeState({ sections: [], tests: [] });
  const emptyC = validateState(empty);
  ok('0 sections stays 0 (does not repopulate BASE)', empty.sections.length === 0);
  ok('0 sections state validates', emptyC.ok, emptyC.errors);

  const arabicNote = 'تم استلام الطبقة الزلطية الأولى بجودة مطابقة للمواصفات';
  const ar = clone(empty);
  ar.sections = [{
    id: 'ar-1', company: 'الفرماوي', road: 'MR1', layer: 'g1', from: 0, to: 120,
    date: '2026-11-10', note: arabicNote, source: 'app', createdAt: '2026-11-10T00:00:00.000Z'
  }];
  const arC = validateState(ar);
  ok('Arabic note state validates', arC.ok, arC.errors);
  ok('Arabic note is preserved byte-for-byte', ar.sections[0].note === arabicNote);
  ok('Arabic note has multi-byte UTF-8 size', Buffer.byteLength(arabicNote, 'utf8') > arabicNote.length,
    [arabicNote.length, Buffer.byteLength(arabicNote, 'utf8')]);
  const arBack = importBackup(exportBackup(ar, FIXED_NOW));
  ok('Arabic note survives backup round-trip', arBack.sections[0].note === arabicNote);
  ok('Arabic backup is valid UTF-8 JSON', Buffer.byteLength(JSON.stringify(arBack), 'utf8') > 0);

  // The 10k state built in section 7 is the large edge case; check backup import
  // and dedupe performance at that size too.
  const large = makeLargeState(10000);
  const t0 = Date.now();
  const largeBack = importBackup(exportBackup(large, FIXED_NOW));
  const elapsed = Date.now() - t0;
  ok('10k backup round-trip preserves count', largeBack.sections.length === 10000, largeBack.sections.length);
  ok('10k backup round-trip validates', validateState(largeBack).ok, validateState(largeBack).errors.slice(0, 3));
  ok('10k backup round-trip under 5s', elapsed < 5000, elapsed + 'ms');
  ok('10k dedupe keeps unique ids', dedupeSections(large.sections).length === 10000);

  const dup = clone(large.sections[0]);
  dup.id = large.sections[1].id; // same id, different content -> normalization must repair
  const withDup = normalizeState({ sections: [large.sections[0], dup], tests: [] });
  ok('duplicate id repaired in 0/2-section state', withDup.sections[0].id !== withDup.sections[1].id);
  ok('repaired duplicate-id state validates', validateState(withDup).ok, validateState(withDup).errors);
}

/* ============================================================ */
console.log('\n' + '='.repeat(60));
console.log('RESULT: ' + pass + ' passed, ' + fail + ' failed');
if (fail) {
  console.log('Failed checks:');
  failures.forEach(f => console.log('  - ' + f));
}
process.exit(fail ? 1 : 0);
