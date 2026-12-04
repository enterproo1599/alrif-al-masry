package com.minya.roads;

import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.provider.OpenableColumns;
import android.util.Base64;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebView;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.security.SecureRandom;
import java.util.Locale;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import java.util.zip.ZipOutputStream;

import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;

/**
 * NativeBridge — جسر WebView لتطبيق «مدقات غرب غرب المنيا».
 *
 * <p>يُربط بالواجهة كـ {@code window.Android} وتُعرَّض دواله عبر
 * {@code @JavascriptInterface}. ومنه يستدعي التطبيق native لإتمام عمليات
 * لا يدعمها المتصفح: SAF، ZIP/KMZ، PDF، المشاركة، الاهتزاز، PIN.</p>
 *
 * <p><b>تكامل MainActivity:</b></p>
 * <pre>
 *   bridge = new NativeBridge(this);
 *   webView.addJavascriptInterface(bridge, NativeBridge.JS_BRIDGE_NAME); // "Android"
 *
 *   &#64;Override protected void onActivityResult(int req, int res, Intent data) {
 *       super.onActivityResult(req, res, data);
 *       if (bridge != null) bridge.onActivityResult(req, res, data); // إعادة توجيه SAF
 *   }
 *
 *   &#64;Override public void onBackPressed() {
 *       if (bridge != null) { bridge.handleBack(new Runnable() { public void run() { finish(); } }); return; }
 *       super.onBackPressed();
 *   }
 * </pre>
 *
 * <p>كل عمليات الواجهة (تشغيل منتقي SAF، استدعاء JS) تُنفَّذ على خيط الـ UI
 * عبر {@code activity.runOnUiThread(...)}؛ أما عمليات الملفات فتُنفَّذ على خيط
 * الجسر (خارج خيط الـ UI) وهي آمنة.</p>
 *
 * <p>ملاحظة: {@code linkKmz(String,String)} تفتح منتقي SAF (عملية غير متزامنة)
 * لذا تُعيد سلسلة فارغة، ويصل المسار لاحقًا عبر
 * {@code MR.onKmzLinked(name)} و {@code MR.onKmzSaved(name,path)}.</p>
 */
public class NativeBridge {

    /* ===================== ثوابت عامة ===================== */

    /** اسم كائن الجسر داخل الـ WebView (window.Android). */
    public static final String JS_BRIDGE_NAME = "Android";

    /** أكواد طلبات SAF (startActivityForResult). */
    public static final int REQ_LINK_KMZ = 4011;
    public static final int REQ_PICK_KMZ = 4012;
    public static final int REQ_IMPORT_KMZ = 4013;
    public static final int REQ_IMPORT_BACKUP = 4014;

    public static final String MIME_KMZ = "application/vnd.google-earth.kmz";
    public static final String MIME_KML = "application/vnd.google-earth.kml+xml";
    public static final String MIME_JSON = "application/json";
    public static final String MIME_TEXT = "text/plain";

    /** اسم المدخل داخل أرشيف الـ KMZ. */
    public static final String KMZ_ENTRY = "doc.kml";

    /** مجلد المصادر داخل الـ assets. */
    public static final String SOURCES_DIR = "sources";

    /** مجلد أيقونات الـ KMZ داخل الـ assets (تُحزَم في files/). */
    public static final String KMZ_ICONS_DIR = "kmz_icons";

    /** رمز الدخول الافتراضي (قابل للتغيير من الإعدادات). */
    public static final String DEFAULT_PIN = "2026";

    private static final String PREFS = "minya_bridge";
    private static final String P_LOGGED_IN = "logged_in";
    private static final String P_PIN_HASH = "pin_hash";
    private static final String P_PIN_SALT = "pin_salt";
    private static final String P_LINK_URI = "linked_uri";
    private static final String P_LINK_NAME = "linked_name";
    private static final String P_LINK_KMZ = "linked_is_kmz";
    private static final String P_LINK_PATH = "linked_path";
    private static final String P_LAST_SYNC = "last_sync";

    private static final String STATE_FILE = "state.json";
    private static final int PIN_ITERATIONS = 120000;
    private static final int PIN_KEY_BITS = 256;
    private static final int MAX_IMPORT_BYTES = 64 * 1024 * 1024;

    /* ===================== حقول ===================== */

    private static volatile NativeBridge instance;

    private final Activity activity;
    private WebView webView;

    /** KML جاهز للكتابة داخل الملف المرتبط (عند الربط). */
    private String pendingKml;
    private String pendingName;
    /** نوع الملف المطلوب إنشاؤه عند الربط (kmz/kml). */
    private boolean pendingIsKmz;
    private boolean readyNotified;
    private int readyAttempts;

    /* ===================== المُنشئ ===================== */

    public NativeBridge(Activity activity) {
        this.activity = activity;
        instance = this;
        // إشعار JS بأن الجسر جاهز (بعد تحميل الصفحة فعليًا).
        new Handler(Looper.getMainLooper()).postDelayed(new Runnable() {
            public void run() {
                notifyNativeReadyWhenLoaded();
            }
        }, 700);
    }

    /** آخر جسر تم إنشاؤه (تسهيل إعادة توجيه نتائج SAF من MainActivity). */
    public static NativeBridge get() {
        return instance;
    }

    /**
     * إعادة توجيه نتيجة SAF إلى الجسر الحالي — بديل مختصر عن
     * {@code bridge.onActivityResult(...)} داخل MainActivity.
     */
    public static boolean dispatchActivityResult(int requestCode, int resultCode, Intent data) {
        NativeBridge b = instance;
        return b != null && b.onActivityResult(requestCode, resultCode, data);
    }

    /** تمرير الـ WebView صراحةً (أفضل من البحث التلقائي). */
    public void setWebView(WebView w) {
        this.webView = w;
    }

    public Activity getActivity() {
        return activity;
    }

    /* ================================================================
     *  واجهة الجسر مع JavaScript  (window.Android)
     * ================================================================ */

