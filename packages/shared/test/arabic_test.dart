import 'package:alrif_shared/alrif_shared.dart';
import 'package:test/test.dart';

void main() {
  group('digits', () {
    test('converts Arabic-Indic and Persian digits to western', () {
      expect(toWesternDigits('١٢٣٤٥٦٧٨٩٠'), '1234567890');
      expect(toWesternDigits('۱۲۳۴۵۶۷۸۹۰'), '1234567890');
      expect(toWesternDigits('س ١٢'), 'س 12');
    });

    test('converts western digits to Arabic-Indic', () {
      expect(toArabicIndicDigits('2026-12-04'), '٢٠٢٦-١٢-٠٤');
      expect(toArabicIndicDigits('abc'), 'abc');
    });
  });

  group('normalizeArabic', () {
    test('strips tashkeel and tatweel', () {
      expect(normalizeArabic('مُحَمَّـــد'), 'محمد');
    });

    test('unifies alef, ya and ta marbuta', () {
      expect(normalizeArabic('الإستشاريّة'), 'الاستشاريه');
      expect(normalizeArabic('مصطفى'), 'مصطفي');
    });

    test('normalizes digits, whitespace and Latin case', () {
      expect(normalizeArabic('  SR  ١٢٣  '), 'sr 123');
    });

    test('keeps ta marbuta when requested', () {
      expect(normalizeArabic('دائرة', unifyTaMarbuta: false), 'دائرة');
    });
  });

  group('display helpers', () {
    test('detects Arabic letters', () {
      expect(containsArabic('الريف'), isTrue);
      expect(containsArabic('Al-Rif 123'), isFalse);
      expect(containsArabic('شركة NILE'), isTrue);
    });

    test('isolates bidi content and removes nested isolates', () {
      final wrapped = bidiIsolate('1+250 / الاتجاه');
      expect(wrapped.startsWith('\u2068'), isTrue);
      expect(wrapped.endsWith('\u2069'), isTrue);
      expect(bidiIsolate(wrapped).split('\u2068').length, 2);
    });

    test('formatNumber groups thousands', () {
      expect(formatNumber(1234567.5), '1,234,567.50');
      expect(formatNumber(-42, decimals: 0), '-42');
      expect(formatNumber(999), '999.00');
    });

    test('arabicCount selects the right plural form', () {
      expect(arabicCount(0, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), 'لا زيارات');
      expect(arabicCount(1, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), 'زيارة');
      expect(arabicCount(2, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), 'زيارتان');
      expect(arabicCount(5, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), '5 زيارات');
      expect(arabicCount(11, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), '11 زيارة');
    });
  });
}
