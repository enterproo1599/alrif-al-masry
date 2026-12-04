# معمارية تطبيق «مدقات غرب غرب المنيا» (MinyaRoads)

> نظرة عامة على تصميم التطبيق من الداخل: الغلاف الأصلي (Java/WebView)، الجسر بين JS وAndroid، تدفق البيانات، نموذج البيانات، تصدير/استيراد KMZ، نموذج الأمان، الخطوط والستايل، ولماذا الخريطة مرسومة بـ Canvas بدل أي SDK خارجي.
> كل شيء هنا مبني على قراءة الكود الفعلي في `app/` — مفيش افتراضات من بره.

---

## ١) الصورة الكبيرة

التطبيق **تطبيق أوفلاين بالكامل**: لا يملك صلاحية `INTERNET` أصلاً، ولا يعتمد على أي مكتبة خارجية (لا AndroidX، لا Google Play Services، لا Gradle). الفكرة ببساطة:

1. **غلاف أندرويد أصلي** (Java خالص، متوافق مع Java 7) بيستضيف `WebView` وبيحمّل صفحة `index.html` من الأصول (`file:///android_asset/`).
2. **الواجهة كلها HTML/CSS/JS** عادي جوه الـ WebView — بدون أي framework (لا React ولا jQuery)، مجرد JavaScript صريح.
3. **جسر ثنائي الاتجاه** بين JS وJava: JS ينادي `window.Android.*` (دوال `@JavascriptInterface`)، والجافا ترد على JS عن طريق `window.MR.*` (دوال يعرفها `evaluateJavascript`).
4. **البيانات كلها محلية**: مضمّنة في `data.js` (مولّدة آليًا من ملفات المشروع الأصلية) + حالة المستخدم في ملف داخلي `state.json` + نسخة في `localStorage`.

```
┌─────────────────────────────────────────────────────────────────┐
│                        Android (Java, بدون مكتبات)                │
│                                                                  │
│  MainActivity ──► WebApp ──► AndroidBridge (window.Android)      │
│       │              │              │  vibrate / loadState /      │
│       │              │              │  saveState / exportKmz ...  │
│       │              ▼              ▼                             │
│       │        WebView (file:///android_asset/index.html)         │
│       │                                                          │
│  PdfActivity (عارض PDF بـ PdfRenderer)   SourceProvider (قراءة)  │
└───────────────────────────┬─────────────────────────────────────┘
                            │ window.Android  ⇅  window.MR.*
┌───────────────────────────▼─────────────────────────────────────┐
│                     الواجهة (HTML/CSS/JS داخل الأصول)             │
│                                                                  │
│  index.html  ──►  js/data.js  (بيانات ثابتة: الطرق، الاستلامات)  │
│              ──►  js/core.js  (منطق نقي بلا DOM — MinyaCore)     │
│              ──►  js/app.js   (DOM + حالة + أحداث — window.MR)   │
│                                                                  │
│  المصدر → state (in-memory) → localStorage + native state.json   │
│        → refreshCache() (فهرسة/إحصاءات) → render() → innerHTML   │
└──────────────────────────────────────────────────────────────────┘
```

---

## ٢) الغلاف الأصلي (Java) — الملفات والأدوار

