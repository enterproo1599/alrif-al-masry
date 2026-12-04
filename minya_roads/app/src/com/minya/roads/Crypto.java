package com.minya.roads;

import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.security.spec.InvalidKeySpecException;
import java.util.Arrays;
import java.util.Locale;

import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;

/**
 * Crypto — حماية رمز الدخول (PIN) بواسطة PBKDF2.
 *
 * <p>قواعد ثابتة:
 * <ul>
 *   <li>لا يُخزَّن رمز الدخول أبدًا كنص صريح — فقط البصمة (hash) + ملح عشوائي.</li>
 *   <li>على الأجهزة الأقدم (API < 26) يُستخدم PBKDF2WithHmacSHA1 لأن
 *       PBKDF2WithHmacSHA256 غير متاح إلا من API 26، ومعه نرجع للمتاح بدلًا من الفشل.</li>
 *   <li>المقارنة عند التحقق تتم بزمن ثابت (constant-time) لمنع هجمات التوقيت.</li>
 * </ul>
 *
 * <p>صيغة التخزين:
 * <pre>pbkdf2$sha256$120000$<saltBase64>$<hashBase64></pre>
 * المُحلِّل (algorithm) مُسجَّل داخل السلسلة ليبقى التحقق متسقًا حتى لو تغيّر إصدار النظام.
 *
 * <p>الصف لا يعتمد على أي مكتبة أندرويد، ويمكن اختباره على JVM عادي.
 */
public final class Crypto {

    /** اسم المخطط المستخدم في صيغة التخزين. */
    public static final String SCHEME = "pbkdf2";

    /** PBKDF2 + HMAC-SHA1 (متاح من API 10 — يُستخدم قبل API 26). */
    public static final String ALG_SHA1 = "PBKDF2WithHmacSHA1";

    /** PBKDF2 + HMAC-SHA256 (متاح من API 26 فصاعدًا). */
    public static final String ALG_SHA256 = "PBKDF2WithHmacSHA256";

    /** وسم خوارزمية SHA-1 داخل صيغة التخزين. */
    public static final String TAG_SHA1 = "sha1";

    /** وسم خوارزمية SHA-256 داخل صيغة التخزين. */
    public static final String TAG_SHA256 = "sha256";

    /** عدد التكرارات الافتراضي. */
    public static final int DEFAULT_ITERATIONS = 120000;

    /** أقل عدد تكرارات مقبول (حماية من قيمة تالفة في التخزين). */
    public static final int MIN_ITERATIONS = 10000;

    /** أقصى عدد تكرارات مقبول. */
    public static final int MAX_ITERATIONS = 1000000;

    /** طول الملح العشوائي بالبايت. */
    public static final int SALT_LENGTH = 16;

    /** طول المفتاح المشتق بالبت. */
    public static final int KEY_LENGTH_BITS = 256;

    /** أول إصدار يدعم PBKDF2WithHmacSHA256. */
    public static final int API_SHA256 = 26;

    private static final SecureRandom RANDOM = new SecureRandom();

    private static final char[] B64 =
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".toCharArray();

    private Crypto() {
    }

    /* ============================================================
       واجهة عامة
       ============================================================ */

    /**
     * يبني بصمة PBKDF2 للرمز مع ملح عشوائي (باستخدام مستوى API الحالي).
     *
     * @param pin رمز الدخول (نص صريح — لا يُخزَّن).
     * @return سلسلة قابلة للتخزين تحتوي الخوارزمية والتكرارات والملح والبصمة.
     */
    public static String hashPin(String pin) {
        return hashPin(pin, DEFAULT_ITERATIONS, currentSdkInt());
    }

