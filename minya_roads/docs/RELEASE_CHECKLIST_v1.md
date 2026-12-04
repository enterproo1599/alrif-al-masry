# قائمة فحص إصدار v1.0.0 — «مدقات غرب غرب المنيا»

- **التاريخ:** 2026-12-04
- **الحزمة:** `com.minya.roads` — الإصدار 1.0.0 (versionCode 1) — minSdk 24 / targetSdk 31
- **ملف الفحص:** `build/MinyaRoads.apk`
- **حجم APK:** **1,747,645 بايت (~1.67 ميجابايت)**
- **SHA-256:** `ce76163f79f35d9196869a4439b03b6201d8acb63fc71135ab60e70a81e40259`
- **طريقة الفحص:** فحص ثابت (كود + أدوات فحص APK) — **لم يُثبَّت أو يُشغَّل التطبيق على أي جهاز**. `adb devices` تُرجع قائمة فارغة، فكل ما يحتاج تشغيلًا فعليًا على SM-T505N مُعلَّم **BLOCKED**.
- **ملاحظة توقيع:** الـ APK موقّع، لكن بشهادة **Android Debug** (`CN=Android Debug, O=Android, C=US`) وليس بشهادة إصدار (release keystore). مقبول للاختبار الداخلي، وغير مقبول للتوزيع النهائي.

---

## ١) معايير القبول (PROJECT.md §13)

