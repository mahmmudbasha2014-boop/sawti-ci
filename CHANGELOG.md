# CHANGELOG — صوتي (Sawti)

Every version, its date, what changed, and what was actually measured.
Only measured numbers appear here. Anything not run on a device says so.

Package `com.mahmoud.sawti` · minSdk 24 · targetSdk 33 · signed with `sawti.jks` (not in the archive).

Legend: **measured** = produced by a test that exists in this repo or in `/workspace/jtest`
(`TestLocal`, `TestClean`, `TestPipeline`, `TestRoom`, `tools/check_reverb.sh`).
**device** = run on an emulator or a real phone. As of 1.7: **never**.

---

## 2.1 — 2026-12-21 19:52

A timer bug found by reading the recording loop, not by a device run.

- `Recorder`: a read that returned nothing was treated as "keep going" (`if (n <= 0) continue;`). If the
  mic stopped delivering — another app holding it, a permission revoked mid-take, a driver hiccup —
  the loop spun forever: the screen said it was recording, the timer stayed at 00:00, and no audio was
  written. Now ten empty reads in a row (about 0.2 s) end the take with a message instead.
- `RecordActivity`: ticks posted from the capture thread could land after the take stopped and
  overwrite the final timer, or repaint a screen that had already been reset. They are ignored now.
- `RecordActivity`: a watchdog checks every second that something is still arriving from the mic; after
  2.5 s of silence it stops the take and says so, which also covers a read that blocks instead of
  returning zero.
- A mic error now ends the take and shows the reason on the report card instead of a toast over a
  screen that still looks like it is recording.

Measured: build passes, static resource check passes, JVM tests pass. **Not run on a device** — this is
exactly the kind of bug a device run should confirm is gone.

## 2.0 — 2026-12-21 19:49

- The timer and the level meter moved into the fixed bar under the record button. Until now they sat
  inside the scrolling text: while recording, scrolling the prompt took the timer off screen, so there
  was no way to see how long the take had been running.
- Version: versionCode 11, versionName 2.0. Same 476 KB. Nothing else changed.

Measured: build passes, static resource check passes, all JVM tests pass. Layout change only —
needs an emulator screenshot before anyone calls it ready.

## 1.9 fix — 2026-12-21 14:57 (merged tree)

The 1.9 commit on `sawti-ci` (21e396c) did not build: `activity_record.xml` used `@color/bg`, which
does not exist in `colors.xml`. Fixed to `@color/bg_bottom`. Built and signed with the project key:
versionCode 10, versionName 1.9, 476 KB, md5 `bcddab0c945cc4b352a65010251cc6fb`,
cert SHA-256 `88:D3:B9:…:40:34`.

Also removed from the tree what 1.8 had already removed from the UI: `TtsClient.java`,
`VoiceLibrary.java`, `app/assets/voices/` (4.5 MB), the voices card on the home screen, and the
`voicesRow` wiring. The home version label now comes from the package instead of a fixed string.

Rules for commits (build before claiming ready) are in `README.md`.

## 1.8 — 2026-12-21 14:07

Cloning code removed from the build, not just from the screens.

- Deleted `TtsClient` (the XTTS client), `VoiceLibrary` (the reference-voice store), the three preset
  voice WAVs in `assets/voices/` (4.5 MB), and the Settings fields for server / language / temperature.
- The home screen no longer shows voice chips; the generate screen only offers the phone's voices and
  the online voice, and refuses anything else instead of falling back to a server.
- APK: **4.99 MB → 476 KB** (versionCode 9).
- `README.md` and `TEST.md` rewritten: the app is described as a recording/cleanup/export studio.
- `TEST.md` now states which checks an emulator can and cannot prove (mic capture needs a real phone).

Measured: build clean, static resource check passes, all JVM tests pass (same numbers as 1.7).
Not tested on a device.

## 1.7 — 2026-12-21 11:13

Wording and honesty fixes; no new feature.

- About screen and the clean screen now say, literally: «التنضيف بيشيل الهسيس، مش رنة الأوضة. الصدى بيفضل زي ما هو.»
- The reverb figure is no longer printed when the estimator is not confident. Confidence = at least 6
  usable decays, spread (q75−q25) ≤ 1.5 × median, and the estimate ≤ 0.9 s (the validated range).
  Below confidence the report says «تقدير تقريبي 0.xx ثانية» or «صدى واضح … ومقدرتش أحدد رقمه بدقة»,
  never a precise-looking number.

Measured:
- `tools/check_reverb.sh`: synthetic rooms still agree — 0.20 → 0.20, 0.40 → 0.39, 0.80 → 0.75, dry → refuses. Java and Python agree.
- Room-like take (his 45.7 s recording + 0.6 s synthetic reverb + noise at 15 dB SNR): SNR 18.9 → 25.3 dB
  (**+6.4 dB**), noise floor −50.2 → −51.0 dBFS, reverb **not removed** and now not reported as a precise number.
