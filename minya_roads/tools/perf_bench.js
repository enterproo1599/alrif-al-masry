#!/usr/bin/env node
/* ============================================================
   perf_bench.js — قياس أداء نواة «مدقات غرب غرب المنيا»
   بدون أي اعتماديات خارجية (Node ≥ 14).

   بيشغّل data.js و core.js داخل vm context معزول (زي ما بيحصل
   داخل Android WebView) ويقيس:
     1) زمن تحميل البيانات (قراءة الملف + تنفيذ data.js/core.js)
     2) buildIndex / allStats / totals (ميزانية الإحصائيات < 100ms)
     3) buildKml (ميزانية توليد KMZ < 800ms)
     4) validateSection × 100 (بفهرس جاهز + بفهرس جديد كل مرة زي الواجهة)
     5) JSON round trip (stringify + parse للحالة كاملة)
     6) الذاكرة (heapUsed delta بعد بناء الحالة كاملة) — الميزانية < 80MB

   الاستخدام:
     node tools/perf_bench.js [عدد_الدورات] [--iterations=N] [--json]
     node --expose-gc tools/perf_bench.js 20
   للحصول على قياس ذاكرة أدق: شغّله مع --expose-gc
   رمز الخروج: 0 لو كل الميزانيات عدّت، 1 لو حصل أي تجاوز (عشان CI/الشيل يفحص).
   ============================================================ */
'use strict';

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.resolve(__dirname, '..');
const DATA_JS = path.join(ROOT, 'app', 'assets', 'js', 'data.js');
const CORE_JS = path.join(ROOT, 'app', 'assets', 'js', 'core.js');

/* ---------- قراءة الخيارات ---------- */
let ITER = 15;
let AS_JSON = false;
for (const arg of process.argv.slice(2)) {
  const m = /^--iterations=(\d+)$/.exec(arg);
  if (m) ITER = Math.max(5, Math.min(20, +m[1]));
  else if (/^\d+$/.test(arg)) ITER = Math.max(5, Math.min(20, +arg));
  else if (arg === '--json') AS_JSON = true;
  else { console.error('خيار غير معروف: ' + arg); process.exit(2); }
}
const WARMUP = 2;

/* ---------- الميزانيات (Android tablet 1200x2000 WebView) ---------- */
const BUDGET = {
  dataLoadMs: 300,   // تحميل data.js + core.js
  statsMs: 100,      // buildIndex + allStats + totals معًا
  kmlMs: 800,        // buildKml كاملة
  memoryMB: 80       // heapUsed delta للحالة الكاملة
};

/* ---------- أدوات قياس ---------- */
const now = () => Number(process.hrtime.bigint()) / 1e6; // ms

function percentile(sorted, p) {
  // nearest-rank
  const i = Math.max(0, Math.ceil((p / 100) * sorted.length) - 1);
  return sorted[i];
}
function summarize(samples) {
  const s = samples.slice().sort((a, b) => a - b);
  const sum = s.reduce((a, b) => a + b, 0);
  return {
    n: s.length,
    min: s[0],
    median: percentile(s, 50),
    p95: percentile(s, 95),
    mean: sum / s.length,
    max: s[s.length - 1]
  };
}
function bench(fn, iterations, warmup) {
  for (let i = 0; i < (warmup == null ? WARMUP : warmup); i++) fn();
  const samples = [];
  for (let i = 0; i < iterations; i++) {
    const t0 = now();
    fn();
    samples.push(now() - t0);
  }
  return summarize(samples);
}
const fmtMs = v => (v == null || !isFinite(v)) ? '—' : v.toFixed(2) + ' ms';
const fmtMB = v => (v == null || !isFinite(v)) ? '—' : v.toFixed(2) + ' MB';

