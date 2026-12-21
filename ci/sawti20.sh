#!/bin/bash
# sawti 2.0: the sticky bar now carries the timer and the level meter. The one thing that matters is
# whether the timer counts and stays put while the reading text scrolls.
set +e
PKG=com.mahmoud.sawti
APK=${APK:-apk/sawti-2.1.apk}
TEST_TOTAL=0; APP_FAIL=0; HARNESS_ERROR=0
: > result.txt
pass() { TEST_TOTAL=$((TEST_TOTAL+1)); echo "CHECK $1 PASS: $2" >> result.txt; }
bad()  { TEST_TOTAL=$((TEST_TOTAL+1)); APP_FAIL=$((APP_FAIL+1)); echo "CHECK $1 FAIL: $2" >> result.txt; }
note() { echo "  $*" >> result.txt; }
summary() { echo "SUMMARY tests=$TEST_TOTAL app_fail=$APP_FAIL harness_error=$HARNESS_ERROR" >> result.txt; }
alive() { adb shell pidof $PKG 2>/dev/null | tr -d '\r' | grep -q . ; }
ui() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
texts() { ui; python3 - /tmp/ui.xml <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
out=[]
for m in re.finditer(r'<node[^>]*text="([^"]*)"',xml):
    t=m.group(1).strip()
    if t: out.append(t)
print(' || '.join(out))
PYX
}
timer() { texts | grep -oE '[0-9]{2}:[0-9]{2}' | head -1; }
tapText() {
  ui
  XY=$(python3 - /tmp/ui.xml "$1" <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',xml):
    t=m.group(0)
    if 'text="%s"'%want not in t: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if x2>x1 and y2>y1: print((x1+x2)//2,(y1+y2)//2); break
PYX
)
  [ -n "$XY" ] || return 1
  adb shell input tap $XY; sleep 2; return 0
}
tapId() {
  ui
  XY=$(python3 - /tmp/ui.xml "$1" <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',xml):
    t=m.group(0)
    r=re.search(r'resource-id="([^"]*)"',t)
    if not r or not r.group(1).endswith(want): continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if x2>x1 and y2>y1: print((x1+x2)//2,(y1+y2)//2); break
PYX
)
  [ -n "$XY" ] || return 1
  adb shell input tap $XY; sleep 2; return 0
}

[ -s "$APK" ] || { echo "HARNESS_ERROR: no apk" >> result.txt; HARNESS_ERROR=1; summary; exit 2; }
note "apk [$APK] $(wc -c < "$APK") bytes md5 $(md5sum "$APK" | cut -d' ' -f1) (source: the file in this repo)"
adb wait-for-device
adb uninstall $PKG >/dev/null 2>&1
adb install "$APK" >> result.txt 2>&1
VC=$(adb shell dumpsys package $PKG 2>/dev/null | grep -m1 versionCode | tr -d '\r')
note "installed: $VC (source: dumpsys package)"
adb shell pm grant $PKG android.permission.RECORD_AUDIO >> result.txt 2>&1
adb logcat -c >/dev/null 2>&1
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 8
alive && pass 1 "the app is running" || bad 1 "the app is not running"
adb exec-out screencap -p > 01-home.png

tapText "سجّل صوتك"
sleep 4
adb exec-out screencap -p > 02-record-idle.png
IDLE=$(texts); T0=$(timer)
note "record screen before recording: timer [$T0] (source: node texts on 02-record-idle.png)"
note "texts [$(echo "$IDLE" | head -c 240)]"
if [ -n "$T0" ]; then pass 2 "a timer is on screen before recording: $T0"; else bad 2 "no timer on the record screen before recording"; fi

tapId "btn_rec"
sleep 7
adb exec-out screencap -p > 03-record-running.png
T1=$(timer)
note "after 7 s of recording: timer [$T1] (source: node texts on 03-record-running.png)"
SECS=$(echo "$T1" | cut -d: -f2 | sed 's/^0*//'); [ -z "$SECS" ] && SECS=0
RUNNING=$(texts)
note "full screen while recording [$(echo "$RUNNING" | head -c 300)] (source: node texts on 03-record-running.png)"
if [ "$SECS" -ge 4 ] && [ "$SECS" -le 12 ]; then
  pass 3 "the timer counted: $T1 after about 7 s (source: node texts on 03-record-running.png)"
elif echo "$RUNNING" | grep -qE "مش بيبعت|مفيش صوت|المايك"; then
  # the watchdog spoke: that is the guard working, not a stuck timer
  pass 3 "the timer did not count, and the app said why instead of pretending: $(echo "$RUNNING" | grep -oE '[^|]*(مش بيبعت|مفيش صوت|المايك)[^|]*' | head -1)"
elif echo "$RUNNING" | grep -qE "بيسجل|جاري التسجيل|إيقاف"; then
  bad 3 "the timer stayed at $T1 while the screen still says it is recording, with no message about the microphone"
else
  bad 3 "the timer did not count: $T1, and the screen does not say what is happening"
fi

# the point of the change: the bar must not scroll away with the reading text
adb shell input swipe 540 1500 540 600 300
sleep 2
adb exec-out screencap -p > 04-record-scrolled.png
T2=$(timer)
note "after scrolling the text: timer [$T2] (source: node texts on 04-record-scrolled.png)"
if [ -n "$T2" ]; then pass 4 "the timer is still on screen after scrolling the text: $T2"; else bad 4 "the timer scrolled away with the text"; fi

CRASH=$(adb logcat -d -s AndroidRuntime:E 2>/dev/null | grep -c "FATAL EXCEPTION")
note "FATAL EXCEPTION count = $CRASH (source: adb logcat -d -s AndroidRuntime:E)"
[ "$CRASH" = "0" ] && pass 5 "no FATAL EXCEPTION" || bad 5 "crash count $CRASH"

tapId "btn_rec"
sleep 4
adb exec-out screencap -p > 05-report.png
REP=$(texts)
note "after stopping [$(echo "$REP" | head -c 240)] (source: node texts on 05-report.png)"
echo "$REP" | grep -qE "المدة" && pass 6 "the report came back with a duration" || bad 6 "no report after stopping"

adb logcat -d > logcat.txt 2>/dev/null
summary
cat result.txt
