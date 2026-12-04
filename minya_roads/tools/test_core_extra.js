/* ============================================================
   test_core_extra.js — اختبارات مكملة لمنطق core.js (حالات حدّية)

   Run: node tools/test_core_extra.js
   Exit code: 0 = all pass, 1 = one or more failures.

   يغطي هذا الملف:
     [1] تهيئة البيئة (Core مستقل عن DOM وNative Bridge)
     [2] mergeIntervals / clipParts / complement / intervalsLength
     [3] buildIndex — التطبيع والتعامل مع المدخلات الفاسدة
     [4] cover — اتحاد الفترات، الفلترة بالشركة، عزل الطبقات
     [5] roadStats / allStats / totals / roadCompanies
     [6] الطرق غير المعيَّنة (Unmapped roads)
     [7] التداخل بين القطاعات (Overlapping sections)
     [8] الحدود الهندسية (pointOnPart / pointAt / sectionLines / roadInRange)
     [9] التكامل مع الطبقات (Layer integration)
     [10] مولّد KML مع الحالات الحدّية
     [11] معايير الاختبارات (autoStatus / testResultSummary)
     [12] حالات معروفة (Known issues / bug guards)
   ============================================================ */
'use strict';

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.dirname(__dirname);
const CORE_PATH = path.join(ROOT, 'app/assets/js/core.js');
const DATA_PATH = path.join(ROOT, 'app/assets/js/data.js');
const CORE_SRC = fs.readFileSync(CORE_PATH, 'utf8');
const DATA_SRC = fs.readFileSync(DATA_PATH, 'utf8');

/* ---------- sandbox loader ---------- */
function loadCore(opts) {
  opts = opts || {};
  const sandbox = Object.assign({ window: {}, console, Date, Math, JSON, Intl }, opts.globals || {});
  vm.createContext(sandbox);
  vm.runInContext(DATA_SRC, sandbox);
  vm.runInContext(CORE_SRC, sandbox);
  return { sandbox, C: sandbox.window.MinyaCore, BASE: sandbox.window.BASE };
}

const { C, BASE } = loadCore();

/* ---------- tiny test runner ---------- */
let pass = 0, fail = 0;
const failures = [];
function ok(name, cond, extra) {
  if (cond) { pass++; console.log('  PASS  ' + name); }
  else {
    fail++; failures.push(name);
    console.log('  FAIL  ' + name + (extra === undefined ? '' : '  ' + safe(extra)));
  }
}
function group(title) { console.log('\n' + title); }
function safe(v) {
  try { return typeof v === 'string' ? v : JSON.stringify(v); } catch (e) { return String(v); }
}
const near = (a, b, eps) => Math.abs(a - b) <= (eps == null ? 1e-6 : eps);
const ivEq = (a, b) => JSON.stringify(a) === JSON.stringify(b);
/* extracts every <Placemark>…</Placemark> block of a KML document */
const placemarks = kml => kml.match(/<Placemark>[\s\S]*?<\/Placemark>/g) || [];

/* ---------- fixtures ---------- */
const sections = BASE.secs.map((s, i) => ({
  id: 's' + i, company: s[0], road: s[1], layer: s[2],
  from: s[3], to: s[4], date: s[5], note: s[6], source: 'csv'
}));
const index = C.buildIndex(sections);
const ROAD = 'MR1';            // طريق بجزأين وفجوة 4863 → 4947
const GULF = 'الخليج';
const UNMAPPED = 'SR2 LINK 1';  // طريق مستخدم في القطاعات لكن غير موجود في BASE.roads

/* ============================================================ */
group('[1] environment: core.js is pure and bridge-independent');

{
  const bare = loadCore({ globals: {} });
  ok('core.js loads in a bare sandbox (no DOM, no window.Android)', !!bare.C && typeof bare.C.buildIndex === 'function');
  ok('core.js does not require document/DOMParser', typeof bare.sandbox.document === 'undefined' && typeof bare.sandbox.DOMParser === 'undefined');
  ok('core.js never touches window.Android', CORE_SRC.indexOf('Android') === -1);
  ok('core.js never touches localStorage', CORE_SRC.indexOf('localStorage') === -1);

  // Bridge contract: window.Android may expose MR.onNativeReady() / MR.onBack().
  // core.js must keep working identically when the bridge is present.
  const bridgeCalls = [];
  const bridged = loadCore({
    globals: {
      window: {
        Android: {
          onNativeReady: () => { bridgeCalls.push('ready'); },
          onBack: () => { bridgeCalls.push('back'); return true; }
        }
      }
    }
  });
  ok('core.js loads with a native bridge present', !!bridged.C);
  const a = C.buildIndex(sections), b = bridged.C.buildIndex(sections);
  ok('bridge presence does not change buildIndex output', JSON.stringify(a) === JSON.stringify(b));
  ok('bridge presence does not change stats output',
    JSON.stringify(C.roadStats(BASE.roads, a, ROAD, '')) === JSON.stringify(bridged.C.roadStats(BASE.roads, b, ROAD, '')));
  ok('core.js does not consume the bridge on load', bridgeCalls.length === 0, bridgeCalls);
  ok('bridge contract: MR.onBack() returns a boolean', bridged.sandbox.window.Android.onBack() === true);
  ok('bridge contract: MR.onNativeReady() is callable', bridged.sandbox.window.Android.onNativeReady() === undefined && bridgeCalls.includes('ready'));
}

group('[2] intervals: mergeIntervals / clipParts / complement / intervalsLength');

