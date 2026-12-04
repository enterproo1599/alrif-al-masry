# مخطط الحالة `State v3` — تطبيق مدقات غرب غرب المنيا

> **مرجع التنفيذ الفعلي:** `app/assets/js/app.js` (الدوال `freshState` / `normalizeState` / `loadState` / `saveState` / `exportBackup` / `importBackup`).
> **المرجع التعاقدي:** `tools/state_schema_test.js` + `PROJECT.md §5`.
> **ملاحظة مهمة:** الاختبار `state_schema_test.js` بيوصف عقدًا **أكثر صرامة** من اللي `app.js` بيعمله فعليًا، وهو مش مستورد داخل التطبيق. أي فرق بينهم موثّق في جدول «الفجوات» تحت، والجداول الأساسية بتوصف سلوك `app.js` الحالي.

آخر مراجعة: 2026-12-04 — تشغيل `node tools/state_schema_test.js` أعطى **92/92 ناجح**.

---

## 1) نظرة سريعة

الحالة كلها بتتخزن في مفتاح واحد داخل `localStorage` اسمه:

```js
localStorage["minya.state.v3"]
```

وفي الطبقة الأصلية بتتحفظ كملف JSON داخل مجلد التطبيق الخاص. النسخة الحالية:

```js
version: 3
```

### الشكل العام

```js
State = {
  version: 3,
  sections: [ /* قطاعات الاستلام */ ],
  tests:    [ /* اختبارات التربة */ ],
  settings: { /* إعدادات — بدون أي PIN */ },
  meta:     { /* وقت التحديث وإصدار KMZ */ }
}
```

### جدول الحقول العليا

| الحقل | النوع | الافتراضي | ملاحظات |
|---|---|---|---|
| `version` | `number` | `3` | دايمًا بيتفرض 3 عند التحميل/التطبيع |
| `sections` | `Array<Section>` | 778 سجل من `BASE.secs` | لو المصفوفة مش موجودة يرجع للافتراضي؛ لو موجودة وفاضية تفضل فاضية |
| `tests` | `Array<Test>` | 4 اختبارات تجريبية | `demo: true` |
| `settings` | `Object` | `{ autoSync: true, linkedName: '', lastSync: '', userName: '' }` | **مفيش PIN ولا `pinHash` ولا `pinSet` هنا** |
| `meta` | `Object` | `{ updatedAt: today(), kmzVersion: '1.0.0' }` | `today()` في `app.js` بيرجع تاريخ فقط `YYYY-MM-DD` |

---

## 2) القطاعات `sections`

كل سجل استلام بيتخزن ككائن مستقل. الاستيشنات هنا **أرقام بالأمتار** على طول الطريق، مش نص `0+000`؛ العرض بيتحول بـ `C.fmtStation`.

### جدول حقول `Section`

| الحقل | النوع | الافتراضي / التوليد | الشرط في الاختبار المرجعي |
|---|---|---|---|
| `id` | `string` | `csv-<index>` للـ CSV، أو `app-...` / `kmz-...` / `test-...` للإضافات | لازم نص غير فاضي وفريد |
| `company` | `string` | قيمة CSV، أو `''` | لازم نص غير فاضي |
| `road` | `string` | اسم الطريق **بحروف كبيرة** (`MR2`) | لازم يكون uppercase |
| `layer` | `string` | `form` عند التطبيع؛ في `freshState` بياخد قيمة CSV كما هي | `form` / `g1` / `g2` فقط |
| `from` | `number` | `+s[3] || 0` — متر | رقم finite ≥ 0 |
| `to` | `number` | `+s[4] || 0` — متر | رقم finite ≥ 0 و **أكبر من `from`** |
| `date` | `string` | تاريخ CSV `YYYY-MM-DD` | تاريخ ISO صالح `YYYY-MM-DD` |
| `note` | `string` | `''` | نص |
| `source` | `string` | `csv` | `csv` / `app` / `kmz` فقط |
| `createdAt` | `string` | `createdAt || date` | ISO datetime كامل |

> **تنبيه:** في `app.js`، `createdAt` للقطاعات الجاية من CSV بيكون **تاريخ فقط** (`2026-05-18`)، مش ISO datetime. الاختبار المرجعي بيقبله كمدخل ويحوّله لـ `2026-05-18T00:00:00.000Z`، لكن التطبيق نفسه مش بيعمل التحويل ده.

