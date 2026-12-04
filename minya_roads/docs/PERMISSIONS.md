# الصلاحيات والقدرات — مدقات غرب غرب المنيا (com.minya.roads)

**التاريخ:** 2026-12-04
**النطاق:** `app/AndroidManifest.xml` + الكود الأصلي (`WebApp.java`, `NativeBridge.java`, `MainActivity.java`, `PdfActivity.java`, `SourceProvider.java`) + واجهة الويب (`assets/js/app.js`).
**ملاحظة مهمة:** التطبيق فيه **نفاذتان متوازيتان للجسر الأصلي داخل الجافاسكربت**:
- `WebApp.AndroidBridge` (الكلاس الداخلي داخل `WebApp.java`) — **هي اللي شغالة فعليًا**، لأن `MainActivity` بيستخدم `WebApp` وبيعمل `addJavascriptInterface(bridge, "Android")` (`WebApp.java:175`, `MainActivity.java:42-44`).
- `NativeBridge.java` (ملف مستقل) — كود موازٍ قديم/بديل، **لا يُستدعى من أي مكان في الكود** (`MainActivity` لا ينشئه ولا يوجد `new NativeBridge` في أي مكان). أي سلوك مذكور من هذا الملف موضّح كـ«كود ميت/غير موصول».

---

## ١) الصلاحيات المُعلنة في الـ Manifest

### الجدول الرئيسي

| الصلاحية | الموقع | ليه محتاجينها | وقت الطلب | لو اترفضت / مش موجودة | آمنة لتطبيق أوفلاين؟ | الحالة |
|---|---|---|---|---|---|---|
| `ACCESS_FINE_LOCATION` | `AndroidManifest.xml:9` | المفترض أنها لزر «موقعي» على الخريطة (`app.js` — معالج `mapGps`، يستدعي `navigator.geolocation.getCurrentPosition` بـ `enableHighAccuracy: true`) | وقت التشغيل (dangerous) — لكن **لا يتم طلبها فعليًا من المستخدم في أي مكان في الكود** | لا يظهر أي موقع على الخريطة؛ لازم تظهر رسالة «تعذر الوصول إلى الموقع» | نعم (دقة عالية، لمرة واحدة، بدون خلفية) | ⚠️ **ميتة عمليًا — شوف الملاحظات** |
| `ACCESS_COARSE_LOCATION` | `AndroidManifest.xml:10` | نفس الغرض (دقة تقريبية) | وقت التشغيل (dangerous) — **ولا يتم طلبها أيضًا** | نفس الشيء | نعم | ⚠️ زائدة — الـ FINE بتغطيها، ولا تُستخدم منفصلة في الكود |
| `VIBRATE` | `AndroidManifest.xml:11` | اهتزاز قصير (12–1000ms) كـ haptic feedback عند التفاعل مع الواجهة (`WebApp.java:542` و`NativeBridge.java:178`، يستدعيها `app.js` عبر `bridge('vibrate', …)` مع fallback لـ `navigator.vibrate`) | وقت التثبيت (normal — لا يُطلب من المستخدم) | الاهتزاز لا يحدث؛ الكود يلتقط أي استثناء ويعمل `catch` صامت — لا يتوقف شيء | نعم — لا تمس الخصوصية إطلاقًا | ✅ سليمة وضرورية |
| `READ_EXTERNAL_STORAGE` (`maxSdkVersion="28"`) | `AndroidManifest.xml:12-14` | الهدف التاريخي: قراءة ملفات من التخزين العام على أندرويد ≤ 9 | وقت التثبيت على API ≤ 28 فقط (على API 29+ لا تُثبَّت أصلًا) | على ≤28: الكود لا يطلبها أصلًا، وأي مسار قراءة بيستخدم SAF/`getExternalFilesDir` | نعم لكنها غير مستخدمة | 🚩 **غير مستخدمة في الكود — مرشحة للحذف** |
| `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`) | `AndroidManifest.xml:15-17` | الهدف التاريخي: الكتابة في مجلد Downloads العام على API ≤ 28 | وقت التثبيت على API ≤ 28 فقط | المسار الفعلي للكتابة: على API 29+ عبر **MediaStore** (`WebApp.java`‏ `saveToDownloads29`) بدون أي صلاحية؛ وعلى API ≤ 28 عبر `getExternalFilesDir` (مجلد خاص بالتطبيق، لا يحتاج صلاحية). الكود الوحيد الذي يفحصها هو `NativeBridge.java:1027` (`checkSelfPermission`) **بدون أي `requestPermissions` في المشروع كله** → ترجع DENIED دائمًا ويسقط على المسار الخاص بالتطبيق | نعم لكنها بلا أثر | 🚩 **غير مستخدمة فعليًا — مرشحة للحذف** |

