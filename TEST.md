# Device test — Sawti 1.8

Install `sawti-1.8.apk` (package `com.mahmoud.sawti`, versionCode 9, minSdk 24, targetSdk 33).
Report pass/fail per step. Screenshot every screen listed below. Attach `logcat.txt`.

**What an emulator can and cannot prove**

| Question | Emulator | Real phone |
| --- | --- | --- |
| Screens render, no crash | yes | yes |
| Mic permission flow | yes | yes |
| **Mic actually captures sound** | **no** — virtual input, usually silence | **yes, only here** |
| Denoise on a real take | only if a take recorded | yes |
| Export produces a valid file | yes, if audio exists | yes |
| Share sheet opens with the file | yes | yes |
| MP3 encode speed on real hardware | no (slow host) | yes |

So: the emulator run answers "does it install and run", not "does the mic work".

## Screens to capture

1. `01-home.png` — home: «صوتي», buttons «سجّل صوتك» and «اكتب واتكلم», clip list (empty on first run).
2. `02-permission.png` — the system mic permission dialog (first tap on «سجّل صوتك»).
3. `03-record-live.png` — recording screen while recording: timer running, level meter moving.
4. `04-record-report.png` — the report card after stopping: title, duration, clarity in dB, and the
   four buttons «احفظ في المكتبة» / «نضّف الصوت» / «قطّع» / «سجّل تاني».
5. `05-cleaned.png` — after «نضّف الصوت»: the text must include «الهسيس اتشال. الصدى بيفضل زي ما هو.»
6. `06-split.png` — after «قطّع»: «اتقسم لـN مقطع…».
7. `07-library.png` — home with clips listed (play / share / delete on each row).
8. `08-generate.png` — text screen with the voice row and the hint line under it.
9. `09-result.png` — after generating: duration card, play button, «حفظ WAV» / «حفظ MP3» / «مشاركة».
10. `10-about.png` — the About dialog: it must contain «التنضيف بيشيل الهسيس، مش رنة الأوضة».

## Steps

1. **Install** — `adb install -r sawti-1.8.apk`. No `FATAL EXCEPTION` in logcat.
2. **Home** — opens without crash. Screenshot 01.
3. **Permission** — tap «سجّل صوتك»; the mic dialog appears; grant. Screenshot 02.
4. **Record 20–30 s** — timer counts, level meter moves (on an emulator it may stay at zero: say so
   and continue). Screenshot 03.
5. **Stop** — report card appears with a duration and a clarity number. Screenshot 04.
6. **Clean** — tap «نضّف الصوت». It must finish without a crash and write a clip. Report the
   «وضوح الصوت: X ← Y dB» line. Screenshot 05.
7. **Split** — tap «قطّع». Report how many segments. Screenshot 06.
8. **Library** — back to home: the clips are listed; play one, share one, delete one. Screenshot 07.
9. **Generate** — «اكتب واتكلم», type «السلام عليكم، ده اختبار للتطبيق», pick a voice.
   - If the voice row is empty on a bare emulator image, install a TTS engine + Arabic data and retry;
     say which engine was used.
   - Otherwise pick «صوت أونلاين» (needs internet). Screenshot 08.
10. **Result** — play it; then «حفظ MP3» and check `Music/صوتي` on the device. Screenshot 09.
11. **Share** — the system share sheet must open with the audio attached.
12. **About** — the settings icon opens the About dialog; check the sentence in step 10. Screenshot 10.

## What to send back

- The 10 screenshots.
- `logcat.txt` (`adb logcat -d`).
- For each step: pass / fail / not testable, in one line.
- The measured numbers the app printed: clarity before → after on the clean step, segment count,
  and the MP3 file size in `Music/صوتي`.