/* ---------- تحميل البيانات داخل VM معزول (محاكاة WebView) ---------- */
function loadSandbox() {
  const sandbox = { window: {}, console };
  vm.createContext(sandbox);
  vm.runInContext(fs.readFileSync(DATA_JS, 'utf8'), sandbox, { filename: 'data.js' });
  vm.runInContext(fs.readFileSync(CORE_JS, 'utf8'), sandbox, { filename: 'core.js' });
  return sandbox;
}
function loadTimed() {
  const t0 = now();
  const dataSrc = fs.readFileSync(DATA_JS, 'utf8');
  const coreSrc = fs.readFileSync(CORE_JS, 'utf8');
  const tRead = now();
  const sandbox = { window: {}, console };
  vm.createContext(sandbox);
  vm.runInContext(dataSrc, sandbox, { filename: 'data.js' });
  vm.runInContext(coreSrc, sandbox, { filename: 'core.js' });
  const tExec = now();
  return { sandbox, readMs: tRead - t0, execMs: tExec - tRead, totalMs: tExec - t0 };
}

/* ---------- بناء الحالة بنفس منطق app.js ---------- */
function buildState(sandbox) {
  const B = sandbox.window.BASE;
  const sections = (B.secs || []).map((s, i) => ({
    id: 'csv-' + i,
    company: String(s[0] || ''),
    road: String(s[1] || '').toUpperCase(),
    layer: String(s[2] || ''),
    from: +s[3] || 0,
    to: +s[4] || 0,
    date: String(s[5] || ''),
    note: String(s[6] || ''),
    source: 'csv',
    createdAt: String(s[5] || '')
  }));
  // نفس الاختبارات التجريبية الأربعة اللي بيشحنها التطبيق مع freshState()
  const tests = [
    { id: 'demo-1', road: 'SR1', from: 500, to: 500, station: '0+500', offset: 0, depth: '', sampleType: 'عينة مختلطة', layer: 'g1', type: 'cbr', date: '2026-09-14', results: { cbr: 34 }, status: 'pass', notes: 'طبقة أساس مساعد — استلام أولي', demo: true },
    { id: 'demo-2', road: 'MR2', from: 1200, to: 1200, station: '1+200', offset: 0, depth: '0.25', sampleType: 'عينة مختلطة', layer: 'form', type: 'field', date: '2026-10-02', results: { dryDensity: 1.94, compaction: 96.5 }, status: 'pass', notes: 'دمك طبقة الفرمة', demo: true },
    { id: 'demo-3', road: 'MR5', from: 800, to: 800, station: '0+800', offset: 0, depth: '', sampleType: 'سطحية', layer: 'g1', type: 'cbr', date: '2026-10-21', results: { cbr: 27 }, status: 'fail', notes: 'يلزم إعادة الدمك ورفع القيمة', demo: true },
    { id: 'demo-4', road: 'SR3', from: 2000, to: 2000, station: '2+000', offset: 0, depth: '', sampleType: 'عينة مختلطة', layer: 'g1', type: 'proctor', date: '2026-11-04', results: { mdd: 2.12, omc: 11.8 }, status: 'pending', notes: 'مرجعي — بانتظار اعتماد المختبر', demo: true }
  ];
  const state = {
    version: 3,
    sections,
    tests,
    settings: { autoSync: true, linkedName: '', lastSync: '', userName: '' },
    meta: { updatedAt: '2026-11-23', kmzVersion: '1.0.0' }
  };
  return { B, sections, tests, state };
}

/* ================= التشغيل ================= */
const report = { env: {}, results: {}, budgets: BUDGET, violations: [], sanity: [] };
report.env = {
  node: process.version,
  platform: process.platform + ' ' + process.arch,
  cpus: require('os').cpus().length,
  totalMemMB: Math.round(require('os').totalmem() / 1048576),
  date: new Date().toISOString(),
  iterations: ITER,
  warmup: WARMUP,
  gcExposed: typeof global.gc === 'function',
  dataJsBytes: fs.statSync(DATA_JS).size,
  coreJsBytes: fs.statSync(CORE_JS).size
};