**لا توجد أي صلاحية أخرى** — لا `INTERNET`، لا `CAMERA`، لا `RECORD_AUDIO`، لا `READ_CONTACTS`، لا `POST_NOTIFICATIONS`، لا `ACCESS_BACKGROUND_LOCATION`، لا `FOREGROUND_SERVICE`.

### ملاحظات على مجموعة الصلاحيات

**أ. الموقع — الصلاحية معلنة لكنها معطلة فعليًا (أعلى أولوية):**
- لا يوجد في كامل الكود أي استدعاء لـ `requestPermissions` / `ActivityCompat.requestPermissions` / `onRequestPermissionsResult`.
- `WebApp.java`‏ يضبط `webView.getSettings().setGeolocationEnabled(true)` (السطر 133) لكن `WebChromeClient` المُنشأة (`WebApp.java:166-172`) **لا تُعيد تعريف `onGeolocationPermissionsShowPrompt`** — والسلوك الافتراضي في `WebChromeClient` لا يمنح الصلاحية للصفحة أبدًا، حتى لو كانت صلاحية التطبيق نفسها ممنوحة.
- النتيجة: زر «موقعي» في الخريطة لن ينجح أبدًا على أي جهاز — الـ JS هيستلم error ويظهر «تعذر الوصول إلى الموقع» (`app.js` معالج `mapGps`).
- ما هو أسوأ: لا يمكن إصلاحها بمجرد إضافة `requestPermissions`؛ لازم كمان `onGeolocationPermissionsShowPrompt` يمنح الصلاحية للـ origin (`file:///android_asset/`) بعد التأكد من صلاحية النظام.
- المستند `docs/PRIVACY_OFFLINE.md` §5 يدّعي أن «الصلاحية تُطلب فقط عند الضغط على موقعي» — **هذا غير مطابق للكود**؛ لا يوجد أي طلب وقت تشغيل. و`docs/APK_QA_CHECKLIST.md` (MAP-10) يفترض أن النظام «يطلب الإذن مرة واحدة» — نفس المشكلة.
- الخلاصة: إما إصلاح المسار بالكامل (طلب runtime permission + `onGeolocationPermissionsShowPrompt` + إعادة فحص الرفض)، أو إزالة صلاحيتي الموقع و`setGeolocationEnabled(true)` وزر «موقعي». إبقاء الصلاحيتين معلنتين دون مسار طلب **يعطي انطباعًا خاطئًا في متجر Play وتدقيق الخصوصية** بأن التطبيق يجمع موقعًا وهو لا يفعل.
- ملاحظة: الـ manifest لا يعلن `<uses-feature android:name="android.hardware.location" android:required="false"/>`، والـ merged manifest (build/work/badging.txt) يُظهر implied feature `android.hardware.location` — يعني على أجهزة بدون GPS قد يُستبعد التطبيق من الظهور/التثبيت. لو أُزيلت صلاحيات الموقع تختفي هذه المشكلة تلقائيًا.

**ب. صلاحيات التخزين القديمة (`READ/WRITE_EXTERNAL_STORAGE` بـ `maxSdkVersion=28`):**
- مُقيّدة بـ API 24–28 فقط؛ على API 29+ لا تُثبَّت أصلًا.
- `READ_EXTERNAL_STORAGE`: **لا يظهر في أي سطر كود** — لا فحص ولا استخدام. (كل القراءة تتم عبر SAF أو assets أو ملفات التطبيق الخاصة.)
- `WRITE_EXTERNAL_STORAGE`: الفحص الوحيد في `NativeBridge.java:1024-1033` (كود غير موصول أصلًا)، ولا يوجد `requestPermissions` مقابله في أي مكان → المسار يسقط دائمًا على `getExternalFilesDir` (خاص بالتطبيق، بلا صلاحية). المسار الفعلي للتصدير (`WebApp.saveToDownloads`) يستخدم MediaStore على API 29+ ولا يحتاج أي صلاحية.
- كلاهما **غير ضروري**: حذفهما آمن تمامًا ولن يغيّر أي سلوك على أي إصدار. وحتى على API 24–28 التطبيق يعمل بدونهما عبر المجلد الخاص.

