/* ============================================================
   core.js — منطق المشروع النقي (بدون DOM) — قابل للاختبار بـ Node
   البيانات: 46 طريقًا، 778 استلامًا، 3 طبقات، 5 شركات
   ============================================================ */
(function (global) {
  'use strict';

  const LAYERS = [
    { k: 'form', n: 'الفرمة', c: '#ff8000', kml: 'ff0080ff' },
    { k: 'g1', n: 'زلطية أولى', c: '#ffd700', kml: 'ff00d7ff' },
    { k: 'g2', n: 'زلطية ثانية', c: '#22c55e', kml: 'ff00b050' }
  ];
  const BASE_COLOR = '#59647a';
  const CCOL = {
    'الخليج': '#dc143c',
    'الأندلس': '#4169e1',
    'فادماك': '#ff901e',
    'ام تي ناشيونال': '#7832cd',
    'الفرماوي': '#9acd32'
  };
  const COS = Object.keys(CCOL);
  const COMPANY_ALIASES = { 'الأندلس 2': 'الأندلس', 'الفرماوي 2': 'الفرماوي' };
  const companyColor = c => CCOL[c] || CCOL[COMPANY_ALIASES[c]] || '#3b82f6';
  const companyBase = c => COMPANY_ALIASES[c] || c;

  const TEST_TYPES = [
    {
      k: 'proctor', n: 'بروكتور معدّل', short: 'Proctor', icon: '⛰️',
      fields: [
        { k: 'mdd', n: 'الكثافة الجافة العظمى', unit: 'g/cm³', type: 'number', step: '0.01' },
        { k: 'omc', n: 'نسبة الرطوبة المثلى', unit: '%', type: 'number', step: '0.1' }
      ], spec: 'مرجعي — يحدد معايير الدمك'
    },
    {
      k: 'cbr', n: 'نسبة تحمل كاليفورنيا', short: 'CBR', icon: '🧪',
      fields: [{ k: 'cbr', n: 'قيمة CBR', unit: '%', type: 'number', step: '0.1' }],
      spec: 'الفرمة ≥10% · زلطية أولى ≥30% · زلطية ثانية ≥80%',
      pass: (r, layer) => +r.cbr >= (layer === 'form' ? 10 : layer === 'g2' ? 80 : 30)
    },
    {
      k: 'sieve', n: 'التحليل المنخلي', short: 'Sieve', icon: '🪨',
      fields: [
        { k: 'gravel', n: 'زلط', unit: '%', type: 'number', step: '0.1' },
        { k: 'sand', n: 'رمل', unit: '%', type: 'number', step: '0.1' },
        { k: 'fines', n: 'ناعم', unit: '%', type: 'number', step: '0.1' }
      ], spec: 'تدرج مطابق لمواصفات طبقة الأساس'
    },
    {
      k: 'atterberg', n: 'حدود أتربرج', short: 'Atterberg', icon: '💧',
      fields: [
        { k: 'll', n: 'حد السيولة LL', unit: '%', type: 'number', step: '0.1' },
        { k: 'pl', n: 'حد اللدونة PL', unit: '%', type: 'number', step: '0.1' },
        { k: 'pi', n: 'معامل اللدونة PI', unit: '%', type: 'number', step: '0.1' }
      ], spec: 'PI ≤ 10 للطبقة الزلطية'
    },
    {
      k: 'field', n: 'كثافة حقلية', short: 'Field Density', icon: '📏',
      fields: [
        { k: 'dryDensity', n: 'الكثافة الجافة', unit: 'g/cm³', type: 'number', step: '0.01' },
        { k: 'compaction', n: 'نسبة الدمك', unit: '%', type: 'number', step: '0.1' }
      ], spec: 'الفرمة ≥95% · زلطية أولى ≥98% · زلطية ثانية ≥100%',
      pass: (r, layer) => +r.compaction >= (layer === 'g1' ? 98 : layer === 'g2' ? 100 : 95)
    },
    {
      k: 'specific', n: 'الوزن النوعي', short: 'Gs', icon: '⚖️',
      fields: [{ k: 'gs', n: 'الوزن النوعي', unit: '—', type: 'number', step: '0.001' }],
      spec: '2.60 – 2.75 عادة'
    },
    {
      k: 'chemical', n: 'تحليل كيميائي', short: 'Chemical', icon: '🧫',
      fields: [
        { k: 'so3', n: 'الكبريتات SO₃', unit: '%', type: 'number', step: '0.01' },
        { k: 'cl', n: 'الكلوريد Cl', unit: '%', type: 'number', step: '0.01' }
      ], spec: 'SO₃ ≤ 0.5% — Cl ≤ 0.2%'
    },
    {
      k: 'plate', n: 'تحميل الصفيحة', short: 'Plate Load', icon: '🏗️',
      fields: [
        { k: 'modulus', n: 'معامل التشكيل', unit: 'MPa/m', type: 'number', step: '0.1' },
        { k: 'settlement', n: 'الهبوط', unit: 'mm', type: 'number', step: '0.01' }
      ], spec: 'حسب تصميم الرصف'
    }
  ];
  const TEST_MAP = TEST_TYPES.reduce((o, t) => (o[t.k] = t, o), {});

  const todayISO = () => new Date().toISOString().slice(0, 10);
  const round = (n, d) => { const p = Math.pow(10, d == null ? 1 : d); return Math.round(n * p) / p; };
  const fmt = n => Math.round(+n || 0).toLocaleString('en-US');
  const fmtKm = n => (n / 1000).toFixed(2);

  function parseStation(s) {
    if (typeof s === 'number') return s;
    const m = /^\s*(\d+)\+(\d+(?:\.\d+)?)\s*$/.exec(String(s || ''));
    return m ? (+m[1]) * 1000 + (+m[2]) : NaN;
  }
  function fmtStation(v) {
    v = Math.round(+v || 0);
    return Math.floor(v / 1000) + '+' + String(v % 1000).padStart(3, '0');
  }
  function stationLabel(a, b) {
    return fmtStation(a) + (b != null && b !== a ? ' → ' + fmtStation(b) : '');
  }

  function mergeIntervals(iv) {
    iv = (iv || []).filter(x => x[1] > x[0]).sort((a, b) => a[0] - b[0]);
    const out = [];
    for (const [a, b] of iv) {
      if (out.length && a <= out[out.length - 1][1]) out[out.length - 1][1] = Math.max(out[out.length - 1][1], b);
      else out.push([a, b]);
    }
    return out;
  }
  function clipParts(road, iv) {
    const out = [];
    for (const p of road.parts) for (const [a, b] of iv) {
      const lo = Math.max(a, p.off), hi = Math.min(b, p.end);
      if (hi > lo) out.push([lo, hi]);
    }
    return mergeIntervals(out);
  }
  function complement(road, iv) {
    const out = [];
    for (const p of road.parts) {
      let c = p.off;
      for (const [a, b] of iv) {
        const lo = Math.max(a, p.off), hi = Math.min(b, p.end);
        if (hi <= lo) continue;
        if (lo > c) out.push([c, lo]);
        c = Math.max(c, hi);
      }
      if (c < p.end) out.push([c, p.end]);
    }
    return out;
  }
  const intervalsLength = iv => (iv || []).reduce((s, x) => s + x[1] - x[0], 0);

  /** index = {road:{layer:{company:[[a,b],...]}}} */
  function buildIndex(sections) {
    const idx = {};
    for (const s of sections || []) {
      if (!s || !s.road) continue;
      const road = String(s.road).toUpperCase();
      const layer = s.layer;
      if (!road || !layer) continue;
      ((idx[road] = idx[road] || {})[layer] = idx[road][layer] || {});
      (idx[road][layer][s.company] = idx[road][layer][s.company] || []).push([+s.from || 0, +s.to || 0]);
    }
    return idx;
  }

  function cover(roads, index, roadId, layer, company) {
    const r = roads[roadId]; if (!r) return [];
    const m = ((index[roadId] || {})[layer]) || {};
    let iv = [];
    for (const c in m) { if (company && c !== company) continue; iv = iv.concat(m[c]); }
    return clipParts(r, mergeIntervals(iv));
  }

  function roadStats(roads, index, roadId, company) {
    const r = roads[roadId]; const out = {};
    if (!r) return out;
    for (const L of LAYERS) {
      const cov = cover(roads, index, roadId, L.k, company);
      const m = intervalsLength(cov);
      out[L.k] = { cov, m, p: r.len ? (100 * m / r.len) : 0, rem: complement(r, cov) };
    }
    return out;
  }

  function allStats(roads, index) {
    const out = {};
    for (const id in roads) out[id] = roadStats(roads, index, id, '');
    return out;
  }

  function totals(roads, index, company) {
    const t = { form: 0, g1: 0, g2: 0, len: 0 };
    for (const id in roads) {
      const r = roads[id], st = roadStats(roads, index, id, company);
      for (const L of LAYERS) t[L.k] += st[L.k].m;
      t.len += r.len;
    }
    return t;
  }

  function roadCompanies(roads, index, roadId) {
    const set = new Set();
    const rd = index[roadId] || {};
    for (const l in rd) for (const c in rd[l]) set.add(c);
    return [...set];
  }

  function pointOnPart(part, st) {
    const pts = part.pts || [];
    if (!pts.length) return null;
    if (st <= pts[0][2]) return [pts[0][0], pts[0][1]];
    for (let i = 1; i < pts.length; i++) {
      if (st <= pts[i][2]) {
        const t = (st - pts[i - 1][2]) / ((pts[i][2] - pts[i - 1][2]) || 1);
        return [pts[i - 1][0] + t * (pts[i][0] - pts[i - 1][0]), pts[i - 1][1] + t * (pts[i][1] - pts[i - 1][1])];
      }
    }
    const z = pts[pts.length - 1]; return [z[0], z[1]];
  }
  function pointAt(roads, roadId, st) {
    const r = roads[roadId]; if (!r) return null;
    for (const p of r.parts) if (st >= p.off - 0.5 && st <= p.end + 0.5) return pointOnPart(p, Math.min(Math.max(st, p.off), p.end));
    return null;
  }
  function sectionLines(roads, roadId, a, b) {
    const r = roads[roadId]; if (!r) return [];
    const out = [];
    for (const p of r.parts) {
      const lo = Math.max(a, p.off), hi = Math.min(b, p.end);
      if (hi <= lo) continue;
      const pts = [];
      pts.push(pointOnPart(p, lo));
      for (const q of p.pts) if (q[2] > lo && q[2] < hi) pts.push([q[0], q[1]]);
      pts.push(pointOnPart(p, hi));
      if (pts.length >= 2) out.push(pts);
    }
    return out;
  }

  function roadInRange(roads, roadId, a, b) {
    const r = roads[roadId]; if (!r) return false;
    for (const p of r.parts) if (a >= p.off - 0.001 && b <= p.end + 0.001) return true;
    return false;
  }

  function overlapLength(roads, index, roadId, layer, company, a, b) {
    const r = roads[roadId]; if (!r) return 0;
    // Clip the new range to the actual road parts first: a gap between parts
    // must never be counted as overlapping length.
    const added = intervalsLength(clipParts(r, [[a, b]]));
    const before = intervalsLength(cover(roads, index, roadId, layer, company));
    const test = { road: roadId, layer, company, from: a, to: b };
    const idx2 = buildIndex([].concat(flattenIndex(index, roadId, layer, company), [test]));
    const after = intervalsLength(cover(roads, idx2, roadId, layer, company));
    return Math.max(0, before + added - after);
  }
  function flattenIndex(index, roadId, layer, company) {
    const m = ((index[roadId] || {})[layer] || {})[company] || [];
    return m.map(x => ({ road: roadId, layer, company, from: x[0], to: x[1] }));
  }

  function validateSection(roads, index, sec, opts) {
    opts = opts || {};
    const errors = [], warns = [];
    const road = String(sec.road || '').toUpperCase();
    if (!roads[road]) errors.push('الطريق غير موجود');
    if (!['form', 'g1', 'g2'].includes(sec.layer)) errors.push('الطبقة غير صحيحة');
    if (!String(sec.company || '').trim()) errors.push('اسم الشركة مطلوب');
    if (!(sec.from >= 0) || !(sec.to >= 0)) errors.push('الاستيشن غير صالح (استخدم 0+000)');
    if (sec.to <= sec.from) errors.push('استيشن النهاية يجب أن يكون أكبر من البداية');
    const inRange = !!roads[road] && sec.to > sec.from && roadInRange(roads, road, sec.from, sec.to);
    if (roads[road] && sec.to > sec.from && !inRange) {
      errors.push('القطاع خارج نطاق الطريق أو يقع في فجوة بين أجزائه');
    }
    // Only report an overlap for a geometrically valid section; an invalid
    // (gap-spanning) one already has a clear error and a warning would confuse.
    if (inRange) {
      const ov = overlapLength(roads, index, road, sec.layer, sec.company, sec.from, sec.to);
      if (ov > 1) warns.push('يوجد تداخل ' + fmt(ov) + ' م مع استلام سابق لنفس الشركة');
    }
    if (opts.checkDuplicate) {
      const dup = (opts.sections || []).some(s => String(s.road || '').toUpperCase() === road && s.layer === sec.layer) &&
        (opts.sections || []).some(s => String(s.road || '').toUpperCase() === road && s.layer === sec.layer && s.company === sec.company && Math.abs(+s.from - sec.from) < 0.01 && Math.abs(+s.to - sec.to) < 0.01 && s.date === sec.date);
      if (dup) errors.push('هذا القطاع مسجل بنفس الشركة والتاريخ بالفعل');
    }
    if (roads[road] && sec.to > sec.from) {
      const gap = (roads[road].len || 0) - intervalsLength(cover(roads, buildIndex([sec]), road, sec.layer, sec.company));
      if (gap < 0) warns.push('القطاع أطول من الطريق');
    }
    return { ok: !errors.length, errors, warns };
  }

  function autoStatus(type, results, layer) {
    const t = TEST_MAP[type];
    if (!t) return 'pending';
    if (t.pass) { try { return t.pass(results, layer) ? 'pass' : 'fail'; } catch (e) { return 'pending'; } }
    return 'pending';
  }
  function testSpec(type, layer) {
    const t = TEST_MAP[type];
    if (!t) return '';
    const L = LAYERS.find(x => x.k === layer);
    if (!L || !t.pass) return t.spec;
    if (type === 'cbr') return 'المعيار لطبقة ' + L.n + ': CBR ≥ ' + (layer === 'form' ? 10 : layer === 'g2' ? 80 : 30) + '%';
    if (type === 'field') return 'المعيار لطبقة ' + L.n + ': دمك ≥ ' + (layer === 'g1' ? 98 : layer === 'g2' ? 100 : 95) + '%';
    return t.spec;
  }

  function testResultSummary(test) {
    const t = TEST_MAP[test.type];
    if (!t) return '—';
    return t.fields.map(f => {
      const v = test.results && test.results[f.k];
      return v == null || v === '' ? null : f.n + ': ' + v + (f.unit !== '—' ? ' ' + f.unit : '');
    }).filter(Boolean).join(' • ') || '—';
  }

  /* ---------------- KML ---------------- */
  const xmlEsc = s => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const cdata = s => '<![CDATA[' + String(s == null ? '' : s).replace(/]]>/g, ']]]]><![CDATA[>') + ']]>';
  const coord = p => p[0].toFixed(7) + ',' + p[1].toFixed(7) + ',0';
  const lineCoords = pts => pts.map(coord).join(' ');

  function table(rows, head) {
    const h = head ? '<tr>' + head.map(x => '<th style="background:#1b2740;color:#f5d99b;padding:4px 7px;border:1px solid #33415c">' + xmlEsc(x) + '</th>').join('') + '</tr>' : '';
    const b = rows.map(r => '<tr>' + r.map(x => '<td style="padding:3px 7px;border:1px solid #33415c">' + xmlEsc(x) + '</td>').join('') + '</tr>').join('');
    return '<table dir="rtl" style="border-collapse:collapse;font-family:Tahoma,Arial;font-size:12px;color:#e8edf7;background:#0b1220">' + h + b + '</table>';
  }
  function balloon(title, body) {
    return cdata('<div dir="rtl" style="font-family:Tahoma,Arial;min-width:320px;background:#0b1220;color:#e8edf7;padding:10px;border-radius:10px"><h3 style="margin:0 0 8px;color:#f5d99b">' + xmlEsc(title) + '</h3>' + body + '</div>');
  }

  function buildKml(ctx) {
    const roads = ctx.roads, sections = ctx.sections || [], tests = ctx.tests || [], meta = ctx.meta || {};
    const index = buildIndex(sections);
    const center = projectCenter(roads);
    const K = [];
    const A = s => K.push(s);
    A('<?xml version="1.0" encoding="UTF-8"?>');
    A('<kml xmlns="http://www.opengis.net/kml/2.2"><Document>');
    A('<name>' + xmlEsc(meta.project || 'مدقات غرب غرب المنيا') + '</name><open>1</open>');
    A('<LookAt><longitude>' + center[0].toFixed(7) + '</longitude><latitude>' + center[1].toFixed(7) + '</latitude><altitude>0</altitude><heading>0</heading><tilt>0</tilt><range>45000</range></LookAt>');
    // styles
    for (const L of LAYERS) A('<Style id="L_' + L.k + '"><LineStyle><color>' + L.kml + '</color><width>5</width></LineStyle></Style>');
    A('<Style id="L_base"><LineStyle><color>99aaaaaa</color><width>3</width></LineStyle></Style>');
    A('<Style id="L_rem"><LineStyle><color>66ffffff</color><width>4</width></LineStyle></Style>');
    for (const c in CCOL) {
      const hex = CCOL[c].replace('#', '');
      const kmlCol = 'ff' + hex.slice(4, 6) + hex.slice(2, 4) + hex.slice(0, 2);
      A('<Style id="C_' + c.replace(/[^\w\u0600-\u06FF]/g, '') + '"><LineStyle><color>' + kmlCol + '</color><width>5</width></LineStyle></Style>');
    }
    A('<Style id="st_major"><IconStyle><scale>0.8</scale><Icon><href>files/st_major.png</href></Icon></IconStyle><LabelStyle><scale>0.8</scale></LabelStyle><BalloonStyle><text>$[description]</text></BalloonStyle></Style>');
    A('<Style id="test_pass"><IconStyle><scale>0.9</scale><Icon><href>files/test_pass.png</href></Icon></IconStyle><BalloonStyle><text>$[description]</text></BalloonStyle></Style>');
    A('<Style id="test_fail"><IconStyle><scale>0.9</scale><Icon><href>files/test_fail.png</href></Icon></IconStyle><BalloonStyle><text>$[description]</text></BalloonStyle></Style>');
    A('<Style id="test_pending"><IconStyle><scale>0.9</scale><Icon><href>files/test_pending.png</href></Icon></IconStyle><BalloonStyle><text>[description]</text></BalloonStyle></Style>');

    // project info
    const t = totals(roads, index);
    A('<Folder><name>ℹ معلومات المشروع</name><Placemark><name>' + xmlEsc(meta.project || 'المشروع') + '</name><styleUrl>#st_major</styleUrl><description>' +
      balloon('معلومات المشروع', table([
        ['المشروع', meta.project || ''], ['العميل', meta.client || ''], ['الاستشاري', meta.consultant || ''],
        ['الطرق', Object.keys(roads).length + ' طريق'], ['إجمالي الأطوال', fmtKm(t.len) + ' كم'],
        ['طول الفرمة المنفذ', fmt(t.form) + ' م'], ['طول الزلطية الأولى', fmt(t.g1) + ' م'], ['طول الزلطية الثانية', fmt(t.g2) + ' م'],
        ['عدد الاستلامات', sections.length], ['عدد الاختبارات', tests.length], ['آخر تحديث', meta.updatedAt || todayISO()], ['إصدار التطبيق', meta.version || '1.0.0']
      ], ['البند', 'القيمة']) + '<br><small>تم إنشاء هذا الملف من تطبيق مدقات غرب غرب المنيا. أي تعديل داخل التطبيق يُحدّث هذا الملف تلقائيًا عند الربط.</small>') +
      '</description><Point><coordinates>' + center[0].toFixed(7) + ',' + center[1].toFixed(7) + ',0</coordinates></Point></Placemark></Folder>');

    // network
    A('<Folder><name>الشبكة الكاملة (مرجع)</name><open>0</open>');
    const ids = Object.keys(roads).sort(roadSort);
    for (const id of ids) {
      const r = roads[id];
      for (const p of r.parts) {
        A('<Placemark><name>' + xmlEsc(id) + '</name><styleUrl>#L_base</styleUrl><LineString><tessellate>1</tessellate><coordinates>' + lineCoords(p.pts.map(q => [q[0], q[1]])) + '</coordinates></LineString></Placemark>');
      }
    }
    A('</Folder>');

    // sections grouped
    A('<Folder><name>القطاعات المنفذة</name><open>1</open>');
    const byCompany = {};
    for (const s of sections) (byCompany[s.company] = byCompany[s.company] || []).push(s);
    for (const co of Object.keys(byCompany).sort((a, b) => companyBase(a).localeCompare(companyBase(b), 'ar'))) {
      A('<Folder><name>' + xmlEsc(co) + ' (' + new Set(byCompany[co].map(s => s.road)).size + ' طريق)</name>');
      const byRoad = {};
      for (const s of byCompany[co]) (byRoad[s.road] = byRoad[s.road] || []).push(s);
      for (const rid of Object.keys(byRoad).sort(roadSort)) {
        A('<Folder><name>' + xmlEsc(rid) + '</name>');
        for (const L of LAYERS) {
          const list = byRoad[rid].filter(s => s.layer === L.k).sort((a, b) => a.from - b.from);
          if (!list.length) continue;
          A('<Folder><name>' + xmlEsc(L.n) + ' (' + list.length + ')</name>');
          for (const s of list) {
            const lines = sectionLines(roads, rid, s.from, s.to);
            for (const pts of lines) {
              const d = balloon(rid + ' | ' + L.n, table([
                ['الشركة', co], ['الطريق', rid], ['الطبقة', L.n], ['من استيشن', fmtStation(s.from)], ['إلى استيشن', fmtStation(s.to)],
                ['الطول', fmt(s.to - s.from) + ' م'], ['تاريخ الاستلام', s.date || '—'], ['ملاحظات', s.note || '—'], ['المصدر', s.source === 'csv' ? 'sections.csv' : (s.source === 'kmz' ? 'KMZ' : 'إضافة من التطبيق')]
              ], ['البند', 'القيمة']));
              A('<Placemark><name>' + xmlEsc(fmtStation(s.from) + ' → ' + fmtStation(s.to)) + '</name><styleUrl>#L_' + L.k + '</styleUrl><description>' + d + '</description><ExtendedData>' +
                '<Data name="minya_app"><value>1</value></Data>' +
                '<Data name="company"><value>' + xmlEsc(co) + '</value></Data>' +
                '<Data name="road"><value>' + xmlEsc(rid) + '</value></Data>' +
                '<Data name="layer"><value>' + xmlEsc(L.k) + '</value></Data>' +
                '<Data name="from"><value>' + fmtStation(s.from) + '</value></Data>' +
                '<Data name="to"><value>' + fmtStation(s.to) + '</value></Data>' +
                '<Data name="date"><value>' + xmlEsc(s.date || '') + '</value></Data>' +
                '<Data name="note"><value>' + xmlEsc(s.note || '') + '</value></Data>' +
                '<Data name="source"><value>' + xmlEsc(s.source || 'app') + '</value></Data>' +
                '</ExtendedData><LineString><tessellate>1</tessellate><coordinates>' + lineCoords(pts) + '</coordinates></LineString></Placemark>');
            }
          }
          A('</Folder>');
        }
        A('</Folder>');
      }
      A('</Folder>');
    }
    A('</Folder>');

    // remaining
    A('<Folder><name>المتبقي (محسوب)</name><open>0</open>');
    for (const L of LAYERS) {
      A('<Folder><name>' + xmlEsc(L.n) + '</name>');
      for (const id of ids) {
        const st = roadStats(roads, index, id, '');
        const rem = st[L.k].rem;
        if (!rem.length) continue;
        A('<Folder><name>' + xmlEsc(id) + ' — ' + fmt(intervalsLength(rem)) + ' م</name>');
        for (const [a, b] of rem) {
          const pts = sectionLines(roads, id, a, b)[0];
          if (!pts) continue;
          A('<Placemark><name>' + xmlEsc(fmtStation(a) + ' → ' + fmtStation(b)) + '</name><styleUrl>#L_rem</styleUrl><LineString><tessellate>1</tessellate><coordinates>' + lineCoords(pts) + '</coordinates></LineString></Placemark>');
        }
        A('</Folder>');
      }
      A('</Folder>');
    }
    A('</Folder>');

    // tests
    A('<Folder><name>اختبارات التربة</name><open>0</open>');
    for (const test of tests) {
      const p = pointAt(roads, test.road, test.from);
      if (!p) continue;
      const tt = TEST_MAP[test.type] || { n: test.type };
      const res = Object.keys(test.results || {}).map(k => [k, test.results[k]]);
      const st = test.status === 'pass' ? 'test_pass' : test.status === 'fail' ? 'test_fail' : 'test_pending';
      A('<Placemark><name>' + xmlEsc((test.road || '') + ' | ' + tt.n + ' | ' + fmtStation(test.from)) + '</name><styleUrl>#' + st + '</styleUrl><description>' +
        balloon('اختبار تربة — ' + tt.n, table([
          ['الطريق', test.road || '—'], ['الاستيشن', fmtStation(test.from)], ['النوع', tt.n], ['التاريخ', test.date || '—'],
          ['العينة', test.sampleType || '—'], ['العمق', test.depth ? test.depth + ' م' : '—'], ['الحالة', test.status === 'pass' ? 'مطابق' : test.status === 'fail' ? 'غير مطابق' : 'قيد المراجعة'],
          ...res, ['ملاحظات', test.notes || '—']
        ], ['البند', 'القيمة'])) + '</description><ExtendedData>' +
        '<Data name="minya_app"><value>1</value></Data>' +
        '<Data name="test"><value>1</value></Data>' +
        '<Data name="test_type"><value>' + xmlEsc(test.type) + '</value></Data>' +
        '<Data name="road"><value>' + xmlEsc(test.road || '') + '</value></Data>' +
        '<Data name="layer"><value>' + xmlEsc(test.layer || '') + '</value></Data>' +
        '<Data name="sample_type"><value>' + xmlEsc(test.sampleType || '') + '</value></Data>' +
        '<Data name="depth"><value>' + xmlEsc(test.depth || '') + '</value></Data>' +
        '<Data name="station"><value>' + xmlEsc(fmtStation(test.from)) + '</value></Data>' +
        '<Data name="date"><value>' + xmlEsc(test.date || '') + '</value></Data>' +
        '<Data name="status"><value>' + xmlEsc(test.status || 'pending') + '</value></Data>' +
        '<Data name="results"><value>' + xmlEsc(JSON.stringify(test.results || {})) + '</value></Data>' +
        '<Data name="notes"><value>' + xmlEsc(test.notes || '') + '</value></Data>' +
        '</ExtendedData><Point><coordinates>' + coord(p) + '</coordinates></Point></Placemark>');
    }
    A('</Folder>');

    // stations every 1000 m
    A('<Folder><name>الاستيشنات الرئيسية</name><open>0</open>');
    for (const id of ids) {
      const r = roads[id];
      const set = new Set([r.start]);
      for (const p of r.parts) { const step = 1000; let st = Math.ceil(p.off / step) * step; while (st <= p.end) { set.add(st); st += step; } set.add(p.end); }
      const arr = [...set].sort((a, b) => a - b);
      for (const st of arr) {
        const p = pointAt(roads, id, st); if (!p) continue;
        A('<Placemark><name>' + xmlEsc(id + ' ' + fmtStation(st)) + '</name><styleUrl>#st_major</styleUrl><Point><coordinates>' + coord(p) + '</coordinates></Point></Placemark>');
      }
    }
    A('</Folder>');

    A('</Document></kml>');
    return K.join('\n');
  }

  function projectCenter(roads) {
    let lon = 0, lat = 0, n = 0;
    for (const id in roads) for (const p of roads[id].parts) for (const q of p.pts) { lon += q[0]; lat += q[1]; n++; }
    return n ? [lon / n, lat / n] : [29.89, 28.22];
  }

  function roadSort(a, b) {
    const na = /^MR/.test(a) ? 0 : /^SR/.test(a) ? 1 : 2;
    const nb = /^MR/.test(b) ? 0 : /^SR/.test(b) ? 1 : 2;
    if (na !== nb) return na - nb;
    const ma = /(\d+)/.exec(a), mb = /(\d+)/.exec(b);
    if (ma && mb && +ma[1] !== +mb[1]) return +ma[1] - +mb[1];
    return a.localeCompare(b, 'en');
  }

  function parseKml(text) {
    if (!text || typeof text !== 'string') return { sections: [], tests: [], meta: {} };
    let doc;
    if (typeof DOMParser !== 'undefined') doc = new DOMParser().parseFromString(text, 'text/xml');
    else return { sections: [], tests: [], meta: {} };
    const pm = Array.from(doc.getElementsByTagName('Placemark'));
    const sections = [], tests = [];
    for (const p of pm) {
      const data = {};
      for (const d of Array.from(p.getElementsByTagName('Data'))) {
        const k = d.getAttribute('name');
        const v = d.getElementsByTagName('value')[0];
        if (k) data[k] = v ? v.textContent : '';
      }
      if (data.test || data.test_type) {
        let results = {};
        try { results = JSON.parse(data.results || '{}'); } catch (e) { }
        tests.push({
          road: (data.road || '').toUpperCase(), from: parseStation(data.station || data.from), to: parseStation(data.station || data.to),
          type: data.test_type || data.type, layer: data.layer || '', date: data.date || '', status: data.status || 'pending', results,
          notes: data.notes || '', sampleType: data.sample_type || '', depth: data.depth || '', source: 'kmz'
        });
      } else if (data.road && data.layer && data.from && data.to) {
        const a = parseStation(data.from), b = parseStation(data.to);
        if (isFinite(a) && isFinite(b) && b > a) {
          sections.push({
            company: data.company || 'غير محدد', road: data.road.toUpperCase(), layer: data.layer,
            from: a, to: b, date: data.date || '', note: data.note || '', source: 'kmz'
          });
        }
      }
    }
    return { sections, tests, meta: { app: 'MinyaRoads' } };
  }

  const api = {
    LAYERS, CCOL, COS, TEST_TYPES, TEST_MAP, companyColor, companyBase,
    todayISO, round, fmt, fmtKm, parseStation, fmtStation, stationLabel,
    mergeIntervals, clipParts, complement, intervalsLength,
    buildIndex, cover, roadStats, allStats, totals, roadCompanies,
    pointOnPart, pointAt, sectionLines, roadInRange, validateSection,
    autoStatus, testSpec, testResultSummary, buildKml, parseKml, projectCenter, roadSort,
    xmlEsc, table, balloon
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  global.MinyaCore = api;
})(typeof window !== 'undefined' ? window : globalThis);
