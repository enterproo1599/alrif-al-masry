#!/usr/bin/env bash
# =====================================================================
#  Minya Roads - toolchain pre-flight check
#
#  Verifies that every tool needed by ./build.sh is available and
#  prints the resolved path of each one:
#      aapt        resource compiler / packager
#      ecj         Eclipse Java compiler (compile the java sources)
#      dx          Dalvik converter 1.16 (classes -> classes.dex)
#      apksigner   APK signer (v1/v2/v3)
#
#  Exit code: 0 = all present, 1 = something is missing.
#
#  Usage:
#      ./tools/check_toolchain.sh          # human readable report
#      ./tools/check_toolchain.sh --quiet  # only print the paths
# =====================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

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

LD_PATH="/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib"
export LD_LIBRARY_PATH="$LD_PATH"

MISSING=0
FOUND=0

say()  { [ "$QUIET" -eq 1 ] || printf '%b\n' "$*"; }
pass() { FOUND=$((FOUND + 1)); say "  \033[1;32mOK\033[0m   $1"; printf '     -> %s\n' "$2"; }
fail() { MISSING=$((MISSING + 1)); say "  \033[1;31mMISS\033[0m $1"; printf '     -> %s\n' "$2"; }

# resolve <label> <candidate...>
#   prints the first existing candidate and returns 0, otherwise 1.
resolve() {
    local label="$1"; shift
    local cand
    for cand in "$@"; do
        if [ -e "$cand" ]; then
            pass "$label" "$cand"
            return 0
        fi
    done
    fail "$label" "${*: -1}"
    return 1
}

# ---------------------------------------------------------------
say ""
say "Minya Roads - toolchain check"
say "host: $(uname -m)   project: $ROOT"
say ""
say "LD_LIBRARY_PATH=$LD_LIBRARY_PATH"
say ""

say "required tools:"
resolve "aapt       " "$AAPT" /tmp/tools/usr/bin/aapt "$(command -v aapt 2>/dev/null || true)"
resolve "ecj        " "$ECJ_JAR" /tmp/tools/usr/share/java/eclipse-ecj-3.16.0.jar /tmp/tools/usr/share/java/eclipse-ecj.jar "$(command -v ecj 2>/dev/null || true)"
resolve "dx         " "$DX_JAR" /tmp/tools/usr/share/java/com.android.dx.jar /tmp/tools/usr/share/java/com.android.dx-10.0.0.jar "$(command -v dx 2>/dev/null || true)"
resolve "apksigner  " "$APKSIGNER_JAR" /tmp/tools/usr/share/java/apksigner.jar /tmp/tools/usr/bin/apksigner "$(command -v apksigner 2>/dev/null || true)"

say ""
say "support tools:"
resolve "java      " "$JAVA"
resolve "keytool   " "$KEYTOOL"
resolve "zipalign  " "$ZIPALIGN"
resolve "apksig    " "$APKSIG_JAR"
resolve "android.jar" "$SDK_JAR"
if command -v zip >/dev/null 2>&1; then
    pass "zip        " "$(command -v zip)"
else
    fail "zip        " "not found in PATH"
fi

# ---------------------------------------------------------------
say ""
say "versions:"

# dx must be 1.16 (it only accepts Java 7/8 class files).
if [ -r "$DX_JAR" ]; then
    DX_VER="$(unzip -p "$DX_JAR" com/android/dx/Version.class 2>/dev/null | strings | grep -Eo '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)"
    if [ "$DX_VER" = "1.16" ]; then
        pass "dx version" "$DX_VER"
    else
        printf '  \033[1;33mWARN\033[0m dx version is %s (expected 1.16)\n' "${DX_VER:-unknown}"
    fi
fi

if [ -r "$ECJ_JAR" ]; then
    ECJ_VER="$("$JAVA" -cp "$ECJ_JAR" org.eclipse.jdt.internal.compiler.batch.Main -version 2>&1 \
        | head -1 | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
    say "  ecj version        ${ECJ_VER:-unknown}"
fi

if [ -x "$AAPT" ]; then
    AAPT_VER="$(LD_LIBRARY_PATH="$LD_PATH" "$AAPT" version 2>&1 | head -1)"
    say "  aapt version       ${AAPT_VER:-unknown}"
fi

if [ -x "$JAVA" ]; then
    JAVA_VER="$("$JAVA" -version 2>&1 | head -1)"
    say "  java version       ${JAVA_VER:-unknown}"
fi

say ""
if [ "$MISSING" -eq 0 ]; then
    echo -e "\033[1;32mtoolchain OK\033[0m  - $FOUND component(s) found, 0 missing"
    exit 0
fi

say "\033[1;31mtoolchain INCOMPLETE\033[0m  - $FOUND found, $MISSING missing"
exit 1