| # | المعيار | الحالة | الدليل | المتبقي |
|---|---------|--------|--------|---------|
| 1 | التطبيق يفتح على شاشة دخول بـ PIN 2026 | **BLOCKED** (كود جاهز، لم يُشغَّل) | `app/assets/js/app.js` (bindLogin/submitPin/checkPin)، الافتراضي `pin === '2026'` عند أول تشغيل؛ `adb devices` فارغ | توصيل SM-T505N عبر Wireless debugging وتشغيل التطبيق والتأكد من فتح الشاشة والدخول بـ 2026 |
| 2 | 46 طريقًا و778 استلامًا تظهر وتُحسب بأرقام HTML (±0.1%) | **PASS (بيانات)** / **BLOCKED (عرض على الجهاز)** | `data.js` يحتوي `roads` = 46 مفتاحًا و`secs` = 778 سجلًا؛ `check_assets.py`: «data.js contains 778 sections» و«sections.csv contains 778 data rows» — PASS؛ `verify_apk.sh` ✅ كل الأصول موجودة | مطابقة الأرقام المعروضة على شاشة الجهاز مع HTML الأصلي (±0.1%) بعد التثبيت |
| 3 | إضافة قطاع منفذ تُحدّث النسب والخريطة والمتبقي وKMZ فورًا | **BLOCKED** (كود جاهز) | `app.js`: `saveSectionForm` → `commit()` → `saveState()` + `refreshCache()` + `scheduleSync()` (تأخير 400ms) + `render()`؛ المزامنة التلقائية عبر `syncNow(true)` | اختبار حي على الجهاز: إضافة قطاع والتأكد من تحديث النسب/الخريطة/KMZ |
| 4 | اختبار تربة جديد يُحفظ ويظهر مرتبطًا بالطريق/الاستيشن | **BLOCKED** (كود جاهز) | `app.js`: نموذج `draft.*` بحقل الطريق والاستيشن والطبقة، `saveTest` ضمن `GUEST_BLOCKED`، والحفظ عبر `commit()` | اختبار حي على الجهاز: حفظ اختبار والتحقق من ظهوره على شاشة الطريق والخريطة |
| 5 | اختبار تربة واعي بالطبقة (Layer-aware) مع معايير لكل طبقة | **PASS (كود)** — لم يُختبر على الجهاز | `core.js`: CBR: فرمة ≥10 / زلطية أولى ≥30 / زلطية ثانية ≥80؛ الدمك: ≥95/98/100 حسب الطبقة؛ حقل `layer` في سجل الاختبار و`normalizeState` يتحقق منه؛ المعيار يظهر في `testSpecText` | مراجعة بصرية على الجهاز أن البطاقة تعرض المعيار المستخدم |
| 6 | تصدير KMZ يفتح في Google Earth ويحتوي القطاعات والاختبارات | **BLOCKED** | تصدير موجود (`buildKml`/`exportKmz`)؛ عيّنة مولّدة: `build/test_kmz/Minya_Roads.kmz` (~76 KB) و`build/test_export.kml`؛ لم يُفتح فعليًا في Google Earth | فتح الملف في Google Earth والتأكد من المجلدات (قطاعات/اختبارات/متبقي) |
| 7 | استيراد KMZ يعيد القطاعات إلى التطبيق | **BLOCKED** (كود جاهز) | `app.js`: `importKmz` + `handleKmzText` مع merge/replace؛ عينات في `build/fixtures/` (import_sample.kmz, invalid.kml…)؛ `NativeBridge.importKmz` عبر SAF | اختبار استيراد فعلي على الجهاز (دمج ثم استبدال) |
| 8 | زر «ربط KMZ» + مزامنة تلقائية تكتب التعديلات في الملف المختار | **BLOCKED** (كود جاهز) | `NativeBridge.linkKmz/syncNow/unlinkKmz` مع `takePersistableUriPermission` (قراءة+كتابة)، و`WebApp` SAF `ACTION_CREATE_DOCUMENT/OPEN_DOCUMENT`؛ `scheduleSync` يكتب خلال 400ms من أي تعديل | اختبار حي: ربط ملف عبر SAF، تعديل قطاع، التأكد من تحديث الملف على القرص |
| 9 | فتح 3 PDFs من داخل التطبيق | **BLOCKED** (الأصول موجودة، لم تُفتح) | `assets/sources/main.pdf` (122,773 B)، `center.pdf` (116,920 B)، `basins.pdf` (116,074 B) — كلها موجودة في APK (verify_apk ✅ وcheck_assets ✅)؛ `PdfActivity` (PdfRenderer) + `openPdf` في الجسر + `data.js` يعرّف الملفات الثلاثة | فتح كل PDF على الجهاز والتأكد من ظهور صفحات عربية RTL سليمة |
| 10 | APK موقّع ومثبّت على SM-T505N | **BLOCKED** (موقّع فقط — غير مثبّت) | `apksigner verify --print-certs` نجح: الشهادة `CN=Android Debug` (debug، ليست release)؛ `adb devices` → قائمة فارغة؛ الجهاز غير متصل | توصيل SM-T505N (Wireless debugging)، `adb install`، تشغيل التطبيق، وإعادة التوقيع بشهادة release قبل التوزيع |

## ٢) بنود أمنية إلزامية قبل الإصدار (PROJECT.md §16)

