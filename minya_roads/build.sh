#!/usr/bin/env bash
# =====================================================================
#  Minya Roads  (package: com.minya.roads, target API 31)
#  No-Gradle ARM64 build pipeline.
#
#    aapt -> ECJ (-source 1.7 -target 1.7) -> dx 1.16 -> zipalign -> apksigner
#
#  Artifacts (all inside build/):
#    build/app-unsigned.apk   packaged + aligned, NOT signed
#    build/MinyaRoads.apk     signed + verified  (this is the installable one)
#
#  IDEMPOTENT: running the script repeatedly is safe.  Only the files
#  this script produces are removed/replaced; anything else that lives
#  in build/ (fixtures, logos, adb_target, ...) is preserved.  The
#  signing key (debug.keystore) is created once and then reused so
#  that "adb install -r" keeps working across rebuilds.
#
#  Usage:
#    ./build.sh                 # full build
#    ./build.sh --check         # pre-flight toolchain check only
# =====================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

# ---------------------------------------------------------------------
# 1. Toolchain (every path can be overridden from the environment)
# ---------------------------------------------------------------------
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

# Required by the Debian ARM64 aapt/zipalign/dx binaries.
# Set *before* aapt / dx / apksigner are invoked.
LD_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"
export LD_LIBRARY_PATH="$LD_PATH"

# ---------------------------------------------------------------------
# 2. Project layout
# ---------------------------------------------------------------------
PKG="com.minya.roads"
APP="$ROOT/app"
MANIFEST="$APP/AndroidManifest.xml"
RES="$APP/res"
ASSETS="$APP/assets"

OUT="$ROOT/build"                # final artifacts live here
WORK="$OUT/work"                 # disposable intermediates
GEN="$WORK/gen"                  # generated R.java
CLASSES="$WORK/classes"          # ECJ output
DEXDIR="$WORK/dex"               # classes.dex
BASE_APK="$WORK/base.apk"        # resources + assets
UNSIGNED_APK="$OUT/app-unsigned.apk"
FINAL_APK="$OUT/MinyaRoads.apk"

KEYSTORE="${KEYSTORE:-$ROOT/debug.keystore}"
KS_PASS="${KS_PASS:-android}"
KEY_PASS="${KEY_PASS:-android}"
KS_ALIAS="${KS_ALIAS:-androiddebugkey}"

# ---------------------------------------------------------------------
# 3. Small helpers
# ---------------------------------------------------------------------
step() { printf '\n\033[1;36m[%s]\033[0m %s\n' "$1" "$2"; }
ok()   { printf '  \033[1;32mOK\033[0m   %s\n' "$*"; }
warn() { printf '  \033[1;33mWARN\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mERROR\033[0m %s\n' "$*" >&2; exit 1; }

require_file() {
    [ -e "$1" ] || die "missing tool/file: $1"
}

require_exec() {
    [ -x "$1" ] || die "missing/not executable: $1"
}

# ---------------------------------------------------------------------
# 4. Pre-flight
# ---------------------------------------------------------------------
if [ -x "$ROOT/tools/check_toolchain.sh" ]; then
    step "0/7" "toolchain pre-flight"
    "$ROOT/tools/check_toolchain.sh" || die "toolchain check failed"
fi

require_file "$SDK_JAR"
require_file "$ECJ_JAR"
require_file "$DX_JAR"
require_file "$APKSIGNER_JAR"
require_file "$APKSIG_JAR"
require_exec "$JAVA"
require_exec "$KEYTOOL"
require_exec "$AAPT"
require_exec "$ZIPALIGN"
command -v zip >/dev/null 2>&1 || die "the 'zip' command is required"
[ -f "$MANIFEST" ] || die "missing manifest: $MANIFEST"
[ -d "$RES" ]      || die "missing res dir: $RES"
[ -d "$ASSETS" ]   || die "missing assets dir: $ASSETS"
ok "aapt / ecj / dx / apksigner / sdk jar present"
ok "LD_LIBRARY_PATH=$LD_LIBRARY_PATH"

if [ "${1:-}" = "--check" ]; then
    step "done" "toolchain only (--check), nothing was built"
    exit 0
fi

