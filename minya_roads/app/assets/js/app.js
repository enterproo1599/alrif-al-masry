/* ============================================================
   app.js — واجهة تطبيق «مدقات غرب غرب المنيا»
   JS عادي يعمل داخل Android WebView بدون مكتبات أو إنترنت.
   ============================================================ */
(function () {
  'use strict';

  const C = window.MinyaCore;
  const B = window.BASE;
  const M = window.APP_META || {};
  const AND = window.Android || null;

  /* ---------- أدوات صغيرة ---------- */
  const $ = (s, r) => (r || document).querySelector(s);
  const $$ = (s, r) => Array.prototype.slice.call((r || document).querySelectorAll(s));
  const ESC_MAP = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
  const esc = v => String(v == null ? '' : v).replace(/[&<>"']/g, m => ESC_MAP[m]);
  const attr = v => esc(v);
  const nf = n => C.fmt(n);
  const pc = (n, d) => (+n || 0).toFixed(d == null ? 1 : d) + '%';
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const today = () => C.todayISO();
  const newId = p => p + '-' + Date.now().toString(36) + '-' + Math.floor(Math.random() * 1e5).toString(36);

  function bridge(name, args) {
    if (!AND || typeof AND[name] !== 'function') return undefined;
    try { return AND[name].apply(AND, args || []); }
    catch (e) { if (window.console) console.warn('Android bridge: ' + name, e); return undefined; }
  }
  function haptic(ms) {
    const r = bridge('vibrate', [ms || 12]);
    if (r === undefined && navigator.vibrate) { try { navigator.vibrate(ms || 12); } catch (e) { } }
  }
  function toast(msg, type) {
    const root = $('#toastRoot'); if (!root) return;
    const ic = type === 'err' ? '⚠' : type === 'ok' ? '✓' : '◈';
    const el = document.createElement('div');
    el.className = 'toast' + (type ? ' ' + type : '');
    el.innerHTML = '<span class="tic">' + ic + '</span><span>' + esc(msg) + '</span>';
    root.appendChild(el);
    setTimeout(() => { el.style.opacity = '0'; el.style.transform = 'translateY(8px)'; setTimeout(() => el.remove(), 260); }, 2800);
  }
  function confetti() {
    const root = $('#fxRoot'); if (!root) return;
    const cols = ['#e5ae4f', '#2dd4bf', '#ff8000', '#22c55e', '#f7d79a', '#a78bfa'];
    for (let i = 0; i < 26; i++) {
      const s = document.createElement('i');
      s.className = 'confetti';
      s.style.left = (Math.random() * 100) + '%';
      s.style.top = '-20px';
      s.style.background = cols[i % cols.length];
      s.style.animationDelay = (Math.random() * .28) + 's';
      s.style.transform = 'rotate(' + Math.random() * 180 + 'deg)';
      root.appendChild(s);
      setTimeout(() => s.remove(), 1500);
    }
  }
  function arDate(d) {
    try { return d.toLocaleDateString('ar-EG', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }); }
    catch (e) { return d.getDate() + '/' + (d.getMonth() + 1) + '/' + d.getFullYear(); }
  }
  function greeting() {
    const h = new Date().getHours();
    return h < 12 ? 'صباح الخير' : h < 17 ? 'طاب يومك' : 'مساء الخير';
  }
  function downloadBlob(text, name, mime) {
    try {
      const blob = new Blob([text], { type: mime || 'text/plain;charset=utf-8' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url; a.download = name; document.body.appendChild(a); a.click();
      setTimeout(() => { a.remove(); URL.revokeObjectURL(url); }, 1200);
      return true;
    } catch (e) { toast('تعذر تنزيل الملف', 'err'); return false; }
  }
  function fetchText(url) {
    return fetch(url).then(r => {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.text();
    });
  }

  /* ---------- modal / sheet / confirm ---------- */
  function openModal(o) {
    o = o || {};
    closeModal();
    const root = $('#modalRoot');
    root.innerHTML = '<div class="modal-backdrop"><div class="modal' + (o.wide ? ' wide' : '') + '" role="dialog">' +
      '<div class="m-head"><div class="grow"><h3>' + esc(o.title || '') + '</h3>' + (o.sub ? '<small>' + esc(o.sub) + '</small>' : '') + '</div>' +
      '<button class="m-close" data-act="closeModal" title="إغلاق">✕</button></div>' +
      '<div class="m-body">' + (o.body || '') + '</div></div></div>';
    requestAnimationFrame(() => { const bd = $('.modal-backdrop', root); if (bd) bd.classList.add('on'); });
  }
  function closeModal() {
    const root = $('#modalRoot'); if (!root) return;
    const bd = $('.modal-backdrop', root);
    if (bd) bd.classList.remove('on');
    root.innerHTML = '';
    confirmYes = null;
  }
  let confirmYes = null;
  function confirmDialog(title, text, onYes) {
    openModal({
      title: title || 'تأكيد',
      body: '<p style="margin:0 0 14px;line-height:1.8">' + esc(text || '') + '</p>' +
        '<div class="row" style="justify-content:flex-end"><button class="btn btn-ghost" data-act="closeModal">إلغاء</button>' +
        '<button class="btn btn-danger" data-act="confirmYes">تأكيد</button></div>'
    });
    confirmYes = onYes || null;
  }
  function openSheet(html) {
    closeSheet();
    const root = $('#sheetRoot');
    root.innerHTML = '<div class="sheet-backdrop" data-act="closeSheet"></div><div class="sheet">' +
      '<div class="grab"></div>' + html + '</div>';
    requestAnimationFrame(() => {
      const bd = $('.sheet-backdrop', root), sh = $('.sheet', root);
      if (bd) bd.classList.add('on');
      if (sh) sh.classList.add('on');
    });
  }
  function closeSheet() {
    const root = $('#sheetRoot'); if (!root) return;
    root.innerHTML = '';
  }

  /* ---------- الحالة ---------- */
  const LS_STATE = 'minya.state.v3';
  // لا نخزّن رمز الدخول أبدًا كنص صريح: الهاش + الملح فقط (أو الهاش داخل الطبقة الأصلية).
  const LS_PIN_HASH = 'minya.pin.hash';
  const LS_PIN_SALT = 'minya.pin.salt';
  const LS_SESSION = 'minya.session';
  let state = null;
  let cacheIndex = null, cacheStats = null, cacheTotals = null;
  let syncTimer = null;
  let loggedIn = false, started = false, guest = false;
  let pinBuf = '';

  function csvSections() {
    return B.secs.map((s, i) => ({
      id: 'csv-' + i,
      company: String(s[0] || ''), road: String(s[1] || '').toUpperCase(), layer: String(s[2] || ''),
      from: +s[3] || 0, to: +s[4] || 0, date: String(s[5] || ''), note: String(s[6] || ''),
      source: 'csv', createdAt: String(s[5] || '')
    }));
  }
  function demoTests() {
    return [
      {
        id: 'demo-1', road: 'SR1', from: 500, to: 500, station: '0+500', offset: 0, depth: '', sampleType: 'عينة مختلطة', layer: 'g1',
        type: 'cbr', date: '2026-09-14', results: { cbr: 34 }, status: 'pass', notes: 'طبقة أساس مساعد — استلام أولي', demo: true
      },
      {
        id: 'demo-2', road: 'MR2', from: 1200, to: 1200, station: '1+200', offset: 0, depth: '0.25', sampleType: 'عينة مختلطة', layer: 'form',
        type: 'field', date: '2026-10-02', results: { dryDensity: 1.94, compaction: 96.5 }, status: 'pass', notes: 'دمك طبقة الفرمة', demo: true
      },
      {
        id: 'demo-3', road: 'MR5', from: 800, to: 800, station: '0+800', offset: 0, depth: '', sampleType: 'سطحية', layer: 'g1',
        type: 'cbr', date: '2026-10-21', results: { cbr: 27 }, status: 'fail', notes: 'يلزم إعادة الدمك ورفع القيمة', demo: true
      },
      {
        id: 'demo-4', road: 'SR3', from: 2000, to: 2000, station: '2+000', offset: 0, depth: '', sampleType: 'عينة مختلطة', layer: 'g1',
        type: 'proctor', date: '2026-11-04', results: { mdd: 2.12, omc: 11.8 }, status: 'pending', notes: 'مرجعي — بانتظار اعتماد المختبر', demo: true
      }
    ];
  }
  function freshState() {
    return {
      version: 3,
      sections: csvSections(),
      tests: demoTests(),
      settings: { autoSync: true, linkedName: '', lastSync: '', userName: '' },
      meta: { updatedAt: today(), kmzVersion: '1.0.0' }
    };
  }
  function normalizeState(raw) {
    const def = freshState();
    if (!raw || typeof raw !== 'object') return def;
    const st = {
      version: 3,
      sections: Array.isArray(raw.sections) ? raw.sections.map((s, i) => ({
        id: s.id || ('csv-' + i), company: String(s.company || ''), road: String(s.road || '').toUpperCase(),
        layer: String(s.layer || 'form'), from: +s.from || 0, to: +s.to || 0, date: String(s.date || ''),
        note: String(s.note || ''), source: s.source || 'csv', createdAt: s.createdAt || s.date || ''
      })) : def.sections,
      tests: Array.isArray(raw.tests) ? raw.tests.map((t, i) => ({
        id: t.id || ('test-' + i), road: String(t.road || '').toUpperCase(), from: +t.from || 0, to: +(t.to != null ? t.to : t.from) || 0,
        station: t.station || C.fmtStation(t.from), offset: t.offset || 0, depth: t.depth || '', sampleType: t.sampleType || '',
        layer: ['form', 'g1', 'g2'].includes(t.layer) ? t.layer : '',
        type: String(t.type || 'cbr'), date: String(t.date || ''),
        results: (t.results && typeof t.results === 'object') ? t.results : {},
        status: t.status || 'pending', notes: String(t.notes || ''), demo: !!t.demo
      })) : def.tests,
      settings: {
        autoSync: raw.settings && raw.settings.autoSync !== undefined ? !!raw.settings.autoSync : true,
        linkedName: (raw.settings && raw.settings.linkedName) || '',
        lastSync: (raw.settings && raw.settings.lastSync) || '',
        userName: (raw.settings && raw.settings.userName) || ''
      },
      meta: {
        updatedAt: (raw.meta && raw.meta.updatedAt) || today(),
        kmzVersion: (raw.meta && raw.meta.kmzVersion) || '1.0.0'
      }
    };
    return st;
  }
  function loadState() {
    // ترحيل: إزالة أي رمز دخول قديم كان محفوظًا كنص صريح.
    try { localStorage.removeItem('minya.pin'); } catch (e) { }
    let raw = null;
    const fromNative = bridge('loadState', []);
    if (typeof fromNative === 'string' && fromNative.trim()) {
      try { raw = JSON.parse(fromNative); } catch (e) { raw = null; }
    } else if (fromNative && typeof fromNative === 'object') raw = fromNative;
    if (!raw) {
      try { const ls = localStorage.getItem(LS_STATE); if (ls) raw = JSON.parse(ls); } catch (e) { raw = null; }
    }
    state = normalizeState(raw);
    refreshCache();
  }
  function saveState() {
    state.meta.updatedAt = today();
    try { localStorage.setItem(LS_STATE, JSON.stringify(state)); } catch (e) { }
    bridge('saveState', [JSON.stringify(state)]);
  }
  function refreshCache() {
    // الفهرس والإحصاءات تُبنى مرة واحدة بعد كل تعديل على 778+ سجل.
    cacheIndex = C.buildIndex(state.sections);
    cacheStats = C.allStats(B.roads, cacheIndex);
    cacheTotals = C.totals(B.roads, cacheIndex);
  }
  const getIndex = () => (cacheIndex || (refreshCache(), cacheIndex));
  const getStats = () => (cacheStats || (refreshCache(), cacheStats));
  const getTotals = () => (cacheTotals || (refreshCache(), cacheTotals));

  function scheduleSync() {
    if (!state.settings.autoSync || !state.settings.linkedName) return;
    clearTimeout(syncTimer);
    syncTimer = setTimeout(() => syncNow(true), 400); // تأخير 400ms لتجميع التعديلات المتتالية
  }
  function commit(o) {
    o = o || {};
    saveState();
    refreshCache();
    scheduleSync();
    render();
    if (o.toast) toast(o.toast, 'ok');
    if (o.confetti) confetti();
  }
  function updateSyncChip() {
    const chip = $('#syncChip'), text = $('#syncText');
    if (!chip || !text) return;
    const linked = !!state.settings.linkedName, auto = !!state.settings.autoSync;
    if (linked && auto) { text.textContent = 'KMZ متزامن'; chip.className = 'sync-chip linked'; }
    else if (linked) { text.textContent = 'KMZ مرتبط'; chip.className = 'sync-chip dirty'; }
    else { text.textContent = 'KMZ غير مرتبط'; chip.className = 'sync-chip'; }
    chip.title = linked ? ('الملف: ' + state.settings.linkedName + (state.settings.lastSync ? ' — آخر مزامنة ' + state.settings.lastSync : '')) : 'اربط ملف KMZ لتحديثه تلقائيًا';
  }

  /* ---------- جسر KMZ / النسخ الاحتياطي ---------- */
  function buildKml() {
    return C.buildKml({
      roads: B.roads, sections: state.sections, tests: state.tests,
      meta: {
        project: M.project || 'مدقات غرب غرب المنيا', client: M.client || '', consultant: M.consultant || '',
        version: M.version || '1.0.0', updatedAt: state.meta.updatedAt || today()
      }
    });
  }
  function exportKmz(auto) {
    const kml = buildKml();
    const r = bridge('exportKmz', [kml, 'Minya_Roads.kmz']);
    if (r !== undefined) { toast('تم تصدير KMZ بنجاح', 'ok'); haptic(); return; }
    if (downloadBlob(kml, 'Minya_Roads.kml', 'application/vnd.google-earth.kml+xml')) {
      toast(auto ? 'تم تنزيل الملف — استخدم ربط KMZ للمزامنة التلقائية' : 'تم تنزيل ملف KML', 'ok');
    }
  }
  function syncNow(silent) {
    if (!state.settings.linkedName) { if (!silent) toast('اربط ملف KMZ أولًا', 'err'); return false; }
    const kml = buildKml();
    if (AND && typeof AND.syncKmz === 'function') bridge('syncKmz', [kml]);
    else if (AND && typeof AND.autoSync === 'function') bridge('autoSync', [kml]);
    state.settings.lastSync = new Date().toLocaleString('ar-EG');
    saveState();
    updateSyncChip();
    if (!silent) toast('تمت مزامنة KMZ: ' + state.settings.linkedName, 'ok');
    return true;
  }
  function linkKmz() {
    if (AND && typeof AND.linkKmz === 'function') {
      const r = bridge('linkKmz', [buildKml(), 'Minya_Roads.kmz']);
      if (typeof r === 'string' && r.trim()) onKmzLinked(r.split('/').pop() || r);
      else if (r && typeof r === 'object' && (r.name || r.path)) onKmzLinked(r.name || r.path);
      return;
    }
    if (AND && typeof AND.pickKmz === 'function') { bridge('pickKmz', []); return; }
    pickFile('.kmz,.kml', (file, text) => {
      if (file.name.toLowerCase().endsWith('.kmz')) { toast('ملفات KMZ المضغوطة تحتاج ربطًا أصليًا — يمكن استيراد KML هنا', 'err'); return; }
      onKmzLinked(file.name);
      if (text) handleKmzText(text, file.name);
    });
  }
  function unlinkKmz() {
    confirmDialog('إلغاء ربط KMZ', 'سيتوقف تحديث الملف المرتبط تلقائيًا. هل تريد المتابعة؟', () => {
      state.settings.linkedName = '';
      state.settings.lastSync = '';
      bridge('unlinkKmz', []);
      saveState(); updateSyncChip(); render(); toast('تم إلغاء ربط KMZ');
    });
  }
  function importKmz() {
    if (AND && typeof AND.importKmz === 'function') {
      bridge('importKmz', []);
      toast('اختر ملف KMZ / KML من نافذة النظام');
      return;
    }
    pickFile('.kmz,.kml', (file, text) => {
      if (!text) { toast('تعذر قراءة الملف — استخدم الاستيراد الأصلي لـ KMZ', 'err'); return; }
      handleKmzText(text, file.name);
    });
  }
  function pickFile(accept, cb) {
    const inp = document.createElement('input');
    inp.type = 'file'; inp.accept = accept; inp.style.display = 'none';
    document.body.appendChild(inp);
    inp.onchange = () => {
      const f = inp.files && inp.files[0];
      if (!f) { inp.remove(); return; }
      const reader = new FileReader();
      reader.onload = () => { cb(f, String(reader.result || '')); inp.remove(); };
      reader.onerror = () => { toast('تعذر قراءة الملف', 'err'); inp.remove(); };
      reader.readAsText(f);
    };
    inp.click();
  }
  function secKey(s) {
    return [C.companyBase(s.company), s.road, s.layer, (+s.from).toFixed(1), (+s.to).toFixed(1), s.date || ''].join('|');
  }
  function testKey(t) {
    return [t.road, t.type, (+t.from).toFixed(1), t.date || '', JSON.stringify(t.results || {})].join('|');
  }
  function handleKmzText(text, name) {
    let parsed;
    try { parsed = C.parseKml(text); }
    catch (e) { toast('ملف KML غير صالح', 'err'); return; }
    if (!parsed.sections.length && !parsed.tests.length) {
      toast('لم يتم العثور على قطاعات أو اختبارات في الملف', 'err'); return;
    }
    const existingS = new Set(state.sections.map(secKey));
    const existingT = new Set(state.tests.map(testKey));
    const addedS = parsed.sections.filter(s => !existingS.has(secKey(s)));
    const addedT = parsed.tests.filter(t => !existingT.has(testKey(t)));
    const dupS = parsed.sections.length - addedS.length, dupT = parsed.tests.length - addedT.length;
    openModal({
      title: 'استيراد KMZ',
      sub: name || 'ملف KMZ / KML',
      body: '<div class="info mb10">تم العثور على <b>' + nf(parsed.sections.length) + '</b> قطاعًا و<b>' + nf(parsed.tests.length) + '</b> اختبارًا. ' +
        'جديد: <b>' + nf(addedS.length) + '</b> قطاع / <b>' + nf(addedT.length) + '</b> اختبار — مكرر: <b>' + nf(dupS + dupT) + '</b>.</div>' +
        '<div class="row wrap"><button class="btn btn-primary" data-act="kmzMerge">دمج (تجاهل المكرر)</button>' +
        '<button class="btn btn-danger" data-act="kmzReplace">استبدال البيانات الحالية</button>' +
        '<button class="btn btn-ghost" data-act="closeModal">إلغاء</button></div>'
    });
    kmzImportData = parsed;
  }
  let kmzImportData = null;
  function applyKmzImport(replace) {
    const parsed = kmzImportData; if (!parsed) { closeModal(); return; }
    if (replace) {
      state.sections = parsed.sections.map((s, i) => Object.assign({ id: newId('kmz') }, s));
      state.tests = parsed.tests.map((t, i) => Object.assign({ id: newId('kt') }, t));
    } else {
      const es = new Set(state.sections.map(secKey)), et = new Set(state.tests.map(testKey));
      parsed.sections.forEach(s => { if (!es.has(secKey(s))) { es.add(secKey(s)); state.sections.push(Object.assign({ id: newId('kmz') }, s)); } });
      parsed.tests.forEach(t => { if (!et.has(testKey(t))) { et.add(testKey(t)); state.tests.push(Object.assign({ id: newId('kt') }, t)); } });
    }
    kmzImportData = null; closeModal();
    commit({ toast: replace ? 'تم استبدال البيانات من KMZ' : 'تم دمج بيانات KMZ', confetti: true });
  }
  function exportBackup() {
    const json = JSON.stringify(state, null, 2);
    const name = 'minya_backup_' + today() + '.json';
    if (AND && typeof AND.saveBackup === 'function') { bridge('saveBackup', [json, name]); return; }
    if (downloadBlob(json, name, 'application/json')) toast('تم تنزيل النسخة الاحتياطية', 'ok');
  }
  function importBackup() {
    if (AND && typeof AND.importBackup === 'function') { bridge('importBackup', []); toast('اختر ملف النسخة الاحتياطية'); return; }
    pickFile('.json,application/json', (file, text) => handleBackupText(text, file.name));
  }
  function handleBackupText(text, name) {
    let data;
    try { data = JSON.parse(text); } catch (e) { toast('ملف نسخة احتياطية غير صالح', 'err'); return; }
    if (!data || !Array.isArray(data.sections) || !Array.isArray(data.tests)) { toast('بنية النسخة الاحتياطية غير صحيحة', 'err'); return; }
    backupData = normalizeState(data);
    openModal({
      title: 'استيراد نسخة احتياطية', sub: name || '',
      body: '<div class="info mb10">الملف يحتوي على <b>' + nf(backupData.sections.length) + '</b> قطاعًا و<b>' + nf(backupData.tests.length) + '</b> اختبارًا.</div>' +
        '<div class="row wrap"><button class="btn btn-primary" data-act="backupMerge">دمج مع الحالي</button>' +
        '<button class="btn btn-danger" data-act="backupReplace">استبدال بالكامل</button>' +
        '<button class="btn btn-ghost" data-act="closeModal">إلغاء</button></div>'
    });
  }
  let backupData = null;
  function applyBackup(replace) {
    if (!backupData) { closeModal(); return; }
    if (replace) state = backupData;
    else {
      const ids = new Set(state.sections.map(s => s.id));
      backupData.sections.forEach(s => { if (!ids.has(s.id)) { ids.add(s.id); state.sections.push(s); } });
      const tids = new Set(state.tests.map(t => t.id));
      backupData.tests.forEach(t => { if (!tids.has(t.id)) { tids.add(t.id); state.tests.push(t); } });
    }
    backupData = null; closeModal();
    commit({ toast: replace ? 'تمت استعادة النسخة الاحتياطية' : 'تم دمج النسخة الاحتياطية', confetti: true });
  }

  /* وظائف يستدعيها الجسر الأصلي */
  function onKmzLinked(name) {
    state.settings.linkedName = String(name || 'Minya_Roads.kmz');
    saveState(); updateSyncChip(); if (loggedIn) render();
    toast('تم ربط KMZ: ' + state.settings.linkedName, 'ok');
    syncNow(true);
  }
  function onKmzSaved(name, path, auto) {
    state.settings.linkedName = name || state.settings.linkedName;
    state.settings.lastSync = new Date().toLocaleString('ar-EG');
    if (auto) state.settings.autoSync = true;
    saveState(); updateSyncChip();
    toast('تم حفظ KMZ: ' + (path || name), 'ok');
  }
  function onKmzError(msg) { toast(msg || 'حدث خطأ في عملية KMZ', 'err'); }
  function onBackupSaved(name, path) { toast('تم حفظ النسخة: ' + (path || name), 'ok'); }
  function onBackupImported(text, name) { handleBackupText(text, name); }
  function onNativeReady() {
    const native = bridge('loadState', []);
    if (native) {
      let raw = native;
      if (typeof raw === 'string') { try { raw = JSON.parse(raw); } catch (e) { raw = null; } }
      if (raw) { state = normalizeState(raw); refreshCache(); }
    }
    updateSyncChip();
    if (loggedIn) render();
  }
  function onBack() {
    if (!loggedIn) return false;
    if ($('#modalRoot') && $('#modalRoot').innerHTML.trim()) { closeModal(); return true; }
    if ($('#sheetRoot') && $('#sheetRoot').innerHTML.trim()) { closeSheet(); return true; }
    if (ui.detailRoad) { ui.detailRoad = ''; render(); return true; }
    if (ui.tab !== 'home') { ui.tab = 'home'; render(); return true; }
    return false;
  }

  /* ---------- حالة الواجهة ---------- */
  const ui = {
    tab: 'home', detailRoad: '', mapMode: 'status', mapCompany: '', mapSelected: '', mapStations: false,
    roadQuery: '', roadCompany: '', roadSort: 'id', showAllSections: false, execFilter: 'recent',
    execForm: { company: C.COS[0], road: Object.keys(B.roads).sort(C.roadSort)[0], layer: 'form', from: '', to: '', date: today(), note: '', editId: '' },
    showAllRemaining: false, recordsLimit: 60, recordsFilter: '', recordsLayer: '', recordsCompany: '',
    testType: '', testRoad: '', testStatus: 'all', catalogOpen: '', officialOpen: ''
  };

  /* ---------- الدخول ---------- */
  function hasSession() {
    const r = bridge('isLoggedIn', []);
    if (typeof r === 'boolean') return r;
    try { return localStorage.getItem(LS_SESSION) === '1'; } catch (e) { return false; }
  }
  function setSession(on) {
    bridge('setLoggedIn', [!!on]);
    try { localStorage.setItem(LS_SESSION, on ? '1' : '0'); } catch (e) { }
  }
  async function sha256Hex(text) {
    const subtle = window.crypto && window.crypto.subtle;
    if (!subtle || typeof TextEncoder === 'undefined') return null;
    try {
      const buf = await subtle.digest('SHA-256', new TextEncoder().encode(text));
      return Array.prototype.map.call(new Uint8Array(buf), b => ('0' + b.toString(16)).slice(-2)).join('');
    } catch (e) { return null; }
  }
  function randomHex(bytes) {
    const a = new Uint8Array(bytes);
    if (window.crypto && window.crypto.getRandomValues) window.crypto.getRandomValues(a);
    else for (let i = 0; i < bytes; i++) a[i] = Math.floor(Math.random() * 256);
    return Array.prototype.map.call(a, b => ('0' + b.toString(16)).slice(-2)).join('');
  }
  async function checkPin(pin) {
    // الطبقة الأصلية تتحقق من PBKDF2 المخزّن داخليًا وترجع boolean فقط.
    const r = bridge('verifyPin', [pin]);
    if (typeof r === 'boolean') return r;
    if (r && typeof r === 'object' && 'ok' in r) return !!r.ok;
    if (typeof r === 'string') return r === 'true';
    // متصفح بدون جسر: مقارنة هاش فقط، ولا يوجد أي نص صريح محفوظ.
    let hash = '', salt = '';
    try { hash = localStorage.getItem(LS_PIN_HASH) || ''; salt = localStorage.getItem(LS_PIN_SALT) || ''; } catch (e) { }
    if (hash) {
      const got = await sha256Hex(salt + ':' + pin);
      return !!got && got === hash;
    }
    return pin === '2026'; // الافتراضي في أول تشغيل فقط
  }
  function renderDots() {
    $$('#pinDots i').forEach((d, i) => d.classList.toggle('on', i < pinBuf.length));
  }
  function loginFail() {
    const dots = $('#pinDots'), err = $('#loginError');
    dots.classList.remove('shake'); void dots.offsetWidth; dots.classList.add('shake');
    err.textContent = 'رمز الدخول غير صحيح — حاول مرة أخرى';
    haptic(40);
    setTimeout(() => { pinBuf = ''; renderDots(); }, 480);
  }
  let pinChecking = false;
  async function submitPin() {
    if (pinChecking) return;
    if (pinBuf.length !== 4) { $('#loginError').textContent = 'أدخل 4 أرقام للمتابعة'; return; }
    pinChecking = true;
    let ok = false;
    try { ok = await checkPin(pinBuf); } catch (e) { ok = false; }
    pinChecking = false;
    if (!ok) { loginFail(); return; }
    $('#loginError').textContent = '';
    enterApp(false);
  }
  function keyPress(k) {
    if (k === 'del') { pinBuf = pinBuf.slice(0, -1); renderDots(); return; }
    if (k === 'bio') { toast('بصمة الإصبع ستتوفر في تحديث قادم'); return; }
    if (!/^\d$/.test(k)) return;
    $('#loginError').textContent = '';
    pinBuf = (pinBuf + k).slice(0, 4);
    renderDots(); haptic(8);
    if (pinBuf.length === 4) setTimeout(submitPin, 130);
  }
  function bindLogin() {
    $('#loginVer').textContent = 'v' + (M.version || '1.0.0');
    $('#keypad').addEventListener('click', e => {
      const b = e.target.closest('button[data-k]'); if (b) keyPress(b.getAttribute('data-k'));
    });
    $('#loginBtn').addEventListener('click', submitPin);
    $('#guestBtn').addEventListener('click', () => { guest = true; enterApp(true); });
    document.addEventListener('keydown', e => {
      if (loggedIn || $('#loginScreen').classList.contains('is-hidden')) return;
      if (/^\d$/.test(e.key)) keyPress(e.key);
      else if (e.key === 'Backspace') keyPress('del');
      else if (e.key === 'Enter') submitPin();
    });
  }
  function enterApp(isGuest) {
    if (loggedIn) return;
    loggedIn = true; guest = !!isGuest;
    if (!isGuest) setSession(true); // جلسة الضيف لا تُحفظ عند إعادة تشغيل التطبيق
    const ls = $('#loginScreen');
    ls.classList.add('out');
    setTimeout(() => ls.classList.add('is-hidden'), 560);
    $('#app').classList.remove('is-hidden');
    if (started) render(); else initApp();
  }
  function logout() {
    setSession(false);
    loggedIn = false; pinBuf = '';
    closeModal(); closeSheet();
    $('#app').classList.add('is-hidden');
    const ls = $('#loginScreen');
    ls.classList.remove('out', 'is-hidden');
    renderDots();
    toast('تم تسجيل الخروج');
  }

  /* ---------- هيكل العرض ---------- */
  function updateTopSub() {
    const el = $('#topSub'); if (!el) return;
    const official = +B.ctotal[13] || 0;
    el.textContent = pc(official, 2) + ' تنفيذ رسمي · ' + Object.keys(B.roads).length + ' طريق · ' + nf(state.sections.length) + ' استلام'
      + (guest ? ' · ضيف' : '');
  }
  function render() {
    if (!loggedIn) return;
    $$('#bottomnav button').forEach(b => b.classList.toggle('active', b.getAttribute('data-tab') === ui.tab));
    const view = $('#view');
    view.className = 'view' + (ui.tab === 'map' ? ' map-view' : '');
    let html = '';
    if (ui.detailRoad && ui.tab === 'roads') html = renderRoadDetail(ui.detailRoad);
    else if (ui.tab === 'home') html = renderHome();
    else if (ui.tab === 'map') html = renderMapShell();
    else if (ui.tab === 'roads') html = renderRoads();
    else if (ui.tab === 'exec') html = renderExec();
    else if (ui.tab === 'tests') html = renderTests();
    else if (ui.tab === 'more') html = renderMore();
    view.innerHTML = html;
    view.scrollTop = 0;
    view.classList.remove('enter'); void view.offsetWidth; view.classList.add('enter');
    updateTopSub(); updateSyncChip();
    if (ui.tab === 'home') afterHome();
    else if (ui.tab === 'map') afterMap();
    else if (ui.tab === 'tests') afterTests();
    else if (ui.tab === 'exec') validateExec();
  }
  function goTab(tab) {
    if (ui.tab === 'roads' && ui.detailRoad && tab !== 'roads') ui.detailRoad = '';
    ui.tab = tab; render(); haptic(8);
  }
  function sectionCountFor(road) { return state.sections.filter(s => s.road === road).length; }
  function testCountFor(road) { return state.tests.filter(t => t.road === road).length; }
  function roadPct(st) {
    if (!st) return 0;
    return (st.form.p + st.g1.p + st.g2.p) / 3;
  }
  function ivChips(list, cls, max) {
    max = max || 8;
    if (!list.length) return '<span class="muted tiny">—</span>';
    let h = list.slice(0, max).map(x => '<span class="iv ' + (cls || '') + '">' + esc(C.fmtStation(x[0])) + ' → ' + esc(C.fmtStation(x[1])) + '</span>').join('');
    if (list.length > max) h += '<span class="iv">+' + (list.length - max) + '</span>';
    return h;
  }
  /* ---------- الرئيسية ---------- */
  function weeklyData() {
    // تجميع الاستلامات آخر 10 أسابيع (تنتهي عند أسبوع آخر تاريخ استلام رسمي).
    const maxD = new Date((B.secsAsOf || today()) + 'T00:00:00');
    const end = mondayOf(maxD);
    const weeks = [];
    for (let i = 9; i >= 0; i--) {
      const s = new Date(end); s.setDate(s.getDate() - 7 * i);
      weeks.push({ start: s, end: new Date(s.getTime() + 7 * 864e5), form: 0, g1: 0, g2: 0 });
    }
    state.sections.forEach(sec => {
      const d = new Date(sec.date + 'T00:00:00');
      if (isNaN(d.getTime())) return;
      for (const w of weeks) {
        if (d >= w.start && d < w.end) {
          const k = sec.layer;
          if (w[k] !== undefined) w[k] += Math.max(0, sec.to - sec.from);
          break;
        }
      }
    });
    return weeks;
  }
  function mondayOf(d) {
    const x = new Date(d.getFullYear(), d.getMonth(), d.getDate());
    x.setDate(x.getDate() - ((x.getDay() + 6) % 7));
    return x;
  }
  function renderHome() {
    const t = getTotals(), st = getStats();
    const official = +B.ctotal[13] || 0;
    const computed = t.len ? (100 * (t.form + t.g1 + t.g2) / (3 * t.len)) : 0;
    const unlinked = !state.settings.linkedName;
    const noGeo = state.sections.filter(s => !B.roads[s.road]).length;
    const appAdded = state.sections.filter(s => s.source === 'app').length;
    const latest = state.sections.slice().sort((a, b) => String(b.date).localeCompare(String(a.date)) || String(b.id).localeCompare(String(a.id))).slice(0, 6);
    const cos = B.comps.map((c, i) => {
      const col = C.companyColor(c[0]);
      return '<button class="company-card" data-act="filterRoads" data-co="' + attr(c[0]) + '" style="--co:' + col + '">' +
        '<h4><i class="dot" style="background:' + col + '"></i>' + esc(c[0]) + '</h4>' +
        '<div class="big">' + pc(c[13], 2) + '</div><div class="tiny muted">طول ' + esc(c[1]) + ' كم · فرمة ' + pc(c[7], 0) + '</div>' +
        '<div class="mini-bars"><i style="width:' + clamp(c[7], 0, 100) + '%;background:' + C.LAYERS[0].c + '"></i>' +
        '<i style="width:' + clamp(c[10], 0, 100) + '%;background:' + C.LAYERS[1].c + '"></i>' +
        '<i style="width:' + clamp(c[12], 0, 100) + '%;background:' + C.LAYERS[2].c + '"></i></div></button>';
    }).join('');

    return '<div class="stagger">' +
      '<div class="card hero"><div class="hero-grid">' +
      '<div class="ring-box"><svg viewBox="0 0 146 146"><defs><linearGradient id="ringGrad" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f7d79a"/><stop offset=".6" stop-color="#e5ae4f"/><stop offset="1" stop-color="#2dd4bf"/></linearGradient></defs>' +
      '<circle class="ring-c" cx="73" cy="73" r="61"/><circle id="ringValue" class="ring-v" cx="73" cy="73" r="61" stroke-dasharray="0 383.3"/></svg>' +
      '<div class="ring-txt"><b>' + pc(official, 1) + '</b><span>تنفيذ رسمي</span></div></div>' +
      '<div><h2>' + esc(greeting()) + (state.settings.userName ? '، ' + esc(state.settings.userName) : '') + '</h2>' +
      '<div class="date">' + esc(arDate(new Date())) + ' · الموقف حتى ' + esc(B.asOf || '23/11/2026') + '</div>' +
      '<div class="official"><span class="pill gold">الشبكة الرئيسية ' + pc(official, 2) + '</span>' +
      '<span class="pill teal">محسوب من الاستلامات ' + pc(computed, 1) + '</span>' +
      '<span class="pill">' + nf(appAdded) + ' إضافة من التطبيق</span></div></div></div></div>' +

      '<div class="kpi-grid">' +
      '<div class="kpi"><b>' + (t.len / 1000).toFixed(1) + '</b><span>كم إجمالي الطرق</span><i style="background:var(--gold)"></i></div>' +
      '<div class="kpi"><b>' + pc(B.ctotal[7], 1) + '</b><span>فرمة (رسمي)</span><i style="background:' + C.LAYERS[0].c + '"></i></div>' +
      '<div class="kpi"><b>' + pc(B.ctotal[10], 1) + '</b><span>زلطية أولى</span><i style="background:' + C.LAYERS[1].c + '"></i></div>' +
      '<div class="kpi"><b>' + pc(B.ctotal[12], 1) + '</b><span>زلطية ثانية</span><i style="background:' + C.LAYERS[2].c + '"></i></div>' +
      '<div class="kpi"><b>' + nf(B.ctotal[8]) + '</b><span>متبقي الفرمة (م.ط)</span><i style="background:var(--red)"></i></div>' +
      '<div class="kpi"><b>' + nf(state.tests.length) + '</b><span>اختبارات مسجلة</span><i style="background:var(--teal)"></i></div>' +
      '</div>' +
      '<div class="info mt10">محسوب من الاستلامات: فرمة ' + nf(t.form) + ' م · زلطية أولى ' + nf(t.g1) + ' م · زلطية ثانية ' + nf(t.g2) + ' م (اتحاد فترات الاستلام، غير الأرقام الرسمية).</div>' +

      '<div class="quick-grid mt14">' +
      '<button class="quick" data-act="newSection"><span class="qi">➕</span> إضافة قطاع</button>' +
      '<button class="quick" data-act="newTest"><span class="qi">🧪</span> إضافة اختبار</button>' +
      '<button class="quick" data-act="exportKmz"><span class="qi">🗂️</span> تصدير KMZ</button>' +
      '<button class="quick" data-act="linkKmz"><span class="qi">🔗</span> ربط KMZ</button></div>' +

      '<div class="section-title"><h2>تقدم الطبقات</h2><button class="link" data-act="goTab" data-tab="exec">التنفيذ ←</button></div>' +
      '<div class="card">' + C.LAYERS.map((L, i) => {
        const off = [B.ctotal[7], B.ctotal[10], B.ctotal[12]][i];
        const calc = t.len ? 100 * t[L.k] / t.len : 0;
        return '<div style="margin-bottom:10px"><div class="between"><b style="font-size:12px"><i class="dot" style="background:' + L.c + '"></i>' + esc(L.n) + '</b>' +
          '<span class="tiny muted">رسمي ' + pc(off, 2) + ' · استلامات ' + pc(calc, 1) + '</span></div>' +
          '<div class="progress"><i style="width:' + clamp(calc, 0, 100) + '%;background:' + L.c + '"></i></div>' +
          '<div class="tiny muted mt6">المتبقي حسب الاستلامات: ' + nf(C.intervalsLength(st && st[L.k] ? st[L.k].rem : [])) + ' م</div></div>';
      }).join('') + '</div>' +

      '<div class="section-title"><h2>النشاط الأسبوعي</h2><span class="tiny muted">آخر 10 أسابيع · م.ط</span></div>' +
      '<div class="card"><div class="chart-box"><canvas id="weekChart"></canvas></div>' +
      '<div class="chart-legend">' + C.LAYERS.map(L => '<span><i style="background:' + L.c + '"></i>' + esc(L.n) + '</span>').join('') + '</div></div>' +

      '<div class="section-title"><h2>الشركات (الشبكة الرئيسية)</h2><span class="tiny muted">حتى ' + esc(B.asOf || '') + '</span></div>' +
      '<div class="company-scroll">' + cos + '</div>' +

      '<div class="section-title"><h2>آخر الاستلامات</h2><button class="link" data-act="goTab" data-tab="roads">كل الطرق ←</button></div>' +
      '<div class="card"><div class="feed">' + latest.map(s =>
        '<button class="feed-item" data-act="openRoad" data-road="' + attr(s.road) + '"><span class="fi">' + (s.layer === 'form' ? '🟧' : s.layer === 'g1' ? '🟨' : '🟩') + '</span>' +
        '<span class="grow"><b>' + esc(s.road) + ' · ' + esc(C.fmtStation(s.from)) + ' → ' + esc(C.fmtStation(s.to)) + '</b>' +
        '<small>' + esc(s.company) + ' · ' + esc((C.LAYERS.find(l => l.k === s.layer) || {}).n || s.layer) + '</small></span>' +
        '<span class="end">' + esc(s.date) + '</span></button>').join('') + '</div></div>' +

      '<div class="section-title"><h2>تنبيهات</h2></div>' +
      '<div class="card">' +
      (unlinked ? '<div class="warn mb10">◈ <span>لم يتم ربط ملف KMZ بعد — ستظهر التعديلات في الملف فور الربط. <button class="link" data-act="linkKmz" style="display:inline">اربط الآن</button></span></div>' : '<div class="info mb10">✓ ملف KMZ مرتبط' + (state.settings.lastSync ? ' — آخر مزامنة ' + esc(state.settings.lastSync) : '') + '</div>') +
      '<div class="warn mb10">⚠ <span>' + nf(noGeo) + ' سجل استلام بلا هندسة على الخريطة (3 طرق فرعية) — تظهر في الجداول دون مسار. ملف KML الأصلي يحوي 18 محورًا فقط.</span></div>' +
      '<div class="info">ℹ الأرقام الرسمية من تقارير PDF حتى ' + esc(B.asOf || '') + '، بينما «محسوب من الاستلامات» مشتق من سجلات CSV داخل التطبيق وقد يختلف.</div></div>' +

      '<div class="section-title"><h2>المشروعات</h2></div>' +
      '<div class="project-grid">' +
      '<button class="project-card" data-act="official" data-key="main"><span class="pc-ic">🛣️</span><b>الشبكة الرئيسية</b><small>154.5 كم · 7 شركات</small><div class="pc-p">' + pc(B.ctotal[13], 2) + '</div><div class="progress"><i style="width:' + B.ctotal[13] + '%;background:var(--gold)"></i></div></button>' +
      '<button class="project-card" data-act="official" data-key="center"><span class="pc-ic">🏭</span><b>المجمع الخدمي</b><small>6.73 كم · 3 شركات</small><div class="pc-p">' + pc(B.cxt[13], 2) + '</div><div class="progress"><i style="width:' + B.cxt[13] + '%;background:var(--teal)"></i></div></button>' +
      '<button class="project-card" data-act="official" data-key="basins"><span class="pc-ic">🕳️</span><b>الأحواض</b><small>32 حوضًا · 4 شركات</small><div class="pc-p">' + pc(B.bast[6], 2) + '</div><div class="progress"><i style="width:' + B.bast[6] + '%;background:var(--blue)"></i></div></button>' +
      '</div></div>';
  }
  function afterHome() {
    const rv = $('#ringValue');
    if (rv) {
      const circ = 2 * Math.PI * 61, v = (+B.ctotal[13] || 0) / 100;
      requestAnimationFrame(() => { rv.setAttribute('stroke-dasharray', (circ * v).toFixed(2) + ' ' + circ.toFixed(2)); });
    }
    drawWeekly(true);
  }
  function drawWeekly(animate) {
    const cv = $('#weekChart'); if (!cv || !cv.getContext) return;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(200, cv.clientWidth || 600), h = Math.max(100, cv.clientHeight || 160);
    if (cv.width !== Math.round(w * dpr) || cv.height !== Math.round(h * dpr)) {
      cv.width = Math.round(w * dpr); cv.height = Math.round(h * dpr);
    }
    const ctx = cv.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const weeks = weeklyData();
    const max = Math.max(1000, ...weeks.map(w2 => w2.form + w2.g1 + w2.g2)) * 1.15;
    const pad = { r: 6, l: 6, t: 8, b: 24 };
    const plotH = h - pad.t - pad.b, plotW = w - pad.l - pad.r;
    const bw = Math.min(38, plotW / weeks.length * .62);
    const draw = p => {
      ctx.clearRect(0, 0, w, h);
      ctx.strokeStyle = 'rgba(120,150,200,.13)'; ctx.lineWidth = 1;
      for (let i = 0; i <= 3; i++) {
        const y = pad.t + plotH * i / 3;
        ctx.beginPath(); ctx.moveTo(pad.l, y); ctx.lineTo(w - pad.r, y); ctx.stroke();
      }
      weeks.forEach((wk, i) => {
        const cx = pad.l + plotW * (i + .5) / weeks.length;
        let y = pad.t + plotH;
        const vals = [wk.form, wk.g1, wk.g2];
        const total = vals.reduce((a, b) => a + b, 0);
        const scale = total ? (total / max) : 0;
        vals.forEach((v, j) => {
          const hh = (v / (total || 1)) * plotH * scale * p;
          ctx.fillStyle = C.LAYERS[j].c;
          ctx.globalAlpha = .9;
          ctx.fillRect(cx - bw / 2, y - hh, bw, hh);
          y -= hh;
        });
        ctx.globalAlpha = 1;
        ctx.fillStyle = 'rgba(143,163,196,.85)'; ctx.font = '10px Cairo, Tahoma, sans-serif';
        ctx.textAlign = 'center';
        ctx.fillText(String(wk.start.getDate()) + '/' + String(wk.start.getMonth() + 1), cx, h - 7);
      });
    };
    if (animate) {
      const t0 = performance.now();
      const step = now => {
        const q = clamp((now - t0) / 700, 0, 1);
        draw(1 - Math.pow(1 - q, 3));
        if (q < 1) requestAnimationFrame(step);
      };
      requestAnimationFrame(step);
    } else draw(1);
  }

  /* ---------- الخريطة (Canvas offline) ---------- */
  const mapT = { zoom: 1, panX: 0, panY: 0 };
  let mapGeo = null, mapCanvas = null, mapReady = false, pendingFocus = '', gpsPos = null;
  let hitRoads = [], hitTests = [], mapFrame = 0;

  function computeMapGeo() {
    let a = 180, b = -180, c = 90, d = -90;
    for (const id in B.roads) for (const p of B.roads[id].parts) for (const q of p.pts) {
      a = Math.min(a, q[0]); b = Math.max(b, q[0]); c = Math.min(c, q[1]); d = Math.max(d, q[1]);
    }
    const clat = (c + d) / 2;
    mapGeo = {
      minLon: a, maxLon: b, minLat: c, maxLat: d,
      clon: (a + b) / 2, clat: clat,
      kx: 111320 * Math.cos(clat * Math.PI / 180), ky: 110540
    };
  }
  function projectXY(lon, lat) {
    const w = mapCanvas ? (mapCanvas.clientWidth || 900) : 900;
    const h = mapCanvas ? (mapCanvas.clientHeight || 700) : 700;
    // إسقاط مسطّح تقريبي حول مركز المشروع — كافٍ لمدى 5 كم ويحافظ على النسب.
    return [w / 2 + (lon - mapGeo.clon) * mapGeo.kx * mapT.zoom + mapT.panX,
      h / 2 - (lat - mapGeo.clat) * mapGeo.ky * mapT.zoom + mapT.panY];
  }
  function fitMap() {
    if (!mapCanvas || !mapGeo) return;
    const w = mapCanvas.clientWidth || 900, h = mapCanvas.clientHeight || 700;
    const sx = (mapGeo.maxLon - mapGeo.minLon) * mapGeo.kx || 1;
    const sy = (mapGeo.maxLat - mapGeo.minLat) * mapGeo.ky || 1;
    mapT.zoom = clamp(Math.min((w - 70) / sx, (h - 130) / sy), .02, 10);
    mapT.panX = 0; mapT.panY = 0;
  }
  function fitRoad(id) {
    const r = B.roads[id]; if (!r || !mapCanvas) return;
    let a = 180, b = -180, c = 90, d = -90;
    r.parts.forEach(p => p.pts.forEach(q => { a = Math.min(a, q[0]); b = Math.max(b, q[0]); c = Math.min(c, q[1]); d = Math.max(d, q[1]); }));
    const w = mapCanvas.clientWidth || 900, h = mapCanvas.clientHeight || 700;
    const sx = Math.max(200, (b - a) * mapGeo.kx), sy = Math.max(200, (d - c) * mapGeo.ky);
    mapT.zoom = clamp(Math.min((w - 120) / sx, (h - 320) / sy), .02, 12);
    const midLon = (a + b) / 2, midLat = (c + d) / 2;
    mapT.panX = -(midLon - mapGeo.clon) * mapGeo.kx * mapT.zoom;
    mapT.panY = (midLat - mapGeo.clat) * mapGeo.ky * mapT.zoom;
  }
  function mapRedraw() {
    if (mapFrame) return;
    mapFrame = requestAnimationFrame(() => { mapFrame = 0; drawMap(); });
  }
  function renderMapShell() {
    const modes = [['status', 'الحالة'], ['form', 'الفرمة'], ['g1', 'زلطية 1'], ['g2', 'زلطية 2'], ['company', 'الشركة'], ['tests', 'الاختبارات']];
    return '<div class="map-wrap">' +
      '<canvas id="mapCanvas"></canvas>' +
      '<div class="map-top"><div class="chips">' + modes.map(m =>
        '<button class="chip' + (ui.mapMode === m[0] ? ' on' : '') + '" data-act="mapMode" data-mode="' + m[0] + '">' + m[1] + '</button>').join('') + '</div>' +
      '<div class="chips"><button class="chip' + (!ui.mapCompany ? ' on' : '') + '" data-act="mapCompany" data-co="">كل الشركات</button>' +
      C.COS.map(co => '<button class="chip' + (ui.mapCompany === co ? ' on' : '') + '" data-act="mapCompany" data-co="' + attr(co) + '"><i class="dot" style="background:' + C.companyColor(co) + '"></i>' + esc(C.companyBase(co)) + '</button>').join('') + '</div></div>' +
      '<div class="map-tools">' +
      '<button data-act="mapZoomIn" title="تكبير">＋</button><button data-act="mapZoomOut" title="تصغير">－</button>' +
      '<button data-act="mapFit" title="ملاءمة">⤢</button><button class="' + (ui.mapStations ? 'on' : '') + '" data-act="mapStations" title="استيشنات">𝟎</button>' +
      '<button data-act="mapGps" title="موقعي">◎</button><button data-act="newSection" title="إضافة قطاع">＋</button></div>' +
      '<div class="legend"><div><i class="dot" style="background:' + C.LAYERS[0].c + '"></i>فرمة</div><div><i class="dot" style="background:' + C.LAYERS[1].c + '"></i>زلطية أولى</div>' +
      '<div><i class="dot" style="background:' + C.LAYERS[2].c + '"></i>زلطية ثانية</div><div><span style="border-top:2px dashed #fff;width:10px;display:inline-block"></span>متبقي</div>' +
      '<div><i class="dot round" style="background:var(--green)"></i>اختبار مطابق</div></div>' +
      '<div class="map-scale" id="mapScale">—</div></div>';
  }
  function afterMap() {
    if (!mapGeo) computeMapGeo();
    mapCanvas = $('#mapCanvas'); if (!mapCanvas) return;
    if (!mapReady) { fitMap(); mapReady = true; }
    if (pendingFocus) { fitRoad(pendingFocus); pendingFocus = ''; }
    const cv = mapCanvas;
    const pointers = new Map();
    let panStart = null, pinchStart = null;
    const local = e => {
      const rc = cv.getBoundingClientRect();
      return [e.clientX - rc.left, e.clientY - rc.top];
    };
    cv.addEventListener('pointerdown', e => {
      cv.setPointerCapture(e.pointerId);
      const p = local(e); pointers.set(e.pointerId, p);
      if (pointers.size === 1) panStart = { x: p[0], y: p[1], px: mapT.panX, py: mapT.panY, moved: false };
      else if (pointers.size === 2) {
        const arr = Array.from(pointers.values());
        pinchStart = { d: Math.hypot(arr[0][0] - arr[1][0], arr[0][1] - arr[1][1]) || 1, z: mapT.zoom };
        panStart = null;
      }
    });
    cv.addEventListener('pointermove', e => {
      if (!pointers.has(e.pointerId)) return;
      const p = local(e); pointers.set(e.pointerId, p);
      if (pointers.size === 2 && pinchStart) {
        const arr = Array.from(pointers.values());
        mapT.zoom = clamp(pinchStart.z * (Math.hypot(arr[0][0] - arr[1][0], arr[0][1] - arr[1][1]) || 1) / pinchStart.d, .02, 14);
        mapRedraw();
      } else if (panStart) {
        const dx = p[0] - panStart.x, dy = p[1] - panStart.y;
        if (Math.abs(dx) + Math.abs(dy) > 4) panStart.moved = true;
        mapT.panX = panStart.px + dx; mapT.panY = panStart.py + dy;
        mapRedraw();
      }
    });
    const end = e => {
      const p = pointers.get(e.pointerId);
      if (p && panStart && !panStart.moved && pointers.size === 1) mapTap(p[0], p[1]);
      pointers.delete(e.pointerId);
      if (pointers.size < 2) pinchStart = null;
      if (!pointers.size) panStart = null;
    };
    cv.addEventListener('pointerup', end);
    cv.addEventListener('pointercancel', end);
    cv.addEventListener('wheel', e => {
      e.preventDefault();
      mapT.zoom = clamp(mapT.zoom * (e.deltaY < 0 ? 1.12 : .89), .02, 14);
      mapRedraw();
    }, { passive: false });
    mapRedraw();
  }
  function strokePts(ctx, pts, color, width, dash) {
    if (pts.length < 2) return;
    ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]);
    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1]);
    ctx.strokeStyle = color; ctx.lineWidth = width; ctx.setLineDash(dash || []); ctx.stroke(); ctx.setLineDash([]);
  }
  function drawMap() {
    const cv = mapCanvas, ctx = cv && cv.getContext('2d'); if (!ctx || !mapGeo) return;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = cv.clientWidth || 900, h = cv.clientHeight || 700;
    if (cv.width !== Math.round(w * dpr) || cv.height !== Math.round(h * dpr)) {
      cv.width = Math.round(w * dpr); cv.height = Math.round(h * dpr);
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    // شبكة خلفية خفيفة تعطي إحساسًا بالمسافة دون خريطة أونلاين.
    ctx.strokeStyle = 'rgba(120,150,200,.055)'; ctx.lineWidth = 1;
    for (let x = (mapT.panX % 60 + 60) % 60; x < w; x += 60) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke(); }
    for (let y = (mapT.panY % 60 + 60) % 60; y < h; y += 60) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke(); }

    const idx = getIndex(), stats = getStats();
    hitRoads = []; hitTests = [];
    const ids = Object.keys(B.roads).sort(C.roadSort);
    const baseW = clamp(1.2 + mapT.zoom * .6, 1.2, 5);

    ids.forEach(id => {
      const r = B.roads[id];
      r.parts.forEach(p => {
        const pts = p.pts.map(q => projectXY(q[0], q[1]));
        strokePts(ctx, pts, id === ui.mapSelected ? '#f7d79a' : 'rgba(118,139,170,.62)', id === ui.mapSelected ? baseW + 2.5 : baseW);
        hitRoads.push({ id: id, pts: pts });
      });
    });

    const showAllLayers = ui.mapMode === 'status' || ui.mapMode === 'company';
    ids.forEach(id => {
      const st = stats[id] || {};
      C.LAYERS.forEach(L => {
        if (!showAllLayers && ui.mapMode !== L.k) return;
        const cov = st[L.k] ? st[L.k].cov : [];
        const drawOne = (iv, color, wd) => iv.forEach(([a, b]) => {
          const pts = C.sectionLines(B.roads, id, a, b).map(p => p.map(q => projectXY(q[0], q[1]))).filter(p => p.length > 1);
          pts.forEach(pp => strokePts(ctx, pp, color, wd));
        });
        if (ui.mapMode === 'company') {
          if (ui.mapCompany) drawOne(cov, C.companyColor(ui.mapCompany), baseW + 2.2);
          else C.COS.forEach(co => drawOne(C.cover(B.roads, idx, id, L.k, co), C.companyColor(co), baseW + 1.6));
        } else {
          drawOne(cov, L.c, baseW + 2.2);
        }
        if (st[L.k] && (ui.mapMode === 'status' || ui.mapMode === L.k)) {
          drawOne(st[L.k].rem, 'rgba(255,255,255,.55)', Math.max(1.5, baseW)); // المتبقي خط متقطع
        }
      });
    });

    // أسماء الطرق
    ctx.font = '600 11px Cairo, Tahoma, sans-serif'; ctx.textAlign = 'center';
    ids.forEach(id => {
      const p = B.roads[id].parts.slice().sort((a, b) => (b.end - b.off) - (a.end - a.off))[0];
      if (!p) return;
      const mid = p.pts[Math.floor(p.pts.length / 2)];
      const xy = projectXY(mid[0], mid[1]);
      if (xy[0] < -30 || xy[0] > w + 30 || xy[1] < -20 || xy[1] > h + 20) return;
      ctx.fillStyle = 'rgba(5,12,22,.75)';
      const tw = ctx.measureText(id).width + 10;
      ctx.fillRect(xy[0] - tw / 2, xy[1] - 22, tw, 16);
      ctx.fillStyle = id === ui.mapSelected ? '#f7d79a' : '#c9d8ef';
      ctx.fillText(id, xy[0], xy[1] - 10);
    });

    if (ui.mapStations && mapT.zoom > .12) {
      ctx.font = '9px Cairo, Tahoma, sans-serif'; ctx.fillStyle = 'rgba(94,234,212,.85)';
      ids.forEach(id => {
        const r = B.roads[id];
        const set = new Set();
        r.parts.forEach(p => { let st = Math.ceil(p.off / 1000) * 1000; while (st <= p.end) { set.add(st); st += 1000; } set.add(p.end); });
        Array.from(set).sort((a, b) => a - b).forEach(st => {
          const q = C.pointAt(B.roads, id, st); if (!q) return;
          const xy = projectXY(q[0], q[1]);
          if (xy[0] < 0 || xy[0] > w || xy[1] < 0 || xy[1] > h) return;
          ctx.beginPath(); ctx.arc(xy[0], xy[1], 2, 0, 7); ctx.fill();
          if (st % 1000 === 0) ctx.fillText(C.fmtStation(st), xy[0] + 4, xy[1] - 4);
        });
      });
    }

    if (ui.mapMode === 'tests' || ui.mapMode === 'status') {
      state.tests.forEach(t => {
        const q = C.pointAt(B.roads, t.road, t.from); if (!q) return;
        const xy = projectXY(q[0], q[1]);
        const col = t.status === 'pass' ? '#22c55e' : t.status === 'fail' ? '#ef4444' : '#fbbf24';
        ctx.beginPath(); ctx.arc(xy[0], xy[1], 6, 0, 7); ctx.fillStyle = col; ctx.fill();
        ctx.lineWidth = 2; ctx.strokeStyle = 'rgba(4,10,18,.9)'; ctx.stroke();
        hitTests.push({ id: t.id, x: xy[0], y: xy[1] });
      });
    }
    if (gpsPos) {
      const xy = projectXY(gpsPos.lon, gpsPos.lat);
      ctx.beginPath(); ctx.arc(xy[0], xy[1], 15, 0, 7); ctx.fillStyle = 'rgba(79,140,255,.18)'; ctx.fill();
      ctx.beginPath(); ctx.arc(xy[0], xy[1], 6, 0, 7); ctx.fillStyle = '#4f8cff'; ctx.fill();
      ctx.lineWidth = 2; ctx.strokeStyle = '#fff'; ctx.stroke();
    }
    const scaleEl = $('#mapScale');
    if (scaleEl) { const m = 500 * mapT.zoom; scaleEl.textContent = m > 12 ? '━ ' + Math.round(m) + ' م' : '━ 500 م'; }
  }
  function segDist(p, a, b) {
    const dx = b[0] - a[0], dy = b[1] - a[1];
    const l = dx * dx + dy * dy;
    const t = l ? clamp(((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l, 0, 1) : 0;
    return Math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy));
  }
  function mapTap(x, y) {
    let best = null, bd = 18;
    hitRoads.forEach(h => {
      for (let i = 1; i < h.pts.length; i++) {
        const d = segDist([x, y], h.pts[i - 1], h.pts[i]);
        if (d < bd) { bd = d; best = { type: 'road', id: h.id }; }
      }
    });
    if (!best) {
      hitTests.forEach(h => { const d = Math.hypot(h.x - x, h.y - y); if (d < 16) best = { type: 'test', id: h.id }; });
    }
    if (!best) { closeSheet(); return; }
    if (best.type === 'road') { ui.mapSelected = best.id; openRoadSheet(best.id); mapRedraw(); haptic(10); }
    else openTestDetail(best.id);
  }
  function openRoadSheet(id) {
    const r = B.roads[id], st = getStats()[id]; if (!r) return;
    const cos = C.roadCompanies(B.roads, getIndex(), id);
    const secs = state.sections.filter(s => s.road === id);
    const tests = state.tests.filter(t => t.road === id);
    openSheet('<div class="sheet-head"><div class="grow"><h3>' + esc(id) + '</h3>' +
      '<div class="tiny muted">طول ' + nf(r.len) + ' م · ' + esc(C.fmtStation(r.start)) + ' → ' + esc(C.fmtStation(r.end)) + '</div></div>' +
      '<button class="close-x" data-act="closeSheet">✕</button></div>' +
      '<div class="progress mb10"><i style="width:' + clamp(roadPct(st), 0, 100) + '%;background:var(--gold)"></i></div>' +
      C.LAYERS.map(L => '<div class="progress-row"><span>' + esc(L.n) + '</span><div class="progress thin"><i style="width:' + clamp(st[L.k].p, 0, 100) + '%;background:' + L.c + '"></i></div><span class="val">' + pc(st[L.k].p, 1) + '</span></div>').join('') +
      '<div class="divider"></div><div class="tiny muted mb6">الشركات: ' + (cos.length ? cos.map(c => '<span class="pill" style="border-color:' + C.companyColor(c) + '"><i class="dot" style="background:' + C.companyColor(c) + '"></i>' + esc(c) + '</span>').join(' ') : 'لا توجد استلامات') + '</div>' +
      C.LAYERS.map(L => '<div style="margin-top:6px"><span class="tiny muted">' + esc(L.n) + ' — المتبقي ' + nf(C.intervalsLength(st[L.k].rem)) + ' م</span><div class="iv-list">' + ivChips(st[L.k].rem, 'rem', 8) + '</div></div>').join('') +
      '<div class="divider"></div><div class="row wrap"><span class="pill">' + nf(secs.length) + ' قطاع</span><span class="pill">' + nf(tests.length) + ' اختبار</span>' +
      '<span class="pill gold">' + nf(r.len) + ' م</span></div>' +
      '<div class="row wrap mt14"><button class="btn btn-primary btn-sm" data-act="newSection" data-road="' + attr(id) + '">إضافة قطاع هنا</button>' +
      '<button class="btn btn-dark btn-sm" data-act="openRoad" data-road="' + attr(id) + '">تفاصيل الطريق</button>' +
      '<button class="btn btn-dark btn-sm" data-act="focusRoad" data-road="' + attr(id) + '">تركيز على الخريطة</button>' +
      '<button class="btn btn-ghost btn-sm" data-act="exportKmz">تصدير KMZ</button></div>');
  }
  function showRoadOnMap(id) {
    ui.tab = 'map'; ui.mapSelected = id; pendingFocus = id; closeSheet(); closeModal(); render();
  }

  /* ---------- الطرق ---------- */
  function filteredRoads() {
    const q = ui.roadQuery.trim().toUpperCase();
    let ids = Object.keys(B.roads);
    if (ui.roadCompany) ids = ids.filter(id => C.roadCompanies(B.roads, getIndex(), id).some(c => C.companyBase(c) === C.companyBase(ui.roadCompany)));
    if (q) ids = ids.filter(id => id.toUpperCase().includes(q) || String(B.roads[id].len).includes(q));
    if (ui.roadSort === 'len') ids.sort((a, b) => B.roads[b].len - B.roads[a].len);
    else if (ui.roadSort === 'progress') ids.sort((a, b) => roadPct(getStats()[b]) - roadPct(getStats()[a]));
    else ids.sort(C.roadSort);
    return ids;
  }
  function roadListHTML() {
    const ids = filteredRoads(), stats = getStats();
    if (!ids.length) return '<div class="empty"><span class="big">🔍</span>لا توجد طرق مطابقة للبحث أو الفلتر</div>';
    return ids.map(id => {
      const r = B.roads[id], st = stats[id] || {}, cos = C.roadCompanies(B.roads, getIndex(), id);
      const remM = C.intervalsLength(st.form ? st.form.rem : []) + C.intervalsLength(st.g1 ? st.g1.rem : []) + C.intervalsLength(st.g2 ? st.g2.rem : []);
      return '<button class="road-card" data-act="openRoad" data-road="' + attr(id) + '">' +
        '<div class="rc-head"><h4>' + esc(id) + '</h4><span class="len">' + (r.len / 1000).toFixed(2) + ' كم</span>' +
        '<span class="cos">' + cos.slice(0, 5).map(c => '<i class="dot round" title="' + attr(c) + '" style="background:' + C.companyColor(c) + '"></i>').join('') + '</span></div>' +
        C.LAYERS.map(L => '<div class="progress-row"><span>' + esc(L.n === 'زلطية أولى' ? 'ز1' : L.n === 'زلطية ثانية' ? 'ز2' : 'فرمة') + '</span>' +
          '<div class="progress thin"><i style="width:' + clamp(st[L.k] ? st[L.k].p : 0, 0, 100) + '%;background:' + L.c + '"></i></div>' +
          '<span class="val">' + pc(st[L.k] ? st[L.k].p : 0, 0) + '</span></div>').join('') +
        '<div class="between mt10"><span class="pill gold">' + pc(roadPct(st), 1) + ' إجمالي</span>' +
        '<span class="tiny muted">متبقي ' + (remM / 1000).toFixed(1) + ' كم</span></div></button>';
    }).join('');
  }
  function renderRoads() {
    const unmapped = (M.csv && M.csv.unmapped) || [];
    return '<div class="searchbar"><span class="si">⌕</span><input id="roadSearch" data-f="roadQuery" placeholder="ابحث باسم الطريق أو الطول…" value="' + attr(ui.roadQuery) + '"></div>' +
      '<div class="filter-row"><select class="select" data-f="roadCompany"><option value="">كل الشركات</option>' +
      B.comps.map(c => '<option value="' + attr(c[0]) + '"' + (ui.roadCompany === c[0] ? ' selected' : '') + '>' + esc(c[0]) + '</option>').join('') + '</select>' +
      '<select class="select" data-f="roadSort"><option value="id"' + (ui.roadSort === 'id' ? ' selected' : '') + '>حسب الرقم</option>' +
      '<option value="len"' + (ui.roadSort === 'len' ? ' selected' : '') + '>حسب الطول</option>' +
      '<option value="progress"' + (ui.roadSort === 'progress' ? ' selected' : '') + '>حسب التنفيذ</option></select></div>' +
      '<div class="between mb10"><span class="tiny muted" id="roadCount">' + nf(filteredRoads().length) + ' طريق</span>' +
      '<button class="link" data-act="exportKmz">تصدير KMZ ◈</button></div>' +
      '<div class="road-grid" id="roadList">' + roadListHTML() + '</div>' +
      (unmapped.length ? '<div class="card mt14"><h3>⚠ طرق في CSV بلا هندسة</h3>' +
        '<div class="tiny muted mb10">تظهر بياناتها في السجلات دون مسار على الخريطة:</div><div class="row wrap">' +
        unmapped.map(x => '<button class="pill orange" data-act="showUnmapped" data-road="' + attr(x) + '">' + esc(x) + '</button>').join('') + '</div></div>' : '');
  }
  function renderRoadDetail(id) {
    const r = B.roads[id];
    if (!r) { ui.detailRoad = ''; return renderRoads(); }
    const st = getStats()[id], cos = C.roadCompanies(B.roads, getIndex(), id);
    const secs = state.sections.filter(s => s.road === id).slice().sort((a, b) => String(b.date).localeCompare(String(a.date)) || a.from - b.from);
    const tests = state.tests.filter(t => t.road === id);
    const shown = ui.showAllSections ? secs : secs.slice(0, 36);
    const layers = C.LAYERS.map(L => {
      const x = st[L.k];
      return '<div class="layer-block"><div class="lb-head"><i class="dot" style="background:' + L.c + '"></i>' + esc(L.n) +
        '<span class="lb-meta">' + pc(x.p, 2) + ' · منفذ ' + nf(x.m) + ' م · متبقي ' + nf(C.intervalsLength(x.rem)) + ' م</span></div>' +
        '<div class="progress"><i style="width:' + clamp(x.p, 0, 100) + '%;background:' + L.c + '"></i></div>' +
        '<div class="iv-list mt6">' + ivChips(x.cov, 'cov', 10) + '</div>' +
        '<div class="iv-list">' + ivChips(x.rem, 'rem', 10) + '</div></div>';
    }).join('');
    const companyRows = cos.map(co => {
      const lens = C.LAYERS.map(L => C.intervalsLength(C.cover(B.roads, getIndex(), id, L.k, co)));
      return '<div class="section-row"><i class="dot" style="background:' + C.companyColor(co) + '"></i><b>' + esc(co) + '</b>' +
        '<span class="co grow">' + C.LAYERS.map((L, i) => L.n.slice(0, 2) + ' ' + nf(lens[i]) + ' م').join(' · ') + '</span></div>';
    }).join('');
    return '<div class="road-detail-head"><button class="back" data-act="backRoads" title="رجوع">←</button>' +
      '<div class="grow"><h2>' + esc(id) + '</h2><small>' + nf(r.len) + ' م · ' + esc(C.fmtStation(r.start)) + ' → ' + esc(C.fmtStation(r.end)) + ' · ' + r.parts.length + ' جزء</small></div>' +
      '<button class="btn btn-dark btn-sm" data-act="showRoadMap" data-road="' + attr(id) + '">🗺️ خريطة</button></div>' +
      '<div class="stat-strip"><div class="s"><b>' + nf(r.len) + '</b><span>الطول (م)</span></div>' +
      '<div class="s"><b>' + nf(secs.length) + '</b><span>استلامات</span></div>' +
      '<div class="s"><b>' + nf(tests.length) + '</b><span>اختبارات</span></div>' +
      '<div class="s"><b>' + pc(roadPct(st), 1) + '</b><span>تنفيذ متوسط</span></div></div>' +
      '<div class="card"><h3>تقدم الطبقات</h3>' + layers + '</div>' +
      '<div class="card"><h3>الشركات</h3>' + (companyRows || '<div class="empty">لا توجد استلامات مسجلة لهذا الطريق</div>') + '</div>' +
      '<div class="card"><div class="between"><h3>سجل الاستلامات</h3><span class="tiny muted">' + nf(secs.length) + ' سجل</span></div>' +
      '<div class="table-wrap"><table class="data"><thead><tr><th>من</th><th>إلى</th><th>الطبقة</th><th>الشركة</th><th>التاريخ</th><th>المصدر</th><th>—</th></tr></thead><tbody>' +
      shown.map(s => '<tr><td>' + esc(C.fmtStation(s.from)) + '</td><td>' + esc(C.fmtStation(s.to)) + '</td><td>' + esc((C.LAYERS.find(l => l.k === s.layer) || {}).n || s.layer) + '</td>' +
        '<td>' + esc(s.company) + '</td><td>' + esc(s.date) + '</td><td>' + esc(s.source) + '</td>' +
        '<td><button class="btn btn-sm btn-ghost" data-act="editSection" data-id="' + attr(s.id) + '">تعديل</button> ' +
        '<button class="btn btn-sm btn-danger" data-act="deleteSection" data-id="' + attr(s.id) + '">×</button></td></tr>').join('') +
      '</tbody></table></div>' + (secs.length > 36 ? '<button class="btn btn-ghost btn-block mt10" data-act="toggleSections">' + (ui.showAllSections ? 'عرض أقل' : 'عرض كل ' + nf(secs.length) + ' سجل') + '</button>' : '') + '</div>' +
      '<div class="card"><h3>اختبارات الطريق</h3>' + (tests.length ? tests.map(t =>
        '<div class="section-row"><span>' + esc((C.TEST_MAP[t.type] || {}).icon || '🧪') + '</span><b>' + esc((C.TEST_MAP[t.type] || {}).n || t.type) + '</b>' +
        '<span class="co">' + esc(C.fmtStation(t.from)) + '</span><span class="status-badge status-' + esc(t.status) + '">' + statusName(t.status) + '</span>' +
        '<button class="btn btn-sm btn-ghost" data-act="testDetail" data-id="' + attr(t.id) + '">عرض</button></div>').join('') : '<div class="empty">لا توجد اختبارات لهذا الطريق</div>') + '</div>' +
      '<div class="info mb10">ℹ ملاحظات: الاستيشن بصيغة <b>0+000</b>. القطاعات المتداخلة بين الشركات تُحسب اتحادًا للإجمالي، وبشكل منفصل لكل شركة. الفجوات بين أجزاء الطريق لا تُغطى.</div>' +
      '<div class="row wrap"><button class="btn btn-primary" data-act="newSection" data-road="' + attr(id) + '">إضافة قطاع</button>' +
      '<button class="btn btn-teal" data-act="newTest" data-road="' + attr(id) + '">إضافة اختبار</button>' +
      '<button class="btn btn-dark" data-act="exportKmz">تصدير KMZ</button></div>';
  }
  function statusName(s) { return s === 'pass' ? 'مطابق' : s === 'fail' ? 'غير مطابق' : 'قيد المراجعة'; }

  /* ---------- التنفيذ ---------- */
  function remainingTotal() {
    const st = getStats();
    return Object.keys(st).reduce((sum, id) => sum + C.LAYERS.reduce((s, L) => s + C.intervalsLength(st[id][L.k].rem), 0), 0);
  }
  function validateExec() {
    const f = ui.execForm;
    const sec = {
      road: f.road, company: f.company, layer: f.layer,
      from: C.parseStation(f.from), to: C.parseStation(f.to), date: f.date
    };
    const ex = f.editId ? state.sections.filter(s => s.id !== f.editId) : state.sections;
    const v = C.validateSection(B.roads, C.buildIndex(ex), sec, { checkDuplicate: true, sections: ex });
    const el = $('#execValidation'); if (!el) return v;
    let txt = [];
    if (v.ok) txt.push('<span class="teal">✓ صالح — الفرق ' + nf(Math.max(0, sec.to - sec.from)) + ' م</span>');
    v.errors.forEach(e => txt.push('✕ ' + esc(e)));
    v.warns.forEach(w => txt.push('⚠ ' + esc(w)));
    el.className = 'validation ' + (v.errors.length ? 'err' : v.warns.length ? 'warn' : 'ok');
    el.innerHTML = txt.join('<br>');
    return v;
  }
  function renderExec() {
    const f = ui.execForm;
    const added = state.sections.filter(s => s.source === 'app').length;
    const addedByMe = state.sections.filter(s => s.source !== 'csv');
    let recent = addedByMe.slice().sort((a, b) => String(b.createdAt || b.date).localeCompare(String(a.createdAt || a.date))).slice(0, 15);
    if (ui.execFilter === 'all') recent = state.sections.slice().sort((a, b) => String(b.date).localeCompare(String(a.date))).slice(0, 15);
    const st = getStats();
    const rem = [];
    C.LAYERS.forEach(L => {
      Object.keys(st).forEach(id => {
        const list = st[id][L.k].rem;
        if (list.length) rem.push({ id: id, L: L, list: list, m: C.intervalsLength(list) });
      });
    });
    rem.sort((a, b) => b.m - a.m);
    const shownRem = ui.showAllRemaining ? rem : rem.slice(0, 10);
    const rf = ui.recordsFilter.trim().toUpperCase();
    let records = state.sections.filter(s =>
      (!ui.recordsLayer || s.layer === ui.recordsLayer) &&
      (!ui.recordsCompany || C.companyBase(s.company) === C.companyBase(ui.recordsCompany)) &&
      (!rf || s.road.toUpperCase().includes(rf) || s.company.includes(rf) || s.note.includes(rf))
    ).slice().sort((a, b) => String(b.date).localeCompare(String(a.date)) || String(a.id).localeCompare(String(b.id)));
    const recShown = records.slice(0, ui.recordsLimit);

    return '<div class="stagger">' +
      '<div class="card hero exec-hero"><div><div class="tiny muted">إجمالي المتبقي (اتحاد الاستلامات)</div>' +
      '<div class="big-num">' + nf(remainingTotal()) + ' <small>م.ط</small></div>' +
      '<div class="tiny muted mt6">إضافاتك: ' + nf(added) + ' قطاعًا · جارٍ حساب التداخل بين الشركات كاتحاد</div></div>' +
      '<div class="row wrap" style="justify-content:flex-end"><button class="btn btn-primary" data-act="newSection">إضافة قطاع</button>' +
      '<button class="btn btn-dark" data-act="exportSectionsCsv">تصدير CSV</button>' +
      '<button class="btn btn-teal" data-act="exportKmz">تصدير KMZ</button></div></div>' +

      '<div class="section-title"><h2>' + (f.editId ? 'تعديل قطاع' : 'نموذج إضافة قطاع منفذ') + '</h2>' +
      '<span class="tiny muted">الاستيشن مثل 0+000</span></div>' +
      '<div class="card" id="sectionForm"><div class="form-grid">' +
      '<div class="field"><label>الشركة</label><select class="select" data-f="exec.company">' +
      C.COS.map(co => '<option value="' + attr(co) + '"' + (f.company === co ? ' selected' : '') + '>' + esc(co) + '</option>').join('') + '</select></div>' +
      '<div class="field"><label>الطريق</label><select class="select" data-f="exec.road">' +
      Object.keys(B.roads).sort(C.roadSort).map(id => '<option value="' + attr(id) + '"' + (f.road === id ? ' selected' : '') + '>' + esc(id) + ' — ' + (B.roads[id].len / 1000).toFixed(2) + ' كم</option>').join('') + '</select></div>' +
      '<div class="field wide"><label>الطبقة</label><div class="seg">' + C.LAYERS.map(L =>
        '<button class="' + (f.layer === L.k ? 'on' : '') + '" data-act="execLayer" data-layer="' + L.k + '"><i class="dot" style="background:' + L.c + '"></i>' + esc(L.n) + '</button>').join('') + '</div></div>' +
      '<div class="field"><label>من استيشن</label><input class="input" inputmode="numeric" dir="ltr" data-f="exec.from" value="' + attr(f.from) + '" placeholder="0+000"></div>' +
      '<div class="field"><label>إلى استيشن</label><input class="input" inputmode="numeric" dir="ltr" data-f="exec.to" value="' + attr(f.to) + '" placeholder="0+120"></div>' +
      '<div class="field"><label>التاريخ</label><input class="input" type="date" data-f="exec.date" value="' + attr(f.date || today()) + '"></div>' +
      '<div class="field wide"><label>ملاحظات</label><textarea class="input" rows="2" data-f="exec.note" placeholder="وصف العمل أو سبب التعديل">' + esc(f.note || '') + '</textarea></div>' +
      '</div><div class="validation" id="execValidation"></div>' +
      '<div class="form-actions"><button class="btn btn-primary" data-act="saveSection">' + (f.editId ? 'حفظ التعديل' : 'حفظ القطاع') + '</button>' +
      '<button class="btn btn-ghost" data-act="resetSection">تفريغ</button></div></div>' +

      '<div class="section-title"><h2>أحدث الإضافات والسجلات</h2><div class="chips" style="padding:0">' +
      '<button class="chip' + (ui.execFilter === 'recent' ? ' on' : '') + '" data-act="execFilter" data-v="recent">إضافاتي</button>' +
      '<button class="chip' + (ui.execFilter === 'all' ? ' on' : '') + '" data-act="execFilter" data-v="all">كل الاستلامات</button></div></div>' +
      '<div class="card"><div class="recent-list">' + (recent.length ? recent.map(s =>
        '<div class="recent-item"><i class="dot" style="background:' + (C.LAYERS.find(l => l.k === s.layer) || { c: '#fff' }).c + '"></i>' +
        '<span class="grow"><b>' + esc(s.road) + ' · ' + esc(C.fmtStation(s.from)) + ' → ' + esc(C.fmtStation(s.to)) + '</b>' +
        '<small class="muted">' + esc(s.company) + ' · ' + esc(s.date) + ' · ' + esc(s.source) + '</small></span>' +
        '<button class="btn btn-sm btn-ghost" data-act="editSection" data-id="' + attr(s.id) + '">تعديل</button>' +
        '<button class="del" data-act="deleteSection" data-id="' + attr(s.id) + '" title="حذف">×</button></div>').join('') :
        '<div class="empty"><span class="big">🧱</span>لا توجد إضافات بعد — استخدم النموذج أعلاه</div>') + '</div></div>' +

      '<div class="section-title"><h2>المتبقي حسب الطبقة</h2><button class="link" data-act="toggleRemaining">' + (ui.showAllRemaining ? 'عرض أقل' : 'عرض الكل') + '</button></div>' +
      C.LAYERS.map(L => '<div class="card remain-layer"><div class="rl-head"><i class="dot" style="background:' + L.c + '"></i>' + esc(L.n) +
        '<span class="sum">' + nf(C.intervalsLength(st && st[L.k] ? st[L.k].rem : [])) + ' م متبقي إجمالًا</span></div>' +
        shownRem.filter(x => x.L.k === L.k).map(x =>
          '<button class="remain-road" data-act="prefillRemain" data-layer="' + L.k + '" data-road="' + attr(x.id) + '" data-from="' + clamp(x.list[0][0], 0, x.list[0][1]) + '" data-to="' + x.list[0][1] + '">' +
          '<span class="id">' + esc(x.id) + '</span><span class="ivs">' + ivChips(x.list.slice(0, 4), 'rem', 4) + '</span>' +
          '<span class="go">' + nf(x.m) + ' م</span></button>').join('') + '</div>').join('') +

      '<div class="section-title"><h2>كل السجلات</h2><span class="tiny muted">' + nf(records.length) + ' سجل</span></div>' +
      '<div class="card"><div class="filter-row"><input class="input" data-f="recordsFilter" placeholder="بحث بالطريق أو الشركة…" value="' + attr(ui.recordsFilter) + '">' +
      '<select class="select" data-f="recordsLayer"><option value="">كل الطبقات</option>' + C.LAYERS.map(L => '<option value="' + L.k + '"' + (ui.recordsLayer === L.k ? ' selected' : '') + '>' + esc(L.n) + '</option>').join('') + '</select>' +
      '<select class="select" data-f="recordsCompany"><option value="">كل الشركات</option>' + C.COS.map(co => '<option value="' + attr(co) + '"' + (ui.recordsCompany === co ? ' selected' : '') + '>' + esc(co) + '</option>').join('') + '</select></div>' +
      '<div class="table-wrap"><table class="data"><thead><tr><th>الطريق</th><th>الشركة</th><th>الطبقة</th><th>من</th><th>إلى</th><th>الطول</th><th>التاريخ</th><th>المصدر</th><th>—</th></tr></thead><tbody>' +
      recShown.map(s => '<tr><td><button class="link" data-act="openRoad" data-road="' + attr(s.road) + '">' + esc(s.road) + '</button></td>' +
        '<td>' + esc(s.company) + '</td><td>' + esc(s.layer) + '</td><td>' + esc(C.fmtStation(s.from)) + '</td><td>' + esc(C.fmtStation(s.to)) + '</td>' +
        '<td>' + nf(s.to - s.from) + '</td><td>' + esc(s.date) + '</td><td>' + esc(s.source) + '</td>' +
        '<td><button class="btn btn-sm btn-ghost" data-act="editSection" data-id="' + attr(s.id) + '">تعديل</button> ' +
        '<button class="btn btn-sm btn-danger" data-act="deleteSection" data-id="' + attr(s.id) + '">×</button></td></tr>').join('') + '</tbody></table></div>' +
      (records.length > ui.recordsLimit ? '<button class="btn btn-ghost btn-block mt10" data-act="moreRecords">عرض المزيد (' + nf(records.length - ui.recordsLimit) + ')</button>' : '') + '</div></div>';
  }
  function exportSectionsCsv() {
    const rows = [['road', 'company', 'layer', 'from', 'to', 'date', 'note', 'source', 'id']];
    state.sections.forEach(s => rows.push([s.road, s.company, s.layer, C.fmtStation(s.from), C.fmtStation(s.to), s.date, s.note, s.source, s.id]));
    const csv = '\ufeff' + rows.map(r => r.map(v => '"' + String(v == null ? '' : v).replace(/"/g, '""') + '"').join(',')).join('\r\n');
    if (downloadBlob(csv, 'sections_app_' + today() + '.csv', 'text/csv;charset=utf-8')) toast('تم تصدير ' + nf(state.sections.length) + ' سجل', 'ok');
  }
  function saveSectionForm() {
    const f = ui.execForm;
    const sec = {
      road: f.road, company: f.company, layer: f.layer,
      from: C.parseStation(f.from), to: C.parseStation(f.to), date: f.date,
      note: f.note || ''
    };
    const ex = f.editId ? state.sections.filter(s => s.id !== f.editId) : state.sections;
    const v = C.validateSection(B.roads, C.buildIndex(ex), sec, { checkDuplicate: true, sections: ex });
    if (!v.ok) { toast(v.errors[0], 'err'); validateExec(); return; }
    if (f.editId) {
      const idx = state.sections.findIndex(s => s.id === f.editId);
      if (idx >= 0) state.sections[idx] = Object.assign({}, state.sections[idx], sec);
    } else {
      state.sections.push(Object.assign({ id: newId('app'), source: 'app', createdAt: new Date().toISOString() }, sec));
    }
    ui.execForm = { company: f.company, road: f.road, layer: f.layer, from: '', to: '', date: today(), note: '', editId: '' };
    commit({ toast: f.editId ? 'تم تعديل القطاع وتحديث KMZ' : 'تمت إضافة القطاع وتحديث KMZ', confetti: true });
  }
  function editSection(id) {
    const s = state.sections.find(x => x.id === id); if (!s) return;
    ui.tab = 'exec'; ui.execForm = {
      company: s.company, road: s.road, layer: s.layer, from: C.fmtStation(s.from), to: C.fmtStation(s.to),
      date: s.date || today(), note: s.note || '', editId: s.id
    };
    render();
    setTimeout(() => { const el = $('#sectionForm'); if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' }); }, 80);
  }
  function deleteSection(id) {
    const s = state.sections.find(x => x.id === id); if (!s) return;
    confirmDialog('حذف القطاع', 'سيُحذف استلام ' + s.road + ' من ' + C.fmtStation(s.from) + ' إلى ' + C.fmtStation(s.to) + ' ويُحدَّث KMZ. هل تريد المتابعة؟', () => {
      state.sections = state.sections.filter(x => x.id !== id);
      if (ui.execForm.editId === id) ui.execForm.editId = '';
      commit({ toast: 'تم حذف القطاع' });
    });
  }

  /* ---------- الاختبارات ---------- */
  function filteredTests() {
    return state.tests.filter(t =>
      (!ui.testType || t.type === ui.testType) &&
      (!ui.testRoad || t.road === ui.testRoad) &&
      (ui.testStatus === 'all' || t.status === ui.testStatus)
    ).slice().sort((a, b) => String(b.date).localeCompare(String(a.date)));
  }
  function renderTests() {
    const all = state.tests, passes = all.filter(t => t.status === 'pass').length;
    const fails = all.filter(t => t.status === 'fail').length, pend = all.filter(t => t.status === 'pending').length;
    const cbrs = all.filter(t => t.type === 'cbr' && t.results && t.results.cbr !== undefined).map(t => +t.results.cbr).filter(n => isFinite(n));
    const comps = all.filter(t => t.type === 'field' && t.results && t.results.compaction !== undefined).map(t => +t.results.compaction).filter(n => isFinite(n));
    const avg = a => a.length ? (a.reduce((x, y) => x + y, 0) / a.length).toFixed(1) : '—';
    const rate = (passes + fails) ? (100 * passes / (passes + fails)).toFixed(1) : '—';
    const list = filteredTests();
    const roads = Object.keys(B.roads).filter(id => state.tests.some(t => t.road === id)).sort(C.roadSort);
    return '<div class="stagger">' +
      '<div class="card test-hero"><div class="donut-box"><canvas id="testDonut"></canvas>' +
      '<div class="donut-legend"><b>' + nf(all.length) + ' اختبار مسجل</b>' +
      '<span class="green">مطابق: ' + nf(passes) + '</span><span class="red">غير مطابق: ' + nf(fails) + '</span>' +
      '<span style="color:#fcd34d">قيد المراجعة: ' + nf(pend) + '</span></div></div>' +
      '<div class="kpi-grid mt14"><div class="kpi"><b>' + rate + (rate === '—' ? '' : '%') + '</b><span>نسبة المطابقة</span><i style="background:var(--green)"></i></div>' +
      '<div class="kpi"><b>' + avg(cbrs) + '</b><span>متوسط CBR %</span><i style="background:var(--gold)"></i></div>' +
      '<div class="kpi"><b>' + avg(comps) + '</b><span>متوسط الدمك %</span><i style="background:var(--teal)"></i></div></div></div>' +
      '<div class="row wrap"><button class="btn btn-primary" data-act="newTest">إضافة اختبار تربة</button>' +
      '<button class="btn btn-dark" data-act="catalogJump">دليل أنواع الاختبارات</button></div>' +
      '<div class="section-title"><h2>الاختبارات</h2><span class="tiny muted">' + nf(list.length) + ' نتيجة</span></div>' +
      '<div class="filter-row"><select class="select" data-f="testType"><option value="">كل الأنواع</option>' +
      C.TEST_TYPES.map(t => '<option value="' + t.k + '"' + (ui.testType === t.k ? ' selected' : '') + '>' + esc(t.n) + '</option>').join('') + '</select>' +
      '<select class="select" data-f="testRoad"><option value="">كل الطرق</option>' +
      roads.map(id => '<option value="' + attr(id) + '"' + (ui.testRoad === id ? ' selected' : '') + '>' + esc(id) + '</option>').join('') + '</select></div>' +
      '<div class="chips mb10">' + [['all', 'الكل'], ['pass', 'مطابق'], ['fail', 'غير مطابق'], ['pending', 'قيد المراجعة']].map(s =>
        '<button class="chip' + (ui.testStatus === s[0] ? ' on' : '') + '" data-act="testStatus" data-v="' + s[0] + '">' + s[1] + '</button>').join('') + '</div>' +
      (list.length ? '<div class="test-grid">' + list.map(t => {
        const tt = C.TEST_MAP[t.type] || { n: t.type, icon: '🧪' };
        return '<div class="test-card" data-act="testDetail" data-id="' + attr(t.id) + '"><div class="tc-head">' +
          '<span class="ti">' + tt.icon + '</span><span class="grow"><h4>' + esc(tt.n) + '</h4>' +
          '<div class="sub">' + esc(t.road) + ' · ' + esc(C.fmtStation(t.from)) + ' · ' + esc(t.date) + '</div></span>' +
          '<span class="status-badge status-' + esc(t.status) + '">' + statusName(t.status) + '</span></div>' +
          '<div class="res">' + esc(C.testResultSummary(t)) + '</div>' +
          '<div class="foot"><span class="date">' + (t.demo ? 'تجريبي · ' : '') + (t.sampleType ? esc(t.sampleType) : 'عينة') + '</span>' +
          '<button class="btn btn-sm btn-ghost" data-act="editTest" data-id="' + attr(t.id) + '">تعديل</button>' +
          '<button class="btn btn-sm btn-danger" data-act="deleteTest" data-id="' + attr(t.id) + '">×</button></div></div>';
      }).join('') + '</div>' : '<div class="empty"><span class="big">🧪</span>لا توجد اختبارات مطابقة — أضف اختبارًا جديدًا</div>') +
      '<div class="section-title mt18" id="catalog"><h2>أنواع الاختبارات والمواصفات</h2></div>' +
      '<div class="accordion open" id="catalogAcc"><button data-act="catalogToggle">دليل أنواع الاختبارات ومعايير القبول<span class="badge-count">' + C.TEST_TYPES.length + '</span><span class="ar">▾</span></button>' +
      '<div class="acc-body"><div class="catalog-grid">' + C.TEST_TYPES.map(t =>
        '<div class="catalog-item"><b>' + t.icon + ' ' + esc(t.n) + '</b><small>' + esc(t.spec) + '</small></div>').join('') + '</div></div></div></div>';
  }
  function afterTests() {
    const cv = $('#testDonut'); if (!cv || !cv.getContext) return;
    const dpr = Math.min(window.devicePixelRatio || 1, 2), s = 104;
    cv.width = s * dpr; cv.height = s * dpr;
    const ctx = cv.getContext('2d'); ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const passes = state.tests.filter(t => t.status === 'pass').length;
    const fails = state.tests.filter(t => t.status === 'fail').length;
    const pend = state.tests.filter(t => t.status === 'pending').length;
    const total = passes + fails + pend || 1;
    const segs = [['#22c55e', passes], ['#ef4444', fails], ['#fbbf24', pend]];
    const t0 = performance.now();
    const draw = q => {
      ctx.clearRect(0, 0, s, s);
      ctx.lineWidth = 14; ctx.lineCap = 'butt';
      ctx.beginPath(); ctx.arc(s / 2, s / 2, 40, 0, 7); ctx.strokeStyle = 'rgba(120,150,200,.12)'; ctx.stroke();
      let a = -Math.PI / 2;
      segs.forEach(seg => {
        const len = 2 * Math.PI * seg[1] / total * q;
        if (len <= 0) return;
        ctx.beginPath(); ctx.arc(s / 2, s / 2, 40, a, a + len);
        ctx.strokeStyle = seg[0]; ctx.stroke(); a += len;
      });
      ctx.fillStyle = '#f2f6ff'; ctx.font = '700 18px Cairo, Tahoma'; ctx.textAlign = 'center';
      ctx.fillText(String(state.tests.length), s / 2, s / 2 + 6);
    };
    const step = now => {
      const q = clamp((now - t0) / 700, 0, 1);
      draw(1 - Math.pow(1 - q, 3));
      if (q < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  }
  function testFieldsHTML(type, results, layer) {
    const t = C.TEST_MAP[type];
    if (!t) return '<div class="info">اختر نوع الاختبار</div>';
    return t.fields.map(f => '<div class="field"><label>' + esc(f.n) + ' (' + esc(f.unit) + ')</label>' +
      '<input class="input" type="number" step="' + attr(f.step || 'any') + '" data-result="' + attr(f.k) + '" value="' + attr(results && results[f.k] != null ? results[f.k] : '') + '" placeholder="—"></div>').join('') +
      '<div class="info mt10">' + esc(C.testSpec(type, layer)) + '</div>';
  }
  function openTestForm(id, preRoad) {
    const t = id ? state.tests.find(x => x.id === id) : null;
    ui.testDraft = t ? JSON.parse(JSON.stringify(t)) : {
      id: '', road: preRoad || Object.keys(B.roads).sort(C.roadSort)[0], station: '', date: today(), sampleType: 'عينة مختلطة', depth: '', layer: 'g1',
      type: 'cbr', results: {}, status: 'auto', notes: '', demo: false
    };
    if (!ui.testDraft.status) ui.testDraft.status = 'auto';
    const d = ui.testDraft;
    openModal({
      title: t ? 'تعديل اختبار التربة' : 'إضافة اختبار تربة',
      sub: 'يرتبط الاختبار بالطريق والاستيشن ويظهر على الخريطة وKMZ',
      wide: true,
      body: '<div class="form-grid">' +
        '<div class="field"><label>الطريق</label><select class="select" data-f="draft.road">' +
        Object.keys(B.roads).sort(C.roadSort).map(r => '<option value="' + attr(r) + '"' + (d.road === r ? ' selected' : '') + '>' + esc(r) + '</option>').join('') + '</select></div>' +
        '<div class="field"><label>الاستيشن</label><input class="input" dir="ltr" data-f="draft.station" value="' + attr(d.station || C.fmtStation(d.from)) + '" placeholder="0+500"></div>' +
        '<div class="field"><label>الطبقة</label><select class="select" data-f="draft.layer">' +
        C.LAYERS.map(L => '<option value="' + L.k + '"' + (d.layer === L.k ? ' selected' : '') + '>' + esc(L.n) + '</option>').join('') + '</select></div>' +
        '<div class="field"><label>التاريخ</label><input class="input" type="date" data-f="draft.date" value="' + attr(d.date || today()) + '"></div>' +
        '<div class="field"><label>نوع العينة</label><select class="select" data-f="draft.sampleType">' +
        ['عينة مختلطة', 'سطحية', 'عينة ممثلة', 'عينة مدمكة'].map(x => '<option' + (d.sampleType === x ? ' selected' : '') + '>' + x + '</option>').join('') + '</select></div>' +
        '<div class="field"><label>عمق العينة (م)</label><input class="input" type="number" step="0.05" data-f="draft.depth" value="' + attr(d.depth) + '" placeholder="—"></div>' +
        '<div class="field"><label>نوع الاختبار</label><select class="select" data-f="draft.type">' +
        C.TEST_TYPES.map(tt => '<option value="' + tt.k + '"' + (d.type === tt.k ? ' selected' : '') + '>' + esc(tt.n) + '</option>').join('') + '</select></div>' +
        '<div class="field wide"><label>النتائج</label><div class="form-grid" id="testFields">' + testFieldsHTML(d.type, d.results, d.layer) + '</div></div>' +
        '<div class="field"><label>الحالة</label><select class="select" data-f="draft.status">' +
        '<option value="auto"' + (d.status === 'auto' ? ' selected' : '') + '>تلقائي حسب المواصفة</option>' +
        '<option value="pass"' + (d.status === 'pass' ? ' selected' : '') + '>مطابق</option>' +
        '<option value="fail"' + (d.status === 'fail' ? ' selected' : '') + '>غير مطابق</option>' +
        '<option value="pending"' + (d.status === 'pending' ? ' selected' : '') + '>قيد المراجعة</option></select></div>' +
        '<div class="field"><label>ملاحظات</label><input class="input" data-f="draft.notes" value="' + attr(d.notes) + '" placeholder="ملاحظات المختبر"></div></div>' +
        '<div class="row mt14" style="justify-content:flex-end"><button class="btn btn-ghost" data-act="closeModal">إلغاء</button>' +
        '<button class="btn btn-primary" data-act="saveTest">' + (t ? 'حفظ التعديل' : 'حفظ الاختبار') + '</button></div>'
    });
  }
  function saveTestForm() {
    const d = ui.testDraft; if (!d) return;
    const results = {};
    $$('#testFields [data-result]').forEach(inp => {
      const v = inp.value.trim();
      if (v !== '') results[inp.getAttribute('data-result')] = +v;
    });
    const from = C.parseStation(d.station || d.from);
    const status = d.status === 'auto' || !d.status ? C.autoStatus(d.type, results, d.layer) : d.status;
    if (!isFinite(from) || from < 0 || !d.road) { toast('أدخل طريقًا واستيشنًا صالحًا (0+500)', 'err'); return; }
    const rec = {
      id: d.id || newId('test'), road: d.road, from: from, to: from, station: C.fmtStation(from),
      offset: d.offset || 0, depth: d.depth || '', sampleType: d.sampleType || '', layer: d.layer || '', type: d.type,
      date: d.date || today(), results: results, status: status, notes: d.notes || '', demo: !!d.demo
    };
    const idx = state.tests.findIndex(x => x.id === rec.id);
    if (idx >= 0) state.tests[idx] = rec; else state.tests.push(rec);
    ui.testDraft = null; closeModal();
    commit({ toast: 'تم حفظ الاختبار — الحالة: ' + statusName(status), confetti: true });
  }
  function openTestDetail(id) {
    const t = state.tests.find(x => x.id === id); if (!t) return;
    const tt = C.TEST_MAP[t.type] || { n: t.type, icon: '🧪' };
    openModal({
      title: tt.icon + ' ' + esc(tt.n), sub: esc(t.road) + ' · ' + esc(C.fmtStation(t.from)) + ' · ' + esc(t.date),
      body: '<div class="row mb10"><span class="status-badge status-' + esc(t.status) + '">' + statusName(t.status) + '</span>' +
        (t.demo ? '<span class="pill gold">تجريبي</span>' : '') + '<span class="pill">' + esc(C.testSpec(t.type, t.layer) || tt.spec || '') + '</span></div>' +
        '<div class="kv"><span>النتيجة</span><b>' + esc(C.testResultSummary(t)) + '</b></div>' +
        '<div class="kv"><span>الطبقة</span><b>' + esc(((C.LAYERS.find(L => L.k === t.layer) || {}).n) || '—') + '</b></div>' +
        '<div class="kv"><span>نوع العينة</span><b>' + esc(t.sampleType || '—') + '</b></div>' +
        '<div class="kv"><span>العمق</span><b>' + esc(t.depth ? t.depth + ' م' : '—') + '</b></div>' +
        '<div class="kv"><span>الملاحظات</span><b>' + esc(t.notes || '—') + '</b></div>' +
        '<div class="row mt14" style="justify-content:flex-end"><button class="btn btn-ghost" data-act="closeModal">إغلاق</button>' +
        '<button class="btn btn-dark" data-act="showTestOnMap" data-id="' + attr(t.id) + '">إظهار على الخريطة</button>' +
        '<button class="btn btn-primary" data-act="editTest" data-id="' + attr(t.id) + '">تعديل</button></div>'
    });
  }
  function showTestOnMap(id) {
    const t = state.tests.find(x => x.id === id); if (!t) return;
    ui.tab = 'map'; ui.mapMode = 'tests'; ui.mapSelected = t.road; pendingFocus = t.road;
    closeModal(); closeSheet(); render();
  }
  function deleteTest(id) {
    const t = state.tests.find(x => x.id === id); if (!t) return;
    confirmDialog('حذف الاختبار', 'سيُحذف اختبار ' + ((C.TEST_MAP[t.type] || {}).n || t.type) + ' على الطريق ' + t.road + ' نهائيًا. هل تريد المتابعة؟', () => {
      state.tests = state.tests.filter(x => x.id !== id);
      closeModal();
      commit({ toast: 'تم حذف الاختبار' });
    });
  }

  /* ---------- المزيد ---------- */
  function acc(key, title, count, body) {
    return '<div class="accordion' + (ui.officialOpen === key ? ' open' : '') + '">' +
      '<button data-act="official" data-key="' + key + '">' + esc(title) + '<span class="badge-count">' + esc(count) + '</span><span class="ar">▾</span></button>' +
      '<div class="acc-body">' + body + '</div></div>';
  }
  function dataTable(head, rows, total) {
    return '<div class="table-wrap"><table class="data"><thead><tr>' + head.map(h => '<th>' + esc(h) + '</th>').join('') + '</tr></thead><tbody>' +
      rows.map(r => '<tr>' + r.map(x => '<td>' + esc(x) + '</td>').join('') + '</tr>').join('') +
      (total ? '<tr class="total">' + total.map(x => '<td>' + esc(x) + '</td>').join('') + '</tr>' : '') + '</tbody></table></div>';
  }
  function officialTables() {
    const mainHead = ['الشركة', 'الطول كم', 'الفرمة م', 'فرمة %', 'ز1 م', 'ز1 %', 'ز2 م', 'إجمالي %'];
    const pick = (r, ix) => ix.map(i => r[i]);
    const main = acc('main', 'الشبكة الرئيسية — الموقف التنفيذي (' + (B.asOf || '23/11/2026') + ')', B.comps.length + ' شركات',
      dataTable(mainHead, B.comps.map(r => pick(r, [0, 1, 6, 7, 9, 10, 11, 13])), pick(B.ctotal, [0, 1, 6, 7, 9, 10, 11, 13])) +
      '<div class="tiny muted mt6">الفرمة المتبقية رسميًا: ' + nf(B.ctotal[8]) + ' م · إجمالي التنفيذ الرسمي ' + pc(B.ctotal[13], 2) + '. الأرقام من تقرير PDF ولا تشمل إضافات التطبيق.</div>');
    const center = acc('center', 'المجمع الخدمي الصناعي (' + (B.cxAsOf || '23/11/2026') + ')', B.cx.length + ' شركات',
      dataTable(mainHead.slice(0, 8), B.cx.map(r => pick(r, [0, 1, 6, 7, 9, 10, 11, 13])), pick(B.cxt, [0, 1, 6, 7, 9, 10, 11, 13])));
    const basHead = ['الشركة', 'أحواض 6000', 'منفذ', '%', 'أحواض 1000', 'منفذ', '%'];
    const basins = acc('basins', 'الأحواض (' + (B.basAsOf || '05/11/2026') + ')', B.bas.length + ' شركات',
      dataTable(basHead, B.bas.map(r => pick(r, [0, 1, 2, 5, 6, 7, 10])), [B.bast[0], B.bast[1], B.bast[2], B.bast[5], B.bast[6], B.bast[7], B.bast[10]]) +
      '<div class="tiny muted mt6">حفر ' + pc(B.bast[5], 2) + ' · سعة 1000 م³ ' + pc(B.bast[10], 2) + ' — أرقام رسمية من PDF.</div>');
    return main + center + basins;
  }
  function renderMore() {
    const s = state.settings, k = M.kml || {};
    const sources = M.sources || [];
    return '<div class="stagger">' +
      '<div class="card gold"><h3>🗂️ ربط ملف KMZ</h3>' +
      '<div class="kv"><span>الملف المرتبط</span><b>' + (s.linkedName ? esc(s.linkedName) : 'غير مرتبط') + '</b></div>' +
      '<div class="kv"><span>آخر مزامنة</span><b>' + (s.lastSync ? esc(s.lastSync) : '—') + '</b></div>' +
      '<div class="setting-row"><div class="grow"><b>المزامنة التلقائية</b><small>أي إضافة أو تعديل يُكتب في الملف المرتبط خلال 400ms</small></div>' +
      '<button class="switch' + (s.autoSync ? ' on' : '') + '" data-act="toggleAuto" aria-label="المزامنة التلقائية"></button></div>' +
      '<div class="info mb10">احفظ ملف KMZ عبر زر «ربط KMZ» وسيُحدَّث تلقائيًا مع كل تعديل على القطاعات أو الاختبارات. يمكن استيراد ملف معدَّل لاحقًا.</div>' +
      '<div class="row wrap"><button class="btn btn-primary btn-sm" data-act="linkKmz">ربط KMZ</button>' +
      '<button class="btn btn-teal btn-sm" data-act="syncNow">مزامنة الآن</button>' +
      '<button class="btn btn-dark btn-sm" data-act="importKmz">استيراد</button>' +
      '<button class="btn btn-dark btn-sm" data-act="exportKmz">تصدير</button>' +
      '<button class="btn btn-danger btn-sm" data-act="unlinkKmz">إلغاء الربط</button></div></div>' +

      '<div class="section-title"><h2>الجداول الرسمية</h2><span class="tiny muted">من ملفات PDF — لا تُحسب من CSV</span></div>' +
      officialTables() +

      '<div class="section-title"><h2>المصادر والمرفقات</h2><span class="tiny muted">محلية بالكامل — بدون إنترنت</span></div>' +
      '<div class="card"><div class="list-card">' + sources.map(src => {
        const icon = src.type === 'pdf' ? '📕' : src.type === 'kml' ? '🗺️' : src.type === 'csv' ? '📊' : src.type === 'py' ? '🐍' : '📄';
        return '<div class="source-item"><span class="sic ' + esc(src.type) + '">' + icon + '</span>' +
          '<span class="grow"><b>' + esc(src.name) + '</b><small>' + esc(src.desc) + '</small></span>' +
          '<span class="acts"><button class="btn btn-sm btn-dark" data-act="sourceOpen" data-id="' + attr(src.id) + '">فتح</button>' +
          (src.type !== 'pdf' ? '<button class="btn btn-sm btn-ghost" data-act="shareSource" data-id="' + attr(src.id) + '">مشاركة</button>' : '') + '</span></div>';
      }).join('') + '</div></div>' +

      '<div class="card"><h3>🗺️ جرد ملف KML الأصلي</h3>' +
      '<div class="kpi-grid"><div class="kpi"><b>' + nf(k.placemarks || 6895) + '</b><span>Placemark</span></div>' +
      '<div class="kpi"><b>' + nf(k.folders || 6873) + '</b><span>Folder</span></div>' +
      '<div class="kpi"><b>' + nf(k.alignments || 18) + '</b><span>Alignment</span></div></div>' +
      '<div class="tiny muted mt10">' + esc(k.file || 'ALL ROAD KMZ.kml') + ' · ' + nf(k.bytes || 3551402) + ' بايت — تصدير Civil 3D جزئي (18 محورًا بطول 2.4 كم). خريطة التطبيق والتصدير يُبنيان من هندسة الـ 46 طريقًا.</div></div>' +

      '<div class="section-title"><h2>الإعدادات</h2></div>' +
      '<div class="card"><div class="field mb10"><label>اسم المستخدم</label>' +
      '<input class="input" data-f="setting.userName" value="' + attr(s.userName) + '" placeholder="الاسم الظاهر في التحية"></div>' +
      '<div class="setting-row"><div class="grow"><b>تغيير رمز الدخول</b><small>الرمز الافتراضي 2026 — يخزّن محليًا وعبر الجسر الأصلي</small></div>' +
      '<button class="btn btn-dark btn-sm" data-act="changePin">تغيير</button></div>' +
      '<div class="setting-row"><div class="grow"><b>إعادة القطاعات إلى CSV</b><small>تُحذف الإضافات والمستورد من KMZ مع الإبقاء على الاختبارات</small></div>' +
      '<button class="btn btn-danger btn-sm" data-act="resetCsv">إعادة ضبط</button></div>' +
      '<div class="setting-row"><div class="grow"><b>مسح كل الاختبارات</b><small>حذف ' + nf(state.tests.length) + ' اختبارًا بما فيها التجريبية</small></div>' +
      '<button class="btn btn-danger btn-sm" data-act="clearTests">مسح</button></div>' +
      '<div class="setting-row"><div class="grow"><b>تسجيل الخروج</b><small>العودة إلى شاشة الدخول</small></div>' +
      '<button class="btn btn-ghost btn-sm" data-act="logout">خروج</button></div></div>' +

      '<div class="section-title"><h2>النسخة الاحتياطية</h2></div>' +
      '<div class="card"><div class="info mb10">تصدير كامل الحالة (القطاعات + الاختبارات + الإعدادات) بصيغة JSON، واستيرادها بدمج أو استبدال.</div>' +
      '<div class="row wrap"><button class="btn btn-primary" data-act="exportBackup">تصدير نسخة</button>' +
      '<button class="btn btn-dark" data-act="importBackup">استيراد نسخة</button></div></div>' +

      '<div class="card teal"><h3>عن التطبيق</h3>' +
      '<div class="kv"><span>الإصدار</span><b>v' + esc(M.version || '1.0.0') + '</b></div>' +
      '<div class="kv"><span>تاريخ البناء</span><b>' + esc(M.built || '2026-12-03') + '</b></div>' +
      '<div class="kv"><span>البيانات</span><b>' + Object.keys(B.roads).length + ' طريق · ' + nf(B.secs.length) + ' استلام · ' + nf(Object.keys(M.csv ? M.csv.companies : {}).length) + ' شركة</b></div>' +
      '<div class="kv"><span>العميل</span><b>' + esc(M.client || '') + '</b></div>' +
      '<div class="signature" style="font-size:34px;margin:14px 0 4px;text-align:center">اعداد م عمرو</div>' +
      '<div class="tiny center muted">بوابة offline لمتابعة تنفيذ مدقات غرب غرب المنيا — محافظة المنيا</div></div></div>';
  }
  function openSource(id) {
    const src = (M.sources || []).find(s => s.id === id); if (!src) return;
    if (src.type === 'pdf') {
      const r = bridge('openPdf', [src.asset]);
      if (r === undefined) toast('فتح ملفات PDF متاح داخل التطبيق الأصلي فقط', 'err');
      return;
    }
    toast('جارٍ تحميل ' + src.name + '…');
    fetchText(src.asset).then(txt => {
      openModal({
        title: src.name, sub: src.file || src.asset, wide: true,
        body: '<pre dir="ltr" style="white-space:pre-wrap;max-height:52vh;overflow:auto;background:#081326;border:1px solid var(--line);border-radius:12px;padding:12px;font:11px/1.6 Tahoma,Arial;color:#dbe6f7">' +
          esc(txt.slice(0, 30000)) + '</pre>' + (txt.length > 30000 ? '<div class="tiny muted mt6">عرض أول 30,000 حرف من أصل ' + nf(txt.length) + '</div>' : '') +
          '<div class="row mt10" style="justify-content:flex-end"><button class="btn btn-ghost" data-act="closeModal">إغلاق</button>' +
          '<button class="btn btn-primary" data-act="shareSource" data-id="' + attr(src.id) + '">مشاركة</button></div>'
      });
    }).catch(() => toast('تعذر قراءة الملف — تأكد من وجوده في المصادر', 'err'));
  }
  function shareSource(id) {
    const src = (M.sources || []).find(s => s.id === id); if (!src) return;
    fetchText(src.asset).then(txt => {
      const r = bridge('shareText', [txt, src.file || src.name]);
      if (r !== undefined) { toast('تمت المشاركة', 'ok'); return; }
      if (navigator.share) navigator.share({ title: src.name, text: txt.slice(0, 10000) }).catch(() => { });
      else downloadBlob(txt, src.file || src.name, 'text/plain;charset=utf-8');
    }).catch(() => toast('تعذرت قراءة الملف للمشاركة', 'err'));
  }
  function changePin() {
    openModal({
      title: 'تغيير رمز الدخول', sub: '4 أرقام — يُطلب عند كل دخول على هذا الجهاز',
      body: '<div class="field"><label>الرمز الجديد</label><input class="input" id="newPinValue" inputmode="numeric" maxlength="4" dir="ltr" placeholder="••••" style="letter-spacing:8px;text-align:center"></div>' +
        '<div class="row mt14" style="justify-content:flex-end"><button class="btn btn-ghost" data-act="closeModal">إلغاء</button>' +
        '<button class="btn btn-primary" data-act="savePin">حفظ الرمز</button></div>'
    });
  }
  async function savePin() {
    const el = $('#newPinValue'), v = el ? el.value.trim() : '';
    if (!/^\d{4}$/.test(v)) { toast('أدخل 4 أرقام بالضبط', 'err'); return; }
    let saved = false;
    if (AND && typeof AND.setPin === 'function') {
      // الطبقة الأصلية تخزّن PBKDF2 + ملح; لا يمر الرمز إلى الحالة أو التخزين المحلي.
      bridge('setPin', [v]);
      saved = true;
    } else {
      const salt = randomHex(16);
      const hash = await sha256Hex(salt + ':' + v);
      if (!hash) { toast('تغيير الرمز غير مدعوم في هذا المتصفح', 'err'); return; }
      try { localStorage.setItem(LS_PIN_SALT, salt); localStorage.setItem(LS_PIN_HASH, hash); } catch (e) { }
      saved = true;
    }
    if (!saved) { toast('تعذر حفظ رمز الدخول', 'err'); return; }
    saveState(); closeModal();
    const hint = $('#loginHint');
    if (hint) hint.innerHTML = 'رمز الدخول محفوظ على هذا الجهاز — يمكن تغييره من الإعدادات';
    toast('تم تغيير رمز الدخول بنجاح', 'ok');
  }

  /* ---------- الأحداث ---------- */
  const acts = {};
  const A = (name, fn) => { acts[name] = fn; };
  function softRender() {
    const a = document.activeElement;
    const key = a && a.getAttribute && a.getAttribute('data-f');
    const pos = a && a.selectionStart;
    render();
    if (key) {
      const n = $('[data-f="' + key + '"]');
      if (n) { try { n.focus(); if (pos != null && n.setSelectionRange) n.setSelectionRange(pos, pos); } catch (e) { } }
    }
  }
  function registerActions() {
    A('closeModal', closeModal);
    A('confirmYes', () => { const fn = confirmYes; closeModal(); if (fn) fn(); });
    A('closeSheet', closeSheet);
    A('goTab', el => goTab(el.getAttribute('data-tab')));
    A('kmzMerge', () => applyKmzImport(false));
    A('kmzReplace', () => applyKmzImport(true));
    A('backupMerge', () => applyBackup(false));
    A('backupReplace', () => applyBackup(true));
    A('linkKmz', linkKmz);
    A('importKmz', importKmz);
    A('unlinkKmz', unlinkKmz);
    A('exportKmz', () => exportKmz(false));
    A('syncNow', () => syncNow(false));
    A('exportBackup', exportBackup);
    A('importBackup', importBackup);
    A('exportSectionsCsv', exportSectionsCsv);
    A('toggleAuto', () => {
      state.settings.autoSync = !state.settings.autoSync;
      saveState(); updateSyncChip(); render();
      toast(state.settings.autoSync ? 'المزامنة التلقائية مفعّلة' : 'المزامنة التلقائية متوقفة');
    });
    A('newSection', el => {
      const road = el.getAttribute('data-road') || '';
      ui.execForm = {
        company: ui.execForm.company || C.COS[0], road: road || ui.execForm.road || Object.keys(B.roads).sort(C.roadSort)[0],
        layer: ui.execForm.layer || 'form', from: '', to: '', date: today(), note: '', editId: ''
      };
      ui.tab = 'exec'; render();
      setTimeout(() => { const f = $('#sectionForm'); if (f) f.scrollIntoView({ behavior: 'smooth', block: 'start' }); }, 60);
    });
    A('execLayer', el => { ui.execForm.layer = el.getAttribute('data-layer'); render(); validateExec(); });
    A('execFilter', el => { ui.execFilter = el.getAttribute('data-v'); render(); });
    A('saveSection', saveSectionForm);
    A('resetSection', () => {
      ui.execForm = { company: C.COS[0], road: Object.keys(B.roads).sort(C.roadSort)[0], layer: 'form', from: '', to: '', date: today(), note: '', editId: '' };
      render(); validateExec();
    });
    A('editSection', el => editSection(el.getAttribute('data-id')));
    A('deleteSection', el => deleteSection(el.getAttribute('data-id')));
    A('toggleRemaining', () => { ui.showAllRemaining = !ui.showAllRemaining; render(); });
    A('moreRecords', () => { ui.recordsLimit += 60; render(); });
    A('prefillRemain', el => {
      ui.tab = 'exec';
      ui.execForm = {
        company: ui.execForm.company || C.COS[0], road: el.getAttribute('data-road'), layer: el.getAttribute('data-layer'),
        from: C.fmtStation(el.getAttribute('data-from')), to: C.fmtStation(el.getAttribute('data-to')),
        date: today(), note: '', editId: ''
      };
      render(); validateExec();
      setTimeout(() => { const f = $('#sectionForm'); if (f) f.scrollIntoView({ behavior: 'smooth', block: 'start' }); }, 60);
    });
    A('filterRoads', el => {
      ui.tab = 'roads'; ui.roadCompany = el.getAttribute('data-co') || ''; render();
      toast('عرض طرق شركة ' + (ui.roadCompany || 'الكل'));
    });
    A('openRoad', el => {
      closeSheet(); closeModal(); ui.tab = 'roads'; ui.detailRoad = el.getAttribute('data-road') || ''; render();
    });
    A('backRoads', () => { ui.detailRoad = ''; render(); });
    A('showRoadMap', el => showRoadOnMap(el.getAttribute('data-road')));
    A('showRoadMap', el => showRoadOnMap(el.getAttribute('data-road')));
    A('focusRoad', el => showRoadOnMap(el.getAttribute('data-road')));
    A('showTestOnMap', el => showTestOnMap(el.getAttribute('data-id')));
    A('showUnmapped', el => {
      const id = el.getAttribute('data-road') || '';
      const list = state.sections.filter(s => s.road === id);
      openModal({
        title: id + ' — طريق بلا هندسة', sub: 'يوجد في CSV فقط',
        body: '<div class="info mb10">' + nf(list.length) + ' سجل استلام، لكن لا يوجد مسار WGS84 لهذا الطريق في بيانات الـ 46 طريقًا.</div>' +
          '<div class="table-wrap"><table class="data"><thead><tr><th>الشركة</th><th>الطبقة</th><th>من</th><th>إلى</th></tr></thead><tbody>' +
          list.slice(0, 40).map(s => '<tr><td>' + esc(s.company) + '</td><td>' + esc(s.layer) + '</td><td>' + esc(C.fmtStation(s.from)) + '</td><td>' + esc(C.fmtStation(s.to)) + '</td></tr>').join('') + '</tbody></table></div>'
      });
    });
    A('toggleSections', () => { ui.showAllSections = !ui.showAllSections; render(); });
    A('official', el => {
      const key = el.getAttribute('data-key') || '';
      ui.officialOpen = ui.officialOpen === key ? '' : key;
      ui.tab = 'more'; render();
      setTimeout(() => { const b = $('[data-act="official"][data-key="' + key + '"]'); if (b) b.scrollIntoView({ behavior: 'smooth', block: 'center' }); }, 60);
    });
    A('sourceOpen', el => openSource(el.getAttribute('data-id')));
    A('shareSource', el => shareSource(el.getAttribute('data-id')));
    A('changePin', changePin);
    A('savePin', savePin);
    A('resetCsv', () => confirmDialog('إعادة ضبط القطاعات', 'ستُحذف كل الإضافات والقطاعات المستوردة ويعود السجل إلى 778 استلامًا من CSV. هل تريد المتابعة؟', () => {
      state.sections = csvSections(); commit({ toast: 'تمت إعادة الضبط إلى CSV' });
    }));
    A('clearTests', () => confirmDialog('مسح الاختبارات', 'سيُحذف كل الاختبارات (' + state.tests.length + '). هل تريد المتابعة؟', () => {
      state.tests = []; commit({ toast: 'تم مسح الاختبارات' });
    }));
    A('logout', () => confirmDialog('تسجيل الخروج', 'ستعود إلى شاشة الدخول. هل تريد المتابعة؟', logout));
    A('mapMode', el => { ui.mapMode = el.getAttribute('data-mode') || 'status'; render(); });
    A('mapCompany', el => { ui.mapCompany = el.getAttribute('data-co') || ''; render(); });
    A('mapZoomIn', () => { mapT.zoom = clamp(mapT.zoom * 1.3, .02, 14); mapRedraw(); });
    A('mapZoomOut', () => { mapT.zoom = clamp(mapT.zoom / 1.3, .02, 14); mapRedraw(); });
    A('mapFit', () => { fitMap(); mapRedraw(); });
    A('mapStations', () => { ui.mapStations = !ui.mapStations; render(); });
    A('mapGps', () => {
      if (!navigator.geolocation) { toast('خدمة الموقع غير متاحة', 'err'); return; }
      toast('جارٍ تحديد الموقع…');
      navigator.geolocation.getCurrentPosition(pos => {
        gpsPos = { lon: pos.coords.longitude, lat: pos.coords.latitude };
        mapT.panX = -(gpsPos.lon - mapGeo.clon) * mapGeo.kx * mapT.zoom;
        mapT.panY = (gpsPos.lat - mapGeo.clat) * mapGeo.ky * mapT.zoom;
        mapRedraw();
        const inside = gpsPos.lon >= mapGeo.minLon - .02 && gpsPos.lon <= mapGeo.maxLon + .02 && gpsPos.lat >= mapGeo.minLat - .02 && gpsPos.lat <= mapGeo.maxLat + .02;
        toast(inside ? 'تم تحديد موقعك على الخريطة' : 'موقعك خارج نطاق المشروع — تم عرض المؤشر', inside ? 'ok' : 'err');
      }, () => toast('تعذر الوصول إلى الموقع', 'err'), { enableHighAccuracy: true, timeout: 8000, maximumAge: 30000 });
    });
    A('newTest', el => openTestForm(null, el.getAttribute('data-road') || ''));
    A('testDetail', el => openTestDetail(el.getAttribute('data-id')));
    A('editTest', el => openTestForm(el.getAttribute('data-id')));
    A('deleteTest', el => deleteTest(el.getAttribute('data-id')));
    A('saveTest', saveTestForm);
    A('testStatus', el => { ui.testStatus = el.getAttribute('data-v') || 'all'; render(); });
    A('catalogToggle', () => { const a = $('#catalogAcc'); if (a) a.classList.toggle('open'); });
    A('catalogJump', () => {
      const a = $('#catalogAcc'); if (a) a.classList.add('open');
      const c = $('#catalog'); if (c) c.scrollIntoView({ behavior: 'smooth', block: 'start' });
    });
  }
  function onField(el) {
    const f = el.getAttribute('data-f'); if (!f) return;
    const val = el.value;
    if (f === 'roadQuery') { ui.roadQuery = val; const l = $('#roadList'); if (l) l.innerHTML = roadListHTML(); const c = $('#roadCount'); if (c) c.textContent = nf(filteredRoads().length) + ' طريق'; return; }
    if (f === 'roadCompany') { ui.roadCompany = val; const l = $('#roadList'); if (l) l.innerHTML = roadListHTML(); const c = $('#roadCount'); if (c) c.textContent = nf(filteredRoads().length) + ' طريق'; return; }
    if (f === 'roadSort') { ui.roadSort = val; const l = $('#roadList'); if (l) l.innerHTML = roadListHTML(); return; }
    if (f === 'recordsFilter') { ui.recordsFilter = val; softRender(); return; }
    if (f === 'recordsLayer') { ui.recordsLayer = val; softRender(); return; }
    if (f === 'recordsCompany') { ui.recordsCompany = val; softRender(); return; }
    if (f === 'testType') { ui.testType = val; softRender(); return; }
    if (f === 'testRoad') { ui.testRoad = val; softRender(); return; }
    if (f === 'setting.userName') { if (guest) return; state.settings.userName = val; saveState(); updateTopSub(); return; }
    if (f.indexOf('exec.') === 0) {
      ui.execForm[f.slice(5)] = val;
      validateExec();
      return;
    }
    if (f.indexOf('draft.') === 0 && ui.testDraft) {
      const k = f.slice(6);
      ui.testDraft[k] = val;
      if (k === 'type' || k === 'layer') {
        const box = $('#testFields');
        if (box) box.innerHTML = testFieldsHTML(ui.testDraft.type, ui.testDraft.results || {}, ui.testDraft.layer);
      }
      return;
    }
  }
  function onResize() {
    if (ui.tab === 'home') drawWeekly(false);
    else if (ui.tab === 'map') mapRedraw();
    else if (ui.tab === 'tests') afterTests();
  }
  const GUEST_BLOCKED = [
    'kmzMerge', 'kmzReplace', 'backupMerge', 'backupReplace', 'linkKmz', 'importKmz', 'unlinkKmz',
    'syncNow', 'importBackup', 'toggleAuto', 'newSection', 'saveSection', 'editSection', 'deleteSection',
    'resetSection', 'prefillRemain', 'resetCsv', 'clearTests', 'changePin', 'savePin', 'newTest',
    'editTest', 'deleteTest', 'saveTest'
  ];
  function initApp() {
    if (started) return;
    started = true;
    registerActions();
    // وضع الضيف للعرض فقط: أي إجراء يعدّل البيانات أو الملفات أو الرمز ممنوع.
    GUEST_BLOCKED.forEach(name => {
      const fn = acts[name];
      if (!fn) return;
      acts[name] = function (el, ev) {
        if (guest) { toast('وضع الضيف للعرض فقط — سجّل الخروج ثم ادخل برمز المشروع للتعديل', 'err'); return; }
        return fn(el, ev);
      };
    });
    ui.recordsLayer = ''; ui.recordsCompany = '';
    ui.execForm.company = ui.execForm.company || C.COS[0];
    $('#bottomnav').addEventListener('click', e => {
      const b = e.target.closest('button[data-tab]');
      if (b) goTab(b.getAttribute('data-tab'));
    });
    $('#syncChip').addEventListener('click', () => { ui.tab = 'more'; render(); });
    $('#avatarBtn').addEventListener('click', () => { ui.tab = 'more'; render(); });
    document.addEventListener('click', e => {
      const el = e.target.closest('[data-act]');
      if (!el) return;
      const fn = acts[el.getAttribute('data-act')];
      if (!fn) return;
      e.preventDefault(); e.stopPropagation();
      haptic(6);
      fn(el, e);
    });
    document.addEventListener('input', e => onField(e.target));
    document.addEventListener('change', e => onField(e.target));
    window.addEventListener('resize', onResize);
    updateSyncChip();
    render();
  }

  /* ---------- واجهة الجسر الأصلي ---------- */
  window.MR = {
    onBack: onBack,
    onNativeReady: onNativeReady,
    onKmzLinked: onKmzLinked,
    onKmzImported: function (text, name) { handleKmzText(text, name); },
    onKmzSaved: onKmzSaved,
    onKmzError: onKmzError,
    onBackupImported: onBackupImported,
    onBackupSaved: onBackupSaved,
    $: $, $$: $$, esc: esc, toast: toast, haptic: haptic,
    openModal: openModal, closeModal: closeModal, openSheet: openSheet, closeSheet: closeSheet,
    confirmDialog: confirmDialog, fetchText: fetchText, downloadBlob: downloadBlob,
    buildKml: buildKml, exportKmz: exportKmz, syncNow: syncNow, render: render, goTab: goTab
  };

  function boot() {
    bindLogin();
    loadState();
    if (hasSession()) enterApp(false);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();