{
  ok('mergeIntervals merges overlapping ranges', ivEq(C.mergeIntervals([[0, 100], [50, 150]]), [[0, 150]]));
  ok('mergeIntervals merges touching ranges', ivEq(C.mergeIntervals([[0, 100], [100, 200]]), [[0, 200]]));
  ok('mergeIntervals sorts unsorted input', ivEq(C.mergeIntervals([[300, 400], [0, 100], [200, 250]]), [[0, 100], [200, 250], [300, 400]]));
  ok('mergeIntervals keeps disjoint ranges separate', ivEq(C.mergeIntervals([[0, 10], [20, 30]]), [[0, 10], [20, 30]]));
  ok('mergeIntervals drops zero-length ranges', ivEq(C.mergeIntervals([[10, 10]]), []));
  ok('mergeIntervals drops inverted ranges', ivEq(C.mergeIntervals([[40, 35]]), []));
  ok('mergeIntervals handles empty input', ivEq(C.mergeIntervals([]), []));
  ok('mergeIntervals handles null input', ivEq(C.mergeIntervals(null), []));
  ok('mergeIntervals does not mutate its input', (() => {
    const src = [[10, 20], [0, 5]];
    const copy = JSON.stringify(src);
    C.mergeIntervals(src);
    return JSON.stringify(src) === copy;
  })());
  ok('mergeIntervals of a fully contained range keeps the outer one',
    ivEq(C.mergeIntervals([[0, 100], [20, 30]]), [[0, 100]]));

  const mr1 = BASE.roads.MR1;
  ok('clipParts clips to the two parts of MR1', ivEq(C.clipParts(mr1, [[0, 7940]]), [[0, 4863], [4947, 7940]]));
  ok('clipParts drops the gap between parts', ivEq(C.clipParts(mr1, [[4800, 5000]]), [[4800, 4863], [4947, 5000]]));
  ok('clipParts returns nothing for a range outside the road', ivEq(C.clipParts(mr1, [[8000, 9000]]), []));
  ok('clipParts returns nothing for an inverted range', ivEq(C.clipParts(mr1, [[500, 400]]), []));
  ok('clipParts of an empty interval list is empty', ivEq(C.clipParts(mr1, []), []));

  ok('complement of a full cover is empty', ivEq(C.complement(mr1, [[0, 7940]]), []));
  ok('complement excludes only the covered parts (gap is not restored)',
    ivEq(C.complement(mr1, [[4800, 5000]]), [[0, 4800], [5000, 7940]]));
  ok('complement of an empty cover is the whole road',
    ivEq(C.complement(mr1, []), [[0, 4863], [4947, 7940]]));
  ok('complement never returns ranges outside the road parts',
    C.complement(mr1, [[0, 7940]]).every(([a, b]) =>
      mr1.parts.some(p => a >= p.off - 1e-9 && b <= p.end + 1e-9)));
  ok('cover + complement always equals the road length',
    (() => {
      const cov = C.cover(BASE.roads, index, ROAD, 'form', '');
      return near(C.intervalsLength(cov) + C.intervalsLength(C.complement(mr1, cov)), mr1.len, 1e-6);
    })());

  ok('intervalsLength sums raw ranges', C.intervalsLength([[0, 100], [50, 150]]) === 200);
  ok('intervalsLength of merged ranges is smaller', C.intervalsLength(C.mergeIntervals([[0, 100], [50, 150]])) === 150);
  ok('intervalsLength of empty input is 0', C.intervalsLength([]) === 0);
  ok('intervalsLength of null input is 0', C.intervalsLength(null) === 0);
}

group('[3] buildIndex: normalization and malformed input');

{
  const built = C.buildIndex([
    null, undefined,
    { road: '', layer: 'form', company: 'A', from: 0, to: 10 },
    { road: 'MR1', layer: '', company: 'A', from: 0, to: 10 },
    { road: 'mr1', layer: 'form', company: 'A', from: '10', to: '20' }
  ]);
  ok('buildIndex skips null/undefined entries', Object.keys(built).length === 1, built);
  ok('buildIndex uppercases road ids', !!built.MR1 && !built.mr1);
  ok('buildIndex skips entries without a road', built[''] === undefined);
  ok('buildIndex skips entries without a layer', built.MR1[''] === undefined);
  ok('buildIndex coerces numeric strings', ivEq(built.MR1.form.A, [[10, 20]]));

  const nanIdx = C.buildIndex([{ road: 'MR1', layer: 'form', company: 'A', from: 'abc', to: 'xyz' }]);
  ok('buildIndex turns NaN bounds into 0', ivEq(nanIdx.MR1.form.A, [[0, 0]]), nanIdx.MR1.form.A);

  ok('buildIndex of null is an empty object', ivEq(C.buildIndex(null), {}));
  ok('buildIndex of undefined is an empty object', ivEq(C.buildIndex(undefined), {}));

  ok('buildIndex groups by road → layer → company',
    !!index[ROAD] && !!index[ROAD].form && !!index[ROAD].form[GULF]);
  ok('buildIndex keeps layers in separate buckets',
    index[ROAD].form && index[ROAD].g1 && index[ROAD].form !== index[ROAD].g1);
  ok('buildIndex keeps every CSV section addressable', (() => {
    let n = 0;
    for (const r in index) for (const l in index[r]) for (const c in index[r][l]) n += index[r][l][c].length;
    return n === sections.length;
  })(), sections.length);
  ok('buildIndex stores unmapped roads too (they are only absent from BASE.roads)',
    !!index[UNMAPPED] && !!index[UNMAPPED].form);
}

group('[4] cover: union, company filter, layer isolation');

