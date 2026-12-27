#!/bin/bash
# تجربة التحديث على هاتف أندرويد افتراضي: النسخة القديمة 1.1 ثم 1.2 فوقها، والفتح والرجوع والدوران وانقطاع الإنترنت
P=com.almaateeq.glow; A="$1"; OLD="$2"; mkdir -p shots
snap(){ adb exec-out screencap -p > shots/$1.png; }
img(){ convert shots/$1.png -resize 240x -quality 40 shots/$1.jpg && echo "IMG $1 $(base64 -w0 shots/$1.jpg)"; }
top(){ adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity' | tr -d '\r' | cut -c1-110; }
echo "R sdk $(adb shell getprop ro.build.version.sdk)"
adb install -r "$OLD" | tail -1; echo "R old $(adb shell dumpsys package $P | grep -m1 versionName)"
adb install -r "$A" 2>&1 | tail -1; echo "R new $(adb shell dumpsys package $P | grep -m1 versionName)"
adb logcat -c; adb shell am start -W -n $P/.MainActivity | grep -E 'Status|TotalTime'; sleep 10; echo "R open $(top)"; snap 1-open
img 1-open
adb shell input swipe 500 1300 500 500 300; sleep 2; snap 2-scroll
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 5; echo "R rotated $(top)"; snap 3-land; img 3-land
adb shell settings put system user_rotation 0; sleep 4; snap 4-back-portrait
adb shell input keyevent 4; sleep 3; echo "R after-back $(top)"
adb shell am start -n $P/.MainActivity > /dev/null; sleep 4; echo "R reopened $(top)"
adb shell am force-stop $P; adb shell svc wifi disable; adb shell svc data disable; sleep 4
adb shell am start -n $P/.MainActivity > /dev/null; sleep 12; echo "R offline $(top)"; snap 5-offline; img 5-offline
echo "R crashes $(adb logcat -d | grep -c 'FATAL EXCEPTION')"; adb logcat -d | grep -A12 'FATAL EXCEPTION' | head -30
adb logcat -d | grep -i 'chromium' | grep -iE 'console|error' | head -12
exit 0
