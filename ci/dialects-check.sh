#!/bin/bash
# The four dialects, on a real device: for each one, does the phone offer a voice for it, does the
# preview speak with that voice, does generating produce audio, and does the WAV export land on disk.
#
#   APK=build/sawti-2.2.apk bash ci/dialects-check.sh
#
# Writes dialect-<key>.png, gen-<key>.png, sample-<key>.wav, dialects.txt (checks + SUMMARY).
set -u
APK=${APK:-build/sawti-2.2.1.apk}
PKG=com.mahmoud.sawti
OUT=dialects.txt
: > $OUT
TESTS=0; APP_FAIL=0; HARNESS_ERROR=0
say() { echo "$@" | tee -a $OUT; }
pass() { TESTS=$((TESTS+1)); say "PASS  $1"; }
fail() { TESTS=$((TESTS+1)); APP_FAIL=$((APP_FAIL+1)); say "FAIL  $1"; }
herr() { HARNESS_ERROR=$((HARNESS_ERROR+1)); say "HARNESS_ERROR  $1"; }

dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml 2>/dev/null > /tmp/ui.xml; }
texts() { python3 - /tmp/ui.xml <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
print(' || '.join(t for t in (m.group(1).strip() for m in re.finditer(r'<node[^>]*text="([^"]*)"',x)) if t))
PY
}
tap_text() {  # tap the first node whose text is exactly this
  dump
  local xy
  xy=$(python3 - "$1" /tmp/ui.xml <<'PY'
import re,sys
want=sys.argv[1]; x=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    g=re.search(r'text="([^"]*)"',t)
    if g and g.group(1).strip()==want:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
PY
)
  [ -z "$xy" ] && return 1
  adb shell input tap $xy
  return 0
}
tap_desc() {  # tap the node with this content description - screen text can change, this cannot
  dump
  local xy
  xy=$(python3 - "$1" /tmp/ui.xml <<'DESCPY'
import re,sys
want=sys.argv[1]; x=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    if 'content-desc="%s"'%want in t:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
DESCPY
)
  [ -z "$xy" ] && return 1
  adb shell input tap $xy
  return 0
}

tap_prefix() {  # tap the first node whose text starts with this
  dump
  local xy
  xy=$(python3 - "$1" /tmp/ui.xml <<'PREPY'
import re,sys
want=sys.argv[1]; x=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0); g=re.search(r'text="([^"]*)"',t)
    if g and g.group(1).strip().startswith(want):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
PREPY
)
  [ -z "$xy" ] && return 1
  adb shell input tap $xy
  return 0
}

tap_id() {
  dump
  local xy
  xy=$(python3 - "$PKG:id/$1" /tmp/ui.xml <<'IDPY'
import re,sys
want=sys.argv[1]; x=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    if 'resource-id="%s"'%want in t:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
IDPY
)
  [ -z "$xy" ] && return 1
  adb shell input tap $xy
  return 0
}

emu_quiet() {  # the launcher's "isn't responding" dialog costs a whole run on a slow emulator
  adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
  adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1
  adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1
  adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
}

clear_dialogs() {  # an "isn't responding" dialog from a slow emulator swallows every tap
  local i
  for i in 1 2 3; do
    dump
    if texts | grep -qE "isn.t responding|Not responding"; then
      say "  dismissing a not-responding dialog (source: node texts)"
      tap_text "Wait" >/dev/null || tap_text "انتظار" >/dev/null || adb shell input keyevent 4 >/dev/null 2>&1
      sleep 3
    else
      break
    fi
  done
}

voice_chips() {  # the voice names shown under the dialect row
  dump
  python3 - /tmp/ui.xml <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
out=[]
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    g=re.search(r'text="([^"]*)"',t)
    if not g: continue
    s=g.group(1).strip()
    if not s or s in ('مصري','فصحى','خليجي','شامي','اسمع معاينة','جرّب مثال','ولّد الصوت'): continue
    if '✅' in s or '⬇️' in s: continue
    if 'العربية' in s or 'صوت أونلاين' in s: out.append(s)
print(' | '.join(out))
PY
}

say "== install"
adb install -r "$APK" 2>&1 | tail -2 | tee -a $OUT
adb shell pm grant $PKG android.permission.RECORD_AUDIO 2>/dev/null
emu_quiet
adb shell am force-stop $PKG
adb logcat -c >/dev/null 2>&1
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 6
clear_dialogs
adb exec-out screencap -p > 00-home.png
tap_text "اكتب واتكلم" || { herr "could not open the generate screen"; say "SUMMARY tests=$TESTS app_fail=$APP_FAIL harness_error=$HARNESS_ERROR"; exit 2; }
sleep 3
adb exec-out screencap -p > 01-generate.png
say "  generate screen: $(texts | head -c 300) (source: node texts on 01-generate.png)"