| # | البند | الحالة | الدليل | المتبقي |
|---|-------|--------|--------|---------|
| أ | منع تخزين PIN كنص صريح | **PASS** (مع ملاحظة) | الأصلي: `Crypto.java` PBKDF2 بـ 120,000 تكرار + ملح عشوائي + مقارنة ثابتة الزمن، صيغة `pbkdf2$sha256$120000$…`؛ `Prefs.java`/`NativeBridge.java` يستخدمان نفس الشيء؛ الويب: `SHA-256(salt + ':' + pin)` وملح عشوائي، ولا يوجد `localStorage["minya.pin"]` (يُحذف عند `loadState`)؛ `check_assets.py`: «no private keys or high-confidence plaintext credentials found»؛ لا يوجد `settings.pin` في `normalizeState` | ملاحظة: الويب يستخدم SHA-256 بسيطًا (مسموح في §16 كبديل) وليس PBKDF2؛ وشهادة التوقيع debug. يُفضّل PBKDF2 عبر Web Crypto لاحقًا وتوقيع release |
| ب | إيقاف النسخ الاحتياطي السحابي (`allowBackup=false` + `fullBackupContent=false`) | **PASS** | `app/AndroidManifest.xml` سطر 35–36: `android:allowBackup="false"` و`android:fullBackupContent="false"` | لا شيء (ملاحظة: `docs/PRIVACY_OFFLINE.md` ما زال يقول إن النسخ مفعّل — الوثيقة قديمة وتحتاج تحديثًا، لكن البيان الفعلي صحيح) |
| ج | تنقية النسخة الاحتياطية من الأسرار | **PASS** (بفعالية) | حالة التطبيق لا تحتوي PIN أصلًا (`normalizeState` يعيد بناء `settings` من حقول معروفة فقط)؛ `Prefs.java` يحفظ `state.json` عبر `JsonSanitizer` الذي يحذف مفاتيح `pin`/`pinHash`/…؛ `check_assets.py` لم يجد أسرارًا في APK | `exportBackup()` في `app.js` لا يُنقّي صراحةً بل يعتمد على خلوّ `state` من الأسرار — يعمل اليوم، لكن يُستحسن إضافة تنقية صريحة دفاعًا في العمق |
| د | وضع الضيف للعرض فقط (تعطيل الإضافة/التعديل/الحذف/المزامنة) | **PASS** (مراجعة كود) | `app.js`: قائمة `GUEST_BLOCKED` (23 إجراءً: newSection/saveSection/editSection/deleteSection/saveTest/deleteTest/linkKmz/importKmz/syncNow/importBackup/changePin/savePin…) تُغلَّف برسالة «وضع الضيف للعرض فقط»؛ `setting.userName` محجوب أيضًا؛ جلسة الضيف لا تُحفظ | (اختياري) إجراءات التصدير (`exportKmz`/`exportBackup`) متاحة للضيف — قراءة فقط فلا خطر، لكن يمكن حجبها لو رُغب |
| هـ | تضييق صلاحيات التخزين القديمة | **PASS** | المانيفست: `READ/WRITE_EXTERNAL_STORAGE` بـ `maxSdkVersion="28"` فقط؛ لا توجد صلاحية `INTERNET` إطلاقًا؛ الاعتماد على SAF/MediaStore لما بعد API 28 | لا شيء |
| و | توضيح أثر SAF السحابي (Google Drive يرفع KMZ لمزود المستخدم) | **FAIL** | لا يوجد أي تنبيه بهذا المعنى في شاشة ربط KMZ (`renderMore` في `app.js` — «احفظ ملف KMZ عبر زر «ربط KMZ»…» بدون أي ذكر لمزود سحابي)، ولا في `PRIVACY_OFFLINE.md` كتعليمات داخل التطبيق | إضافة سطر تنبيه في بطاقة «ربط ملف KMZ» (وأفضّل أيضًا سطرًا في حوار الربط): اختيار Google Drive يرفع الملف خارج التطبيق لمزود يختاره المستخدم |
| ز | فحص `SourceProvider` (لا Path Traversal، قراءة فقط، أصول/كاش فقط، URI مؤقت) | **PASS** | `SourceProvider.java`: `normalizeAssetName` يرفض `..` و`/` والطول >256 ويقتطع `#`/`?`؛ النطاقان `sources` (assets) و`cache` فقط مع تحقق canonical path داخل `cacheDir/provider`؛ `openFile` بوضع `"r"` فقط؛ `exported="false"` + `grantUriPermissions="true"`، والمنح مؤقت عبر `FLAG_GRANT_READ_URI_PERMISSION` عند المشاركة (`PdfActivity:478`، `WebApp:726/918`) | مراجعة نهائية على جهاز فعلي (محاولة فتح URI خارج النطاق يجب أن تفشل) |

## ٣) فحص APK الآلي (مخرجات الأدوات كما هي)