### الطبقات

| الكود | الاسم | اللون |
|---|---|---|
| `form` | الفرمة | `#ff8000` |
| `g1` | زلطية أولى | `#ffd700` |
| `g2` | زلطية ثانية | `#22c55e` |

### مصادر القطاع `source`

| المصدر | إمتى بيتحط | ملاحظات |
|---|---|---|
| `csv` | السجلات الـ 778 الأصلية من `BASE.secs` | `id` بالشكل `csv-0` … `csv-777` |
| `app` | إضافة من شاشة «التنفيذ» | `id` بالشكل `app-<timestamp36>-<random36>`، و`createdAt` ISO datetime |
| `kmz` | استيراد من KMZ / KML | `core.parseKml` بيحط `source: 'kmz'`، و`applyKmzImport` بيولّد `id` جديد |

`source` في `app.js` مش بيتفلتر وقت التطبيع: `source: s.source || 'csv'`، فأي قيمة غريبة بتفضل زي ما هي. الاختبار المرجعي بيصحح أي قيمة غير معروفة إلى `app`.

---

## 3) الاختبارات `tests`

### جدول حقول `Test`

| الحقل | النوع | الافتراضي | ملاحظات |
|---|---|---|---|
| `id` | `string` | `test-<index>` أو `test-...` | لازم فريد |
| `road` | `string` | `''` — uppercase | لازم غير فاضي |
| `from` | `number` | `0` | استيشن البداية بالمتر |
| `to` | `number` | `from` لو `to` مش موجود | للاختبار عادةً `to === from` |
| `station` | `string` | `C.fmtStation(from)` | مثال `0+500` |
| `offset` | `number` | `0` | إزاحة جانبية بالمتر |
| `depth` | `string` | `''` | عمق العينة بالمتر كنص |
| `sampleType` | `string` | `''` | مثال: عينة مختلطة / سطحية |
| `layer` | `string` | `''` أو `g1` في النموذج الجديد | `form` / `g1` / `g2` فقط، وأي قيمة تانية بتتحول `''` |
| `type` | `string` | `cbr` | لازم يكون نوع معروف من `C.TEST_TYPES` |
| `date` | `string` | `''` | تاريخ ISO `YYYY-MM-DD` |
| `results` | `Object` | `{}` | مفاتيحها حسب نوع الاختبار |
| `status` | `string` | `pending` | `pass` / `fail` / `pending` |
| `notes` | `string` | `''` | ملاحظات المختبر |
| `demo` | `boolean` | `false` | `true` للاختبارات التجريبية الأربعة |

> `layer` في `app.js` موجود فعلًا في سجل الاختبار، وبيتستخدم في تقييم الحالة تلقائيًا. الاختبار المرجعي الحالي مش بيتحقق من `layer` ولا بيحوّله، وده فرق موثّق تحت.

### أنواع الاختبارات وحقول النتائج

| `type` | الاسم | مفاتيح `results` | التقييم التلقائي |
|---|---|---|---|
| `proctor` | بروكتور معدّل | `mdd`, `omc` | لا — `pending` |
| `cbr` | نسبة تحمل كاليفورنيا | `cbr` | نعم — حسب الطبقة |
| `sieve` | التحليل المنخلي | `gravel`, `sand`, `fines` | لا — `pending` |
| `atterberg` | حدود أتربرج | `ll`, `pl`, `pi` | لا — `pending` |
| `field` | كثافة حقلية | `dryDensity`, `compaction` | نعم — حسب الطبقة |
| `specific` | الوزن النوعي | `gs` | لا — `pending` |
| `chemical` | تحليل كيميائي | `so3`, `cl` | لا — `pending` |
| `plate` | تحميل الصفيحة | `modulus`, `settlement` | لا — `pending` |

### الحالة الواعية بالطبقة (Layer-aware status)

في شاشة الاختبار، المستخدم بيختار «تلقائي حسب المواصفة» (`auto`) أو يحدد `pass` / `fail` / `pending` يدويًا. الحالة النهائية اللي بتتخزن لازم تكون واحدة من التلاتة (`pass` / `fail` / `pending`)؛ `auto` مجرد اختيار مؤقت في الفورم، و`saveTestForm` بيحوّله قبل الحفظ.

#### CBR — `C.autoStatus('cbr', results, layer)`

