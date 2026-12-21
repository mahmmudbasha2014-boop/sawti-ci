package com.mahmoud.sawti;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.widget.Button;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.util.List;

public class RecordActivity extends Activity {

    private static final int REQ_MIC = 41;

    private final Handler ui = new Handler(Looper.getMainLooper());
    private Recorder recorder;
    private boolean recording;
    private boolean busy;
    private short[] last;
    private long lastTickMs;
    private final Runnable watchdog = new Runnable() {
        public void run() {
            if (!recording) return;
            if (System.currentTimeMillis() - lastTickMs > 2500) {
                // Nothing has arrived from the mic for 2.5 s. The screen must not keep claiming it
                // is recording while the timer sits at 00:00.
                stopRecording();
                reportCard.setVisibility(View.VISIBLE);
                reportTitle.setText("التسجيل وقف");
                reportBody.setText("المايك وقف يبعت صوت. اقفل أي تطبيق تاني بيستخدم المايك، وبص على صلاحية المايك، وجرّب تاني.");
                return;
            }
            ui.postDelayed(this, 1000);
        }
    };
    private QualityAnalyzer.Report lastReport;

    private TextView timer, hint, reportTitle, reportBody;
    private ImageButton btnRec;
    private LevelMeterView level;
    private LinearLayout reportCard;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Ui.init(this);
        Ui.setupBar(this);
        setContentView(R.layout.activity_record);
        Ui.font(getWindow().getDecorView());

        timer = (TextView) findViewById(R.id.timer);
        hint = (TextView) findViewById(R.id.hint);
        btnRec = (ImageButton) findViewById(R.id.btn_rec);
        level = (LevelMeterView) findViewById(R.id.level);
        reportCard = (LinearLayout) findViewById(R.id.report_card);
        reportTitle = (TextView) findViewById(R.id.report_title);
        reportBody = (TextView) findViewById(R.id.report_body);
        TextView prompt = (TextView) findViewById(R.id.prompt_text);
        prompt.setText(loadPrompt());