/* ---- 1) زمن تحميل البيانات ---- */
const loadSamples = [];
let loadBreakdown = { readMs: 0, execMs: 0 };
for (let i = 0; i < ITER + WARMUP; i++) {
  const r = loadTimed();
  if (i >= WARMUP) {
    loadSamples.push(r.totalMs);
    loadBreakdown = { readMs: r.readMs, execMs: r.execMs };
  }
}
const loadStats = summarize(loadSamples);

/* ---- 1.5) التحميل البارد الجاهز: تحميل + فهرس + إحصاءات + إجماليات ---- */
function coldReadyTimed() {
  const t0 = now();
  const sandbox = loadSandbox();
  const C2 = sandbox.window.MinyaCore;
  const { B: B2, sections: secs2 } = buildState(sandbox);
  const i2 = C2.buildIndex(secs2);
  C2.allStats(B2.roads, i2);
  C2.totals(B2.roads, i2);
  return now() - t0;
}
const coldReadySamples = [];
for (let i = 0; i < ITER + WARMUP; i++) {
  const t = coldReadyTimed();
  if (i >= WARMUP) coldReadySamples.push(t);
}
const coldReadyStats = summarize(coldReadySamples);

/* ---- تجهيز حالة عمل واحدة للباقي ---- */
const base = loadSandbox();
const C = base.window.MinyaCore;
const { B, sections, tests, state } = buildState(base);
const ctx = {
  roads: B.roads,
  sections,
  tests,
  meta: {
    project: base.window.APP_META.project,
    client: base.window.APP_META.client,
    consultant: base.window.APP_META.consultant,
    version: base.window.APP_META.version,
    updatedAt: state.meta.updatedAt
  }
};

/* ---- فحوصات سلامة أساسية ---- */
const index0 = C.buildIndex(sections);
const stats0 = C.allStats(B.roads, index0);
const kml0 = C.buildKml(ctx);
const sanity = [
  ['عدد الطرق = 46', Object.keys(B.roads).length === 46],
  ['عدد الاستلامات (csv) = 778', sections.length === 778],
  ['buildIndex يرجّع فهرس غير فارغ', Object.keys(index0).length > 0],
  ['allStats يغطي كل الطرق', Object.keys(stats0).length === Object.keys(B.roads).length],
  ['buildKml يرجّع KML صالح البنية', typeof kml0 === 'string' && kml0.indexOf('<kml') !== -1 && kml0.indexOf('</kml>') !== -1],
  ['KML حجمه معقول (> 100KB)', Buffer.byteLength(kml0) > 100 * 1024]
];
for (const [label, ok] of sanity) report.sanity.push({ label, ok: !!ok });

/* ---- 2) buildIndex / allStats / totals ---- */
const buildIndexStats = bench(() => C.buildIndex(sections), ITER);
const idx = C.buildIndex(sections);
const allStatsStats = bench(() => C.allStats(B.roads, idx), ITER);
const totalsStats = bench(() => C.totals(B.roads, idx), ITER);
// الإحصائيات كما تحصل فعليًا في refreshCache(): الثلاثة ورا بعض
const statsChain = bench(() => {
  const i2 = C.buildIndex(sections);
  C.allStats(B.roads, i2);
  C.totals(B.roads, i2);
}, ITER);

/* ---- 3) buildKml ---- */
const kmlStats = bench(() => C.buildKml(ctx), ITER);
const kmlBytes = Buffer.byteLength(kml0);

/* ---- 4) validateSection × 100 ---- */
const candidate = sections[0];               // استلام موجود فعلًا — نشيله من القائمة عشان فحص التكرار ما يعتبروش duplicate
const others = sections.slice(1);
const idxOthers = C.buildIndex(others);
const validate100Cached = bench(() => {
  for (let i = 0; i < 100; i++) C.validateSection(B.roads, idxOthers, candidate, { checkDuplicate: true, sections: others });
}, ITER);
// كما تستدعيها الواجهة: buildIndex جديد مع كل ضغطة/حرف
const validate100Fresh = bench(() => {
  for (let i = 0; i < 100; i++) {
    const ex = C.buildIndex(others);
    C.validateSection(B.roads, ex, candidate, { checkDuplicate: true, sections: others });
  }
}, ITER);
// صلاحية النتيجة نفسها (مرة واحدة)
const vCheck = C.validateSection(B.roads, idxOthers, candidate, { checkDuplicate: true, sections: others });

