package com.minya.roads;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.ValueCallback;
import android.webkit.WebView;

/**
 * MainActivity — الشاشة الرئيسية للتطبيق:
 *
 * <ul>
 *   <li>تستضيف الـ WebView الذي يعرض واجهة التطبيق من {@code file:///android_asset/index.html}.</li>
 *   <li>تتعامل مع زر الرجوع: تطلب من الواجهة {@code window.MR.onBack()}،
 *       وتستهلك النتيجة {@code "true"} (أي: تعاملت الواجهة مع الرجوع) بدون إغلاق التطبيق.</li>
 *   <li>توجّه نتائج منتقي الملفات (SAF) إلى الجسر الأصلي.</li>
 * </ul>
 *
 * <p>التوافق: Java 7 فقط — بلا AndroidX وبلا lambdas.</p>
 */
public class MainActivity extends Activity {

    private static final String TAG = "MinyaRoads";

    private WebView webView;
    private WebApp webApp;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        webView = new WebView(this);
        webView.setLayoutParams(new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        webView.setBackgroundColor(0xFF07101F);
        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        setContentView(webView);

        webApp = new WebApp(this, webView);
        webApp.configure();
        webApp.loadIndex();
    }

    public WebApp getWebApp() {
        return webApp;
    }

    public WebView getWebView() {
        return webView;
    }

    /* ------------------------------------------------------------------ */
    /* دورة الحياة                                                         */
    /* ------------------------------------------------------------------ */

    @Override
    protected void onResume() {
        super.onResume();
        if (webView != null) {
            webView.resumeTimers();
            webView.onResume();
        }
    }

    @Override
    protected void onPause() {
        if (webView != null) {
            webView.onPause();
            webView.pauseTimers();
        }
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        if (webView != null) {
            try {
                webView.removeJavascriptInterface(WebApp.BRIDGE_NAME);
                webView.stopLoading();
                ViewGroup parent = (ViewGroup) webView.getParent();
                if (parent != null) {
                    parent.removeView(webView);
                }
                webView.destroy();
            } catch (Throwable t) {
                Log.w(TAG, "onDestroy cleanup failed", t);
            }
            webView = null;
        }
        super.onDestroy();
    }

    /* ------------------------------------------------------------------ */
    /* زر الرجوع                                                           */
    /* ------------------------------------------------------------------ */

    /**
     * زر الرجوع: نطلب من الواجهة أن تتعامل معه أولاً.
     * إذا رجعت {@code true} (تم إغلاق نافذة/ورقة داخل الواجهة) نكتفي بذلك،
     * وإلا نغلق التطبيق كما في السلوك الافتراضي.
     */
    @Override
    public void onBackPressed() {
        if (webView != null) {
            try {
                webView.evaluateJavascript("window.MR && window.MR.onBack()",
                        new ValueCallback<String>() {
                            @Override
                            public void onReceiveValue(String value) {
                                String result = value == null ? "" : value.trim();
                                if ("true".equals(result)) {
                                    // الواجهة تعاملت مع الرجوع — لا نغلق التطبيق
                                    return;
                                }
                                closeByDefault();
                            }
                        });
                return;
            } catch (Throwable t) {
                Log.w(TAG, "onBackPressed failed", t);
            }
        }
        closeByDefault();
    }

    /** السلوك الافتراضي لزر الرجوع (إنهاء الشاشة). */
    private void closeByDefault() {
        super.onBackPressed();
    }

    /* ------------------------------------------------------------------ */
    /* نتائج منتقي الملفات (SAF)                                           */
    /* ------------------------------------------------------------------ */

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (webApp != null) {
            webApp.handleActivityResult(requestCode, resultCode, data);
        }
        super.onActivityResult(requestCode, resultCode, data);
    }
}