### `tools/verify_apk.sh build/MinyaRoads.apk` — exit 0
- `[1]` APK موجود — 1.7M؛ الحجم منطقي ✅
- `[2]` التوقيع محقق ✅ — الشهادة: `CN=Android Debug, O=Android, C=US`، SHA-256: `c7428c98…ac8d2b77da` (**debug — ليست شهادة release**)
- `[3]` المحتويات: `classes.dex`, `resources.arsc`, `AndroidManifest.xml`, `assets/index.html`, `css/app.css`, `js/app.js`, `js/core.js`, `js/data.js`, `sources/main.pdf`, `sources/center.pdf`, `sources/basins.pdf`, `sources/sections.csv`, `sources/all_roads.kml` (3,551,402 B), `sources/build_kmz.py`, `kmz_icons/st_major.png` — كلها ✅
- `[4]` badging: `com.minya.roads` v1.0.0 / versionCode 1 / minSdk 24 / targetSdk 31 / compileSdk 31؛ الصلاحيات: LOCATION (fine/coarse) + VIBRATE + READ/WRITE_EXTERNAL_STORAGE (maxSdk 28) — **لا توجد INTERNET** ✅
- `[5]` ZIP سليم ✅

### `tools/check_assets.py` — 45 PASS / 1 FAIL
- كل الأصول المطلوبة موجودة وبأحجام منطقية؛ كل PNG بتوقيع صحيح (بما فيها الأيقونات و`logo_mark.png`)؛ `data.js` = 778 سجلًا؛ `sections.csv` = 778 صفًا؛ مراجع `index.html` المحلية كلها تُحل داخل APK؛ لا مفاتيح/أسرار؛ لا ملفات keystore.
- **FAIL الوحيد:** `index.html link reference is not inside the APK: data:image/svg+xml,…` — **إنذار كاذب**: المرجع أيقونة favicon بصيغة `data:` URI مضمّنة وليست ملفًا خارجيًا؛ لا يؤثر على عمل التطبيق. (الأداة لا تستثني `data:` URIs.)

## ٤) ملاحظات إضافية

- **التوقيع:** يجب إعادة البناء بشهادة release قبل التوزيع؛ `docs/APK_QA_CHECKLIST.md` يشترط ذلك صراحةً (PRE-02).
- **`build/test_export.kml` و`build/test_kmz/`** موجودان لكن لم يُتحقق من فتح الناتج في Google Earth فعليًا.
- **وثائق قديمة:** `docs/PRIVACY_OFFLINE.md` يذكر أن `allowBackup` مفعّل وأن PIN نص صريح — كلاهما لم يعد صحيحًا في الكود الحالي؛ و`PROJECT.md` §16 ما زال يعرض البنود كـ`[ ]` غير منجزة رغم تنفيذ معظمها في الكود.
- **3 طرق بلا هندسة** (`MR8 LINK 1`, `SR2 LINK 1`, `SR2 LINK 2`) و18 سجلًا بلا هندسة — معروفة وموثقة، تُعرض تحذيرًا ولا تُسقط من الجداول.
- **لا يوجد اتصال جهاز إطلاقًا** أثناء هذا الفحص — كل صفوف «BLOCKED» تحتاج جلسة على SM-T505N (أو محاكي) لإغلاقها.

## الخلاصة

الحزمة مكتملة من ناحية المحتوى والبيانات (46 طريقًا / 778 سجلًا / 3 PDFs / KMZ / أصول كاملة) والتوقيع سليم تقنيًا والفحوص الآلية خضراء (مع إنذار كاذب واحد في `check_assets.py`). البنود الأمنية منفذة في الكود باستثناء **تنبيه أثر SAF السحابي (غير منفذ)**، والتوقيع بشهادة **debug** وليس release. أما التشغيل الفعلي على **SM-T505N** — الدخول بـ PIN، الإضافة، KMZ حيًا، فتح PDFs، وGoogle Earth — فكله **BLOCKED** لأن `adb devices` تُرجع فارغة. **لا يُنصح بالتوزيع قبل: (1) توصيل الجهاز وإتمام اختبارات التشغيل، (2) توقيع release، (3) إضافة تنبيه SAF/Google Drive، (4) تحديث الوثائق المتناقضة.**