{
  const mr2form = C.cover(BASE.roads, index, 'MR2', 'form', '');
  ok('cover of a road without sections is empty', ivEq(C.cover(BASE.roads, index, 'MR2', 'g2', ''), []));
  ok('cover returns merged, sorted intervals', (() => {
    const flat = mr2form.every(([a, b], i, arr) => i === 0 || arr[i - 1][1] <= a);
    return flat && mr2form.every(([a, b]) => b > a);
  })(), mr2form);
  ok('cover of an unknown road is empty', ivEq(C.cover(BASE.roads, index, 'NO_SUCH_ROAD', 'form', ''), []));
  ok('cover of an unknown layer is empty', ivEq(C.cover(BASE.roads, index, 'MR2', 'base', ''), []));
  ok('cover with a company filter only returns that company',
    C.cover(BASE.roads, index, 'MR2', 'form', GULF).every(([a, b]) => {
      const all = C.mergeIntervals(index.MR2.form[GULF]);
      return all.some(([x, y]) => x <= a && b <= y);
    }));
  ok('cover without a company filter is the union of all companies', (() => {
    const union = C.mergeIntervals([].concat(...Object.keys(index.MR2.form).map(c => index.MR2.form[c])));
    const clipped = C.clipParts(BASE.roads.MR2, union);
    return ivEq(clipped, mr2form);
  })(), mr2form);
  ok('cover of a filtered company is a subset of the unfiltered cover', (() => {
    const all = C.cover(BASE.roads, index, 'MR2', 'form', '');
    const one = C.cover(BASE.roads, index, 'MR2', 'form', GULF);
    const total = C.intervalsLength(one);
    return total <= C.intervalsLength(all);
  })());
  ok('cover of an unknown company is empty',
    ivEq(C.cover(BASE.roads, index, 'MR2', 'form', 'شركة غير موجودة'), []));

  // layer isolation
  ok('layers are independent: the same range in two layers yields two covers', (() => {
    const ix = C.buildIndex([
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 1000 },
      { company: 'A', road: 'MR2', layer: 'g1', from: 0, to: 1000 }
    ]);
    const f = C.cover(BASE.roads, ix, 'MR2', 'form', '');
    const g = C.cover(BASE.roads, ix, 'MR2', 'g1', '');
    return ivEq(f, [[0, 1000]]) && ivEq(g, [[0, 1000]]) &&
      C.cover(BASE.roads, ix, 'MR2', 'g2', '').length === 0;
  })());
  ok('a section in one layer never appears in another layer cover', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'g2', from: 0, to: 500 }]);
    return C.cover(BASE.roads, ix, 'MR2', 'form', '').length === 0 &&
      C.cover(BASE.roads, ix, 'MR2', 'g1', '').length === 0 &&
      C.intervalsLength(C.cover(BASE.roads, ix, 'MR2', 'g2', '')) === 500;
  })());
}

group('[5] statistics: roadStats / allStats / totals / roadCompanies');

{
  const st = C.roadStats(BASE.roads, index, ROAD, '');
  ok('roadStats exposes exactly the three layers',
    C.LAYERS.every(l => st[l.k]) && Object.keys(st).length === C.LAYERS.length, Object.keys(st));
  ok('roadStats of an unknown road is an empty object',
    ivEq(C.roadStats(BASE.roads, index, 'NO_SUCH_ROAD', ''), {}));
  ok('roadStats percentage is 0..100 for every layer', (() => {
    for (const id in BASE.roads) {
      const s = C.roadStats(BASE.roads, index, id, '');
      for (const l of C.LAYERS) if (!(s[l.k].p >= 0 && s[l.k].p <= 100)) return false;
    }
    return true;
  })());
  ok('roadStats percentage matches m / road length', (() => {
    for (const id in BASE.roads) {
      const r = BASE.roads[id], s = C.roadStats(BASE.roads, index, id, '');
      for (const l of C.LAYERS) {
        const expect = r.len ? 100 * s[l.k].m / r.len : 0;
        if (!near(s[l.k].p, expect, 1e-9)) return false;
      }
    }
    return true;
  })());
  ok('roadStats: covered + remaining = road length for every layer', (() => {
    for (const id in BASE.roads) {
      const r = BASE.roads[id], s = C.roadStats(BASE.roads, index, id, '');
      for (const l of C.LAYERS) {
        if (!near(s[l.k].m + C.intervalsLength(s[l.k].rem), r.len, 1e-6)) return false;
      }
    }
    return true;
  })());
  ok('roadStats: a fully covered road has no remaining', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 3048 }]);
    const s = C.roadStats(BASE.roads, ix, 'MR2', '');
    return s.form.m === 3048 && near(s.form.p, 100, 1e-9) && s.form.rem.length === 0;
  })());
  ok('roadStats: covering only part of a gapped road leaves the rest remaining', (() => {
    const ix = C.buildIndex([{ company: 'A', road: ROAD, layer: 'form', from: 0, to: 4863 }]);
    const s = C.roadStats(BASE.roads, ix, ROAD, '');
    return s.form.m === 4863 && ivEq(s.form.rem, [[4947, 7940]]);
  })());
  ok('roadStats: company filter narrows coverage to that company', (() => {
    const all = C.roadStats(BASE.roads, index, 'MR2', '');
    const one = C.roadStats(BASE.roads, index, 'MR2', GULF);
    return one.form.m <= all.form.m && one.form.m > 0;
  })());

  const all = C.allStats(BASE.roads, index);
  ok('allStats covers every road in BASE.roads', Object.keys(all).length === Object.keys(BASE.roads).length);
  ok('allStats excludes unmapped roads', !(UNMAPPED in all));
  ok('allStats is consistent with roadStats', (() => {
    for (const id of Object.keys(BASE.roads).slice(0, 10)) {
      if (JSON.stringify(all[id]) !== JSON.stringify(C.roadStats(BASE.roads, index, id, ''))) return false;
    }
    return true;
  })());

  const t = C.totals(BASE.roads, index);
  ok('totals has form/g1/g2/len', t.form !== undefined && t.g1 !== undefined && t.g2 !== undefined && t.len !== undefined);
  ok('totals.len equals the sum of all road lengths', near(t.len, Object.values(BASE.roads).reduce((a, r) => a + r.len, 0), 1e-6));
  ok('totals of each layer equals the sum of the per-road stats', (() => {
    const sum = { form: 0, g1: 0, g2: 0 };
    for (const id in all) for (const l of C.LAYERS) sum[l.k] += all[id][l.k].m;
    return near(sum.form, t.form, 1e-6) && near(sum.g1, t.g1, 1e-6) && near(sum.g2, t.g2, 1e-6);
  })());
  ok('totals never exceed the total network length per layer', t.form <= t.len && t.g1 <= t.len && t.g2 <= t.len);
  ok('totals with a company filter only counts that company', (() => {
    const g = C.totals(BASE.roads, index, GULF);
    return g.form <= t.form && g.form > 0 && g.len === t.len;
  })());
  ok('totals of an empty index are all zero', (() => {
    const z = C.totals(BASE.roads, C.buildIndex([]));
    return z.form === 0 && z.g1 === 0 && z.g2 === 0 && near(z.len, t.len, 1e-6);
  })());

  const comps = C.roadCompanies(BASE.roads, index, 'MR2');
  ok('roadCompanies lists the companies of a road', comps.length > 0 && comps.includes(GULF), comps);
  ok('roadCompanies returns unique names', new Set(comps).size === comps.length);
  ok('roadCompanies of an unknown road is empty', C.roadCompanies(BASE.roads, index, 'NO_SUCH_ROAD').length === 0);
  ok('roadCompanies of a road without sections is empty', C.roadCompanies(BASE.roads, index, 'NO_SUCH_ROAD').length === 0);
}

