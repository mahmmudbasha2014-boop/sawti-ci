#!/bin/bash
# sawti 1.7 on a real emulator: the screens main asked for, as screenshots, plus the rule that the
# clean screen must not print a confident echo number, plus whether an MP3 actually lands on storage.
set +e
PKG=com.mahmoud.sawti
: > result.txt
pass() { echo "CHECK $1 PASS: $2" >> result.txt; }
bad()  { echo "CHECK $1 FAIL: $2" >> result.txt; adb exec-out screencap -p > "fail-$1.png"; }
note() { echo "  $*" >> result.txt; }
alive() { adb shell pidof $PKG 2>/dev/null | tr -d '\r' | grep -q . ; }
ui() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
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
allTexts() {
  ui
  python3 - /tmp/ui.xml <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
out=[]
for m in re.finditer(r'<node[^>]*text="([^"]*)"',xml):
    t=m.group(1).strip()
    if t: out.append(t)
print(' || '.join(out))
PYX
}
scrollTo() { for i in 1 2 3 4; do tapId "$1" >/dev/null 2>&1 && return 0; adb shell input swipe 540 1700 540 800 300; sleep 2; done; return 1; }

adb wait-for-device
for s in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global $s 0; done
note "device $(adb shell getprop ro.product.model | tr -d '\r') api $(adb shell getprop ro.build.version.sdk | tr -d '\r')"
adb install -r build/sawti-1.7.apk >> result.txt 2>&1
adb shell pm grant $PKG android.permission.RECORD_AUDIO >> result.txt 2>&1
adb shell am force-stop $PKG; adb logcat -c

echo "== CHECK 1: the home screen" >> result.txt
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 10
adb exec-out screencap -p > home.png
HOME=$(allTexts)
echo "home texts [$HOME]" >> result.txt
case "$HOME" in
  *"سجّل"*) pass 1 "the home screen is up; screenshot home.png; source=<node texts: $HOME>" ;;
  *) bad 1 "the home screen did not come up; texts [$HOME]" ;;
esac

echo "== CHECK 2: record 15 s" >> result.txt
# the home screen is the way in: «تسجيل جديد» opens the recording screen
tapText "تسجيل جديد" || adb shell am start -n $PKG/.RecordActivity >> result.txt 2>&1
sleep 5
adb exec-out screencap -p > record-screen.png
note "record screen texts [$(allTexts)] (source: node texts on record-screen.png)"
if scrollTo btn_rec; then
  sleep 1
  adb exec-out screencap -p > record-before.png
  tapId btn_rec
  sleep 6
  adb exec-out screencap -p > record.png
  TIMER=$(allTexts | grep -o '[0-9][0-9]:[0-9][0-9]' | head -1)
  note "timer while recording [$TIMER] (source: node texts on record.png)"
  sleep 10
  tapId btn_rec
  sleep 4
  adb exec-out screencap -p > report.png
  REP=$(allTexts)
  echo "report texts [$REP]" >> result.txt
  case "$REP" in
    *"المدة"*|*"وضوح"*) pass 2 "recorded and the report came back; screenshots record.png and report.png; source=<node texts: $REP>" ;;
    *) bad 2 "no report after recording; texts [$REP]" ;;
  esac
else bad 2 "no record button"; fi

echo "== CHECK 3: the clean screen" >> result.txt
if tapId btn_clean; then
  sleep 8
  adb exec-out screencap -p > clean.png
  CLEAN=$(allTexts)
  echo "clean texts [$CLEAN]" >> result.txt
  pass 3 "the clean screen answered; screenshot clean.png; source=<node texts: $CLEAN>"
else bad 3 "no clean button"; fi

echo "== CHECK 4: no confident echo number without confidence" >> result.txt
# the confident wording is «في صدى في الأوضة (تقدير 0.xx ثانية)»; the honest ones are
# «تقدير تقريبي» or «مقدرتش أحدد رقمه بدقة» or «مش قادر أقيسه»
CONFIDENT=0
case "$CLEAN$REP" in *"(تقدير "*) CONFIDENT=1 ;; esac
case "$CLEAN$REP" in *"تقدير تقريبي"*|*"مقدرتش أحدد رقمه"*|*"مش قادر أقيسه"*) CONFIDENT=0 ;; esac
if [ "$CONFIDENT" = "1" ]; then
  bad 4 "a confident echo number was printed on this recording; source=<node texts: $CLEAN$REP>"
else
  pass 4 "no confident echo number; source=<node texts: $CLEAN$REP>"
fi

echo "== CHECK 5: zero crashes" >> result.txt
CRASHES=$(adb logcat -d -b crash 2>/dev/null | grep -c "FATAL EXCEPTION")
note "FATAL EXCEPTION count [$CRASHES] (source: adb logcat -d -b crash)"
adb logcat -d -b crash 2>/dev/null | tail -40 >> result.txt
if [ "$CRASHES" = "0" ] && alive; then pass 5 "no crash and the app is alive; source=<logcat crash buffer, pidof $PKG>"
else bad 5 "crash or the app is gone"; fi

echo "== CHECK 6: MP3 lands on storage" >> result.txt
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 4
BEFORE=$(adb shell ls /sdcard/Music/ 2>/dev/null | tr -d '\r' | tr '\n' ' ')
note "Music before [$BEFORE] (source: adb shell ls /sdcard/Music)"
tapText "اكتب واتكلم" && sleep 5
adb exec-out screencap -p > generate.png
# a Latin sample: adb drops Arabic from input text, so the field gets Latin and the app still speaks it
adb shell input tap 540 700; sleep 2
adb shell input text "hello%stest"; sleep 2
adb shell input keyevent 4; sleep 2
tapText "صوت أونلاين" && sleep 3
tapText "ولّد الصوت" && sleep 25
adb exec-out screencap -p > generated.png
if tapText "حفظ MP3"; then
  sleep 12
  AFTER=$(adb shell ls -l /sdcard/Music/ 2>/dev/null | tr -d '\r' | tr '\n' ' ')
  note "Music after [$AFTER] (source: adb shell ls -l /sdcard/Music)"
  NEW=$(adb shell find /sdcard -name "*.mp3" -newer /sdcard/ui.xml 2>/dev/null | head -3 | tr -d '\r' | tr '\n' ' ')
  note "new mp3 files [$NEW] (source: adb shell find /sdcard -name *.mp3)"
  if [ -n "$NEW" ]; then pass 6 "an MP3 was written: $NEW"
  else bad 6 "no new mp3 on storage after save"; fi
else bad 6 "no MP3 save button on the result screen"; fi
adb exec-out screencap -p > mp3.png

summary() { :; }
echo "== SUMMARY" >> result.txt
echo "passed: $(grep -c ' PASS' result.txt)" >> result.txt
echo "failed: $(grep -c ' FAIL' result.txt)" >> result.txt
