/* اختبارات Node لمنطق core.js — شغّلها: node tools/test_core.js */
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const root = path.dirname(__dirname);
const sandbox = { window: {}, console, Date, Math, JSON, Intl };
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(path.join(root, 'app/assets/js/data.js'), 'utf8'), sandbox);
vm.runInContext(fs.readFileSync(path.join(root, 'app/assets/js/core.js'), 'utf8'), sandbox);
const C = sandbox.window.MinyaCore;
const BASE = sandbox.window.BASE;

let pass = 0, fail = 0;
function ok(name, cond, extra) {
  if (cond) { pass++; console.log('  ✅', name); }
  else { fail++; console.log('  ❌', name, extra == null ? '' : extra); }
}

console.log('\n[1] البيانات');
ok('46 طريقًا', Object.keys(BASE.roads).length === 46, Object.keys(BASE.roads).length);
ok('778 استلامًا', BASE.secs.length === 778, BASE.secs.length);
ok('7 صفوف شركات', BASE.comps.length === 7);
ok('3 طبقات', C.LAYERS.length === 3);

const sections = BASE.secs.map((s, i) => ({ id: 's' + i, company: s[0], road: s[1], layer: s[2], from: s[3], to: s[4], date: s[5], note: s[6], source: 'csv' }));
const idx = C.buildIndex(sections);
console.log('\n[2] الحسابات');
const mr1 = C.roadStats(BASE.roads, idx, 'MR1', '');
ok('MR1 فرمة > 0', mr1.form.m > 0, mr1.form.m);
ok('MR1 نسبة بين 0 و100', mr1.form.p >= 0 && mr1.form.p <= 100, mr1.form.p);
const t = C.totals(BASE.roads, idx);
ok('إجمالي الأطوال 154.1 كم', Math.abs(t.len / 1000 - 154.1161) < 0.01, t.len / 1000);
ok('إجمالي الفرمة > 100 كم', t.form > 100000, t.form);
ok('المتبقي + المنفذ = طول الطريق (MR2 form)',
  Math.abs(C.intervalsLength(mr1.form.cov) + C.intervalsLength(mr1.form.rem) - BASE.roads.MR1.len) < 1,
  [C.intervalsLength(mr1.form.cov), C.intervalsLength(mr1.form.rem), BASE.roads.MR1.len]);

console.log('\n[3] الاستيشنات والأجزاء');
ok('0+000 = 0', C.parseStation('0+000') === 0);
ok('7+940 = 7940', C.parseStation('7+940') === 7940);
ok('تنسيق 7940', C.fmtStation(7940) === '7+940', C.fmtStation(7940));
const p0 = C.pointAt(BASE.roads, 'MR1', 0);
const pEnd = C.pointAt(BASE.roads, 'MR1', 7940);
ok('نقطة بداية MR1', p0 && Math.abs(p0[0] - 29.877351) < 1e-6, p0);
ok('نقطة نهاية MR1', pEnd && Math.abs(pEnd[1] - 28.205986) < 1e-6, pEnd);
ok('فجوة MR1 لا تعطي نقطة', C.pointAt(BASE.roads, 'MR1', 4900) === null);
ok('مقطع MR1 جزءان', C.sectionLines(BASE.roads, 'MR1', 0, 7940).length === 2);

console.log('\n[4] التحقق من القطاعات');
const v1 = C.validateSection(BASE.roads, idx, { company: 'الخليج', road: 'MR2', layer: 'form', from: 0, to: 100, date: '2026-12-03' }, { checkDuplicate: true, sections });
ok('قطاع صحيح', v1.ok, v1.errors);
const v2 = C.validateSection(BASE.roads, idx, { company: 'الخليج', road: 'MR2', layer: 'form', from: 100, to: 0, date: '2026-12-03' });
ok('يرفض النهاية < البداية', !v2.ok);
const v3 = C.validateSection(BASE.roads, idx, { company: 'الخليج', road: 'MR1', layer: 'form', from: 4850, to: 4950, date: '2026-12-03' });
ok('يرفض الفجوة', !v3.ok, v3.errors);

console.log('\n[5] مولّد KMZ');
const kml = C.buildKml({ roads: BASE.roads, sections, tests: [], meta: { project: 'اختبار', version: '1.0.0' } });
ok('KML يبدأ بـ XML', kml.startsWith('<?xml'));
ok('KML يحتوي Document', kml.includes('<Document>'));
ok('عدد Placemarks > 800', (kml.match(/<Placemark>/g) || []).length > 800, (kml.match(/<Placemark>/g) || []).length);
ok('ExtendedData للقطاعات', kml.includes('name="company"') && kml.includes('name="layer"'));
ok('Folders الشركات', kml.includes('الخليج') && kml.includes('الأندلس'));
ok('اختبارات placemarks', C.buildKml({ roads: BASE.roads, sections: [], tests: [{ road: 'SR1', from: 100, type: 'cbr', results: { cbr: 35 }, status: 'pass', date: '2026-12-03' }] }).includes('name="test_type"'));
fs.writeFileSync(path.join(root, 'build/test_export.kml'), kml, 'utf8');
console.log('  📄 build/test_export.kml', (Buffer.byteLength(kml) / 1024).toFixed(0) + ' KB');

console.log('\n[6] أداء');
const t0 = Date.now();
for (let i = 0; i < 20; i++) C.allStats(BASE.roads, idx);
console.log('  20× allStats:', Date.now() - t0, 'ms');
ok('حساب كل الطرق < 500ms', Date.now() - t0 < 500);

console.log('\nالنتيجة:', pass, 'نجح /', fail, 'فشل');
process.exit(fail ? 1 : 0);