/* ---- 5) JSON round trip ---- */
const jsonString = JSON.stringify(state);
const jsonStats = bench(() => {
  const s = JSON.stringify(state);
  JSON.parse(s);
}, ITER);
const jsonStringify = bench(() => JSON.stringify(state), ITER);
const jsonParse = bench(() => JSON.parse(jsonString), ITER);

/* ---- 6) الذاكرة ---- */
if (typeof global.gc === 'function') global.gc();
const heapBefore = process.memoryUsage().heapUsed;
const memSandbox = loadSandbox();
const mC = memSandbox.window.MinyaCore;
const m = buildState(memSandbox);
const mIdx = mC.buildIndex(m.sections);
const mStats = mC.allStats(m.B.roads, mIdx);
const mTotals = mC.totals(m.B.roads, mIdx);
const mKml = mC.buildKml({ roads: m.B.roads, sections: m.sections, tests: m.tests, meta: ctx.meta });
const mRound = JSON.parse(JSON.stringify(m.state));
const heapAfter = process.memoryUsage().heapUsed;
const memDeltaMB = (heapAfter - heapBefore) / 1048576;

/* ---- تجميع النتائج ---- */
report.results = {
  dataLoad: Object.assign(loadStats, { readMs: loadBreakdown.readMs, execMs: loadBreakdown.execMs }),
  buildIndex: buildIndexStats,
  allStats: allStatsStats,
  totals: totalsStats,
  statsChain,
  buildKml: Object.assign(kmlStats, { kmlBytes }),
  validateSection100_cachedIndex: Object.assign(validate100Cached, { perCallMs: validate100Cached.median / 100 }),
  validateSection100_freshIndex: Object.assign(validate100Fresh, { perCallMs: validate100Fresh.median / 100 }),
  jsonRoundTrip: Object.assign(jsonStats, { bytes: Buffer.byteLength(jsonString) }),
  jsonStringify,
  jsonParse,
  memory: {
    heapBeforeMB: heapBefore / 1048576,
    heapAfterMB: heapAfter / 1048576,
    deltaMB: memDeltaMB,
    kmlMB: kmlBytes / 1048576,
    stateJsonMB: Buffer.byteLength(jsonString) / 1048576
  }
};

/* ---- فحص الميزانيات ---- */
const checks = [
  { key: 'dataLoadMs', label: 'تحميل البيانات (data.js + core.js)', actual: loadStats.median, budget: BUDGET.dataLoadMs },
  { key: 'statsMs', label: 'الإحصائيات (buildIndex + allStats + totals)', actual: statsChain.median, budget: BUDGET.statsMs },
  { key: 'kmlMs', label: 'توليد KML كامل', actual: kmlStats.median, budget: BUDGET.kmlMs },
  { key: 'memoryMB', label: 'الذاكرة (heap delta للحالة الكاملة)', actual: memDeltaMB, budget: BUDGET.memoryMB }
];
for (const c of checks) {
  if (!(c.actual < c.budget)) report.violations.push(c);
}

/* ---- الطباعة ---- */
function row(label, s, unit) {
  unit = unit || 'ms';
  const f = v => unit === 'MB' ? fmtMB(v) : fmtMs(v);
  console.log(
    '  ' + label.padEnd(58, '.') +
    ' min ' + f(s.min).padStart(10) +
    ' | median ' + f(s.median).padStart(10) +
    ' | p95 ' + f(s.p95).padStart(10) +
    ' | max ' + f(s.max).padStart(10)
  );
}