    /** اهتزاز قصير (haptics). */
    @JavascriptInterface
    public void vibrate(int ms) {
        int dur = ms <= 0 ? 12 : ms;
        if (dur > 1000) dur = 1000;
        try {
            Vibrator v = (Vibrator) activity.getSystemService(Context.VIBRATOR_SERVICE);
            if (v == null || !v.hasVibrator()) return;
            if (Build.VERSION.SDK_INT >= 26) {
                v.vibrate(VibrationEffect.createOneShot(dur, VibrationEffect.DEFAULT_AMPLITUDE));
            } else {
                v.vibrate(dur);
            }
        } catch (Throwable ignored) {
        }
    }

    /** قراءة حالة التطبيق المحفوظة — تُعيد JSON أو null. */
    @JavascriptInterface
    public String loadState() {
        try {
            File f = stateFile();
            if (!f.exists()) return null;
            byte[] b = readFile(f);
            if (b == null || b.length == 0) return null;
            String s = new String(b, "UTF-8");
            return s.trim().length() == 0 ? null : s;
        } catch (Throwable t) {
            return null;
        }
    }

    /** حفظ حالة التطبيق (JSON) بشكل ذرّي. */
    @JavascriptInterface
    public void saveState(String json) {
        if (json == null) return;
        try {
            writeFileAtomic(stateFile(), json.getBytes("UTF-8"));
        } catch (Throwable ignored) {
        }
    }

    /**
     * تصدير KMZ/KML إلى مجلد التنزيلات.
     *
    /**
     * تصدير KMZ/KML إلى مجلد التنزيلات.
     * ملاحظة: لا نُطلق MR.onKmzSaved هنا لأن الـ JS سيعتبر الملف "مرتبطًا"
     * (onKmzSaved تضبط settings.linkedName) بينما التصدير لا يعني الربط؛
     * المسار المُعاد هنا يكفي للواجهة.
     *
     * @return مسار الملف المحفوظ أو null عند الفشل.
     */
    @JavascriptInterface
    public String exportKmz(String kml, String name) {
        if (kml == null || kml.length() == 0) {
            error("لا توجد بيانات KML للتصدير");
            return null;
        }
        String fileName = safeFileName(name, "Minya_Roads.kmz");
        boolean zip = isKmzName(fileName);
        try {
            byte[] data = zip ? buildKmzBytes(kml) : kml.getBytes("UTF-8");
            String path = writeToDownloads(fileName, data, mimeFor(fileName));
            return path;
        } catch (Throwable t) {
            error("تعذّر تصدير الملف: " + describe(t));
            return null;
        }
    }

    /**
     * كتابة (فوقwrite) الملف المرتبط عبر SAF.
     * إذا كان الملف الهدف KMZ يُكتب أرشيف ZIP يحتوي على {@code doc.kml}.
     */
    @JavascriptInterface
    public void syncKmz(String kml) {
        if (kml == null) {
            error("لا توجد بيانات KML للمزامنة");
            return;
        }
        Uri uri = linkedUri();
        if (uri == null) {
            error("لا يوجد ملف KMZ مرتبط — اضغط «ربط KMZ» أولًا");
            return;
        }
        String name = linkedName();
        boolean zip = linkedIsKmz();
        try {
            byte[] data = zip ? buildKmzBytes(kml) : kml.getBytes("UTF-8");
            writeToUri(uri, data);
            setPref(P_LAST_SYNC, nowStamp());
            callJs("onKmzSaved", new Object[]{name, uri.toString()});
        } catch (Throwable t) {
            error("تعذّرت المزامنة مع الملف المرتبط: " + describe(t));
        }
    }

    /**
     * ربط ملف KMZ جديد: يفتح منتقي SAF (إنشاء/اختيار ملف)، وعند الاختيار
     * يُكتب المحتوى ويُحفظ الرابط بشكل دائم.
     *
     * @return سلسلة فارغة أثناء فتح المنتقي؛ المسار يصل عبر MR.onKmzLinked/MR.onKmzSaved.
     */
    @JavascriptInterface
    public String linkKmz(String kml, String name) {
        pendingKml = kml;
        pendingName = safeFileName(name, "Minya_Roads.kmz");
        pendingIsKmz = isKmzName(pendingName);
        boolean started = launchCreateDocument(pendingName, mimeFor(pendingName), REQ_LINK_KMZ);
        if (!started) {
            error("تعذر فتح نافذة اختيار الملف");
            pendingKml = null;
        }
        return "";
    }

    /**
     * منتقي SAF لاختيار ملف KMZ/KML مرتبط (بدون كتابة محتوى).
     */
    @JavascriptInterface
    public void pickKmz() {
        if (!launchOpenDocument(REQ_PICK_KMZ, kmzMimeTypes())) {
            error("تعذر فتح نافذة اختيار الملف");
        }
    }