        findViewById(R.id.btn_back).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { finish(); }
        });
        btnRec.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                if (recording) stopRecording(); else askAndStart();
            }
        });
        findViewById(R.id.btn_save).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { savePlain(); }
        });
        findViewById(R.id.btn_clean).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { clean(); }
        });
        findViewById(R.id.btn_split).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { split(); }
        });
        findViewById(R.id.btn_redo).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { resetUi(); }
        });
    }

    private String loadPrompt() {
        try {
            InputStream in = getAssets().open("prompt_ar.txt");
            ByteArrayOutputStream bos = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) > 0) bos.write(buf, 0, n);
            in.close();
            return new String(bos.toByteArray(), "UTF-8");
        } catch (Exception e) {
            return "اقرا أي كلام بصوتك الطبيعي.";
        }
    }

    private void askAndStart() {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, REQ_MIC);
            return;
        }
        startRecording();
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] perms, int[] res) {
        if (code == REQ_MIC) {
            if (res.length > 0 && res[0] == PackageManager.PERMISSION_GRANTED) startRecording();
            else Ui.toast(this, getString(R.string.mic_denied));
        }
    }

    private void startRecording() {
        reportCard.setVisibility(View.GONE);
        recorder = new Recorder();
        try {
            recorder.start(this, new Recorder.Listener() {
                public void onLevel(final float l) {
                    lastTickMs = System.currentTimeMillis();
                    ui.post(new Runnable() { public void run() { if (recording) level.push(l); } });
                }
                public void onTime(final int sec) {
                    ui.post(new Runnable() {
                        public void run() {
                            if (!recording) return;
                            lastTickMs = System.currentTimeMillis();
                            timer.setText(Ui.mmss(sec));
                            if (sec == 60) hint.setText("قربنا نخلص، كمّل شوية كمان…");
                        }
                    });
                }
                public void onAutoStop() {
                    ui.post(new Runnable() { public void run() { if (recording) stopRecording(); } });
                }
                public void onError(final String message) {
                    ui.post(new Runnable() {
                        public void run() {
                            if (recording) {
                                stopRecording();
                                reportCard.setVisibility(View.VISIBLE);
                                reportTitle.setText("التسجيل وقف");
                                reportBody.setText(message);
                            } else {
                                Ui.toast(RecordActivity.this, message);
                            }
                        }
                    });
                }
            });
            recording = true;
            lastTickMs = System.currentTimeMillis();
            ui.postDelayed(watchdog, 1500);
            btnRec.setBackgroundResource(R.drawable.rec_button);
            btnRec.setImageResource(R.drawable.ic_stop);
            hint.setText(R.string.record_keep_quiet);
        } catch (Exception e) {
            Ui.toast(this, "مش قادر أشغّل المايك");
        }
    }

    private void stopRecording() {
        recording = false;
        if (recorder == null) return;
        last = recorder.stop();
        recorder = null;
        btnRec.setBackgroundResource(R.drawable.rec_button_idle);
        btnRec.setImageResource(R.drawable.ic_mic);
        level.reset();

        lastReport = QualityAnalyzer.analyze(last, Recorder.RATE);
        timer.setText(Ui.mmss(lastReport.seconds));
        reportTitle.setText(lastReport.title);
        reportBody.setText(lastReport.body);
        reportCard.setVisibility(View.VISIBLE);
        findViewById(R.id.rec_bar).setVisibility(View.GONE);
        findViewById(R.id.btn_save).setEnabled(lastReport.seconds >= 3);
        findViewById(R.id.btn_clean).setEnabled(lastReport.seconds >= 3);
        findViewById(R.id.btn_split).setEnabled(lastReport.seconds >= 3);
    }

    private void resetUi() {
        reportCard.setVisibility(View.GONE);
        findViewById(R.id.rec_bar).setVisibility(View.VISIBLE);
        last = null;
        lastReport = null;
        timer.setText("00:00");
        hint.setText(R.string.record_keep_quiet);
        level.reset();
    }

    private File writeClip(short[] data, String prefix) throws Exception {
        File dir = new File(getFilesDir(), "clips");
        if (!dir.exists()) dir.mkdirs();
        File out = new File(dir, prefix + "_" + System.currentTimeMillis() + ".wav");
        WavIO.write(out, data, Recorder.RATE);
        return out;
    }

    private void savePlain() {
        if (last == null || last.length == 0 || busy) return;
        try {
            short[] norm = Dsp.normalize(Dsp.trimSilence(last, Recorder.RATE, -48), 0.92);
            writeClip(norm, "rec");
            Ui.toast(this, "اتحفظ في المكتبة");
            finish();
        } catch (Exception e) {
            Ui.toast(this, "الحفظ فشل: " + e.getMessage());
        }
    }

    private void clean() {
        if (last == null || last.length == 0 || busy) return;
        busy = true;
        reportTitle.setText("بينضّف…");
        reportBody.setText("شيل الهسيس ورفع مستوى الصوت. الصدى مش بيتشال. ممكن ياخد ثواني.");
        new Thread(new Runnable() {
            public void run() {
                try {
                    double before = snr(last);
                    long t0 = System.currentTimeMillis();
                    short[] cleaned = Denoiser.denoise(last, Recorder.RATE, 1.2);
                    cleaned = Dsp.trimSilence(cleaned, Recorder.RATE, -48);
                    cleaned = Dsp.normalize(cleaned, 0.92);
                    double after = snr(cleaned);
                    long ms = System.currentTimeMillis() - t0;
                    final File f = writeClip(cleaned, "clean");
                    final String msg = "وضوح الصوت: " + Math.round(before) + " ← " + Math.round(after)
                            + " dB\nالمدة: " + Ui.mmss(cleaned.length / Recorder.RATE)
                            + "\nالهسيس اتشال. الصدى بيفضل زي ما هو."
                            + "\nالملف اتحفظ في المكتبة.";
                    ui.post(new Runnable() {
                        public void run() {
                            busy = false;
                            reportTitle.setText(getString(R.string.cleaned_done));
                            reportBody.setText(msg);
                            Ui.toast(RecordActivity.this, "التنضيف خلص: " + f.getName());
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            busy = false;
                            reportTitle.setText("التنضيف فشل");
                            reportBody.setText(String.valueOf(e.getMessage()));
                        }
                    });
                }
            }
        }).start();
    }

    private void split() {
        if (last == null || last.length == 0 || busy) return;
        busy = true;
        new Thread(new Runnable() {
            public void run() {
                try {
                    short[] src = Dsp.normalize(last, 0.92);
                    final List<Segmenter.Segment> segs = Segmenter.split(src, Recorder.RATE);
                    if (segs.isEmpty()) {
                        ui.post(new Runnable() {
                            public void run() {
                                busy = false;
                                reportTitle.setText("مفيش مقاطع");
                                reportBody.setText("مفيش سكوت واضح بين الكلام، فمفيش حاجة اتقطعت.");
                            }
                        });
                        return;
                    }
                    int total = 0;
                    for (Segmenter.Segment s : segs) {
                        short[] piece = Segmenter.slice(src, s);
                        if (piece.length < Recorder.RATE / 2) continue;
                        writeClip(piece, "seg");
                        total++;
                    }
                    final int count = total;
                    ui.post(new Runnable() {
                        public void run() {
                            busy = false;
                            reportTitle.setText(getString(R.string.split_done));
                            reportBody.setText("اتقسم لـ" + count + " مقطع، وكلهم في المكتبة.\n"
                                    + "أطول مقطع: " + longest(segs) + " ثانية.");
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            busy = false;
                            reportTitle.setText("التقطيع فشل");
                            reportBody.setText(String.valueOf(e.getMessage()));
                        }
                    });
                }
            }
        }).start();
    }

    private int longest(List<Segmenter.Segment> segs) {
        int max = 0;
        for (Segmenter.Segment s : segs) max = Math.max(max, s.seconds(Recorder.RATE));
        return max;
    }

    private double snr(short[] s) {
        int frame = Math.max(1, Recorder.RATE / 50);
        int frames = s.length / frame;
        if (frames < 5) return 0;
        double[] db = new double[frames];
        for (int f = 0; f < frames; f++) db[f] = Dsp.rmsDb(s, f * frame, frame);
        double[] sorted = db.clone();
        java.util.Arrays.sort(sorted);
        return sorted[(int) (frames * 0.90)] - sorted[(int) (frames * 0.10)];
    }

    @Override
    public void onBackPressed() {
        if (recording) {
            new AlertDialog.Builder(this)
                    .setMessage("تسيب التسجيل وتخرج؟")
                    .setPositiveButton(getString(R.string.yes), new DialogInterface.OnClickListener() {
                        public void onClick(DialogInterface d, int w) {
                            if (recorder != null) { recorder.stop(); recorder.discard(); }
                            finish();
                        }
                    })
                    .setNegativeButton(getString(R.string.no), null)
                    .show();
            return;
        }
        super.onBackPressed();
    }
}
