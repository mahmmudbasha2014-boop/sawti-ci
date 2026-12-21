package com.mahmoud.sawti;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.MediaStore;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import java.util.zip.ZipOutputStream;

/**
 * One file with every recording in it, and the way back.
 * The point is that the recordings survive an uninstall: the zip is written to the phone's own
 * Downloads folder (not the app's), so removing the app does not remove it.
 */
public final class Backup {

    public static final String MIME = "application/zip";
    private static final String DIR_NAME = "صوتي";

    private Backup() {}

    public static int count(Context c) {
        File dir = new File(c.getFilesDir(), "clips");
        File[] fs = dir.listFiles();
        int n = 0;
        if (fs != null) for (File f : fs) if (f.isFile()) n++;
        return n;
    }

    /** Zips the clips and puts the zip in Downloads. Returns where it landed. */
    public static String export(Context c) throws Exception {
        File dir = new File(c.getFilesDir(), "clips");
        File tmp = new File(c.getCacheDir(), "sawti-backup.zip");
        int n = 0;
        ZipOutputStream z = new ZipOutputStream(new BufferedOutputStream(new FileOutputStream(tmp)));
        try {
            File[] fs = dir.listFiles();
            if (fs != null) {
                for (File f : fs) {
                    if (!f.isFile()) continue;
                    z.putNextEntry(new ZipEntry("clips/" + f.getName()));
                    copy(new FileInputStream(f), z);
                    z.closeEntry();
                    n++;
                }
            }
        } finally {
            z.close();
        }
        if (n == 0) throw new Exception("مفيش تسجيلات تتصدّر");
        String name = "sawti-backup-" + new SimpleDateFormat("yyyyMMdd-HHmm", Locale.US).format(new Date()) + ".zip";
        String where = publish(c, tmp, name);
        tmp.delete();
        return where;
    }

    /** The newest backup on the phone, or null. Lets restore be one tap instead of a file picker. */
    public static Uri findLatest(Context c) {
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                Uri q = MediaStore.Downloads.EXTERNAL_CONTENT_URI;
                String[] cols = {MediaStore.Downloads._ID, MediaStore.Downloads.DISPLAY_NAME};
                String sel = MediaStore.Downloads.DISPLAY_NAME + " LIKE ?";
                String[] args = {"sawti-backup-%.zip"};
                android.database.Cursor cur = c.getContentResolver().query(q, cols, sel, args,
                        MediaStore.Downloads.DATE_ADDED + " DESC");
                if (cur != null) {
                    try {
                        if (cur.moveToFirst()) {
                            long id = cur.getLong(0);
                            return android.content.ContentUris.withAppendedId(q, id);
                        }
                    } finally { cur.close(); }
                }
            } catch (Exception ignored) {}
            return null;
        }
        File dl = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        File[] fs = dl.listFiles();
        File best = null;
        if (fs != null) for (File f : fs) {
            if (!f.isFile() || !f.getName().startsWith("sawti-backup-") || !f.getName().endsWith(".zip")) continue;
            if (best == null || f.lastModified() > best.lastModified()) best = f;
        }
        return best == null ? null : Uri.fromFile(best);
    }

    /** Copies clips/ back out of a zip the user picked. Returns how many files came back. */
    public static int restore(Context c, Uri uri) throws Exception {
        File dir = new File(c.getFilesDir(), "clips");
        if (!dir.exists()) dir.mkdirs();
        ContentResolver cr = c.getContentResolver();
        InputStream in = cr.openInputStream(uri);
        if (in == null) throw new Exception("مش قادر أفتح الملف");
        ZipInputStream z = new ZipInputStream(new BufferedInputStream(in));
        int n = 0;
        try {
            ZipEntry e;
            while ((e = z.getNextEntry()) != null) {
                String nm = e.getName();
                if (!nm.startsWith("clips/") || e.isDirectory()) continue;
                String base = nm.substring("clips/".length());
                if (base.contains("/") || base.contains("..")) continue;
                File out = new File(dir, base);
                if (out.exists()) continue;
                OutputStream os = new BufferedOutputStream(new FileOutputStream(out));
                try { copy(z, os); } finally { os.close(); }
                n++;
            }
        } finally {
            z.close();
        }
        return n;
    }

    private static void copy(InputStream in, OutputStream out) throws Exception {
        byte[] buf = new byte[16384];
        int r;
        while ((r = in.read(buf)) > 0) out.write(buf, 0, r);
    }

    /** Writes the zip where it outlives the app: Downloads, through MediaStore on Android 10+. */
    private static String publish(Context c, File src, String name) throws Exception {
        if (Build.VERSION.SDK_INT >= 29) {
            ContentValues v = new ContentValues();
            v.put(MediaStore.Downloads.DISPLAY_NAME, name);
            v.put(MediaStore.Downloads.MIME_TYPE, MIME);
            v.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/" + DIR_NAME);
            Uri item = c.getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
            if (item == null) throw new Exception("مش قادر أكتب في التنزيلات");
            OutputStream os = c.getContentResolver().openOutputStream(item);
            if (os == null) throw new Exception("مش قادر أكتب في التنزيلات");
            try { copy(new FileInputStream(src), os); } finally { os.close(); }
            return "Download/" + DIR_NAME + "/" + name;
        }
        File dl = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        File out = new File(dl, name);
        copy(new FileInputStream(src), new FileOutputStream(out));
        return out.getAbsolutePath();
    }
}
