#!/data/data/com.termux/files/usr/bin/bash
# OpenCode - إصلاح مشكلة اللمس بعد قفل الشاشة
# Samsung Galaxy Tab A7 (SM-T505N) - Android 12
# التشغيل: bash ~/storage/downloads/opencode-touch-fix.sh

set -u
LOG="$HOME/storage/downloads/touch-fix-log.txt"

echo "== 1) تثبيت adb =="
pkg update -y >/dev/null 2>&1 || true
pkg install -y android-tools || {
  echo "فشل تثبيت android-tools. جرّب: pkg install android-tools"
  exit 1
}

echo
echo "== 2) التجهيز =="
echo "افتح: Settings > Developer options > Wireless debugging > Pair device with pairing code"
echo "خلي Termux في Pop-up view فوق نافذة الكود عشان الكود ميتغيرش."
echo
read -r -p "Pairing IP:port (زي 127.0.0.1:41234): " PAIR
adb pair "$PAIR" || {
  echo "الـ pairing فشل. غالبًا الكود اتغير - افتح النافذة تاني وجرب."
  exit 1
}

echo
echo "افتح شاشة Wireless debugging الرئيسية (من غير نافذة الكود) وخد IP:port بتاع الاتصال."
read -r -p "Connect IP:port: " CONN
adb connect "$CONN"
adb devices -l

echo
echo "== 3) القيم القديمة =="
{
  echo "=== BEFORE ==="
  for k in screen_off_timeout auto_adjust_touch screen_off_pocket proximity_sensor surface_palm_touch surface_palm_swipe; do
    printf "%s=" "$k"; adb shell settings get system "$k"
  done
  printf "stay_on_while_plugged_in="; adb shell settings get global stay_on_while_plugged_in
} | tee "$LOG"

echo
echo "== 4) تطبيق الإصلاحات =="
adb shell settings put system screen_off_timeout 2147483647
adb shell settings put global stay_on_while_plugged_in 7
adb shell svc power stayon true
adb shell settings put system auto_adjust_touch 1
adb shell settings put system screen_off_pocket 0

echo
echo "== 5) فحص اللمس =="
{
  echo
  echo "=== INPUT ==="
  adb shell dumpsys input | grep -iE 'himax|touch|proximity|palm' | head -60
  echo
  echo "=== SETTINGS ==="
  for ns in system secure global; do
    echo "--- $ns ---"
    adb shell settings list "$ns" | grep -iE 'touch|sensi|accident|proximity|glove|palm|screen_off' || true
  done
  echo
  echo "=== LOG (آخر 200 سطر) ==="
  adb shell logcat -d -t 800 | grep -iE 'himax|touch|proximity|input.*(error|fail)' | tail -200 || true
  echo
  echo "=== AFTER ==="
  for k in screen_off_timeout auto_adjust_touch screen_off_pocket; do
    printf "%s=" "$k"; adb shell settings get system "$k"
  done
} | tee -a "$LOG"

echo
echo "== 6) ملاحظات =="
echo "السجل محفوظ في: $LOG"
echo "اقفل الشاشة وافتحها وجرّب اللمس. لو المشكلة لسه، ابعتلي ملف السجل ده."
