# دليل التثبيت الأوفلاين — MinyaRoads.apk

> **الهدف:** تثبيت `build/MinyaRoads.apk` على تابلت **Samsung SM-T505N** (Android 12 / API 31)
> عبر **Wireless ADB**، من غير إنترنت نهائيًا.
>
> **الحزمة:** `com.minya.roads` — **الإصدار:** `1.0.0` (versionCode 1)
> **نشاط التشغيل:** `com.minya.roads/.MainActivity`
> **حجم APK:** `1,747,645` بايت (~1.7 MB)
> **SHA-256:** `f551ab81e3da431cd8a18f57303e203c21b768b758a61b33421a015b843b4c17`

> ⚠️ **آخر عنوان محفوظ:** `10.167.137.114:46665` (في `build/adb_target`).
> العنوان ده **قديم** ولو `adb connect` عليه رجّع `unable to connect` أو `Connection refused`
> أو عمل timeout، **متعيدش المحاولة عليه** — منفذ الـ Wireless debugging بيتغيّر مع كل
> إعادة تشغيل للتابلت أو كل مرة تقفل/تفتح التصحيح اللاسلكي. هات العنوان الحالي من شاشة
> **Wireless debugging** على التابلت.

---

## 0) الخلاصة السريعة

```bash
cd /root/workspace/minya_roads

# 1) غيّر العنوان ده بالعنوان الحالي من التابلت
TARGET="192.168.1.15:37377"

# 2) أول مرة بس: اقترن (بورت الاقتران مختلف عن بورت الاتصال)
adb pair 192.168.1.15:37123 123456

# 3) اتصل
adb connect "$TARGET"
adb devices -l

# 4) ثبّت
adb -s "$TARGET" install -r build/MinyaRoads.apk

# 5) شغّل
adb -s "$TARGET" shell am start -W -n com.minya.roads/.MainActivity

# 6) اتأكد
adb -s "$TARGET" shell dumpsys package com.minya.roads | grep -E "versionCode|versionName"
```

لو ظهر `Success` في التثبيت و`Status: ok` في التشغيل — كل حاجة تمام.

---

## 1) المعلومات الأساسية

| البند | القيمة |
|---|---|
| الجهاز المرجعي | Samsung SM-T505N (Galaxy Tab A7 LTE) |
| نظام التشغيل | Android 12 — SDK 31 |
| الشاشة | 1200×2000 — كثافة 240 |
| الحد الأدنى | Android 7.0 (API 24) |
| الحزمة | `com.minya.roads` |
| النشاط | `com.minya.roads/.MainActivity` |
| APK | `/root/workspace/minya_roads/build/MinyaRoads.apk` |
| التوقيع | Debug keystore — APK Signature Scheme v2/v3 |
| الإنترنت | **غير مطلوب** — كل البيانات والمصادر داخل الـ APK |

> الواي فاي المستخدم في التصحيح اللاسلكي هو **شبكة محلية** فقط، مش إنترنت.
> التطبيق نفسه بعد التثبيت بيفضل شغال أوفلاين 100%.

---

## 2) قبل ما تبدأ — تشيك ليست

- [ ] التابلت والسيرفر على **نفس شبكة الواي فاي** (أو نفس الـ hotspot).
- [ ] مفيش **AP Isolation / Guest Network** على الراوتر (لو موجود، الأجهزة مش هتشوف بعض).
- [ ] الـ VPN مقفول على التابلت والسيرفر.
- [ ] شاشة التابلت **مفتوحة ومتأمّنش عليها** وقت التثبيت.
- [ ] `adb` متسطّب على السيرفر:

```bash
adb version
```

**المتوقع:**

```
Android Debug Bridge version 1.0.41
Version 34.0.4-debian
Installed as /usr/lib/android-sdk/platform-tools/adb
```

- [ ] ملف الـ APK موجود وسليم:

```bash
cd /root/workspace/minya_roads
ls -lh build/MinyaRoads.apk
sha256sum build/MinyaRoads.apk
```

**المتوقع:**

```
-rw------- 1 root root 1.7M ... build/MinyaRoads.apk
f551ab81e3da431cd8a18f57303e203c21b768b758a61b33421a015b843b4c17  build/MinyaRoads.apk
```

> لو الـ SHA-256 مختلف، الـ APK اتغيّر أو النقل باظ. أعد البناء بـ `./build.sh`
> أو انقل الملف تاني، ومتثبّتش نسخة مش متأكد منها.

