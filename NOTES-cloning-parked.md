# Voice cloning — parked, and why

Decision on 2026-12-21: **no cloning work until a commercially licensed Egyptian voice model exists.**

## Why it stopped

Two free models were tried on the user's own 45.7 s recording and both were rejected by his ear
(«مش مظبوطه خالص والصوت اصطناعي باين عليه»):

- **XTTS** (Coqui) — produced the sample he rejected. The file was dry: concatenation and one gain
  change only, RT60 unchanged from his recording (0.64 s). The artifice was the model, not the chain.
- **Chatterbox** — public spaces refuse anonymous calls instantly; not usable.

Cloning at a natural quality level needs a paid model and a GPU, which is outside the user's rule
(«كله مجاني»). No paid path will be proposed on our own initiative.

## What the free options actually allow

| Model | Egyptian? | Licence | Runs in an Android app? |
| --- | --- | --- | --- |
| Piper (rhasspy) | **no** — only ar_JO (Kareem), ar_SA, ar_AE | per voice, mostly permissive | needs native code (JNI) |
| Meta MMS (`facebook/mms-tts-arz`) | yes (arz) | **CC-BY-NC-4.0 — non-commercial** | needs ONNX runtime (JNI) |
| VoiceTut-TTS (OmniVoice fine-tune) | yes, natural, code-switches | fine-tune Apache-2.0, **base OmniVoice weights CC-BY-NC since 2026-07-03** | desktop/GPU runtime (audio.cpp), not Android |

Sources:
- https://piperhub.org/voices/language/ar/
- https://huggingface.co/facebook/mms-tts-ara
- https://huggingface.co/mohammedaly22/VoiceTut-TTS-GGUF

Conclusion: **no free, commercially licensed, natural Egyptian voice that can ship inside the app.**
Non-commercial weights were not shipped and will not be, silently or otherwise.

## What would reopen this

A model that meets all three:

1. Egyptian Arabic, judged natural by the user's ear (he decides, not a metric).
2. A licence that allows commercial use of the output.
3. A path that runs on the phone, or a free service that is stable enough to call.

If one appears, bring it to him as a question — with the licence named — before building anything.
