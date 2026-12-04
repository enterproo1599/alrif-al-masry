# دليل بناء MinyaRoads.apk من الصفر على السيرفر

> دليل خطوة بخطوة بالعربي المصري لبناء `MinyaRoads.apk` على سيرفر ARM64 ده، من غير Gradle ومن غير إنترنت.
> كل الأوامر قابلة للنسخ واللصق. المسارات مكتوبة زي ما هي على السيرفر الحالي.

- **المشروع:** `/root/workspace/minya_roads`
- **الباكدج:** `com.minya.roads` — الإصدار `1.0.0` (versionCode 1)
- **minSdk 24 / targetSdk 31** — الجهاز المستهدف: Samsung SM-T505N (Android 12 / API 31 / ARM64)
- **النتيجة النهائية:** `build/MinyaRoads.apk` (موقّع وجاهز للتثبيت)
- **المرجع الحي:** `build.sh` في جذر المشروع (نفس المنطق موثّق هنا يدويًا)، والمرجع المعماري المشابه: `/root/workspace/touchguard/build.sh`

---

## 0) نظرة عامة على خط البناء

```
aapt (موارد + R.java)  →  ECJ (ترجمة Java 7)  →  dx 1.16 (dex)
→  zip classes.dex داخل الحزمة  →  zipalign  →  apksigner  →  verify
```

لا يوجد Gradle ولا Android Studio. كل الأدوات Debian ARM64 تحت `/tmp/tools` و `/tmp/android-31` و `/tmp/jre21`.

---

## 1) المتطلبات (Prerequisites)

### 1.1 المعالج والنظام

السيرفر **aarch64 (ARM64)** — دي نقطة أساسية: ثنائيات `aapt` و `zipalign` و `libdx` المبنية لـ ARM64 فقط هي اللي شغالة هنا، وعشان كده لازم `LD_LIBRARY_PATH` (شوف 1.4).

```bash
uname -m
# المتوقع:
aarch64
```

### 1.2 Android SDK (android.jar فقط)

مفيش SDK كامل — بس ملف `android.jar` بتاع API 31:

```bash
ls -la /tmp/android-31/android.jar
# المتوقع: ملف ~22 MB (22022041 بايت) — Android API 31 (Android 12)
```

### 1.3 الـ JDK/JRE — Java 21 ARM64

```bash
/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64/bin/java -version
# المتوقع: openjdk version "21.0.13.1" 2026-11-17
```

`keytool` (لإنشاء/فحص الـ keystore) موجود في نفس المسار:

```bash
/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64/bin/keytool -help >/dev/null && echo keytool-ok
```

> ملاحظة: Java 21 نفسه مش بيترجم الكود — الترجمة بـ ECJ (Eclipse Compiler for Java) بـ `-source 1.7 -target 1.7` لأن `dx 1.16` ميعرفش يقرأ class files أحدث من Java 7/8.

### 1.4 `LD_LIBRARY_PATH` — إلزامي

ثنائيات Debian ARM64 بتاعة aapt/zipalign محتاجة مكتباتها من `/tmp/tools/usr/lib/...`. **من غير المتغير ده كل أمر aapt/zipalign هيفشل بـ `error while loading shared libraries: libaapt.so.0`.**

```bash
export LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"
```

اللي جوّاه:

| المسار | فيه إيه |
|---|---|
| `/tmp/tools/usr/lib/aarch64-linux-gnu/android` | `libaapt.so.0`, `libaapt2.so.0`, `libandroidfw.so.0`, `libbase.so.0`, … |
| `/tmp/tools/usr/lib/aarch64-linux-gnu` | مكتبات Debian ARM64 عامة |
| `/tmp/tools/usr/lib` | مكتبات إضافية |

`build.sh` بيصدّر المتغير ده بنفسه قبل أي استدعاء — بس لو بتشغّل الأوامر يدويًا لازم تصدّره بنفسك في كل جلسة shell.

### 1.5 جدول الأدوات والمسارات الكاملة

