package com.minya.roads;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.Build;
import android.util.Log;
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
import java.util.Locale;

/**
 * Prefs — غلاف حول {@link SharedPreferences} + إدارة حالة التطبيق (state.json) + رمز الدخول.
 *
 * <p>المسؤوليات:
 * <ul>
 *   <li>تخزين إعدادات صغيرة (الجلسة، آخر مزامنة، اسم الملف المرتبط، اسم المستخدم).</li>
 *   <li>قراءة/كتابة <code>state.json</code> داخل ملفات التطبيق الخاصة، والكتابة <b>ذرّية</b>
 *       (ملف مؤقت + flush + fsync + rename) فلا يبقى الملف نصف مكتوب عند انقطاع الكهرباء.</li>
 *   <li>حماية رمز الدخول: يُخزَّن فقط كـ PBKDF2 hash + ملح عشوائي عبر {@link Crypto}.
 *       الرمز الافتراضي "2026" يُشفَّر ويُخزَّن عند أول تشغيل.</li>
 *   <li>واجهة الجسر (window.Android): {@code isLoggedIn}، {@code setLoggedIn}،
 *       {@code verifyPin}، {@code setPin}.</li>
 * </ul>
 *
 * <p>ملاحظة أمنية: قبل الكتابة تُنظَّف الحالة من مفاتيح PIN الحسّاسة، فلا يُخزَّن
 * رمز الدخول نصًّا صريحًا في أي ملف على الجهاز.
 */
public class Prefs {

    public static final String TAG = "MinyaPrefs";

    /** اسم ملف التفضيلات. */
    public static final String PREFS_NAME = "minya_roads";

    /** اسم ملف الحالة داخل ملفات التطبيق. */
    public static final String STATE_FILE = "state.json";

    /** اسم الملف المؤقت المستخدم في الكتابة الذرّية. */
    public static final String STATE_TMP_FILE = "state.json.tmp";

    /** الرمز الافتراضي (يُشفَّر ولا يُخزَّن نصًّا). */
    public static final String DEFAULT_PIN = "2026";

    /* ---------- مفاتيح التفضيلات ---------- */
    public static final String KEY_LOGGED_IN = "session.logged_in";
    public static final String KEY_PIN_HASH = "auth.pin_hash";
    public static final String KEY_PIN_CHANGED = "auth.pin_changed";
    public static final String KEY_LAST_SYNC = "kmz.last_sync";
    public static final String KEY_LINKED_NAME = "kmz.linked_name";
    public static final String KEY_AUTO_SYNC = "kmz.auto_sync";
    public static final String KEY_USER_NAME = "app.user_name";
    public static final String KEY_STATE_SAVED_AT = "state.saved_at";
    public static final String KEY_STATE_VERSION = "state.version";

    private final Context context;
    private final SharedPreferences prefs;

    /* ============================================================
       الإنشاء
       ============================================================ */

    public Prefs(Context context) {
        this(context, PREFS_NAME);
    }

    public Prefs(Context context, String prefsName) {
        if (context == null) {
            throw new IllegalArgumentException("context is required");
        }
        Context app = context.getApplicationContext();
        this.context = (app != null) ? app : context;
        this.prefs = this.context.getSharedPreferences(
                (prefsName == null || prefsName.length() == 0) ? PREFS_NAME : prefsName,
                Context.MODE_PRIVATE);
        // أول تشغيل: نخزّن بصمة الرمز الافتراضي "2026" (مشفّرة) إن لم تكن موجودة.
        ensureDefaultPin();
    }

    /* ============================================================
       غلاف SharedPreferences
       ============================================================ */

    public SharedPreferences sp() {
        return prefs;
    }

    public Context context() {
        return context;
    }

    public String getString(String key, String def) {
        try {
            return prefs.getString(key, def);
        } catch (RuntimeException e) {
            return def;
        }
    }

    public void putString(String key, String value) {
        SharedPreferences.Editor editor = prefs.edit();
        if (value == null) {
            editor.remove(key);
        } else {
            editor.putString(key, value);
        }
        editor.apply();
    }

    public boolean getBoolean(String key, boolean def) {
        try {
            return prefs.getBoolean(key, def);
        } catch (RuntimeException e) {
            return def;
        }
    }

