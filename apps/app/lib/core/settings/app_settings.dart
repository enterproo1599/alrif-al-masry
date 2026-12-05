import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حيثيات التطبيق المخزنة محليًا (الوضع، السمة، مقياس النص).
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static AppSettings? _instance;
  static AppSettings get instance => _instance ?? AppSettings._();

  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings._()
      .._mode = AppMode.values.firstWhere(
        (e) => e.dbValue == prefs.getString('alrif.mode'),
        orElse: () => AppMode.easy,
      )
      .._theme = ThemeModeChoice.values.firstWhere(
        (e) => e.dbValue == prefs.getString('alrif.theme'),
        orElse: () => ThemeModeChoice.day,
      )
      .._textScale =
          (prefs.getDouble('alrif.text_scale') ?? 1.0).clamp(0.8, 1.6);
    _instance = settings;
    return settings;
  }

  AppMode _mode = AppMode.easy;
  ThemeModeChoice _theme = ThemeModeChoice.day;
  double _textScale = 1.0;
  bool _loaded = false;

  AppMode get mode => _mode;
  ThemeModeChoice get theme => _theme;
  double get textScale => _textScale;
  bool get loaded => _loaded;

  set loaded(bool v) => _loaded = v;

  Future<void> setMode(AppMode mode) async {
    _mode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('alrif.mode', mode.dbValue);
    notifyListeners();
  }

  Future<void> setTheme(ThemeModeChoice theme) async {
    _theme = theme;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('alrif.theme', theme.dbValue);
    notifyListeners();
  }

  Future<void> setTextScale(double scale) async {
    _textScale = scale.clamp(0.8, 1.6);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('alrif.text_scale', _textScale);
    notifyListeners();
  }
}

/// أوضاع التطبيق من المواصفة §17.
enum AppMode {
  easy('easy', 'سهل', 'أزرار كبيرة وخطوات موجهة، التفاصيل التقنية مخفية'),
  standard('standard', 'قياسي', 'تصفية، مقارنة، تتبع محطات وتقارير'),
  admin('admin', 'إدارة',
      'المستخدمين، الصلاحيات، التفعيل، تخصيص العلامة، سجل التدقيق');

  const AppMode(this.dbValue, this.label, this.description);
  final String dbValue;
  final String label;
  final String description;

  static AppMode? tryParse(String? value) {
    for (final m in AppMode.values) {
      if (m.dbValue == value) return m;
    }
    return null;
  }
}

/// خيارات السمة من المواصفة §17.
enum ThemeModeChoice {
  day('day', 'نهاري'),
  night('night', 'ليلي'),
  sunlight('sunlight', 'شمس عالية التباين');

  const ThemeModeChoice(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ThemeModeChoice? tryParse(String? value) {
    for (final t in ThemeModeChoice.values) {
      if (t.dbValue == value) return t;
    }
    return null;
  }
}

/// بنّاء الثيمات. RTL افتراضي، خطوط النظام، أهداف لمس 48dp.
class AppTheme {
  AppTheme._();

  static const _earthGreen = Color(0xFF2E7D32);
  static const _earthDark = Color(0xFF1B5E20);
  static const _sand = Color(0xFFF5F0E8);

  /// Thème نهاري (Day) — ألوان أرضية مصرية.
  static ThemeData day({double textScale = 1.0}) {
    return _base(
      brightness: Brightness.light,
      primary: _earthGreen,
      surface: Colors.white,
      background: _sand,
      onPrimary: Colors.white,
      onSurface: const Color(0xFF212121),
      onBackground: const Color(0xFF3E2723),
      textScale: textScale,
    );
  }

  /// ثème ليلي (Night) — أسطح داكنة حقيقية، نص غير مشبع.
  static ThemeData night({double textScale = 1.0}) {
    return _base(
      brightness: Brightness.dark,
      primary: const Color(0xFF81C784),
      surface: const Color(0xFF121212),
      background: const Color(0xFF0A0A0A),
      onPrimary: const Color(0xFF002E10),
      onSurface: const Color(0xFFE0E0E0),
      onBackground: const Color(0xFFBDBDBD),
      textScale: textScale,
    );
  }

