package com.mahmoud.sawti;

import android.content.Context;
import android.content.SharedPreferences;

public final class Prefs {
    private final SharedPreferences sp;
    public Prefs(Context c) { sp = c.getSharedPreferences("sawti", Context.MODE_PRIVATE); }

    /** Which reader is selected: "tts:<voice name>" for the phone engine, "net:ar" for the online one. */
    public String activeVoice() { return sp.getString("voice", "net:ar"); }
    public void setActiveVoice(String v) { sp.edit().putString("voice", v).apply(); }
    /** Which dialect the generate screen is on: eg, msa, gulf or levant. */
    public String activeDialect() { return sp.getString("dialect", "msa"); }
    public void setActiveDialect(String d) { sp.edit().putString("dialect", d).apply(); }
    public boolean seenIntro() { return sp.getBoolean("intro", false); }
    public void setSeenIntro() { sp.edit().putBoolean("intro", true).apply(); }
}