**ج. `VIBRATE`:** الصلاحية الوحيدة «الشغالة» بلا شروط. normal permission، تُمنح وقت التثبيت، ولا تحتاج أي طلب وقت تشغيل. تُستخدم لاهتزاز قصير اختياري، والتطبيق يعمل كاملًا بدونها (فشل الاهتزاز يُبتلع بصمت). آمنة 100% لأوفلاين.

---

## ٢) قدرات وواجهات بدون `<uses-permission>` (SAF / MediaStore / Provider / Intents)

هذه ليست صلاحيات manifest، لكنها «القدرات» الفعلية للتطبيق — كلها scoping على مستوى الملف/الـ URI وليست وصولًا عامًا للتخزين:

| القدرة | أين تُستخدم | نطاق الوصول | الرفض/الفشل |
|---|---|---|---|
| **Storage Access Framework — `ACTION_OPEN_DOCUMENT`** (استيراد KMZ/KML ونسخة احتياطية وربط ملف قائم) | `WebApp.java` (`startOpenDocument`), `NativeBridge.java` (`launchOpenDocument`) | ملفات يختارها المستخدم صراحةً فقط؛ القراءة/الكتابة تتم عبر `content://` URI | المستخدم يلغي → العملية تُلغى بهدوء (`resultCode != RESULT_OK`)، بدون خطأ |
| **SAF — `ACTION_CREATE_DOCUMENT`** (إنشاء/ربط ملف KMZ جديد) | `WebApp.java` (`startCreateDocument`), `NativeBridge.java` (`launchCreateDocument`) | الملف الذي ينشئه المستخدم فقط؛ الكتابة اللاحقة على نفس URI فقط | الإلغاء → لا يُكتب شيء، `pendingKml` يُمسح |
| **Persistable URI permission** (`takePersistableUriPermission` + `FLAG_GRANT_READ/WRITE_URI_PERMISSION` + `FLAG_GRANT_PERSISTABLE_URI_PERMISSION`) | `WebApp.java:1090-1099`، `NativeBridge.java:643-653` | صلاحية دائمة على **الملف المحدد فقط** (وليس مجلدًا) — تسمح بالمزامنة التلقائية للـ KMZ المرتبط | بعض المزوّدين لا يدعمونها → `catch` ويكمل بدونها (`WebApp.java:1095-1098`) |
| إلغاء الربط (`releasePersistableUriPermission`) | `WebApp.java:724`, `NativeBridge.java:309` | تحرير نفس الـ URI | فشل صامت مع log |
| **MediaStore → `Downloads`** (تصدير KMZ/CSV/JSON/Backup) — API 29+ | `WebApp.java` `saveToDownloads29` (عبر `MediaStore.Downloads` مع `RELATIVE_PATH=Downloads/MinyaRoads`) | إنشاء ملف جديد فقط في Downloads؛ بلا صلاحية | فشل الإدراج → `IOException` → رسالة للمستخدم |
| **`getExternalFilesDir(DIRECTORY_DOWNLOADS)`** — بديل API ≤ 28 (أو fallback) | `WebApp.java`‏ `saveToDownloads`، `NativeBridge.writeToLegacyDownloads` | مجلد خاص بالتطبيق (`Android/data/com.minya.roads/...`) — بلا صلاحية، ويُمحى مع حذف التطبيق | فشل → `IOException` → رسالة خطأ |
| **`<queries>`** (VIEW pdf، SEND text/plain، SEND kmz) | `AndroidManifest.xml:19-32` | رؤية حزم قادرة على عرض PDF/المشاركة فقط (package visibility، وليس وصول بيانات) | لا يوجد وصول فعلي للبيانات أصلًا |
| **`SourceProvider`** (`content://com.minya.roads.files/`) | `AndroidManifest.xml:63-67` + `SourceProvider.java` | قراءة فقط (`openFile` بوضع `"r"` فقط)، `exported="false"`، `grantUriPermissions="true"`، ويرفض `..` وأي أسماء خارج `assets/sources/` و`cache/` | يقدّم ملفات PDF/المصادر للعارض وللمشاركة عبر grant مؤقت per-URI |
| **مشاركة عبر `Intent.ACTION_SEND` + `createChooser`** + `FLAG_GRANT_READ_URI_PERMISSION` (PDF) | `WebApp.java` (`shareText`), `PdfActivity.java:~478` | مشاركة نص أو ملف واحد مع تطبيق يختاره المستخدم؛ صلاحية قراءة مؤقتة على الـ URI فقط — لا كتابة | لا يوجد منح كتابة في أي intent |
| **`ACTION_VIEW` ضمني لفتح PDF** → `PdfActivity` داخلي (`exported="false"`) مع fallback لعارض خارجي | `AndroidManifest.xml:55-59`، مسار فتح PDF في `NativeBridge.openPdf`/`WebApp` | داخلي فقط؛ عند الفشل يظهر خطأ «عارض ملفات PDF غير متاح» |
| **الاهتزاز عبر `Vibrator` / `VibratorManager`** | `WebApp.java:542-577` | لا يحتاج صلاحية إضافية غير `VIBRATE` | يعمل أو يُتجاهل بصمت |