if (AS_JSON) {
  console.log(JSON.stringify(report, null, 2));
} else {
  console.log('============================================================');
  console.log(' قياس أداء «مدقات غرب غرب المنيا» — perf_bench');
  console.log('============================================================');
  console.log('Node ' + report.env.node + ' | ' + report.env.platform + ' | CPUs: ' + report.env.cpus + ' | iterations: ' + ITER + ' (+' + WARMUP + ' warmup)' + (report.env.gcExposed ? '' : ' | ملاحظة: شغّل بـ --expose-gc لقياس ذاكرة أدق'));
  console.log('data.js = ' + report.env.dataJsBytes + ' بايت | core.js = ' + report.env.coreJsBytes + ' بايت');
  console.log('');
  console.log('— فحوصات السلامة —');
  for (const s of report.sanity) console.log('  [' + (s.ok ? 'PASS' : 'FAIL') + '] ' + s.label);
  console.log('');
  console.log('— الأزمنة (min / median / p95 / max) —');
  row('تحميل البيانات (قراءة + تنفيذ)', report.results.dataLoad);
  console.log('      (منها قراءة الملف ~' + fmtMs(report.results.dataLoad.readMs) + ' + تنفيذ ~' + fmtMs(report.results.dataLoad.execMs) + ')');
  row('buildIndex (778 استلام)', report.results.buildIndex);
  row('allStats (كل الطرق)', report.results.allStats);
  row('totals', report.results.totals);
  row('الإحصائيات كاملة (الثلاثة ورا بعض)', report.results.statsChain);
  row('buildKml كامل', report.results.buildKml);
  console.log('      حجم KML الناتج: ' + (kmlBytes / 1024).toFixed(1) + ' KB');
  row('validateSection ×100 (فهرس جاهز)', report.results.validateSection100_cachedIndex);
  console.log('      لكل استدعاء ≈ ' + report.results.validateSection100_cachedIndex.perCallMs.toFixed(3) + ' ms');
  row('validateSection ×100 (فهرس جديد كل مرة — كما في الواجهة)', report.results.validateSection100_freshIndex);
  console.log('      لكل استدعاء ≈ ' + report.results.validateSection100_freshIndex.perCallMs.toFixed(3) + ' ms');
  row('JSON round trip (stringify + parse)', report.results.jsonRoundTrip);
  console.log('      حجم JSON للحالة: ' + (Buffer.byteLength(jsonString) / 1024).toFixed(1) + ' KB');
  row('  stringify فقط', report.results.jsonStringify);
  row('  parse فقط', report.results.jsonParse);
  console.log('');
  console.log('— الذاكرة —');
  console.log('  heap قبل: ' + fmtMB(report.results.memory.heapBeforeMB) + ' | بعد: ' + fmtMB(report.results.memory.heapAfterMB) + ' | الفرق: ' + fmtMB(report.results.memory.deltaMB));
  console.log('  KML في الذاكرة: ' + fmtMB(report.results.memory.kmlMB) + ' | JSON الحالة: ' + fmtMB(report.results.memory.stateJsonMB));
  console.log('');
  console.log('— الميزانيات (Android tablet 1200x2000 WebView) —');
  for (const c of checks) {
    const ok = c.actual < c.budget;
    console.log('  [' + (ok ? 'PASS' : 'FAIL') + '] ' + c.label + ': ' + (c.key === 'memoryMB' ? fmtMB(c.actual) : fmtMs(c.actual)) + ' / الميزانية < ' + (c.key === 'memoryMB' ? c.budget + ' MB' : c.budget + ' ms'));
  }
  if (report.violations.length) {
    console.log('');
    console.log('⚠ تجاوز للميزانيات في ' + report.violations.length + ' بند — راجع docs/PERFORMANCE_PLAN.md');
  } else {
    console.log('');
    console.log('✔ كل الميزانيات المقاسة متاحة على هذا الجهاز (مع مراعاة أن التابلت أبطأ — راجع الوثيقة).');
  }
}

process.exit(report.violations.length ? 1 : 0);