    /** إلغاء الربط مع الملف (مع تحرير صلاحية SAF). */
    @JavascriptInterface
    public void unlinkKmz() {
        Uri uri = linkedUri();
        if (uri != null) {
            try {
                activity.getContentResolver().releasePersistableUriPermission(uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
            } catch (Throwable ignored) {
            }
        }
        clearLink();
    }

    /** استيراد KMZ/KML: منتقي SAF ثم MR.onKmzImported(text,name). */
    @JavascriptInterface
    public void importKmz() {
        if (!launchOpenDocument(REQ_IMPORT_KMZ, kmzMimeTypes())) {
            error("تعذر فتح نافذة اختيار الملف");
        }
    }

    /** حفظ نسخة احتياطية JSON في التنزيلات ثم MR.onBackupSaved(name,path). */
    @JavascriptInterface
    public void saveBackup(String json, String name) {
        if (json == null) {
            error("لا توجد بيانات للنسخ الاحتياطي");
            return;
        }
        String fileName = safeFileName(name, "minya_backup.json");
        if (!fileName.toLowerCase(Locale.US).endsWith(".json")) fileName = fileName + ".json";
        try {
            String path = writeToDownloads(fileName, json.getBytes("UTF-8"), MIME_JSON);
            callJs("onBackupSaved", new Object[]{fileName, path});
        } catch (Throwable t) {
            error("تعذّر حفظ النسخة الاحتياطية: " + describe(t));
        }
    }

    /** استيراد نسخة احتياطية: منتقي SAF ثم MR.onBackupImported(text,name). */
    @JavascriptInterface
    public void importBackup() {
        if (!launchOpenDocument(REQ_IMPORT_BACKUP, backupMimeTypes())) {
            error("تعذر فتح نافذة اختيار الملف");
        }
    }

    /** حالة الجلسة (تسجيل دخول). */
    @JavascriptInterface
    public boolean isLoggedIn() {
        return getPrefs().getBoolean(P_LOGGED_IN, false);
    }

    /** ضبط حالة الجلسة. */
    @JavascriptInterface
    public void setLoggedIn(boolean on) {
        getPrefs().edit().putBoolean(P_LOGGED_IN, on).apply();
    }

    /** التحقق من رمز الدخول (مخزّن كـ PBKDF2 + salt، وليس نصًا صريحًا). */
    @JavascriptInterface
    public boolean verifyPin(String pin) {
        if (pin == null || pin.length() == 0) return false;
        String saltB64 = getPref(P_PIN_SALT);
        String hash = getPref(P_PIN_HASH);
        if (saltB64 == null || hash == null) {
            // لا يوجد رمز مخصص بعد → الرمز الافتراضي.
            return DEFAULT_PIN.equals(pin);
        }
        byte[] salt;
        try {
            salt = Base64.decode(saltB64, Base64.NO_WRAP);
        } catch (Throwable t) {
            return false;
        }
        String h = hashPin(pin, salt);
        return h != null && h.equals(hash);
    }

    /** تعيين رمز دخول جديد. */
    @JavascriptInterface
    public void setPin(String pin) {
        if (pin == null || pin.length() == 0) return;
        try {
            byte[] salt = new byte[16];
            new SecureRandom().nextBytes(salt);
            String h = hashPin(pin, salt);
            if (h == null) return;
            getPrefs().edit()
                    .putString(P_PIN_SALT, Base64.encodeToString(salt, Base64.NO_WRAP))
                    .putString(P_PIN_HASH, h)
                    .apply();
        } catch (Throwable ignored) {
        }
    }

    /** هل تم تعيين رمز دخول مخصص؟ */
    public boolean hasCustomPin() {
        return getPref(P_PIN_HASH) != null && getPref(P_PIN_SALT) != null;
    }

    /** فتح ملف PDF من assets/sources عبر PdfActivity. */
    @JavascriptInterface
    public void openPdf(String assetPath) {
        final String asset = resolveSourceAsset(assetPath);
        if (asset == null) {
            error("مسار ملف PDF غير صالح");
            return;
        }
        final Activity a = activity;
        a.runOnUiThread(new Runnable() {
            public void run() {
                if (launchPdfActivity(a, asset)) return;
                if (launchPdfExternally(a, asset)) return;
                error("عارض ملفات PDF غير متاح");
            }
        });
    }

    /** مشاركة نص عبر قائمة المشاركة النظامية. */
    @JavascriptInterface
    public void shareText(final String text, final String name) {
        final Activity a = activity;
        a.runOnUiThread(new Runnable() {
            public void run() {
                try {
                    Intent i = new Intent(Intent.ACTION_SEND);
                    i.setType("text/plain; charset=utf-8");
                    i.putExtra(Intent.EXTRA_SUBJECT, name == null ? "" : name);
                    i.putExtra(Intent.EXTRA_TITLE, name == null ? "" : name);
                    i.putExtra(Intent.EXTRA_TEXT, text == null ? "" : text);
                    a.startActivity(Intent.createChooser(i, name == null ? "مشاركة" : name));
                } catch (Throwable t) {
                    error("تعذّرت المشاركة: " + describe(t));
                }
            }
        });
    }

    /**
     * قراءة ملف نصي من {@code assets/sources/}.
     * ترفض المسارات المطلقة وأي محاولة للعبور خارج المجلد ("..").
     *
     * @return نص الملف أو null عند الفشل/الرفض.
     */
    @JavascriptInterface
    public String readAsset(String path) {
        String asset = resolveSourceAsset(path);
        if (asset == null) return null;
        try {
            InputStream in = activity.getAssets().open(asset);
            try {
                byte[] b = readStream(in, MAX_IMPORT_BYTES);
                return b == null ? null : new String(b, "UTF-8");
            } finally {
                closeQuietly(in);
            }
        } catch (Throwable t) {
            return null;
        }
    }

    /* ================================================================
     *  معالجة نتائج SAF  (تُستدعى من MainActivity.onActivityResult)
     * ================================================================ */

    /**
     * إعادة توجيه نتائج SAF إلى الجسر.
     *
     * @return true إذا كان الطلب خاصًا بالجسر (فيُعدّ مستهلكًا).
     */
    public boolean onActivityResult(int requestCode, int resultCode, Intent data) {
        switch (requestCode) {
            case REQ_LINK_KMZ:
                handlePickedKmz(requestCode, resultCode, data, true);
                return true;
            case REQ_PICK_KMZ:
                handlePickedKmz(requestCode, resultCode, data, false);
                return true;
            case REQ_IMPORT_KMZ:
                handleImportedKmz(resultCode, data);
                return true;
            case REQ_IMPORT_BACKUP:
                handleImportedBackup(resultCode, data);
                return true;
            default:
                return false;
        }
    }

    /** أسماء بديلة تسهّل الربط مع MainActivity. */
    public boolean handleActivityResult(int requestCode, int resultCode, Intent data) {
        return onActivityResult(requestCode, resultCode, data);
    }

    public boolean onResult(int requestCode, int resultCode, Intent data) {
        return onActivityResult(requestCode, resultCode, data);
    }

    private void handlePickedKmz(int requestCode, int resultCode, Intent data, boolean writePending) {
        if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
            // إلغاء المستخدم — لا خطأ.
            if (requestCode == REQ_LINK_KMZ) pendingKml = null;
            return;
        }
        Uri uri = data.getData();
        String name = displayName(uri);
        if (name == null || name.length() == 0) name = (pendingName == null ? "" : pendingName);
        // ملف بلا امتداد: نتبع نوع الملف المطلوب عند الربط.
        boolean isKmz = isKmzName(name)
                || (pendingIsKmz && !name.toLowerCase(Locale.US).endsWith(".kml"));
        try {
            persistPermission(uri, data);
        } catch (Throwable ignored) {
        }
        // حفظ الربط الدائم.
        setPref(P_LINK_URI, uri.toString());
        setPref(P_LINK_NAME, name);
        setPref(P_LINK_KMZ, isKmz ? "1" : "0");
        setPref(P_LINK_PATH, uri.toString());

        if (writePending && pendingKml != null) {
            try {
                byte[] payload = isKmz ? buildKmzBytes(pendingKml) : pendingKml.getBytes("UTF-8");
                writeToUri(uri, payload);
            } catch (Throwable t) {
                error("تعذّرت الكتابة داخل الملف المختار: " + describe(t));
            }
        }
        pendingKml = null;
        setPref(P_LAST_SYNC, nowStamp());
        // MR.onKmzLinked هو الإشعار المعتمد للربط؛ الـ JS بعدها يستدعي syncKmz
        // (المزامنة الأولية) وهي التي تُطلق MR.onKmzSaved.
        callJs("onKmzLinked", new Object[]{name});
    }