    /**
     * يبني بصمة PBKDF2 للرمز مع ملح عشوائي.
     *
     * @param pin        رمز الدخول.
     * @param iterations عدد التكرارات (يُقيَّم إلى مجال آمن).
     * @param sdkInt     مستوى API الذي يحدد الخوارزمية المفضّلة.
     * @return سلسلة قابلة للتخزين.
     */
    public static String hashPin(String pin, int iterations, int sdkInt) {
        String normalized = normalizePin(pin);
        if (normalized == null) {
            throw new IllegalArgumentException("PIN is required");
        }
        int iters = clampIterations(iterations);
        String algorithm = resolveAlgorithm(preferredAlgorithm(sdkInt));
        byte[] salt = new byte[SALT_LENGTH];
        RANDOM.nextBytes(salt);
        byte[] hash = derive(normalized, salt, iters, algorithm);
        return SCHEME + "$" + algorithmTag(algorithm) + "$" + iters
                + "$" + base64(salt) + "$" + base64(hash);
    }

    /**
     * يتحقق من الرمز مقابل بصمة مخزّنة، بمقارنة ثابتة الزمن.
     *
     * @param pin    الرمز المُدخل.
     * @param stored البصمة المخزّنة (كما أعادها {@link #hashPin}).
     * @return true إذا كان الرمز صحيحًا.
     */
    public static boolean verify(String pin, String stored) {
        if (pin == null || stored == null) {
            return false;
        }
        Parsed parsed = parse(stored);
        if (parsed == null) {
            return false;
        }
        byte[] salt = unbase64(parsed.salt);
        byte[] expected = unbase64(parsed.hash);
        if (salt == null || salt.length == 0 || expected == null || expected.length == 0) {
            return false;
        }
        String algorithm = longAlgorithm(parsed.algorithm);
        if (algorithm == null) {
            return false;
        }
        byte[] actual;
        try {
            actual = derive(pin, salt, parsed.iterations, algorithm);
        } catch (RuntimeException e) {
            return false;
        }
        return constantTimeEquals(expected, actual);
    }

    /**
     * يتحقق من صحة صيغة البصمة المخزّنة (بدون كشف أي سر).
     */
    public static boolean isValidStoredHash(String stored) {
        Parsed parsed = parse(stored);
        if (parsed == null) {
            return false;
        }
        byte[] salt = unbase64(parsed.salt);
        byte[] hash = unbase64(parsed.hash);
        return salt != null && salt.length > 0 && hash != null && hash.length > 0;
    }

    /**
     * مقارنة بصمات بزمن ثابت: لا تتوقف عند أول اختلاف.
     */
    public static boolean constantTimeEquals(byte[] a, byte[] b) {
        if (a == null || b == null) {
            return false;
        }
        int diff = a.length ^ b.length;
        int n = Math.max(a.length, b.length);
        for (int i = 0; i < n; i++) {
            int x = (i < a.length) ? (a[i] & 0xff) : 0;
            int y = (i < b.length) ? (b[i] & 0xff) : 0;
            diff |= (x ^ y);
        }
        return diff == 0;
    }

    /**
     * الخوارزمية المفضّلة حسب مستوى API:
     * API < 26 ← PBKDF2WithHmacSHA1، API ≥ 26 ← PBKDF2WithHmacSHA256.
     */
    public static String preferredAlgorithm(int sdkInt) {
        return (sdkInt >= API_SHA256) ? ALG_SHA256 : ALG_SHA1;
    }

    /** يتحقق من توفر خوارزمية على الجهاز الحالي. */
    public static boolean isAlgorithmAvailable(String algorithm) {
        if (algorithm == null) {
            return false;
        }
        try {
            SecretKeyFactory.getInstance(algorithm);
            return true;
        } catch (NoSuchAlgorithmException e) {
            return false;
        } catch (RuntimeException e) {
            return false;
        }
    }