  /// ثème شمس عالي التباين (Sunlight) — خلفية قريبة من الأبيض، نص أسود، حدود قوية.
  static ThemeData sunlight({double textScale = 1.0}) {
    return _base(
      brightness: Brightness.light,
      primary: _earthDark,
      surface: Colors.white,
      background: const Color(0xFFFFFBF0),
      onPrimary: Colors.white,
      onSurface: Colors.black,
      onBackground: Colors.black,
      textScale: textScale,
    ).copyWith(
      dividerColor: Colors.black,
      disabledColor: Colors.black38,
      scaffoldBackgroundColor: const Color(0xFFFFFBF0),
    );
  }

  static ThemeData _base({
    required Brightness brightness,
    required Color primary,
    required Color surface,
    required Color background,
    required Color onPrimary,
    required Color onSurface,
    required Color onBackground,
    required double textScale,
  }) {
    final seed = primary;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primary.withValues(alpha: 0.15),
        onPrimaryContainer: primary,
        secondary: seed.withValues(alpha: 0.6),
        onSecondary: onSurface,
        secondaryContainer: seed.withValues(alpha: 0.1),
        onSecondaryContainer: onSurface,
        surface: surface,
        onSurface: onSurface,
        surfaceContainerHighest: surface,
        background: background,
        onBackground: onBackground,
        error: const Color(0xFFB3261E),
        onError: Colors.white,
        surfaceTint: brightness == Brightness.dark
            ? Colors.transparent
            : primary.withValues(alpha: 0.08),
      ),
      textTheme: _textTheme(brightness, textScale),
      primaryTextTheme: _textTheme(brightness, textScale),
      scaffoldBackgroundColor: background,
      cardColor: surface,
      dividerColor: onSurface.withValues(alpha: 0.12),
      splashColor: primary.withValues(alpha: 0.12),
      highlightColor: primary.withValues(alpha: 0.08),
      hoverColor: primary.withValues(alpha: 0.06),
      focusColor: primary.withValues(alpha: 0.1),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      listTileTheme: ListTileThemeData(
        dense: false,
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 16),
        minLeadingWidth: 48,
      ),
      inputDecorationTheme: _inputDecorationTheme(surface, onSurface),
      buttonTheme: ButtonThemeData(
        minWidth: 88,
        height: 48,
        textTheme: ButtonTextTheme.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      elevatedButtonTheme: _elevatedButtonTheme(primary, onPrimary),
      filledButtonTheme: _filledButtonTheme(primary, onPrimary),
      outlinedButtonTheme: _outlinedButtonTheme(primary, surface, onSurface),
      textButtonTheme: _textButtonTheme(primary),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: primary,
        checkmarkColor: onPrimary,
        disabledColor: onSurface.withValues(alpha: 0.38),
        labelStyle: TextStyle(
          color: onSurface,
          fontSize: 14 * textScale,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(
          color: onSurface,
          fontSize: 14 * textScale,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        side: BorderSide(color: onSurface.withValues(alpha: 0.32)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 56,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: primary.withValues(alpha: 0.15),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        titleTextStyle: TextStyle(
          color: onSurface,
          fontSize: 20 * textScale,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          color: onSurface,
          fontSize: 15 * textScale,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        checkColor: MaterialStateProperty.resolveWith<Color?>(
            (Set<MaterialState> states) =>
                states.contains(MaterialState.selected)
                    ? onPrimary
                    : onSurface),
        fillColor: MaterialStateProperty.resolveWith<Color?>(
            (Set<MaterialState> states) =>
                states.contains(MaterialState.selected) ? primary : surface),
        side: BorderSide(color: onSurface.withValues(alpha: 0.5)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: MaterialStateProperty.resolveWith<Color?>(
            (Set<MaterialState> states) =>
                states.contains(MaterialState.selected) ? primary : surface),
        trackColor: MaterialStateProperty.resolveWith<Color?>(
            (Set<MaterialState> states) =>
                states.contains(MaterialState.selected)
                    ? primary.withValues(alpha: 0.5)
                    : onSurface.withValues(alpha: 0.3)),
      ),
      radioTheme: RadioThemeData(
        fillColor: MaterialStateProperty.resolveWith<Color?>(
            (Set<MaterialState> states) =>
                states.contains(MaterialState.selected) ? primary : onSurface),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: onSurface.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(color: surface, fontSize: 13 * textScale),
        margin: const EdgeInsets.symmetric(vertical: 4),
      ),
      // حصريًا للنص العربي: لا خطوط من الشبكة، استخدام خط النظام.
      fontFamily: 'System UI',
    );
  }

  static TextTheme _textTheme(Brightness brightness, double scale) {
    final onSurface = brightness == Brightness.dark
        ? const Color(0xFFE0E0E0)
        : const Color(0xFF212121);
    final base = TextTheme(
      displayLarge: TextStyle(
        color: onSurface,
        fontSize: 32 * scale,
        fontWeight: FontWeight.w400,
      ),
      displayMedium: TextStyle(
        color: onSurface,
        fontSize: 28 * scale,
        fontWeight: FontWeight.w400,
      ),
      displaySmall: TextStyle(
        color: onSurface,
        fontSize: 24 * scale,
        fontWeight: FontWeight.w400,
      ),
      headlineLarge: TextStyle(
        color: onSurface,
        fontSize: 24 * scale,
        fontWeight: FontWeight.w700,
      ),
      headlineMedium: TextStyle(
        color: onSurface,
        fontSize: 20 * scale,
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: TextStyle(
        color: onSurface,
        fontSize: 18 * scale,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: TextStyle(
        color: onSurface,
        fontSize: 18 * scale,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: TextStyle(
        color: onSurface,
        fontSize: 16 * scale,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: TextStyle(
        color: onSurface,
        fontSize: 14 * scale,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(
        color: onSurface,
        fontSize: 16 * scale,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: TextStyle(
        color: onSurface,
        fontSize: 14 * scale,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: TextStyle(
        color: onSurface,
        fontSize: 12 * scale,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: TextStyle(
        color: onSurface,
        fontSize: 14 * scale,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: TextStyle(
        color: onSurface,
        fontSize: 12 * scale,
        fontWeight: FontWeight.w500,
      ),
      labelSmall: TextStyle(
        color: onSurface,
        fontSize: 11 * scale,
        fontWeight: FontWeight.w500,
      ),
    );
    return base.apply(fontFamily: 'System UI');
  }

  static InputDecorationTheme _inputDecorationTheme(
      Color surface, Color onSurface) {
    return InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: onSurface.withValues(alpha: 0.32)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: onSurface.withValues(alpha: 0.32)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _earthGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFB3261E)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFB3261E), width: 1.5),
      ),
      labelStyle: TextStyle(color: onSurface.withValues(alpha: 0.7)),
      hintStyle: TextStyle(color: onSurface.withValues(alpha: 0.45)),
      errorStyle: const TextStyle(color: Color(0xFFB3261E), fontSize: 13),
    );
  }

  static ElevatedButtonThemeData _elevatedButtonTheme(
      Color primary, Color onPrimary) {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        minimumSize: const Size(88, 48),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static FilledButtonThemeData _filledButtonTheme(
      Color primary, Color onPrimary) {
    return FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        minimumSize: const Size(88, 48),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static OutlinedButtonThemeData _outlinedButtonTheme(
      Color primary, Color surface, Color onSurface) {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: surface,
        foregroundColor: primary,
        minimumSize: const Size(88, 48),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        side: BorderSide(color: primary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static TextButtonThemeData _textButtonTheme(Color primary) {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        minimumSize: const Size(48, 40),
      ),
    );
  }
}

/// بنّاء الثيم المحدد حسب الاختيار الحالي.
ThemeData buildTheme(ThemeModeChoice choice, {double textScale = 1.0}) {
  switch (choice) {
    case ThemeModeChoice.day:
      return AppTheme.day(textScale: textScale);
    case ThemeModeChoice.night:
      return AppTheme.night(textScale: textScale);
    case ThemeModeChoice.sunlight:
      return AppTheme.sunlight(textScale: textScale);
  }
}
