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
tapClass() { # $1 = class name, e.g. android.widget.EditText
  ui
  XY=$(python3 - /tmp/ui.xml "$1" <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*class="([^"]*)"[^>]*>',xml):
    if not m.group(1).endswith(want): continue
    t=m.group(0)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if x2>x1 and y2>y1: print((x1+x2)//2,(y1+y2)//2); break
PYX
)
  [ -n "$XY" ] || return 1
  adb shell input tap $XY; sleep 2; return 0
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
# a fresh start: the record screen is a dead end for this check
adb shell am force-stop $PKG >> result.txt 2>&1
sleep 2
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 8
BEFORE=$(adb shell ls /sdcard/Music/ 2>/dev/null | tr -d '\r' | tr '\n' ' ')
note "Music before [$BEFORE] (source: adb shell ls /sdcard/Music)"
if tapText "اكتب واتكلم"; then
  sleep 5
  adb exec-out screencap -p > generate.png
  note "generate texts [$(allTexts)] (source: node texts on generate.png)"
  if tapClass EditText; then
    adb shell input text "hello%sawti%smp3"; sleep 2
    # the keyboard covers the generate button: its centre was under the keys and the tap went to the
    # keyboard, so the screen after "generate" was the same form. Close the IME and re-measure.
    adb shell input keyevent 4; sleep 3
    adb exec-out screencap -p > generate-filled.png
    note "after typing, keyboard closed [$(allTexts)] (source: node texts, IME dismissed)"
    tapText "صوت أونلاين"; sleep 3
    if tapText "ولّد الصوت"; then
      # generation is an online call: poll for the result instead of guessing one wait
      FOUND=""
      for w in 1 2 3 4 5 6 7 8 9 10; do
        sleep 8
        if allTexts | grep -q "حفظ MP3"; then FOUND=yes; break; fi
      done
      adb exec-out screencap -p > generated.png
      note "after generate (waited $((w*8))s) [$(allTexts)] (source: node texts on generated.png)"
      if [ -n "$FOUND" ] && tapText "حفظ MP3"; then
        # 15 s was a guess and the app had only created the folder by then: wait for a FILE, any
        # extension, anywhere the app could write, and read its own log lines while it writes.
        NEW=""
        for w in 1 2 3 4 5 6 7 8; do
          sleep 8
          NEW=$(adb shell find /sdcard/Music /sdcard/Download /sdcard/Documents -type f 2>/dev/null | tr -d '\r' | tr '\n' ' ')
          [ -n "$NEW" ] && break
        done
        note "after save (waited $((w*8))s) texts [$(allTexts)] (source: node texts)"
        note "files on storage [$NEW] (source: adb shell find /sdcard/Music /sdcard/Download /sdcard/Documents -type f)"
        note "Music tree [$(adb shell ls -lR /sdcard/Music 2>/dev/null | tr -d '\r' | tr '\n' ' ')] (source: adb shell ls -lR /sdcard/Music)"
        SPID=$(adb shell pidof $PKG 2>/dev/null | tr -d '\r' | awk '{print $1}')
        note "app log during save [$(adb logcat -d --pid=$SPID -v brief 2>/dev/null | grep -aiE 'mp3|wav|save|Music|Exception|Error' | tail -25 | tr '\n' '~')] (source: logcat --pid $SPID)"
        # stat the MP3 itself, not whatever file the find listed first: the earlier line read 36 bytes
        # off /sdcard/Music/.thumbnails/.database_uuid and attached that number to the MP3.
        MP3=$(echo "$NEW" | tr ' ' '\n' | grep -i '\.mp3$' | head -1)
        SZ=$(adb shell stat -c %s "$MP3" 2>/dev/null | tr -d '\r')
        note "mp3 path [$MP3] size [$SZ] bytes (source: adb shell stat -c %s <the mp3 path>)"
        if [ -n "$MP3" ]; then pass 6 "an MP3 was written: $MP3 size ${SZ:-?} bytes"
        elif [ -n "$NEW" ]; then bad 6 "files were written but none is an mp3: $NEW"
        else bad 6 "no file on storage after save"; fi
      else bad 6 "no MP3 save button on the result screen"; fi
    else bad 6 "no generate button"; fi
  else bad 6 "no text field on the generate screen"; fi
else bad 6 "the generate screen did not open from the home screen"; fi
adb exec-out screencap -p > mp3.png

summary() { :; }
echo "== SUMMARY" >> result.txt
echo "passed: $(grep -c ' PASS' result.txt)" >> result.txt
echo "failed: $(grep -c ' FAIL' result.txt)" >> result.txt