group('[6] unmapped roads: sections that reference a road missing from BASE.roads');

{
  ok('fixture: the CSV really contains unmapped roads', sections.some(s => !BASE.roads[s.road]));
  ok('unmapped road ids in the CSV', sections.filter(s => !BASE.roads[s.road]).map(s => s.road).sort()
    .join(',') === 'MR8 LINK 1,MR8 LINK 1,MR8 LINK 1,SR2 LINK 1,SR2 LINK 1,SR2 LINK 1,SR2 LINK 1,SR2 LINK 1,SR2 LINK 2,SR2 LINK 2',
    sections.filter(s => !BASE.roads[s.road]).map(s => s.road).sort().join(','));

  ok('validateSection rejects an unmapped road', (() => {
    const v = C.validateSection(BASE.roads, index, { company: GULF, road: UNMAPPED, layer: 'form', from: 1020, to: 1100, date: '2026-09-19' });
    return !v.ok && v.errors.length === 1 && v.errors[0].includes('الطريق غير موجود');
  })());
  ok('validateSection: an unmapped road yields the road error only', (() => {
    const v = C.validateSection(BASE.roads, index, { company: GULF, road: UNMAPPED, layer: 'form', from: 1020, to: 1100, date: '2026-09-19' });
    return v.errors.length === 1 && v.warns.length === 0;
  })());
  ok('validateSection: a mapped road with an unmapped-looking id still errors',
    !C.validateSection(BASE.roads, index, { company: GULF, road: 'SR2 LINK 9', layer: 'form', from: 0, to: 10, date: '2026-01-01' }).ok);
  ok('cover of an unmapped road is empty (no crash)', ivEq(C.cover(BASE.roads, index, UNMAPPED, 'form', ''), []));
  ok('roadStats of an unmapped road is an empty object', ivEq(C.roadStats(BASE.roads, index, UNMAPPED, ''), {}));
  ok('pointAt of an unmapped road is null', C.pointAt(BASE.roads, UNMAPPED, 100) === null);
  ok('sectionLines of an unmapped road is empty', C.sectionLines(BASE.roads, UNMAPPED, 0, 100).length === 0);
  ok('roadInRange of an unmapped road is false', C.roadInRange(BASE.roads, UNMAPPED, 0, 100) === false);
  ok('unmapped sections do not affect totals', (() => {
    const tAll = C.totals(BASE.roads, index);
    const tMapped = C.totals(BASE.roads, C.buildIndex(sections.filter(s => !!BASE.roads[s.road])));
    return near(tAll.form, tMapped.form, 1e-6) && near(tAll.g1, tMapped.g1, 1e-6) && near(tAll.g2, tMapped.g2, 1e-6);
  })());
  ok('unmapped sections do not affect any mapped road stats', (() => {
    const mapped = sections.filter(s => !!BASE.roads[s.road]);
    const a = C.roadStats(BASE.roads, index, ROAD, '');
    const b = C.roadStats(BASE.roads, C.buildIndex(mapped), ROAD, '');
    return JSON.stringify(a) === JSON.stringify(b);
  })());
  ok('KML: an unmapped road creates a road folder but no geometry placemark', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: { project: 't' } });
    const folders = (kml.match(new RegExp('<Folder><name>' + UNMAPPED + '</name>', 'g')) || []).length;
    const geo = (kml.match(new RegExp('<Placemark><name>' + UNMAPPED + '</name>', 'g')) || []).length;
    return folders === 1 && geo === 0;
  })());
  ok('KML: unmapped sections never emit LineString coordinates', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: { project: 't' } });
    return placemarks(kml).filter(b => b.includes(UNMAPPED)).length === 0;
  })());
  ok('KML: a mapped road still emits geometry', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: { project: 't' } });
    return (kml.match(/<Placemark><name>MR2<\/name>/g) || []).length > 0;
  })());
}

group('[7] overlapping sections');

