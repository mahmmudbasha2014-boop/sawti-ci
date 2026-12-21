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
    private static final int PICK_BACKUP = 4101;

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
        findViewById(R.id.btn_backup).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { doBackup(); }
        });
        findViewById(R.id.btn_restore).setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { pickBackup(); }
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


    /** Writes one zip with every recording into Downloads, then offers to share it. */
    private void doBackup() {
        final int before = Backup.count(this);
        if (before == 0) { Ui.toast(this, "مفيش تسجيلات تتصدّر"); return; }
        new Thread(new Runnable() {
            public void run() {
                try {
                    final String where = Backup.export(MainActivity.this);
                    android.util.Log.i("sawti-backup", "BACKUP clips=" + before + " where=" + where);
                    ui(new Runnable() {
                        public void run() {
                            Ui.toast(MainActivity.this, "اتعملت نسخة احتياطية: " + where + " (" + before + " تسجيل)");
                        }
                    });
                } catch (final Exception e) {
                    android.util.Log.e("sawti-backup", "BACKUP_FAILED " + e.getMessage());
                    ui(new Runnable() {
                        public void run() { Ui.toast(MainActivity.this, "النسخة الاحتياطية فشلت: " + e.getMessage()); }
                    });
                }
            }
        }).start();
    }

    private void pickBackup() {
        // One tap when the phone already has a backup; the picker is only the fallback.
        Uri latest = Backup.findLatest(this);
        if (latest != null) { restoreFrom(latest); return; }
        // A backup written by a previous install can be invisible to this one after a key change,
        // so the picker is not a failure path: it is how the file gets chosen.
        android.util.Log.i("sawti-backup", "PICKER reason=no_backup_visible_from_this_install");
        try {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("*/*");
            // Open straight in Downloads, so finding the backup is one tap and not a hunt.
            try {
                i.putExtra("android.provider.extra.INITIAL_URI",
                        Uri.parse("content://com.android.providers.downloads.documents/root/downloads"));
            } catch (Exception ignored) {}
            startActivityForResult(i, PICK_BACKUP);
        } catch (Exception e) {
            Ui.toast(this, "مش قادر أفتح ملفات الموبايل");
        }
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req != PICK_BACKUP || res != RESULT_OK || data == null || data.getData() == null) return;
        restoreFrom(data.getData());
    }

    private void restoreFrom(final Uri uri) {
        final int before = Backup.count(this);
        new Thread(new Runnable() {
            public void run() {
                try {
                    final int back = Backup.restore(MainActivity.this, uri);
                    android.util.Log.i("sawti-backup", "RESTORE before=" + before + " restored=" + back
                            + " after=" + Backup.count(MainActivity.this));
                    ui(new Runnable() {
                        public void run() {
                            refreshClips();
                            Ui.toast(MainActivity.this, "رجعت " + back + " تسجيل");
                        }
                    });
                } catch (final Exception e) {
                    android.util.Log.e("sawti-backup", "RESTORE_FAILED " + e.getMessage());
                    ui(new Runnable() {
                        public void run() { Ui.toast(MainActivity.this, "الاسترجاع فشل: " + e.getMessage()); }
                    });
                }
            }
        }).start();
    }

    private void ui(Runnable r) { runOnUiThread(r); }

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
