import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_config.dart';
import 'core/auth/auth_controller.dart';
import 'core/bootstrap.dart';
import 'core/models/app_user.dart';
import 'core/settings/app_settings.dart';
import 'data/local/app_database.dart';
import 'features/admin/admin_users_screen.dart';
import 'features/map/map_screen.dart';
import 'features/offline/import_wizard_screen.dart';
import 'features/projects/projects_screen.dart';
import 'features/sync/sync_status_screen.dart';
import 'ui/auth/auth_screens.dart' hide LoginScreen, SignUpScreen;
import 'ui/auth/login_screen.dart';
import 'ui/branding/about_screen.dart';
import 'ui/branding/branding_models.dart';
import 'ui/common/widgets.dart';

/// شل التطبيق الرئيسي: الإعدادات → سبليش → المصادقة → اللوحة الرئيسية.
///
/// لا يفترض وجود بيانات اعتماد Supabase حقيقية: إذا لم تُمرر عبر
/// --dart-define، يُستخدم [UnavailableAuthRepository] وتُعرض رسالة
/// توضيحية بدلاً من التعطل.
class AlrifApp extends StatefulWidget {
  const AlrifApp({super.key, this.database});

  /// Local offline cache. Null when the platform cannot open it (for example a
  /// web build without `sql.js`); the UI then explains the limitation.
  final AppDatabase? database;

  @override
  State<AlrifApp> createState() => _AlrifAppState();
}