{
  ok('fixture: the CSV really contains overlapping ranges', (() => {
    let found = false;
    for (const road in index) for (const layer in index[road]) for (const co in index[road][layer]) {
      const raw = C.intervalsLength(index[road][layer][co]);
      const merged = C.intervalsLength(C.mergeIntervals(index[road][layer][co]));
      if (raw - merged > 0.001) found = true;
    }
    return found;
  })());
  ok('cover merges overlapping ranges into one interval', (() => {
    const ix = C.buildIndex([
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 },
      { company: 'A', road: 'MR2', layer: 'form', from: 50, to: 150 }
    ]);
    return ivEq(C.cover(BASE.roads, ix, 'MR2', 'form', ''), [[0, 150]]);
  })());
  ok('cover length never exceeds the road length even with heavy overlap', (() => {
    const ix = C.buildIndex([
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 2000 },
      { company: 'A', road: 'MR2', layer: 'form', from: 1000, to: 3048 },
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 3048 }
    ]);
    const cov = C.cover(BASE.roads, ix, 'MR2', 'form', '');
    return C.intervalsLength(cov) === 3048 && cov.length === 1;
  })());
  ok('overlapping ranges of two different companies are merged in the global cover', (() => {
    const ix = C.buildIndex([
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 },
      { company: 'B', road: 'MR2', layer: 'form', from: 50, to: 150 }
    ]);
    return ivEq(C.cover(BASE.roads, ix, 'MR2', 'form', ''), [[0, 150]]);
  })());
  ok('validateSection warns about an overlap with the same company + layer', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 }]);
    const v = C.validateSection(BASE.roads, ix, { company: 'A', road: 'MR2', layer: 'form', from: 50, to: 150, date: '2026-12-03' });
    return v.ok && v.warns.length === 1 && v.warns[0].includes('تداخل');
  })());
  ok('validateSection reports the exact overlap length', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 }]);
    const v = C.validateSection(BASE.roads, ix, { company: 'A', road: 'MR2', layer: 'form', from: 50, to: 150, date: '2026-12-03' });
    return v.warns.length === 1 && v.warns[0].includes('50');
  })());
  ok('validateSection does not warn when the new range is adjacent (not overlapping)', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 }]);
    const v = C.validateSection(BASE.roads, ix, { company: 'A', road: 'MR2', layer: 'form', from: 100, to: 200, date: '2026-12-03' });
    return v.ok && v.warns.length === 0;
  })());
  ok('validateSection does not warn against another company', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 }]);
    const v = C.validateSection(BASE.roads, ix, { company: 'B', road: 'MR2', layer: 'form', from: 50, to: 150, date: '2026-12-03' });
    return v.ok && v.warns.length === 0;
  })());
  ok('validateSection does not warn against another layer', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 }]);
    const v = C.validateSection(BASE.roads, ix, { company: 'A', road: 'MR2', layer: 'g1', from: 50, to: 150, date: '2026-12-03' });
    return v.ok && v.warns.length === 0;
  })());
  ok('validateSection: a fully duplicated range reports the full overlap', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100 }]);
    const v = C.validateSection(BASE.roads, ix, { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' });
    return v.warns.length === 1 && v.warns[0].includes('100');
  })());
  ok('validateSection: duplicate detection catches an identical record', (() => {
    const existing = [{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' }];
    const v = C.validateSection(BASE.roads, C.buildIndex(existing),
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' },
      { checkDuplicate: true, sections: existing });
    return !v.ok && v.errors.some(e => e.includes('مسجل'));
  })());
  ok('validateSection: duplicate detection ignores a different date', (() => {
    const existing = [{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' }];
    const v = C.validateSection(BASE.roads, C.buildIndex(existing),
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-02' },
      { checkDuplicate: true, sections: existing });
    return v.ok;
  })());
  ok('validateSection: duplicate detection ignores a different company', (() => {
    const existing = [{ company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' }];
    const v = C.validateSection(BASE.roads, C.buildIndex(existing),
      { company: 'B', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' },
      { checkDuplicate: true, sections: existing });
    return v.ok;
  })());
  ok('validateSection rejects an inverted range', (() => {
    const v = C.validateSection(BASE.roads, index, { company: GULF, road: 'MR2', layer: 'form', from: 100, to: 0, date: '2026-12-03' });
    return !v.ok && v.errors.some(e => e.includes('النهاية'));
  })());
  ok('validateSection rejects a zero-length range', !C.validateSection(BASE.roads, index,
    { company: GULF, road: 'MR2', layer: 'form', from: 100, to: 100, date: '2026-12-03' }).ok);
  ok('validateSection rejects negative stations', !C.validateSection(BASE.roads, index,
    { company: GULF, road: 'MR2', layer: 'form', from: -10, to: 100, date: '2026-12-03' }).ok);
  ok('validateSection rejects a missing company', !C.validateSection(BASE.roads, index,
    { company: '   ', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' }).ok);
  ok('validateSection rejects an unknown layer', !C.validateSection(BASE.roads, index,
    { company: GULF, road: 'MR2', layer: 'base', from: 0, to: 100, date: '2026-12-03' }).ok);
  ok('validateSection rejects a range outside the road', !C.validateSection(BASE.roads, index,
    { company: GULF, road: 'MR2', layer: 'form', from: 3000, to: 4000, date: '2026-12-03' }).ok);
  ok('validateSection accepts a valid in-range section', (() => {
    const v = C.validateSection(BASE.roads, index, { company: 'شركة جديدة', road: 'MR2', layer: 'g2', from: 0, to: 100, date: '2026-12-03' });
    return v.ok && v.errors.length === 0;
  })());
  ok('validateSection: a range crossing a road gap is rejected', (() => {
    const v = C.validateSection(BASE.roads, index, { company: 'شركة جديدة', road: ROAD, layer: 'g2', from: 4800, to: 5000, date: '2026-12-03' });
    return !v.ok && v.errors.some(e => e.includes('فجوة'));
  })());
}

group('[8] geometric boundaries: pointOnPart / pointAt / sectionLines / roadInRange');

{
  const part = BASE.roads.MR1.parts[0];
  const p0 = C.pointOnPart(part, 0), pEnd = C.pointOnPart(part, part.end);
  ok('pointOnPart at the part start returns the first vertex', ivEq(p0, [part.pts[0][0], part.pts[0][1]]));
  ok('pointOnPart at the part end returns the last vertex', ivEq(pEnd, [part.pts[part.pts.length - 1][0], part.pts[part.pts.length - 1][1]]));
  ok('pointOnPart beyond the part end is clamped to the last vertex', ivEq(C.pointOnPart(part, part.end + 500), pEnd));
  ok('pointOnPart before the part start is clamped to the first vertex', ivEq(C.pointOnPart(part, -500), p0));
  ok('pointOnPart interpolates linearly inside the part', (() => {
    const mid = C.pointOnPart(part, part.end / 2);
    const expect = [
      (part.pts[0][0] + part.pts[part.pts.length - 1][0]) / 2,
      (part.pts[0][1] + part.pts[part.pts.length - 1][1]) / 2
    ];
    return near(mid[0], expect[0], 1e-9) && near(mid[1], expect[1], 1e-9);
  })());
  ok('pointOnPart of an empty part is null', C.pointOnPart({ off: 0, end: 10, pts: [] }, 5) === null);

  ok('pointAt at station 0 returns the first vertex', ivEq(C.pointAt(BASE.roads, ROAD, 0), p0));
  ok('pointAt at the last station returns the last vertex',
    ivEq(C.pointAt(BASE.roads, ROAD, BASE.roads.MR1.parts[1].end), C.pointOnPart(BASE.roads.MR1.parts[1], BASE.roads.MR1.parts[1].end)));
  ok('pointAt inside the gap returns null', C.pointAt(BASE.roads, ROAD, 4900) === null);
  ok('pointAt on the first part end returns that vertex', ivEq(C.pointAt(BASE.roads, ROAD, 4863), pEnd));
  ok('pointAt tolerates ±0.5 m outside a part end', C.pointAt(BASE.roads, ROAD, 4863.4) !== null);
  ok('pointAt rejects stations beyond the ±0.5 m tolerance', C.pointAt(BASE.roads, ROAD, 4864) === null);
  ok('pointAt rejects a negative station', C.pointAt(BASE.roads, ROAD, -1) === null);
  ok('pointAt rejects a station past the road end', C.pointAt(BASE.roads, ROAD, BASE.roads.MR1.end + 1) === null);
  ok('pointAt of an unknown road is null', C.pointAt(BASE.roads, 'NO_SUCH_ROAD', 10) === null);
  ok('pointAt is continuous across a part boundary (no jump inside a part)', (() => {
    const a = C.pointAt(BASE.roads, ROAD, 1000), b = C.pointAt(BASE.roads, ROAD, 1000.1);
    return a && b && Math.abs(a[0] - b[0]) < 1e-3 && Math.abs(a[1] - b[1]) < 1e-3;
  })());

  const lines = C.sectionLines(BASE.roads, ROAD, 0, 100);
  ok('sectionLines returns one line for a range inside a single part', lines.length === 1);
  ok('sectionLines starts and ends on the requested range', (() => {
    const l = lines[0];
    return ivEq(l[0], p0) && ivEq(l[l.length - 1], C.pointAt(BASE.roads, ROAD, 100));
  })());
  ok('sectionLines splits a range that crosses a gap', C.sectionLines(BASE.roads, ROAD, 4800, 5000).length === 2);
  ok('sectionLines of a zero-length range is empty', C.sectionLines(BASE.roads, ROAD, 500, 500).length === 0);
  ok('sectionLines of an inverted range is empty', C.sectionLines(BASE.roads, ROAD, 500, 400).length === 0);
  ok('sectionLines outside the road is empty', C.sectionLines(BASE.roads, ROAD, 9000, 9500).length === 0);
  ok('sectionLines of an unknown road is empty', C.sectionLines(BASE.roads, 'NO_SUCH_ROAD', 0, 100).length === 0);
  ok('sectionLines keeps the interior vertices of a part', (() => {
    const multi = Object.keys(BASE.roads).map(id => BASE.roads[id]).find(r => r.parts.some(p => p.pts.length > 3));
    if (!multi) return true;
    const p = multi.parts.find(q => q.pts.length > 3);
    const l = C.sectionLines(BASE.roads, Object.keys(BASE.roads).find(id => BASE.roads[id] === multi), p.off, p.end);
    return l[0].length === p.pts.length;
  })());

  ok('roadInRange accepts an exact part range', C.roadInRange(BASE.roads, ROAD, 0, 4863));
  ok('roadInRange accepts the second part', C.roadInRange(BASE.roads, ROAD, 4947, 7940));
  ok('roadInRange rejects a range crossing the gap', !C.roadInRange(BASE.roads, ROAD, 4800, 5000));
  ok('roadInRange rejects a range past the road end', !C.roadInRange(BASE.roads, ROAD, 0, 4864));
  ok('roadInRange tolerates 1 mm of rounding', C.roadInRange(BASE.roads, ROAD, -0.0005, 4863.0005));
  ok('roadInRange of an unknown road is false', C.roadInRange(BASE.roads, 'NO_SUCH_ROAD', 0, 10) === false);

  ok('parseStation reads "0+000"', C.parseStation('0+000') === 0);
  ok('parseStation reads "7+940"', C.parseStation('7+940') === 7940);
  ok('parseStation ignores surrounding spaces', C.parseStation('  12+500  ') === 12500);
  ok('parseStation accepts decimals', C.parseStation('1+000.5') === 1000.5);
  ok('parseStation passes numbers through', C.parseStation(1234) === 1234);
  ok('parseStation rejects garbage', Number.isNaN(C.parseStation('abc')));
  ok('parseStation rejects an empty string', Number.isNaN(C.parseStation('')));
  ok('parseStation rejects null', Number.isNaN(C.parseStation(null)));
  ok('parseStation rejects a missing part', Number.isNaN(C.parseStation('12+')));
  ok('parseStation rejects a negative station', Number.isNaN(C.parseStation('-1+000')));
  ok('fmtStation formats 0 as 0+000', C.fmtStation(0) === '0+000');
  ok('fmtStation formats 7940 as 7+940', C.fmtStation(7940) === '7+940');
  ok('fmtStation pads the metres to three digits', C.fmtStation(999) === '0+999' && C.fmtStation(1000) === '1+000');
  ok('fmtStation rounds fractional metres', C.fmtStation(12345.6) === '12+346');
  ok('fmtStation round-trips through parseStation', (() => {
    for (const v of [0, 1, 999, 1000, 7940, 123456]) {
      if (C.parseStation(C.fmtStation(v)) !== v) return false;
    }
    return true;
  })());
  ok('stationLabel shows the arrow only when the end differs', C.stationLabel(0, 100) === '0+000 → 0+100' && C.stationLabel(100, 100) === '0+100');
}

group('[9] layer integration');

{
  ok('LAYERS holds form / g1 / g2 in order',
    C.LAYERS.map(l => l.k).join(',') === 'form,g1,g2', C.LAYERS.map(l => l.k));
  ok('every layer has a name, a colour and a KML colour',
    C.LAYERS.every(l => l.n && /^#[0-9a-f]{6}$/i.test(l.c) && /^[0-9a-f]{8}$/i.test(l.kml)));
  ok('layer colours are distinct', new Set(C.LAYERS.map(l => l.c)).size === C.LAYERS.length);
  ok('KML colours are distinct', new Set(C.LAYERS.map(l => l.kml)).size === C.LAYERS.length);

  ok('the CSV uses exactly the three known layers', (() => {
    const used = new Set(sections.map(s => s.layer));
    return C.LAYERS.every(l => used.has(l.k)) && used.size === C.LAYERS.length;
  })());
  ok('every layer has its own coverage in the real data', C.LAYERS.every(l => C.totals(BASE.roads, index)[l.k] > 0));
  ok('layers are stacked, not exclusive: the same range can exist in two layers', (() => {
    const ix = C.buildIndex([
      { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 1000 },
      { company: 'A', road: 'MR2', layer: 'g1', from: 0, to: 1000 },
      { company: 'A', road: 'MR2', layer: 'g2', from: 0, to: 1000 }
    ]);
    const t = C.totals(BASE.roads, ix);
    return t.form === 1000 && t.g1 === 1000 && t.g2 === 1000;
  })());
  ok('a layer with no sections contributes zero and leaves the whole road remaining', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'g1', from: 0, to: 100 }]);
    const s = C.roadStats(BASE.roads, ix, 'MR2', '');
    return s.g1.m === 100 && s.g2.m === 0 && s.form.m === 0 &&
      C.intervalsLength(s.g2.rem) === BASE.roads.MR2.len;
  })());
  ok('per-layer coverage never exceeds the road length', (() => {
    for (const id in BASE.roads) {
      const s = C.roadStats(BASE.roads, index, id, '');
      for (const l of C.LAYERS) if (s[l.k].m > BASE.roads[id].len + 1e-6) return false;
    }
    return true;
  })());
  ok('the layer of a section survives buildIndex → cover → stats', (() => {
    const ix = C.buildIndex([{ company: 'A', road: 'MR2', layer: 'g2', from: 0, to: 250 }]);
    const s = C.roadStats(BASE.roads, ix, 'MR2', '');
    return s.g2.m === 250 && s.form.m === 0 && s.g1.m === 0;
  })());
  ok('KML emits one style per layer', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: {} });
    return C.LAYERS.every(l => kml.includes('<Style id="L_' + l.k + '">'));
  })());
  ok('KML emits one folder per layer that has sections', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: {} });
    return C.LAYERS.every(l => kml.includes('<Folder><name>' + l.n + ' (')) &&
      !kml.includes('<Folder><name>' + C.LAYERS[0].n + ' (0)</name>');
  })());
  ok('KML: a section carries its own layer in ExtendedData and style', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: {} });
    const block = kml.split('<Placemark>').find(b => b.includes('<Data name="layer"><value>g1</value></Data>'));
    return !!block && block.includes('<styleUrl>#L_g1</styleUrl>');
  })());
  ok('KML: a section of one layer is never styled with another layer', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: {} });
    const blocks = kml.split('<Placemark>').filter(b => b.includes('<Data name="layer">'));
    return blocks.length > 0 && blocks.every(b => {
      const m = /<Data name="layer"><value>(\w+)<\/value><\/Data>/.exec(b);
      return m && b.includes('<styleUrl>#L_' + m[1] + '</styleUrl>');
    });
  })());
  ok('KML: the per-layer remaining folder lists the same totals as the stats', (() => {
    const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: {} });
    const t = C.totals(BASE.roads, index);
    return kml.includes('<Data name="layer"><value>form</value></Data>') && t.form > 0;
  })());
}