ملاحظة: لا توجد أي عمليات شبكة — لا `HttpURLConnection` ولا OkHttp ولا WebView عن بعد (`shouldOverrideUrlLoading` يحظر أي URL خارج `file:///android_asset/` — `WebApp.java:154-163`)، و`WebSettings` تحمّل `file:///android_asset/index.html` فقط (`WebApp.java:70`).

---

## ٣) صلاحيات/قدرات «غير ضرورية» أو مشبوهة — للعلم أو للحذف

| البند | لماذا مشبوه | التوصية |
|---|---|---|
| `READ_EXTERNAL_STORAGE` (≤28) | صفر استخدام في الكود | احذفها من الـ manifest |
| `WRITE_EXTERNAL_STORAGE` (≤28) | الفحص الوحيد في كود ميت (`NativeBridge.java:1027`) ولا يوجد طلب runtime لها؛ المسار الفعلي (MediaStore / مجلد خاص) لا يحتاجها | احذفها — واحذف معها فحص `checkSelfPermission` في `NativeBridge.java` أو المسار كله |
| `ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION` | معلنتان ولا تُطلبان ولا تعملان؛ والـ WebChromeClient لا يمنح geolocation للـ WebView؛ تُنشئ implied `android.hardware.location` feature يستبعد أجهزة بلا GPS | إما تنفيذ المسار كاملًا (طلب + `onGeolocationPermissionsShowPrompt`) أو الحذف. والدمج: FINE وحده يكفي (COARSE زائدة) |
| `NativeBridge.java` (الملف كله) | تنفيذ موازٍ غير موصول بالـ Activity؛ يحوي على فحص صلاحية تخزين ومنطق SAF مكرر | احذفه أو وثّقه كبديل غير مستخدم — وجوده بيربك أي تدقيق صلاحيات لاحق |
| implied `android.hardware.location` | ناتج عن صلاحيات الموقع | يختفي بحذف الصلاحيات، أو أضف `<uses-feature android:name="android.hardware.location" android:required="false"/>` |
| `setWebContentsDebuggingEnabled(true)` (`WebApp.java:141`) | ليست صلاحية، لكنها تفتح WebView لأدوات التصحيح على الأجهزة حتى في release | اجعلها `BuildConfig.DEBUG` فقط — ملاحظة جانبية خارج نطاق الصلاحيات |

**لا توجد** صلاحيات خطرة غير مبررة من نوع SMS / Contacts / Camera / Mic / Calendar / Phone / Body sensors / Call log — القائمة نظيفة في هذه النقطة.

---

## ٤) ما تم تجنّبه عمدًا (تحققنا منه في الكود)

