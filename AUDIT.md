# What actually works, and what is only a screen

Written for one question: **if a button is on the screen, is there a function under it?**
Two kinds of evidence are marked:

- **JVM** — the logic ran on a desktop JVM against a **real audio file** (his 45.7 s recording)
  and, where noted, against a 5-minute synthetic take. Tests live in `/workspace/jtest`.
- **device** — needs Android APIs. **Nothing in this app has ever run on a phone or an emulator.**

## Home

| Control | What is under it | Evidence |
| --- | --- | --- |
| «سجّل صوتك» / «سجّل تاني» | opens the recorder | screen only until a device runs it |
| «اكتب واتكلم» | opens the text-to-speech screen | screen only |
| Settings icon | opens the About dialog (text only — there are no settings any more) | screen only |
| Clip row · play | `MediaPlayer` on the clip file | device |
| Clip row · share | own `ContentProvider` + system share sheet | device |
| Clip row · delete | deletes the file, list refreshes | device |
| Version line | read from the package at runtime (was hardcoded «صوتي 1.5» until 1.9) | fixed |

## Record screen

| Control | What is under it | Evidence |
| --- | --- | --- |
| Big mic button | `AudioRecord` 24 kHz mono, streamed to `raw/take_*.pcm`, cap 5 min | device (the mic itself) |
| Timer + level meter | samples counted by the recorder, RMS per block | device |
| Quality report | `QualityAnalyzer`: duration, noise floor, speech level, SNR, clipping, silence, RT60 with a confidence gate | **JVM** — ran on the real recording (SNR 29.0 dB, RT60 0.63 s, 0 clipped) |
| «احفظ في المكتبة» | trim silence + normalise + write WAV into `clips/` | **JVM** — trim/normalise ran on the real file (45.7 s → 43.4 s) |
| «نضّف الصوت» | `Denoiser` spectral gate → trim → normalise → write WAV | **JVM** — SNR 29.0 → 36.3 dB on his take; 23.2 → 31.2 dB on a copy with known added noise; 18.9 → 25.3 dB on a room-like take |
| «قطّع» | `Segmenter` on silences → one WAV per segment | **JVM** — 11 segments, ordered, non-overlapping, longest 5 s, 65 % of the take |
| «سجّل تاني» | clears the take and the report | screen only |

## Text-to-speech screen

| Control | What is under it | Evidence |
| --- | --- | --- |
| Voice chips · phone voices | `TextToSpeech` engine, offline | device (needs Arabic voice data on the phone) |
| Voice chip · «صوت أونلاين» | `translate.google.com/translate_tts` → MP3 | network call verified earlier: a 4.8 s Arabic sentence returned in under 1 s |
| Text box + counters | `Chunker` splits at ≤180 chars, length estimate | **JVM** — 3 chunks, no empty piece |
| Speed / pitch sliders | applied by the phone engine only. **Greyed out with an explanation when the online voice is selected** (until 1.9 they moved and did nothing on that path) | **JVM** for the DSP (`Dsp.changeSpeed`, `Dsp.pitchShift`); device for the engine |
| «ولّد الصوت» | device path or online path | device / network |
| Play + seek | `MediaPlayer`; the seek bar is disabled for MP3 results (until 1.9 it looked usable and did nothing) | device |
| «حفظ WAV» | `MediaStore` into `Music/صوتي`; for an MP3 result it says plainly to pick a phone voice | device |
| «حفظ MP3» | `Mp3Exporter` (pure-Java LAME) then `MediaStore` | **JVM** — 58 s clip encoded in 952 ms |
| «مشاركة» | own `ContentProvider` + share sheet | device |

## The honest line

The **calculation** — analysis, denoise, split, trim, normalise, MP3 encode, chunking — is verified
against real audio files on the JVM.

The **Android layer** — microphone, playback, saving into `Music`, the share sheet, the TTS engine,
permissions — has never executed once. That is what a device run has to prove, and an emulator can
prove all of it except the microphone.

## Fixed because of this audit (1.9)

- **Speed and pitch moved and did nothing** when the online voice was selected. They are now greyed
  out with a line saying they only work with the phone's voices.
- **The result seek bar looked usable on MP3 results** and did nothing. It is now disabled there.
- **The home screen printed «صوتي 1.5»** as a hardcoded label while the build was 1.8. It now reads
  the real version from the package.
- Removed an unreachable "no voice at all" block (the online voice is always offered) and the hidden
  `voices_row` left over from 1.8.

## Known dead weight

- `Prefs.seenIntro()` is never called.
