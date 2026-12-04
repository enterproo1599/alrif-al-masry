import 'package:flutter/material.dart';

import 'core/app_config.dart';
import 'core/auth/auth_controller.dart';
import 'core/auth/auth_repository.dart';
import 'core/bootstrap.dart';
import 'core/models/app_user.dart';
import 'core/settings/app_settings.dart';
import 'ui/auth/auth_screens.dart';
import 'ui/auth/login_screen.dart';
import 'ui/branding/about_screen.dart';
import 'ui/branding/branding_models.dart';
import 'ui/branding/splash_screen.dart';
import 'features/admin/admin_users_screen.dart';

/// شل التطبيق الرئيسي: الإعدادات → سبليش → المصادقة → اللوحة الرئيسية.
///
/// لا يفترض وجود بيانات اعتماد Supabase حقيقية: إذا لم تُمرر عبر
/// --dart-define، يُستخدم [UnavailableAuthRepository] وتُعرض رسالة
/// توضيحية بدلاً من التعطل.
class AlrifApp extends StatefulWidget {
  const AlrifApp({super.key});

  @override
  State<AlrifApp> createState() => _AlrifAppState();
}

class _AlrifAppState extends State<AlrifApp> {
  AppSettings? _settings;
  AuthRepository? _repository;
  AuthController? _controller;
  BrandingConfig _branding = BrandingConfig.defaults();
  bool _initializing = true;
  String? _initError;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final config = AppConfig.fromEnvironment();
      _settings = await AppSettings.load();
      _repository = await bootstrapAuth(config);
      _controller = AuthController(_repository!);
      await _controller!.initialize();
      _branding = BrandingConfig.defaults();
      if (mounted) setState(() => _initializing = false);
    } catch (error) {
      if (mounted) {
        setState(() {
          _initError = error.toString();
          _initializing = false;
        });
      }
    }
  }

  /// يعرض الشاشة المناسبة بناءً على حالة الجلسة.
  Widget _home() {
    if (_initializing) {
      return const _SplashPlaceholder();
    }
    if (_initError != null || _controller == null || _settings == null) {
      return _ErrorState(message: _initError ?? 'تعذر تهيئة التطبيق.');
    }

    final controller = _controller!;
    final user = controller.user;

    switch (controller.status) {
      case SessionStatus.initializing:
        return const _SplashPlaceholder();
      case SessionStatus.signedOut:
        return LoginScreen(
          controller: controller,
          onAuthenticated: () {},
          onGuest: () {},
          onSignUpRequested: () {},
        );
      case SessionStatus.pending:
        if (user == null) {
          return LoginScreen(
            controller: controller,
            onAuthenticated: () {},
            onGuest: () {},
            onSignUpRequested: () {},
          );
        }
        return PendingScreen(
          user: user,
          controller: controller,
          onSignOut: () => controller.signOut(),
          onRefresh: () => controller.refreshProfile(),
        );
      case SessionStatus.ready:
        if (user == null) {
          return LoginScreen(
            controller: controller,
            onAuthenticated: () {},
            onGuest: () {},
            onSignUpRequested: () {},
          );
        }
        return DashboardScreen(
          user: user,
          controller: controller,
          settings: _settings!,
          branding: _branding,
          onSignOut: () => controller.signOut(),
          onModeChanged: (mode) => _settings!.setMode(mode),
          onThemeChanged: (theme) => _settings!.setTheme(theme),
        );
      case SessionStatus.error:
        return _ErrorState(
          message: controller.errorMessage ?? 'حدث خطأ في الجلسة.',
          onRetry: () => controller.initialize(),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _settings == null
        ? buildTheme(ThemeModeChoice.day)
        : buildTheme(_settings!.theme, textScale: _settings!.textScale);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: MaterialApp(
        title: 'الريف المصرى',
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: buildTheme(ThemeModeChoice.night,
            textScale: _settings?.textScale ?? 1.0),
        themeMode: _settings == null
            ? ThemeMode.light
            : (_settings!.theme == ThemeModeChoice.night
                ? ThemeMode.dark
                : ThemeMode.light),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar'), Locale('en')],
        locale: const Locale('ar'),
        home: _home(),
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}

/// شاشة مؤقتة أثناء التهيئة (قبل اكتمال تحميل الإعدادات والمصادقة).
class _SplashPlaceholder extends StatelessWidget {
  const _SplashPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      ),
    );
  }
}

