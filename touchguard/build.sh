#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

SDK_JAR="${SDK_JAR:-/tmp/android-31/android.jar}"
JAVA_HOME="${JAVA_HOME:-/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64}"
JAVA="${JAVA:-$JAVA_HOME/bin/java}"
KEYTOOL="${KEYTOOL:-$JAVA_HOME/bin/keytool}"
ECJ_JAR="${ECJ_JAR:-/tmp/tools/usr/share/java/eclipse-ecj-3.16.0.jar}"
DX_JAR="${DX_JAR:-/tmp/tools/usr/lib/android-sdk/build-tools/debian/lib/dx.jar}"
AAPT="${AAPT:-/tmp/tools/usr/bin/aapt}"
ZIPALIGN="${ZIPALIGN:-/tmp/tools/usr/bin/zipalign}"
APKSIGNER_JAR="${APKSIGNER_JAR:-/tmp/tools/usr/share/java/apksigner-31.0.2.jar}"
APKSIG_JAR="${APKSIG_JAR:-/tmp/tools/usr/share/java/apksig-0.9.jar}"

export LD_LIBRARY_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"

for f in "$SDK_JAR" "$JAVA" "$KEYTOOL" "$ECJ_JAR" "$DX_JAR" "$AAPT" "$ZIPALIGN" "$APKSIGNER_JAR" "$APKSIG_JAR"; do
    if [ ! -e "$f" ]; then
        echo "Missing: $f" >&2
        exit 1
    fi
done

rm -rf build gen classes dex
mkdir -p build gen classes dex

echo "[1/6] aapt resources"
"$AAPT" package -f -m -J gen -M AndroidManifest.xml -S res -I "$SDK_JAR" -F build/base.apk
if [ ! -f gen/com/opencode/touchguard/R.java ]; then
    echo "aapt did not generate R.java" >&2
    exit 1
fi

echo "[2/6] compile"
"$JAVA" -cp "$ECJ_JAR" org.eclipse.jdt.internal.compiler.batch.Main \
    -encoding UTF-8 -source 1.7 -target 1.7 -bootclasspath "$SDK_JAR" -d classes \
    gen/com/opencode/touchguard/R.java $(find src -name '*.java')

echo "[3/6] dex"
"$JAVA" -cp "$DX_JAR" com.android.dx.command.Main --dex --output=dex/classes.dex classes/
( cd dex && zip -q -r ../build/base.apk classes.dex )

echo "[4/6] align"
"$ZIPALIGN" -f 4 build/base.apk build/aligned.apk

if [ ! -f debug.keystore ]; then
    echo "[5/6] debug keystore"
    "$KEYTOOL" -genkeypair -v \
        -keystore debug.keystore \
        -storepass android \
        -alias androiddebugkey \
        -keypass android \
        -keyalg RSA \
        -keysize 2048 \
        -validity 10000 \
        -dname "CN=Android Debug,O=Android,C=US"
else
    echo "[5/6] reuse debug.keystore"
fi

echo "[6/6] sign"
"$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" com.android.apksigner.ApkSignerTool sign \
    --ks debug.keystore \
    --ks-pass pass:android \
    --key-pass pass:android \
    --out build/touchguard.apk \
    build/aligned.apk

"$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" com.android.apksigner.ApkSignerTool verify --verbose build/touchguard.apk | head -20
ls -lh build/touchguard.apk