class _AlrifAppState extends State<AlrifApp> {
  AppSettings? _settings;
  AuthController? _controller;
  BrandingConfig _branding = BrandingConfig.defaults();
  bool _initializing = true;
  bool _showSignUp = false;
  String? _initError;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final config = AppConfig.fromEnvironment();
      final settings = await AppSettings.load();
      _settings?.removeListener(_onSettingsChanged);
      _settings = settings..addListener(_onSettingsChanged);
      final repository = await bootstrapAuth(config);
      final controller = AuthController(repository);
      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() {
        _controller?.dispose();
        _controller = controller;
        _branding = BrandingConfig.defaults();
        _initializing = false;
        _initError = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _initError = error.toString();
          _initializing = false;
        });
      }
    }
  }

  void _retryBootstrap() {
    setState(() {
      _initializing = true;
      _initError = null;
    });
    _bootstrap();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  Widget _buildSession(AuthController controller, AppSettings settings) {
    final user = controller.user;
    switch (controller.status) {
      case SessionStatus.initializing:
        return const _SplashPlaceholder();
      case SessionStatus.error:
        return _ErrorState(
          message: controller.errorMessage ?? 'حدث خطأ في الجلسة.',
          onRetry: () => controller.initialize(),
        );
      case SessionStatus.signedOut:
        if (_showSignUp) {
          return SignUpScreen(
            controller: controller,
            onBack: () => setState(() => _showSignUp = false),
            onSubmitted: () => setState(() => _showSignUp = false),
          );
        }
        return LoginScreen(
          controller: controller,
          onAuthenticated: () => setState(() {}),
          onGuest: () => setState(() {}),
          onSignUpRequested: () => setState(() => _showSignUp = true),
        );
      case SessionStatus.pending:
        if (user == null) {
          return LoginScreen(
            controller: controller,
            onAuthenticated: () => setState(() {}),
            onGuest: () => setState(() {}),
            onSignUpRequested: () => setState(() => _showSignUp = true),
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
            onAuthenticated: () => setState(() {}),
            onGuest: () => setState(() {}),
            onSignUpRequested: () => setState(() => _showSignUp = true),
          );
        }
        return DashboardScreen(
          user: user,
          controller: controller,
          settings: settings,
          branding: _branding,
          database: widget.database,
          onSignOut: () => controller.signOut(),
          onModeChanged: (mode) => settings.setMode(mode),
          onThemeChanged: (theme) => settings.setTheme(theme),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final theme = settings == null
        ? buildTheme(ThemeModeChoice.day)
        : buildTheme(settings.theme, textScale: settings.textScale);

    Widget home;
    if (_initializing) {
      home = const _SplashPlaceholder();
    } else if (_initError != null || _controller == null || settings == null) {
      home = _ErrorState(
        message: _initError ?? 'تعذر تهيئة التطبيق.',
        onRetry: _retryBootstrap,
      );
    } else {
      home = AnimatedBuilder(
        animation: _controller!,
        builder: (context, _) => _buildSession(_controller!, settings),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: MaterialApp(
        title: 'الريف المصرى',
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: buildTheme(
          ThemeModeChoice.night,
          textScale: settings?.textScale ?? 1.0,
        ),
        themeMode: settings == null
            ? ThemeMode.light
            : (settings.theme == ThemeModeChoice.night
                ? ThemeMode.dark
                : ThemeMode.light),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar'), Locale('en')],
        locale: const Locale('ar'),
        home: home,
      ),
    );
  }

  @override
  void dispose() {
    _settings?.removeListener(_onSettingsChanged);
    _controller?.dispose();
    widget.database?.close();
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
    final retry = onRetry;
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
                if (retry != null) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: retry,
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
    required this.database,
    required this.onSignOut,
    required this.onModeChanged,
    required this.onThemeChanged,
    super.key,
  });

  final AppUser user;
  final AuthController controller;
  final AppSettings settings;
  final BrandingConfig branding;
  final AppDatabase? database;
  final VoidCallback onSignOut;
  final ValueChanged<AppMode> onModeChanged;
  final ValueChanged<ThemeModeChoice> onThemeChanged;

  void _showProfile(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ملفي الشخصي'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الاسم: ${user.displayName}'),
            if (user.email != null) Text('البريد: ${user.email}'),
            if (user.phone != null) Text('الهاتف: ${user.phone}'),
            Text('الدور: ${user.role.arabicLabel}'),
            Text('الجهة: ${user.companyName ?? user.entityName ?? 'بدون جهة'}'),
            Text('الحالة: ${user.activationStatus.arabicLabel}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(branding.appName),
        actions: [
          IconButton(
            icon: const Icon(Icons.map_outlined),
            tooltip: 'الخريطة',
            onPressed: database != null
                ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MapScreen(database: database!),
                      ),
                    )
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.folder_outlined),
            tooltip: 'المشروعات والطرق',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ProjectsScreen(database: database),
              ),
            ),
          ),
          if (database != null)
            IconButton(
              icon: const Icon(Icons.map_outlined),
              tooltip: 'الخريطة',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MapScreen(database: database!),
                ),
              ),
            ),
          if (database != null) SyncStatusAppBarAction(database: database!),
          if (database != null && !user.isAnonymous)
            IconButton(
              icon: const Icon(Icons.upload_file),
              tooltip: 'استيراد بيانات أولية',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ImportWizardScreen(
                    database: database!,
                    projectId: user.companyId ?? '',
                    userId: user.id,
                  ),
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'حول التطبيق',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AboutScreen(branding: branding),
              ),
            ),
          ),
          if (user.role == UserRole.superAdmin)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings_outlined),
              tooltip: 'إدارة الحسابات',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AdminUsersScreen(controller: controller),
                ),
              ),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle),
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'profile',
                child: Text('ملفي الشخصي'),
              ),
              PopupMenuItem<String>(
                value: 'logout',
                child: Text('تسجيل الخروج'),
              ),
            ],
            onSelected: (value) {
              if (value == 'profile') _showProfile(context);
              if (value == 'logout') onSignOut();
            },
          ),
        ],
      ),
      drawer: _SettingsDrawer(
        settings: settings,
        branding: branding,
        onModeChanged: onModeChanged,
        onThemeChanged: onThemeChanged,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
              if (user.isAnonymous)
                const Text(
                  'جلسة ضيف — عرض البيانات المجمعة فقط.',
                  style: TextStyle(fontStyle: FontStyle.italic),
                )
              else
                Text(
                  'حالة الحساب: ${user.activationStatus.arabicLabel}',
                  textAlign: TextAlign.center,
                ),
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
      ),
    );
  }
}

/// Drawer الإعدادات (الوضع، السمة، مقياس النص، حول).
class _SettingsDrawer extends StatelessWidget {
  const _SettingsDrawer({
    required this.settings,
    required this.branding,
    required this.onModeChanged,
    required this.onThemeChanged,
  });

  final AppSettings settings;
  final BrandingConfig branding;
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
                    color: Colors.white.withValues(alpha: 0.9),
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
              onChanged: (v) {
                if (v != null) onModeChanged(v);
              },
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
              onChanged: (v) {
                if (v != null) onThemeChanged(v);
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.text_fields),
            title: const Text('مقياس النص'),
            subtitle: Text('${(settings.textScale * 100).round()}%'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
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
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AboutScreen(branding: branding),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