# ---------------------------------------------------------------------
# 5. Locate the Java sources
#    The native layer lives in app/src (documented layout).  A root
#    level src/ is accepted as a fallback for older checkouts.
# ---------------------------------------------------------------------
step "1/7" "locate java sources"
SRC=""
for candidate in "$APP/src" "$ROOT/src"; do
    if [ -d "$candidate" ] && [ -n "$(find "$candidate" -name '*.java' -print -quit 2>/dev/null)" ]; then
        SRC="$candidate"
        break
    fi
done
[ -n "$SRC" ] || die "no java sources found (expected $APP/src/com/minya/roads/*.java)"
mapfile -t JAVA_SOURCES < <(find "$SRC" -name '*.java' | sort)
[ "${#JAVA_SOURCES[@]}" -gt 0 ] || die "no java sources under $SRC"
ok "source root: $SRC (${#JAVA_SOURCES[@]} file(s))"

# ---------------------------------------------------------------------
# 6. Clean only our own intermediates (keep the rest of build/)
# ---------------------------------------------------------------------
rm -rf "$WORK"
mkdir -p "$GEN" "$CLASSES" "$DEXDIR" "$OUT"

# ---------------------------------------------------------------------
# 7. aapt: resources + R.java
# ---------------------------------------------------------------------
step "2/7" "aapt - generate resources and R.java"
LD_LIBRARY_PATH="$LD_PATH" "$AAPT" package -f -m -J "$GEN" \
    -M "$MANIFEST" -S "$RES" -I "$SDK_JAR" \
    || die "aapt failed while generating R.java"

R_JAVA="$GEN/$(printf '%s' "$PKG" | tr '.' '/')/R.java"
[ -f "$R_JAVA" ] || die "aapt did not generate $R_JAVA (check the manifest package name)"
ok "R.java generated: ${R_JAVA#$ROOT/}"

step "2/7" "aapt - package resources and assets"
LD_LIBRARY_PATH="$LD_PATH" "$AAPT" package -f \
    -M "$MANIFEST" -S "$RES" -A "$ASSETS" -I "$SDK_JAR" \
    -F "$BASE_APK" \
    || die "aapt failed while packaging resources"
ok "resource package: ${BASE_APK#$ROOT/}"

# ---------------------------------------------------------------------
# 8. ECJ: compile with Java 7 level (dx 1.16 cannot read class v52+)
# ---------------------------------------------------------------------
step "3/7" "ecj - compile (source 1.7 / target 1.7)"
"$JAVA" -cp "$ECJ_JAR" org.eclipse.jdt.internal.compiler.batch.Main \
    -encoding UTF-8 \
    -source 1.7 -target 1.7 \
    -bootclasspath "$SDK_JAR" \
    -d "$CLASSES" \
    "$R_JAVA" "${JAVA_SOURCES[@]}" \
    || die "ECJ compilation failed"
CLASS_COUNT="$(find "$CLASSES" -name '*.class' | wc -l | tr -d ' ')"
ok "compiled $CLASS_COUNT class file(s)"

# ---------------------------------------------------------------------
# 9. dx 1.16: convert to Dalvik bytecode
# ---------------------------------------------------------------------
step "4/7" "dx 1.16 - dex"
LD_LIBRARY_PATH="$LD_PATH" "$JAVA" -cp "$DX_JAR" com.android.dx.command.Main \
    --dex --min-sdk-version 24 \
    --output="$DEXDIR/classes.dex" "$CLASSES/" \
    || die "dx failed"
[ -f "$DEXDIR/classes.dex" ] || die "dx did not produce classes.dex"
ok "classes.dex: $(du -h "$DEXDIR/classes.dex" | cut -f1)"

# Bridge sanity check (informational only - never fails the build).
if grep -aq 'onNativeReady' "$DEXDIR/classes.dex" && grep -aq 'onBack' "$DEXDIR/classes.dex"; then
    ok "bridge methods present (onNativeReady / onBack)"
else
    warn "bridge methods (onNativeReady / onBack) not found in classes.dex"
fi

# ---------------------------------------------------------------------
# 10. Add classes.dex to the package, then align
# ---------------------------------------------------------------------
step "5/7" "zip classes.dex into the package"
# Normalise the timestamp so repeated builds produce identical archives.
touch -t 198001010000 "$DEXDIR/classes.dex"
( cd "$DEXDIR" && zip -q -X "$BASE_APK" classes.dex ) \
    || die "could not add classes.dex to $BASE_APK"
