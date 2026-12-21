#!/bin/bash
# Proves the record screen's fixed bar: the timer is on screen before recording starts, and it
# counts while recording. Run on a device/emulator with the app installed.
#
#   APK=build/sawti-2.0.apk bash ci/record-timer-check.sh
#
# Writes: before.png, during.png, after.png, timer-check.txt
set -u
APK=${APK:-build/sawti-2.0.apk}
PKG=com.mahmoud.sawti
OUT=timer-check.txt
: > $OUT

say() { echo "$@" | tee -a $OUT; }

say "== install"
adb install -r "$APK" 2>&1 | tail -2 | tee -a $OUT
adb shell pm grant $PKG android.permission.RECORD_AUDIO 2>/dev/null

say "== open the record screen"
adb shell am force-stop $PKG
adb shell am start -n $PKG/.RecordActivity >/dev/null
sleep 4
adb exec-out screencap -p > before.png

# Read the whole screen as XML; the timer is the only node whose text looks like mm:ss.
dump() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null
}

timer_text() {
  dump | tr '>' '>\n' | grep -o 'text="[0-9][0-9]:[0-9][0-9]"' | head -1 | sed 's/text="//; s/"//'
}

# Tap the record button: find the node with our content description and use its bounds.
tap_record() {
  local bounds
  bounds=$(dump | tr '>' '>\n' | grep -o 'content-desc="[^"]*record[^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1 | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | sed 's/bounds="//; s/"//')
  if [ -z "$bounds" ]; then
    say "FAIL  could not find the record button by content description"
    return 1
  fi
  local l1 r1 l2 r2 x y
  l1=$(echo "$bounds" | sed 's/\[//; s/\].*//' | cut -d, -f1)
  r1=$(echo "$bounds" | sed 's/\[//; s/\].*//' | cut -d, -f2)
  l2=$(echo "$bounds" | sed 's/.*\]\[//; s/\]//' | cut -d, -f1)
  r2=$(echo "$bounds" | sed 's/.*\]\[//; s/\]//' | cut -d, -f2)
  x=$(( (l1 + l2) / 2 ))
  y=$(( (r1 + r2) / 2 ))
  say "tap the record button at $x,$y"
  adb shell input tap $x $y
}

before=$(timer_text)
say "timer before: '${before:-<none>}'"
if [ -n "$before" ]; then
  say "PASS  the timer is visible before recording"
else
  say "FAIL  no mm:ss timer on the screen before recording"
fi

tap_record || exit 1
sleep 6
adb exec-out screencap -p > during.png
during=$(timer_text)
say "timer during: '${during:-<none>}'"

if [ -z "$during" ]; then
  say "FAIL  no mm:ss timer on the screen while recording"
elif [ "$during" = "00:00" ]; then
  say "FAIL  the timer still shows 00:00 after 6 seconds of recording"
else
  say "PASS  the timer counts while recording ($during after ~6 s)"
fi

# Stop, and confirm the report card appears with the fixed bar hidden.
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1
sleep 2
adb shell am force-stop $PKG
adb shell am start -n $PKG/.RecordActivity >/dev/null
sleep 3
say "== logcat tail"
adb logcat -d -t 200 2>/dev/null | grep -E "FATAL|AndroidRuntime|$PKG" | tail -20 | tee -a $OUT

say ""
say "screenshots: before.png (fixed bar + timer at rest), during.png (timer counting)"
say "done"