    /**
     * يعيد الخوارزمية المتاحة فعليًا: المفضّلة، وإلا فالأخرى كاحتياط.
     *
     * @throws IllegalStateException إذا لم تتوفر أي خوارزمية PBKDF2.
     */
    public static String resolveAlgorithm(String preferred) {
        if (isAlgorithmAvailable(preferred)) {
            return preferred;
        }
        String alternate = ALG_SHA256.equals(preferred) ? ALG_SHA1 : ALG_SHA256;
        if (isAlgorithmAvailable(alternate)) {
            return alternate;
        }
        throw new IllegalStateException("No PBKDF2 algorithm available on this device");
    }

    /**
     * مستوى API الحالي (يعكس android.os.Build.VERSION.SDK_INT بدون اعتماد صريح).
     * يعيد 0 إذا لم تكن المنصة أندرويد.
     */
    public static int currentSdkInt() {
        try {
            Class<?> version = Class.forName("android.os.Build$VERSION");
            java.lang.reflect.Field field = version.getField("SDK_INT");
            Object value = field.get(null);
            if (value instanceof Integer) {
                return ((Integer) value).intValue();
            }
        } catch (Exception ignored) {
            // بيئة غير أندرويد — نستخدم أدن�� قيمة.
        }
        return 0;
    }

    /**
     * تنظيف الرمز من المسافات المحيطة. يعيد null إذا كان الرمز فارغًا.
     */
    public static String normalizePin(String pin) {
        if (pin == null) {
            return null;
        }
        String trimmed = pin.trim();
        if (trimmed.length() == 0) {
            return null;
        }
        return trimmed;
    }

    /* ============================================================
       التفاصيل الداخلية
       ============================================================ */

    private static int clampIterations(int iterations) {
        if (iterations < MIN_ITERATIONS) {
            return MIN_ITERATIONS;
        }
        if (iterations > MAX_ITERATIONS) {
            return MAX_ITERATIONS;
        }
        return iterations;
    }

    private static byte[] derive(String pin, byte[] salt, int iterations, String algorithm) {
        char[] chars = pin.toCharArray();
        try {
            return pbkdf2(chars, salt, iterations, algorithm);
        } finally {
            Arrays.fill(chars, '\0');
        }
    }

    private static byte[] pbkdf2(char[] password, byte[] salt, int iterations, String algorithm) {
        String alg = algorithm;
        try {
            return pbkdf2With(alg, password, salt, iterations);
        } catch (NoSuchAlgorithmException e) {
            // احتياط: الخوارزمية غير متاحة على هذا الجهاز — جرّب الأخرى.
            String fallback = ALG_SHA256.equals(alg) ? ALG_SHA1 : ALG_SHA256;
            try {
                return pbkdf2With(fallback, password, salt, iterations);
            } catch (NoSuchAlgorithmException e2) {
                throw new IllegalStateException("PBKDF2 is not available on this device");
            } catch (InvalidKeySpecException e2) {
                throw new IllegalStateException("PBKDF2 key derivation failed: " + e2.getMessage());
            }
        } catch (InvalidKeySpecException e) {
            throw new IllegalStateException("PBKDF2 key derivation failed: " + e.getMessage());
        }
    }

    private static byte[] pbkdf2With(String algorithm, char[] password, byte[] salt, int iterations)
            throws NoSuchAlgorithmException, InvalidKeySpecException {
        SecretKeyFactory factory = SecretKeyFactory.getInstance(algorithm);
        PBEKeySpec spec = new PBEKeySpec(password, salt, iterations, KEY_LENGTH_BITS);
        try {
            return factory.generateSecret(spec).getEncoded();
        } finally {
            spec.clearPassword();
        }
    }

    private static String algorithmTag(String algorithm) {
        if (ALG_SHA256.equals(algorithm)) {
            return TAG_SHA256;
        }
        return TAG_SHA1;
    }