/// شاشة خطأ أولية عند فشل التهيئة.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 56),
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: onRetry,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// لوحة القيادة الرئيسية (داتشبورد) تُعرض بعد تسجيل الدخول الناجح.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    required this.user,
    required this.controller,
    required this.settings,
    required this.branding,
    required this.onSignOut,
    required this.onModeChanged,
    required this.onThemeChanged,
    super.key,
  });

  final AppUser user;
  final AuthController controller;
  final AppSettings settings;
  final BrandingConfig branding;
  final VoidCallback onSignOut;
  final ValueChanged<AppMode> onModeChanged;
  final ValueChanged<ThemeModeChoice> onThemeChanged;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(branding.appName),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AboutScreen(branding: branding),
              ),
            ),
          ),
          if (user.role == UserRole.superAdmin)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings_outlined),
              tooltip: 'إدارة الحسابات',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AdminUsersScreen(controller: controller),
                ),
              ),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'profile',
                child: Text('ملفي الشخصي'),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Text('تسجيل الخروج'),
              ),
            ],
            onSelected: (value) {
              if (value == 'logout') onSignOut();
            },
          ),
        ],
      ),
      drawer: _SettingsDrawer(
        settings: settings,
        onModeChanged: onModeChanged,
        onThemeChanged: onThemeChanged,
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 24),
            ActivationBadge(status: user.activationStatus),
            const SizedBox(height: 16),
            Text(
              'أهلاً بك، ${user.displayName}',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '${user.role.arabicLabel} • ${user.companyName ?? 'بدون شركة'}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 32),
            if (user.isAnonymous) ...[
              const Text(
                'جلسة ضيف — عرض البيانات المجمعة فقط.',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ] else ...[
              Text(
                'حالة الحساب: ${user.activationStatus.arabicLabel}',
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: controller.busy ? null : onSignOut,
                icon: const Icon(Icons.logout),
                label: const Text('تسجيل الخروج'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

///Drawer الإعدادات (الوضع، السمة، مقياس النص، حول).
class _SettingsDrawer extends StatelessWidget {
  const _SettingsDrawer({
    required this.settings,
    required this.onModeChanged,
    required this.onThemeChanged,
  });

  final AppSettings settings;
  final ValueChanged<AppMode> onModeChanged;
  final ValueChanged<ThemeModeChoice> onThemeChanged;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text(
                  'الريف المصرى',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'الإعدادات',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.speed),
            title: const Text('الوضع'),
            subtitle: Text(settings.mode.description),
            trailing: DropdownButton<AppMode>(
              value: settings.mode,
              items: AppMode.values
                  .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                  .toList(),
              onChanged: (v) => v != null ? onModeChanged(v) : null,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6),
            title: const Text('السمة'),
            subtitle: Text(settings.theme.label),
            trailing: DropdownButton<ThemeModeChoice>(
              value: settings.theme,
              items: ThemeModeChoice.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                  .toList(),
              onChanged: (v) => v != null ? onThemeChanged(v) : null,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.text_fields),
            title: const Text('مقياس النص'),
            subtitle: Text('${(settings.textScale * 100).round()}%'),
            trailing: Row(
              mainSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: () => settings.setTextScale(
                    (settings.textScale - 0.1).clamp(0.8, 1.6),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () => settings.setTextScale(
                    (settings.textScale + 0.1).clamp(0.8, 1.6),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('حول التطبيق'),
            onTap: () {},
          ),
        ],
      ),
    );
  }
}