| الملف | الدور |
|---|---|
| `app/src/com/minya/roads/MainActivity.java` | النشاط الرئيسي. ينشئ `WebView` برمجيًا (بدون XML layout)، يضبط الخلفية `#07101F`، يمرّر زر الرجوع إلى `window.MR.onBack()` — لو رجعت `true` يعني الواجهة تعاملت مع الرجوع (قفل نافذة/شيت/تفاصيل)، ولو `false` يُغلق التطبيق. يوجّه `onActivityResult` (نتائج SAF) إلى `WebApp.handleActivityResult`. |
| `app/src/com/minya/roads/WebApp.java` | قلب الغلاف: إعدادات الـ WebView، تحميل `index.html`، بناء نداءات JS بأمان (`buildJsCall` مع JSON escaping كامل — كل النصوص غير ASCII تُرمَّز `\uXXXX`)، الانتظار حتى يظهر `window.MR` ثم استدعاء `onNativeReady()` (24 محاولة كل 250ms)، ويحتوي الكلاس الداخلي **`AndroidBridge`** (الجسر الحقيقي). |
| `app/src/com/minya/roads/PdfActivity.java` | عارض PDF أصلي بـ `PdfRenderer` (API 21+): تمرير، تكبير بالقرص والنقر المزدوج، حفظ موضع القراءة والزوم، مشاركة الملف عبر `SourceProvider`. يُفتح من JS عبر `Android.openPdf("sources/main.pdf")`. |
| `app/src/com/minya/roads/SourceProvider.java` | `ContentProvider` قراءة-فقط بـ authority `com.minya.roads.files`: يقدّم `assets/sources/*` وملفات الكاش عبر `content://` بأمان (يرفض `..`، اسم ملف واحد فقط، الكتابة ممنوعة، `openFile` بوضع `r` فقط) — لمشاركة الـ PDF مع تطبيقات تانية بدون منح وصول عام. |
| `app/src/com/minya/roads/NativeBridge.java` | **تنفيذ بديل/موازي للجسر** موجود في الشجرة لكنه **غير موصول** بـ `MainActivity` (لا يوجد أي مرجع له من `WebApp`/`MainActivity`). نفس الفكرة بتنظيم مختلف (ملفات منفصلة بدل كلاس داخلي). |
| `app/src/com/minya/roads/Prefs.java` + `Crypto.java` | نفس القصة: نسخة أكثر تحصينًا (كتابة `state.json` ذرّية tmp→fsync→rename، إزالة مفاتيح PIN من الحالة قبل الحفظ، `PBKDF2WithHmacSHA256` مع مقارنة ثابتة الزمن، تنسيق تخزين `pbkdf2$sha256$iters$salt$hash`) — موجودة لكن غير مستدعاة من المسار الفعلي. المسار الفعلي للـ PIN هو `WebApp.AndroidBridge` (انظر قسم الأمان). |

**ملاحظة مهمة:** كل ملفات الجافا متوافقة مع Java 7 (بلا lambdas/streams/`java.time`)، والبناء يتم بـ ECJ بدون Gradle عبر `build.sh` (aapt → ECJ → dx → zipalign → apksigner). `minSdk 24` / `targetSdk 31`، والحزمة `com.minya.roads`.

### لماذا WebView وليس تطبيقًا أصليًا كاملًا؟
- المحتوى (خرائط، جداول، نماذج، رسوم بيانية) كثيف النصوص والجداول العربية — الويب أنسب وأسرع تطويرًا.
- التطبيق يعمل بلا إنترنت، فلا حاجة لمزامنة شبكة ولا لحزم SDK ثقيلة.
- المتطلبات الأصلية الحقيقية قليلة ومحددة (ملفات، اهتزاز، PDF، PIN) — وهي ما يغطيه الجسر.

---

## ٣) جسر JS ↔ Native — الدوال والغرض منها

### ٣.١ من JS إلى Native — `window.Android.*` (كلها `@JavascriptInterface` في `WebApp.AndroidBridge`)

| الدالة | الغرض |
|---|---|
| `vibrate(ms)` | اهتزاز قصير للتغذية الراجعة (محدود بـ 1000ms). |
| `loadState()` | يقرأ `state.json` من ملفات التطبيق الداخلية ويرجعه كنص (أو `null`). |
| `saveState(json)` | يكتب `state.json` (UTF-8) في `filesDir`. |
| `exportKmz(kml, name)` | يبني KMZ (zip) في الذاكرة ويحفظه في **Downloads** (عبر `MediaStore` على API 29+، أو `getExternalFilesDir` على الأقدم)، ثم ينادي `MR.onKmzSaved(name, path)`. |
| `syncKmz(kml)` | يعيد كتابة ملف KMZ **المرتبط** (SAF uri محفوظ) — المزامنة التلقائية بعد أي تعديل. |
| `linkKmz(kml, name)` | لو فيه ملف مرتبط: يعيد كتابته فورًا ويرجع اسمه. غير كده يفتح منتقي SAF (`ACTION_CREATE_DOCUMENT`) ويكمل بعد اختيار المستخدم (`onDocumentCreated`). |
| `pickKmz()` | يفتح منتقي SAF (`ACTION_OPEN_DOCUMENT`) لاختيار ملف مرتبط موجود مسبقًا (`onDocumentPicked`). |
| `unlinkKmz()` | يلغي صلاحية SAF المحفوظة (`releasePersistableUriPermission`) ويمسح بيانات الربط من SharedPreferences. |
| `importKmz()` | منتقي SAF لقراءة KMZ/KML؛ يستخرج `doc.kml` من الـ zip ويرسله لـ `MR.onKmzImported(kmlText, name)`. |
| `saveBackup(json, name)` | يحفظ نسخة احتياطية JSON في Downloads (`minya_backup_YYYY-MM-DD.json`). |
| `importBackup()` | منتقي SAF لقراءة نسخة احتياطية → `MR.onBackupImported(text, name)`. |
| `isLoggedIn()` / `setLoggedIn(bool)` | علم الجلسة في SharedPreferences (`minya_bridge`). |
| `verifyPin(pin)` | تحقق من PIN: افتراضيًا `2026`؛ بعد التغيير يقارن PBKDF2 (SHA-256 على API≥26 وإلا SHA-1) مع salt مخزّن. |
| `setPin(pin)` | يولّد salt عشوائي 16 بايت ويخزّن hash فقط (120000 تكرار) — لا يُخزَّن النص الصريح أبدًا. |
| `openPdf(assetPath)` | يفتح `PdfActivity` على `assets/sources/<name>`. |
| `shareText(text, name)` | مشاركة نص عبر `Intent.ACTION_SEND`؛ لو النص > 200KB يُحفظ كملف أولًا ثم يُشارك كـ stream (تفادي `TransactionTooLargeException`). |
| `toast(msg)` | Toast عربي قصير. |