---

## 3) تفعيل خيارات المطوّر (Developer options)

على التابلت:

1. افتح **الإعدادات (Settings)**.
2. انزل لآخر القائمة: **حول الجهاز (About tablet)**.
3. ادخل **معلومات البرنامج (Software information)**.
4. اضغط على **رقم الإصدار (Build number)** **7 مرات متتالية**.
5. لو طلب PIN أو نمط الشاشة، ادخله.
6. هتظهر رسالة: **«أنت الآن مطوّر» / "Developer mode has been turned on"**.
7. ارجع للشاشة الرئيسية للإعدادات → **خيارات المطوّر (Developer options)** → فعّل المفتاح.

> على Samsung، خيارات المطوّر غالبًا بتكون قبل آخر عنصر في الإعدادات مباشرة.
> لو مش ظاهرة، كرّر ضغط رقم الإصدار 7 مرات تاني.

اختياري بس مفيد: جوّه خيارات المطوّر فعّل **البقاء متيقظًا (Stay awake)** عشان الشاشة
متقفلش أثناء التثبيت.

---

## 4) تشغيل التصحيح اللاسلكي (Wireless debugging)

1. اتأكد إن التابلت متصل بالواي فاي.
2. **الإعدادات → خيارات المطوّر → تصحيح لاسلكي (Wireless debugging)** → فعّله.
3. لو ظهرت نافذة تأكيد للشبكة، اختر **السماح (Allow)**.
4. هتلاقي في نفس الشاشة سطر:

```
IP address & Port
192.168.1.15:37377
```

ده **بورت الاتصال (Connect port)** — هو اللي بتستخدمه مع `adb connect`.

5. وفيه زر **«ربط الجهاز برمز QR أو زوج» / "Pair device with pairing code"**.
   لما تضغطه هتظهر نافذة فيها:

```
Wi-Fi pairing code
123456

IP address & Port
192.168.1.15:37123
```

- `123456` = رمز الاقتران (6 أرقام، صالح لدقائق قليلة).
- `37123` = **بورت الاقتران (Pairing port)** — مختلف عن بورت الاتصال.

### فرق مهم جدًا: Pairing port ≠ Connect port

| الغرض | الشاشة | مثال | ملاحظة |
|---|---|---|---|
| **الاقتران** | نافذة "Pair device with pairing code" | `192.168.1.15:37123` | مؤقت، بيتغيّر كل مرة تفتح النافذة |
| **الاتصال** | الشاشة الرئيسية لـ Wireless debugging | `192.168.1.15:37377` | هو اللي بيستخدم في `adb connect` |

> أشهر غلطة: استخدام بورت الاقتران في `adb connect` → `unable to connect`.
> استخدم بورت الاتصال من الشاشة الرئيسية، وبورت الاقتران في `adb pair` بس.

---

## 5) الاقتران لأول مرة (Pair)

على السيرفر، والمقصود عنوان التابلت الحالي:

```bash
adb pair 192.168.1.15:37123 123456
```

- غيّر `192.168.1.15:37123` بعنوان وبورت **نافذة الاقتران**.
- غيّر `123456` بالرمز اللي ظاهر عندك.
- لو مش عايز تحط الرمز في الأمر، اكتب `adb pair 192.168.1.15:37123` واضغط Enter
  وهيطلب منك `Enter pairing code:`.

**المتوقع:**

```
Successfully paired to 192.168.1.15:37123 [guid=adb-R5CR...-xxxxx]
```

> الاقتران بيتحفظ. مش محتاج تعمله كل مرة، إلا لو عملت **Forget** للجهاز،
> أو غيّرت الشبكة، أو التابلت اتحدّث/اتصفّر.

لو ظهر:

```
Failed to authenticate
```

يبقى الرمز غلط أو انتهت صلاحيته. اقفل النافذة وافتحها تاني وخذ الرمز الجديد فورًا.

---

## 6) الاتصال (Connect)

```bash
adb connect 192.168.1.15:37377
```

**المتوقع:**

```
connected to 192.168.1.15:37377
```

أو لو متصل أصلًا:

```
already connected to 192.168.1.15:37377
```

> خد بالك: العنوان `10.167.137.114:46665` المحفوظ في `build/adb_target` قديم.
> لو رجّع `unable to connect` أو `Connection refused` أو `timeout`، سيبه فورًا
> وهات العنوان الحالي من شاشة Wireless debugging.

