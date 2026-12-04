package com.minya.roads;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.content.res.AssetManager;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import android.webkit.MimeTypeMap;

import java.io.File;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * مزوّد محتوى (قراءة فقط) يقدّم ملفات {@code assets/sources/} ومجلد الكاش عبر
 * {@code content://com.minya.roads.files/...} — بدون أي وصول خارجي.
 *
 * <p>شكل الروابط:
 * <ul>
 *   <li>{@code content://com.minya.roads.files/sources/<name>} → {@code assets/sources/<name>}</li>
 *   <li>{@code content://com.minya.roads.files/cache/<name>} → ملف داخل مجلد كاش التطبيق</li>
 * </ul>
 *
 * <p>قواعد الأمان:
 * <ul>
 *   <li>لا يُقبل أي مسار يحتوي على {@code ..} أو {@code /} داخل اسم الملف.</li>
 *   <li>مجلد الأصول مسطّح: اسم ملف واحد فقط بدون مجلدات فرعية.</li>
 *   <li>مجلد الكاش: يُتحقق من المسار القياسي (canonical) داخل مجلد الكاش.</li>
 *   <li>الكتابة ممنوعة: {@link #openFile(Uri, String)} يدعم وضع {@code "r"} فقط.</li>
 * </ul>
 */
public class SourceProvider extends ContentProvider {

    /** اسم الـ authority كما هو معلن في AndroidManifest.xml. */
    public static final String AUTHORITY = "com.minya.roads.files";

    /** المجلد داخل الأصول الذي تُقدَّم ملفاته. */
    public static final String ASSET_DIR = "sources";

    /** نطاق (scope) ملفات الأصول. */
    public static final String SCOPE_ASSETS = "sources";

    /** نطاق (scope) ملفات الكاش. */
    public static final String SCOPE_CACHE = "cache";

    private static final String CACHE_SUBDIR = "provider";
    private static final String COLUMN_MIME = "mime_type";
    private static final String[] COLUMNS = {
            OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE, COLUMN_MIME
    };

    // ------------------------------------------------------------------
    // أدوات مساعدة (قد يستخدمها الجسر الأصلي للمشاركة)
    // ------------------------------------------------------------------

    /**
     * يطبّع مسار الأصل إلى اسم ملف بسيط داخل {@code assets/sources/}.
     *
     * @return اسم الملف، أو {@code null} إذا كان المسار غير صالح أو يحتوي على محاولة خروج.
     */
    public static String normalizeAssetName(String raw) {
        if (raw == null) return null;
        String value = raw.trim();
        if (value.length() == 0 || value.length() > 256) return null;
        int cut = value.indexOf('#');
        if (cut >= 0) value = value.substring(0, cut);
        cut = value.indexOf('?');
        if (cut >= 0) value = value.substring(0, cut);
        value = value.replace('\\', '/');
        if (value.length() == 0) return null;
        if (value.startsWith("/")) return null; // مسار مطلق → مرفوض
        String[] parts = value.split("/");
        String name = null;
        for (String part : parts) {
            if (part.length() == 0) continue;
            if (".".equals(part) || "..".equals(part)) return null; // path traversal
            if ("assets".equals(part) || ASSET_DIR.equals(part)) continue; // بادئات مسموحة
            if (name != null) return null; // أكثر من مجلد → مرفوض (الأصول مسطّحة)
            name = part;
        }
        if (name == null) return null;
        if (!isSafeFileName(name)) return null;
        return name;
    }

    /** يتحقق أن الاسم ملف بسيط بدون فواصل أو محارف خطرة. */
    public static boolean isSafeFileName(String name) {
        if (name == null || name.length() == 0 || name.length() > 128) return false;
        if (".".equals(name) || "..".equals(name)) return false;
        if (name.indexOf("..") >= 0) return false;
        for (int i = 0; i < name.length(); i++) {
            char c = name.charAt(i);
            if (c == '/' || c == '\\' || c == ':' || c == 0) return false;
            if (c < 0x20 || c == 0x7f) return false;
        }
        return true;
    }

    /** رابط content:// لملف داخل assets/sources. */
    public static Uri uriForAsset(String assetPath) {
        String name = normalizeAssetName(assetPath);
        if (name == null) return null;
        return new Uri.Builder()
                .scheme("content")
                .authority(AUTHORITY)
                .appendPath(SCOPE_ASSETS)
                .appendPath(name)
                .build();
    }

    /** رابط content:// لملف داخل مجلد كاش التطبيق (أو null إن كان خارجه). */
    public static Uri uriForCacheFile(Context context, File file) {
        if (context == null || file == null) return null;
        try {
            File root = context.getCacheDir();
            String rootPath = root.getCanonicalPath();
            String filePath = file.getCanonicalPath();
            if (!filePath.startsWith(rootPath + File.separator)) return null;
            String relative = filePath.substring(rootPath.length() + 1);
            if (relative.length() == 0) return null;
            Uri.Builder builder = new Uri.Builder()
                    .scheme("content")
                    .authority(AUTHORITY)
                    .appendPath(SCOPE_CACHE);
            String[] segments = relative.split("/");
            for (String segment : segments) {
                if (segment.length() == 0) return null;
                builder.appendPath(segment);
            }
            return builder.build();
        } catch (IOException e) {
            return null;
        }
    }

    /** نوع MIME حسب الامتداد. */
    public static String mimeFor(String name) {
        if (name == null) return "application/octet-stream";
        int dot = name.lastIndexOf('.');
        String extension = dot >= 0 ? name.substring(dot + 1).toLowerCase(Locale.US) : "";
        if ("pdf".equals(extension)) return "application/pdf";
        if ("csv".equals(extension)) return "text/csv";
        if ("kml".equals(extension)) return "application/vnd.google-earth.kml+xml";
        if ("kmz".equals(extension)) return "application/vnd.google-earth.kmz";
        if ("html".equals(extension) || "htm".equals(extension)) return "text/html";
        if ("json".equals(extension)) return "application/json";
        if ("py".equals(extension)) return "text/x-python";
        if ("txt".equals(extension)) return "text/plain";
        String mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension);
        if (mime != null) return mime;
        return "application/octet-stream";
    }

    // ------------------------------------------------------------------
    // ContentProvider
    // ------------------------------------------------------------------

    @Override
    public boolean onCreate() {
        return true;
    }

    @Override
    public String getType(Uri uri) {
        try {
            Target target = resolve(uri);
            return mimeFor(target.displayName());
        } catch (FileNotFoundException e) {
            return null;
        }
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection,
                        String[] selectionArgs, String sortOrder) {
        Target target;
        try {
            target = resolve(uri);
        } catch (FileNotFoundException e) {
            return null;
        }
        MatrixCursor cursor = new MatrixCursor(COLUMNS);
        long size = target.isAsset ? assetSize(target.assetName) : target.file.length();
        cursor.addRow(new Object[]{target.displayName(), size, mimeFor(target.displayName())});
        return cursor;
    }

    /**
     * فتح الملف للقراءة فقط.
     *
     * @param mode يجب أن يكون {@code "r"} — أي وضع كتابة يُرفض.
     */
    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        if (!"r".equals(mode)) {
            throw new FileNotFoundException("SourceProvider is read-only (mode=" + mode + ")");
        }
        Target target = resolve(uri);
        try {
            File file = target.isAsset ? materializeAsset(target.assetName) : target.file;
            return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY);
        } catch (IOException e) {
            throw new FileNotFoundException("cannot open " + uri);
        }
    }

    @Override
    public android.content.res.AssetFileDescriptor openAssetFile(Uri uri, String mode)
            throws FileNotFoundException {
        if (!"r".equals(mode)) {
            throw new FileNotFoundException("SourceProvider is read-only (mode=" + mode + ")");
        }
        Target target = resolve(uri);
        try {
            File file = target.isAsset ? materializeAsset(target.assetName) : target.file;
            ParcelFileDescriptor descriptor = ParcelFileDescriptor.open(
                    file, ParcelFileDescriptor.MODE_READ_ONLY);
            return new android.content.res.AssetFileDescriptor(descriptor, 0,
                    android.content.res.AssetFileDescriptor.UNKNOWN_LENGTH);
        } catch (IOException e) {
            throw new FileNotFoundException("cannot open " + uri);
        }
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        throw new UnsupportedOperationException("SourceProvider is read-only");
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        throw new UnsupportedOperationException("SourceProvider is read-only");
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        throw new UnsupportedOperationException("SourceProvider is read-only");
    }

    @Override
    public Bundle call(String method, String arg, Bundle extras) {
        if ("assetUri".equals(method) && arg != null) {
            Uri uri = uriForAsset(arg);
            Bundle result = new Bundle();
            result.putString("uri", uri == null ? null : uri.toString());
            return result;
        }
        return null;
    }

    // ------------------------------------------------------------------
    // التحقق من المسارات
    // ------------------------------------------------------------------

    /** الهدف المحسوب من رابط content://. */
    private static final class Target {
        final boolean isAsset;
        final String assetName;
        final File file;

        Target(boolean isAsset, String assetName, File file) {
            this.isAsset = isAsset;
            this.assetName = assetName;
            this.file = file;
        }

        String displayName() {
            return isAsset ? assetName : file.getName();
        }
    }

    private Target resolve(Uri uri) throws FileNotFoundException {
        if (uri == null) throw new FileNotFoundException("null uri");
        String authority = uri.getAuthority();
        if (authority == null || !AUTHORITY.equals(authority)) {
            throw new FileNotFoundException("unknown authority: " + authority);
        }
        String path = uri.getPath();
        if (path == null) throw new FileNotFoundException("empty path");
        List<String> segments = new ArrayList<String>();
        for (String part : path.split("/")) {
            if (part.length() > 0) segments.add(part);
        }
        if (segments.isEmpty()) throw new FileNotFoundException("empty path");
        String scope = segments.get(0);
        if (SCOPE_ASSETS.equals(scope)) {
            if (segments.size() != 2) {
                throw new FileNotFoundException("assets scope accepts a single file name");
            }
            String name = segments.get(1);
            if (!isSafeFileName(name)) {
                throw new FileNotFoundException("illegal asset name");
            }
            return new Target(true, name, null);
        }
        if (SCOPE_CACHE.equals(scope)) {
            if (segments.size() < 2) {
                throw new FileNotFoundException("cache scope requires a file name");
            }
            Context context = getContext();
            if (context == null) throw new FileNotFoundException("no context");
            File root = context.getCacheDir();
            File target = root;
            for (int i = 1; i < segments.size(); i++) {
                String segment = segments.get(i);
                if (!isSafeFileName(segment)) {
                    throw new FileNotFoundException("illegal cache segment");
                }
                target = new File(target, segment);
            }
            try {
                String rootPath = root.getCanonicalPath();
                String targetPath = target.getCanonicalPath();
                if (!targetPath.startsWith(rootPath + File.separator)) {
                    throw new FileNotFoundException("outside cache dir");
                }
            } catch (IOException e) {
                throw new FileNotFoundException("cannot resolve cache path");
            }
            if (!target.isFile()) {
                throw new FileNotFoundException("no such file: " + target.getName());
            }
            return new Target(false, null, target);
        }
        throw new FileNotFoundException("unknown scope: " + scope);
    }

    private long assetSize(String name) {
        Context context = getContext();
        if (context == null) return 0;
        AssetManager assets = context.getAssets();
        try {
            java.io.InputStream stream = assets.open(ASSET_DIR + "/" + name);
            try {
                return stream.available();
            } finally {
                stream.close();
            }
        } catch (IOException e) {
            return 0;
        }
    }

    /**
     * ينسخ الأصل إلى مجلد الكاش (أصول APK مضغوطة فلا تُفتح كـ file descriptor)
     * ثم يعيد الملف للقراءة.
     */
    private File materializeAsset(String name) throws IOException {
        Context context = getContext();
        if (context == null) throw new IOException("no context");
        File dir = new File(context.getCacheDir(), CACHE_SUBDIR);
        if (!dir.exists() && !dir.mkdirs()) {
            throw new IOException("cannot create cache dir");
        }
        File target = new File(dir, name);
        File temp = new File(dir, name + ".part");
        InputStream in = null;
        OutputStream out = null;
        try {
            in = context.getAssets().open(ASSET_DIR + "/" + name);
            out = new FileOutputStream(temp);
            byte[] buffer = new byte[16384];
            int read;
            while ((read = in.read(buffer)) > 0) {
                out.write(buffer, 0, read);
            }
            out.flush();
        } finally {
            if (in != null) {
                try {
                    in.close();
                } catch (IOException ignored) {
                }
            }
            if (out != null) {
                try {
                    out.close();
                } catch (IOException ignored) {
                }
            }
        }
        if (target.exists() && !target.delete()) {
            throw new IOException("cannot replace cached file");
        }
        if (!temp.renameTo(target)) {
            throw new IOException("cannot finalize cached file");
        }
        return target;
    }
}
