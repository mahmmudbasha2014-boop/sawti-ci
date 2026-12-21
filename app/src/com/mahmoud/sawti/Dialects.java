package com.mahmoud.sawti;

import java.util.Locale;

/**
 * The four dialects the app offers, and which of the phone's voices belongs to each.
 * The phone's engine names its voices by locale, so a dialect is a set of countries:
 * Egyptian (EG), Gulf (SA AE KW QA BH OM YE), Levantine (SY LB JO PS IQ), and Modern Standard
 * Arabic for the voices that carry no country at all. Nothing here talks to a server.
 */
public final class Dialects {

    public static final String[] KEYS = {"eg", "msa", "gulf", "levant"};
    public static final String[] NAMES = {"مصري", "فصحى", "خليجي", "شامي"};

    /** A short line in the dialect itself, so a preview sounds like the real thing. */
    public static final String[] SAMPLES = {
            "النهاردة هقرا كام فقرة بصوتي العادي، ومش مهم أقرا بسرعة.",
            "سوف أقرأ اليوم بعض الفقرات بصوتي الطبيعي، ولا يهمّ أن أقرأ بسرعة.",
            "اليوم بقرى كم فقرة بصوتي، وما يهمني أقرا بسرعة.",
            "اليوم رح اقرا كم فقرة بصوتي، وما بيهمّني اقرا بسرعة."
    };

    private Dialects() {}

    public static int indexOf(String key) {
        for (int i = 0; i < KEYS.length; i++) if (KEYS[i].equals(key)) return i;
        return 1;
    }

    public static String name(String key) { return NAMES[indexOf(key)]; }

    public static String sample(String key) { return SAMPLES[indexOf(key)]; }

    /** Which country code is the best fit for a dialect, in order. Rank 0 is the real thing. */
    public static final String[][] PREFERENCE = {
            {"EG"},
            {"", "XA", "001"},
            {"SA", "AE", "KW", "QA", "BH", "OM", "YE"},
            {"SY", "LB", "JO", "PS", "IQ"}
    };

    /** 0 = this voice is the dialect itself, 1+ = a stand-in, -1 = not Arabic at all. */
    public static int rank(String key, Locale l) {
        if (l == null || !"ar".equals(l.getLanguage())) return -1;
        String c = l.getCountry() == null ? "" : l.getCountry().toUpperCase(Locale.US);
        String[] prefs = PREFERENCE[indexOf(key)];
        for (int i = 0; i < prefs.length; i++) if (prefs[i].equals(c)) return i;
        return -1;
    }

    /** true when this voice is a fit for the dialect. */
    public static boolean fits(String key, Locale l) {
        if (l == null || !"ar".equals(l.getLanguage())) return false;
        String c = l.getCountry() == null ? "" : l.getCountry().toUpperCase(Locale.US);
        if ("eg".equals(key)) return c.equals("EG");
        if ("gulf".equals(key)) return c.equals("SA") || c.equals("AE") || c.equals("KW")
                || c.equals("QA") || c.equals("BH") || c.equals("OM") || c.equals("YE");
        if ("levant".equals(key)) return c.equals("SY") || c.equals("LB") || c.equals("JO")
                || c.equals("PS") || c.equals("IQ");
        // فصحى: the voices with no country, and any Arabic voice as a last resort.
        return c.isEmpty() || c.equals("XA") || c.equals("001");
    }

    /** The dialect a voice belongs to, for showing next to its name. */
    public static String of(Locale l) {
        for (String k : KEYS) if (fits(k, l)) return k;
        return "";
    }
}