### اختياري: اكتشاف الأجهزة على الشبكة

```bash
adb mdns services
```

**المتوقع (لو mDNS شغال):**

```
List of discovered mdns services
adb-R5CR...-xxxxx _adb-tls-pairing._tcp 192.168.1.15:37123
adb-R5CR...-xxxxx _adb-tls-connect._tcp 192.168.1.15:37377
```

لو الأمر رجّع قائمة فاضية، عادي — كمّل يدوي بالعنوان من التابلت.

---

## 7) التأكد من الاتصال والجهاز

```bash
adb devices -l
```

**المتوقع:**

```
List of devices attached
192.168.1.15:37377     device product:gta4xlxx model:SM_T505N device:gta4xl transport_id:5
```

- `device` = تمام وجاهز.
- `unauthorized` = لازم تقبل بصمة RSA على التابلت (شوف الأخطاء تحت).
- `offline` = الاتصال واقع، محتاج إعادة توصيل.
- `product` و`transport_id` ممكن يختلفوا، لكن `model:SM_T505N` هو المهم.

تأكيد مواصفات الجهاز:

```bash
TARGET="192.168.1.15:37377"

adb -s "$TARGET" shell getprop ro.product.model
adb -s "$TARGET" shell getprop ro.build.version.release
adb -s "$TARGET" shell getprop ro.build.version.sdk
adb -s "$TARGET" shell wm size
adb -s "$TARGET" shell wm density
```

**المتوقع:**

```
SM-T505N
12
31
Physical size: 1200x2000
Physical density: 240
```

> لو عندك أكتر من جهاز متصل، **دايمًا استخدم `-s "$TARGET"`** مع كل أمر.

---

## 8) التثبيت — `install -r`

```bash
cd /root/workspace/minya_roads
adb -s "$TARGET" install -r build/MinyaRoads.apk
```

- `-r` = إعادة تثبيت/تحديث مع **الاحتفاظ ببيانات التطبيق**.
- لو عايز تسمح بتنزيل إصدار أقدم (نادرًا): `install -r -d`.
- أول تثبيت ممكن تستخدم `install` من غير `-r`، لكن `-r` شغال في الحالتين.

**المتوقع:**

```
Performing Streamed Install
Success
```

> لو ظهر `Performing Streamed Install` وبعدها `Success` — التثبيت تم.
> مفيش حاجة تانية مطلوبة.

### تأكيد إن الحزمة اتثبتت

```bash
adb -s "$TARGET" shell pm path com.minya.roads
```

**المتوقع:**

```
package:/data/app/~~AbCdEf==/com.minya.roads-XyZ123==/base.apk
```

```bash
adb -s "$TARGET" shell dumpsys package com.minya.roads | grep -E "versionCode|versionName|firstInstallTime|lastUpdateTime"
```

**المتوقع:**

```
versionCode=1 minSdk=24 targetSdk=31
versionName=1.0.0
firstInstallTime=2026-12-04 10:00:00
lastUpdateTime=2026-12-04 10:00:00
```

> التاريخ هيختلف حسب وقت التثبيت. المهم `versionName=1.0.0`.

---

## 9) تشغيل التطبيق

```bash
adb -s "$TARGET" shell am force-stop com.minya.roads
adb -s "$TARGET" shell am start -W -n com.minya.roads/.MainActivity
```

**المتوقع:**

```
Starting: Intent { cmp=com.minya.roads/.MainActivity }
Status: ok
LaunchState: COLD
Activity: com.minya.roads/.MainActivity
TotalTime: 850
WaitTime: 900
```

- `Status: ok` = التطبيق فتح.
- `LaunchState` ممكن تكون `COLD` أو `WARM` أو `HOT`.
- `TotalTime` و`WaitTime` أرقام بالمللي ثانية وبتختلف من مرة لمرة.

### أول تشغيل

- شاشة الدخول: الرمز الافتراضي **2026**.
- أو اضغط **«دخول ضيف»** للاستعراض السريع.
- التطبيق فيه 6 تبويبات: الرئيسية، الخريطة، الطرق، التنفيذ، الاختبارات، المزيد.

---

## 10) التحقق بـ `dumpsys`

### 10.1 النشاط اللي في المقدمة

