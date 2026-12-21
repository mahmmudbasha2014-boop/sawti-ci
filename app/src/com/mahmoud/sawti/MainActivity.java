package com.mahmoud.sawti;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.Intent;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Bundle;
import android.text.InputType;
import android.view.View;
import android.widget.EditText;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.TextView;

import java.io.File;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

public class MainActivity extends Activity {

    private Prefs prefs;
    private LinearLayout clipsContainer;
    private TextView clipsEmpty;
    private MediaPlayer player;
    private File playingFile;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Ui.init(this);
        Ui.setupBar(this);
        setContentView(R.layout.activity_main);
        Ui.font(getWindow().getDecorView());
        prefs = new Prefs(this);
        TextView ver = (TextView) findViewById(R.id.version);
        if (ver != null) {
            String name = "1.9";
            try {
                name = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
            } catch (Exception ignored) {}
            ver.setText("صوتي " + name);
        }

        clipsContainer = (LinearLayout) findViewById(R.id.clips_container);
        clipsEmpty = (TextView) findViewById(R.id.clips_empty);

        findViewById(R.id.btn_record).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { startActivity(new Intent(MainActivity.this, RecordActivity.class)); }
        });
        findViewById(R.id.btn_generate).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { startActivity(new Intent(MainActivity.this, GenerateActivity.class)); }
        });
        findViewById(R.id.btn_settings).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { showSettings(); }
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        refresh();
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        stopPlayback();
    }

    private void refresh() {
        TextView note = (TextView) findViewById(R.id.voice_note);
        note.setText("سجّل من المايك، والتطبيق يقيس جودة التسجيل وينضّفه ويقطّعه.");
        android.widget.Button btn = (android.widget.Button) findViewById(R.id.btn_record);
        btn.setText(getString(R.string.record_now));
        refreshClips();
    }

    private void refreshClips() {
        clipsContainer.removeAllViews();
        File dir = new File(getFilesDir(), "clips");
        File[] files = dir.listFiles();
        List<File> clips = new ArrayList<File>();
        if (files != null) {
            for (File f : files) {
                String n = f.getName();
                if (n.endsWith(".wav") || n.endsWith(".mp3")) clips.add(f);
            }
        }
        final java.util.LinkedHashMap<String, File> byId = new java.util.LinkedHashMap<String, File>();
        java.util.Collections.sort(clips, new Comparator<File>() {
            public int compare(File a, File b) { return Long.compare(b.lastModified(), a.lastModified()); }
        });
        for (File f : clips) {
            String id = f.getName().replaceAll("\\.(wav|mp3)$", "");
            if (!byId.containsKey(id)) byId.put(id, f);
        }
        clipsEmpty.setVisibility(byId.isEmpty() ? View.VISIBLE : View.GONE);
        for (File f : byId.values()) clipsContainer.addView(clipRow(f));
    }

    private View clipRow(final File f) {
        View row = getLayoutInflater().inflate(R.layout.item_clip, clipsContainer, false);
        TextView title = (TextView) row.findViewById(R.id.item_title);
        TextView meta = (TextView) row.findViewById(R.id.item_meta);
        ImageButton play = (ImageButton) row.findViewById(R.id.item_play);
        ImageButton share = (ImageButton) row.findViewById(R.id.item_share);
        ImageButton del = (ImageButton) row.findViewById(R.id.item_delete);

        title.setText(f.getName().replaceAll("\\.(wav|mp3)$", ""));
        String when = android.text.format.DateFormat.format("d MMM · h:mm a", f.lastModified()).toString();
        int secs = 0;
        try {
            if (f.getName().endsWith(".wav")) secs = WavIO.read(f).seconds();
        } catch (Exception ignored) {}
        meta.setText(when + (secs > 0 ? "  ·  " + Ui.mmss(secs) : ""));

        play.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { togglePlay(f, (ImageButton) v); }
        });
        share.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { shareFile(f); }
        });
        del.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { confirmDelete(f); }
        });
        return row;
    }

    private void togglePlay(File f, ImageButton btn) {
        if (playingFile != null && playingFile.equals(f) && player != null && player.isPlaying()) {
            stopPlayback();
            btn.setImageResource(R.drawable.ic_play);
            return;
        }
        stopPlayback();
        try {
            player = new MediaPlayer();
            player.setDataSource(f.getAbsolutePath());
            player.prepare();
            player.start();
            playingFile = f;
            btn.setImageResource(R.drawable.ic_pause);
            final ImageButton b = btn;
            player.setOnCompletionListener(new MediaPlayer.OnCompletionListener() {
                public void onCompletion(MediaPlayer mp) {
                    b.setImageResource(R.drawable.ic_play);
                    stopPlayback();
                }
            });
        } catch (Exception e) {
            Ui.toast(this, "مش قادر يشغل المقطع");
        }
    }

    private void stopPlayback() {
        if (player != null) {
            try { player.stop(); } catch (Exception ignored) {}
            try { player.release(); } catch (Exception ignored) {}
            player = null;
        }
        playingFile = null;
    }

    private void shareFile(File f) {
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

    private void confirmDelete(final File f) {
        new AlertDialog.Builder(this)
                .setMessage(getString(R.string.clip_delete_confirm))
                .setPositiveButton(getString(R.string.yes), new DialogInterface.OnClickListener() {
                    public void onClick(DialogInterface d, int w) { f.delete(); refreshClips(); }
                })
                .setNegativeButton(getString(R.string.no), null)
                .show();
    }

    private void showSettings() {
        new AlertDialog.Builder(this)
                .setTitle("عن التطبيق")
                .setMessage("صوتي بيسجّل من المايك، ويقيس جودة التسجيل (ضجة · صدى · قص)، "
                        + "وبينضّف الصوت، وبيقطّعه لمقاطع.\n\n"
                        + "التنضيف بيشيل الهسيس، مش رنة الأوضة. الصدى بيفضل زي ما هو.\n\n"
                        + "وبيقرا أي نص بصوت الموبايل — من غير نت.\n"
                        + "وفيه صوت أونلاين بيحتاج نت، والنص بيتبعت لخدمة خارجية.\n\n"
                        + "النسخ الصوتي (كلام بصوتك انت) مش في النسخة دي.")
                .setPositiveButton(getString(R.string.set_close), null)
                .show();
    }
}
