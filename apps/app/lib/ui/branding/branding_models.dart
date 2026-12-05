/// إعدادات العلامة التجارية للتطبيق.
///
/// القيم افتراضية من المواصفة §6. النص الثابت للاعتمادات لا يُحذف ولا يُعدل
/// من واجهة المستخدم؛ يمكن للمشرف فقط تغيير الاسم والشعار والاسم المكتبي عبر
/// جدول `branding_settings` (مستقبلياً عبر Realtime).
class BrandingConfig {
  const BrandingConfig({
    required this.appName,
    this.officeName,
    this.logoUrl,
    this.splashDuration = const Duration(seconds: 3),
    this.splashAnimationEnabled = true,
  });

  factory BrandingConfig.defaults() => const BrandingConfig(
        appName: 'الريف المصرى',
        officeName: 'شركة تنمية الريف المصري الجديد',
        splashDuration: Duration(seconds: 3),
        splashAnimationEnabled: true,
      );

  /// Parsing from a future `branding_settings` row; never crashes on missing fields.
  factory BrandingConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return BrandingConfig.defaults();
    final rawDuration = json['splash_duration_seconds'] as num?;
    Duration duration;
    if (rawDuration != null) {
      final seconds = rawDuration.toInt().clamp(0, 5);
      duration = Duration(seconds: seconds);
    } else {
      duration = const Duration(seconds: 3);
    }
    return BrandingConfig(
      appName: (json['app_name'] as String?)?.trim().isNotEmpty == true
          ? json['app_name'] as String
          : BrandingConfig.defaults().appName,
      officeName: json['office_name'] as String?,
      logoUrl: json['logo_url'] as String?,
      splashDuration: duration,
      splashAnimationEnabled: json['splash_animation_enabled'] as bool? ?? true,
    );
  }

  final String appName;
  final String? officeName;
  final String? logoUrl;
  final Duration splashDuration;
  final bool splashAnimationEnabled;

  BrandingConfig copyWith({
    String? appName,
    String? officeName,
    String? logoUrl,
    Duration? splashDuration,
    bool? splashAnimationEnabled,
  }) =>
      BrandingConfig(
        appName: appName ?? this.appName,
        officeName: officeName ?? this.officeName,
        logoUrl: logoUrl ?? this.logoUrl,
        splashDuration: splashDuration ?? this.splashDuration,
        splashAnimationEnabled:
            splashAnimationEnabled ?? this.splashAnimationEnabled,
      );

  Map<String, dynamic> toJson() => {
        'app_name': appName,
        'office_name': officeName,
        'logo_url': logoUrl,
        'splash_duration_seconds': splashDuration.inSeconds,
        'splash_animation_enabled': splashAnimationEnabled,
      };
}

/// النص الثابت غير القابل للإزالة من المواصفة §6 (About / footer).
const kFixedCreditFooter =
    'إنشاء: م/ عمرو حسين عيسى (01032258579) | بإشراف: مكتب أ.د/ حسن مهدي للاستشارات الهندسية | شركة تنمية الريف المصري الجديد';

/// نص الشاشة الترحيبية الثابت والمُركَّز (hard-coded credit).
const kSplashCredit = 'إنشاء م/ عمرو حسين عيسى';

/// حد الأدنى والأقصى لمدة الرسم المتحرك المنصوص عليها في §6 (0.5–5 ثانية).
const kSplashDurationMin = Duration(milliseconds: 500);
const kSplashDurationMax = Duration(seconds: 5);

Duration clampSplashDuration(Duration duration) {
  if (duration < kSplashDurationMin) return kSplashDurationMin;
  if (duration > kSplashDurationMax) return kSplashDurationMax;
  return duration;
}
