#!/bin/bash
# Proves the record screen's fixed bar on a real device: the timer is on screen before recording,
# it counts while recording, and it stays in the same place when the page scrolls under it.
#
#   APK=apk/sawti-2.1.apk bash ci/record-timer-check.sh
#
# Writes: 01-home.png 02-record-idle.png 03-record-running.png 04-record-scrolled.png 05-report.png
#         timer-check.txt (checks and a SUMMARY line)
#
# Two things this harness got wrong before and must not get wrong again:
#  * RecordActivity is exported="false", so `am start -n` cannot open it: the app is opened from the
#    launcher and the record button on the home screen is tapped instead.
#  * The record button is an ImageButton with only a content description, so it is found by
#    resource-id (com.mahmoud.sawti:id/btn_rec), never by text.
set -u
APK=${APK:-apk/sawti-2.1.apk}
PKG=com.mahmoud.sawti
OUT=timer-check.txt
: > $OUT
TESTS=0; APP_FAIL=0; HARNESS_ERROR=0
say() { echo "$@" | tee -a $OUT; }
pass() { TESTS=$((TESTS+1)); say "PASS  $1"; }
fail() { TESTS=$((TESTS+1)); APP_FAIL=$((APP_FAIL+1)); say "FAIL  $1"; }
herr() { HARNESS_ERROR=$((HARNESS_ERROR+1)); say "HARNESS_ERROR  $1"; }
summary() { say "SUMMARY tests=$TESTS app_fail=$APP_FAIL harness_error=$HARNESS_ERROR"; }

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml 2>/dev/null > /tmp/ui.xml; }
node() {  # node <resource-id> <field: text|bounds>
  python3 - "$1" "$2" /tmp/ui.xml <<'PY'
import re,sys
want,field,path=sys.argv[1],sys.argv[2],sys.argv[3]
x=open(path,encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    if 'resource-id="%s"'%want in t:
        if field=='text':
            g=re.search(r'text="([^"]*)"',t); print(g.group(1) if g else '')
        elif field=='bounds':
            g=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
            print(' '.join(g.groups()) if g else '')
        else:
            print('?')
        break
PY
}
# The accessibility tree is not trustworthy for this label: it kept reporting 00:00 while the screen
# clearly showed 00:06 and 00:10. So the timer is read from the pixels of its own rectangle instead.
# `adb exec-out screencap` (no -p) is a 12-byte header (w, h, format) followed by raw RGBA.
region_hash() {  # region_hash x1 y1 x2 y2 -> md5 of that rectangle of the live screen
  adb exec-out screencap > /tmp/raw.bin 2>/dev/null || { echo "none"; return; }
  python3 - "$1" "$2" "$3" "$4" <<'PYH'
import hashlib,sys,struct
x1,y1,x2,y2=map(int,sys.argv[1:5])
d=open('/tmp/raw.bin','rb').read()
w,h,f=struct.unpack('<III', d[:12])
px=d[12:]
bpp=4
hsh=hashlib.md5()
for y in range(max(0,y1),min(h,y2)):
    row=px[(y*w+x1)*bpp:(y*w+x2)*bpp]
    hsh.update(row)
print(hsh.hexdigest()[:12])
PYH
}

id_of() { echo "$PKG:id/$1"; }
tap_id() {  # tap the centre of a node found by resource-id
  local b x y
  b=$(node "$(id_of "$1")" bounds)
  if [ -z "$b" ]; then return 1; fi
  set -- $b
  x=$(( ($1 + $3) / 2 )); y=$(( ($2 + $4) / 2 ))
  say "tap $(id_of "$1") at $x,$y" 2>/dev/null || true
  adb shell input tap $x $y
  return 0
}

say "== install"
adb install -r "$APK" 2>&1 | tail -2 | tee -a $OUT
adb shell pm grant $PKG android.permission.RECORD_AUDIO 2>/dev/null
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1

say "== open the app from the launcher"
adb shell am force-stop $PKG
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 5
adb exec-out screencap -p > 01-home.png
dump
# The home screen's way in is a text button with its own id; the record screen's start/stop is the
# ImageButton btn_rec. They are different ids, and the first run of this harness used the wrong one.
if [ -z "$(node "$(id_of btn_record)" bounds)" ]; then
  herr "the home screen has no record button to tap"
  summary; exit 2
fi
tap_id btn_record >/dev/null || { herr "could not tap the record button on the home screen"; summary; exit 2; }
sleep 4
adb exec-out screencap -p > 02-record-idle.png
dump

TIMER_ID=$(id_of timer)
before=$(node "$TIMER_ID" text)
bb=$(node "$TIMER_ID" bounds)
if [ -z "$bb" ]; then
  herr "the record screen did not open (no timer node)"
  summary; exit 2
fi
if [ -n "$before" ]; then pass "the timer is on screen before recording ($before)"; else fail "no timer text before recording"; fi
if [ "$before" = "00:00" ]; then pass "the timer starts at 00:00"; else fail "the timer starts at '${before:-<none>}' instead of 00:00"; fi

say "== start recording"
set -- $bb
idle_hash=$(region_hash "$1" "$2" "$3" "$4")
tap_id btn_rec >/dev/null || herr "could not tap the record button to start"
sleep 7
adb exec-out screencap -p > 03-record-running.png
set -- $bb
run_hash=$(region_hash "$1" "$2" "$3" "$4")
sleep 4
run_hash2=$(region_hash "$1" "$2" "$3" "$4")
say "  timer pixels: idle $idle_hash, at ~7 s $run_hash, at ~11 s $run_hash2 (source: raw screencap of the timer rectangle $bb)"
if [ "$run_hash" = "none" ] || [ "$idle_hash" = "none" ]; then
  herr "could not read the screen pixels"
elif [ "$run_hash" != "$idle_hash" ] && [ "$run_hash2" != "$run_hash" ]; then
  pass "the timer counts while recording (its pixels change at ~7 s and again at ~11 s)"
else
  fail "the timer did not change on screen while recording (idle $idle_hash, 7 s $run_hash, 11 s $run_hash2)"
fi
hint=$(node "$(id_of hint)" text)
say "  hint on the bar: '${hint:-<none>}' (source: node text on 03-record-running.png)"

say "== scroll the page under the bar"
adb shell input swipe 540 900 540 400 400 >/dev/null 2>&1
sleep 2
adb exec-out screencap -p > 04-record-scrolled.png
ab=$(node "$TIMER_ID" bounds)
if [ "$ab" = "$bb" ]; then pass "the timer bar did not move when the page scrolled (bounds $ab)"; else fail "the timer moved on scroll: before [$bb] after [$ab]"; fi
set -- $bb
scroll_hash=$(region_hash "$1" "$2" "$3" "$4")
say "  timer pixels after the scroll: $scroll_hash (was $run_hash2)"
if [ "$scroll_hash" = "none" ]; then
  herr "could not read the screen pixels after the scroll"
elif [ "$scroll_hash" = "$run_hash2" ]; then
  fail "the timer froze on screen while the page scrolled ($scroll_hash)"
else
  pass "the timer kept counting through the scroll (pixels $run_hash2 -> $scroll_hash)"
fi

say "== stop and read the report"
tap_id btn_rec >/dev/null || herr "could not tap the record button to stop"
sleep 4
adb exec-out screencap -p > 05-report.png
dump
title=$(node "$(id_of report_title)" text)
body=$(node "$(id_of report_body)" text)
if [ -n "$title" ]; then
  pass "the report card appeared: ${title} / ${body}"
else
  fail "no report card after stopping"
fi
say "SUMMARY tests=$TESTS app_fail=$APP_FAIL harness_error=$HARNESS_ERROR"
if [ "$APP_FAIL" -gt 0 ] || [ "$HARNESS_ERROR" -gt 0 ]; then exit 1; fi
exit 0
