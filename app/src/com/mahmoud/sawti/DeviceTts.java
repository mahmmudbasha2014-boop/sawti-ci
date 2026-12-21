package com.mahmoud.sawti;

import android.content.Context;
import android.os.Bundle;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;

import java.io.File;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/**
 * On-device text to speech. Works offline once the phone has the language installed,
 * needs no server and no key.
 */
public class DeviceTts {

    public static class Info {
        public String name;
        public String label;
        public Locale locale;
    }

    private TextToSpeech tts;
    private boolean ready;
    private int langStatus = Integer.MIN_VALUE;

    /** Creates the engine and reports back on the main thread. Never blocks. */
    public void init(Context c, final Runnable onReady) {
        tts = new TextToSpeech(c.getApplicationContext(), new TextToSpeech.OnInitListener() {
            public void onInit(int status) {
                ready = status == TextToSpeech.SUCCESS;
                if (ready) {
                    try {
                        langStatus = tts.setLanguage(new Locale("ar"));
                    } catch (Exception e) {
                        langStatus = TextToSpeech.LANG_NOT_SUPPORTED;
                    }
                }
                if (onReady != null) onReady.run();
            }
        });
    }

    /** true when Arabic data is installed on the phone. */
    public boolean arabicReady() {
        return langStatus != TextToSpeech.LANG_MISSING_DATA
                && langStatus != TextToSpeech.LANG_NOT_SUPPORTED
                && langStatus != Integer.MIN_VALUE;
    }

    public boolean arabicMissingData() {
        return langStatus == TextToSpeech.LANG_MISSING_DATA || langStatus == TextToSpeech.LANG_NOT_SUPPORTED;
    }

    public boolean isReady() { return ready && tts != null; }

    public void shutdown() {
        if (tts != null) {
            try { tts.stop(); tts.shutdown(); } catch (Exception ignored) {}
            tts = null;
        }
    }

    /** Arabic voices first, then any other language the phone has. */
    public List<Info> voices() {
        List<Info> out = new ArrayList<Info>();
        if (!isReady()) return out;
        try {
            Set<Voice> all = tts.getVoices();
            if (all == null) return out;
            for (Voice v : all) {
                if (v.getLocale() == null) continue;
                if (v.getFeatures() != null && v.getFeatures().contains("notInstalled")) continue;
                Info i = new Info();
                i.name = v.getName();
                i.locale = v.getLocale();
                String lang = v.getLocale().getDisplayLanguage(new Locale("ar"));
                i.label = lang + (v.getLocale().getCountry().isEmpty() ? "" : " (" + v.getLocale().getCountry() + ")");
                if (v.getLocale().getLanguage().equals("ar")) out.add(0, i);
                else out.add(i);
            }
        } catch (Exception ignored) {}
        return out;
    }

    public boolean hasArabic() {
        for (Info i : voices()) if (i.locale != null && "ar".equals(i.locale.getLanguage())) return true;
        return false;
    }

    public void setVoice(String name) {
        if (!isReady() || name == null || name.isEmpty()) return;
        try {
            Set<Voice> all = tts.getVoices();
            if (all == null) return;
            for (Voice v : all) {
                if (v.getName().equals(name)) { tts.setVoice(v); return; }
            }
        } catch (Exception ignored) {}
    }

    /** Says a short line out loud, for a preview. Never blocks. */
    public void speak(String text, String voiceName, float rate, float pitch) {
        if (!isReady()) return;
        setVoice(voiceName);
        setRate(rate);
        setPitch(pitch);
        try {
            tts.speak(text, TextToSpeech.QUEUE_FLUSH, new Bundle(), "sawti-preview-" + System.currentTimeMillis());
        } catch (Exception ignored) {}
    }

    public void stopSpeaking() {
        if (isReady()) { try { tts.stop(); } catch (Exception ignored) {} }
    }

    public void setRate(float r) {
        if (isReady()) tts.setSpeechRate(r);
    }

    public void setPitch(float p) {
        if (isReady()) tts.setPitch(p);
    }

    /** Renders text into a WAV file and returns the parsed samples. */
    public short[] synthToFile(Context c, String text, String voiceName, float rate, float pitch, File out) throws Exception {
        if (!isReady()) throw new Exception("محرك الصوت مش جاهز على الموبايل");
        setVoice(voiceName);
        setRate(rate);
        setPitch(pitch);

        final CountDownLatch done = new CountDownLatch(1);
        final String[] err = new String[1];
        tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
            public void onStart(String id) {}
            public void onDone(String id) { done.countDown(); }
            public void onError(String id) { err[0] = "engine error"; done.countDown(); }
            public void onError(String id, int code) { err[0] = "engine error " + code; done.countDown(); }
        });

        String id = "sawti" + System.currentTimeMillis();
        Bundle params = new Bundle();
        if (out.exists()) out.delete();
        int r = tts.synthesizeToFile(text, params, out, id);
        if (r != TextToSpeech.SUCCESS) throw new Exception("محرك الصوت رفض النص");
        if (!done.await(120, TimeUnit.SECONDS)) throw new Exception("التوليد خد وقت أطول من اللازم");
        if (err[0] != null) throw new Exception(err[0]);
        if (!out.exists() || out.length() < 1000) throw new Exception("مفيش صوت اتولد");

        WavIO.Audio a = WavIO.read(out);
        return a.data;
    }

    public int maxLength() {
        try {
            return TextToSpeech.getMaxSpeechInputLength();
        } catch (Exception e) {
            return 3800;
        }
    }
}