| الطبقة | المعيار | نتيجة `auto` |
|---|---|---|
| `form` | `cbr >= 10%` | pass / fail |
| `g1` | `cbr >= 30%` | pass / fail |
| `g2` | `cbr >= 80%` | pass / fail |
| `''` أو أي قيمة غير معروفة | `cbr >= 30%` (الافتراضي) | pass / fail |

#### الدمك الحقلي — `C.autoStatus('field', results, layer)`

| الطبقة | المعيار | نتيجة `auto` |
|---|---|---|
| `form` | `compaction >= 95%` | pass / fail |
| `g1` | `compaction >= 98%` | pass / fail |
| `g2` | `compaction >= 100%` | pass / fail |
| `''` أو أي قيمة غير معروفة | `compaction >= 95%` (الافتراضي) | pass / fail |

> **ملاحظة دقيقة:** لو المستخدم اختار «تلقائي» ومافيش قيمة نتيجة، المقارنة `NaN >= الحد` بترجع `false`، فالنتيجة بتتخزن `fail` مش `pending`. الاختبارات اللي ملهاش دالة تقييم بتفضل `pending`.

### حالة `status` في الاختبار المرجعي

- مسموح: `pass` / `fail` / `pending`.
- أي قيمة تانية أو قيمة ناقصة في الاختبار المرجعي → `pending`.
- في `app.js`: `status: t.status || 'pending'` **بدون تحقق** من القيمة.

---

## 4) الإعدادات `settings` — بدون PIN

الشكل الفعلي في `app.js`:

```js
settings: {
  autoSync: true,
  linkedName: "",
  lastSync: "",
  userName: ""
}
```

| الحقل | النوع | الافتراضي | المعنى |
|---|---|---|---|
| `autoSync` | `boolean` | `true` | مزامنة KMZ تلقائيًا بعد أي تعديل |
| `linkedName` | `string` | `''` | اسم ملف KMZ المرتبط |
| `lastSync` | `string` | `''` | آخر مزامنة — التطبيق بيكتبها `toLocaleString('ar-EG')` |
| `userName` | `string` | `''` | الاسم الظاهر في التحية |

### مهم جدًا: مفيش PIN داخل الحالة

- **مفيش** `settings.pin`.
- **مفيش** `settings.pinHash`.
- **مفيش** `settings.pinSet` في `app.js` الحالي.
- رمز الدخول بيتخزن **خارج الحالة تمامًا**:
  - في الطبقة الأصلية: PBKDF2 hash + ملح داخل `SharedPreferences`.
  - في متصفح بدون جسر: `minya.pin.hash` + `minya.pin.salt` فقط.
  - أي مفتاح قديم اسمه `minya.pin` بيتشال عند `loadState`.

> الاختبار المرجعي بيضيف حقل `settings.pinSet: boolean` كعلامة «هل تم تعيين PIN؟»، وبيحوّل أي `settings.pin` قديم لـ `pinSet: true` ثم بيحذف الـ PIN. **التطبيق الحالي مش بينتج `pinSet`**، وده فرق موثّق.

---

## 5) الميتا `meta`

| الحقل | النوع | الافتراضي | ملاحظات |
|---|---|---|---|
| `updatedAt` | `string` | `today()` | في `app.js` تاريخ فقط `YYYY-MM-DD`، و`saveState` بيحدّثه في كل حفظ |
| `kmzVersion` | `string` | `'1.0.0'` | إصدار عقد KMZ |

> الاختبار المرجعي بيشترط `updatedAt` يكون **ISO datetime** كامل، وبيقبل تاريخ فقط كمدخل ويحوّله لـ `T00:00:00.000Z`. التطبيق نفسه بيكتب تاريخ فقط.

---

## 6) دورة التحميل والحفظ

### `loadState()`

1. بيشيل أي مفتاح قديم `localStorage["minya.pin"]`.
2. بيحاول يقرأ من الجسر الأصلي `bridge('loadState')`.
3. لو رجع نص → `JSON.parse`؛ لو رجع كائن → يستخدمه مباشرة.
4. لو مفيش → يقرأ `localStorage["minya.state.v3"]`.
5. بينادي `normalizeState(raw)`.
6. `refreshCache()` يبني فهرس التغطية والإحصاءات.

### `saveState()`