unzip -l "$BASE_APK" > "$WORK/listing.txt" 2>&1 \
    || die "could not read $BASE_APK"
grep -q 'classes\.dex' "$WORK/listing.txt" || die "classes.dex missing from the package"
ok "classes.dex packaged"

step "5/7" "zipalign -f 4"
LD_LIBRARY_PATH="$LD_PATH" "$ZIPALIGN" -f 4 "$BASE_APK" "$UNSIGNED_APK" \
    || die "zipalign failed"
ok "unsigned APK: ${UNSIGNED_APK#$ROOT/}"

# ---------------------------------------------------------------------
# 11. Sign (stable key => upgrades keep working)
# ---------------------------------------------------------------------
step "6/7" "signing key"
if [ ! -f "$KEYSTORE" ]; then
    "$KEYTOOL" -genkeypair -noprompt \
        -keystore "$KEYSTORE" \
        -storepass "$KS_PASS" \
        -alias "$KS_ALIAS" \
        -keypass "$KEY_PASS" \
        -keyalg RSA \
        -keysize 2048 \
        -validity 10000 \
        -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1 \
        || die "could not create the keystore $KEYSTORE"
    ok "created keystore: ${KEYSTORE#$ROOT/} (alias $KS_ALIAS)"
else
    ok "reusing keystore: ${KEYSTORE#$ROOT/} (alias $KS_ALIAS)"
fi

step "6/7" "apksigner - sign"
rm -f "$FINAL_APK" "$FINAL_APK.idsig"
LD_LIBRARY_PATH="$LD_PATH" "$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" \
    com.android.apksigner.ApkSignerTool sign \
    --ks "$KEYSTORE" \
    --ks-key-alias "$KS_ALIAS" \
    --ks-pass "pass:$KS_PASS" \
    --key-pass "pass:$KEY_PASS" \
    --v4-signing-enabled false \
    --out "$FINAL_APK" \
    "$UNSIGNED_APK" \
    || die "apksigner failed to sign the package"
rm -f "$FINAL_APK.idsig"
ok "signed APK: ${FINAL_APK#$ROOT/}"

# ---------------------------------------------------------------------
# 12. Verify
# ---------------------------------------------------------------------
step "7/7" "verify"
LD_LIBRARY_PATH="$LD_PATH" "$JAVA" -cp "$APKSIGNER_JAR:$APKSIG_JAR" \
    com.android.apksigner.ApkSignerTool verify --verbose --print-certs \
    "$FINAL_APK" > "$WORK/verify.txt" 2>&1 \
    || { cat "$WORK/verify.txt" >&2; die "signature verification failed"; }
head -12 "$WORK/verify.txt"

LD_LIBRARY_PATH="$LD_PATH" "$ZIPALIGN" -c -v 4 "$FINAL_APK" > "$WORK/align.txt" 2>&1 \
    || { cat "$WORK/align.txt" >&2; die "zipalign verification failed"; }
ok "zipalign verified (4-byte aligned)"

LD_LIBRARY_PATH="$LD_PATH" "$AAPT" dump badging "$FINAL_APK" > "$WORK/badging.txt" 2>&1 \
    || { cat "$WORK/badging.txt" >&2; die "aapt dump badging failed"; }
head -6 "$WORK/badging.txt"

unzip -t "$FINAL_APK" > "$WORK/ziptest.txt" 2>&1 || die "the produced APK is corrupt"
ok "archive integrity ok"

printf '\n\033[1;32mBUILD OK\033[0m\n'
printf '  unsigned : %s (%s)\n' "${UNSIGNED_APK#$ROOT/}" "$(du -h "$UNSIGNED_APK" | cut -f1)"
printf '  signed   : %s (%s)\n' "${FINAL_APK#$ROOT/}" "$(du -h "$FINAL_APK" | cut -f1)"
printf '  install  : adb install -r %s\n' "${FINAL_APK#$ROOT/}"
if [ -x "$ROOT/tools/verify_apk.sh" ]; then
    printf '  verify   : ./tools/verify_apk.sh %s\n' "${FINAL_APK#$ROOT/}"
fi
printf '\n'
