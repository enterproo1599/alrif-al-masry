/// Arabic normalization and display helpers.
///
/// Used for search, matching and bidi-safe rendering. It deliberately does not
/// transliterate: the canonical form remains Arabic.
library;

const arabicIndicDigits = '٠١٢٣٤٥٦٧٨٩';
const extendedArabicDigits = '۰۱۲۳۴۵۶۷۸۹';
const westernDigits = '0123456789';

const _fsi = '\u2068'; // First Strong Isolate
const _pdi = '\u2069'; // Pop Directional Isolate
const _lrm = '\u200E'; // Left-to-Right Mark

final _diacritics = RegExp(
  '[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]',
);
final _whitespace = RegExp(r'\s+');

/// Converts Arabic-Indic and extended Arabic-Indic digits to ASCII digits.
String toWesternDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final i1 = arabicIndicDigits.indexOf(char);
    final i2 = extendedArabicDigits.indexOf(char);
    if (i1 >= 0) {
      buffer.write(westernDigits[i1]);
    } else if (i2 >= 0) {
      buffer.write(westernDigits[i2]);
    } else {
      buffer.write(char);
    }
  }
  return buffer.toString();
}

/// Converts ASCII digits to Arabic-Indic digits for Arabic display.
String toArabicIndicDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final index = westernDigits.indexOf(char);
    buffer.write(index >= 0 ? arabicIndicDigits[index] : char);
  }
  return buffer.toString();
}

/// Normalizes Arabic text for search: strips tashkeel/tatweel, unifies alef,
/// ya and ta marbuta, lowercases Latin and collapses whitespace.
String normalizeArabic(
  String input, {
  bool unifyTaMarbuta = true,
  bool unifyYa = true,
  bool lowerLatin = true,
}) {
  var text = toWesternDigits(input);
  text = text.replaceAll(_diacritics, '').replaceAll('\u0640', '');
  text = text.replaceAll(RegExp('[أإآٱ]'), 'ا');
  if (unifyYa) text = text.replaceAll('ى', 'ي');
  if (unifyTaMarbuta) text = text.replaceAll('ة', 'ه');
  text = text.replaceAll('\u200C', '').replaceAll('\u200D', '');
  if (lowerLatin) text = text.toLowerCase();
  return text.trim().replaceAll(_whitespace, ' ');
}

/// Wraps ambiguous content (numbers, stations, mixed scripts) in a bidi
/// isolate so Arabic and Latin runs keep their intended order in RTL layout.
String bidiIsolate(String text) {
  final cleaned = text.replaceAll(_fsi, '').replaceAll(_pdi, '');
  return '$_fsi$cleaned$_pdi';
}

/// Marks an engineering value as left-to-right inside an RTL paragraph.
String ltr(String text) => '$_lrm$text$_lrm';

/// True when the string contains at least one Arabic letter.
bool containsArabic(String input) =>
    RegExp(r'[\u0600-\u06FF\u0750-\u077F]').hasMatch(input);

/// Arabic-first plural helper for the common 0/1/2/3-10/11+ forms.
String arabicCount(int count, String singular, String dual, String few, String many) {
  if (count == 0) return 'لا $few';
  if (count == 1) return singular;
  if (count == 2) return dual;
  if (count >= 3 && count <= 10) return '$count $few';
  return '$count $many';
}

/// Formats a number with grouped thousands and fixed decimals.
String formatNumber(num value, {int decimals = 2, bool grouping = true}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');
  var whole = parts.first;
  if (grouping && whole.length > 3) {
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
      buffer.write(whole[i]);
    }
    whole = buffer.toString();
  }
  final result = decimals == 0 ? whole : '$whole.${parts[1]}';
  return negative ? '-$result' : result;
}