1. بيحدّث `state.meta.updatedAt = today()`.
2. بيحاول يكتب `localStorage["minya.state.v3"]` داخل `try/catch` — أي خطأ سعة بيت ignored.
3. بينادي `bridge('saveState', [JSON.stringify(state)])` للطبقة الأصلية.
4. بعدها `commit()` بيعمل `refreshCache` + `scheduleSync` + `render`.

### مفاتيح التخزين

| المفتاح | الاستخدام |
|---|---|
| `minya.state.v3` | الحالة الكاملة |
| `minya.session` | علامة الجلسة في المتصفح فقط |
| `minya.pin.hash` | بصمة PIN في المتصفح (بدون جسر) |
| `minya.pin.salt` | ملح PIN في المتصفح (بدون جسر) |
| `minya.pin` | مفتاح قديم — بيتشال عند التحميل |

---

## 7) الترحيل والتطبيع `migration / normalization`

`normalizeState(raw)` في `app.js`:

| الحالة | السلوك |
|---|---|
| `raw` مش كائن (أو `null`) | يرجع `freshState()` كامل |
| `raw.sections` مش مصفوفة | يرجع القطاعات الافتراضية الـ 778 |
| `raw.sections` مصفوفة فاضية | تفضل فاضية — مفيش إعادة تعبئة من CSV |
| `raw.tests` مش مصفوفة | يرجع الاختبارات التجريبية الأربعة |
| `raw.version` أي قيمة | بيتفرض `3` |
| `settings` ناقصة | القيم الافتراضية (autoSync true، الباقي فاضي) |
| `meta` ناقصة | updatedAt = اليوم، kmzVersion = `1.0.0` |

### قواعد التطبيع لكل سجل

**Section:**
- `id`: `s.id` أو `csv-<index>`.
- `company`: `String(...)` أو `''`.
- `road`: `String(...).toUpperCase()`.
- `layer`: `String(...)` أو `form` لو فاضي.
- `from`: `+s.from || 0`.
- `to`: `+s.to || 0`.
- `date`: `String(...)` أو `''`.
- `note`: `String(...)` أو `''`.
- `source`: `s.source` أو `csv`.
- `createdAt`: `s.createdAt` أو `s.date` أو `''`.

**Test:**
- `id`: `t.id` أو `test-<index>`.
- `road`: uppercase.
- `from`: `+t.from || 0`.
- `to`: `t.to != null ? +t.to : +t.from` ثم `|| 0`.
- `station`: `t.station` أو `C.fmtStation(t.from)`.
- `offset`: `t.offset || 0`.
- `depth` / `sampleType`: كنص أو `''`.
- `layer`: `form` / `g1` / `g2` فقط، وإلا `''`.
- `type`: `t.type` أو `cbr`.
- `date`: كنص أو `''`.
- `results`: كائن أو `{}` (المصفوفات بتعدي في التطبيق لأن `typeof [] === 'object'`).
- `status`: `t.status` أو `pending` بدون تحقق.
- `notes`: كنص أو `''`.
- `demo`: `!!t.demo`.

### اللي `normalizeState` مش بيعمله

- مش بيتحقق من صحة `layer` / `source` / `status` / `type` / `date`.
- مش بيصلح المعرّفات المكررة.
- مش بيحافظ على الحقول الإضافية غير المعروفة — بيرجع كائن جديد بالحقول المعروفة فقط. (الاختبار المرجعي بيحافظ عليها.)
- مش بيحوّل التواريخ لتاريخ/وقت ISO كامل.
- مش بيعمل ترحيل خاص من إصدار 1 أو 2؛ بس بيفرض `version: 3` ويملأ الناقص.

### جدول الفجوات بين `app.js` والاختبار المرجعي