| الأداة | المسار | الدور |
|---|---|---|
| `aapt` | `/tmp/tools/usr/bin/aapt` → `../lib/android-sdk/build-tools/debian/aapt` | تجميع الموارد + توليد `R.java` + badging |
| `zipalign` | `/tmp/tools/usr/bin/zipalign` → نفس مجلد build-tools | محاذاة 4 بايت قبل التوقيع |
| `dx` 1.16 | `/tmp/tools/usr/lib/android-sdk/build-tools/debian/lib/dx.jar` → `com.android.dx.jar` → `com.android.dx-10.0.0.jar` | تحويل `.class` → `classes.dex` |
| `ECJ` 3.16.0 | `/tmp/tools/usr/share/java/eclipse-ecj-3.16.0.jar` | ترجمة Java بـ `-source 1.7 -target 1.7` |
| `apksigner` 31.0.2 | `/tmp/tools/usr/share/java/apksigner-31.0.2.jar` | التوقيع + التحقق |
| `apksig` 0.9 | `/tmp/tools/usr/share/java/apksig-0.9.jar` | مكتبة التوقيع اللي apksigner بيعتمد عليها (لازم تكون في نفس الـ classpath) |
| `android.jar` | `/tmp/android-31/android.jar` | bootclasspath للترجمة (API 31) |
| `zip` | `/usr/bin/zip` | حقن `classes.dex` في الحزمة |
| `keytool` | `/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64/bin/keytool` | إدارة الـ keystore |

كل المسارات دي قابلة للتجاوز عبر متغيرات البيئة (`SDK_JAR`, `JAVA_HOME`, `ECJ_JAR`, `DX_JAR`, `AAPT`, `ZIPALIGN`, `APKSIGNER_JAR`, `APKSIG_JAR`, `KEYSTORE`, `KS_PASS`, `KEY_PASS`, `KS_ALIAS`) — القيم الافتراضية هي اللي فوق.

### 1.6 فحص سريع للعدة كلها (pre-flight)

```bash
cd /root/workspace/minya_roads
./tools/check_toolchain.sh
```

المتوقع في الآخر:

```
  dx version         1.16
  ecj version        3.16.0
  aapt version       Android Asset Packaging Tool, v0.2-debian
  java version       openjdk version "21.0.13.1" 2026-11-17

toolchain OK  - 11 component(s) found, 0 missing
```

ولو عايز فحص بدون أي بناء: `./build.sh --check` — نفس الفحص بس من غير ما يكتب أي ملف.

---

## 2) التوقيع (Signing identity)

### 2.1 الـ keystore الحالي

```
الملف:   /root/workspace/minya_roads/debug.keystore   (2666 بايت، PKCS12)
Alias:   androiddebugkey
pass:    android        (storepass و keypass)
RSA 2048 بت، صلاحية 10000 يوم
Owner:   CN=Android Debug,O=Android,C=US
SHA-256: C7:42:8C:98:1E:17:A1:9B:27:D8:B2:A5:E1:66:5D:B3:29:B3:82:5C:B6:CF:29:F2:1B:47:AF:AC:8D:2B:77:DA
```

للفحص بنفسك:

```bash
/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64/bin/keytool \
  -list -keystore /root/workspace/minya_roads/debug.keystore -storepass android
```

### 2.2 قواعد مهمة

