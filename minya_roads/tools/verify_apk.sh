#!/usr/bin/env bash
# فحص شامل لـ APK قبل التثبيت
# الاستخدام: ./tools/verify_apk.sh [path/to.apk]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APK="${1:-$ROOT/build/MinyaRoads.apk}"
AAPT=/tmp/tools/usr/bin/aapt
APKSIGNER=/tmp/tools/usr/share/java/apksigner-31.0.2.jar
JAVABIN=/tmp/jre21/usr/lib/jvm/java-21-openjdk-arm64/bin/java
LD=/tmp/tools/usr/lib/aarch64-linux-gnu/android:/tmp/tools/usr/lib/aarch64-linux-gnu:/tmp/tools/usr/lib

ok() { printf '  ✅ %s\n' "$*"; }
bad() { printf '  ❌ %s\n' "$*" >&2; FAILED=1; }
FAILED=0

printf '\n[1] وجود الملف\n'
[ -f "$APK" ] || { bad "APK مش موجود: $APK"; exit 1; }
ok "$(basename "$APK") — $(du -h "$APK" | cut -f1)"
[ "$(stat -c%s "$APK")" -gt 500000 ] && ok "الحجم منطقي (فيه مصادر وبيانات)" || bad "الحجم صغير جدًا"

printf '\n[2] توقيع APK\n'
if [ -f "$APKSIGNER" ] && [ -x "$JAVABIN" ]; then
  if "$JAVABIN" -jar "$APKSIGNER" verify --print-certs "$APK" 2>&1 | head -12; then
    ok "التوقيع محقق"
  else
    bad "فشل تحقق التوقيع"
  fi
else
  bad "أدوات التوقيع غير موجودة"
fi

printf '\n[3] محتويات APK\n'
LIST="$(unzip -l "$APK" 2>/dev/null || true)"
for f in classes.dex resources.arsc AndroidManifest.xml assets/index.html assets/css/app.css assets/js/app.js assets/js/core.js assets/js/data.js assets/sources/main.pdf assets/sources/center.pdf assets/sources/basins.pdf assets/sources/sections.csv assets/sources/all_roads.kml assets/sources/build_kmz.py assets/kmz_icons/st_major.png; do
  if printf '%s\n' "$LIST" | grep -qF "$f"; then ok "$f"; else bad "ناقص: $f"; fi
done

printf '\n[4] بيانات البادج\n'
if [ -x "$AAPT" ]; then
  LD_LIBRARY_PATH="$LD" "$AAPT" dump badging "$APK" 2>/dev/null | head -8 || bad "aapt dump badging فشل"
else
  bad "aapt غير موجود"
fi

printf '\n[5] فحص سلامة الملف المضغوط\n'
if unzip -t "$APK" >/dev/null 2>&1; then ok "ZIP سليم"; else bad "ZIP تالف"; fi

exit "$FAILED"