| البند | `app.js` الحالي | الاختبار المرجعي |
|---|---|---|
| `settings.pinSet` | غير موجود | مطلوب boolean |
| `settings.pin` القديم | بيتشال من `localStorage`، ومش بيتنسخ للحالة | بيتحول لـ `pinSet: true` ثم بيتحذف |
| `createdAt` للـ CSV | تاريخ فقط | ISO datetime كامل |
| `meta.updatedAt` | تاريخ فقط | ISO datetime كامل |
| `settings.lastSync` | ممكن يكون `toLocaleString('ar-EG')` | لازم فاضي أو ISO datetime |
| `layer` في الاختبار | موجود ومستخدم في التقييم | غير متحقق منه في الاختبار |
| صلاحية `status` | أي نص بيتقبل | `pass/fail/pending` فقط |
| صلاحية `source` | أي نص بيتقبل | `csv/app/kmz` فقط |
| `type` | أي نص بيتقبل | لازم نوع معروف من `core.js` |
| `results` مصفوفة | بتتقبل | مرفوضة — لازم كائن |
| الحقول الإضافية | بتتشال عند التطبيع | بتتحفظ |
| المعرّفات المكررة | مش بتتصلح | بتتصلح تلقائيًا |
| `sections`/`tests` مش مصفوفة | يرجع الافتراضي | الاختبار بترفض النسخة |

---

## 8) إصلاح المعرّفات المكررة

### الواقع في `app.js`

- `normalizeState` بيستخدم `s.id || ('csv-' + i)` و`t.id || ('test-' + i)`.
- **مفيش `Set` للمعرّفات المستخدمة، ومفيش إصلاح للتعارض.**
- لو نسخة احتياطية فيها معرّف مكرر أو معرّف ناقص بيتحول لـ `csv-0` مثلًا، ممكن يحصل تعارض.
- الإضافات الجديدة بتستخدم `newId()`:
  ```js
  id = prefix + '-' + Date.now().toString(36) + '-' + Math.floor(Math.random() * 1e5).toString(36)
  ```
  فاحتمال التعارض عمليًا ضعيف، لكنه مش مضمون.

### السلوك المرجعي في `state_schema_test.js`

الدالة `uniqueId(candidate, fallback, used)`:

1. لو `candidate` نص غير فاضي → يستخدمه بعد `trim`.
2. لو ناقص → `fallback` (`sec-<i>` للقطاعات، `test-<i>` للاختبارات).
3. لو المعرّف مستخدم قبل كده → يضيف لاحقة `-2` ثم `-3` … لحد ما يلاقي فريد.
4. `validateState` بترفض أي تكرار:
   - `sections[i].id: duplicate id "..."`
   - `tests[i].id: duplicate id "..."`

الاختبار بيتحقق إن:
- الحالة الأصلية المكررة **مرفوضة**.
- بعد `normalizeState` المعرّفات بتتصلح.
- الحالة بعد الإصلاح **بتعدي** التحقق.

### مفاتيح منع التكرار (Dedupe keys)

في استيراد KMZ وليس في النسخ الاحتياطي:

```js
// app.js
sectionKey = [companyBase(company), road, layer, from.toFixed(1), to.toFixed(1), date].join('|')
testKey    = [road, type, from.toFixed(1), date, JSON.stringify(results || {})].join('|')
```

- `companyBase` بتوحّد `الأندلس 2` → `الأندلس` و`الفرماوي 2` → `الفرماوي`.
- `testKey` في الاختبار المرجعي بيستخدم `stableStringify` عشان ترتيب مفاتيح `results` مايفرقش.
- **النسخ الاحتياطي بيتدمج بالـ `id` فقط**، مش بمفتاح المحتوى؛ فسجلين بنفس المحتوى ومعرّفين مختلفين ممكن يتدخلوا الاتنين.

---

## 9) حدود 10,000 سجل والأداء

### هل فيه حد أقصى فعلي؟

**لأ.** مفيش `MAX_SECTIONS` أو `MAX_TESTS` في `app.js` أو `core.js`. الحدود الموجودة:

- `ui.recordsLimit = 60` — للعرض في جدول «كل السجلات» فقط، و«عرض المزيد» بتزوده.
- `localStorage` في WebView عادةً حوالي **5 MiB**.
- `NativeBridge` فيه `MAX_IMPORT_BYTES = 64 MiB` لبعض عمليات الاستيراد الأصلية (مش شرط على مسار `WebApp` الحالي).

### قياسات فعلية من الاختبار المرجعي

| الحالة | الحجم المضغوط | UTF-8 | UTF-16 التقديري | نسبة الـ 5 MiB | التقييم |
|---|---:|---:|---:|---:|---|
| 778 قطاع + 4 اختبارات | 134,750 حرف | 140,937 بايت | ~269,500 بايت | 5.1% | `low` |
| 10,000 قطاع | 2,010,613 حرف | 2,308,613 بايت | ~4,021,226 بايت | 76.7% | `high` |