```bash
adb -s "$TARGET" shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" | head -5
```

**المتوقع:**

```
mResumedActivity: ActivityRecord{... u0 com.minya.roads/.MainActivity t123}
```

### 10.2 النافذة اللي عليها التركيز

```bash
adb -s "$TARGET" shell dumpsys window | grep -E "mCurrentFocus|mFocusedApp" | head -5
```

**المتوقع:**

```
mCurrentFocus=Window{... u0 com.minya.roads/com.minya.roads.MainActivity}
mFocusedApp=ActivityRecord{... u0 com.minya.roads/.MainActivity t123}
```

### 10.3 العملية شغالة؟


```bash
adb -s "$TARGET" shell pidof com.minya.roads
```

**المتوقع:** رقم العملية، مثال:

```
12345
```

لو رجّع فاضي، يبقى التطبيق مش شغال — شغّله تاني أو بص في اللوج.

### 10.4 التطبيق مثبت على مين؟

```bash
adb -s "$TARGET" shell pm list packages | grep minya
```

**المتوقع:**

```
package:com.minya.roads
```

---

## 11) قراءة اللوج (logcat)

### 11.1 فحص سريع بعد التشغيل

```bash
adb -s "$TARGET" logcat -c
adb -s "$TARGET" shell am start -n com.minya.roads/.MainActivity
sleep 3
adb -s "$TARGET" logcat -d -t 500 | grep -E "AndroidRuntime|FATAL EXCEPTION|com.minya.roads" | tail -40
```

**المتوقع:** مفيش `FATAL EXCEPTION` ومفيش `AndroidRuntime` كراش.
ممكن تشوف سطور `MinyaRoads` عادية أو `WebView` — دي مش أخطاء.

لو عايز تشوف كراشات بس:

```bash
adb -s "$TARGET" logcat -d -s AndroidRuntime:E
```

**المتوقع:** مفيش مخرجات (فاضي) = تمام.

### 11.2 حفظ اللوج بالكامل للمراجعة

```bash
adb -s "$TARGET" logcat -d > /tmp/minya_logcat.txt
grep -n -A 30 "FATAL EXCEPTION" /tmp/minya_logcat.txt
```

مثال لكراش حقيقي:

```
FATAL EXCEPTION: main
Process: com.minya.roads, PID: 12345
java.lang.RuntimeException: ...
```

لو ظهر ده، ابعت الملف `/tmp/minya_logcat.txt` مع خطوات إعادة المشكلة.

---

## 12) التحديث / إعادة التثبيت / إلغاء التثبيت

### 12.1 تحديث عادي (بيحافظ على البيانات)

```bash
adb -s "$TARGET" install -r build/MinyaRoads.apk
```

**المتوقع:**

```
Performing Streamed Install
Success
```

> التحديث بـ `-r` بيحافظ على البيانات، بس بشرط إن الـ APK الجديد **بنفس مفتاح التوقيع**
> (`debug.keystore`). لو المفتاح اتغيّر، هتحتاج تشيل النسخة القديمة الأول.

### 12.2 إعادة تثبيت نظيفة

```bash
adb -s "$TARGET" shell am force-stop com.minya.roads
adb -s "$TARGET" uninstall com.minya.roads
adb -s "$TARGET" install build/MinyaRoads.apk
```

**المتوقع بعد `uninstall`:**

```
Success
```

**المتوقع بعد `install`:**

```
Performing Streamed Install
Success
```

> ⚠️ **`uninstall` بيمسح بيانات التطبيق بالكامل**: القطاعات اللي ضفتها، نتائج الاختبارات،
> الـ PIN، وربط KMZ. قبل الحذف اعمل **نسخة احتياطية JSON** من «المزيد ← نسخة احتياطية».

### 12.3 تنزيل إصدار أقدم (لو محتاج)

```bash
adb -s "$TARGET" install -r -d build/MinyaRoads.apk
```

- `-d` = allow downgrade.

### 12.4 التحقق بعد إعادة التثبيت

```bash
adb -s "$TARGET" shell dumpsys package com.minya.roads | grep -E "versionName|firstInstallTime|lastUpdateTime"
adb -s "$TARGET" shell am start -W -n com.minya.roads/.MainActivity
```

---

## 13) المساحة والتخزين

```bash
adb -s "$TARGET" shell df -h /data
```

**المتوقع (القيم بتختلف):**

