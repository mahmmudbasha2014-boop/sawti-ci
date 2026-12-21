# صوتي (Sawti) — recording, cleanup and export studio for Android

Package `com.mahmoud.sawti` · versionName **1.8** · versionCode 9 · minSdk 24 · targetSdk 33
APK: `build/sawti-1.8.apk` — **476 KB**, signed.

It is a **recording studio**: record, measure the recording, clean it, cut it into clips, keep a
library, export WAV/MP3, share. It also reads any text aloud with the phone's own voices.

It does **not** clone a voice, does **not** transcribe, and calls **no paid service**.

## What it does

1. **Record** — AudioRecord 24 kHz mono 16-bit, streamed to disk, up to **5 minutes** in one take.
2. **Quality report** after every take: duration, noise floor, speech level, SNR, clipping, silence,
   and a reverb (RT60) estimate that refuses to print a number when it is not confident.
3. **Clean** — spectral-gate denoiser (pure Java, streaming): removes hiss and steady background noise,
   then trims silence and normalises the level. **It does not remove room reverb**, and the screen says so.
4. **Split** — cuts the take into clips on natural silences (min gap 0.35 s, min clip 0.6 s).
5. **Library** — every take, cleaned version and segment is a clip: play, share, delete.
6. **Text → speech** with the phone's own TTS engine (offline, no key) or an online MP3 endpoint
   (needs internet, text goes to an external service — stated on the screen).
   Speed 0.6–1.4×, pitch −5…+5 semitones, chunked at ≤180 chars.
7. **Export** WAV and MP3 into `Music/صوتي` (MP3 encoded in-process by `Mp3Exporter`, a pure-Java
   LAME port — no native libs, no JNI anywhere in the app).
8. **Share** to any app through `ShareProvider`.

## Build

```
bash build.sh
```

Needs JDK 17, Android SDK build-tools 33.0.2 + platform android-33, `libs/jump3r-min.jar`.
Paths are set at the top of `build.sh`. No Gradle: aapt2 → javac → d8 → zipalign → apksigner.
The signing keystore is **not** in this archive.

## Tests that exist

| Test | What it proves |
| --- | --- |
| `check_res.py` | every layout id and resource used in code exists |
| `tools/check_reverb.sh` | the reverb estimator against synthetic rooms of known RT60 (Java and Python agree) |
| `TestLocal` | 15 checks: chunking, trim, MP3 encode, quality verdict |
| `TestClean` | denoise on a recording with a known added noise floor (SNR 23.2 → 31.2 dB), segmentation shape |
| `TestPipeline` | the whole 1.8 chain at app rate: 24 kHz resample → denoise → trim → normalise → segment, plus a 5-minute take for time and memory |
| `TestRoom` | denoise on a room-like take (0.6 s reverb + noise at 15 dB SNR): SNR 18.9 → 25.3 dB |

Device test checklist: `TEST.md`. History and measured numbers: `CHANGELOG.md`.

## Known limits

- Never run on a device. No emulator and no phone has installed this build.
- The mic path can only be proven on a real phone. An emulator's microphone is a virtual input and
  usually records silence.
- Denoise removes hiss, not reverb. The reverb figure is approximate above ~0.9 s and the app says so.
- The online voice is generic Arabic, not an Egyptian voice.

## Rules for commits

A commit is only "ready" when `bash build.sh` has run on it and passed. Twice now a layout was
pushed with a colour that does not exist (`@color/bg`) and the build stopped at `aapt2 link`;
nobody noticed because the commit was described as ready without a successful build behind it.

Before pushing:

```
bash build.sh                 # must end with a signed apk and "verify"
python3 check_res.py          # every layout id used in code exists, and vice versa
bash tools/check_reverb.sh    # the reverb estimator still agrees with known ground truth
```

- The version on screen is read from the package, never typed into a layout.
- Every `@color`, `@string` and `@drawable` a layout names must exist in `res/values` or `res/drawable`.
- A feature described as measured must name the test that measured it.