- الاختبار بيتحقق إن حالة 10,000 قطاع **صحيحة** (`validateState`).
- النسخ الاحتياطي لـ 10,000 قطاع بيعمل round-trip في **أقل من 5 ثواني** على بيئة الاختبار.
- `dedupeSections` على 10,000 سجل بتحافظ على المعرّفات الفريدة.
- عتبات الخطر في الاختبار: `>= 0.9` → `critical`، `>= 0.7` → `high`، `>= 0.5` → `medium`، غير كده `low`.

### الخلاصة العملية

- 10,000 سجل **ممكن** يشتغل ويعدي التحقق، لكنه بيوصل لـ **76.7%** من ميزانية `localStorage` وده `high`.
- `saveState` بيكتب في `localStorage` داخل `try/catch` وبيتجاهل خطأ السعة؛ يعني ممكن النسخة المحلية تفشل في الحفظ بينما نسخة الجسر الأصلي تنجح. لازم تعتمد على ملف الحالة الأصلي أو تصدير نسخة احتياطية.
- الأفضل عمليًا: تصدير نسخة احتياطية دوريًا، وتنضيف السجلات القديمة/المستوردة، وعدم الاعتماد على `localStorage` كنسخة وحيدة مع أحجام قريبة من 10k.

---

## 10) قواعد النسخ الاحتياطي

### التصدير `exportBackup()` في `app.js`

1. `JSON.stringify(state, null, 2)` — JSON منسّق بمسافتين.
2. اسم الملف: `minya_backup_<YYYY-MM-DD>.json`.
3. لو الجسر الأصلي فيه `saveBackup` → `bridge('saveBackup', [json, name])`.
4. غير كده → تنزيل مباشر `downloadBlob(json, name, 'application/json')`.

> التصدير **مش بينادي `normalizeState`** ومش بيحدّث `meta.updatedAt`. بيصدّر الحالة كما هي. وبما إن الحالة مفيش فيها PIN أصلًا، فمفيش PIN بيتسرب.

### الاستيراد `importBackup()` في `app.js`

1. لو الجسر الأصلي موجود → يفتح منتقي الملفات (`bridge('importBackup')`).
2. وإلا → `pickFile('.json,application/json')`.
3. `JSON.parse` — أي خطأ → رسالة «ملف نسخة احتياطية غير صالح».
4. لازم `data.sections` و`data.tests` يكونوا **مصفوفتين**، وإلا رسالة «بنية النسخة الاحتياطية غير صحيحة».
5. `normalizeState(data)` ثم عرض نافذة فيها:
   - «دمج مع الحالي» → يضيف السجلات اللي `id` بتاعها مش موجود.
   - «استبدال بالكامل» → `state = backupData` (بما فيه `settings` و`meta`).
6. `commit()` بعد الدمج/الاستبدال.

### الفرق عن الاختبار المرجعي

| البند | `app.js` | الاختبار المرجعي |
|---|---|---|
| التحقق من نص فاضي | `JSON.parse` هيرمي | يرفض برسالة `backup JSON is empty` |
| التحقق من كائن الجذر | بس `sections/tests` | لازم plain object |
| المصفوفات الناقصة | يرفض | يرفض |
| تطبيع قبل التصدير | لأ | `normalizeState` + `meta.updatedAt = now` |
| `meta.updatedAt` بعد التصدير | زي ما هو | وقت التصدير |
| الحقول الإضافية | بتتشال عند `normalizeState` | بتتحفظ |
| النسخة الفاضية | مدعومة | مدعومة |
| الدمج | بالـ `id` فقط | الاختبار بيدعم round-trip مش منطق دمج |

### قواعد أمان النسخة

- ملف النسخة ماينفعش يحتوي `pin` / `pinHash` / `pinSalt`.
- أي نسخة قديمة فيها `settings.pin` → `app.js` بيعيد بناء `settings` من الحقول المعروفة فقط، فالـ PIN مش هيدخل الحالة. الاختبار المرجعي بيحوّله لـ `pinSet` ثم بيحذفه.
- النسخة UTF-8، والملاحظات العربية بتتحفظ byte-for-byte (الاختبار بيتحقق من كده).
- يفضل إن المستخدم يعتبر النسخة بيانات مشروع حساسة (فيها أسماء شركات وملاحظات) حتى لو مفيش PIN.