    public void putBoolean(String key, boolean value) {
        prefs.edit().putBoolean(key, value).apply();
    }

    public int getInt(String key, int def) {
        try {
            return prefs.getInt(key, def);
        } catch (RuntimeException e) {
            return def;
        }
    }

    public void putInt(String key, int value) {
        prefs.edit().putInt(key, value).apply();
    }

    public long getLong(String key, long def) {
        try {
            return prefs.getLong(key, def);
        } catch (RuntimeException e) {
            return def;
        }
    }

    public void putLong(String key, long value) {
        prefs.edit().putLong(key, value).apply();
    }

    public void remove(String key) {
        prefs.edit().remove(key).apply();
    }

    public void clearAll() {
        prefs.edit().clear().apply();
    }

    /* ---------- إعدادات مختارة ---------- */

    public String getUserName() {
        return getString(KEY_USER_NAME, "");
    }

    public void setUserName(String name) {
        putString(KEY_USER_NAME, name == null ? "" : name);
    }

    public String getLinkedName() {
        return getString(KEY_LINKED_NAME, "");
    }

    public void setLinkedName(String name) {
        putString(KEY_LINKED_NAME, name == null ? "" : name);
    }

    public String getLastSync() {
        return getString(KEY_LAST_SYNC, "");
    }

    public void setLastSync(String stamp) {
        putString(KEY_LAST_SYNC, stamp == null ? "" : stamp);
    }

    public boolean isAutoSync() {
        return getBoolean(KEY_AUTO_SYNC, true);
    }

    public void setAutoSync(boolean on) {
        putBoolean(KEY_AUTO_SYNC, on);
    }

    /* ============================================================
       الجلسة (window.Android.isLoggedIn / setLoggedIn)
       ============================================================ */

    @JavascriptInterface
    public boolean isLoggedIn() {
        return getBoolean(KEY_LOGGED_IN, false);
    }

    @JavascriptInterface
    public void setLoggedIn(boolean loggedIn) {
        prefs.edit().putBoolean(KEY_LOGGED_IN, loggedIn).commit();
    }

    /* ============================================================
       رمز الدخول (window.Android.verifyPin / setPin)
       ============================================================ */

    /**
     * يتحقق من الرمز مقابل البصمة المخزّنة (مقارنة ثابتة الزمن).
     *
     * @param pin الرمز المُدخل من المستخدم.
     * @return true إذا كان صحيحًا.
     */
    @JavascriptInterface
    public boolean verifyPin(String pin) {
        if (pin == null) {
            return false;
        }
        String stored = getString(KEY_PIN_HASH, null);
        if (stored == null || !Crypto.isValidStoredHash(stored)) {
            // لا توجد بصمة صالحة — نعيد إنشاء بصمة الرمز الافتراضي ثم نتحقق.
            ensureDefaultPin();
            stored = getString(KEY_PIN_HASH, null);
        }
        if (stored == null) {
            return false;
        }
        try {
            return Crypto.verify(pin, stored);
        } catch (RuntimeException e) {
            Log.w(TAG, "PIN verification failed: " + e.getMessage());
            return false;
        }
    }

    /**
     * يغيّر رمز الدخول: يُشفَّر الرمز الجديد ويُخزَّن كتجزئة فقط.
     * تُقبل 4 أرقام فقط لتتوافق مع لوحة المفاتيح في الواجهة.
     */
    @JavascriptInterface
    public void setPin(String pin) {
        changePin(pin);
    }

    /**
     * نسخة تُعيد النتيجة للاستخدام داخل الكود الأصلي.
     *
     * @return true إذا تم حفظ الرمز الجديد.
     */
    public synchronized boolean changePin(String pin) {
        if (!isValidPin(pin)) {
            Log.w(TAG, "PIN rejected: must be exactly 4 digits");
            return false;
        }
        try {
            String hash = Crypto.hashPin(pin, Crypto.DEFAULT_ITERATIONS, Build.VERSION.SDK_INT);
            prefs.edit()
                    .putString(KEY_PIN_HASH, hash)
                    .putBoolean(KEY_PIN_CHANGED, true)
                    .commit();
            return true;
        } catch (RuntimeException e) {
            Log.w(TAG, "failed to store PIN hash: " + e.getMessage());
            return false;
        }
    }