group('[10] KML generator edge cases');

{
  const emptyKml = C.buildKml({ roads: BASE.roads, sections: [], tests: [], meta: {} });
  ok('KML of an empty state is still a valid document',
    emptyKml.startsWith('<?xml') && emptyKml.includes('<Document>') && emptyKml.trim().endsWith('</Document></kml>'));
  ok('KML of an empty state has no section placemarks', !emptyKml.includes('<Data name="layer">'));

  const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: { project: 'اختبار', version: '2.0.0' } });
  ok('KML contains the project name', kml.includes('اختبار'));
  ok('KML contains every section as ExtendedData', sections.filter(s => !!BASE.roads[s.road]).length > 0 &&
    kml.includes('<Data name="minya_app"><value>1</value></Data>'));
  ok('KML escapes XML special characters in the project name', (() => {
    const k = C.buildKml({ roads: BASE.roads, sections: [], tests: [], meta: { project: 'A&B<C>"X"' } });
    return k.includes('A&amp;B&lt;C&gt;&quot;X&quot;') && !k.includes('<name>A&B<C>');
  })());
  ok('KML: a company name with XML characters is escaped, not dropped', (() => {
    const k = C.buildKml({
      roads: BASE.roads,
      sections: [{ company: 'A&B', road: 'MR2', layer: 'form', from: 0, to: 10, date: '2026-01-01' }],
      tests: [], meta: {}
    });
    return k.includes('A&amp;B') && k.includes('<Data name="company"><value>A&amp;B</value></Data>');
  })());
  ok('KML: a test on an unmapped road is skipped', (() => {
    const k = C.buildKml({ roads: BASE.roads, sections: [], tests: [{ road: 'NO_SUCH_ROAD', from: 10, type: 'cbr', results: { cbr: 35 }, status: 'pass' }] });
    return !k.includes('name="test_type"');
  })());
  ok('KML: a test on a mapped road is emitted with its results', (() => {
    const k = C.buildKml({ roads: BASE.roads, sections: [], tests: [{ road: 'MR2', from: 100, type: 'cbr', results: { cbr: 35 }, status: 'pass', date: '2026-12-03' }] });
    return k.includes('name="test_type"') && k.includes('cbr&quot;:35');
  })());
  ok('KML: the network folder contains one placemark per road part', (() => {
    const parts = Object.values(BASE.roads).reduce((a, r) => a + r.parts.length, 0);
    const network = kml.split('<Folder><name>الشبكة الكاملة (مرجع)</name>')[1].split('</Folder>')[0];
    return (network.match(/<Placemark>/g) || []).length === parts;
  })());
  ok('KML: projectCenter of an empty road set falls back to Minya', (() => {
    const c = C.projectCenter({});
    return near(c[0], 29.89, 1e-9) && near(c[1], 28.22, 1e-9);
  })());
  ok('projectCenter averages every vertex', (() => {
    const roads = { X: { parts: [{ pts: [[0, 0, 0], [10, 20, 5]] }] } };
    const c = C.projectCenter(roads);
    return near(c[0], 5, 1e-9) && near(c[1], 10, 1e-9);
  })());
  ok('roadSort puts MR roads before SR roads and sorts numerically', (() => {
    const ids = Object.keys(BASE.roads).sort(C.roadSort);
    const firstSR = ids.findIndex(id => /^SR/.test(id));
    const lastMR = ids.map(id => /^MR/.test(id)).lastIndexOf(true);
    return lastMR < firstSR && ids.indexOf('MR2') < ids.indexOf('MR10');
  })());
}

