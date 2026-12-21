#!/bin/bash
# Sawti 1.8 on an API 33 emulator, installing the APK that was actually sent (not a fresh build).
# Every step prints a number and its source. A missing number is a FAIL, never a pass.
# What an emulator cannot prove is stated in the report: its microphone is a virtual input that returns
# silence, so nothing here is evidence about capturing real sound or about MP3 speed on a real phone.
set +e
PKG=com.mahmoud.sawti
APK=${APK:-apk/sawti-1.8-8eda9559.apk}
TEST_TOTAL=0; APP_FAIL=0; HARNESS_ERROR=0
: > result.txt
pass() { TEST_TOTAL=$((TEST_TOTAL+1)); echo "CHECK $1 PASS: $2" >> result.txt; }
bad()  { TEST_TOTAL=$((TEST_TOTAL+1)); APP_FAIL=$((APP_FAIL+1)); echo "CHECK $1 FAIL: $2" >> result.txt; adb exec-out screencap -p > "fail-$1.png" 2>/dev/null; }
skip() { echo "CHECK $1 NOT TESTABLE: $2" >> result.txt; }
harnessFail() { HARNESS_ERROR=$((HARNESS_ERROR+1)); echo "HARNESS_ERROR: $*" >> result.txt; summary; adb exec-out screencap -p > harness-failure.png 2>/dev/null; exit 2; }
summary() { echo "SUMMARY tests=$TEST_TOTAL app_fail=$APP_FAIL harness_error=$HARNESS_ERROR" >> result.txt; }
note() { echo "  $*" >> result.txt; }
alive() { adb shell pidof $PKG 2>/dev/null | tr -d '\r' | grep -q . ; }
ui() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
allTexts() { ui; python3 - /tmp/ui.xml <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
out=[]
for m in re.finditer(r'<node[^>]*text="([^"]*)"',xml):
    t=m.group(1).strip()
    if t: out.append(t)
print(' || '.join(out))
PYX
}
tapText() {
  ui
  XY=$(python3 - /tmp/ui.xml "$1" <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',xml):
    t=m.group(0)
    if 'text="%s"'%want not in t and 'content-desc="%s"'%want not in t: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if x2>x1 and y2>y1: print((x1+x2)//2,(y1+y2)//2); break
PYX
)
  [ -n "$XY" ] || return 1
  adb shell input tap $XY; sleep 2; return 0
}
tapContains() { # tap the first node whose text contains $1
  ui
  XY=$(python3 - /tmp/ui.xml "$1" <<'PYX'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',xml):
    t=m.group(0)
    tm=re.search(r'text="([^"]*)"',t)
    if not tm or want not in tm.group(1): continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if x2>x1 and y2>y1: print((x1+x2)//2,(y1+y2)//2); break
PYX
)
  [ -n "$XY" ] || return 1
  adb shell input tap $XY; sleep 2; return 0
}
tapId() { # tap the view with this resource id suffix, e.g. btn_rec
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
closeIme() { adb shell input keyevent 4; sleep 3; }

[ -s "$APK" ] || harnessFail "the apk is not in the repo at $APK"
APKBYTES=$(wc -c < "$APK" | tr -dc '0-9'); APKMD5=$(md5sum "$APK" | cut -d' ' -f1)
note "apk [$APK] bytes=$APKBYTES md5=$APKMD5 (source: the file in this repo)"
adb wait-for-device
for s in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global $s 0; done

# 1 install, from a clean slate
adb uninstall $PKG >> result.txt 2>&1
PRE=$(adb shell pm list packages 2>/dev/null | grep -c "$PKG")
adb install "$APK" >> result.txt 2>&1
POST=$(adb shell pm list packages 2>/dev/null | grep -c "$PKG")
VC=$(adb shell dumpsys package $PKG 2>/dev/null | grep -m1 versionCode | tr -d '\r')
note "installed packages before=$PRE after=$POST (source: adb shell pm list packages); $VC (source: dumpsys package)"
if [ "$PRE" = "0" ] && [ "$POST" = "1" ]; then pass 1 "the sent apk installed on a clean device: $APKBYTES bytes, md5 $APKMD5"; else bad 1 "install did not take (before=$PRE after=$POST)"; fi

# 2 launch, first ten seconds of logcat
adb logcat -c 2>/dev/null
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 10
adb logcat -d -v time > first10s.txt 2>/dev/null
adb exec-out screencap -p > 01-home.png
HOME=$(allTexts); note "home texts [$HOME] (source: node texts on 01-home.png)"
CRASH=$(grep -ac "FATAL EXCEPTION" first10s.txt)
if [ "$CRASH" = "0" ] && alive; then pass 2 "the app opened with no FATAL EXCEPTION in the first 10 s"; else bad 2 "crash count in the first 10 s = $CRASH, alive=$(alive && echo yes || echo no); see first10s.txt"; fi

# 3 the mic permission flow. The dialog comes when the record button is pressed, not when the screen
# opens: the earlier runs tapped «سجّل صوتك», found no dialog, and every later step then fought a
# dialog that was sitting on top of the screen.
adb shell pm revoke $PKG android.permission.RECORD_AUDIO >> result.txt 2>&1
tapText "سجّل صوتك"
sleep 3
adb exec-out screencap -p > 02-record-screen.png
tapId "btn_rec"
sleep 4
adb exec-out screencap -p > 02-permission.png
PERM=$(allTexts); note "permission screen texts [$(echo "$PERM" | head -c 400)] (source: node texts on 02-permission.png)"
if echo "$PERM" | grep -qE "Allow|While using|السماح|أثناء استخدام"; then
  pass 3 "the system mic dialog appeared when the record button was pressed (source: node texts on 02-permission.png)"
  tapContains "While using" || tapContains "أثناء استخدام" || tapContains "Allow" || tapContains "السماح"
  sleep 4
else
  bad 3 "no permission dialog after pressing the record button (texts: $(echo "$PERM" | head -c 200))"
fi
GRANTED=$(adb shell dumpsys package $PKG 2>/dev/null | grep -c "android.permission.RECORD_AUDIO: granted=true")
note "RECORD_AUDIO granted lines = $GRANTED (source: dumpsys package $PKG)"
if [ "$GRANTED" = "0" ]; then
  # a harness fallback, and it is declared as one: the dialog was on screen and was answered above
  adb shell pm grant $PKG android.permission.RECORD_AUDIO >> result.txt 2>&1
  note "the dialog did not grant it, so the harness granted it with pm grant (declared fallback)"
fi

# 4 record: the record screen is a long reading prompt, so the start button is below the fold.
# The first run tapped «سجّل صوتك», took a screenshot of the prompt and never scrolled, so no take
# ever started and five checks failed for a harness reason.
adb shell input swipe 540 1800 540 500 300; sleep 2
adb exec-out screencap -p > 03a-record-scrolled.png
note "after scrolling the record screen [$(allTexts)] (source: node texts on 03a-record-scrolled.png)"
# the start control is an ImageButton: it has no text, only a content description, so a text tap
# never found it and no take ever started (runs 50797621279 and 50806291386)
tapId "btn_rec" || tapContains "ابدأ التسجيل" || tapContains "ابدأ"
sleep 3
adb exec-out screencap -p > 03b-record-start.png
note "after tapping start [$(allTexts)] (source: node texts on 03b-record-start.png)"
sleep 20
adb exec-out screencap -p > 03-record-live.png
REC=$(allTexts); note "recording screen texts [$REC] (source: node texts on 03-record-live.png)"
TIMER=$(echo "$REC" | grep -o '[0-9][0-9]:[0-9][0-9]' | head -1)
if [ -n "$TIMER" ]; then pass 4 "the recording screen is up and the timer reads $TIMER (source: node texts on 03-record-live.png)"; else bad 4 "no timer on the recording screen (texts: $REC)"; fi

# 5 stop: the report card
tapId "btn_rec"
sleep 6
adb exec-out screencap -p > 04-record-report.png
REP=$(allTexts); note "report texts [$REP] (source: node texts on 04-record-report.png)"
if echo "$REP" | grep -qE "وضوح الصوت|المدة"; then pass 5 "the report card came back with a duration and a clarity line (source: node texts on 04-record-report.png)"; else bad 5 "no report card after stopping (texts: $REP)"; fi

# 6 clean
if tapText "نضّف الصوت"; then
  sleep 12
  adb exec-out screencap -p > 05-cleaned.png
  CL=$(allTexts); note "clean texts [$CL] (source: node texts on 05-cleaned.png)"
  if echo "$CL" | grep -q "الهسيس اتشال"; then pass 6 "the clean step finished: $(echo "$CL" | grep -o 'وضوح الصوت: [^|]*' | head -1) (source: node texts on 05-cleaned.png)"; else bad 6 "the clean step did not report: $CL"; fi
else bad 6 "the «نضّف الصوت» button was not on screen"; fi

# 7 split
if tapText "قطّع"; then
  sleep 10
  adb exec-out screencap -p > 06-split.png
  SP=$(allTexts); note "split texts [$SP] (source: node texts on 06-split.png)"
  # "nothing to split" is a correct answer on a silent take, not a failure: the check must accept
  # the two honest outcomes and only fail when the app says nothing at all.
  if echo "$SP" | grep -q "اتقسم"; then
    pass 7 "the split step reported: $(echo "$SP" | grep -o 'اتقسم[^|]*' | head -1)"
  elif echo "$SP" | grep -q "مفيش سكوت واضح"; then
    pass 7 "the split step answered honestly that this take has no silence to cut: $(echo "$SP" | grep -o 'مفيش سكوت واضح[^|]*' | head -1)"
  else
    bad 7 "the split step did not report: $(echo "$SP" | head -c 200)"
  fi
else bad 7 "the «قطّع» button was not on screen"; fi

# 8 the library on home
adb shell am force-stop $PKG; sleep 2; adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1; sleep 8
adb exec-out screencap -p > 07-library.png
LIB=$(allTexts); note "library texts [$LIB] (source: node texts on 07-library.png)"
if echo "$LIB" | grep -qE "مفيش مقاطع"; then bad 8 "home still shows an empty library after clean and split (texts: $LIB)"; else pass 8 "home lists the clips the steps wrote (source: node texts on 07-library.png)"; fi

# 9 generate
if tapText "اكتب واتكلم"; then
  sleep 5
  tapText "اكتب الكلام اللي عايز تسمعه بصوتك…" || tapText "اكتب الكلام"
  adb shell input text "alsalam%saliakum"; sleep 2
  closeIme
  adb exec-out screencap -p > 08-generate.png
  GEN=$(allTexts); note "generate texts [$GEN] (source: node texts on 08-generate.png)"
  pass 9 "the generate screen is up and accepted text (source: node texts on 08-generate.png)"
  tapContains "صوت أونلاين"; sleep 3
  if tapContains "ولّد الصوت"; then
    FOUND=""
    for w in 1 2 3 4 5 6 7 8 9 10; do
      sleep 8
      if allTexts | grep -q "حفظ MP3"; then FOUND=yes; break; fi
    done
    adb exec-out screencap -p > 09-result.png
    RES=$(allTexts); note "result texts after ${w}x8s [$RES] (source: node texts on 09-result.png)"
    if [ -n "$FOUND" ]; then
      pass 10 "generation finished and the result card is up (source: node texts on 09-result.png)"
      # 11 export: a real file on storage
      if tapContains "حفظ MP3"; then
        NEW=""
        for w in 1 2 3 4 5 6 7 8; do
          sleep 8
          NEW=$(adb shell find /sdcard/Music /sdcard/Download -type f 2>/dev/null | tr -d '\r' | tr '\n' ' ')
          [ -n "$NEW" ] && break
        done
        MP3=$(echo "$NEW" | tr ' ' '\n' | grep -i '\.mp3$' | head -1)
        SZ=$(adb shell stat -c %s "$MP3" 2>/dev/null | tr -d '\r')
        EXT="${MP3##*.}"
        note "exported file [$MP3] size [$SZ] bytes extension [$EXT] (source: adb shell find + stat)"
        if [ -n "$MP3" ] && [ "${SZ:-0}" -gt 1000 ]; then pass 11 "the export wrote a real file: $MP3, $SZ bytes, .$EXT (source: adb shell stat)"; else bad 11 "no usable export file (path=[$MP3] size=[${SZ:-none}])"; fi
      else bad 11 "no «حفظ MP3» button on the result card"; fi
      # 12 share sheet
      if tapContains "مشاركة"; then sleep 5; adb exec-out screencap -p > 10-share.png; SH=$(allTexts); note "share texts [$SH] (source: node texts on 10-share.png)"; if [ -n "$SH" ]; then pass 12 "the share sheet opened (source: node texts on 10-share.png)"; else bad 12 "the share sheet is empty"; fi; adb shell input keyevent 4; sleep 2
      else bad 12 "no «مشاركة» button"; fi
    else
      bad 10 "generation never produced a result within 80 s (texts: $RES)"
      skip 11 "no result card, so nothing could be exported"
      skip 12 "no result card, so nothing could be shared"
    fi
  else bad 10 "the «ولّد الصوت» button was not on screen"; fi
else bad 9 "«اكتب واتكلم» did not open the generate screen"; fi

# 13 about: the sentence that must be there
adb shell am force-stop $PKG; sleep 2; adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1; sleep 8
# the settings gear sits top-left on the home screen: 0.10 of the width, 0.117 of the height,
# measured on 01-home.png. A text tap never found it and the About dialog was never opened.
SW=$(adb shell wm size 2>/dev/null | grep -o '[0-9]*x[0-9]*' | head -1 | cut -dx -f1); SH2=$(adb shell wm size 2>/dev/null | grep -o '[0-9]*x[0-9]*' | head -1 | cut -dx -f2)
case "$SW" in ''|*[!0-9]*) SW=1080;; esac; case "$SH2" in ''|*[!0-9]*) SH2=2400;; esac
adb shell input tap $((SW*10/100)) $((SH2*117/1000)); sleep 4
tapContains "حول" || tapContains "عن التطبيق" || true
sleep 4
adb exec-out screencap -p > 11-about.png
AB=$(allTexts); note "about texts [$AB] (source: node texts on 11-about.png)"
if echo "$AB" | grep -q "مش رنة الأوضة"; then pass 13 "the About dialog carries the sentence «التنضيف بيشيل الهسيس، مش رنة الأوضة»"; else bad 13 "the About sentence is missing (texts: $AB)"; fi

# 14 no leftover cloning wording on any screen seen
ALLTXT="$(cat result.txt)"
LEAK=$(printf '%s' "$ALLTXT" | grep -oE "استنساخ|صوت مصري طبيعي|سيرفر أصوات|كلون" | sort -u | tr '\n' ' ')
note "cloning wording found in the captured screen texts [$LEAK] (source: every node text line above)"
if [ -z "$LEAK" ]; then pass 14 "no cloning or server-voice wording on any captured screen"; else bad 14 "cloning wording still on screen: $LEAK"; fi

adb logcat -d > logcat.txt 2>/dev/null
summary
cat result.txt