    /**
     * أول تشغيل: يشفّر الرمز الافتراضي "2026" ويخزّنه (hash + ملح) إذا لم توجد بصمة.
     *
     * @return true إذا تم إنشاء البصمة الآن.
     */
    public synchronized boolean ensureDefaultPin() {
        String stored = getString(KEY_PIN_HASH, null);
        if (stored != null && stored.length() > 0 && Crypto.isValidStoredHash(stored)) {
            return false;
        }
        try {
            String hash = Crypto.hashPin(DEFAULT_PIN, Crypto.DEFAULT_ITERATIONS, Build.VERSION.SDK_INT);
            prefs.edit()
                    .putString(KEY_PIN_HASH, hash)
                    .putBoolean(KEY_PIN_CHANGED, false)
                    .commit();
            Log.i(TAG, "default PIN initialised (hashed, never stored in plaintext)");
            return true;
        } catch (RuntimeException e) {
            Log.e(TAG, "failed to initialise default PIN: " + e.getMessage());
            return false;
        }
    }

    /** هل تم تغيير الرمز عن الافتراضي؟ */
    public boolean isPinChanged() {
        return getBoolean(KEY_PIN_CHANGED, false);
    }

    /** لا تُرجع بصمة الرمز كاملة خارجيًا — للاختبارات الداخلية فقط. */
    public String getPinHash() {
        return getString(KEY_PIN_HASH, null);
    }

    private static boolean isValidPin(String pin) {
        if (pin == null) {
            return false;
        }
        String trimmed = pin.trim();
        if (trimmed.length() != 4) {
            return false;
        }
        for (int i = 0; i < trimmed.length(); i++) {
            char c = trimmed.charAt(i);
            if (c < '0' || c > '9') {
                return false;
            }
        }
        return true;
    }

    /* ============================================================
       state.json — قراءة/كتابة ذرّية
       ============================================================ */

    public File filesDir() {
        return context.getFilesDir();
    }

    public File stateFile() {
        File dir = filesDir();
        return (dir == null) ? null : new File(dir, STATE_FILE);
    }

    /**
     * يقرأ محتوى state.json (أو null إذا لم يوجد).
     */
    public String loadState() {
        File target = stateFile();
        if (target == null) {
            return null;
        }
        if (target.exists()) {
            String content = readFile(target);
            if (content != null) {
                return content;
            }
        }
        // احتياط: لو فشلت القراءة نجرّب الملف المؤقت.
        File dir = filesDir();
        if (dir == null) {
            return null;
        }
        File tmp = new File(dir, STATE_TMP_FILE);
        if (tmp.exists()) {
            return readFile(tmp);
        }
        return null;
    }

    /**
     * يكتب state.json كتابة ذرّية:
     * ملف مؤقت ← flush ← fsync ← rename (عملية واحدة على نظام الملفات).
     *
     * @param json محتوى JSON (تُنظَّف منه مفاتيح PIN قبل الكتابة).
     * @return true عند النجاح.
     */
    public boolean saveState(String json) {
        if (json == null) {
            return false;
        }
        String clean = JsonSanitizer.sanitize(json);
        if (clean == null) {
            Log.w(TAG, "state rejected: malformed JSON");
            return false;
        }
        File dir = filesDir();
        if (dir == null) {
            return false;
        }
        if (!dir.exists() && !dir.mkdirs()) {
            Log.w(TAG, "cannot create files dir");
            return false;
        }
        File tmp = new File(dir, STATE_TMP_FILE);
        File target = new File(dir, STATE_FILE);

        FileOutputStream fos = null;
        try {
            fos = new FileOutputStream(tmp, false);
            fos.write(clean.getBytes("UTF-8"));
            fos.flush();
            fos.getFD().sync();
        } catch (IOException e) {
            Log.w(TAG, "state write failed: " + e.getMessage());
            closeQuietly(fos);
            if (tmp.exists()) {
                tmp.delete();
            }
            return false;
        } finally {
            closeQuietly(fos);
        }

        // استبدال ذرّي: rename على نفس نظام الملفات عملية واحدة.
        boolean ok = tmp.renameTo(target);
        if (!ok) {
            // احتياط لنظم الملفات التي لا تدعم rename فوق ملف موجود.
            ok = copyFile(tmp, target);
            if (tmp.exists()) {
                tmp.delete();
            }
        }
        if (ok) {
            prefs.edit().putLong(KEY_STATE_SAVED_AT, System.currentTimeMillis()).apply();
        } else {
            Log.w(TAG, "state rename failed");
        }
        return ok;
    }