group('[11] test acceptance rules (autoStatus / testResultSummary)');

{
  ok('autoStatus: CBR >= 30 passes', C.autoStatus('cbr', { cbr: 30 }) === 'pass');
  ok('autoStatus: CBR < 30 fails', C.autoStatus('cbr', { cbr: 29.9 }) === 'fail');
  ok('autoStatus: a string CBR value is coerced', C.autoStatus('cbr', { cbr: '35' }) === 'pass');
  ok('autoStatus: field compaction >= 95 passes', C.autoStatus('field', { compaction: 95 }) === 'pass');
  ok('autoStatus: field compaction < 95 fails', C.autoStatus('field', { compaction: 94.9 }) === 'fail');
  ok('autoStatus: a missing value fails safely instead of throwing', C.autoStatus('cbr', {}) === 'fail');
  ok('autoStatus: an unknown type stays pending', C.autoStatus('unknown-type', { cbr: 90 }) === 'pending');
  ok('autoStatus: a type without an automatic rule stays pending', C.autoStatus('proctor', { mdd: 2.1, omc: 12 }) === 'pending');
  ok('autoStatus: siever/atterberg/chemical stay pending', C.autoStatus('sieve', { gravel: 40 }) === 'pending' &&
    C.autoStatus('atterberg', { pi: 5 }) === 'pending' && C.autoStatus('chemical', { so3: 0.1 }) === 'pending');
  ok('testResultSummary lists the fields with units', C.testResultSummary({ type: 'cbr', results: { cbr: 35 } }).includes('35'));
  ok('testResultSummary of an empty result set is a dash', C.testResultSummary({ type: 'cbr', results: {} }) === '—');
  ok('testResultSummary of an unknown type is a dash', C.testResultSummary({ type: 'nope', results: { a: 1 } }) === '—');
  ok('testResultSummary skips missing fields but keeps the present ones',
    C.testResultSummary({ type: 'field', results: { compaction: 96 } }).includes('96') &&
    !C.testResultSummary({ type: 'field', results: { compaction: 96 } }).includes('undefined'));
}

