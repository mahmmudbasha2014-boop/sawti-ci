package com.mahmoud.sawti;

import android.app.Activity;
import android.content.Intent;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.View;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.TextView;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayList;
import java.util.List;

public class GenerateActivity extends Activity {

    private final Handler ui = new Handler(Looper.getMainLooper());
    private Prefs prefs;
    private LinearLayout voicesRow;
    private LinearLayout dialectRow;
    private Button btnPreview;
    private Button btnSample;
    private Button btnTtsSettings;
    private Button btnTtsStore;
    private EditText input;
    private TextView charCount, estLen, speedVal, pitchVal, progressText, errorView, resultDur;
    private LinearLayout progressCard, resultCard;
    private Button btnGen;
    private ImageButton btnPlay;
    private SeekBar speedSeek, pitchSeek, seek;

    private DeviceTts deviceTts;
    private MediaPlayer player;
    private File clipFile;
    private File mp3File;
    private boolean busy;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Ui.init(this);
        Ui.setupBar(this);
        setContentView(R.layout.activity_generate);
        Ui.font(getWindow().getDecorView());
        prefs = new Prefs(this);

        voicesRow = (LinearLayout) findViewById(R.id.voices_row);
        dialectRow = (LinearLayout) findViewById(R.id.dialect_row);
        btnPreview = (Button) findViewById(R.id.btn_preview);
        btnSample = (Button) findViewById(R.id.btn_sample);
        btnTtsSettings = (Button) findViewById(R.id.btn_tts_settings);
        btnTtsStore = (Button) findViewById(R.id.btn_tts_store);
        input = (EditText) findViewById(R.id.text_input);
        charCount = (TextView) findViewById(R.id.char_count);
        estLen = (TextView) findViewById(R.id.est_len);
        speedVal = (TextView) findViewById(R.id.speed_val);
        pitchVal = (TextView) findViewById(R.id.pitch_val);
        progressCard = (LinearLayout) findViewById(R.id.progress_card);
        progressText = (TextView) findViewById(R.id.progress_text);
        resultCard = (LinearLayout) findViewById(R.id.result_card);
        resultDur = (TextView) findViewById(R.id.result_dur);
        errorView = (TextView) findViewById(R.id.error);
        btnGen = (Button) findViewById(R.id.btn_gen);
        btnPlay = (ImageButton) findViewById(R.id.btn_play);
        speedSeek = (SeekBar) findViewById(R.id.speed_seek);
        pitchSeek = (SeekBar) findViewById(R.id.pitch_seek);
        seek = (SeekBar) findViewById(R.id.seek);