    /** يحذف ملف الحالة (مع ملفه المؤقت). */
    public boolean clearState() {
        File target = stateFile();
        File dir = filesDir();
        File tmp = (dir == null) ? null : new File(dir, STATE_TMP_FILE);
        boolean ok = true;
        if (target != null && target.exists()) {
            ok = target.delete() && ok;
        }
        if (tmp != null && tmp.exists()) {
            tmp.delete();
        }
        return ok;
    }

    /** آخر وقت حفظ للحالة (بالميلي ثانية) أو 0. */
    public long getStateSavedAt() {
        return getLong(KEY_STATE_SAVED_AT, 0L);
    }

    private static String readFile(File file) {
        FileInputStream in = null;
        try {
            in = new FileInputStream(file);
            ByteArrayOutputStream out = new ByteArrayOutputStream((int) Math.max(file.length(), 1024L));
            byte[] buffer = new byte[8192];
            int read;
            while ((read = in.read(buffer)) > 0) {
                out.write(buffer, 0, read);
            }
            return out.toString("UTF-8");
        } catch (IOException e) {
            Log.w(TAG, "read failed: " + e.getMessage());
            return null;
        } finally {
            closeQuietly(in);
        }
    }

    private static boolean copyFile(File from, File to) {
        InputStream in = null;
        OutputStream out = null;
        try {
            in = new FileInputStream(from);
            out = new FileOutputStream(to, false);
            byte[] buffer = new byte[8192];
            int read;
            while ((read = in.read(buffer)) > 0) {
                out.write(buffer, 0, read);
            }
            out.flush();
            ((FileOutputStream) out).getFD().sync();
            return true;
        } catch (IOException e) {
            Log.w(TAG, "copy failed: " + e.getMessage());
            return false;
        } finally {
            closeQuietly(in);
            closeQuietly(out);
        }
    }

    private static void closeQuietly(java.io.Closeable c) {
        if (c == null) {
            return;
        }
        try {
            c.close();
        } catch (IOException ignored) {
            // لا شيء
        }
    }

    /* ============================================================
       الجسر: window.Android
       ============================================================ */

    /**
     * كائن جسر جاهز للتسجيل في WebView:
     * <pre>webView.addJavascriptInterface(new Prefs.Bridge(prefs), "Android");</pre>
     */
    public static final class Bridge {

        private final Prefs prefs;

        public Bridge(Prefs prefs) {
            if (prefs == null) {
                throw new IllegalArgumentException("prefs is required");
            }
            this.prefs = prefs;
        }

        public Prefs prefs() {
            return prefs;
        }

        @JavascriptInterface
        public boolean isLoggedIn() {
            return prefs.isLoggedIn();
        }

        @JavascriptInterface
        public void setLoggedIn(boolean loggedIn) {
            prefs.setLoggedIn(loggedIn);
        }

        @JavascriptInterface
        public boolean verifyPin(String pin) {
            return prefs.verifyPin(pin);
        }

        @JavascriptInterface
        public void setPin(String pin) {
            prefs.setPin(pin);
        }
    }

    /** اختصار: كائن جسر مرتبط بهذه النسخة. */
    public Bridge bridge() {
        return new Bridge(this);
    }

    /* ============================================================
       استدعاء window.MR من الكود الأصلي
       ============================================================ */

    /** اسم دالة window.MR التي تُرجع true إذا تعاملت مع زر الرجوع. */
    public static final String MR_ON_BACK = "onBack";

    /** اسم دالة window.MR التي تُستدعى عند جاهزية الواجهة. */
    public static final String MR_ON_NATIVE_READY = "onNativeReady";

    /** استقبال نتيجة استدعاء window.MR. */
    public interface MrCallback {
        void onResult(boolean handled);
    }