    private void handleImportedKmz(int resultCode, Intent data) {
        if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) return;
        Uri uri = data.getData();
        String name = displayName(uri);
        try {
            byte[] raw = readUriBytes(uri);
            String text = null;
            if (raw != null && looksLikeZip(raw)) {
                text = kmlFromZip(raw);
            } else if (raw != null) {
                text = new String(raw, "UTF-8");
            }
            if (text == null || text.trim().length() == 0) {
                error("الملف المختار لا يحتوي على بيانات KML صالحة");
                return;
            }
            callJs("onKmzImported", new Object[]{text, name});
        } catch (Throwable t) {
            error("تعذّر قراءة الملف: " + describe(t));
        }
    }

    private void handleImportedBackup(int resultCode, Intent data) {
        if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) return;
        Uri uri = data.getData();
        String name = displayName(uri);
        try {
            byte[] raw = readUriBytes(uri);
            if (raw == null || raw.length == 0) {
                error("الملف المختار فارغ");
                return;
            }
            callJs("onBackupImported", new Object[]{new String(raw, "UTF-8"), name});
        } catch (Throwable t) {
            error("تعذّر قراءة النسخة الاحتياطية: " + describe(t));
        }
    }

    /* ================================================================
     *  تشغيل منتقي SAF
     * ================================================================ */

    private boolean launchOpenDocument(final int reqCode, final String[] mimeTypes) {
        final Activity a = activity;
        // يُبنى الـ Intent على الخيط الحالي (ل detecting الأخطاء مبكرًا)
        // ثم يُشغَّل على خيط الـ UI لأن startActivityForResult عملية واجهة.
        final Intent intent;
        try {
            intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            intent.addCategory(Intent.CATEGORY_OPENABLE);
            intent.setType("*/*");
            if (mimeTypes != null && mimeTypes.length > 0) {
                intent.putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes);
            }
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
        } catch (Throwable t) {
            return false;
        }
        a.runOnUiThread(new Runnable() {
            public void run() {
                try {
                    a.startActivityForResult(intent, reqCode);
                } catch (Throwable ignored) {
                }
            }
        });
        return true;
    }

    private boolean launchCreateDocument(final String name, final String mime, final int reqCode) {
        final Activity a = activity;
        final Intent intent;
        try {
            intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
            intent.addCategory(Intent.CATEGORY_OPENABLE);
            intent.setType(mime == null || mime.length() == 0 ? "application/octet-stream" : mime);
            intent.putExtra(Intent.EXTRA_TITLE, name);
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
        } catch (Throwable t) {
            return false;
        }
        a.runOnUiThread(new Runnable() {
            public void run() {
                try {
                    a.startActivityForResult(intent, reqCode);
                } catch (Throwable ignored) {
                }
            }
        });
        return true;
    }

    private String[] kmzMimeTypes() {
        return new String[]{MIME_KMZ, MIME_KML, "application/zip", "application/octet-stream", "text/xml", "text/plain"};
    }

    private String[] backupMimeTypes() {
        return new String[]{MIME_JSON, "text/json", "application/octet-stream", MIME_TEXT};
    }

    private void persistPermission(Uri uri, Intent data) {
        try {
            int flags = data.getFlags() & (Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
            if (flags == 0) {
                flags = Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION;
            }
            activity.getContentResolver().takePersistableUriPermission(uri, flags);
        } catch (Throwable ignored) {
        }
    }

    /* ================================================================
     *  واجهة JS (window.MR)
     * ================================================================ */

    /**
     * إشعار JS بأن الجسر جاهز. آمن للاستدعاء أكثر من مرة (عملية idempotent في JS).
     * يُستدعى تلقائيًا عند جاهزية الصفحة، أو يدويًا من MainActivity
     * داخل {@code onPageFinished(...)}.
     */
    public void notifyNativeReady() {
        readyNotified = true;
        callJs("onNativeReady", new Object[0]);
    }

    /**
     * إشعار تلقائي بعد تحميل صفحة assets/index.html فعلًا
     * (evaluating JS قبل التحميل يُهدر الاستدعاء).
     */
    private void notifyNativeReadyWhenLoaded() {
        WebView w = webView();
        String url = null;
        if (w != null) {
            try {
                url = w.getUrl();
            } catch (Throwable ignored) {
            }
        }
        boolean loaded = url != null && url.length() > 0 && !"about:blank".equals(url);
        if (!loaded) {
            readyAttempts++;
            if (readyAttempts < 40) {
                new Handler(Looper.getMainLooper()).postDelayed(new Runnable() {
                    public void run() {
                        notifyNativeReadyWhenLoaded();
                    }
                }, 400);
            }
            return;
        }
        if (readyNotified) return;
        notifyNativeReady();
    }

    /** واجهة استجابة زر الرجوع. */
    public interface BackCallback {
        void onBackResult(boolean handled);
    }

    /**
     * سؤال JS عن معالجة زر الرجوع.
     * النتيجة arrives بشكل غير متزامن عبر evaluateJavascript.
     */
    public void requestBack(final BackCallback cb) {
        evalJs("(function(){try{var m=window.MR;if(m&&typeof m.onBack==='function'){return m.onBack()?1:0;}}catch(e){}return 0;})()",
                new ValueCallback<String>() {
                    public void onReceiveValue(String value) {
                        boolean handled = false;
                        if (value != null) {
                            String v = value.trim();
                            handled = "1".equals(v) || "true".equals(v) || "\"true\"".equals(v);
                        }
                        if (cb != null) cb.onBackResult(handled);
                    }
                });
    }

    /**Handling لزر الرجوع: ينفّذ {@code onNotHandled} إن لم يعالج JS الرجوع. */
    public void handleBack(final Runnable onNotHandled) {
        requestBack(new BackCallback() {
            public void onBackResult(boolean handled) {
                if (handled) return;
                if (onNotHandled == null) return;
                final Runnable r = onNotHandled;
                activity.runOnUiThread(r);
            }
        });
    }

    private void callJs(final String method, final Object[] args) {
        StringBuilder sb = new StringBuilder();
        sb.append("(function(){try{var m=window.MR;if(!m){return false;}var f=m['").append(method).append("'];");
        sb.append("if(typeof f!=='function'){return false;}var a=[];");
        if (args != null) {
            for (int i = 0; i < args.length; i++) {
                sb.append("a.push(").append(jsValue(args[i])).append(");");
            }
        }
        sb.append("f.apply(m,a);return true;}catch(e){return false;}})();");
        evalJs(sb.toString(), null);
    }

    private void evalJs(final String script, final ValueCallback<String> cb) {
        final Activity a = activity;
        if (a == null) return;
        a.runOnUiThread(new Runnable() {
            public void run() {
                WebView w = webView();
                if (w == null) {
                    if (cb != null) cb.onReceiveValue(null);
                    return;
                }
                try {
                    w.evaluateJavascript(script, cb);
                } catch (Throwable t) {
                    if (cb != null) cb.onReceiveValue(null);
                }
            }
        });
    }

    /** تحويل قيمة Java إلى تعبير JS صالح. */
    private String jsValue(Object o) {
        if (o == null) return "null";
        if (o instanceof Boolean) return ((Boolean) o).booleanValue() ? "true" : "false";
        if (o instanceof Number) return String.valueOf(o);
        return jsString(String.valueOf(o));
    }

    private String jsString(String s) {
        StringBuilder sb = new StringBuilder("\"");
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            int code = c;
            if (c == '\\') {
                sb.append("\\\\");
            } else if (c == '"') {
                sb.append("\\\"");
            } else if (c == '\'') {
                sb.append("\\'");
            } else if (c == '\n') {
                sb.append("\\n");
            } else if (c == '\r') {
                sb.append("\\r");
            } else if (c == '\t') {
                sb.append("\\t");
            } else if (c == '\b') {
                sb.append("\\b");
            } else if (c == '\f') {
                sb.append("\\f");
            } else if (c == '<') {
                sb.append("\\u003c");
            } else if (c == '>') {
                sb.append("\\u003e");
            } else if (c == '&') {
                sb.append("\\u0026");
            } else if (code == 0x2028) {
                sb.append("\\u2028");
            } else if (code == 0x2029) {
                sb.append("\\u2029");
            } else if (code < 0x20) {
                sb.append("\\u");
                String hex = Integer.toHexString(code);
                for (int p = hex.length(); p < 4; p++) sb.append('0');
                sb.append(hex);
            } else {
                sb.append(c);
            }
        }
        sb.append("\"");
        return sb.toString();
    }

    private void error(String msg) {
        callJs("onKmzError", new Object[]{msg == null ? "حدث خطأ" : msg});
    }

    /* ================================================================
     *  البحث عن WebView
     * ================================================================ */

    public WebView webView() {
        if (webView != null) return webView;
        WebView w = findWebViewByReflection();
        if (w == null) w = findWebViewInTree(activity.findViewById(android.R.id.content));
        if (w == null) w = findWebViewInTree(activity.getWindow().getDecorView());
        if (w != null) webView = w;
        return webView;
    }

    private WebView findWebViewByReflection() {
        try {
            String[] getters = {"getWebView", "getWebview", "webView", "getView"};
            for (int i = 0; i < getters.length; i++) {
                try {
                    Method m = activity.getClass().getMethod(getters[i]);
                    Object o = m.invoke(activity);
                    if (o instanceof WebView) return (WebView) o;
                } catch (Throwable ignored) {
                }
            }
            String[] fields = {"webView", "mWebView", "wv", "webview", "view"};
            for (int i = 0; i < fields.length; i++) {
                try {
                    Field f = activity.getClass().getDeclaredField(fields[i]);
                    f.setAccessible(true);
                    Object o = f.get(activity);
                    if (o instanceof WebView) return (WebView) o;
                } catch (Throwable ignored) {
                }
            }
        } catch (Throwable ignored) {
        }
        return null;
    }

    private WebView findWebViewInTree(View v) {
        if (v == null) return null;
        if (v instanceof WebView) return (WebView) v;
        if (v instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) v;
            int n = g.getChildCount();
            for (int i = 0; i < n; i++) {
                WebView w = findWebViewInTree(g.getChildAt(i));
                if (w != null) return w;
            }
        }
        return null;
    }

    /* ================================================================
     *  أدوات الملفات والـ ZIP
     * ================================================================ */

    /** بناء أرشيف KMZ يحتوي على doc.kml (+ أيقونات files/ إن وُجدت). */
    private byte[] buildKmzBytes(String kml) throws IOException {
        ByteArrayOutputStream bos = new ByteArrayOutputStream(Math.max(1024, kml.length() * 2));
        ZipOutputStream zos = new ZipOutputStream(bos);
        try {
            zos.putNextEntry(new ZipEntry(KMZ_ENTRY));
            zos.write(kml.getBytes("UTF-8"));
            zos.closeEntry();
            addKmzIcons(zos);
        } finally {
            try {
                zos.finish();
            } catch (Throwable ignored) {
            }
            closeQuietly(zos);
        }
        return bos.toByteArray();
    }

    /** إضافة أيقونات assets/kmz_icons إلى داخل files/ بالأرشيف. */
    private void addKmzIcons(ZipOutputStream zos) {
        String[] names;
        try {
            names = activity.getAssets().list(KMZ_ICONS_DIR);
        } catch (Throwable t) {
            names = null;
        }
        if (names == null) return;
        for (int i = 0; i < names.length; i++) {
            String n = names[i];
            if (n == null || n.length() == 0) continue;
            if (n.indexOf('/') >= 0 || n.indexOf('\\') >= 0 || n.startsWith(".")) continue;
            if (!n.toLowerCase(Locale.US).endsWith(".png")) continue;
            try {
                InputStream in = activity.getAssets().open(KMZ_ICONS_DIR + "/" + n);
                byte[] data;
                try {
                    data = readStream(in, 4 * 1024 * 1024);
                } finally {
                    closeQuietly(in);
                }
                if (data == null) continue;
                zos.putNextEntry(new ZipEntry("files/" + n));
                zos.write(data);
                zos.closeEntry();
            } catch (Throwable ignored) {
            }
        }
    }

    /** استخراج نص KML من أرشيف ZIP (doc.kml أولًا، وإلا أول ملف kml). */
    private String kmlFromZip(byte[] zipBytes) throws IOException {
        ZipInputStream zin = new ZipInputStream(new java.io.ByteArrayInputStream(zipBytes));
        String fallback = null;
        try {
            ZipEntry e;
            while ((e = zin.getNextEntry()) != null) {
                if (e.isDirectory()) continue;
                String n = e.getName();
                if (n == null) continue;
                String lower = n.toLowerCase(Locale.US);
                if (lower.equals(KMZ_ENTRY) || lower.endsWith("/" + KMZ_ENTRY)) {
                    return new String(readStream(zin, MAX_IMPORT_BYTES), "UTF-8");
                }
                if (lower.endsWith(".kml") && fallback == null) {
                    fallback = new String(readStream(zin, MAX_IMPORT_BYTES), "UTF-8");
                }
            }
        } finally {
            closeQuietly(zin);
        }
        return fallback;
    }

    private boolean looksLikeZip(byte[] b) {
        return b != null && b.length >= 4 && b[0] == 'P' && b[1] == 'K'
                && (b[2] == 3 || b[2] == 5 || b[2] == 7);
    }

    private void writeToUri(Uri uri, byte[] data) throws IOException {
        ContentResolver cr = activity.getContentResolver();
        OutputStream os = null;
        try {
            os = cr.openOutputStream(uri, "wt");   // اقتطاع + كتابة
        } catch (Throwable ignored) {
        }
        if (os == null) {
            try {
                os = cr.openOutputStream(uri, "w"); // بعض المزوّدين لا تدعم "wt"
            } catch (Throwable t) {
                throw new IOException("تعذر فتح الملف للكتابة");
            }
        }
        if (os == null) throw new IOException("تعذر فتح الملف للكتابة");
        try {
            os.write(data);
            os.flush();
        } finally {
            closeQuietly(os);
        }
    }

    /** كتابة ملف في مجلد التنزيلات (MediaStore على API 29+، وOtherwise الملفات العامة). */
    private String writeToDownloads(String name, byte[] data, String mime) throws IOException {
        if (Build.VERSION.SDK_INT >= 29) return writeToMediaStore(name, data, mime);
        return writeToLegacyDownloads(name, data);
    }

    private String writeToMediaStore(String name, byte[] data, String mime) throws IOException {
        ContentResolver cr = activity.getContentResolver();
        ContentValues cv = new ContentValues();
        cv.put("display_name", name);
        cv.put("mime_type", mime);
        cv.put("relative_path", Environment.DIRECTORY_DOWNLOADS + "/");
        cv.put("is_pending", 1);
        Uri item = cr.insert(Uri.parse("content://media/external/downloads"), cv);
        if (item == null) throw new IOException("تعذر إنشاء الملف في التنزيلات");
        try {
            OutputStream os = cr.openOutputStream(item);
            if (os == null) throw new IOException("تعذر فتح الملف للكتابة");
            try {
                os.write(data);
                os.flush();
            } finally {
                closeQuietly(os);
            }
        } catch (Throwable t) {
            try {
                cr.delete(item, null, null);
            } catch (Throwable ignored) {
            }
            throw (t instanceof IOException) ? (IOException) t : new IOException(describe(t));
        }
        ContentValues done = new ContentValues();
        done.put("is_pending", 0);
        try {
            cr.update(item, done, null, null);
        } catch (Throwable ignored) {
        }
        String real = dataColumn(item);
        if (real != null && real.length() > 0) return real;
        return Environment.DIRECTORY_DOWNLOADS + "/" + name;
    }

    private String writeToLegacyDownloads(String name, byte[] data) throws IOException {
        File dir = null;
        boolean hasPermission = false;
        if (Build.VERSION.SDK_INT >= 23) {
            try {
                hasPermission = activity.checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                        == PackageManager.PERMISSION_GRANTED;
            } catch (Throwable ignored) {
            }
        } else {
            hasPermission = true;
        }
        if (hasPermission) {
            try {
                dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
            } catch (Throwable ignored) {
            }
        }
        if (dir == null) dir = activity.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
        if (dir == null) dir = new File(activity.getFilesDir(), "Downloads");
        if (!dir.exists() && !dir.mkdirs()) throw new IOException("تعذر إنشاء مجلد التنزيلات");
        File f = uniqueFile(dir, name);
        FileOutputStream fos = new FileOutputStream(f);
        try {
            fos.write(data);
            fos.flush();
        } finally {
            closeQuietly(fos);
        }
        return f.getAbsolutePath();
    }

    private File uniqueFile(File dir, String name) {
        File f = new File(dir, name);
        if (!f.exists()) return f;
        int dot = name.lastIndexOf('.');
        String base = dot > 0 ? name.substring(0, dot) : name;
        String ext = dot > 0 ? name.substring(dot) : "";
        for (int i = 1; i < 1000; i++) {
            File cand = new File(dir, base + " (" + i + ")" + ext);
            if (!cand.exists()) return cand;
        }
        return new File(dir, base + "-" + System.currentTimeMillis() + ext);
    }

    private File stateFile() {
        return new File(activity.getFilesDir(), STATE_FILE);
    }

    private void writeFileAtomic(File target, byte[] data) throws IOException {
        File tmp = new File(target.getParentFile(), target.getName() + ".tmp");
        FileOutputStream fos = new FileOutputStream(tmp);
        try {
            fos.write(data);
            fos.flush();
            fos.getFD().sync();
        } finally {
            closeQuietly(fos);
        }
        if (target.exists() && !target.delete()) {
            // لا يمكن الحذف — نكتب مباشرة.
            FileOutputStream direct = new FileOutputStream(target);
            try {
                direct.write(data);
                direct.flush();
            } finally {
                closeQuietly(direct);
            }
            tmp.delete();
            return;
        }
        if (!tmp.renameTo(target)) {
            FileOutputStream direct = new FileOutputStream(target);
            try {
                direct.write(data);
                direct.flush();
            } finally {
                closeQuietly(direct);
            }
            tmp.delete();
        }
    }

    private byte[] readFile(File f) throws IOException {
        FileInputStream in = new FileInputStream(f);
        try {
            return readStream(in, MAX_IMPORT_BYTES);
        } finally {
            closeQuietly(in);
        }
    }

    private byte[] readStream(InputStream in, int max) throws IOException {
        if (in == null) return null;
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int total = 0;
        int n;
        while ((n = in.read(buf)) > 0) {
            total += n;
            if (max > 0 && total > max) throw new IOException("الملف كبير جدًا");
            bos.write(buf, 0, n);
        }
        return bos.toByteArray();
    }

    private byte[] readUriBytes(Uri uri) throws IOException {
        InputStream in = activity.getContentResolver().openInputStream(uri);
        if (in == null) throw new IOException("تعذر فتح الملف");
        try {
            return readStream(in, MAX_IMPORT_BYTES);
        } finally {
            closeQuietly(in);
        }
    }

    /* ================================================================
     *  أدوات مساعدة
     * ================================================================ */

    /**
     * تحويل مسار المصدر إلى مسار داخل assets/sources/.
     * يرفض المسارات المطلقة وأي ".." (path traversal).
     *
     * @return المسار المؤهل أو null.
     */
    private String resolveSourceAsset(String path) {
        if (path == null) return null;
        String p = path.trim();
        if (p.length() == 0) return null;
        // رفض المسارات المطلقة (Unix / Windows / content / file).
        if (p.startsWith("/") || p.startsWith("\\") || p.contains("://")) return null;
        if (p.length() > 1 && p.charAt(1) == ':') return null;
        p = p.replace('\\', '/');
        String[] parts = p.split("/");
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < parts.length; i++) {
            String part = parts[i];
            if (part.length() == 0 || ".".equals(part)) continue;
            if ("..".equals(part)) return null;              // منع الخروج من المجلد
            if (part.indexOf(':') >= 0) return null;
            if (sb.length() > 0) sb.append('/');
            sb.append(part);
        }
        String rel = sb.toString();
        if (rel.length() == 0) return null;
        if (rel.startsWith(SOURCES_DIR + "/")) {
            rel = rel.substring(SOURCES_DIR.length() + 1);
        } else if (rel.equals(SOURCES_DIR)) {
            return null;
        } else if (rel.indexOf('/') >= 0) {
            // مسارات أعمق داخل sources مسموحة فقط إذا كانت داخل المجلد.
            // (لا ".." أعلاه) — نسمح بها.
        }
        if (rel.length() == 0) return null;
        return SOURCES_DIR + "/" + rel;
    }

    private String displayName(Uri uri) {
        String name = null;
        Cursor c = null;
        try {
            c = activity.getContentResolver().query(uri,
                    new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null);
            if (c != null && c.moveToFirst()) {
                int i = c.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                if (i >= 0 && !c.isNull(i)) name = c.getString(i);
            }
        } catch (Throwable ignored) {
        } finally {
            if (c != null) {
                try {
                    c.close();
                } catch (Throwable ignored) {
                }
            }
        }
        if (name == null || name.length() == 0) name = uri.getLastPathSegment();
        if (name == null) name = "file";
        return name;
    }

    private String dataColumn(Uri uri) {
        Cursor c = null;
        try {
            c = activity.getContentResolver().query(uri,
                    new String[]{"_data"}, null, null, null);
            if (c != null && c.moveToFirst()) {
                int i = c.getColumnIndex("_data");
                if (i >= 0 && !c.isNull(i)) return c.getString(i);
            }
        } catch (Throwable ignored) {
        } finally {
            if (c != null) {
                try {
                    c.close();
                } catch (Throwable ignored) {
                }
            }
        }
        return null;
    }

    /** تنظيف اسم الملف من المحارف الخطرة. */
    private String safeFileName(String name, String fallback) {
        String n = name == null ? "" : name.trim();
        if (n.length() == 0) n = fallback;
        n = n.replace('\\', '/');
        int slash = n.lastIndexOf('/');
        if (slash >= 0) n = n.substring(slash + 1);
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < n.length(); i++) {
            char c = n.charAt(i);
            if (c == '/' || c == '\\' || c == ':' || c == '*' || c == '?' || c == '"'
                    || c == '<' || c == '>' || c == '|' || c == 0) {
                sb.append('_');
            } else {
                sb.append(c);
            }
        }
        String out = sb.toString().trim();
        if (out.length() == 0 || ".".equals(out) || "..".equals(out)) out = fallback;
        if (out.startsWith("..")) out = "_" + out;   // منع أي تلاعب بمسار الملف
        return out;
    }

    private boolean isKmzName(String name) {
        return name != null && name.toLowerCase(Locale.US).endsWith(".kmz");
    }

    private String mimeFor(String name) {
        String n = name == null ? "" : name.toLowerCase(Locale.US);
        if (n.endsWith(".kmz")) return MIME_KMZ;
        if (n.endsWith(".kml")) return MIME_KML;
        if (n.endsWith(".json")) return MIME_JSON;
        return MIME_TEXT;
    }

    private String nowStamp() {
        try {
            return new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(new java.util.Date());
        } catch (Throwable t) {
            return String.valueOf(System.currentTimeMillis());
        }
    }

    private String describe(Throwable t) {
        if (t == null) return "خطأ غير معروف";
        String m = t.getMessage();
        return (m == null || m.length() == 0) ? t.getClass().getSimpleName() : m;
    }

    private void closeQuietly(java.io.Closeable c) {
        if (c == null) return;
        try {
            c.close();
        } catch (Throwable ignored) {
        }
    }

    /* ================================================================
     *  التفضيلات و PIN
     * ================================================================ */

    private SharedPreferences getPrefs() {
        return activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    private String getPref(String key) {
        try {
            return getPrefs().getString(key, null);
        } catch (Throwable t) {
            return null;
        }
    }

    private void setPref(String key, String value) {
        try {
            SharedPreferences.Editor e = getPrefs().edit();
            if (value == null) e.remove(key);
            else e.putString(key, value);
            e.apply();
        } catch (Throwable ignored) {
        }
    }

    /** PBKDF2 مع salt عشوائي (SHA-256، وSHA-1 كبديل على API < 26). */
    private String hashPin(String pin, byte[] salt) {
        String hash = pbkdf2(pin, salt, "PBKDF2WithHmacSHA256");
        if (hash == null) hash = pbkdf2(pin, salt, "PBKDF2WithHmacSHA1");
        return hash;
    }

    private String pbkdf2(String pin, byte[] salt, String algo) {
        try {
            SecretKeyFactory f = SecretKeyFactory.getInstance(algo);
            PBEKeySpec spec = new PBEKeySpec(pin.toCharArray(), salt, PIN_ITERATIONS, PIN_KEY_BITS);
            byte[] key = f.generateSecret(spec).getEncoded();
            spec.clearPassword();
            return Base64.encodeToString(key, Base64.NO_WRAP);
        } catch (Throwable t) {
            return null;
        }
    }

    /* ================================================================
     *  حالة الربط (SAF)
     * ================================================================ */

    public Uri linkedUri() {
        String s = getPref(P_LINK_URI);
        if (s == null || s.length() == 0) return null;
        try {
            return Uri.parse(s);
        } catch (Throwable t) {
            return null;
        }
    }

    public String linkedName() {
        String s = getPref(P_LINK_NAME);
        return (s == null || s.length() == 0) ? "" : s;
    }

    public boolean linkedIsKmz() {
        return "1".equals(getPref(P_LINK_KMZ));
    }

    public String linkedPath() {
        String s = getPref(P_LINK_PATH);
        return (s == null || s.length() == 0) ? "" : s;
    }

    public boolean hasLinkedKmz() {
        return linkedUri() != null;
    }

    public String lastSync() {
        String s = getPref(P_LAST_SYNC);
        return (s == null) ? "" : s;
    }

    private void clearLink() {
        try {
            getPrefs().edit()
                    .remove(P_LINK_URI)
                    .remove(P_LINK_NAME)
                    .remove(P_LINK_KMZ)
                    .remove(P_LINK_PATH)
                    .remove(P_LAST_SYNC)
                    .apply();
        } catch (Throwable ignored) {
        }
    }

    /* ================================================================
     *  PDF
     * ================================================================ */

    /**
     * تشغيل PdfActivity مع مسار الأصل.
     * يجرّب أولًا دالة ثابتة (open/start/...) إن وُجدت، ثم Intent مع extras.
     */
    private boolean launchPdfActivity(Activity a, String asset) {
        Class<?> cls = null;
        try {
            cls = Class.forName("com.minya.roads.PdfActivity");
        } catch (Throwable t) {
            cls = null;
        }
        if (cls == null) return false;
        String base = baseName(asset);
        String[] variants = {asset, base};
        String[] names = {"open", "openPdf", "start", "show", "view", "launch", "openFile"};
        Class[][] sigs = {
                {Activity.class, String.class},
                {Context.class, String.class},
                {String.class},
                {Context.class, String.class, String.class}
        };
        for (int v = 0; v < variants.length; v++) {
            for (int n = 0; n < names.length; n++) {
                for (int s = 0; s < sigs.length; s++) {
                    try {
                        Method m = cls.getMethod(names[n], sigs[s]);
                        Object target = Modifier.isStatic(m.getModifiers()) ? null : cls.newInstance();
                        Object[] callArgs = buildPdfArgs(sigs[s], a, variants[v], base);
                        m.invoke(target, callArgs);
                        return true;
                    } catch (Throwable ignored) {
                    }
                }
            }
        }
        try {
            Intent i = new Intent(a, cls);
            i.putExtra("path", asset);
            i.putExtra("asset", asset);
            i.putExtra("assetPath", asset);
            i.putExtra("source", asset);
            i.putExtra("file", asset);
            i.putExtra("name", base);
            a.startActivity(i);
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    private Object[] buildPdfArgs(Class[] sig, Activity a, String asset, String base) {
        if (sig.length == 3) return new Object[]{a, asset, base};
        if (sig.length == 2) return new Object[]{a, asset};
        return new Object[]{asset};
    }

    /** بديل: فتح الملف عبر مزوّد الملفات (SourceProvider) أو أي تطبيق PDF. */
    private boolean launchPdfExternally(Activity a, String asset) {
        String base = baseName(asset);
        String[] paths = {"sources/" + base, base, "asset/sources/" + base};
        for (int idx = 0; idx < paths.length; idx++) {
            try {
                Uri u = Uri.parse("content://com.minya.roads.files/" + paths[idx]);
                Intent view = new Intent(Intent.ACTION_VIEW);
                view.setDataAndType(u, "application/pdf");
                view.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                a.startActivity(view);
                return true;
            } catch (Throwable ignored) {
            }
        }
        return false;
    }

    private String baseName(String path) {
        if (path == null) return "";
        String p = path.replace('\\', '/');
        int slash = p.lastIndexOf('/');
        return slash >= 0 ? p.substring(slash + 1) : p;
    }
}
