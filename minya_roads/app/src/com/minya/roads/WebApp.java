package com.minya.roads;

import android.annotation.SuppressLint;
import android.annotation.TargetApi;
import android.app.Activity;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import android.provider.MediaStore;
import android.provider.OpenableColumns;
import android.util.Base64;
import android.util.Log;
import android.view.View;
import android.webkit.ConsoleMessage;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.Closeable;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Array;
import java.security.SecureRandom;
import java.security.spec.KeySpec;
import java.util.Collection;
import java.util.Map;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import java.util.zip.ZipOutputStream;

import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;

/**
 * WebApp — غلاف (wrapper) حول الـ WebView:
 *
 * <ul>
 *   <li>يهيّئ إعدادات WebView كما يطلب العقد (JS + DOM storage + file access...).</li>
 *   <li>يحمّل {@code file:///android_asset/index.html}.</li>
 *   <li>يوفّر {@link #callJs(String, Object...)} لاستدعاء دوال JS مع هروب JSON صحيح.</li>
 *   <li>يحتوي الجسر {@code window.Android} في inner class باسم
 *       {@link AndroidBridge} (كل الكود الأصلي داخل هذا الملف).</li>
 * </ul>
 *
 * <p>التوافق: Java 7 فقط (بلا lambdas / streams / Optional / java.time) — بلا AndroidX.</p>
 */
public class WebApp {

    public static final String TAG = "MinyaWeb";

    /** عنوان صفحة الواجهة داخل الأصول. */
    public static final String INDEX_URL = "file:///android_asset/index.html";

    /** اسم الكائن Native-exposed داخل الجافاسكربت. */
    public static final String BRIDGE_NAME = "Android";

    /** نداء الجاهزية — يُستدعى بعد انتهاء تحميل الصفحة. */
    public static final String JS_ON_NATIVE_READY = "window.MR.onNativeReady()";

    /** نداء زر الرجوع — يرجع true إذا تعاملت الواجهة مع الرجوع. */
    public static final String JS_ON_BACK = "window.MR && window.MR.onBack()";

    private final MainActivity host;
    private final WebView webView;
    private final AndroidBridge bridge;

    private boolean pageReady = false;

    public WebApp(MainActivity host, WebView webView) {
        this.host = host;
        this.webView = webView;
        this.bridge = new AndroidBridge(host, this);
    }

    public WebView getWebView() {
        return webView;
    }

    public AndroidBridge getBridge() {
        return bridge;
    }

    /** هل انتهى تحميل الصفحة؟ */
    public boolean isPageReady() {
        return pageReady;
    }

    /* ------------------------------------------------------------------ */
    /* الإعداد                                                             */
    /* ------------------------------------------------------------------ */

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    public void configure() {
        WebSettings s = webView.getSettings();

        // ----- إعدادات إلزامية حسب العقد -----
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(true);
        s.setAllowContentAccess(true);
        s.setAllowFileAccessFromFileURLs(true);
        s.setAllowUniversalAccessFromFileURLs(true);
        s.setMediaPlaybackRequiresUserGesture(false);

        // ----- إعدادات إضافية走得قة للعرض داخل التطبيق -----
        s.setCacheMode(WebSettings.LOAD_DEFAULT);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);
        s.setDisplayZoomControls(false);
        s.setUseWideViewPort(false);
        s.setLoadWithOverviewMode(false);
        s.setJavaScriptCanOpenWindowsAutomatically(false);
        s.setDefaultTextEncodingName("UTF-8");
        s.setTextZoom(100);
        s.setGeolocationEnabled(true);

        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        webView.setBackgroundColor(0xFF07101F);
        webView.setVerticalScrollBarEnabled(false);
        webView.setHorizontalScrollBarEnabled(false);

