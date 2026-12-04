package com.minya.roads;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.pdf.PdfRenderer;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.text.TextUtils;
import android.util.LruCache;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.OverScroller;
import android.widget.TextView;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/**
 * عارض ملفات PDF الأصلي — يعتمد على {@link PdfRenderer} (API 21+) بدون أي مكتبات خارجية.
 *
 * <p>الاستخدام من الجسر الأصلي (window.Android):
 * <pre>
 *   PdfActivity.open(context, "sources/main.pdf");   // simplest
 *   context.startActivity(PdfActivity.buildIntent(context, "sources/main.pdf"));
 * </pre>
 * الاسم المستعار داخل الأصول: <b>assets/sources/<name></b> — أي <b>sources/main.pdf</b>
 * أو <b>assets/sources/main.pdf</b> أو <b>main.pdf</b> كلها تشير لنفس الملف.
 *
 * <p>الميزات: تمرير عمودي بين الصفحات، تكبير/تصغير باللمس المتعدد وبالضغطة المزدوجة،
 * أزرار previous/next، مشاركة الملف عبر {@link SourceProvider}، وواجهة RTL كاملة.
 */
public class PdfActivity extends Activity {

    /** Intent extra carrying the asset file name (relative to assets/sources/). */
    public static final String EXTRA_ASSET = "asset";

    /** مجلد الأصول الذي تُقرأ منه ملفات PDF. */
    public static final String ASSET_DIR = "sources";

    private static final String CACHE_DIR = "pdf";
    private static final String STATE_PAGE = "mr.pdf.page";
    private static final String STATE_ZOOM = "mr.pdf.zoom";

    private static final int COLOR_BG = 0xFF060D18;
    private static final int COLOR_PANEL = 0xFF101C31;
    private static final int COLOR_CANVAS = 0xFF16233A;
    private static final int COLOR_GOLD = 0xFFE5AE4F;
    private static final int COLOR_TEAL = 0xFF2DD4BF;
    private static final int COLOR_TEXT = 0xFFE8EEF9;
    private static final int COLOR_MUTED = 0xFF93A6C2;

    /** أقصى عرض للـ bitmap المُرسم (يحمي الذاكرة على التابلت). */
    private static final int MAX_BITMAP_WIDTH = 2048;
    private static final float MIN_ZOOM = 1f;
    private static final float MAX_ZOOM = 5f;
    private static final float DOUBLE_TAP_ZOOM = 2.5f;

    private String assetName;
    private Bundle pendingState;
    private ParcelFileDescriptor descriptor;
    private PdfRenderer renderer;
    private int pageCount;
    private int[] pageWidthPoints;
    private int[] pageHeightPoints;

    private PdfView pdfView;
    private TextView titleLabel;
    private TextView pageLabel;
    private Typeface cairo;

    // ------------------------------------------------------------------
    // واجهة الجسر الأصلي
    // ------------------------------------------------------------------