```
Filesystem      Size  Used Avail Use% Mounted on
/dev/block/dm-9   52G   50G  1.6G  97% /data
```

- الـ APK نفسه ~**1.7 MB**.
- بيانات التطبيق بعد التشغيل عادة بضعة ميجابايت.
- محتاج على الأقل **50 MB** فاضية بأمان.
- لو `Avail` أقل من 50 MB، فرّغ مساحة الأول (صور/فيديوهات/تطبيقات مش مستخدمة).

معلومات إضافية عن التخزين:

```bash
adb -s "$TARGET" shell dumpsys diskstats | grep -E "Data-Free|Cache-Free"
adb -s "$TARGET" shell dumpsys package com.minya.roads | grep -E "codePath|dataDir"
```

> `du` على `/data/data` أو `/data/app` غالبًا هيرجع Permission denied من غير root — طبيعي.
> استخدم `df` و`dumpsys` بدلًا منه.

---

## 14) الأخطاء الشائعة وحلولها

### 14.1 `unauthorized`

**الشكل:**

```
192.168.1.15:37377     unauthorized
```

**الحل:**

1. افتح شاشة التابلت — المفروض يظهر حوار:
   **"Allow USB debugging?"** / **"السماح بتصحيح أخطاء USB؟"**
2. علّم على **"Always allow from this computer"** واضغط **Allow**.
3. لو الحوار مش ظاهر:

```bash
adb kill-server
adb start-server
adb connect 192.168.1.15:37377
adb devices -l
```

4. لو لسه: على التابلت **Wireless debugging → Forget** الجهاز، واقترن من جديد
   (`adb pair`) وبعدها `adb connect`.

### 14.2 `offline`

**الشكل:**

```
192.168.1.15:37377     offline
```

**الحل:**

```bash
adb disconnect 192.168.1.15:37377
adb kill-server
adb start-server
adb connect 192.168.1.15:37377
adb devices -l
```

لو لسه offline:

- اقفل Wireless debugging وافتحه تاني على التابلت.
- اتأكد إن التابلت مش دخل في وضع نوم/قفل شديد.
- أعد تشغيل واي فاي التابلت.
- لو الشبكة فيها AP Isolation، جرّب hotspot من الموبايل بدل الراوتر.
- آخر حل: **Forget** وأعد الاقتران.

### 14.3 `protocol fault` / `connection reset`

**الشكل:**

```
adb: protocol fault (couldn't read status): Connection reset by peer
```

**الحل:**

```bash
adb kill-server
adb start-server
adb connect 192.168.1.15:37377
adb devices -l
```

- اقفل الـ VPN على السيرفر والتابلت.
- اتأكد إن مفيش نسختين adb شغالين على منافذ مختلفة.
- لو ظهر `adb server version doesn't match`, برضه `adb kill-server` بيحل.
- جرّب تغيّر الشبكة (hotspot بدل الواي فاي).
- لو استمر: أعد تشغيل التابلت وفعّل Wireless debugging من جديد.

### 14.4 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`

**الشكل:**

```
adb: failed to install build/MinyaRoads.apk: Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE:
Package com.minya.roads signatures do not match previously installed version; ignoring!]
```

**السبب:** نسخة قديمة متثبتة بتوقيع مختلف عن الـ APK الجديد.

**الحل (بيمسح البيانات):**

```bash
adb -s "$TARGET" shell am force-stop com.minya.roads
adb -s "$TARGET" uninstall com.minya.roads
adb -s "$TARGET" install build/MinyaRoads.apk
```

- قبل الحذف: صدّر نسخة احتياطية من جوّه التطبيق.
- الحل الدائم: ابني الـ APK بنفس `debug.keystore` الموجود في المشروع.

### 14.5 `INSTALL_FAILED_VERSION_DOWNGRADE`

```bash
adb -s "$TARGET" install -r -d build/MinyaRoads.apk
```

### 14.6 `INSTALL_FAILED_INSUFFICIENT_STORAGE`

```
Failure [INSTALL_FAILED_INSUFFICIENT_STORAGE]
```

- فرّغ مساحة على التابلت.
- راجع `df -h /data` (القسم 13).
- ممكن تحذف تطبيقات مش مستخدمة أو صور/فيديوهات.

### 14.7 `INSTALL_FAILED_INVALID_APK` أو `INSTALL_PARSE_FAILED_...`