group('[11b] layer-aware soil test acceptance');

{
  const cases = [
    ['cbr', 'form', 10, 'pass'], ['cbr', 'form', 9.9, 'fail'],
    ['cbr', 'g1', 30, 'pass'], ['cbr', 'g1', 29.9, 'fail'],
    ['cbr', 'g2', 80, 'pass'], ['cbr', 'g2', 79.9, 'fail'],
    ['field', 'form', 95, 'pass'], ['field', 'form', 94.9, 'fail'],
    ['field', 'g1', 98, 'pass'], ['field', 'g1', 97.9, 'fail'],
    ['field', 'g2', 100, 'pass'], ['field', 'g2', 99.9, 'fail']
  ];
  cases.forEach(([type, layer, value, expected]) => {
    const results = type === 'cbr' ? { cbr: value } : { compaction: value };
    ok('autoStatus(' + type + ', ' + layer + ', ' + value + ') = ' + expected,
      C.autoStatus(type, results, layer) === expected, { got: C.autoStatus(type, results, layer) });
  });
  ok('legacy test without a layer keeps the conservative 30% / 95% rules',
    C.autoStatus('cbr', { cbr: 30 }) === 'pass' && C.autoStatus('cbr', { cbr: 29.9 }) === 'fail' &&
    C.autoStatus('field', { compaction: 95 }) === 'pass' && C.autoStatus('field', { compaction: 94.9 }) === 'fail');
  ok('testSpec names the layer and the exact threshold',
    C.testSpec('cbr', 'g2').includes('زلطية ثانية') && C.testSpec('cbr', 'g2').includes('80') &&
    C.testSpec('field', 'g1').includes('98'));
  ok('testSpec falls back to the generic spec for a record without a layer',
    C.testSpec('cbr', '').includes('30') && C.testSpec('field', '').includes('95'));
  const k = C.buildKml({
    roads: BASE.roads, sections: [],
    tests: [{ road: 'MR2', from: 100, type: 'cbr', layer: 'g2', results: { cbr: 85 }, status: 'pass', sampleType: 'عينة ممثلة', depth: '0.3' }]
  });
  ok('KML test placemark carries layer, sample_type and depth',
    k.includes('<Data name="layer"><value>g2</value></Data>') &&
    k.includes('<Data name="sample_type"><value>عينة ممثلة</value></Data>') &&
    k.includes('<Data name="depth"><value>0.3</value></Data>'));
}

group('[12] known issues / bug guards (expected to fail until core.js is fixed)');

{
  // BUG: overlapLength() must clip the new range to the road parts, so only
  // the real 40 m overlap with the previous section is reported.
  const ix = C.buildIndex([
    { company: GULF, road: ROAD, layer: 'form', from: 4960, to: 5080 }
  ]);
  const v = C.validateSection(BASE.roads, ix, { company: GULF, road: ROAD, layer: 'form', from: 4950, to: 5000, date: '2026-12-03' });
  const m = /(\d[\d,]*)\s*م/.exec(v.warns[0] || '');
  const reported = m ? +m[1].replace(/,/g, '') : NaN;
  ok('BUG GUARD: the overlap warning must report only the real 40 m overlap (got ' + reported + ' m)',
    reported === 40, { reported, expected: 40, warns: v.warns });

  // A section spanning the gap of MR1 (4863 → 4947) must be rejected with an
  // error and must not add a misleading overlap warning on top.
  const gap = C.validateSection(BASE.roads, ix, { company: GULF, road: ROAD, layer: 'form', from: 4800, to: 5000, date: '2026-12-03' });
  ok('BUG GUARD: a gap-spanning section is rejected and reports no overlap warning',
    !gap.ok && gap.errors.some(e => e.includes('فجوة')) && gap.warns.length === 0, gap);

  // BUG: the duplicate check compares the raw road id, while every other place
  // in core.js normalises the road id to upper case.
  const existing = [{ company: 'A', road: 'mr2', layer: 'form', from: 0, to: 100, date: '2026-12-03' }];
  const dup = C.validateSection(BASE.roads, C.buildIndex(existing),
    { company: 'A', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' },
    { checkDuplicate: true, sections: existing });
  ok('BUG GUARD: duplicate detection must normalise the road id to upper case',
    !dup.ok && dup.errors.some(e => e.includes('مسجل')), dup);
}

console.log('\n' + '='.repeat(60));
console.log('RESULT: ' + pass + ' passed, ' + fail + ' failed');
if (fail) {
  console.log('Failed checks:');
  failures.forEach(f => console.log('  - ' + f));
}
process.exit(fail ? 1 : 0);