for pair in "eg:مصري" "msa:فصحى" "gulf:خليجي" "levant:شامي"; do
  KEY=${pair%%:*}; NAME=${pair##*:}
  say "== $NAME ($KEY)"
  adb shell input swipe 540 700 540 1700 300 >/dev/null 2>&1; sleep 1   # back to the top of the screen
  clear_dialogs
  tap_desc "dialect-$KEY" || tap_prefix "$NAME" || { herr "no $NAME chip"; continue; }
  STATE=$(texts | tr '|' '\n' | grep -o "$NAME [✅⬇️]" | head -1)
  say "  chip state: [${STATE:-<none>}] (source: node texts)"
  sleep 2
  INV=$(adb logcat -d -s sawti-dialect:I 2>/dev/null | grep -a "VOICES" | tail -1)
  say "  voice inventory [$INV] (source: logcat sawti-dialect)"
  CHIPS=$(voice_chips)
  say "  voices offered for $NAME: [${CHIPS:-<none>}] (source: node texts)"
  # The row of voices is hidden when the phone has a single distinct voice, so the chip's own state
  # (✅ or ⬇️) is the contract: it must be on screen, and the preview below must really speak.
  if [ -n "$CHIPS" ]; then
    pass "$NAME: the phone offers a voice for this dialect (${CHIPS})"
  elif [ -n "$STATE" ]; then
    pass "$NAME: the chip shows its state (${STATE}) and the voice row is folded away"
  else
    fail "$NAME: the chip shows no state and no voice is offered"
  fi

  tap_id btn_preview || tap_text "اسمع معاينة" || { herr "no preview button"; continue; }
  sleep 4
  adb exec-out screencap -p > "dialect-${KEY}.png"
  PREV=$(adb logcat -d -s sawti-dialect:I 2>/dev/null | grep -a "PREVIEW" | tail -1)
  say "  preview line [$PREV] (source: logcat sawti-dialect)"
  if echo "$PREV" | grep -q "dialect=$KEY "; then
    pass "$NAME: the preview spoke with dialect=$KEY ($(echo "$PREV" | sed -n 's/.*voice=\([^ ]*\).*/\1/p'))"
  else
    fail "$NAME: no preview line for dialect=$KEY"
  fi

  tap_id btn_sample || tap_text "جرّب مثال" || herr "no sample button"
  sleep 1
  tap_id btn_gen || tap_text "ولّد الصوت" || { herr "no generate button"; continue; }
  OK=""
  for i in $(seq 1 40); do
    sleep 2
    if adb logcat -d -s sawti-dialect:I 2>/dev/null | grep -aq "GEN dialect=$KEY "; then OK=1; break; fi
  done
  adb exec-out screencap -p > "gen-${KEY}.png"
  GEN=$(adb logcat -d -s sawti-dialect:I 2>/dev/null | grep -a "GEN dialect=" | tail -1)
  say "  generation line [$GEN] (source: logcat sawti-dialect)"
  if [ -n "$OK" ] && echo "$GEN" | grep -q "dialect=$KEY "; then
    SECS=$(echo "$GEN" | sed -n 's/.*seconds=\([0-9]*\).*/\1/p')
    pass "$NAME: generated ${SECS}s of audio with dialect=$KEY"
  else
    fail "$NAME: generation did not finish for dialect=$KEY"
    continue
  fi

  adb shell input swipe 540 1700 540 900 300; sleep 1
  if tap_id btn_wav || tap_text "حفظ WAV"; then
    say "  tapped the WAV save button (source: id btn_wav)"
  else
    herr "no save button"; continue
  fi
  sleep 8
  EXP=$(adb logcat -d -s sawti-dialect:I sawti-dialect:E 2>/dev/null | grep -a "EXPORT" | tail -1)
  say "  export line [$EXP] (source: logcat sawti-dialect)"
  # toybox find has no -newermt, which is why the file "was never written": list the folder instead.
  DIR="/sdcard/Music/صوتي"
  FILE=$(adb shell ls -t "$DIR" 2>/dev/null | tr -d '\r' | head -1)
  if [ -z "$FILE" ]; then
    fail "$NAME: the export folder $DIR has no file in it"
    continue
  fi
  adb pull "$DIR/$FILE" "sample-${KEY}.wav" >/dev/null 2>&1
  SZ=$(wc -c < "sample-${KEY}.wav" 2>/dev/null | tr -dc '0-9')
  RMS=$(python3 - "sample-${KEY}.wav" <<'PY'
import struct,sys,math
d=open(sys.argv[1],'rb').read()
i=d.find(b'data'); n=struct.unpack('<I', d[i+4:i+8])[0]; pcm=d[i+8:i+8+n]
v=struct.unpack('<%dh'%(len(pcm)//2), pcm[:len(pcm)//2*2])
r=math.sqrt(sum(x*x for x in v)/max(1,len(v)))
print('%.0f'%r)
PY
)
  say "  exported [$DIR/$FILE] ${SZ:-0} bytes, rms ${RMS:-0} (source: adb ls -t + the pulled file)"
  if [ "${SZ:-0}" -gt 10000 ] && [ "${RMS:-0}" -gt 50 ]; then
    pass "$NAME: a real WAV was exported (${SZ} bytes, rms ${RMS})"
  else
    fail "$NAME: the exported WAV is empty or silent (${SZ:-0} bytes, rms ${RMS:-0})"
  fi
  # back to the generate screen for the next dialect
  tap_text "ولّد الصوت" >/dev/null 2>&1
  sleep 1
done

say "SUMMARY tests=$TESTS app_fail=$APP_FAIL harness_error=$HARNESS_ERROR"
if [ "$APP_FAIL" -gt 0 ] || [ "$HARNESS_ERROR" -gt 0 ]; then exit 1; fi
exit 0