- الـ APK ناقص أو اتغيّر أثناء النقل.
- راجع الـ SHA-256 (القسم 2).
- أعد البناء:

```bash
cd /root/workspace/minya_roads
./build.sh
./tools/verify_apk.sh build/MinyaRoads.apk
```

### 14.8 `unable to connect` / `Connection refused`

- غالبًا بورت قديم أو بورت اقتران بدل بورت الاتصال.
- افتح شاشة Wireless debugging وخد **IP address & Port** الحالي.
- العنوان `10.167.137.114:46665` قديم — متعتمدش عليه.
- اتأكد إن التابلت والسيرفر على نفس الشبكة.
- جرّب:

```bash
adb disconnect
adb connect 192.168.1.15:37377
```

### 14.9 `failed to authenticate`

- رمز الاقتران غلط أو انتهى.
- افتح نافذة **Pair device with pairing code** من جديد.
- استخدم الرمز الجديد فورًا:

```bash
adb pair 192.168.1.15:37123 <الرمز-الجديد>
```

### 14.10 `more than one device/emulator`

```
adb: more than one device/emulator
```

- حدد الجهاز:

```bash
adb devices -l
adb -s 192.168.1.15:37377 shell getprop ro.product.model
```

### 14.11 `no devices/emulators found`

- اعمل `adb connect` الأول.
- راجع `adb devices -l`.
- لو مفيش حاجة، راجع Wireless debugging والاقتران.

### 14.12 `device still authorizing` أو `device unauthorized`

- استنى ثواني وجرب تاني.
- اقبل حوار التصحيح على التابلت.
- لو الحوار مش بيظهر: `adb kill-server` وقفل/افتح Wireless debugging.

---

## 15) البديل بدون ADB (نقل APK وتثبيته يدويًا)

لو ADB مش متاح خالص، أو الشبكة بتعزل الأجهزة، أو التصحيح اللاسلكي مش راضي يشتغل:

### الطريقة أ — كابل USB (MTP)

1. وصّل التابلت بالكمبيوتر بكابل USB.
2. على التابلت، اسحب شريط الإشعارات واضغط على إشعار USB.
3. اختر **نقل الملفات / File transfer (MTP)** مش "شحن فقط".
4. على الكمبيوتر افتح **Galaxy Tab A7 → Internal storage → Download**.
5. انسخ `MinyaRoads.apk` جوّه `Download`.
6. افصل الكابل.

### الطريقة ب — فلاشة OTG أو كارت ذاكرة

1. انسخ الـ APK على فلاشة USB أو كارت microSD من الكمبيوتر.
2. وصّل الفلاشة بالتابلت (ممكن تحتاج OTG adapter).
3. افتح **My Files / ملفاتي** → **USB storage** أو **SD card**.

### التثبيت من التابلت

1. افتح **My Files / ملفاتي** → **Downloads**.
2. اضغط على `MinyaRoads.apk`.
3. لو ظهرت رسالة إن التثبيت محظور:
   **الإعدادات → التطبيقات → قائمة ⋮ → الوصول الخاص (Special access) →
   تثبيت تطبيقات غير معروفة (Install unknown apps) → My Files → السماح**.
4. ارجع واضغط الـ APK تاني → **تثبيت (Install)**.
5. لو ظهر تحذير **Play Protect**، اختر **"تثبيت على أي حال" / "Install anyway"**.
6. بعد ما يخلص: **فتح (Open)**.

### التحقق بدون ADB

- **الإعدادات → التطبيقات → Minya Roads** → الإصدار **1.0.0**.
- افتح التطبيق من الشاشة الرئيسية (اسمه: **مدقات غرب غرب المنيا**).
- PIN الافتراضي **2026** أو **دخول ضيف**.

### تحديث بدون ADB

- ثبّت الـ APK الجديد فوق القديم مباشرة (نفس التوقيع) → البيانات بتتحفظ.
- لو ظهر خطأ توقيع: احذف النسخة القديمة من الإعدادات → التطبيقات → Minya Roads →
  **إلغاء التثبيت**، وبعدها ثبّت الجديد. **ده بيمسح البيانات**، فاعمل نسخة احتياطية الأول.

### فحص سلامة الملف بعد النقل

- **Windows PowerShell:**

```powershell
Get-FileHash .\MinyaRoads.apk -Algorithm SHA256
```

- **Linux / Mac:**