        try {
            WebView.setWebContentsDebuggingEnabled(true);
        } catch (Throwable ignored) {
            // غير متاح على بعض الأجهزة — لا يهم
        }

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                pageReady = true;
                notifyNativeReady();
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, String url) {
                // التطبيق يعمل بالكامل offline — نمنع أي محاولة خروج لصفحة خارجية
                if (url == null) {
                    return false;
                }
                if (url.startsWith("file:///android_asset/")) {
                    return false;
                }
                return true;
            }
        });

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onConsoleMessage(ConsoleMessage cm) {
                Log.i(TAG, cm.message() + " @" + cm.sourceId() + ":" + cm.lineNumber());
                return true;
            }
        });

        // جسر window.Android
        webView.addJavascriptInterface(bridge, BRIDGE_NAME);
    }

    /** تحميل واجهة التطبيق. */
    public void loadIndex() {
        try {
            webView.loadUrl(INDEX_URL);
        } catch (Throwable t) {
            Log.e(TAG, "loadUrl failed", t);
        }
    }

    /* ------------------------------------------------------------------ */
    /* نداءات JS                                                          */
    /* ------------------------------------------------------------------ */

    /**
     * ينفّذ دالة JavaScript مع هروب صحيح للوسائط (JSON escaping).
     *
     * <p>أمثلة:</p>
     * <pre>
     *   callJs("MR.onKmzLinked", "Minya_Roads.kmz");
     *   callJs("MR.onKmzImported", kmlText, "file.kmz");
     * </pre>
     *
     * @param fn   مسار الدالة: {@code "MR.onKmzLinked"} أو {@code "window.MR.onKmzLinked"}
     *             أو اسم دالة مجرّد (تُفترض داخل {@code window.MR}).
     * @param args وسائط تُحوَّل إلى JSON literals بشكل آمن.
     */
    public void callJs(String fn, Object... args) {
        callJsAsync(fn, null, args);
    }

    /**
     * نفس {@link #callJs(String, Object...)} مع callback ل接收 نتيجة التنفيذ.
     */
    public void callJsAsync(String fn, final ValueCallback<String> callback, Object... args) {
        if (webView == null) {
            return;
        }
        final String js = buildJsCall(fn, args);
        runOnUi(new Runnable() {
            @Override
            public void run() {
                try {
                    webView.evaluateJavascript(js, callback);
                } catch (Throwable t) {
                    Log.w(TAG, "evaluateJavascript failed: " + js, t);
                    if (callback != null) {
                        try {
                            callback.onReceiveValue(null);
                        } catch (Throwable ignored) {
                        }
                    }
                }
            }
        });
    }

    /**
     * يبني نص JavaScript صالحاً لتنفيذ دالة مع وسائط JSON مهيّأة.
     * النص الناتج آمن دائماً ولا ينكسر مهما كان محتوى الوسائط.
     */
    public static String buildJsCall(String fn, Object[] args) {
        String path = normalizeJsPath(fn);
        StringBuilder sb = new StringBuilder();
        sb.append("(function(){try{");
        if (path.endsWith(")")) {
            // نداء جاهز — نستخدمه كما هو
            sb.append("return (").append(path).append(");");
        } else {
            sb.append("var f=").append(path).append(";");
            sb.append("if(typeof f!=='function')return null;");
            sb.append("return f(");
            appendArgs(sb, args);
            sb.append(");");
        }
        sb.append("}catch(e){if(window.console&&console.error)console.error(e);return null;}})()");
        return sb.toString();
    }

    /** يوحّد مسار الدالة ليصبح دائماً مُرجعاً من window. */
    private static String normalizeJsPath(String fn) {
        String p = fn == null ? "" : fn.trim();
        if (p.length() == 0) {
            return "window.MR";
        }
        if (p.startsWith("window.")) {
            return p;
        }
        if (p.indexOf('.') >= 0) {
            return "window." + p;
        }
        // دالة بلا namespace — نفترض أنها من واجهة MR
        return "window.MR." + p;
    }

    private static void appendArgs(StringBuilder sb, Object[] args) {
        if (args == null || args.length == 0) {
            return;
        }
        for (int i = 0; i < args.length; i++) {
            if (i > 0) {
                sb.append(',');
            }
            sb.append(toJsonLiteral(args[i]));
        }
    }

    /* ------------------------------------------------------------------ */
    /* تحويل القيم إلى JSON                                                */
    /* ------------------------------------------------------------------ */

    /** يحوّل أي قيمة إلى JSON literal صالح (نص / رقم / boolean / null). */
    public static String toJsonLiteral(Object value) {
        StringBuilder sb = new StringBuilder();
        writeJson(value, sb);
        return sb.toString();
    }

    private static void writeJson(Object value, StringBuilder sb) {
        if (value == null) {
            sb.append("null");
            return;
        }
        if (value instanceof Boolean) {
            sb.append(((Boolean) value).booleanValue() ? "true" : "false");
            return;
        }
        if (value instanceof Character) {
            writeJsonString(value.toString(), sb);
            return;
        }
        if (value instanceof Number) {
            if (value instanceof Double || value instanceof Float) {
                double d = ((Number) value).doubleValue();
                if (Double.isNaN(d) || Double.isInfinite(d)) {
                    sb.append("null");
                    return;
                }
            }
            sb.append(value.toString());
            return;
        }
        if (value instanceof Map) {
            writeMap((Map<?, ?>) value, sb);
            return;
        }
        if (value instanceof Collection) {
            writeCollection((Collection<?>) value, sb);
            return;
        }
        if (value.getClass().isArray()) {
            writeArray(value, sb);
            return;
        }
        writeJsonString(value.toString(), sb);
    }

    private static void writeMap(Map<?, ?> map, StringBuilder sb) {
        sb.append('{');
        boolean first = true;
        for (Map.Entry<?, ?> entry : map.entrySet()) {
            if (!first) {
                sb.append(',');
            }
            first = false;
            writeJsonString(String.valueOf(entry.getKey()), sb);
            sb.append(':');
            writeJson(entry.getValue(), sb);
        }
        sb.append('}');
    }

    private static void writeCollection(Collection<?> list, StringBuilder sb) {
        sb.append('[');
        boolean first = true;
        for (Object item : list) {
            if (!first) {
                sb.append(',');
            }
            first = false;
            writeJson(item, sb);
        }
        sb.append(']');
    }

    private static void writeArray(Object array, StringBuilder sb) {
        sb.append('[');
        int len = Array.getLength(array);
        for (int i = 0; i < len; i++) {
            if (i > 0) {
                sb.append(',');
            }
            writeJson(Array.get(array, i), sb);
        }
        sb.append(']');
    }

    /**
     * كتابة نص داخل JSON string مع الهروب الكامل.
     * كل المحارف غير الـ ASCII تُكتب بترميز يونيكود هروب (backslash-u) لضمان سلامة النقل إلى WebView.
     */
    private static void writeJsonString(String text, StringBuilder sb) {
        sb.append('"');
        if (text != null) {
            int n = text.length();
            for (int i = 0; i < n; i++) {
                char c = text.charAt(i);
                switch (c) {
                    case '"':
                        sb.append("\\\"");
                        break;
                    case '\\':
                        sb.append("\\\\");
                        break;
                    case '\b':
                        sb.append("\\b");
                        break;
                    case '\f':
                        sb.append("\\f");
                        break;
                    case '\n':
                        sb.append("\\n");
                        break;
                    case '\r':
                        sb.append("\\r");
                        break;
                    case '\t':
                        sb.append("\\t");
                        break;
                    default:
                        if (c < 0x20 || c > 0x7E) {
                            sb.append("\\u");
                            String hex = Integer.toHexString(c);
                            for (int k = hex.length(); k < 4; k++) {
                                sb.append('0');
                            }
                            sb.append(hex);
                        } else {
                            sb.append(c);
                        }
                        break;
                }
            }
        }
        sb.append('"');
    }

    /* ------------------------------------------------------------------ */
    /* الجاهزية                                                           */
    /* ------------------------------------------------------------------ */

    /** ينتظر ظهور {@code window.MR} ثم ينادي {@code window.MR.onNativeReady()}. */
    public void notifyNativeReady() {
        waitForNativeReady(0);
    }

    private void waitForNativeReady(final int attempt) {
        final String probe = "(typeof window.MR === 'object' && typeof window.MR.onNativeReady === 'function')";
        runOnUi(new Runnable() {
            @Override
            public void run() {
                if (webView == null) {
                    return;
                }
                try {
                    webView.evaluateJavascript(probe, new ValueCallback<String>() {
                        @Override
                        public void onReceiveValue(String value) {
                            if ("true".equals(value)) {
                                runOnUi(new Runnable() {
                                    @Override
                                    public void run() {
                                        try {
                                            webView.evaluateJavascript(JS_ON_NATIVE_READY, null);
                                        } catch (Throwable t) {
                                            Log.w(TAG, "onNativeReady failed", t);
                                        }
                                    }
                                });
                            } else if (attempt < 24) {
                                webView.postDelayed(new Runnable() {
                                    @Override
                                    public void run() {
                                        waitForNativeReady(attempt + 1);
                                    }
                                }, 250L);
                            }
                        }
                    });
                } catch (Throwable t) {
                    Log.w(TAG, "probe failed", t);
                }
            }
        });
    }

    /* ------------------------------------------------------------------ */
    /* نتائج Activity (SAF)                                               */
    /* ------------------------------------------------------------------ */

    /** يمرّر نتيجة منتقي الملفات إلى الجسر. يعيد true إذا كانت النتيجة تخصّنا. */
    public boolean handleActivityResult(int requestCode, int resultCode, Intent data) {
        return bridge.handleActivityResult(requestCode, resultCode, data);
    }

    /** ينفّذ كود على الـ UI thread. */
    private void runOnUi(Runnable r) {
        if (host != null) {
            host.runOnUiThread(r);
        } else {
            r.run();
        }
    }

    /* ================================================================== */
    /*                            الجسر الأصلي                            */
    /* ================================================================== */

    /**
     * الجسر: {@code window.Android} — كل الدوال معلَّمة بـ {@link JavascriptInterface}.
     *
     * <p>كل الكود هنا self-contained: لا يعتمد على AndroidX ولا على أي مكتبة خارجية،
     * ويستخدم واجهات Android القياسية فقط (SharedPreferences / SAF / MediaStore / Zip).</p>
     */
    public static class AndroidBridge {

        /* ----- request codes ----- */
        static final int REQ_LINK_KMZ = 4101;
        static final int REQ_PICK_KMZ = 4102;
        static final int REQ_IMPORT_KMZ = 4103;
        static final int REQ_IMPORT_BACKUP = 4104;

        /* ----- prefs keys ----- */
        private static final String PREFS = "minya_bridge";
        private static final String KEY_STATE_FILE = "state_json";
        private static final String KEY_LINKED_URI = "linked_kmz_uri";
        private static final String KEY_LINKED_NAME = "linked_kmz_name";
        private static final String KEY_LINKED_AT = "linked_kmz_at";
        private static final String KEY_LOGGED_IN = "logged_in";
        private static final String KEY_PIN_SALT = "pin_salt";
        private static final String KEY_PIN_HASH = "pin_hash";
        private static final String KEY_PIN_ALGO = "pin_algo";

        private static final String DEFAULT_PIN = "2026";
        private static final String PDF_ACTIVITY = "com.minya.roads.PdfActivity";

        private final MainActivity host;
        private final WebApp app;
        private final SharedPreferences prefs;

        /** بيانات معلّقة لمنتقي «إنشاء ملف» (ربط KMZ). */
        private String pendingKml;
        private String pendingName;

        public AndroidBridge(MainActivity host, WebApp app) {
            this.host = host;
            this.app = app;
            this.prefs = host.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        }

        /* ------------------------------------------------------------------ */
        /* 1) اهتزاز                                                           */
        /* ------------------------------------------------------------------ */

        @JavascriptInterface
        public void vibrate(int ms) {
            final int duration = ms <= 0 ? 0 : Math.min(ms, 1000);
            try {
                Vibrator vib = getVibrator();
                if (vib == null || !vib.hasVibrator()) {
                    return;
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vib.vibrate(VibrationEffect.createOneShot(duration,
                            VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    vib.vibrate(duration);
                }
            } catch (Throwable t) {
                Log.w(TAG, "vibrate failed", t);
            }
        }

        @SuppressWarnings("deprecation")
        private Vibrator getVibrator() {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                return getVibratorManager31();
            }
            return (Vibrator) host.getSystemService(Context.VIBRATOR_SERVICE);
        }

        @TargetApi(Build.VERSION_CODES.S)
        private Vibrator getVibratorManager31() {
            try {
                VibratorManager vm = (VibratorManager) host
                        .getSystemService(Context.VIBRATOR_MANAGER_SERVICE);
                return vm == null ? null : vm.getDefaultVibrator();
            } catch (Throwable t) {
                return null;
            }
        }

        /* ------------------------------------------------------------------ */
        /* 2) حالة التطبيق                                                     */
        /* ------------------------------------------------------------------ */

        /** يرجع محتوى الحالة المحفوظ (JSON) أو null. */
        @JavascriptInterface
        public String loadState() {
            try {
                File f = new File(host.getFilesDir(), KEY_STATE_FILE);
                if (!f.exists()) {
                    return null;
                }
                byte[] data = readFile(f);
                if (data == null || data.length == 0) {
                    return null;
                }
                return new String(data, "UTF-8");
            } catch (Throwable t) {
                Log.w(TAG, "loadState failed", t);
                return null;
            }
        }

        /** يحفظ حالة التطبيق (JSON). */
        @JavascriptInterface
        public void saveState(String json) {
            if (json == null || json.length() == 0) {
                return;
            }
            try {
                File f = new File(host.getFilesDir(), KEY_STATE_FILE);
                writeFile(f, json.getBytes("UTF-8"));
            } catch (Throwable t) {
                Log.w(TAG, "saveState failed", t);
            }
        }

        /* ------------------------------------------------------------------ */
        /* 3) تصدير / ربط / مزامنة KMZ                                         */
        /* ------------------------------------------------------------------ */

        /**
         * تصدير KMZ إلى مجلد التنزيلات.
         *
         * @return مسار الملف المحفوظ أو null عند الفشل.
         */
        @JavascriptInterface
        public String exportKmz(String kml, String name) {
            if (kml == null || kml.length() == 0) {
                return null;
            }
            String fileName = safeName(name, "Minya_Roads.kmz");
            if (!fileName.toLowerCase().endsWith(".kmz")) {
                fileName = fileName + ".kmz";
            }
            try {
                byte[] zip = buildKmz(kml);
                String path = saveToDownloads(fileName, zip,
                        "application/vnd.google-earth.kmz");
                app.callJs("MR.onKmzSaved", fileName, path);
                return path;
            } catch (Throwable t) {
                Log.e(TAG, "exportKmz failed", t);
                app.callJs("MR.onKmzError", "تعذر تصدير ملف KMZ");
                return null;
            }
        }

        /**
         * الكتابة فوق الملف المرتبط (SAF uri) — للمزامنة التلقائية.
         */
        @JavascriptInterface
        public void syncKmz(String kml) {
            if (kml == null) {
                return;
            }
            String uri = prefs.getString(KEY_LINKED_URI, "");
            if (uri == null || uri.length() == 0) {
                return;
            }
            try {
                byte[] zip = buildKmz(kml);
                writeUri(Uri.parse(uri), zip);
                prefs.edit().putLong(KEY_LINKED_AT, System.currentTimeMillis()).commit();
            } catch (Throwable t) {
                Log.e(TAG, "syncKmz failed", t);
                app.callJs("MR.onKmzError", "تعذر تحديث ملف KMZ المرتبط");
            }
        }

        /**
         * ربط ملف KMZ: إن كان هناك ملف مرتبط مسبقاً نحدّثه ونرجع اسمه،
         * وإلا نفتح منتقي النظام (SAF) ونكمل بعد اختيار المستخدم.
         *
         * @return اسم الملف المرتبط (string) أو null إذا كان الاختيار قيد التنفيذ.
         */
        @JavascriptInterface
        public String linkKmz(String kml, String name) {
            final String fileName = safeName(name, "Minya_Roads.kmz");
            final String linked = prefs.getString(KEY_LINKED_URI, "");
            if (linked != null && linked.length() > 0) {
                try {
                    byte[] zip = buildKmz(kml == null ? "" : kml);
                    writeUri(Uri.parse(linked), zip);
                    String display = prefs.getString(KEY_LINKED_NAME, fileName);
                    prefs.edit().putLong(KEY_LINKED_AT, System.currentTimeMillis()).commit();
                    return display;
                } catch (Throwable t) {
                    Log.w(TAG, "linkKmz (update) failed — fallback to picker", t);
                }
            }
            pendingKml = kml;
            pendingName = fileName;
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    startCreateDocument();
                }
            });
            return null;
        }

        /** منتقي SAF لاختيار ملف KMZ/KML قائم للربط. */
        @JavascriptInterface
        public void pickKmz() {
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    startOpenDocument(REQ_PICK_KMZ, new String[]{
                            "application/vnd.google-earth.kmz",
                            "application/vnd.google-earth.kml+xml",
                            "application/xml",
                            "text/xml",
                            "application/zip",
                            "application/octet-stream"});
                }
            });
        }

        /** إلغاء الربط مع الملف. */
        @JavascriptInterface
        public void unlinkKmz() {
            String uri = prefs.getString(KEY_LINKED_URI, "");
            if (uri != null && uri.length() > 0) {
                try {
                    host.getContentResolver().releasePersistableUriPermission(
                            Uri.parse(uri),
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                } catch (Throwable ignored) {
                    // بعض المزوّدين لا يسمحون بالإلغاء
                }
            }
            prefs.edit()
                    .remove(KEY_LINKED_URI)
                    .remove(KEY_LINKED_NAME)
                    .remove(KEY_LINKED_AT)
                    .commit();
        }

        /** استيراد KMZ/KML عبر منتقي النظام. */
        @JavascriptInterface
        public void importKmz() {
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    startOpenDocument(REQ_IMPORT_KMZ, new String[]{
                            "application/vnd.google-earth.kmz",
                            "application/vnd.google-earth.kml+xml",
                            "application/xml",
                            "text/xml",
                            "application/zip",
                            "application/octet-stream"});
                }
            });
        }

        /* ------------------------------------------------------------------ */
        /* 4) النسخ الاحتياطي                                                  */
        /* ------------------------------------------------------------------ */

        /** حفظ نسخة احتياطية (JSON) في التنزيلات. */
        @JavascriptInterface
        public void saveBackup(String json, String name) {
            if (json == null || json.length() == 0) {
                return;
            }
            String fileName = safeName(name, "minya_backup.json");
            if (!fileName.toLowerCase().endsWith(".json")) {
                fileName = fileName + ".json";
            }
            try {
                byte[] data = json.getBytes("UTF-8");
                String path = saveToDownloads(fileName, data, "application/json");
                app.callJs("MR.onBackupSaved", fileName, path);
            } catch (Throwable t) {
                Log.e(TAG, "saveBackup failed", t);
                app.callJs("MR.onKmzError", "تعذر حفظ النسخة الاحتياطية");
            }
        }

        /** استيراد نسخة احتياطية عبر منتقي النظام. */
        @JavascriptInterface
        public void importBackup() {
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    startOpenDocument(REQ_IMPORT_BACKUP, new String[]{
                            "application/json",
                            "text/plain",
                            "application/octet-stream"});
                }
            });
        }

        /* ------------------------------------------------------------------ */
        /* 5) الجلسة والـ PIN                                                  */
        /* ------------------------------------------------------------------ */

        @JavascriptInterface
        public boolean isLoggedIn() {
            return prefs.getBoolean(KEY_LOGGED_IN, false);
        }

        @JavascriptInterface
        public void setLoggedIn(boolean value) {
            prefs.edit().putBoolean(KEY_LOGGED_IN, value).apply();
        }

        /** يتحقق من رمز الدخول — الافتراضي 2026، وبعد التغيير يُخزَّن مُجزّأً. */
        @JavascriptInterface
        public boolean verifyPin(String pin) {
            if (pin == null || pin.length() == 0) {
                return false;
            }
            String saltB64 = prefs.getString(KEY_PIN_SALT, null);
            String hashB64 = prefs.getString(KEY_PIN_HASH, null);
            String algo = prefs.getString(KEY_PIN_ALGO, null);
            if (saltB64 == null || hashB64 == null || algo == null) {
                return DEFAULT_PIN.equals(pin);
            }
            try {
                byte[] salt = Base64.decode(saltB64, Base64.NO_WRAP);
                String calc = pbkdf2(pin, salt, algo, 120000);
                return calc != null && calc.equals(hashB64);
            } catch (Throwable t) {
                Log.w(TAG, "verifyPin failed", t);
                return false;
            }
        }

        /** يغيّر رمز الدخول (لا يُخزَّن كنص صريح). */
        @JavascriptInterface
        public void setPin(String pin) {
            if (pin == null || pin.length() == 0) {
                return;
            }
            try {
                byte[] salt = new byte[16];
                new SecureRandom().nextBytes(salt);
                String algo = "PBKDF2WithHmacSHA256";
                String hash;
                try {
                    hash = pbkdf2(pin, salt, algo, 120000);
                } catch (Throwable t) {
                    algo = "PBKDF2WithHmacSHA1"; // أجهزة API 24/25
                    hash = pbkdf2(pin, salt, algo, 120000);
                }
                prefs.edit()
                        .putString(KEY_PIN_SALT, Base64.encodeToString(salt, Base64.NO_WRAP))
                        .putString(KEY_PIN_HASH, hash)
                        .putString(KEY_PIN_ALGO, algo)
                        .apply();
            } catch (Throwable t) {
                Log.e(TAG, "setPin failed", t);
            }
        }

        private static String pbkdf2(String pin, byte[] salt, String algo, int iterations)
                throws Exception {
            KeySpec spec = new PBEKeySpec(pin.toCharArray(), salt, iterations, 256);
            SecretKeyFactory factory = SecretKeyFactory.getInstance(algo);
            byte[] key = factory.generateSecret(spec).getEncoded();
            return Base64.encodeToString(key, Base64.NO_WRAP);
        }

        /* ------------------------------------------------------------------ */
        /* 6) PDF والمشاركة                                                    */
        /* ------------------------------------------------------------------ */

        /** فتح ملف PDF من الأصول داخل PdfActivity. */
        @JavascriptInterface
        public void openPdf(String assetPath) {
            final String rel = normalizeAssetPath(assetPath);
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        Intent intent = new Intent();
                        intent.setClassName(host.getPackageName(), PDF_ACTIVITY);
                        intent.setDataAndType(
                                Uri.parse("file:///android_asset/" + rel), "application/pdf");
                        intent.putExtra("path", rel);
                        intent.putExtra("asset", rel);
                        intent.putExtra("relative", rel);
                        intent.putExtra("file", fileNameOf(rel));
                        intent.putExtra("name", fileNameOf(rel));
                        intent.putExtra("uri", "file:///android_asset/" + rel);
                        host.startActivity(intent);
                    } catch (Throwable t) {
                        Log.e(TAG, "openPdf failed", t);
                        showToast("تعذر فتح ملف PDF");
                    }
                }
            });
        }

        /** مشاركة نص (أو ملف كبير) عبر مُحدِّد النظام. */
        @JavascriptInterface
        public void shareText(final String text, final String name) {
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        String title = name == null ? "مشاركة" : name;
                        Intent send = new Intent(Intent.ACTION_SEND);
                        if (text != null && text.length() > 200000) {
                            // نصوص كبيرة جداً — نشاركها كملف لتفادي TransactionTooLargeException
                            String fileName = safeName(title, "minya_source.txt");
                            if (!fileName.contains(".")) {
                                fileName = fileName + ".txt";
                            }
                            String path = saveToDownloads(fileName,
                                    text.getBytes("UTF-8"), "text/plain");
                            Uri uri = Uri.parse(path);
                            send.setAction(Intent.ACTION_SEND);
                            send.setType("text/plain");
                            if ("content".equals(uri.getScheme())) {
                                send.putExtra(Intent.EXTRA_STREAM, uri);
                                send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                            } else {
                                send.putExtra(Intent.EXTRA_TEXT, text);
                            }
                        } else {
                            send.setType("text/plain");
                            send.putExtra(Intent.EXTRA_TEXT, text == null ? "" : text);
                        }
                        send.putExtra(Intent.EXTRA_TITLE, title);
                        send.putExtra(Intent.EXTRA_SUBJECT, title);
                        host.startActivity(Intent.createChooser(send, title));
                    } catch (Throwable t) {
                        Log.e(TAG, "shareText failed", t);
                        showToast("تعذرت المشاركة");
                    }
                }
            });
        }

        /** رسالة قصيرة (اختياري). */
        @JavascriptInterface
        public void toast(final String msg) {
            AndroidBridge.this.showToast(msg);
        }

        /* ------------------------------------------------------------------ */
        /* أدوات مساعدة                                                        */
        /* ------------------------------------------------------------------ */

        private void showToast(final String msg) {
            if (msg == null) {
                return;
            }
            host.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        Toast.makeText(host, msg, Toast.LENGTH_SHORT).show();
                    } catch (Throwable ignored) {
                    }
                }
            });
        }

        /* ----- SAF ----- */

        private void startCreateDocument() {
            try {
                Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType("application/vnd.google-earth.kmz");
                intent.putExtra(Intent.EXTRA_TITLE,
                        pendingName == null ? "Minya_Roads.kmz" : pendingName);
                host.startActivityForResult(intent, REQ_LINK_KMZ);
            } catch (Throwable t) {
                Log.e(TAG, "startCreateDocument failed", t);
                showToast("تعذر فتح نافذة اختيار الملف");
            }
        }

        private void startOpenDocument(int requestCode, String[] mimeTypes) {
            try {
                Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType("*/*");
                if (mimeTypes != null && mimeTypes.length > 0) {
                    intent.putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes);
                }
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                        | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                host.startActivityForResult(intent, requestCode);
            } catch (Throwable t) {
                Log.e(TAG, "startOpenDocument failed", t);
                showToast("تعذر فتح نافذة اختيار الملف");
            }
        }

        public boolean handleActivityResult(int requestCode, int resultCode, Intent data) {
            if (requestCode != REQ_LINK_KMZ && requestCode != REQ_PICK_KMZ
                    && requestCode != REQ_IMPORT_KMZ && requestCode != REQ_IMPORT_BACKUP) {
                return false;
            }
            if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
                if (requestCode == REQ_LINK_KMZ) {
                    pendingKml = null;
                    pendingName = null;
                }
                return true;
            }
            Uri uri = data.getData();
            try {
                switch (requestCode) {
                    case REQ_LINK_KMZ:
                        onDocumentCreated(uri);
                        break;
                    case REQ_PICK_KMZ:
                        onDocumentPicked(uri);
                        break;
                    case REQ_IMPORT_KMZ:
                        onImportKmz(uri);
                        break;
                    case REQ_IMPORT_BACKUP:
                        onImportBackup(uri);
                        break;
                    default:
                        break;
                }
            } catch (Throwable t) {
                Log.e(TAG, "handleActivityResult failed", t);
                app.callJs("MR.onKmzError", "تعذر تنفيذ العملية على الملف");
            } finally {
                pendingKml = null;
                pendingName = null;
            }
            return true;
        }

        private void onDocumentCreated(Uri uri) {
            takePersistable(uri);
            String name = queryDisplayName(uri);
            try {
                byte[] zip = buildKmz(pendingKml == null ? "" : pendingKml);
                writeUri(uri, zip);
            } catch (Throwable t) {
                Log.e(TAG, "write linked document failed", t);
                app.callJs("MR.onKmzError", "تعذر الكتابة داخل الملف المختار");
                return;
            }
            prefs.edit()
                    .putString(KEY_LINKED_URI, uri.toString())
                    .putString(KEY_LINKED_NAME, name)
                    .putLong(KEY_LINKED_AT, System.currentTimeMillis())
                    .commit();
            app.callJs("MR.onKmzLinked", name);
            app.callJs("MR.onKmzSaved", name, uri.toString());
        }

        private void onDocumentPicked(Uri uri) {
            takePersistable(uri);
            String name = queryDisplayName(uri);
            prefs.edit()
                    .putString(KEY_LINKED_URI, uri.toString())
                    .putString(KEY_LINKED_NAME, name)
                    .putLong(KEY_LINKED_AT, System.currentTimeMillis())
                    .commit();
            app.callJs("MR.onKmzLinked", name);
        }

        private void onImportKmz(Uri uri) {
            String name = queryDisplayName(uri);
            try {
                byte[] data = readUri(uri);
                String kml = extractKmlText(data);
                app.callJs("MR.onKmzImported", kml, name);
            } catch (Throwable t) {
                Log.e(TAG, "importKmz failed", t);
                app.callJs("MR.onKmzError", "تعذر قراءة الملف — قد يكون تالفاً");
            }
        }

        private void onImportBackup(Uri uri) {
            String name = queryDisplayName(uri);
            try {
                byte[] data = readUri(uri);
                String text = new String(data, "UTF-8");
                app.callJs("MR.onBackupImported", text, name);
            } catch (Throwable t) {
                Log.e(TAG, "importBackup failed", t);
                app.callJs("MR.onKmzError", "تعذر قراءة النسخة الاحتياطية");
            }
        }

        private void takePersistable(Uri uri) {
            try {
                host.getContentResolver().takePersistableUriPermission(uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                                | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
            } catch (Throwable t) {
                // بعض المزوّدين لا يدعمون الصلاحية الدائمة — سنستمر بدونها
                Log.w(TAG, "takePersistableUriPermission failed", t);
            }
        }

        private String queryDisplayName(Uri uri) {
            String name = null;
            Cursor cursor = null;
            try {
                cursor = host.getContentResolver().query(uri,
                        new String[]{OpenableColumns.DISPLAY_NAME},
                        null, null, null);
                if (cursor != null && cursor.moveToFirst()) {
                    int idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                    if (idx >= 0) {
                        name = cursor.getString(idx);
                    }
                }
            } catch (Throwable t) {
                Log.w(TAG, "queryDisplayName failed", t);
            } finally {
                if (cursor != null) {
                    try {
                        cursor.close();
                    } catch (Throwable ignored) {
                    }
                }
            }
            if (name == null || name.length() == 0) {
                name = uri.getLastPathSegment();
            }
            if (name == null || name.length() == 0) {
                name = "Minya_Roads.kmz";
            }
            return name;
        }

        /* ----- ملفات ----- */

        private void writeUri(Uri uri, byte[] data) throws IOException {
            OutputStream os = null;
            try {
                os = host.getContentResolver().openOutputStream(uri, "wt");
                if (os == null) {
                    os = host.getContentResolver().openOutputStream(uri, "w");
                }
                if (os == null) {
                    throw new IOException("cannot open output stream");
                }
                os.write(data);
                os.flush();
            } finally {
                closeQuietly(os);
            }
        }

        private byte[] readUri(Uri uri) throws IOException {
            InputStream is = null;
            try {
                is = host.getContentResolver().openInputStream(uri);
                if (is == null) {
                    throw new IOException("cannot open input stream");
                }
                return readAll(is);
            } finally {
                closeQuietly(is);
            }
        }

        private static byte[] readAll(InputStream is) throws IOException {
            ByteArrayOutputStream bos = new ByteArrayOutputStream(8192);
            byte[] buf = new byte[8192];
            int n;
            while ((n = is.read(buf)) > 0) {
                bos.write(buf, 0, n);
            }
            return bos.toByteArray();
        }

        private static byte[] readFile(File f) throws IOException {
            InputStream is = null;
            try {
                is = new FileInputStream(f);
                return readAll(is);
            } finally {
                closeQuietly(is);
            }
        }

        private static void writeFile(File f, byte[] data) throws IOException {
            File parent = f.getParentFile();
            if (parent != null && !parent.exists() && !parent.mkdirs()) {
                throw new IOException("mkdirs failed: " + parent);
            }
            OutputStream os = null;
            try {
                os = new FileOutputStream(f);
                os.write(data);
                os.flush();
            } finally {
                closeQuietly(os);
            }
        }

        private static void closeQuietly(Closeable c) {
            if (c == null) {
                return;
            }
            try {
                c.close();
            } catch (Throwable ignored) {
            }
        }

        /* ----- KMZ zip ----- */

        private byte[] buildKmz(String kml) throws IOException {
            ByteArrayOutputStream bos = new ByteArrayOutputStream(
                    Math.max(4096, kml.length()));
            ZipOutputStream zos = new ZipOutputStream(bos);
            try {
                zos.putNextEntry(new ZipEntry("doc.kml"));
                zos.write(kml.getBytes("UTF-8"));
                zos.closeEntry();
                addAssetToZip(zos, "kmz_icons/st_major.png", "files/st_major.png");
                addAssetToZip(zos, "kmz_icons/test_pass.png", "files/test_pass.png");
                addAssetToZip(zos, "kmz_icons/test_fail.png", "files/test_fail.png");
                addAssetToZip(zos, "kmz_icons/test_pending.png", "files/test_pending.png");
            } finally {
                try {
                    zos.close();
                } catch (Throwable ignored) {
                }
            }
            return bos.toByteArray();
        }

        private void addAssetToZip(ZipOutputStream zos, String assetPath, String entryName) {
            InputStream is = null;
            try {
                is = host.getAssets().open(assetPath);
                zos.putNextEntry(new ZipEntry(entryName));
                byte[] buf = new byte[8192];
                int n;
                while ((n = is.read(buf)) > 0) {
                    zos.write(buf, 0, n);
                }
                zos.closeEntry();
            } catch (Throwable ignored) {
                // الأيقونات اختيارية
                try {
                    zos.closeEntry();
                } catch (Throwable ignored2) {
                }
            } finally {
                closeQuietly(is);
            }
        }

        private static String extractKmlText(byte[] data) throws IOException {
            boolean zip = data != null && data.length > 2 && data[0] == 'P' && data[1] == 'K';
            if (!zip) {
                return new String(data, "UTF-8");
            }
            ZipInputStream zis = new ZipInputStream(new ByteArrayInputStream(data));
            try {
                ZipEntry entry;
                byte[] buf = new byte[8192];
                byte[] fallback = null;
                while ((entry = zis.getNextEntry()) != null) {
                    if (entry.isDirectory()) {
                        continue;
                    }
                    String name = entry.getName().toLowerCase();
                    ByteArrayOutputStream bos = new ByteArrayOutputStream();
                    int n;
                    while ((n = zis.read(buf)) > 0) {
                        bos.write(buf, 0, n);
                    }
                    if ("doc.kml".equals(name)) {
                        return new String(bos.toByteArray(), "UTF-8");
                    }
                    if (fallback == null && name.endsWith(".kml")) {
                        fallback = bos.toByteArray();
                    }
                }
                if (fallback != null) {
                    return new String(fallback, "UTF-8");
                }
            } finally {
                closeQuietly(zis);
            }
            throw new IOException("no kml inside archive");
        }

        /* ----- Downloads / MediaStore ----- */

        /**
         * حفظ ملف في مجلد التنزيلات.
         *
         * @return مسار الملف أو content-uri في حالة النجاح.
         */
        private String saveToDownloads(String fileName, byte[] data, String mime) throws IOException {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                try {
                    return saveToDownloads29(fileName, data, mime);
                } catch (Throwable t) {
                    Log.w(TAG, "MediaStore save failed — fallback", t);
                }
            }
            File dir = host.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
            if (dir == null) {
                dir = new File(host.getFilesDir(), "downloads");
            }
            if (!dir.exists() && !dir.mkdirs()) {
                throw new IOException("mkdirs failed: " + dir);
            }
            File out = new File(dir, fileName);
            writeFile(out, data);
            return out.getAbsolutePath();
        }

        @TargetApi(Build.VERSION_CODES.Q)
        private String saveToDownloads29(String fileName, byte[] data, String mime)
                throws IOException {
            ContentValues values = new ContentValues();
            values.put(MediaStore.MediaColumns.DISPLAY_NAME, fileName);
            values.put(MediaStore.MediaColumns.MIME_TYPE, mime);
            values.put(MediaStore.MediaColumns.RELATIVE_PATH,
                    Environment.DIRECTORY_DOWNLOADS + "/MinyaRoads");
            Uri collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI;
            Uri item = host.getContentResolver().insert(collection, values);
            if (item == null) {
                throw new IOException("insert failed");
            }
            OutputStream os = null;
            try {
                os = host.getContentResolver().openOutputStream(item, "wt");
                if (os == null) {
                    os = host.getContentResolver().openOutputStream(item);
                }
                if (os == null) {
                    throw new IOException("cannot open output stream");
                }
                os.write(data);
                os.flush();
            } finally {
                closeQuietly(os);
            }
            return item.toString();
        }

        /* ----- أسماء ومسارات ----- */

        /** اسم ملف آمن (بلا مسارات). */
        private static String safeName(String name, String fallback) {
            if (name == null) {
                return fallback;
            }
            String n = name.trim().replace('\\', '/');
            int slash = n.lastIndexOf('/');
            if (slash >= 0) {
                n = n.substring(slash + 1);
            }
            if (n.length() == 0) {
                return fallback;
            }
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < n.length(); i++) {
                char c = n.charAt(i);
                if (Character.isLetterOrDigit(c) || c == '.' || c == '-' || c == '_'
                        || c == ' ') {
                    sb.append(c);
                } else {
                    sb.append('_');
                }
            }
            String out = sb.toString().trim();
            while (out.startsWith(".")) {
                out = out.substring(1);
            }
            if (out.length() == 0) {
                return fallback;
            }
            return out;
        }

        /** يحوّل مسار الأصل إلى "assets/sources/<name>". */
        private static String normalizeAssetPath(String assetPath) {
            String p = assetPath == null ? "" : assetPath.trim();
            p = p.replace('\\', '/');
            while (p.startsWith("/")) {
                p = p.substring(1);
            }
            if (p.length() == 0) {
                return "assets/sources/";
            }
            if (p.startsWith("assets/")) {
                return p;
            }
            if (p.startsWith("sources/")) {
                return "assets/" + p;
            }
            return "assets/sources/" + p;
        }

        private static String fileNameOf(String path) {
            if (path == null) {
                return "";
            }
            int slash = path.lastIndexOf('/');
            return slash >= 0 ? path.substring(slash + 1) : path;
        }
    }
}