    /**
     * ينادي دالة على window.MR (مثل onBack أو onNativeReady) ويعيد النتيجة.
     * تُستدعى النتيجة في الخيط الرئيسي (رد evaluateJavascript).
     */
    public static void callMr(final WebView webView, final String method, final MrCallback callback) {
        if (webView == null || method == null || !isSafeMethodName(method)) {
            if (callback != null) {
                callback.onResult(false);
            }
            return;
        }
        String js = "(function(){try{var m=window.MR;"
                + "if(!m||typeof m['" + method + "']!=='function')return false;"
                + "return m['" + method + "']()===true;}catch(e){return false;}})()";
        try {
            webView.evaluateJavascript(js, new ValueCallback<String>() {
                @Override
                public void onReceiveValue(String value) {
                    boolean handled = "true".equalsIgnoreCase(value == null ? "" : value.trim());
                    if (callback != null) {
                        callback.onResult(handled);
                    }
                }
            });
        } catch (Throwable t) {
            Log.w(TAG, "callMr failed: " + t.getMessage());
            if (callback != null) {
                callback.onResult(false);
            }
        }
    }

    private static boolean isSafeMethodName(String method) {
        if (method.length() == 0 || method.length() > 64) {
            return false;
        }
        for (int i = 0; i < method.length(); i++) {
            char c = method.charAt(i);
            boolean ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
                    || (c >= '0' && c <= '9') || c == '_' || c == '$';
            if (!ok) {
                return false;
            }
        }
        return true;
    }

    /* ============================================================
       تنقية JSON: منع تخزين PIN نصًّا + التحقق من صحة البنية
       ============================================================ */

    static final class JsonSanitizer {

        private final String s;
        private int i;

        private JsonSanitizer(String s) {
            this.s = s;
        }

        /**
         * ينسخ JSON بعد حذف مفاتيح PIN الحسّاسة، ويتحقق من صحة البنية.
         *
         * @return JSON نظيف، أو null إذا كان البنية غير صالحة.
         */
        static String sanitize(String json) {
            if (json == null) {
                return null;
            }
            String text = json.trim();
            if (text.length() == 0) {
                return null;
            }
            JsonSanitizer p = new JsonSanitizer(text);
            StringBuilder out = new StringBuilder(text.length());
            p.skipWs();
            if (!p.value(out)) {
                return null;
            }
            p.skipWs();
            if (p.i != text.length()) {
                return null;
            }
            return out.toString();
        }

        private void skipWs() {
            while (i < s.length()) {
                char c = s.charAt(i);
                if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
                    i++;
                } else {
                    break;
                }
            }
        }

        /** out == null يعني: تخطَّ القيمة دون نسخها. */
        private boolean value(StringBuilder out) {
            skipWs();
            if (i >= s.length()) {
                return false;
            }
            char c = s.charAt(i);
            if (c == '{') {
                return object(out);
            }
            if (c == '[') {
                return array(out);
            }
            if (c == '"') {
                return string(out);
            }
            if (c == 't') {
                return literal("true", out);
            }
            if (c == 'f') {
                return literal("false", out);
            }
            if (c == 'n') {
                return literal("null", out);
            }
            return number(out);
        }

        private boolean object(StringBuilder out) {
            i++; // {
            boolean written = false;
            skipWs();
            if (i < s.length() && s.charAt(i) == '}') {
                i++;
                if (out != null) {
                    out.append("{}");
                }
                return true;
            }
            while (true) {
                skipWs();
                if (i >= s.length() || s.charAt(i) != '"') {
                    return false;
                }
                int keyStart = i;
                String key = rawString();
                if (key == null) {
                    return false;
                }
                int keyEnd = i;
                skipWs();
                if (i >= s.length() || s.charAt(i) != ':') {
                    return false;
                }
                i++;
                boolean sensitive = isSensitiveKey(key);
                if (!sensitive && out != null) {
                    if (written) {
                        out.append(',');
                    }
                    out.append(s, keyStart, keyEnd);
                    out.append(':');
                }
                if (!value(sensitive ? null : out)) {
                    return false;
                }
                if (!sensitive) {
                    written = true;
                }
                skipWs();
                if (i >= s.length()) {
                    return false;
                }
                char c = s.charAt(i);
                if (c == ',') {
                    i++;
                    continue;
                }
                if (c == '}') {
                    i++;
                    if (out != null) {
                        out.append('}');
                    }
                    return true;
                }
                return false;
            }
        }