---

## 11) الأمان

### 1) مفيش PIN نص صريح

- `State` نفسه **مافيهوش** أي حقل PIN.
- `loadState` بيشيل `localStorage["minya.pin"]` عند كل تشغيل (ترحيل أمني).
- في المتصفح بدون جسر:
  - بيتخزن `minya.pin.hash` + `minya.pin.salt` فقط.
  - الحساب: `SHA-256(salt + ':' + pin)`.
  - ده أضعف من PBKDF2، لكنه **مش نص صريح**.
- في الطبقة الأصلية (المسار الحالي `WebApp.AndroidBridge`):
  - `PBKDF2WithHmacSHA256` مع fallback لـ `PBKDF2WithHmacSHA1`.
  - **120,000 تكرار**، ملح عشوائي **16 بايت**، مفتاح **256 بت**.
  - الرمز الافتراضي `2026` بيتحسب hash عند أول استخدام فقط، ومش بيتخزن كنص.
  - التخزين في `SharedPreferences` تحت `pin_salt` / `pin_hash` / `pin_algo`.
- فيه كمان `Prefs.java` + `Crypto.java` بينفذوا نفس الفكرة بصيغة `pbkdf2$sha256$120000$<salt>$<hash>` و`JsonSanitizer` بيشيل مفاتيح `pin` / `pinHash` / `pin_hash` / `pin_salt` قبل كتابة `state.json`.

> **فرق تنفيذي:** `WebApp.saveState` بيكتب JSON كما هو ولا بينادي `JsonSanitizer`، لكن `app.js` أصلًا مش بيحط PIN في الحالة. النسخة الأكثر تشديدًا موجودة في `Prefs.saveState`. لو اتغيّر مسار الحفظ، لازم يتأكد إن مفاتيح PIN بتتشال.

### 2) النسخ الاحتياطي السحابي متوقف

من `app/AndroidManifest.xml`:

```xml
android:allowBackup="false"
android:fullBackupContent="false"
```

- يعني أندرويد مش هيعمل نسخة سحابية تلقائية لبيانات التطبيق.
- `android:usesCleartextTraffic="false"` كمان.
- صلاحيات التخزين القديمة `READ/WRITE_EXTERNAL_STORAGE` محدودة بـ `maxSdkVersion="28"`، والاعتماد الأساسي على SAF / MediaStore.

### 3) وضع الضيف للعرض فقط

- الدخول كضيف: `enterApp(true)` وبيتحط `guest = true`.
- جلسة الضيف **مش بتتحفظ**؛ `setSession` بيتنادى بس لو `!isGuest`.
- قائمة `GUEST_BLOCKED` بتمنع الإجراءات المعدّلة:
  - كل عمليات KMZ: `kmzMerge`, `kmzReplace`, `linkKmz`, `importKmz`, `unlinkKmz`, `syncNow`.
  - النسخ الاحتياطي: `importBackup`, `backupMerge`, `backupReplace`.
  - القطاعات: `newSection`, `saveSection`, `editSection`, `deleteSection`, `resetSection`, `prefillRemain`, `resetCsv`.
  - الاختبارات: `newTest`, `editTest`, `deleteTest`, `saveTest`, `clearTests`.
  - الإعدادات والرمز: `toggleAuto`, `changePin`, `savePin`.
- محاولة أي إجراء منهم بتطلع رسالة: «وضع الضيف للعرض فقط — سجّل الخروج ثم ادخل برمز المشروع للتعديل».
- حقل `setting.userName` نفسه محمي بـ `if (guest) return`.
- **المسموح للضيف:** القراءة، التنقل، الخريطة، الفلاتر، فتح المصادر، تصدير CSV/KMZ/نسخة للقراءة فقط (مش تعديل بيانات التطبيق).

### 4) نقاط إضافية

- التطبيق offline بالكامل؛ مفيش اتصال شبكة في منطق الحالة.
- `state.json` / ملف الحالة داخل مساحة التطبيق الخاصة.
- ربط KMZ عبر SAF ممكن يختار المستخدم مزود سحابي (Google Drive مثلًا)، ساعتها الملف بيطلع بره التطبيق باختيار المستخدم — لازم تنبيه واضح.
- `settings.lastSync` مش سر، لكنه ممكن يكشف وقت الاستخدام؛ مش جزء من PIN.

---