- His own take at 24 kHz: SNR 29.0 → 36.3 dB, noise floor −57.9 → −60.1 dBFS, RT60 0.63 → 0.58 s (estimate, confident), peak −0.7 dBFS, 0 clipped.
- `TestLocal` 15 checks, `TestClean`, `TestPipeline` all pass. Static resource check (`check_res.py`) passes.
- Not tested on a device.

## 1.6 — 2026-12-21 11:10 (superseded by 1.7, never delivered)

Long recording, cleanup and splitting — the preparation for "he records himself, we build on his recording".

- Recorder streams straight to disk (`raw/take_*.pcm`), cap **5 minutes**, temp file deleted after the take is read.
- `Denoiser`: spectral-gate noise removal, pure Java, streaming (a rolling 1024-sample overlap-add buffer,
  not the whole take in memory). Noise floor learned from 240 frames spread across the recording.
- `Segmenter`: splits a take on silences (min gap 0.35 s, min segment 0.6 s).
- Record screen: four buttons — احفظ في المكتبة / نضّف الصوت / قطّع / سجّل تاني. Clean and split write new clips into the library.
- Cloning removed from the app entirely: no Settings switch, no «صوتي» voice chip. Settings became an About page that states the limits.

Measured:
- 20 dB noisy copy of his recording: SNR 23.2 → 31.2 dB, level −0.3 dB (denoise works, does not just mute).
- Real take: 11 segments, ordered, non-overlapping, longest 5 s, 65 % of the take.
- 5-minute synthetic take: denoise 2.2 s on the JVM, **~14 MB** memory delta, runs under `-Xmx256m`; output length matches input.
- First streaming version had a memory bug (344 MB of magnitude frames on a 5-minute take); fixed before this build.

## 1.5 — 2026-12-21 09:50

- Reverb (RT60) estimate added to the recording quality report, with advice («سجّل في أوضة أصغر فيها ستاير أو سرير…»).

Measured: synthetic rooms 0.2 → 0.20, 0.4 → 0.39, 0.8 → 0.75; dry input → refuses to answer; his real recording → 0.64, matching the external analysis.

## 1.4 — 2026-12-20 21:40

- Cloning behind a Settings switch, **off by default**.
- Slim variant built: the three preset voice WAVs (4.5 MB) removed → **476 KB** (full build 4.99 MB). Same features otherwise.

## 1.3 — 2026-12-20 21:31

- Disclosure moved onto the screen, next to the voice choice: online voice → «النص اللي بتكتبه بيتبعت لخدمة خارجية (جوجل)»;
  clone → «النص وعينة صوتك بيتبعتوا لسيرفر خارجي مجاني، ولو وقع التطبيق هيقف».
- A failed request now shows a way out (use the device voice, or retry) instead of a dead screen.

Measured: 15 local checks pass.

## 1.2 — 2026-12-20 21:30

- Third path added: «صوت أونلاين» — a public endpoint that returns MP3, no key. Selected automatically when the phone has no TTS engine.
- MP3 export works from it; WAV export says plainly to pick a device voice.

Measured: a 4.8 s Arabic sentence came back in under 1 s.

## 1.1 — 2026-12-20 21:28

- TTS engine initialises off the main thread; the voice list fills in when ready.
- If the phone has no Arabic voice data, the app says so and offers a button to open the phone's TTS settings.
- Every voice is labelled with how it runs: «بيشتغل من غير نت» or «تجريبي: بيشتغل على سيرفر مجاني…».

## 1.0 — 2026-12-20 21:27

First build.

- Record from the mic (AudioRecord, 24 kHz mono 16-bit → WAV) with a quality report: duration, noise floor, clipping, silence ratio, SNR; picks the best 45 s.
- Voice list from the phone's own TTS engine — offline, no server, no key.
- Text → speech, speed 0.6–1.4×, pitch −5…+5 semitones, chunked at ≤180 chars.
- Export WAV and MP3 into `Music/صوتي` (MP3 encoded in-process by `Mp3Exporter`, a pure-Java LAME port — no native libs).
- Share to any app through `ShareProvider`.
- Clip library.
- Experimental voice cloning through a free public Coqui XTTS space, behind a flag. **Removed in 1.6.**

---

## What is deliberately not in the app

- **Voice cloning.** Stopped on 2026-12-21: both free models (XTTS, Chatterbox) were rejected by ear, and the ceiling is the model, not the chain. No paid path will be proposed.
- **Transcription (تفريغ).** File transcription on Android depends on the phone maker and cannot be promised on his device. A feature that works half the time is worse than a stated limit.
- **Any paid service.** Nothing in the app calls a paid API, and nothing will without his explicit decision.
- **Native code (JNI).** No JNI ships until an emulator has actually run it.

## Build and test

```
bash build.sh              # aapt2 → javac → d8 → zipalign → apksigner
python3 /workspace/check_res.py    # every layout id and resource used in code exists
bash tools/check_reverb.sh         # reverb estimator against known ground truth
```

JVM tests (no device needed): `TestLocal`, `TestClean`, `TestPipeline`, `TestRoom`, `TestReverb`.
Device test checklist: `TEST.md`.