        findViewById(R.id.btn_back).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { finish(); }
        });

        input.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c) {}
            public void onTextChanged(CharSequence s, int a, int b, int c) { updateCounters(); }
            public void afterTextChanged(Editable s) {}
        });

        speedSeek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar sb, int p, boolean fromUser) {
                speedVal.setText(String.format("%.1fx", speed()));
            }
            public void onStartTrackingTouch(SeekBar sb) {}
            public void onStopTrackingTouch(SeekBar sb) {}
        });
        pitchSeek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar sb, int p, boolean fromUser) {
                int v = pitch();
                pitchVal.setText((v > 0 ? "+" : "") + v);
            }
            public void onStartTrackingTouch(SeekBar sb) {}
            public void onStopTrackingTouch(SeekBar sb) {}
        });

        btnGen.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { start(); }
        });
        if (btnPreview != null) {
            btnPreview.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) { preview(); }
            });
        }
        if (btnSample != null) {
            btnSample.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    input.setText(Dialects.sample(prefs.activeDialect()));
                    updateCounters();
                }
            });
        }
        if (btnTtsSettings != null) {
            btnTtsSettings.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    try {
                        startActivity(new Intent("com.android.settings.TTS_SETTINGS"));
                    } catch (Exception e) {
                        try { startActivity(new Intent(android.provider.Settings.ACTION_SETTINGS)); } catch (Exception ignored) {}
                    }
                }
            });
        }
        if (btnTtsStore != null) {
            btnTtsStore.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    try {
                        startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=com.google.android.tts")));
                    } catch (Exception e) {
                        try {
                            startActivity(new Intent(Intent.ACTION_VIEW,
                                    Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.tts")));
                        } catch (Exception ignored) {}
                    }
                }
            });
        }
        buildDialects();
        btnPlay.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { togglePlay(); }
        });
        findViewById(R.id.btn_wav).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { exportWav(); }
        });
        findViewById(R.id.btn_mp3).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { exportMp3(); }
        });
        findViewById(R.id.btn_share).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { share(); }
        });
        seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar sb, int p, boolean fromUser) {
                if (fromUser && player != null) player.seekTo(p);
            }
            public void onStartTrackingTouch(SeekBar sb) {}
            public void onStopTrackingTouch(SeekBar sb) {}
        });

        deviceTts = new DeviceTts();
        deviceTts.init(this, new Runnable() {
            public void run() {
                buildVoices();
                if (deviceTts.arabicMissingData()) {
                    errorView.setVisibility(View.VISIBLE);
                    errorView.setText("محرك الصوت على الموبايل مش لاقي بيانات العربي. اضغط على الزرار اللي تحت ونزّل العربي، وبعدها ارجع للتطبيق.");
                }
            }
        });
        buildVoices();
        updateCounters();
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        if (deviceTts != null) deviceTts.shutdown();
    }

    @Override
    protected void onResume() {
        super.onResume();
        buildVoices();
    }

    @Override
    protected void onPause() {
        super.onPause();
        stopPlayback();
    }

    private double speed() { return 0.6 + speedSeek.getProgress() * 0.1; }

    private int pitch() { return pitchSeek.getProgress() - 5; }

    /** The closest installed voice for a dialect: rank 0 is the dialect itself, higher is a stand-in. */
    private DeviceTts.Info bestFor(String key, int[] rankOut) {
        DeviceTts.Info best = null;
        int bestRank = 999;
        if (deviceTts != null && deviceTts.isReady()) {
            for (DeviceTts.Info i : deviceTts.voices()) {
                int r = Dialects.rank(key, i.locale);
                if (r < 0) continue;
                if (r < bestRank) { bestRank = r; best = i; }
            }
        }
        if (rankOut != null) rankOut[0] = best == null ? -1 : bestRank;
        return best;
    }


    /** The one Arabic voice's label, or "" when the phone has more than one. */
    private String singleVoiceLabel() {
        String label = null;
        int n = 0;
        if (deviceTts == null || !deviceTts.isReady()) return "";
        for (DeviceTts.Info i : deviceTts.voices()) {
            if (i.locale == null || !"ar".equals(i.locale.getLanguage())) continue;
            n++;
            label = i.label;
        }
        return n == 1 ? label : "";
    }

    /** The four dialect chips. Each one shows whether the phone really has that dialect. */
    private void buildDialects() {
        if (dialectRow == null) return;
        dialectRow.removeAllViews();
        final String active = prefs.activeDialect();
        for (int i = 0; i < Dialects.KEYS.length; i++) {
            final String key = Dialects.KEYS[i];
            int[] rank = new int[1];
            DeviceTts.Info best = bestFor(key, rank);
            boolean exact = rank[0] == 0;
            TextView t = new TextView(this);
            // With a single voice on the phone, the voice name belongs on the dialect chip itself:
            // a row of one chip under the dialects said nothing.
            // One voice is shown in the hint line, not on the chip: the chip wrapped onto two lines.
            t.setText(Dialects.NAMES[i] + (exact ? " ✅" : " ⬇️"));
            t.setSingleLine(true);
            t.setContentDescription("dialect-" + key);
            t.setTextSize(15);
            t.setGravity(android.view.Gravity.CENTER);
            int pl = Ui.dp(this, 16), pt = Ui.dp(this, 10);
            t.setPadding(pl, pt, pl, pt);
            boolean sel = key.equals(active);
            t.setBackgroundResource(sel ? R.drawable.pill_selected : R.drawable.pill);
            t.setTextColor(sel ? 0xFF2A1A05 : 0xFFF4F0FF);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.setMarginEnd(Ui.dp(this, 8));
            t.setLayoutParams(lp);
            final String voiceName = best == null ? "" : best.name;
            t.setOnClickListener(new View.OnClickListener() {
                public void onClick(View view) {
                    prefs.setActiveDialect(key);
                    prefs.setActiveVoice(voiceName.isEmpty() ? "" : "tts:" + voiceName);
                    buildDialects();
                    buildVoices();
                }
            });
            dialectRow.addView(t);
        }
    }

    /** A short line in the chosen dialect, spoken with the chosen voice, before generating anything. */
    private void preview() {
        if (deviceTts == null || !deviceTts.isReady()) {
            Ui.toast(this, "محرك الصوت مش جاهز على الموبايل");
            return;
        }
        String voiceId = prefs.activeVoice();
        if (!voiceId.startsWith("tts:")) {
            Ui.toast(this, "المعاينة بصوت الموبايل بس. اختار صوت من فوق.");
            return;
        }
        String dialect = prefs.activeDialect();
        String line = Dialects.sample(dialect);
        String voiceName = voiceId.substring(4);
        deviceTts.speak(line, voiceName, (float) speed(), pitch());
        android.util.Log.i("sawti-dialect", "PREVIEW dialect=" + dialect + " voice=" + voiceName
                + " rate=" + speed() + " pitch=" + pitch() + " text=" + line);
        Ui.toast(this, "معاينة: " + Dialects.name(dialect));
    }

    private void buildVoices() {
        voicesRow.removeAllViews();
        String active = prefs.activeVoice();
        java.util.List<String[]> items = new java.util.ArrayList<String[]>();

        String dialect = prefs.activeDialect();
        int exact = 0;
        java.util.HashSet<String> seenLabels = new java.util.HashSet<String>();
        if (deviceTts != null && deviceTts.isReady()) {
            for (DeviceTts.Info i : deviceTts.voices()) {
                if (!Dialects.fits(dialect, i.locale)) continue;
                // Nine voices that all say "العربية" are noise: show one chip per distinct label.
                if (!seenLabels.add(i.label)) continue;
                items.add(new String[]{"tts:" + i.name, i.label});
                exact++;
            }
            // Nothing matched this dialect: fall back to every Arabic voice, so the screen is never
            // empty on a phone whose engine only ships one Arabic locale.
            if (items.isEmpty()) {
                for (DeviceTts.Info i : deviceTts.voices()) {
                    if (i.locale != null && "ar".equals(i.locale.getLanguage())) {
                        if (!seenLabels.add(i.label)) continue;
                        items.add(new String[]{"tts:" + i.name, i.label});
                    }
                }
            }
        }
        // The online voice is not dialect aware; it is offered under فصحى only.
        if ("msa".equals(dialect)) items.add(new String[]{"net:ar", "صوت أونلاين"});


        boolean found = false;
        for (String[] it : items) if (it[0].equals(active)) found = true;
        if (!found && !items.isEmpty()) {
            active = items.get(0)[0];
            prefs.setActiveVoice(active);
        }

        for (final String[] it : items) {
            TextView t = new TextView(this);
            t.setText(it[1]);
            t.setContentDescription("voice-" + it[0]);
            t.setTextSize(14);
            t.setGravity(android.view.Gravity.CENTER);
            int pl = Ui.dp(this, 16), pt = Ui.dp(this, 9);
            t.setPadding(pl, pt, pl, pt);
            boolean sel = it[0].equals(active);
            t.setBackgroundResource(sel ? R.drawable.pill_selected : R.drawable.pill);
            t.setTextColor(sel ? 0xFF2A1A05 : 0xFFF4F0FF);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp.setMarginEnd(Ui.dp(this, 8));
            t.setLayoutParams(lp);
            t.setOnClickListener(new View.OnClickListener() {
                public void onClick(View view) {
                    prefs.setActiveVoice(it[0]);
                    buildVoices();
                }
            });
            voicesRow.addView(t);
        }
        // One chip is one chip: with a single distinct voice the row adds nothing, so hide it and
        // name that voice in the hint instead. (The phone can hold nine voices that all say "العربية".)
        String oneLabel = items.size() == 1 ? items.get(0)[1] : "";
        if (voicesRow != null) {
            voicesRow.setVisibility(items.size() <= 1 ? View.GONE : View.VISIBLE);
        }
        TextView hint = (TextView) findViewById(R.id.voice_hint);
        int[] rankNow = new int[1];
        DeviceTts.Info chosen = bestFor(dialect, rankNow);
        StringBuilder inv = new StringBuilder();
        if (deviceTts != null && deviceTts.isReady()) {
            for (DeviceTts.Info i : deviceTts.voices()) {
                if (i.locale != null && "ar".equals(i.locale.getLanguage())) {
                    if (inv.length() > 0) inv.append(",");
                    inv.append(i.locale.toString());
                }
            }
        }
        android.util.Log.i("sawti-dialect", "VOICES arabic=" + inv + " dialect=" + dialect
                + " rank=" + rankNow[0] + " voice=" + (chosen == null ? "" : chosen.name));
        if (hint != null) {
            String one = oneLabel;
            if (!one.isEmpty() && rankNow[0] != 0) {
                hint.setText("صوت " + Dialects.name(dialect) + " نفسه مش متاح على الموبايل — بتسمع "
                        + one + " (أقرب صوت عربي). نزّل صوت اللهجة من إعدادات الصوت، وبعدها هتلاقيها ✅.");
            } else if (rankNow[0] != 0) {
                hint.setText("صوت " + Dialects.name(dialect) + " نفسه مش متاح على الموبايل — بتسمع أقرب صوت عربي. "
                        + "نزّل صوت اللهجة من إعدادات الصوت، وبعدها هتلاقيها ✅.");
            } else if (active.startsWith("tts:")) {
                hint.setText("بيشتغل من غير نت، بصوت الموبايل.");
            } else {
                hint.setText("بيشتغل بالنت وبيطلع MP3 جاهز. النص اللي بتكتبه بيتبعت لخدمة خارجية (جوجل) علشان يتولد الصوت.");
            }
        }
        if (items.isEmpty()) {
            TextView t = new TextView(this);
            t.setText("مفيش صوت متاح على الموبايل. نزّل بيانات الصوت العربي.");
            t.setTextColor(0xFFA99BD0);
            t.setTextSize(13);
            voicesRow.addView(t);
            TextView open = new TextView(this);
            open.setText("افتح إعدادات صوت الموبايل");
            open.setTextColor(0xFF2A1A05);
            open.setTextSize(13);
            int pl = Ui.dp(this, 14), pt = Ui.dp(this, 8);
            open.setPadding(pl, pt, pl, pt);
            open.setBackgroundResource(R.drawable.pill_selected);
            LinearLayout.LayoutParams lp2 = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp2.setMarginStart(Ui.dp(this, 8));
            open.setLayoutParams(lp2);
            open.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    try {
                        startActivity(new Intent("com.android.settings.TTS_SETTINGS"));
                    } catch (Exception e) {
                        try {
                            startActivity(new Intent(android.provider.Settings.ACTION_SETTINGS));
                        } catch (Exception ignored) {}
                    }
                }
            });
            voicesRow.addView(open);
            TextView install = new TextView(this);
            install.setText("نزّل محرك صوت من جوجل");
            install.setTextColor(0xFFF4F0FF);
            install.setTextSize(13);
            install.setPadding(pl, pt, pl, pt);
            install.setBackgroundResource(R.drawable.pill);
            LinearLayout.LayoutParams lp3 = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
            lp3.setMarginStart(Ui.dp(this, 8));
            install.setLayoutParams(lp3);
            install.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    try {
                        startActivity(new Intent(Intent.ACTION_VIEW,
                                Uri.parse("market://details?id=com.google.android.tts")));
                    } catch (Exception e) {
                        try {
                            startActivity(new Intent(Intent.ACTION_VIEW,
                                    Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.tts")));
                        } catch (Exception ignored) {}
                    }
                }
            });
            voicesRow.addView(install);
        }
    }

    private void updateCounters() {
        int n = input.getText().length();
        charCount.setText(n + " حرف");
        int secs = (int) Math.round(n / 13.0);
        estLen.setText(secs > 0 ? ("تقريبًا " + Ui.mmss(secs)) : "");
    }

    private void start() {
        if (busy) return;
        final String text = input.getText().toString().trim();
        if (text.isEmpty()) { Ui.toast(this, getString(R.string.gen_need_text)); return; }
        final String voiceId = prefs.activeVoice();
        if (!voiceId.startsWith("tts:") && !voiceId.startsWith("net:")) {
            Ui.toast(this, getString(R.string.gen_need_voice));
            return;
        }

        busy = true;
        btnGen.setEnabled(false);
        errorView.setVisibility(View.GONE);
        resultCard.setVisibility(View.GONE);
        progressCard.setVisibility(View.VISIBLE);
        progressText.setText(getString(R.string.gen_working));

        final double sp = speed();
        final int semi = pitch();
        final List<String> chunks = Chunker.split(text, 180);

        new Thread(new Runnable() {
            public void run() {
                try {
                    if (voiceId.startsWith("tts:")) {
                        runDevice(chunks, voiceId.substring(4), sp, semi);
                        return;
                    }
                    if (voiceId.startsWith("net:")) {
                        runNet(chunks);
                        return;
                    }
                    throw new Exception("اختار صوت الأول");
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            busy = false;
                            btnGen.setEnabled(true);
                            progressCard.setVisibility(View.GONE);
                            errorView.setVisibility(View.VISIBLE);
                            errorView.setText("التوليد فشل: " + e.getMessage() + "\n" + getString(R.string.gen_offline));
                        }
                    });
                }
            }
        }).start();
    }

    /** Online fallback: no engine on the phone, so fetch MP3 from a public endpoint. */
    private void runNet(List<String> chunks) {
        try {
            ByteArrayOutputStream all = new ByteArrayOutputStream();
            for (int i = 0; i < chunks.size(); i++) {
                final int idx = i;
                ui.post(new Runnable() {
                    public void run() { progressText.setText("جاري التوليد… " + (idx + 1) + " من " + chunks.size()); }
                });
                byte[] part = NetTts.synth(chunks.get(i));
                all.write(part, 0, part.length);
            }
            File dir = new File(getFilesDir(), "clips");
            if (!dir.exists()) dir.mkdirs();
            final File out = new File(dir, "clip_" + System.currentTimeMillis() + ".mp3");
            FileOutputStream fo = new FileOutputStream(out);
            all.writeTo(fo);
            fo.close();
            final int count = chunks.size();
            ui.post(new Runnable() {
                public void run() {
                    busy = false;
                    btnGen.setEnabled(true);
                    progressCard.setVisibility(View.GONE);
                    resultCard.setVisibility(View.VISIBLE);
                    resultDur.setText("MP3 · " + count + " مقطع");
                    clipFile = out;
                    mp3File = out;
                    seek.setMax(0);
                    seek.setProgress(0);
                }
            });
        } catch (final Exception e) {
            ui.post(new Runnable() {
                public void run() {
                    busy = false;
                    btnGen.setEnabled(true);
                    progressCard.setVisibility(View.GONE);
                    errorView.setVisibility(View.VISIBLE);
                    errorView.setText("التوليد فشل: " + e.getMessage() + "\nالمسار الأونلاين محتاج نت وممكن يكون السيرفر مشغول. جرّب صوت الموبايل من القايمة فوق، أو جرّب تاني بعد شوية.");
                }
            });
        }
    }

    /** Offline path: the phone's own text-to-speech engine, no server needed. */
    private void runDevice(List<String> chunks, String voiceName, double sp, int semi) {
        try {
            List<short[]> parts = new ArrayList<short[]>();
            int rate = 24000;
            File tmp = new File(getCacheDir(), "tts_tmp.wav");
            for (int i = 0; i < chunks.size(); i++) {
                final int idx = i;
                ui.post(new Runnable() {
                    public void run() { progressText.setText("جاري التوليد… " + (idx + 1) + " من " + chunks.size()); }
                });
                double pitchFactor = Math.pow(2.0, semi / 12.0);
                short[] pcm = deviceTts.synthToFile(GenerateActivity.this, chunks.get(i), voiceName,
                        (float) sp, (float) pitchFactor, tmp);
                try {
                    WavIO.Audio a = WavIO.read(tmp);
                    rate = a.rate;
                } catch (Exception ignored) {}
                parts.add(pcm);
                if (i < chunks.size() - 1) parts.add(WavIO.silence((int) (rate * 0.12)));
            }
            short[] all = WavIO.concat(parts);
            all = Dsp.normalize(all, 0.92);
            Dsp.fade(all, rate, 25);
            File dir = new File(getFilesDir(), "clips");
            if (!dir.exists()) dir.mkdirs();
            final File out = new File(dir, "clip_" + System.currentTimeMillis() + ".wav");
            WavIO.write(out, all, rate);
            final int secs = all.length / rate;
            final int count = chunks.size();
            // One line per generated clip, so a device run can be checked without guessing:
            // which dialect, which voice, how long, and what came out.
            android.util.Log.i("sawti-dialect", "GEN dialect=" + prefs.activeDialect()
                    + " voice=" + voiceName + " seconds=" + secs + " rate=" + rate
                    + " samples=" + all.length + " file=" + out.getName());
            ui.post(new Runnable() {
                public void run() {
                    busy = false;
                    btnGen.setEnabled(true);
                    progressCard.setVisibility(View.GONE);
                    resultCard.setVisibility(View.VISIBLE);
                    resultDur.setText(Ui.mmss(secs) + "  ·  " + count + " مقطع");
                    final android.widget.ScrollView sv = (android.widget.ScrollView) findViewById(R.id.gen_scroll);
                    if (sv != null) {
                        sv.post(new Runnable() {
                            public void run() { sv.fullScroll(android.view.View.FOCUS_DOWN); }
                        });
                    }
                    clipFile = out;
                    mp3File = null;
                    seek.setMax(secs * 1000);
                    seek.setProgress(0);
                }
            });
        } catch (final Exception e) {
            ui.post(new Runnable() {
                public void run() {
                    busy = false;
                    btnGen.setEnabled(true);
                    progressCard.setVisibility(View.GONE);
                    errorView.setVisibility(View.VISIBLE);
                    errorView.setText("التوليد فشل: " + e.getMessage());
                }
            });
        }
    }

    /** Cuts the voice's reference recording to a clean ~40s WAV the model can use. */
    private void togglePlay() {
        if (player != null && player.isPlaying()) {
            player.pause();
            btnPlay.setImageResource(R.drawable.ic_play);
            return;
        }
        if (player == null) {
            if (clipFile == null || !clipFile.exists()) return;
            try {
                player = new MediaPlayer();
                player.setDataSource(clipFile.getAbsolutePath());
                player.prepare();
                player.setOnCompletionListener(new MediaPlayer.OnCompletionListener() {
                    public void onCompletion(MediaPlayer mp) {
                        btnPlay.setImageResource(R.drawable.ic_play);
                        seek.setProgress(0);
                    }
                });
            } catch (Exception e) {
                Ui.toast(this, "مش قادر يشغل الصوت");
                return;
            }
            ui.post(new Runnable() { public void run() { tick(); } });
        }
        player.start();
        btnPlay.setImageResource(R.drawable.ic_pause);
    }

    private void tick() {
        if (player != null) {
            try {
                if (player.isPlaying()) seek.setProgress(player.getCurrentPosition());
            } catch (Exception ignored) {}
        }
        ui.postDelayed(new Runnable() { public void run() { tick(); } }, 250);
    }

    private void stopPlayback() {
        if (player != null) {
            try { player.stop(); } catch (Exception ignored) {}
            try { player.release(); } catch (Exception ignored) {}
            player = null;
        }
        if (btnPlay != null) btnPlay.setImageResource(R.drawable.ic_play);
    }

    private void exportWav() {
        if (clipFile == null || !clipFile.exists()) return;
        if (clipFile.getName().endsWith(".mp3")) {
            Ui.toast(this, "المسار الأونلاين بيطلع MP3 جاهز. للحصول على WAV اختار صوت الموبايل.");
            return;
        }
        try {
            String name = "sawti_" + System.currentTimeMillis() + ".wav";
            MediaStoreUtil.saveToMusic(this, clipFile, name, "audio/wav");
            android.util.Log.i("sawti-dialect", "EXPORT ok name=" + name + " bytes=" + clipFile.length());
            Ui.toast(this, getString(R.string.exported));
        } catch (Exception e) {
            android.util.Log.e("sawti-dialect", "EXPORT_FAILED " + e);
            Ui.toast(this, getString(R.string.export_failed) + ": " + e.getMessage());
        }
    }

    private void exportMp3() {
        if (clipFile == null || !clipFile.exists() || busy) return;
        if (clipFile.getName().endsWith(".mp3")) {
            try {
                MediaStoreUtil.saveToMusic(this, clipFile, "sawti_" + System.currentTimeMillis() + ".mp3", "audio/mpeg");
                Ui.toast(this, getString(R.string.exported));
            } catch (Exception e) {
                Ui.toast(this, getString(R.string.export_failed) + ": " + e.getMessage());
            }
            return;
        }
        Ui.toast(this, "بتحويل لـ MP3…");
        new Thread(new Runnable() {
            public void run() {
                try {
                    WavIO.Audio a = WavIO.read(clipFile);
                    final byte[] mp3 = Mp3Exporter.encode(a.data, a.rate, 128);
                    File f = new File(getFilesDir(), "clips/" + clipFile.getName().replace(".wav", ".mp3"));
                    java.io.FileOutputStream fo = new java.io.FileOutputStream(f);
                    fo.write(mp3);
                    fo.close();
                    mp3File = f;
                    ui.post(new Runnable() {
                        public void run() {
                            try {
                                MediaStoreUtil.saveToMusic(GenerateActivity.this, mp3File,
                                        "sawti_" + System.currentTimeMillis() + ".mp3", "audio/mpeg");
                                Ui.toast(GenerateActivity.this, getString(R.string.exported));
                            } catch (Exception e) {
                                Ui.toast(GenerateActivity.this, getString(R.string.export_failed));
                            }
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() { Ui.toast(GenerateActivity.this, "تحويل MP3 فشل: " + e.getMessage()); }
                    });
                }
            }
        }).start();
    }

    private void share() {
        File f = (mp3File != null && mp3File.exists()) ? mp3File : clipFile;
        if (f == null || !f.exists()) return;
        try {
            Uri uri = ShareProvider.uriFor(this, f);
            Intent i = new Intent(Intent.ACTION_SEND);
            i.setType(f.getName().endsWith(".mp3") ? "audio/mpeg" : "audio/wav");
            i.putExtra(Intent.EXTRA_STREAM, uri);
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            startActivity(Intent.createChooser(i, getString(R.string.gen_share)));
        } catch (Exception e) {
            Ui.toast(this, "المشاركة فشلت");
        }
    }
}