```bash
sha256sum MinyaRoads.apk
```

لازم يطلع:

```
f551ab81e3da431cd8a18f57303e203c21b768b758a61b33421a015b843b4c17
```

لو مختلف، الملف اتغيّر أثناء النقل — انقله تاني.

---

## 16) إنهاء الجلسة وتأمين التابلت

بعد ما تخلص التثبيت:

```bash
adb disconnect 192.168.1.15:37377
adb kill-server
```

وعلى التابلت:

- اقفل **Wireless debugging**.
- لو مش محتاج المطوّر، اقفل **خيارات المطوّر** نفسها.
- الأفضل تشيل الاقتران القديم من **Wireless debugging → Paired devices → Forget**
  لو الجهاز مش هيتستخدم في التطوير.

> Wireless debugging بيدي تحكم كامل في الجهاز لأي حد على نفس الشبكة —
> متسيبوش شغال في الميدان.

---

## 17) مرجع سريع — كل الأوامر في بلوك واحد

```bash
cd /root/workspace/minya_roads

# العنوان الحالي من التابلت (مثال — غيّره)
TARGET="192.168.1.15:37377"

# أول مرة فقط — بورت الاقتران من نافذة الاقتران
adb pair 192.168.1.15:37123 123456

# اتصال وتحقق
adb connect "$TARGET"
adb devices -l
adb -s "$TARGET" shell getprop ro.product.model
adb -s "$TARGET" shell getprop ro.build.version.release

# تثبيت
adb -s "$TARGET" install -r build/MinyaRoads.apk

# تشغيل
adb -s "$TARGET" shell am force-stop com.minya.roads
adb -s "$TARGET" shell am start -W -n com.minya.roads/.MainActivity

# تحقق
adb -s "$TARGET" shell pm path com.minya.roads
adb -s "$TARGET" shell dumpsys package com.minya.roads | grep -E "versionCode|versionName"
adb -s "$TARGET" shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" | head -5
adb -s "$TARGET" shell dumpsys window | grep -E "mCurrentFocus|mFocusedApp" | head -5
adb -s "$TARGET" shell pidof com.minya.roads

# لوج
adb -s "$TARGET" logcat -c
adb -s "$TARGET" logcat -d -t 500 | grep -E "AndroidRuntime|FATAL EXCEPTION|com.minya.roads" | tail -40

# مساحة
adb -s "$TARGET" shell df -h /data

# إعادة تثبيت نظيفة (بتمسح البيانات)
adb -s "$TARGET" shell am force-stop com.minya.roads
adb -s "$TARGET" uninstall com.minya.roads
adb -s "$TARGET" install build/MinyaRoads.apk

# إنهاء
adb disconnect "$TARGET"
adb kill-server
```

### أو استخدم السكربت الجاهز

```bash
cd /root/workspace/minya_roads
./tools/adb_install.sh 192.168.1.15:37377
```

السكربت بيعمل: `adb connect` → يتأكد من الموديل → `install -r -d` → يفتح التطبيق →
يقرأ اللوج ويطبع أي `FATAL`. لازم تديله العنوان الحالي، لأن العنوان المحفوظ
`10.167.137.114:46665` قديم.

---

## 18) ملاحظات نهائية

- **مفيش إنترنت مطلوب** لا للتثبيت ولا للتشغيل؛ كل المصادر (PDF / KML / CSV / HTML)
  جوّه الـ APK.
- **منفذ الـ Wireless debugging بيتغيّر** مع كل reboot أو toggle — دايمًا خد العنوان
  الحالي من الشاشة.
- **بورت الاقتران ≠ بورت الاتصال** — الاقتران مؤقت، الاتصال هو اللي بيتكتب في `TARGET`.
- **`install -r` بيحافظ على البيانات**، لكن **`uninstall` بيمسحها**.
- **نفس مفتاح التوقيع** مطلوب للتحديث فوق النسخة القديمة.
- **العنوان القديم** `10.167.137.114:46665` لو مش شغال يبقى انتهى — متضيّعش وقت عليه.
- لو التطبيق فتح على شاشة الدخول: **2026** أو **دخول ضيف**.
- بعد التثبيت، التطبيق بيفضل شغال حتى لو الواي فاي اتقفل تمامًا.

---

**آخر تحديث:** 2026-12-04 — يخص `build/MinyaRoads.apk` الإصدار **1.0.0**.