    /**
     * يفتح ملف PDF من assets/sources داخل هذا النشاط.
     *
     * @param assetPath مسار نسبي مثل {@code sources/main.pdf} أو اسم الملف {@code main.pdf}.
     */
    public static void open(Context context, String assetPath) {
        if (context == null) return;
        String name = SourceProvider.normalizeAssetName(assetPath);
        if (name == null) {
            Toast.makeText(context, "مسار ملف PDF غير صالح", Toast.LENGTH_SHORT).show();
            return;
        }
        Intent intent = buildIntent(context, name);
        if (!(context instanceof Activity)) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        }
        context.startActivity(intent);
    }

    /** اسم بديل لـ {@link #open(Context, String)}. */
    public static void openAsset(Context context, String assetPath) {
        open(context, assetPath);
    }

    /** يبني Intent جاهزًا للتشغيل (لمن يفضّل بناء الـ Intent بنفسه). */
    public static Intent buildIntent(Context context, String assetPath) {
        Intent intent = new Intent(context, PdfActivity.class);
        String name = SourceProvider.normalizeAssetName(assetPath);
        intent.putExtra(EXTRA_ASSET, name == null ? "" : name);
        return intent;
    }

    // ------------------------------------------------------------------
    // دورة الحياة
    // ------------------------------------------------------------------

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        pendingState = savedInstanceState;
        cairo = loadFont();
        assetName = readAssetName(getIntent());
        if (assetName == null) {
            Toast.makeText(this, "لم يتم تحديد ملف PDF", Toast.LENGTH_SHORT).show();
            finish();
            return;
        }
        buildUi();
        try {
            openRenderer();
        } catch (Throwable t) {
            showError("تعذّر فتح الملف «" + assetName + "»");
        }
    }

    @Override
    protected void onSaveInstanceState(Bundle outState) {
        super.onSaveInstanceState(outState);
        if (pdfView != null) {
            outState.putInt(STATE_PAGE, pdfView.currentPage());
            outState.putFloat(STATE_ZOOM, pdfView.currentZoom());
        }
    }

    @Override
    protected void onDestroy() {
        if (pdfView != null) {
            pdfView.release();
        }
        if (renderer != null) {
            try {
                renderer.close();
            } catch (Throwable ignored) {
            }
            renderer = null;
        }
        if (descriptor != null) {
            try {
                descriptor.close();
            } catch (Throwable ignored) {
            }
            descriptor = null;
        }
        super.onDestroy();
    }

    // ------------------------------------------------------------------
    // قراءة الملف
    // ------------------------------------------------------------------

    private String readAssetName(Intent intent) {
        if (intent == null) return null;
        String[] keys = {EXTRA_ASSET, "path", "assetPath", "file", "source", "uri"};
        for (String key : keys) {
            String raw = intent.getStringExtra(key);
            String name = SourceProvider.normalizeAssetName(raw);
            if (name != null) return name;
        }
        return null;
    }

    /**
     * ينسخ الأصل إلى مجلد الكاش (أصول APK مضغوطة عادةً فلا يمكن فتحها كـ file descriptor)
     * ثم يفتحه عبر PdfRenderer.
     */
    private void openRenderer() throws IOException {
        File file = materializeAsset(assetName);
        descriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY);
        renderer = new PdfRenderer(descriptor);
        pageCount = renderer.getPageCount();
        pageWidthPoints = new int[pageCount];
        pageHeightPoints = new int[pageCount];
        for (int i = 0; i < pageCount; i++) {
            PdfRenderer.Page page = renderer.openPage(i);
            try {
                pageWidthPoints[i] = Math.max(1, page.getWidth());
                pageHeightPoints[i] = Math.max(1, page.getHeight());
            } finally {
                page.close();
            }
        }
        if (titleLabel != null) {
            titleLabel.setText(displayTitle());
        }
        pdfView.setDocument(pageWidthPoints, pageHeightPoints);
        if (pendingState != null) {
            pdfView.restoreState(pendingState.getInt(STATE_PAGE, 0),
                    pendingState.getFloat(STATE_ZOOM, 1f));
        }
        updatePageIndicator(pdfView.currentPage() + 1);
    }

    private File materializeAsset(String name) throws IOException {
        File dir = new File(getCacheDir(), CACHE_DIR);
        if (!dir.exists() && !dir.mkdirs()) {
            throw new IOException("cannot create cache dir");
        }
        File target = new File(dir, name);
        File temp = new File(dir, name + ".part");
        InputStream in = null;
        OutputStream out = null;
        try {
            in = getAssets().open(ASSET_DIR + "/" + name);
            out = new FileOutputStream(temp);
            byte[] buffer = new byte[16384];
            int read;
            while ((read = in.read(buffer)) > 0) {
                out.write(buffer, 0, read);
            }
            out.flush();
        } finally {
            closeQuietly(in);
            closeQuietly(out);
        }
        if (target.exists() && !target.delete()) {
            throw new IOException("cannot replace cached file");
        }
        if (!temp.renameTo(target)) {
            throw new IOException("cannot finalize cached file");
        }
        return target;
    }

    private static void closeQuietly(InputStream stream) {
        if (stream == null) return;
        try {
            stream.close();
        } catch (IOException ignored) {
        }
    }

    private static void closeQuietly(OutputStream stream) {
        if (stream == null) return;
        try {
            stream.close();
        } catch (IOException ignored) {
        }
    }

    private String displayTitle() {
        if ("main.pdf".equalsIgnoreCase(assetName)) {
            return "موقف تنفيذي — الشبكة الرئيسية";
        }
        if ("center.pdf".equalsIgnoreCase(assetName)) {
            return "موقف تنفيذي — المجمع الخدمي";
        }
        if ("basins.pdf".equalsIgnoreCase(assetName)) {
            return "موقف تنفيذي — الأحواض";
        }
        return assetName;
    }

    private Typeface loadFont() {
        try {
            return Typeface.createFromAsset(getAssets(), "fonts/Cairo.ttf");
        } catch (Throwable t) {
            return Typeface.DEFAULT;
        }
    }

    // ------------------------------------------------------------------
    // الواجهة
    // ------------------------------------------------------------------

    private int dp(int value) {
        return (int) (value * getResources().getDisplayMetrics().density + 0.5f);
    }

    private void buildUi() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(COLOR_BG);
        root.setLayoutDirection(View.LAYOUT_DIRECTION_RTL);
        setContentView(root);

        // ----- الشريط العلوي -----
        LinearLayout top = new LinearLayout(this);
        top.setOrientation(LinearLayout.HORIZONTAL);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(dp(10), dp(8), dp(10), dp(8));
        top.setBackgroundColor(COLOR_PANEL);
        root.addView(top, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        TextView back = makeButton("رجوع", COLOR_GOLD);
        back.setContentDescription("رجوع إلى التطبيق");
        back.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                finish();
            }
        });
        top.addView(back);

        titleLabel = new TextView(this);
        titleLabel.setTextColor(COLOR_TEXT);
        titleLabel.setTextSize(15f);
        titleLabel.setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
        titleLabel.setSingleLine(true);
        titleLabel.setEllipsize(TextUtils.TruncateAt.MIDDLE);
        titleLabel.setTypeface(cairo, Typeface.BOLD);
        LinearLayout.LayoutParams titleParams = new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        titleParams.leftMargin = dp(8);
        titleParams.rightMargin = dp(8);
        top.addView(titleLabel, titleParams);

        TextView zoomOut = makeButton("−", COLOR_TEAL);
        zoomOut.setContentDescription("تصغير");
        zoomOut.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (pdfView != null) pdfView.zoomBy(0.8f);
            }
        });
        top.addView(zoomOut);

        TextView zoomIn = makeButton("+", COLOR_TEAL);
        zoomIn.setContentDescription("تكبير");
        zoomIn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (pdfView != null) pdfView.zoomBy(1.25f);
            }
        });
        top.addView(zoomIn);

        TextView share = makeButton("مشاركة", COLOR_MUTED);
        share.setContentDescription("مشاركة الملف");
        share.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                shareCurrent();
            }
        });
        LinearLayout.LayoutParams shareParams = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        shareParams.leftMargin = dp(6);
        top.addView(share, shareParams);

        // ----- مساحة العرض -----
        pdfView = new PdfView(this);
        root.addView(pdfView, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));

        // ----- الشريط السفلي -----
        LinearLayout footer = new LinearLayout(this);
        footer.setOrientation(LinearLayout.VERTICAL);
        footer.setBackgroundColor(COLOR_PANEL);
        root.addView(footer, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        LinearLayout bottom = new LinearLayout(this);
        bottom.setOrientation(LinearLayout.HORIZONTAL);
        bottom.setGravity(Gravity.CENTER_VERTICAL);
        bottom.setPadding(dp(10), dp(6), dp(10), dp(4));
        footer.addView(bottom, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));

        TextView prev = makeButton("السابق", COLOR_TEAL);
        prev.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (pdfView != null) pdfView.goToPage(pdfView.currentPage() - 1);
            }
        });
        bottom.addView(prev);

        pageLabel = new TextView(this);
        pageLabel.setTextColor(COLOR_TEXT);
        pageLabel.setTextSize(13f);
        pageLabel.setGravity(Gravity.CENTER);
        pageLabel.setSingleLine(true);
        pageLabel.setTypeface(cairo, Typeface.BOLD);
        LinearLayout.LayoutParams pageParams = new LinearLayout.LayoutParams(0,
                LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
        pageParams.leftMargin = dp(8);
        pageParams.rightMargin = dp(8);
        bottom.addView(pageLabel, pageParams);

        TextView next = makeButton("التالي", COLOR_TEAL);
        next.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (pdfView != null) pdfView.goToPage(pdfView.currentPage() + 1);
            }
        });
        bottom.addView(next);

        TextView hint = new TextView(this);
        hint.setText("اسحب للتمرير · ضمّ إصبعين للتكبير · ضغطة مزدوجة للتكبير/التصغير");
        hint.setTextColor(COLOR_MUTED);
        hint.setTextSize(11f);
        hint.setGravity(Gravity.CENTER);
        hint.setPadding(0, dp(2), 0, dp(8));
        footer.addView(hint, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));
    }

    private TextView makeButton(String label, int accent) {
        TextView view = new TextView(this);
        view.setText(label);
        view.setTextColor(accent);
        view.setTextSize(14f);
        view.setGravity(Gravity.CENTER);
        view.setPadding(dp(14), dp(7), dp(14), dp(7));
        view.setBackground(rounded(accent));
        view.setTypeface(cairo, Typeface.BOLD);
        view.setClickable(true);
        return view;
    }

    private GradientDrawable rounded(int accent) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setShape(GradientDrawable.RECTANGLE);
        drawable.setCornerRadius(dp(12));
        drawable.setColor((accent & 0x00FFFFFF) | 0x22000000);
        drawable.setStroke(dp(1), (accent & 0x00FFFFFF) | 0x99000000);
        return drawable;
    }

    private void updatePageIndicator(int page) {
        if (pageLabel == null) return;
        pageLabel.setText("صفحة " + page + " من " + Math.max(1, pageCount));
    }

    private void showError(String message) {
        Toast.makeText(this, message, Toast.LENGTH_LONG).show();
        if (pdfView != null) {
            pdfView.setVisibility(View.GONE);
        }
        if (titleLabel != null) {
            titleLabel.setText(message);
        }
    }

    private void shareCurrent() {
        try {
            android.net.Uri uri = SourceProvider.uriForAsset(assetName);
            if (uri == null) {
                Toast.makeText(this, "تعذّر تجهيز رابط المشاركة", Toast.LENGTH_SHORT).show();
                return;
            }
            Intent send = new Intent(Intent.ACTION_SEND);
            send.setType("application/pdf");
            send.putExtra(Intent.EXTRA_STREAM, uri);
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            startActivity(Intent.createChooser(send, "مشاركة الملف"));
        } catch (Throwable t) {
            Toast.makeText(this, "تعذّرت المشاركة", Toast.LENGTH_SHORT).show();
        }
    }

    // ------------------------------------------------------------------
    // عرض الصفحات
    // ------------------------------------------------------------------

    /**
     * عرض PDF قابل للتمرير والتكبير. يرسم الصفحات على Canvas مباشرة (بلا ScrollView)
     * حتى يمكن التحكم في التكبيرPan مع دعم RTL.
     */
    private final class PdfView extends View {

        private final Paint bitmapPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint borderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final LruCache<String, Bitmap> bitmaps;
        private final ScaleGestureDetector scaleDetector;
        private final GestureDetector gestureDetector;
        private final OverScroller scroller;
        private final int gap;

        private int[] widths = new int[0];
        private int[] heights = new int[0];
        private float zoom = 1f;
        private float fitScale = 1f;
        private int contentWidth;
        private int contentHeight;
        private int offsetX;
        private int offsetY;
        private int maxOffsetX;
        private int maxOffsetY;
        private int page = 0;
        private boolean firstLayout = true;
        private boolean released;

        PdfView(Context context) {
            super(context);
            gap = dp(14);
            setBackgroundColor(COLOR_CANVAS);
            setFocusable(true);
            borderPaint.setStyle(Paint.Style.STROKE);
            borderPaint.setStrokeWidth(dp(1));
            borderPaint.setColor(0x33000000);
            bitmaps = new LruCache<String, Bitmap>(cacheSizeKb()) {
                @Override
                protected int sizeOf(String key, Bitmap value) {
                    return Math.max(1, value.getByteCount() / 1024);
                }

                @Override
                protected void entryRemoved(boolean evicted, String key, Bitmap oldValue, Bitmap newValue) {
                    if (evicted && oldValue != null && !oldValue.isRecycled()) {
                        oldValue.recycle();
                    }
                }
            };
            scaleDetector = new ScaleGestureDetector(context, new ScaleListener());
            gestureDetector = new GestureDetector(context, new GestureListener());
            scroller = new OverScroller(context);
        }

        void setDocument(int[] pageWidths, int[] pageHeights) {
            widths = pageWidths == null ? new int[0] : pageWidths;
            heights = pageHeights == null ? new int[0] : pageHeights;
            zoom = 1f;
            computeMetrics();
            invalidate();
        }

        void restoreState(int page, float zoom) {
            this.page = Math.max(0, Math.min(page, Math.max(0, widths.length - 1)));
            this.zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, zoom));
            computeMetrics();
            scrollToPage(this.page, false);
            invalidate();
        }

        int currentPage() {
            return page;
        }

        float currentZoom() {
            return zoom;
        }

        void release() {
            released = true;
            bitmaps.evictAll();
        }

        private int cacheSizeKb() {
            long max = Runtime.getRuntime().maxMemory();
            long kb = max / 8L / 1024L;
            if (kb > 64L * 1024L) kb = 64L * 1024L;
            if (kb < 4L * 1024L) kb = 4L * 1024L;
            return (int) kb;
        }

        private boolean isRtl() {
            return getResources().getConfiguration().getLayoutDirection() == View.LAYOUT_DIRECTION_RTL;
        }

        private void computeMetrics() {
            int viewWidth = getWidth();
            if (viewWidth <= 0 || widths.length == 0) {
                contentWidth = 0;
                contentHeight = 0;
                maxOffsetX = 0;
                maxOffsetY = 0;
                return;
            }
            int widest = 1;
            for (int i = 0; i < widths.length; i++) {
                widest = Math.max(widest, widths[i]);
            }
            fitScale = viewWidth / (float) widest;
            int total = 0;
            int maxWidth = 0;
            for (int i = 0; i < widths.length; i++) {
                int w = Math.round(widths[i] * fitScale * zoom);
                int h = Math.round(heights[i] * fitScale * zoom);
                maxWidth = Math.max(maxWidth, w);
                total += h + gap;
            }
            contentWidth = maxWidth;
            contentHeight = total;
            maxOffsetX = Math.max(0, contentWidth - viewWidth);
            maxOffsetY = Math.max(0, contentHeight - getHeight());
        }

        private void clampOffsets() {
            offsetX = Math.max(0, Math.min(offsetX, maxOffsetX));
            offsetY = Math.max(0, Math.min(offsetY, maxOffsetY));
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            computeMetrics();
            if (firstLayout) {
                firstLayout = false;
                // في الواجهة العربية نبدأ من يمين الصفحة عند التكبير
                if (isRtl()) {
                    offsetX = maxOffsetX;
                }
            }
            clampOffsets();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (released || renderer == null || widths.length == 0) return;
            computeMetrics();
            int viewWidth = getWidth();
            int viewHeight = getHeight();
            int top = 0;
            int visible = -1;
            for (int i = 0; i < widths.length; i++) {
                int pageHeight = Math.round(heights[i] * fitScale * zoom);
                if (top + pageHeight + gap >= offsetY && top <= offsetY + viewHeight) {
                    if (visible < 0) visible = i;
                    Bitmap bitmap = bitmapFor(i);
                    if (bitmap != null && !bitmap.isRecycled()) {
                        float pageWidth = widths[i] * fitScale * zoom;
                        float left = (viewWidth - pageWidth) / 2f - offsetX;
                        float topY = top - offsetY;
                        RectF dest = new RectF(left, topY, left + pageWidth, topY + pageHeight);
                        canvas.drawBitmap(bitmap, null, dest, bitmapPaint);
                        canvas.drawRect(dest, borderPaint);
                    }
                }
                top += pageHeight + gap;
                if (top > offsetY + viewHeight) break;
            }
            updateVisiblePage(visible);
        }

        private void updateVisiblePage(int visible) {
            if (visible < 0) visible = 0;
            if (visible != page) {
                page = visible;
                updatePageIndicator(page + 1);
            }
        }

        /** يختار الصفحة الأقرب لمنتصف الشاشة (أدق من الصفحة الأولى الظاهرة). */
        private int pageAtCenter() {
            if (widths.length == 0) return 0;
            int center = offsetY + getHeight() / 2;
            int top = 0;
            for (int i = 0; i < widths.length; i++) {
                int h = Math.round(heights[i] * fitScale * zoom);
                if (center < top + h) return i;
                top += h + gap;
            }
            return widths.length - 1;
        }

        private Bitmap bitmapFor(int index) {
            int targetWidth = renderWidthFor(index);
            String key = index + "@" + targetWidth;
            Bitmap cached = bitmaps.get(key);
            if (cached != null && !cached.isRecycled()) {
                return cached;
            }
            Bitmap rendered = renderPage(index, targetWidth);
            if (rendered != null) {
                bitmaps.put(key, rendered);
            }
            return rendered;
        }

        private int renderWidthFor(int index) {
            float quality = zoom > 1.15f ? Math.min(2.2f, zoom) : 1.5f;
            int width = Math.round(widths[index] * fitScale * zoom * quality);
            if (width < 320) width = 320;
            if (width > MAX_BITMAP_WIDTH) width = MAX_BITMAP_WIDTH;
            return width;
        }

        private Bitmap renderPage(int index, int targetWidth) {
            if (renderer == null) return null;
            PdfRenderer.Page page = null;
            try {
                page = renderer.openPage(index);
                int pageWidth = Math.max(1, page.getWidth());
                int pageHeight = Math.max(1, page.getHeight());
                int width = Math.max(1, targetWidth);
                int height = Math.max(1, Math.round(pageHeight * (width / (float) pageWidth)));
                Bitmap bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
                bitmap.eraseColor(Color.WHITE);
                Matrix transform = new Matrix();
                transform.setScale(width / (float) pageWidth, height / (float) pageHeight);
                page.render(bitmap, null, transform, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);
                return bitmap;
            } catch (Throwable t) {
                return null;
            } finally {
                if (page != null) {
                    try {
                        page.close();
                    } catch (Throwable ignored) {
                    }
                }
            }
        }

        // ----- التكبير والتمرير -----

        void zoomBy(float factor) {
            applyZoom(factor, getWidth() / 2f, getHeight() / 2f);
        }

        private void applyZoom(float factor, float focusX, float focusY) {
            if (widths.length == 0) return;
            float oldZoom = zoom;
            float newZoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, oldZoom * factor));
            if (Math.abs(newZoom - oldZoom) < 0.001f) return;
            float contentX = (focusX + offsetX) / (fitScale * oldZoom);
            float contentY = (focusY + offsetY) / (fitScale * oldZoom);
            zoom = newZoom;
            computeMetrics();
            offsetX = Math.round(contentX * fitScale * zoom - focusX);
            offsetY = Math.round(contentY * fitScale * zoom - focusY);
            clampOffsets();
            invalidate();
        }

        private void toggleZoom(float focusX, float focusY) {
            if (zoom > MIN_ZOOM + 0.05f) {
                applyZoom(MIN_ZOOM / zoom, focusX, focusY);
            } else {
                applyZoom(DOUBLE_TAP_ZOOM, focusX, focusY);
            }
        }

        void goToPage(int target) {
            if (widths.length == 0) return;
            int clamped = Math.max(0, Math.min(target, widths.length - 1));
            scrollToPage(clamped, true);
        }

        private void scrollToPage(int target, boolean animate) {
            if (target < 0 || target >= widths.length) return;
            int top = 0;
            for (int i = 0; i < target; i++) {
                top += Math.round(heights[i] * fitScale * zoom) + gap;
            }
            int destination = Math.max(0, Math.min(top, maxOffsetY));
            if (animate) {
                scroller.startScroll(offsetX, offsetY, 0, destination - offsetY, 280);
                postInvalidateOnAnimation();
            } else {
                offsetY = destination;
                page = target;
                updatePageIndicator(page + 1);
                invalidate();
            }
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (released) return false;
            boolean scaled = scaleDetector.onTouchEvent(event);
            boolean handled = gestureDetector.onTouchEvent(event);
            return scaled || handled || true;
        }

        @Override
        public void computeScroll() {
            if (scroller.computeScrollOffset()) {
                offsetX = Math.max(0, Math.min(scroller.getCurrX(), maxOffsetX));
                offsetY = Math.max(0, Math.min(scroller.getCurrY(), maxOffsetY));
                postInvalidateOnAnimation();
            }
        }

        private final class ScaleListener extends ScaleGestureDetector.SimpleOnScaleGestureListener {
            @Override
            public boolean onScale(ScaleGestureDetector detector) {
                applyZoom(detector.getScaleFactor(), detector.getFocusX(), detector.getFocusY());
                return true;
            }
        }

        private final class GestureListener extends GestureDetector.SimpleOnGestureListener {

            @Override
            public boolean onDown(MotionEvent e) {
                scroller.forceFinished(true);
                return true;
            }

            @Override
            public boolean onScroll(MotionEvent e1, MotionEvent e2, float distanceX, float distanceY) {
                offsetX += Math.round(distanceX);
                offsetY += Math.round(distanceY);
                clampOffsets();
                invalidate();
                return true;
            }

            @Override
            public boolean onFling(MotionEvent e1, MotionEvent e2, float velocityX, float velocityY) {
                scroller.fling(offsetX, offsetY, Math.round(-velocityX), Math.round(-velocityY),
                        0, maxOffsetX, 0, maxOffsetY);
                postInvalidateOnAnimation();
                return true;
            }

            @Override
            public boolean onDoubleTap(MotionEvent e) {
                toggleZoom(e.getX(), e.getY());
                return true;
            }

            @Override
            public boolean onSingleTapConfirmed(MotionEvent e) {
                updateVisiblePage(pageAtCenter());
                return true;
            }

            @Override
            public boolean onSingleTapUp(MotionEvent e) {
                performClick();
                return true;
            }
        }
    }
}