- **لا `INTERNET`** — غير معلنة في الـ manifest؛ لا يوجد أي كود شبكة؛ `usesCleartextTraffic="false"`؛ الويب يحمّل من `file:///android_asset/` فقط؛ الـ WebView يرفض أي تنقل خارجي (`shouldOverrideUrlLoading`).
- **لا `ACCESS_BACKGROUND_LOCATION`** ولا foreground service ولا geofencing — الموقع (لو فُعّل) قراءة واحدة لمرة واحدة (`getCurrentPosition`)، ولا يُحفظ في `state.json` ولا يُرسل.
- **لا تخزين عام خارج SAF/MediaStore** — لا `Environment.getExternalStorageDirectory()`، ولا `File` على مسارات عامة؛ التصدير كله عبر MediaStore (API 29+) أو مجلد خاص بالتطبيق أو SAF بطلب المستخدم.
- **لا `MANAGE_EXTERNAL_STORAGE`**، لا `READ_MEDIA_*` (API 33+) — غير معلنة وغير مطلوبة.
- **لا مشاركة كتابة (`FLAG_GRANT_WRITE_URI_PERMISSION`)** في أي Intent مشاركة — قراءة فقط ومؤقتة.
- **لا `POST_NOTIFICATIONS`** — لا إشعارات في التطبيق.
- **لا `QUERY_ALL_PACKAGES`** — الـ `<queries>` ضيّقة على ثلاثة أنواع MIME فقط.
- **لا `allowBackup`** — مضبوط على `false` مع `fullBackupContent="false"` (أفضل من وضع `PRIVACY_OFFLINE.md` المذكور قديمًا).
- **لا ملفات خارج نطاق التطبيق** إلا ما يختاره المستخدم صراحةً عبر SAF أو ما يُكتب في Downloads بأمر المستخدم (تصدير KMZ/CSV/JSON/Backup).
- **لا وصول للكاميرا/المايك/جهات الاتصال/الرسائل** — غير معلنة ولا مستخدمة.
- **الاهتزاز هو «الصلاحية الوحيدة الشغالة فعلًا»** ولا تمس بيانات المستخدم.

### أخطاء/تناقضات في المستندات الحالية (للعلم)
- `docs/PRIVACY_OFFLINE.md` §5: يدّعي أن صلاحية الموقع «تُطلب فقط عند الضغط على موقعي» — غير صحيح في الكود (لا طلب إطلاقًا).
- `docs/PRIVACY_OFFLINE.md` §6: يذكر أن `allowBackup="true"` — الـ manifest فعليًا `false`.
- `docs/APK_QA_CHECKLIST.md` (PRE-04) يصف صلاحيات التخزين القديمة كـ«موجودة عن قصد لـ API ≤ 28» — تقنيًا صحيح للتثبيت لكنها بلا أي مسار كود فعّال.
- `docs/APK_QA_CHECKLIST.md` (MAP-10) يفترض أن النظام سيطلب إذن الموقع مرة واحدة — لن يحدث مع الكود الحالي.

---

## ٥) ملخص تنفيذي

- الـ manifest يعلن **5 صلاحيات فقط**: موقع (fine+coarse) — معلنة لكنها **معطلة تمامًا في الكود** ولا يمكن منحها أبدًا لعدم وجود `requestPermissions` وعدم تعريف `onGeolocationPermissionsShowPrompt`؛ اهتزاز — تعمل بشكل سليم وآمن؛ تخزين legacy (READ/WRITE ≤ API 28) — **غير مستخدمة إطلاقًا** وقابلة للحذف بأمان.
- **لا توجد صلاحية `INTERNET`** ولا أي مسار شبكة؛ التطبيق أوفلاين فعليًا: الواجهة من الأصول المحلية، والبيانات (`state.json`, SharedPreferences, localStorage) كلها على الجهاز، وأي ملف يخرج فقط بأمر صريح من المستخدم عبر SAF أو MediaStore/Downloads أو مشاركة بنظام Android بصلاحية قراءة مؤقتة.
- كل وصول للملفات الخارجية عبر **SAF مع persistable URI permission** على الملف المحدد فقط — لا وصول عام للتخزين.
- `SourceProvider`: قراءة فقط، غير مُصدَّر، يرفض path traversal، ويمنح قراءة مؤقتة لكل URI على حدة.
- أكثر ما يحتاج قرارًا: **صلاحيتا الموقع** (إما تنفيذ المسار كاملًا أو حذفهما، مع حذف `setGeolocationEnabled(true)` وزر «موقعي» أو إصلاحه) و**صلاحيتا التخزين القديمتان** (احذفهما). وبعدها يبقى التطبيق بصلاحية واحدة فقط (`VIBRATE`) — نموذج خصوصية ممتاز لتطبيق أوفلاين.
- التطبيق **مناسب لتطبيق أوفلاين بالكامل** من ناحية الصلاحيات؛ لا شيء في القائمة الحالية ينقل بيانات خارج الجهاز. الخطر الوحيد هو **انطباع خاطئ** عن جمع موقع غير مفعّل، وتعارضه مع تدقيق متجر/خصوصية.
