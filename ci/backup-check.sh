#!/bin/bash
# The sequence that has to work before anyone uninstalls the app:
#   record three clips -> export a backup -> uninstall -> install the new build -> restore
#   -> the same three clips are back, with the same names and the same durations.
#
#   APK=build/sawti-2.2.apk bash ci/backup-check.sh
#
# Writes backup.txt, home-before.png, home-empty.png, home-after.png
set -u
APK=${APK:-build/sawti-2.2.1.apk}
PKG=com.mahmoud.sawti
OUT=backup.txt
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
tap_text() {
  dump
  local xy
  xy=$(python3 - "$1" /tmp/ui.xml <<'PY'
import re,sys
want=sys.argv[1]; x=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0); g=re.search(r'text="([^"]*)"',t)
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
tap_id() {
  dump
  local xy
  xy=$(python3 - "$PKG:id/$1" /tmp/ui.xml <<'PY'
import re,sys
want=sys.argv[1]; x=open(sys.argv[2],encoding='utf-8',errors='ignore').read()
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    if 'resource-id="%s"'%want in t:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
PY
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

same_clips() {  # compare names and durations, ignore the date the row shows
  python3 - "$1" "$2" <<'CMPPY'
import re, sys
def pairs(s):
    out = set()
    for row in s.split(';'):
        m = re.search(r'([A-Za-z0-9_]+)\s*\[.*?(\d\d:\d\d)\]', row)
        if m:
            out.add((m.group(1), m.group(2)))
    return out
before, after = pairs(sys.argv[1]), pairs(sys.argv[2])
missing = sorted(before - after)
print("MISSING=" + ",".join("%s[%s]" % p for p in missing))
print("BEFORE=%d AFTER=%d" % (len(before), len(after)))
CMPPY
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

clip_rows() {  # the visible clips as title|meta pairs
  dump
  python3 - /tmp/ui.xml <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
titles=[]; metas=[]
for m in re.finditer(r'<node[^>]*?>',x):
    t=m.group(0)
    rid=re.search(r'resource-id="([^"]*)"',t); txt=re.search(r'text="([^"]*)"',t)
    if not rid or not txt: continue
    if rid.group(1).endswith(':id/item_title'): titles.append(txt.group(1).strip())
    if rid.group(1).endswith(':id/item_meta'): metas.append(txt.group(1).strip())
print(' ; '.join('%s [%s]'%(a,b) for a,b in zip(titles,metas)))
PY
}
all_clip_rows() {  # the list scrolls: one dump sees seven rows, so take two and merge
  local a b
  dump; a=$(clip_rows)
  adb shell input swipe 540 1700 540 900 300 >/dev/null 2>&1; sleep 1
  dump; b=$(clip_rows)
  python3 - "$a" "$b" <<'MERGEPY'
import sys
seen=[]; out=[]
for part in (sys.argv[1], sys.argv[2]):
    for row in part.split(';'):
        r=row.strip()
        if not r: continue
        name=r.split('[')[0].strip()
        if name and name not in seen:
            seen.append(name); out.append(r)
print(' ; '.join(out))
MERGEPY
  adb shell input swipe 540 900 540 1700 300 >/dev/null 2>&1; sleep 1
}

scroll_top() {  # the home list scrolls: the backup button lives above the clips
  adb shell input swipe 540 800 540 1800 200 >/dev/null 2>&1; sleep 1
  adb shell input swipe 540 800 540 1800 200 >/dev/null 2>&1; sleep 1
  adb shell input swipe 540 800 540 1800 200 >/dev/null 2>&1; sleep 1
}

home() {
  adb shell input keyevent 4 >/dev/null 2>&1   # close any shade or dialog left open
  adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 3
  clear_dialogs
}

say "== install"
adb install -r "$APK" 2>&1 | tail -2 | tee -a $OUT
adb shell pm grant $PKG android.permission.RECORD_AUDIO 2>/dev/null
emu_quiet
adb shell am force-stop $PKG
adb logcat -c >/dev/null 2>&1
home

say "== record three clips"
for i in 1 2 3; do
  adb shell input swipe 540 1500 540 700 300 >/dev/null 2>&1; sleep 1
  # Recording is not what this test proves: clips already exist from the generate screen. If the
  # button is not reachable, say so and keep going to the part that matters.
  tap_id btn_record >/dev/null || { say "  note: the record button was not reachable, the existing clips are enough"; break; }
  sleep 3
  tap_id btn_rec >/dev/null || { herr "no record button on the record screen"; break; }
  sleep 6
  tap_id btn_rec >/dev/null || herr "could not stop the recording"
  sleep 4
  tap_id btn_save >/dev/null || tap_text "احفظ في المكتبة" >/dev/null || herr "no save button on the report card"
  sleep 2
  adb shell input keyevent 4 >/dev/null 2>&1
  sleep 2
done
home
adb exec-out screencap -p > home-before.png
BEFORE=$(all_clip_rows)
say "  clips before the backup: [$BEFORE] (source: node texts on home-before.png)"
NB=$(echo "$BEFORE" | tr ';' '\n' | grep -c '\[')
if [ "${NB:-0}" -ge 3 ]; then pass "three clips are on the phone before the backup (got $NB)"; else fail "only ${NB:-0} clips before the backup"; fi

say "== back them up"
tap_id btn_backup >/dev/null || tap_text "نسخة احتياطية" >/dev/null || herr "no backup button"
sleep 8
BK=$(adb logcat -d -s sawti-backup:I 2>/dev/null | grep -a "BACKUP " | tail -1)
say "  backup line [$BK] (source: logcat sawti-backup)"
WHERE=$(echo "$BK" | sed -n 's/.*where=\(.*\)/\1/p')
if echo "$BK" | grep -q "clips=$NB"; then
  pass "the backup wrote $NB clips to $WHERE"
else
  fail "the backup did not report $NB clips (line: ${BK:-<none>})"
fi

say "== uninstall, then install the new build"
adb uninstall $PKG >/dev/null 2>&1
adb install -r "$APK" 2>&1 | tail -2 | tee -a $OUT
adb shell pm grant $PKG android.permission.RECORD_AUDIO 2>/dev/null
home
adb exec-out screencap -p > home-empty.png
EMPTY=$(clip_rows)
say "  clips after a fresh install: [${EMPTY:-<none>}] (source: node texts on home-empty.png)"
if [ -z "$EMPTY" ]; then pass "a fresh install starts with no clips"; else fail "a fresh install still shows clips: $EMPTY"; fi

say "== restore"
tap_id btn_restore >/dev/null || tap_text "استرجاع" >/dev/null || herr "no restore button"
sleep 4
dump
if texts | grep -qE "Recent|Downloads|التنزيلات"; then
  say "  the system file picker is up (source: node texts)"
  # Walk the picker without assuming where it starts: each round looks at what is on screen and
  # either opens the file, opens our folder, or opens Downloads. The dumps showed a tap that
  # navigates needs a few seconds and the layout shifts, so this retries instead of guessing.
  WALK=0
  while [ "$WALK" -lt 6 ]; do
    WALK=$((WALK+1))
    dump; cp /tmp/ui.xml "picker-$WALK.xml"
    PICK=$(python3 - /tmp/ui.xml <<'PICKPY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
best = None
for m in re.finditer(r'<node[^>]*?>', x):
    t = m.group(0)
    g = re.search(r'text="([^"]*)"', t)
    if g and g.group(1).strip().startswith("sawti-backup"):
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', t)
        if b:
            x1, y1, x2, y2 = map(int, b.groups())
            best = ((x1 + x2) // 2, (y1 + y2) // 2)
            break
print("%d %d" % best if best else "")
PICKPY
)
    if [ -n "$PICK" ]; then
      say "  picking the backup file at $PICK (source: picker-$WALK.xml)"
      adb shell input tap $PICK
      sleep 4
      break
    fi
    if tap_text "صوتي" >/dev/null; then
      say "  opened the صوتي folder (round $WALK)"
    elif tap_text "Downloads" >/dev/null || tap_text "التنزيلات" >/dev/null; then
      say "  opened Downloads (round $WALK)"
    else
      say "  nothing to open in round $WALK: $(texts | head -c 160)"
      break
    fi
    sleep 4
  done
fi
sleep 10
RS=$(adb logcat -d -s sawti-backup:I 2>/dev/null | grep -a "RESTORE " | tail -1)
say "  restore line [$RS] (source: logcat sawti-backup)"
home
adb exec-out screencap -p > home-after.png
AFTER=$(all_clip_rows)
say "  clips after the restore: [$AFTER] (source: node texts on home-after.png)"
CMP=$(same_clips "$BEFORE" "$AFTER")
say "  comparison: $(echo "$CMP" | tr '\n' ' ') (source: clip rows before and after)"
MISSING=$(echo "$CMP" | sed -n 's/^MISSING=//p')
RESTORED=$(echo "$RS" | sed -n 's/.*restored=\([0-9]*\).*/\1/p')
if [ -n "$RESTORED" ] && [ "${RESTORED:-0}" -ge "${NB:-0}" ] && [ -z "$MISSING" ]; then
  pass "all $RESTORED clips came back with their names and durations ($(echo "$CMP" | sed -n 's/^BEFORE=\(.*\)/before \1/p'))"
else
  fail "restore incomplete: restored=${RESTORED:-0} missing=[$MISSING] before [$BEFORE] after [$AFTER]"
fi

say "SUMMARY tests=$TESTS app_fail=$APP_FAIL harness_error=$HARNESS_ERROR"
if [ "$APP_FAIL" -gt 0 ] || [ "$HARNESS_ERROR" -gt 0 ]; then exit 1; fi
exit 0
