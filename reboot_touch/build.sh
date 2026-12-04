#!/usr/bin/env bash
# =====================================================================
#  Touch Guard Reboot  (package: com.touchguard.reboot)
#  No-Gradle ARM64 build pipeline: aapt -> javac -> dx -> zipalign -> apksigner
# =====================================================================
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

export LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"

SDK_JAR=/tmp/android-31/android.jar
JAVA_HOME=/usr/lib/jvm/java-21-openjdk-arm64
JAVAC=$JAVA_HOME/bin/javac
AAPT=/tmp/tools/usr/bin/aapt
DX=/tmp/tools/usr/lib/android-sdk/build-tools/debian/lib/dx.jar
APKSIGNER=/tmp/tools/usr/share/java/apksigner-31.0.2.jar
ZIPALIGN=/tmp/tools/usr/bin/zipalign
KEYSTORE=$ROOT/debug.keystore

PKG=com.touchguard.reboot
WORK=$ROOT/build
rm -rf "$WORK"
mkdir -p "$WORK/gen" "$WORK/classes" "$WORK/dex" "$WORK/apk"

step() { printf '\033[1;36m[%s]\033[0m %s\n' "$1" "$2"; }
ok()   { printf '  \033[1;32mOK\033[0m   %s\n' "$*"; }

# 1. الموارد و R.java
step "aapt" "توليد الموارد و R.java"
"$AAPT" package -f -m -J "$WORK/gen" -M AndroidManifest.xml -S res -I "$SDK_JAR" -F "$WORK/apk/base.apk"
ok "الموارد تولّدت"

# 2.compile كود جافا
step "javac" "تCompile مصادر جافا"
find src -name "*.java" > "$WORK/sources.txt"
"$JAVAC" -source 8 -target 8 -bootclasspath "$SDK_JAR" -cp "$WORK/gen" -d "$WORK/classes" @"$WORK/sources.txt"
ok "تم التCompile"

# 3.dex
step "dx" "تحويل الكلاسات إلى Dalvik dex"
java -cp "$DX" com.android.dx.command.Main --dex --output="$WORK/dex/classes.dex" "$WORK/classes" "$WORK/gen"
ok "classes.dex جاهز"

# 4. دمج dex في الـ apk
step "zip" "إضافة classes.dex للحزمة"
cp "$WORK/dex/classes.dex" "$WORK/apk/classes.dex"
cd "$WORK/apk" && zip -u -q base.apk classes.dex && cd "$ROOT"
ok "تم الدمج"

# 5. zipalign
step "zipalign" "محاذاة الحزمة"
"$ZIPALIGN" -f 4 "$WORK/apk/base.apk" "$WORK/apk/aligned.apk"
ok "المحاذاة تمت"

# 6. مفتاح توقيع (يُنشأ مرة واحدة فقط)
if [ ! -f "$KEYSTORE" ]; then
    step "keytool" "إنشاء مفتاح توقيع تصحيحي"
    keytool -genkeypair -v -keystore "$KEYSTORE" -alias androiddebugkey \
        -keyalg RSA -keysize 2048 -validity 10000 \
        -dname "CN=Android Debug,O=Android,C=US" \
        -storepass android -keypass android >/dev/null 2>&1
    ok "المفتاح أنشئ"
fi

# 7. توقيع
step "apksigner" "توقيع الحزمة"
java -cp "$APKSIGNER" com.android.apksigner.ApkSignerTool sign \
    --ks "$KEYSTORE" --ks-key-alias androiddebugkey \
    --ks-pass pass:android --key-pass pass:android \
    --out MinyaReboot.apk "$WORK/apk/aligned.apk"
ok "التوقيع تم: MinyaReboot.apk"

ls -la MinyaReboot.apk
