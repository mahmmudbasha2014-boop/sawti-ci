package com.mahmoud.sawti;

import android.content.Context;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;

import java.io.BufferedOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;

/**
 * Records the microphone straight to disk, so a long take (up to five minutes)
 * never sits in memory while it is being captured.
 */
public class Recorder {
    public static final int RATE = 24000;
    public static final int MAX_SECONDS = 300;

    public interface Listener {
        void onLevel(float level01);
        void onTime(int seconds);
        void onAutoStop();
        void onError(String message);
    }

    private AudioRecord ar;
    private Thread thread;
    private volatile boolean running;
    private File pcmFile;
    private BufferedOutputStream out;
    private long totalSamples;

    public boolean isRunning() { return running; }

    public File pcmFile() { return pcmFile; }

    public void start(Context c, Listener listener) throws Exception {
        int minBuf = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
        if (minBuf < 0) minBuf = 4096;
        ar = new AudioRecord(MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, Math.max(minBuf * 4, 16384));
        if (ar.getState() != AudioRecord.STATE_INITIALIZED) throw new Exception("المايك مش شغال");

        File dir = new File(c.getFilesDir(), "raw");
        if (!dir.exists()) dir.mkdirs();
        pcmFile = new File(dir, "take_" + System.currentTimeMillis() + ".pcm");
        out = new BufferedOutputStream(new FileOutputStream(pcmFile), 1 << 16);
        totalSamples = 0;
        running = true;
        ar.startRecording();

        final Listener l = listener;
        thread = new Thread(new Runnable() {
            public void run() {
                short[] buf = new short[2048];
                byte[] bytes = new byte[4096];
                int lastSec = -1;
                try {
                    int deadReads = 0;
                    long lastData = System.currentTimeMillis();
                    while (running) {
                        int n = ar.read(buf, 0, buf.length);
                        if (n <= 0) {
                            // A read that returns nothing is not "silence", it is the mic not
                            // delivering. Without this the loop spun here forever: the screen said
                            // it was recording while the timer stayed at 00:00 and no audio was
                            // written. Ten in a row (about 0.2 s) means the mic is gone.
                            deadReads++;
                            boolean silentForAges = System.currentTimeMillis() - lastData > 2000;
                            if (deadReads >= 10 || silentForAges) {
                                running = false;
                                if (l != null) l.onError("المايك مش بيبعت صوت. اقفل أي تطبيق تاني بيستخدم المايك وجرّب تاني.");
                                break;
                            }
                            try { Thread.sleep(20); } catch (InterruptedException ignored) {}
                            continue;
                        }
                        deadReads = 0;
                        lastData = System.currentTimeMillis();
                        for (int i = 0; i < n; i++) {
                            bytes[i * 2] = (byte) (buf[i] & 0xFF);
                            bytes[i * 2 + 1] = (byte) ((buf[i] >> 8) & 0xFF);
                        }
                        out.write(bytes, 0, n * 2);
                        totalSamples += n;
                        double sum = 0;
                        for (int i = 0; i < n; i++) sum += (double) buf[i] * buf[i];
                        double rms = Math.sqrt(sum / Math.max(1, n));
                        double db = rms < 1 ? -70 : 20 * Math.log10(rms / 32768.0);
                        float level = (float) Math.max(0, Math.min(1, (db + 60) / 60.0));
                        if (l != null) l.onLevel(level);
                        int sec = (int) (totalSamples / RATE);
                        if (sec != lastSec) {
                            lastSec = sec;
                            if (l != null) l.onTime(sec);
                        }
                        if (sec >= MAX_SECONDS) {
                            running = false;
                            if (l != null) l.onAutoStop();
                        }
                    }
                } catch (Exception e) {
                    running = false;
                    if (l != null) l.onError("التسجيل وقف: " + e.getMessage());
                } finally {
                    try { out.flush(); out.close(); } catch (Exception ignored) {}
                }
            }
        }, "rec");
        thread.start();
    }

    /** Stops the capture and returns the take as samples. */
    public short[] stop() {
        running = false;
        try { if (thread != null) thread.join(3000); } catch (InterruptedException ignored) {}
        try {
            if (ar != null) { ar.stop(); ar.release(); }
        } catch (Exception ignored) {}
        ar = null;
        return readTake();
    }

    private short[] readTake() {
        if (pcmFile == null || !pcmFile.exists()) return new short[0];
        long bytes = pcmFile.length();
        short[] outSamples = new short[(int) (bytes / 2)];
        try {
            FileInputStream in = new FileInputStream(pcmFile);
            byte[] buf = new byte[1 << 16];
            int read;
            int at = 0;
            int carry = -1;
            while ((read = in.read(buf)) > 0) {
                int i = 0;
                if (carry >= 0) {
                    outSamples[at++] = (short) (carry | ((buf[0] & 0xFF) << 8));
                    i = 1;
                    carry = -1;
                }
                for (; i + 1 < read; i += 2) {
                    outSamples[at++] = (short) ((buf[i] & 0xFF) | ((buf[i + 1] & 0xFF) << 8));
                }
                if (i < read) carry = buf[i] & 0xFF;
            }
            in.close();
            if (at != outSamples.length) {
                short[] exact = new short[at];
                System.arraycopy(outSamples, 0, exact, 0, at);
                outSamples = exact;
            }
        } catch (Exception ignored) {}
        try { pcmFile.delete(); } catch (Exception ignored) {}
        return outSamples;
    }

    public void discard() {
        try { if (pcmFile != null && pcmFile.exists()) pcmFile.delete(); } catch (Exception ignored) {}
    }
}
