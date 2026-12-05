import 'package:flutter/material.dart';

import '../../../core/settings/app_settings.dart';
import '../common/widgets.dart';
import 'branding_models.dart';
import 'splash_screen.dart';

/// شاشة "حول" تعرض التذييل الثابت وغير القابل للإزالة، وإعدادات العرض الحالية.
class AboutScreen extends StatelessWidget {
  const AboutScreen({this.branding, super.key});

  final BrandingConfig? branding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cfg = branding ?? BrandingConfig.defaults();
    return Scaffold(
      appBar: AppBar(
        title: const Text('حول التطبيق'),
        centerTitle: false,
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Text(
                cfg.appName,
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
              ),
            ),
            const SizedBox(height: 8),
            if (cfg.officeName != null) ...[
              Center(
                child: Text(
                  cfg.officeName!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
              ),
              const SizedBox(height: 16),
            ],
            const AppSectionHeader(
              title: 'إعدادات العرض الحالية',
              subtitle: 'الوضع والسمة ومقياس النص',
            ),
            ListTile(
              leading: const Icon(Icons.speed),
              title: const Text('الوضع'),
              trailing: Text(AppSettings.instance.mode.label),
            ),
            ListTile(
              leading: const Icon(Icons.brightness_6),
              title: const Text('السمة'),
              trailing: Text(AppSettings.instance.theme.label),
            ),
            ListTile(
              leading: const Icon(Icons.text_fields),
              title: const Text('مقياس النص'),
              trailing: Text(
                  '${(AppSettings.instance.textScale * 100).round()}%'),
            ),
            const Divider(height: 32),
            const AppSectionHeader(
              title: 'اعتمادات الإنشاء',
              subtitle: 'غير قابلة للإزالة',
            ),
            const CreditFooter(compact: false),
            const SizedBox(height: 16),
            const Text(
              'جميع الحقوق محفوظة لشركة تنمية الريف المصري الجديد. الإصدار 0.1.0.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
