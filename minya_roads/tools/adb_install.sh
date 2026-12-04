#!/usr/bin/env bash
# تثبيت APK على تابلت Samsung SM-T505N عبر Wireless debugging
# الاستخدام: ./tools/adb_install.sh 100.99.111.2:35941
# أو: ADB_TARGET=IP:PORT ./tools/adb_install.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APK="$ROOT/build/MinyaRoads.apk"
ADB="$(command -v adb || true)"
TARGET="${1:-${ADB_TARGET:-}}"
TARGETFILE="$ROOT/build/adb_target"
if [ -z "$TARGET" ] && [ -f "$TARGETFILE" ]; then
  TARGET="$(tr -d '\r\n ' < "$TARGETFILE")"
fi

msg() { printf '\033[1;36m[ADB]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[ -n "$ADB" ] || die "adb غير موجود في PATH"
[ -f "$APK" ] || die "APK غير موجود: $APK — شغّل ./build.sh الأول"

if [ -z "$TARGET" ]; then
  warn "لم يتم إعطاء IP:Port. جرّب العناوين القديمة بسرعة..."
  for old in 100.99.111.2:35941 100.99.111.2:34125 100.99.111.2:5555; do
    msg "تجربة $old"
    timeout 6 "$ADB" connect "$old" 2>/dev/null || true
  done
  "$ADB" devices -l || true
  cat <<'EOF'

===========================================================
لازم تديني IP:Port الحالي من التابلت:
  1) الإعدادات ← خيارات المطوّر ← تصحيح لاسلكي (Wireless debugging)
  2) افتح "ربط الجهاز برمز QR أو زوج" وادخل الرمز/الدبوس لو طُلب
  3) تحت "تصحيح لاسلكي" هتلاقي سطر زي: 192.168.1.15:37377
  4)abi شغّل: ./tools/adb_install.sh 192.168.1.15:37377

أو اكتبه لي وأنا أعمل التثبيت هنا.
===========================================================
EOF
  exit 2
fi

msg "الاتصال بـ $TARGET"
timeout 12 "$ADB" connect "$TARGET" || true
sleep 2

DEVICES="$("$ADB" devices | awk '/\tdevice$/ {print $1}')"
[ -n "$DEVICES" ] || die "مفيش جهاز متصل. تأكد إن IP:Port صح والتصحيح اللاسلكي مفتوح."

#فضّل التابلت المعروف لو موجود، وإلا خد أول جهاز
DEV="$TARGET"
if printf '%s\n' "$DEVICES" | grep -q "^$TARGET$"; then
  DEV="$TARGET"
else
  DEV="$(printf '%s\n' "$DEVICES" | head -1)"
fi

MODEL="$("$ADB" -s "$DEV" shell getprop ro.product.model 2>/dev/null | tr -d '\r' || true)"
msg "الجهاز: $DEV | الموديل: ${MODEL:-غير معروف}"
if [ -n "$MODEL" ] && [ "$MODEL" != "SM-T505N" ]; then
  warn "الموديل مش SM-T505N — هكمل بس راجع الجهاز."
fi

msg "تثبيت $APK ($(du -h "$APK" | cut -f1))"
"$ADB" -s "$DEV" install -r -d "$APK"

msg "تشغيل التطبيق"
"$ADB" -s "$DEV" shell am force-stop com.minya.roads || true
"$ADB" -s "$DEV" shell am start -n com.minya.roads/.MainActivity

"$ADB" -s "$DEV" logcat -c || true
sleep 4
ERRS="$("$ADB" -s "$DEV" logcat -d -t 300 2>/dev/null | grep -E 'AndroidRuntime|FATAL EXCEPTION|MinyaRoads.*(Error|Exception)' || true)"
if [ -n "$ERRS" ]; then
  warn "أخطاء في اللوج:"
  printf '%s\n' "$ERRS" | head -40
else
  msg "لا توجد أخطاء FATAL في اللوج. التطبيق جاهز على التابلت ✅"
fi