- **لا تُنشئ keystore جديد في كل build.** أندرويد بيرفض تحديث تطبيق موقّع بمفتاح مختلف (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`). السكربت بيستخدم الموجود وبيعمل واحد جديد **بس لو مش موجود**.
- `debug.keystore` موجود في جذر المشروع ومُعاد استخدامه — ده مقصود عشان `adb install -r` يفضل شغال بين الإصدارات.
- ده مفتاح **debug** للتجربة على التابلت، مش مفتاح إصدار للإنتاج. لو احتجت release حقيقي: أنشئ keystore منفصل برّه الريبو ومرّره عبر `KEYSTORE=/path/to/release.keystore KS_PASS=... KEY_PASS=... ./build.sh`، وما تحطش كلمات السر في أي ملف.
- لو اتمسح `debug.keystore` بالغلط: السكربت هيعمل واحد جديد تلقائيًا، لكن التثبيت فوق النسخة القديمة على التابلت هيرفض — الحل `adb uninstall com.minya.roads` (يمسح بيانات التطبيق!) ثم تثبيت من جديد.

---

## 3) البناء — الطريقة السريعة (الموصى بها)

```bash
cd /root/workspace/minya_roads
./build.sh
```

السكربت **idempotent**: بيمسح بس الملفات اللي هو بيولّدها (`build/work`) وبيسيب أي حاجة تانية في `build/` (fixtures, logos, `adb_target`, …) زي ما هي.

المتوقع في الآخر:

```
BUILD OK
  unsigned : build/app-unsigned.apk (1.7M)
  signed   : build/MinyaRoads.apk (1.7M)
  install  : adb install -r build/MinyaRoads.apk
  verify   : ./tools/verify_apk.sh build/MinyaRoads.apk
```

---

## 4) البناء — الأوامر خطوة خطوة (يدويًا، بنفس ترتيب build.sh)

لو حابب تفهم أو تـdebug كل مرحلة. شغّلها من جذر المشروع:

```bash
cd /root/workspace/minya_roads
ROOT=$PWD

# 0) المتغيرات + LD_LIBRARY_PATH (إلزامي لكل أمر aapt/zipalign/dx)
export LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"
SDK_JAR=/tmp/android-31/android.jar
JAVA_HOME=/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64
JAVA="$JAVA_HOME/bin/java"
KEYTOOL="$JAVA_HOME/bin/keytool"
ECJ_JAR=/tmp/tools/usr/share/java/eclipse-ecj-3.16.0.jar
DX_JAR=/tmp/tools/usr/lib/android-sdk/build-tools/debian/lib/dx.jar
AAPT=/tmp/tools/usr/bin/aapt
ZIPALIGN=/tmp/tools/usr/bin/zipalign
APKSIGNER_JAR=/tmp/tools/usr/share/java/apksigner-31.0.2.jar
APKSIG_JAR=/tmp/tools/usr/share/java/apksig-0.9.jar
APP="$ROOT/app"
PKG=com.minya.roads
```

### الخطوة 1 — تنظيف وسائط البناء القديمة فقط

```bash
rm -rf "$ROOT/build/work"
mkdir -p "$ROOT/build/work/gen" "$ROOT/build/work/classes" "$ROOT/build/work/dex" "$ROOT/build"
```

### الخطوة 2 — aapt: توليد R.java ثم تجميع الموارد والأصول

```bash
# (أ) توليد R.java فقط (-m -J)
"$AAPT" package -f -m -J "$ROOT/build/work/gen" \
    -M "$APP/AndroidManifest.xml" -S "$APP/res" -I "$SDK_JAR"
# المتوقع: مفيش output، والملف ده يبقى موجود:
ls "$ROOT/build/work/gen/com/minya/roads/R.java"

# (ب) تجميع الموارد + assets في APK أساسي
"$AAPT" package -f \
    -M "$APP/AndroidManifest.xml" -S "$APP/res" -A "$APP/assets" \
    -I "$SDK_JAR" \
    -F "$ROOT/build/work/base.apk"
# المتوقع: مفيش output، و build/work/base.apk يتكوّن
```

> `-A "$APP/assets"` **إلزامي** — من غيره الويب-فيو هيفتح على شاشة فاضية لأن `assets/index.html` وباقي ملفات الويب مش هتتضمن.

### الخطوة 3 — ECJ: ترجمة Java بمستوى 1.7

```bash
"$JAVA" -cp "$ECJ_JAR" org.eclipse.jdt.internal.compiler.batch.Main \
    -encoding UTF-8 \
    -source 1.7 -target 1.7 \
    -bootclasspath "$SDK_JAR" \
    -d "$ROOT/build/work/classes" \
    "$ROOT/build/work/gen/com/minya/roads/R.java" \
    $(find "$APP/src" -name '*.java' | sort)
# المتوقع: مفيش errors. عدد الـ class files:
find "$ROOT/build/work/classes" -name '*.class' | wc -l
# (المصدر: 7 ملفات Java — MainActivity, WebApp, NativeBridge, Crypto, Prefs, SourceProvider, PdfActivity)
```

### الخطوة 4 — dx: تحويل إلى Dalvik bytecode

```bash
"$JAVA" -cp "$DX_JAR" com.android.dx.command.Main \
    --dex --min-sdk-version 24 \
    --output="$ROOT/build/work/dex/classes.dex" "$ROOT/build/work/classes/"
ls -la "$ROOT/build/work/dex/classes.dex"
# آخر build: 104088 بايت (~102 KB)
```

### الخطوة 5 — حقن classes.dex + zipalign

```bash
# تطبيع الطابع الزمني عشان البناء المتكرر يدي نفس البايتات
touch -t 198001010000 "$ROOT/build/work/dex/classes.dex"
( cd "$ROOT/build/work/dex" && zip -q -X "$ROOT/build/work/base.apk" classes.dex )
unzip -l "$ROOT/build/work/base.apk" | grep classes.dex   # لازم تطلع سطر classes.dex

"$ZIPALIGN" -f 4 "$ROOT/build/work/base.apk" "$ROOT/build/app-unsigned.apk"
ls -la "$ROOT/build/app-unsigned.apk"
# آخر build: 1738582 بايت (~1.7 MB)
```

### الخطوة 6 — التوقيع بـ debug.keystore

```bash
# لو الـ keystore مش موجود (أول مرة فقط):
[ -f "$ROOT/debug.keystore" ] || "$KEYTOOL" -genkeypair -noprompt \
    -keystore "$ROOT/debug.keystore" \
    -storepass android -alias androiddebugkey -keypass android \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US"

# التوقيع (v4 signing مقفول عشان التوافق)
rm -f "$ROOT/build/MinyaRoads.apk" "$ROOT/build/MinyaRoads.apk.idsig"
"$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" com.android.apksigner.ApkSignerTool sign \
    --ks "$ROOT/debug.keystore" \
    --ks-key-alias androiddebugkey \
    --ks-pass pass:android --key-pass pass:android \
    --v4-signing-enabled false \
    --out "$ROOT/build/MinyaRoads.apk" \
    "$ROOT/build/app-unsigned.apk"
rm -f "$ROOT/build/MinyaRoads.apk.idsig"
```

### الخطوة 7 — التحقق

```bash
# توقيع + الشهادة
"$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" com.android.apksigner.ApkSignerTool verify \
    --verbose --print-certs "$ROOT/build/MinyaRoads.apk"

# محاذاة 4 بايت
"$ZIPALIGN" -c -v 4 "$ROOT/build/MinyaRoads.apk"

# badging: الباكدج والإصدار minSdk/targetSdk
"$AAPT" dump badging "$ROOT/build/MinyaRoads.apk" | head -6
# المتوقع: package: name='com.minya.roads' versionCode='1' versionName='1.0.0' ... sdkVersion:'24' targetSdkVersion:'31'

# سلامة الأرشيف
unzip -t "$ROOT/build/MinyaRoads.apk" > /dev/null && echo "ZIP OK"

# فحص شامل (توقيع + محتويات + badging + سلامة)
./tools/verify_apk.sh "$ROOT/build/MinyaRoads.apk"
```

---

## 5) مكان المخرجات والأحجام المتوقعة

| الملف | الوصف | الحجم (آخر build) |
|---|---|---|
| `build/work/base.apk` | موارد + assets + classes.dex قبل المحاذاة | مؤقت |
| `build/app-unsigned.apk` | بعد zipalign، **غير موقّع** | 1,738,582 بايت (~1.7 MB) |
| **`build/MinyaRoads.apk`** | **النهائي — موقّع ومتحقق — ده اللي يتثبّت** | **1,747,645 بايت (~1.7 MB)** |
| `build/work/` | وسائط (gen/classes/dex/logs) — يتمسح في كل build | — |

محتويات `MinyaRoads.apk` (37 ملفًا، ~5.6 MB غير مضغوطة):

```
AndroidManifest.xml   (4956 بايت)
resources.arsc        (2588 بايت)
classes.dex           (104088 بايت)
assets/index.html + css/js/fonts + sources/ (PDFs, sections.csv, all_roads.kml, build_kmz.py)
res/ (mipmap للأيقونات بكل الكثافات + colors/strings/styles)
META-INF/ (MANIFEST.MF + ANDROIDD.SF/.RSA — توقيع v1)
```

> الـ APK صغير لأن الـ HTML/JS/CSS والبيانات كلها جوّه `app/assets` (~5.7 MB قبل الضغط). لو كبر الحجم فجأة: اتأكد إن `uploads/` أو `build/test_export.kml` مش داخلين في الحزمة — `build.sh` ما بياخدش غير `app/`.

التثبيت على التابلت (مش جزء من البناء، بس للمرجع):

```bash
adb install -r build/MinyaRoads.apk
# أو: ./tools/adb_install.sh 192.168.1.15:37377   (العنوان الحالي في build/adb_target)
```

---

## 6) الأعطال الشائعة وحلولها

| العَرَض / رسالة الخطأ | السبب | الحل |
|---|---|---|
| `aapt: error while loading shared libraries: libaapt.so.0` | `LD_LIBRARY_PATH` مش متصدّر | `export LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"` ثم أعد المحاولة. `aapt version` لازم يطبع `Android Asset Packaging Tool, v0.2-debian` |
| `dx`: `unsupported class file version 61` (أو 55/52) | ECJ ترجم بـ Java أحدث من 7 | اتأكد من `-source 1.7 -target 1.7` و `-bootclasspath "$SDK_JAR"`، وامسح `build/work/classes` قبل إعادة الترجمة |
| `aapt did not generate .../R.java` | اسم الحزمة في الـ manifest مش `com.minya.roads` أو مسار `-J` غلط | افحص `package=` في `app/AndroidManifest.xml`؛ لازم `R.java` يتولّد في `gen/com/minya/roads/R.java` |
| `duplicate resource` / `Resource ... already defined` | ملفين بنفس الاسم في `res/values` أو أيقونة مكررة بين كثافتين | احذف/سمِّ المكرر، وامسح `build/work` وأعد البناء |
| `classes.dex missing from the package` | خطوة `zip` اتنفذت في مجلد غلط أو dx فشل بصمت | تأكد إن `build/work/dex/classes.dex` موجود وحجمه ~104 KB، وشغّل `( cd build/work/dex && zip -q -X ../../work/base.apk classes.dex )` يدويًا |
| `zipalign` verification فشلت | وقّعت قبل المحاذاة أو استخدمت APK قديم | الترتيب دايمًا: zip classes.dex ← zipalign ← sign. `./build.sh` بيعمل كده تلقائيًا |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` على التابلت | التطبيق المثبّت موقّع بمفتاح مختلف (مثلًا اتمسح debug.keystore واتعمل واحد جديد) | `adb uninstall com.minya.roads` ثم ثبّت من جديد (**بيمسح بيانات التطبيق**). الأفضل: حافظ على نفس `debug.keystore` دايمًا |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | versionCode أقل من المثبّت | `adb install -r -d` أو وحّد versionCode في الـ manifest |
| `INSTALL_FAILED_INSUFFICIENT_STORAGE` | التابلت مليان | فضّي مساحة على SM-T505N (`adb shell df -h /data`) |
| توقيع فاشل: `Failed to load signer` / keystore password | باسورد غلط أو alias مش موجود | الافتراضي: alias `androiddebugkey`, pass `android`. افحص بـ `keytool -list -keystore debug.keystore -storepass android` |
| apksigner: ملف `.idsig` اتساب | v4 signing اتولّد ملف إضافي | build.sh بيستخدم `--v4-signing-enabled false` وبيمسح `.idsig` — لو ظهر يدويًا احذفه |
| `verify_apk.sh` بيقول `[حجم صغير جدًا]` | APK مش متحزم الموارد | غالبًا `-A assets` ناقص في خطوة aapt، أو `app/assets` اتمسح |
| التطبيق بيفتح على شاشة بيضا | `assets/index.html` مش موجود في الـ APK | `unzip -l build/MinyaRoads.apk \| grep assets/index.html` — لو مش موجود، راجع خطوة `-A` |
| التطبيق بيكراش عند الفتح | مشكلة في الـ bridge أو R class | `adb logcat -d \| grep -E 'FATAL\|AndroidRuntime'` وراجع `NativeBridge.java` / إن `classes.dex` فيه `onNativeReady` و `onBack` (build.sh بيطبع warning لو مش لاقيهم) |
| `check_toolchain.sh` بيقول INCOMPLETE | أداة ناقصة من /tmp | الـ toolchain كله تحت `/tmp` — لو السيرفر اتعمله reset، لازم يترجع من الباك-أب/السناب شوت؛ مفيش تنزيل من الإنترنت |
| بطء/فشل عشوائي في aapt مع أسماء عربية | aapt حساس للأسماء غير ASCII | خلّي أسماء ملفات assets بـ ASCII (الموجود حاليًا كده) |

### أوامر تشخيص سريعة

```bash
# التوقيع والشهادة
/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64/bin/java \
  -cp /tmp/tools/usr/share/java/apksigner-31.0.2.jar:/tmp/tools/usr/share/java/apksig-0.9.jar \
  com.android.apksigner.ApkSignerTool verify --verbose --print-certs build/MinyaRoads.apk

# محتويات الـ APK كاملة
unzip -l build/MinyaRoads.apk

# فحص بايت-بايت للضغط والمحاذاة
/tmp/tools/usr/bin/zipalign -c -v 4 build/MinyaRoads.apk

# badging: الباكدج / الإصدار / minSdk / targetSdk / launchable-activity
LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib" \
  /tmp/tools/usr/bin/aapt dump badging build/MinyaRoads.apk | head -8
```

---

## 7) ملخص سريع

1. السيرفر ARM64، مفيش Gradle ولا إنترنت — كل الأدوات تحت `/tmp/tools` و `/tmp/android-31` و `/tmp/jre21`.
2. `export LD_LIBRARY_PATH=/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib` — من غيره aapt/zipalign مش هيشتغلوا.
3. الترجمة بـ ECJ بـ `-source 1.7 -target 1.7` عشان `dx 1.16` — ومتستخدمش `javac` الافتراضي للتوزيع النهائي.
4. الترتيب ثابت: موارد (aapt) ← ترجمة (ECJ) ← dex ← zip classes.dex ← zipalign ← sign ← verify.
5. البناء كله بأمر واحد: `cd /root/workspace/minya_roads && ./build.sh` (أو `--check` للفحص فقط).
6. الناتج: **`build/MinyaRoads.apk`** (~1.7 MB، موقّع بـ `debug.keystore` الموجود في جذر المشروع — alias `androiddebugkey`، pass `android`، SHA-256 `C7:42:…:DA`).
7. **لا تغيّر الـ keystore** بين البيدات — وإلا التابلت هيرفض التحديث وهيضطر للمستخدم يعمل uninstall ويفقد بياناته.
8. بعد البناء: `./tools/verify_apk.sh build/MinyaRoads.apk` لازم يطلع كله ✅، ثم `adb install -r build/MinyaRoads.apk`.
9. `build/work/` وسائط مؤقتة وبتتمسح كل build؛ باقي محتويات `build/` (fixtures, logs, adb_target) محفوظة.
10. لو في أي حاجة غريبة: `./tools/check_toolchain.sh` أول حاجة، وبعدين راجع جدول الأعطال في القسم 6.