    private static String longAlgorithm(String tag) {
        if (tag == null) {
            return null;
        }
        String t = tag.toLowerCase(Locale.US);
        if (TAG_SHA256.equals(t) || "sha-256".equals(t) || "hmacsha256".equals(t)) {
            return ALG_SHA256;
        }
        if (TAG_SHA1.equals(t) || "sha-1".equals(t) || "hmacsha1".equals(t)) {
            return ALG_SHA1;
        }
        return null;
    }

    /** تحليل صيغة التخزين. */
    private static final class Parsed {
        String algorithm;
        int iterations;
        String salt;
        String hash;
    }

    private static Parsed parse(String stored) {
        if (stored == null) {
            return null;
        }
        String text = stored.trim();
        if (text.length() == 0) {
            return null;
        }
        String[] parts = text.split("\\$", -1);
        if (parts.length < 5) {
            return null;
        }
        if (!parts[0].toLowerCase(Locale.US).startsWith(SCHEME)) {
            return null;
        }
        Parsed parsed = new Parsed();
        parsed.algorithm = parts[1];
        try {
            parsed.iterations = Integer.parseInt(parts[2].trim());
        } catch (NumberFormatException e) {
            return null;
        }
        if (parsed.iterations <= 0 || parsed.iterations > MAX_ITERATIONS) {
            return null;
        }
        parsed.salt = parts[3];
        parsed.hash = parts[4];
        if (parsed.salt.length() == 0 || parsed.hash.length() == 0) {
            return null;
        }
        return parsed;
    }

    /* ============================================================
       Base64 بسيط (بدون java.util.Base64 لأنها API 26+)
       ============================================================ */

    static String base64(byte[] data) {
        if (data == null) {
            return "";
        }
        StringBuilder out = new StringBuilder(((data.length + 2) / 3) * 4);
        int i = 0;
        while (i + 2 < data.length) {
            int n = ((data[i] & 0xff) << 16) | ((data[i + 1] & 0xff) << 8) | (data[i + 2] & 0xff);
            out.append(B64[(n >>> 18) & 63]);
            out.append(B64[(n >>> 12) & 63]);
            out.append(B64[(n >>> 6) & 63]);
            out.append(B64[n & 63]);
            i += 3;
        }
        int remaining = data.length - i;
        if (remaining == 1) {
            int n = (data[i] & 0xff) << 16;
            out.append(B64[(n >>> 18) & 63]);
            out.append(B64[(n >>> 12) & 63]);
            out.append("==");
        } else if (remaining == 2) {
            int n = ((data[i] & 0xff) << 16) | ((data[i + 1] & 0xff) << 8);
            out.append(B64[(n >>> 18) & 63]);
            out.append(B64[(n >>> 12) & 63]);
            out.append(B64[(n >>> 6) & 63]);
            out.append('=');
        }
        return out.toString();
    }

    static byte[] unbase64(String text) {
        if (text == null) {
            return null;
        }
        int len = text.length();
        while (len > 0 && text.charAt(len - 1) == '=') {
            len--;
        }
        byte[] out = new byte[(len * 6 + 7) / 8];
        int value = 0;
        int bits = 0;
        int p = 0;
        for (int i = 0; i < len; i++) {
            int digit = b64Value(text.charAt(i));
            if (digit < 0) {
                continue;
            }
            value = (value << 6) | digit;
            bits += 6;
            if (bits >= 8) {
                bits -= 8;
                if (p < out.length) {
                    out[p++] = (byte) ((value >>> bits) & 0xff);
                }
                value &= (1 << bits) - 1;
            }
        }
        byte[] result = new byte[p];
        System.arraycopy(out, 0, result, 0, p);
        return result;
    }

    private static int b64Value(char c) {
        if (c >= 'A' && c <= 'Z') {
            return c - 'A';
        }
        if (c >= 'a' && c <= 'z') {
            return c - 'a' + 26;
        }
        if (c >= '0' && c <= '9') {
            return c - '0' + 52;
        }
        if (c == '+') {
            return 62;
        }
        if (c == '/') {
            return 63;
        }
        return -1;
    }
}