        private boolean array(StringBuilder out) {
            i++; // [
            boolean written = false;
            skipWs();
            if (i < s.length() && s.charAt(i) == ']') {
                i++;
                if (out != null) {
                    out.append("[]");
                }
                return true;
            }
            while (true) {
                if (out != null && written) {
                    out.append(',');
                }
                if (!value(out)) {
                    return false;
                }
                written = true;
                skipWs();
                if (i >= s.length()) {
                    return false;
                }
                char c = s.charAt(i);
                if (c == ',') {
                    i++;
                    continue;
                }
                if (c == ']') {
                    i++;
                    if (out != null) {
                        out.append(']');
                    }
                    return true;
                }
                return false;
            }
        }

        private boolean string(StringBuilder out) {
            int start = i;
            if (rawString() == null) {
                return false;
            }
            if (out != null) {
                out.append(s, start, i);
            }
            return true;
        }

        private boolean literal(String lit, StringBuilder out) {
            if (!s.startsWith(lit, i)) {
                return false;
            }
            if (out != null) {
                out.append(lit);
            }
            i += lit.length();
            return true;
        }

        private boolean number(StringBuilder out) {
            int start = i;
            if (i < s.length() && (s.charAt(i) == '-' || s.charAt(i) == '+')) {
                i++;
            }
            int digits = 0;
            while (i < s.length() && s.charAt(i) >= '0' && s.charAt(i) <= '9') {
                i++;
                digits++;
            }
            if (i < s.length() && s.charAt(i) == '.') {
                i++;
                while (i < s.length() && s.charAt(i) >= '0' && s.charAt(i) <= '9') {
                    i++;
                    digits++;
                }
            }
            if (digits == 0) {
                return false;
            }
            if (i < s.length() && (s.charAt(i) == 'e' || s.charAt(i) == 'E')) {
                i++;
                if (i < s.length() && (s.charAt(i) == '-' || s.charAt(i) == '+')) {
                    i++;
                }
                int expDigits = 0;
                while (i < s.length() && s.charAt(i) >= '0' && s.charAt(i) <= '9') {
                    i++;
                    expDigits++;
                }
                if (expDigits == 0) {
                    return false;
                }
            }
            if (out != null) {
                out.append(s, start, i);
            }
            return true;
        }

        /** يقرأ نصًا بين علامتَي تنصيص ويعيد قيمته مفكوكة الترميز. */
        private String rawString() {
            if (i >= s.length() || s.charAt(i) != '"') {
                return null;
            }
            i++;
            StringBuilder sb = new StringBuilder();
            while (i < s.length()) {
                char c = s.charAt(i++);
                if (c == '"') {
                    return sb.toString();
                }
                if (c == '\\') {
                    if (i >= s.length()) {
                        return null;
                    }
                    char e = s.charAt(i++);
                    switch (e) {
                        case 'n':
                            sb.append('\n');
                            break;
                        case 't':
                            sb.append('\t');
                            break;
                        case 'r':
                            sb.append('\r');
                            break;
                        case 'b':
                            sb.append('\b');
                            break;
                        case 'f':
                            sb.append('\f');
                            break;
                        case '"':
                            sb.append('"');
                            break;
                        case '\\':
                            sb.append('\\');
                            break;
                        case '/':
                            sb.append('/');
                            break;
                        case 'u':
                            if (i + 4 > s.length()) {
                                return null;
                            }
                            String hex = s.substring(i, i + 4);
                            i += 4;
                            try {
                                sb.append((char) Integer.parseInt(hex, 16));
                            } catch (NumberFormatException ex) {
                                return null;
                            }
                            break;
                        default:
                            sb.append(e);
                            break;
                    }
                } else {
                    sb.append(c);
                }
            }
            return null;
        }

        /** مفاتيح لا يجوز تخزينها (رمز الدخول أو بصمته). */
        private static boolean isSensitiveKey(String key) {
            if (key == null) {
                return false;
            }
            String k = key.trim().toLowerCase(Locale.US);
            return "pin".equals(k)
                    || "pinhash".equals(k)
                    || "pin_hash".equals(k)
                    || "pinsalt".equals(k)
                    || "pin_salt".equals(k)
                    || "pinhashv2".equals(k)
                    || "pin_hash_v2".equals(k)
                    || "authpin".equals(k)
                    || "auth_pin".equals(k);
        }
    }
}