ملاحظات تنفيذية:
- كل ما يلمس الـ UI أو المنتقيات يُنفَّذ على **خيط الـ UI** عبر `runOnUiThread`؛ عمليات الملفات تتم على خيط الجسر.
- نتائج SAF ترجع عبر `handleActivityResult` بأكواد: `4101` ربط جديد، `4102` اختيار ملف موجود، `4103` استيراد KMZ، `4104` استيراد نسخة احتياطية.
- أسماء الملفات تُعقَّم بـ `safeName()` (ممنوع `/` و`\` وأحرف خطرة، لا أسماء تبدأ بنقطة).
- KMZ يُبنى في الذاكرة: `doc.kml` + أيقونات `assets/kmz_icons/*.png` تحت `files/` داخل الـ zip — نفس الأيقونات المُشار إليها في أنماط KML (`files/st_major.png` …).

### ٣.٢ من Native إلى JS — `window.MR.*` (تُعرَّف في آخر `app.js`)

| الدالة | متى تُستدعى | وظيفتها |
|---|---|---|
| `onNativeReady()` | بعد `onPageFinished` + نجاح فحص `typeof window.MR.onNativeReady === 'function'` | يعيد قراءة `loadState()` من الأصلي (لو فيه بيانات أحدث) ويحدّث الواجهة و`updateSyncChip()`. |
| `onBack()` | من `MainActivity.onBackPressed()` | يقفل المودال ثم الشيت ثم تفاصيل الطريق ثم يرجع للتبويب الرئيسية؛ يرجع `true` لو تعامل، وإلا `false` فيُغلق التطبيق. |
| `onKmzLinked(name)` | بعد ربط/إنشاء ملف KMZ | يحفظ `linkedName` في الحالة، يحدّث الـ chip، ويطلق `syncNow(true)` فورًا. |
| `onKmzSaved(name, path)` | بعد تصدير/مزامنة ناجحة | يحدّث `lastSync` ويعرض Toast. |
| `onKmzImported(text, name)` | بعد قراءة ملف KMZ للاستيراد | يمرر للـ parser ويعرض حوار الدمج/الاستبدال. |
| `onKmzError(msg)` | عند أي فشل KMZ | Toast بالخطأ. |
| `onBackupImported(text, name)` / `onBackupSaved(name, path)` | استيراد/حفظ النسخة الاحتياطية | نفس فكرة KMZ. |

### ٣.٣ مسار احتياطي داخل JS
كل نداء جسر يمر عبر `bridge(name, args)` في `app.js`، وهي دالة آمنة: لو `window.Android` غير موجود (فتح `index.html` في متصفح عادي) ترجع `undefined` وتسقط الواجهة تلقائيًا لمسار بديل: تنزيل Blob، و`<input type=file>` للاستيراد، و`localStorage` للحالة. لذلك التطبيق يعمل أيضًا داخل متصفح عادي (مفيد للتطوير والفحص).

---

## ٤) تدفق البيانات — من الأصول إلى الشاشة

```
assets/js/data.js  (window.BASE — مولّد آليًا، لا يُحرَّر يدويًا)
  roads: 46 طريق (إحداثيات WGS84 + الأطوال + الأجزاء متعددة المسارات)
  secs:  778 استلامًا  [company, road, layer, from, to, date, note]
  comps/ctotal: موقف شركات الشبكة الرئيسية (153.5 كم، حتى 2026-11-23)
  cx/cxt: المجمع الخدمي الصناعي (6.73 كم)
  bas/bast: الأحواض (32 حوضًا)
  asOf / secsAsOf: تواريخ سريان البيانات
        │
        ▼
freshState()  ──►  sections: secs.map(...)  (id: 'csv-<i>', source:'csv')
                   tests:    4 اختبارات demo (demo:true)
                   settings: { autoSync:true, linkedName:'', lastSync:'', userName:'' }
        │
        ▼
loadState()  ←  native loadState() (state.json)  أو  localStorage['minya.state.v3']
        │        ثم normalizeState(): تطبيع الأنواع، القيم الافتراضية، إسقاط أي حقل ناقص
        ▼
state (in-memory) ──► refreshCache() ──► MinyaCore.buildIndex(sections)
        │                                   → index[road][layer][company] = [[from,to],...]
        │                                   → allStats / totals (أطوال منفذة/متبقية لكل طبقة)
        ▼
render() ──► innerHTML لأقسام: home / map / roads / exec / tests / more
             (الأحداث تُفوَّض عبر data-act attributes على document)
        │
        ▼
أي تعديل → commit() → saveState() (localStorage + native) + refreshCache() + scheduleSync()
             → بعد 400ms من السكون: syncNow(true) → buildKml() → Android.syncKmz()
```

**دورة العرض:** لا يوجد diffing ولا virtual DOM — كل `render()` تبني HTML نصيًا للتبويب الحالي وتستبدل `#view`. التبويبات الستة: `home` (لوحة معلومات)، `map` (خريطة Canvas)، `roads` (قائمة + تفاصيل طريق)، `exec` (إضافة استلام قطاع)، `tests` (اختبارات التربة)، `more` (إعدادات/KMZ/نسخة احتياطية/عن التطبيق).

---

## ٥) نموذج بيانات القطاعات والاختبارات

### ٥.١ القطاع (Section) — استلام تنفيذ طبقة في طريق
| الحقل | النوع | ملاحظات |
|---|---|---|
| `id` | string | `csv-<i>` للاستلامات الأصلية، `kmz-<rand>` للمستورد، `app` للمضاف من التطبيق |
| `company` | string | الخليج / الأندلس / فادماك / ام تي ناشيونال / الفرماوي (مع aliases: `الأندلس 2`→`الأندلس`…) |
| `road` | string | معرّف الطريق uppercase مثل `MR1`, `SR13` |
| `layer` | enum | `form` (الفرمة) / `g1` (زلطية أولى) / `g2` (زلطية ثانية) |
| `from`, `to` | number (متر) | الاستيشن بالكيلومتر كنقطة عشرية؛ `fmtStation()` تعرضه بالصيغة `1+200` |
| `date` | `YYYY-MM-DD` | تاريخ الاستلام |
| `note`, `source`, `createdAt` | string | `source` ∈ `csv` / `app` / `kmz` |

الطبقات الثلاث معرّفة في `core.js` كـ `LAYERS` بألوانها (برتقالي/أصفر/أخضر) وأكواد KML المقابلة (`ff0080ff` …). التغطية تُحسب باتحاد الفترات (`mergeIntervals`/`clipParts`/`complement`) — التداخلات بين الشركات مسموحة وموجودة فعليًا في البيانات، لذا «المتبقي» يُحسب كاتحاد لا كمجموع.

### ٥.٢ الاختبار (Test) — اختبار تربة مربوط بطريق واستيشن
| الحقل | ملاحظات |
|---|---|
| `road`, `from` (= `to` غالبًا) | موضع الاختبار |
| `station` / `offset` / `depth` / `sampleType` | تفاصيل العينة |
| `layer` | نفس enum الطبقات |
| `type` | أحد 8 أنواع: `proctor` (بروكتور)، `cbr` (CBR)، `sieve` (منخلي)، `atterberg` (أتربرج)، `field` (كثافة حقلية)، `specific` (الوزن النوعي)، `chemical` (SO₃/Cl)، `plate` (لوح تحميل) |
| `results` | object حر حسب نوع الاختبار (`{cbr: 34}` …) |
| `status` | `pass` / `fail` / `pending` — يُحسب تلقائيًا عبر `autoStatus()` حيث توجد حدود (CBR: ≥10 فرمة / ≥30 زلطية أولى / ≥80 زلطية ثانية؛ الدمك: ≥95/98/100) |
| `demo` | `true` للاختبارات الأربعة التجريبية المزروعة في `freshState()` |

### ٥.٣ حالة التطبيق الكاملة (`state`, version 3)
```json
{
  "version": 3,
  "sections": [ ... ],
  "tests":    [ ... ],
  "settings": { "autoSync": true, "linkedName": "", "lastSync": "", "userName": "" },
  "meta":     { "updatedAt": "2026-…", "kmzVersion": "1.0.0" }
}
```
تُخزَّن مرتين: `localStorage['minya.state.v3']` و`state.json` في ملفات التطبيق الخاصة (عبر الجسر). عند الإقلاع يُفضَّل مصدر الأصلي ثم localStorage كاحتياط، ودائمًا تمر عبر `normalizeState()` للتطبيع. الترحيل: أي `minya.pin` قديم (نص صريح) يُمحى عند `loadState()`.

---

## ٦) تصدير/استيراد/مزامنة KMZ — الدورة كاملة

### ٦.١ التصدير (`buildKml` في `core.js`)
الدالة تبني KML 2.2 نصيًا بالترتيب:
1. `Document` بمعلومات المشروع (العميل، الاستشاري، الإصدار، تاريخ التحديث) + `LookAt` على مركز المشروع.
2. أنماط: `L_form/L_g1/L_g2` (ألوان الطبقات)، `L_base`، `L_rem` (المتبقي، متقطع)، `C_<شركة>` (لون كل شركة)، وأيقونات `st_major` / `test_pass` / `test_fail` / `test_pending` (ملفات `files/*.png` داخل الـ KMZ).
3. مجلد «معلومات المشروع» بجدول HTML داخل `description`.
4. مجلد لكل شركة → مجلد لكل طريق → مجلد لكل طبقة → `Placemark` لكل استلام، بـ `LineString` (إحداثيات مقطع الطريق بين `from` و`to`) و**`ExtendedData`**: `minya_app=1`, `company`, `road`, `layer`, `from`, `to`, `date`, `note`, `source` — دي المفاتيح اللي بيقرأها الـ import تاني.
5. مجلد «المتبقي (محسوب)»: مكمّل فترات الاستلام لكل طبقة/طريق (بخط متقطع `L_rem`).
6. مجلد «اختبارات التربة»: `Placemark` نقطة لكل اختبار مع `ExtendedData`: `minya_app=1`, `test=1`, `test_type`, `road`, `layer`, `sample_type`, `depth`, `station`, `date`, `status`, `results` (JSON)، `notes`.
7. مجلد «الاستيشنات الرئيسية»: نقطة كل 1000 م + البداية والنهاية.

النص الناتج يروح لـ `Android.exportKmz(kml, 'Minya_Roads.kmz')` أو `syncKmz(kml)`. الكود الأصلي يغلّفه في ZIP باسم `doc.kml` + الأيقونات → ملف `.kmz` صالح لـ Google Earth (انظر `docs/KMZ_SCHEMA.md` و`docs/KMZ_GOOGLE_EARTH_TEST.md`).

### ٦.٢ الربط والمزامنة (SAF)
```
JS: linkKmz ──► native: لو فيه URI محفوظ → كتابة فورية + إرجاع الاسم
                      وإلا → ACTION_CREATE_DOCUMENT (منتقي "حفظ باسم")
                              │ المستخدم يختار مكان
                              ▼
                     takePersistableUriPermission (READ|WRITE)
                     take/persist → يُكتب الـ KMZ → يُخزَّن URI في SharedPreferences
                              ▼
                     MR.onKmzLinked(name) → JS يحفظ linkedName + syncNow(true)
```
بعد كده **كل** `commit()` (أي تعديل على الحالة) يزامن تلقائيًا بعد 400ms debounce عبر `syncKmz` — أي كتابة فوق نفس الملف عبر الـ SAF URI. `unlinkKmz` يلغي الصلاحية ويمسح المفاتيح. لو الجهاز لا يدعم الصلاحية الدائمة، التزامن يفشل بهدوء مع Toast خطأ.

### ٦.٣ الاستيراد (`parseKml` في `core.js`)
1. `importKmz()` → منتقي SAF → الكود الأصلي يقرأ الملف؛ لو ZIP يستخرج `doc.kml` (أو أي `*.kml` كاحتياط) وإلا يعامله كـ KML نصي.
2. JS يستلم النص ويمرره لـ `MinyaCore.parseKml` → `DOMParser` → يمشي على كل `Placemark` ويقرأ `ExtendedData/Data`.
3. أي Placemark فيه `test` أو `test_type` → اختبار؛ وإلا لو فيه `road+layer+from+to` → استلام. (الـ `minya_app=1` يميّز ملفاتنا، لكن المنطق يعتمد على الحقول نفسها.)
4. إزالة التكرار بمفتاحين: `secKey` = `company|road|layer|from.toFixed(1)|date` للاختبارات… وللاختبارات `testKey` = `road|type|from|date|JSON(results)`.
5. يعرض حوار: **دمج (تجاهل المكرر)** أو **استبدال الكل** — ثم `commit()`.

### ٦.٤ النسخة الاحتياطية (JSON)
`saveBackup` / `importBackup` — JSON كامل للـ `state` عبر SAF أو `Downloads`، مع نفس منطق الدمج/الاستبدال عبر `handleBackupText`/`applyBackup`. (وضع المتصفح: `<input type=file>` + Blob download.)

---

## ٧) نموذج الأمان

| المحور | الوضع الفعلي |
|---|---|
| **الشبكة** | لا توجد صلاحية `INTERNET` إطلاقًا، و`usesCleartextTraffic="false"`، و`WebViewClient.shouldOverrideUrlLoading` يرفض أي URL خارج `file:///android_asset/`. التطبيق معزول تمامًا عن الشبكة. |
| **PIN** | الافتراضي `2026` (مذكور في شاشة الدخول وقابل للتغيير من الإعدادات). التخزين: في المسار الفعّال (`WebApp.AndroidBridge`) salt عشوائي 16 بايت + PBKDF2 (SHA-256 على API≥26 وإلا SHA-1) بـ 120,000 تكرار، والتخزين في SharedPreferences `minya_bridge` (`pin_salt`/`pin_hash`/`pin_algo`) — لا يُخزَّن النص الصريح أبدًا. (المسار البديل غير الموصول `Prefs/Crypto` يضيف: صيغة `pbkdf2$sha256$iters$salt$hash`، مقارنة ثابتة الزمن، وتنقية `state.json` من مفاتيح PIN قبل الحفظ + كتابة ذرية — وهو المرجع لو رُبط لاحقًا.) |
| **localStorage** | `minya.session` (علم جلسة)، `minya.state.v3` (الحالة). أي `minya.pin` قديم يُمحى عند الإقلاع. ملاحظة: النسخة في localStorage لا تُنظَّف من مفاتيح PIN لأنها لا تحتويها أصلًا (PIN لا يدخل state). |
| **وضع الضيف (Guest)** | زر «استكشاف سريع بدون رمز» على شاشة الدخول: يدخل بدون PIN (`guest=true`) — قراءة كاملة للبيانات والخريطة، لكن تعديلات الإعدادات الحساسة (مثل `userName`) محظورة، والرمز الافتراضي يظل مطلوبًا لأي جلسة كاملة. مناسب للعرض في الموقع بدون كشف الإعدادات. |
| **SAF بدل مسارات خام** | كل وصول لملفات خارج sandbox التطبيق يمر عبر Storage Access Framework مع صلاحيات مؤقتة/دائمة (`takePersistableUriPermission`) — لا يوجد `READ/WRITE_EXTERNAL_STORAGE` إلا حتى API 28، ولا يوجد وصول مباشر للتخزين على API 29+ (كل شيء عبر `MediaStore` أو SAF). |
| **ContentProvider** | `SourceProvider` قراءة فقط، يرفض `..` وأسماء متعددة المقاطع، و`openFile` بوضع `r` فقط، و`exported=false` مع `grantUriPermissions` — مشاركة PDF دون كشف باقي الملفات. |
| **PDF/المشاركة** | `shareText` يحوّل النصوص الضخمة لملفات قبل المشاركة؛ `PdfActivity` لا يصدّر أي شيء للويب. |
| **التوقيع** | APK موقّع بـ debug keystore (`build.sh` يولّده مرة واحدة ويعيد استخدامه ليبقى `adb install -r` يعمل ترقيًا). `allowBackup="false"` و`fullBackupContent="false"` — لا نسخ احتياطي للنظام يكشف `state.json`/PIN. |
| **WebView** | `setAllowFileAccess(true)` و`setAllowUniversalAccessFromFileURLs(true)` مضبوطان (يلزم لقراءة الأصول وتشغيل التطبيق من `file://`) — مقبول لأن المحتوى محلي 100% ولا يُحمَّل أي موقع خارجي، و`shouldOverrideUrlLoading` يمنع أي تنقّل خارجي. `WebView.setWebContentsDebuggingEnabled(true)` مفعّل (يفيد التطوير؛ يُفضّل تقييده للإنتاج). |

**حدود الأمان المعروفة (بأمانة):**
- PIN مكوّن من 4 أرقام — حماية من العبث العادي وليست تشفير بيانات؛ البيانات نفسها غير مشفّرة على القرص.
- مقارنة PIN في المسار الفعّال (`WebApp`) ليست ثابتة الزمن (النسخة `Crypto.java` الأقوى غير موصولة بعد).
- `state.json` في المسار الفعّال لا يمر عبر `JsonSanitizer` (موجود فقط في المسار البديل) — عمليًا لا يحتوي الحالة أي PIN لأن PIN لا يُخزَّن في state.

---

## ٨) الخطوط واستراتيجية CSS

- **خطوط محلية 100%** (لا Google Fonts ولا CDN): `assets/fonts/Cairo.ttf` (وزن متغير 200–900، للواجهة كلها) و`ArefRuqaa-Regular/Bold.ttf` (للتوقيع «اعداد م عمرو» والعناوين الفنية بخط رقعة) — تُحمَّل عبر `@font-face` مع `font-display:swap`.
- **ملف واحد** `assets/css/app.css` (~486 سطرًا) بلا preprocessor: متغيرات CSS في `:root` (لوحة «ليلي عميق + ذهبي رملي + تركواز»: `--bg:#060d18`، `--gold:#e5ae4f`، `--teal:#2dd4bf`)، RTL كامل (`<html dir="rtl" lang="ar">`)، safe-area insets للشاشات الحديثة، خلفية متدرجة + شبكة خفيفة بـ `radial/linear-gradient`، ظلال و`border-radius:20px` موحّدة، وأيقونات SVG inline (لا icon font).
- الهوية البصرية: لوجو SVG مرسوم يدويًا (طريقان ذهبيّان + شمس) مكرر في شاشة الدخول والـ topbar والـ favicon (data-URI).
- لا أطر عمل CSS — كل التنسيقات يدوية ومنظمة بتعليقات أقسام (`/* ===== الخريطة ===== */` إلخ).

---

## ٩) لماذا خريطة Canvas ولا يوجد Map SDK؟

1. **التطبيق ممنوع من الإنترنت أصلًا** — Google Maps/Mapbox/OSM كلها تحتاج بلاطات (tiles) من الشبكة أو حزمة بيانات ضخمة مُسبقة التنزيل؛ لا يمكن تحميلها على جهاز التابلت في الموقع.
2. **البيانات محلية ومعروفة المدى**: 46 طريقًا بإحداثيات WGS84 من Civil 3D (`ALL ROAD KMZ.kml` → `tools/build_data.py` → `data.js`). إسقاط مسطّح بسيط حول مركز المشروع (`kx = 111320·cos(lat)`, `ky = 110540`) يكفي تمامًا على مدى بضعة كيلومترات ويحافظ على النسب.
3. **لا مفاتيح API ولا فوترة ولا شروط ترخيص** — لا شيء يكسر بعد سنة في جهاز ميداني.
4. **تحكم كامل في الرسم**: تلوين القطاعات حسب الطبقة/الشركة، المتبقي بخط متقطع، نقاط الاختبارات بألوان pass/fail/pending، الاستيشنات كل 1 كم، GPS الموقع الحالي، pinch-zoom/pan/tap-hit-testing — كلها `CanvasRenderingContext2D` مباشرة (~150 سطرًا) بدون أي تبعية.
5. **الأداء**: رسم آلاف النقاط على Canvas أسرع وأخف من أي WebView map بديل، مع `requestAnimationFrame` للتجميع و`devicePixelRatio` حتى 2 لحدة النصوص على شاشة التابلت.
6. البيانات تُعرض **كخريطة مواقع نسبية** وليست للملاحة — لا حاجة لـ routing/satellite/labels جاهزة.

المقايضة المقبولة: لا توجد صور أقمار صناعية ولا أسماء أماكن — وهذا غير مطلوب في سياق «تتبع تنفيذ مدقات» داخل موقع معروف للفريق.

---

## ١٠) خريطة الملفات (كامل المشروع)

```
minya_roads/
├── AndroidManifest (داخل app/)      الحزمة com.minya.roads، minSdk 24 / targetSdk 31
├── build.sh                          بناء بدون Gradle: aapt → ECJ(-source 1.7) → dx → zipalign → apksigner
├── debug.keystore                    مفتاح التوقيع (يُنشأ مرة ويُعاد استخدامه)
├── PROJECT.md                        ملف البناء والقرارات والتاريخ (المرجع الأعلى)
├── base.json                         بيانات أساسية/مرجعية للمولّدات
├── app/
│   ├── AndroidManifest.xml           لا INTERNET؛ MainActivity + PdfActivity + SourceProvider
│   ├── src/com/minya/roads/
│   │   ├── MainActivity.java         الاستضافة + زر الرجوع + تمرير SAF results
│   │   ├── WebApp.java               إعدادات WebView + كل منطق الجسر + AndroidBridge (المسار الفعّال)
│   │   ├── PdfActivity.java          عارض PDF أصلي (PdfRenderer + إيماءات + مشاركة)
│   │   ├── SourceProvider.java       ContentProvider قراءة-فقط لـ assets/sources و cache
│   │   ├── NativeBridge.java         جسر بديل موازٍ (غير موصول — مرجعي)
│   │   ├── Prefs.java                بديل محصّن: كتابة state.json ذرّية + جسور PIN (غير موصول)
│   │   └── Crypto.java               PBKDF2 + مقارنة ثابتة الزمن + صيغة تخزين (غير موصول)
│   ├── res/                          الأيقونات (mipmap*/ic_launcher*)، splash_bg، styles/colors/strings، logo_mark
│   └── assets/
│       ├── index.html                الهيكل (شاشة الدخول + التطبيق + جذور modal/sheet/toast)
│       ├── css/app.css               نظام التصميم الداكن الذهبي/التركوازي (RTL)
│       ├── fonts/                    Cairo.ttf + ArefRuqaa-Regular/Bold.ttf
│       ├── js/
│       │   ├── data.js               BASE (roads/secs/comps/…) + APP_META — مولّد، لا يُحرَّر يدويًا
│       │   ├── core.js               MinyaCore: منطق نقي (إحصاءات، استيشنات، بناء/تحليل KML، أنواع الاختبارات) — يعمل في Node للاختبار
│       │   └── app.js                MinyaApp: DOM/الحالة/الأحداث/الخريطة — يعرّف window.MR
│       ├── kmz_icons/                st_major / test_pass / test_fail / test_pending (PNG داخل KMZ)
│       └── sources/                  main.pdf / center.pdf / basins.pdf + sections.csv + all_roads.kml + build_kmz.py + الأصل (مصادر التوثيق داخل التطبيق)
├── tools/                            build_data.py (توليد data.js)، test_core.js / state_schema_test.js / ui_smoke.js / perf_bench.js (اختبارات)، test_kmz.py + fixtures، verify_apk.sh، adb_install.sh، make_icons.py …
├── build/                            مخرجات البناء: MinyaRoads.apk، app-unsigned.apk، work/ (classes)، fixtures/، test_export.kml
├── docs/                             هذا الملف + OFFLINE_INSTALL_GUIDE / KMZ_SCHEMA / KMZ_GOOGLE_EARTH_TEST / STATE_SCHEMA / DATA_DICTIONARY / SOIL_TEST_SPECS / PERFORMANCE_PLAN / APK_QA_CHECKLIST / PRIVACY_OFFLINE / BUILD_RUNBOOK / A11Y_REPORT / UI_VISUAL_REVIEW / PDF_CROSSLINK / ui_patch.css
└── uploads/                          المدخلات الخام: sections.csv، ALL ROAD KMZ.kml، ملفات PDF الثلاثة، Minya_Roads_App.html الأصلي
```

---

## ١١) ملخص سريع

تطبيق أوفلاين بالكامل: غلاف Java رقيق (WebView + جسر `@JavascriptInterface`) يعرض واجهة عربية RTL بلا أي framework، ببيانات هندسية ثابتة (`data.js` مولّدة من ملفات Civil 3D/CSV) وحالة مستخدم تُحفظ في `state.json` داخلي و`localStorage`. القطاعات تُسجَّل لكل شركة/طبقة (فرمة/زلطية أولى/ثانية) مع اختبارات تربة بحدود قبول تلقائية، والخريطة مرسومة بـ Canvas بإسقاط مسطّح محلي بدل أي SDK — لأن لا إنترنت ولا مفاتيح ولا تبعيات. التزامن مع Google Earth يتم عبر بناء KMZ في `core.js` (`buildKml`) بتغليفه ZIP على الجانب الأصلي، واستيراده بـ `parseKml` مع دمج/استبدال ومنع التكرار، والربط يتم بـ SAF مع صلاحية دائمة ومزامنة تلقائية بعد كل تعديل. الأمان: لا شبكة إطلاقًا، PIN مُشفّر (PBKDF2) مع وضع ضيف، مشاركة وقراءة ملفات عبر SAF/ContentProvider فقط. الخطوط محلية (Cairo + Aref Ruqaa) والثيم داكن بذهبي/تركواز بلا أي CDN. أكبر ملاحظة معمارية: يوجد مساران للجسر في الشجرة — الفعّال (`WebApp.AndroidBridge`) والبديل المحصّن (`NativeBridge/Prefs/Crypto`) غير الموصول — ويستحق التوحيد في إصدار قادم.