## 12) مثال JSON كامل

المثال ده بيوضح الشكل اللي `app.js` بينتجه فعليًا (لاحظ `createdAt` و`meta.updatedAt` تاريخ فقط، و`settings` بدون PIN):

```json
{
  "version": 3,
  "sections": [
    {
      "id": "csv-0",
      "company": "الخليج",
      "road": "MR1",
      "layer": "form",
      "from": 0,
      "to": 120,
      "date": "2026-05-18",
      "note": "",
      "source": "csv",
      "createdAt": "2026-05-18"
    },
    {
      "id": "app-m9x2k1-4f7",
      "company": "الأندلس",
      "road": "MR5",
      "layer": "g1",
      "from": 1200,
      "to": 1500,
      "date": "2026-12-04",
      "note": "استلام طبقة الزلطية الأولى",
      "source": "app",
      "createdAt": "2026-12-04T08:30:00.000Z"
    }
  ],
  "tests": [
    {
      "id": "demo-1",
      "road": "SR1",
      "from": 500,
      "to": 500,
      "station": "0+500",
      "offset": 0,
      "depth": "",
      "sampleType": "عينة مختلطة",
      "layer": "g1",
      "type": "cbr",
      "date": "2026-09-14",
      "results": { "cbr": 34 },
      "status": "pass",
      "notes": "طبقة أساس مساعد — استلام أولي",
      "demo": true
    },
    {
      "id": "test-m9y7p2-ab12",
      "road": "MR2",
      "from": 1200,
      "to": 1200,
      "station": "1+200",
      "offset": 0,
      "depth": "0.25",
      "sampleType": "عينة مختلطة",
      "layer": "form",
      "type": "field",
      "date": "2026-10-02",
      "results": { "dryDensity": 1.94, "compaction": 96.5 },
      "status": "pass",
      "notes": "دمك طبقة الفرمة",
      "demo": true
    }
  ],
  "settings": {
    "autoSync": true,
    "linkedName": "",
    "lastSync": "",
    "userName": ""
  },
  "meta": {
    "updatedAt": "2026-12-04",
    "kmzVersion": "1.0.0"
  }
}
```

### نفس المثال لو مطابق لعقد الاختبار المرجعي

الاختلافات المطلوبة في الاختبار:

```json
{
  "sections": [
    {
      "id": "csv-0",
      "createdAt": "2026-05-18T00:00:00.000Z"
    }
  ],
  "settings": {
    "autoSync": true,
    "linkedName": "",
    "lastSync": "",
    "userName": "",
    "pinSet": false
  },
  "meta": {
    "updatedAt": "2026-12-04T00:00:00.000Z",
    "kmzVersion": "1.0.0"
  }
}
```

---

## 13) ملخص سريع

- `State v3` = `version` + `sections` + `tests` + `settings` + `meta`.
- القطاعات الافتراضية 778 من `BASE.secs`، ومصادرها `csv/app/kmz`.
- الاختبارات فيها `layer` وتقييم تلقائي حسب الطبقة: CBR (10/30/80) والدمك (95/98/100)، وباقي الأنواع `pending`.
- `settings` **مافيهاش PIN خالص**؛ الرمز بيتخزن hash + salt خارج الحالة (PBKDF2 أصلي / SHA-256 في المتصفح).
- `meta.updatedAt` و`createdAt` في `app.js` تواريخ فقط؛ الاختبار المرجعي بيطلب ISO datetime.
- التطبيع بيملأ الناقص ويفرض `version: 3`، لكنه **مش بيصلح المعرّفات المكررة** ولا بيتحقق من `layer/source/status/type` ولا بيحافظ على الحقول الإضافية.
- عقد الاختبار بيصلح المعرّفات المكررة بلاحقة `-2`/`-3`، وبيتحقق من 10,000 سجل.
- 10,000 سجل بيعدي التحقق لكنه بيستهلك ~76.7% من 5 MiB وده خطر `high`؛ مفيش حد أقصى صريح، لكن لازم نسخ احتياطي وتنضيف.
- النسخ الاحتياطي JSON منسّق، استيراده بيدعم الدمج/الاستبدال، والدمج بالـ `id` فقط.
- الأمان: `allowBackup=false`، `fullBackupContent=false`، مفيش PIN نص صريح، والضيف للعرض فقط بإجراءات محظورة.
