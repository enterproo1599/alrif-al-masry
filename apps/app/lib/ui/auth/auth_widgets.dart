import 'package:flutter/material.dart';

/// Warm, field-oriented palette used across the authentication flow.
///
/// The screens are deliberately self-contained: they apply their own
/// [Directionality] and [Theme] so the auth UI is correct even before the
/// application shell configures an Arabic theme.
abstract final class AuthPalette {
  static const Color primary = Color(0xFF0F5B52);
  static const Color primaryDark = Color(0xFF0A403A);
  static const Color gold = Color(0xFFC08A3E);
  static const Color ink = Color(0xFF172B2C);
  static const Color muted = Color(0xFF5E6B68);
  static const Color background = Color(0xFFF4F0E7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color field = Color(0xFFF8FAF8);
  static const Color border = Color(0xFFDCE3DD);
  static const Color error = Color(0xFFB3261E);
  static const Color warning = Color(0xFF9A6A12);
  static const Color success = Color(0xFF1E6B4F);
}

abstract final class AuthTheme {
  static ThemeData of(BuildContext context) {
    final base = Theme.of(context);
    final scheme = ColorScheme.fromSeed(
      seedColor: AuthPalette.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AuthPalette.primary,
      onPrimary: Colors.white,
      secondary: AuthPalette.gold,
      onSecondary: Colors.white,
      surface: AuthPalette.surface,
      onSurface: AuthPalette.ink,
      error: AuthPalette.error,
      onError: Colors.white,
    );

    OutlineInputBorder border(Color color, {double width = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: AuthPalette.background,
      textTheme: base.textTheme.apply(
        bodyColor: AuthPalette.ink,
        displayColor: AuthPalette.ink,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AuthPalette.field,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        labelStyle: const TextStyle(
          color: AuthPalette.muted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: const TextStyle(
          color: AuthPalette.primary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        hintStyle: const TextStyle(
          color: Color(0xFF97A19D),
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        helperStyle: const TextStyle(
          color: AuthPalette.muted,
          fontSize: 12,
          height: 1.45,
        ),
        errorStyle: const TextStyle(
          color: AuthPalette.error,
          fontSize: 12,
          height: 1.45,
          fontWeight: FontWeight.w600,
        ),
        helperMaxLines: 2,
        errorMaxLines: 3,
        prefixIconColor: AuthPalette.muted,
        suffixIconColor: AuthPalette.muted,
        border: border(AuthPalette.border),
        enabledBorder: border(AuthPalette.border),
        focusedBorder: border(AuthPalette.primary, width: 1.6),
        errorBorder: border(AuthPalette.error, width: 1.2),
        focusedErrorBorder: border(AuthPalette.error, width: 1.6),
        disabledBorder: border(AuthPalette.border.withOpacity(0.6)),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AuthPalette.primary,
        selectionColor: Color(0x330F5B52),
        selectionHandleColor: AuthPalette.primary,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: const BorderSide(color: Color(0xFF9BA6A1), width: 1.4),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AuthPalette.primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AuthPalette.ink,
        contentTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }

  static Widget wrap(BuildContext context, Widget child) {
    return Theme(data: of(context), child: child);
  }
}

/// Shows a dialog inside the auth design system, always RTL.
Future<T?> showAuthDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Theme(
          data: AuthTheme.of(context),
          child: builder(dialogContext),
        ),
      );
    },
  );
}

void showAuthMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Directionality(
        textDirection: TextDirection.rtl,
        child: Text(message, textAlign: TextAlign.start),
      ),
      backgroundColor: isError ? AuthPalette.error : AuthPalette.ink,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

/// Page frame shared by every auth screen.
///
/// It owns RTL, safe-area handling, scrolling, keyboard dismissal and the
/// 480dp reading width required on tablet and web.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.child,
    this.leading,
    this.showBrand = true,
    this.maxWidth = 480,
  });

  final Widget child;
  final Widget? leading;
  final bool showBrand;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AuthTheme.wrap(
        context,
        Scaffold(
          backgroundColor: AuthPalette.background,
          body: Stack(
            children: [
              const Positioned(
                top: -130,
                right: -110,
                child: _Glow(color: Color(0x140F5B52), size: 340),
              ),
              const Positioned(
                bottom: -170,
                left: -130,
                child: _Glow(color: Color(0x1FC08A3E), size: 400),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final minHeight = constraints.maxHeight > 64
                        ? constraints.maxHeight - 48
                        : 0.0;
                    return SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: minHeight),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _AuthTopBar(
                                  leading: leading,
                                  showBrand: showBrand,
                                ),
                                const SizedBox(height: 26),
                                child,
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withOpacity(0)],
            stops: const [0, 1],
          ),
        ),
      ),
    );
  }
}

class _AuthTopBar extends StatelessWidget {
  const _AuthTopBar({required this.leading, required this.showBrand});

  final Widget? leading;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    if (!showBrand) return const SizedBox.shrink();
    return Row(
      children: [
        SizedBox(
          width: 48,
          height: 48,
          child: leading == null ? null : Center(child: leading),
        ),
        const Expanded(child: Center(child: _AuthBrand())),
        const SizedBox(width: 48, height: 48),
      ],
    );
  }
}

class _AuthBrand extends StatelessWidget {
  const _AuthBrand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [AuthPalette.primary, AuthPalette.primaryDark],
            ),
            boxShadow: [
              BoxShadow(
                color: AuthPalette.primary.withOpacity(0.24),
                blurRadius: 16,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: const Icon(
            Icons.engineering_rounded,
            color: Colors.white,
            size: 25,
          ),
        ),
        const SizedBox(width: 10),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              'الريف المصرى',
              style: TextStyle(
                color: AuthPalette.ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'ضبط الجودة والأعمال الميدانية',
              style: TextStyle(
                color: AuthPalette.muted,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class AuthCard extends StatelessWidget {
  const AuthCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AuthPalette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AuthPalette.border),
        boxShadow: [
          BoxShadow(
            color: AuthPalette.ink.withOpacity(0.07),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.badge,
    this.icon,
  });

  final String title;
  final String subtitle;
  final String? badge;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (badge != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF4F2),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badge!,
              style: const TextStyle(
                color: AuthPalette.primary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDF4F2),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: AuthPalette.primary, size: 24),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AuthPalette.ink,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: const TextStyle(
            color: AuthPalette.muted,
            fontSize: 14,
            height: 1.65,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

enum AuthBannerTone { error, warning, success, info }

class AuthBanner extends StatelessWidget {
  const AuthBanner({
    super.key,
    required this.message,
    this.title,
    this.tone = AuthBannerTone.error,
    this.action,
  });

  final String message;
  final String? title;
  final AuthBannerTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (background, border, foreground, icon) = switch (tone) {
      AuthBannerTone.error => (
          const Color(0xFFFDF1F0),
          const Color(0xFFF2C9C5),
          AuthPalette.error,
          Icons.error_outline_rounded,
        ),
      AuthBannerTone.warning => (
          const Color(0xFFFFF6E5),
          const Color(0xFFF0D9A8),
          AuthPalette.warning,
          Icons.info_outline_rounded,
        ),
      AuthBannerTone.success => (
          const Color(0xFFEDF7F1),
          const Color(0xFFC5E3D4),
          AuthPalette.success,
          Icons.check_circle_outline_rounded,
        ),
      AuthBannerTone.info => (
          const Color(0xFFEEF5F6),
          const Color(0xFFC8DEE0),
          AuthPalette.primary,
          Icons.lightbulb_outline_rounded,
        ),
    };

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: foreground, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(
                      title!,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    message,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      height: 1.55,
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: 6),
                    action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = !loading && onPressed != null;
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: AuthPalette.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AuthPalette.primary.withOpacity(0.45),
          disabledForegroundColor: Colors.white.withOpacity(0.85),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        child: loading
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              ),
      ),
    );
  }
}

class AuthSecondaryButton extends StatelessWidget {
  const AuthSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = !loading && onPressed != null;
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: AuthPalette.primary,
          backgroundColor: Colors.white,
          disabledForegroundColor: AuthPalette.primary.withOpacity(0.42),
          side: BorderSide(
            color: enabled
                ? AuthPalette.primary.withOpacity(0.32)
                : AuthPalette.border,
            width: 1.3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: loading
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AuthPalette.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
                ],
              ),
      ),
    );
  }
}

class AuthTextLink extends StatelessWidget {
  const AuthTextLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

class AuthDivider extends StatelessWidget {
  const AuthDivider({super.key, this.label = 'أو'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AuthPalette.border, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: const TextStyle(
              color: AuthPalette.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Expanded(child: Divider(color: AuthPalette.border, height: 1)),
      ],
    );
  }
}

class AuthDetailRow extends StatelessWidget {
  const AuthDetailRow({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: const TextStyle(
                color: AuthPalette.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.start,
              style: const TextStyle(
                color: AuthPalette.ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.validator,
    this.helperText,
    this.textInputAction = TextInputAction.done,
    this.onFieldSubmitted,
    this.focusNode,
    this.autofillHints = const [AutofillHints.password],
    this.enabled = true,
    this.autovalidateMode = AutovalidateMode.disabled,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final String? helperText;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final FocusNode? focusNode;
  final Iterable<String> autofillHints;
  final bool enabled;
  final AutovalidateMode autovalidateMode;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _obscured = true;

  void _toggleVisibility() {
    setState(() => _obscured = !_obscured);
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      obscureText: _obscured,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      autovalidateMode: widget.autovalidateMode,
      style: const TextStyle(
        color: AuthPalette.ink,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
      decoration: authInputDecoration(
        label: widget.label,
        hint: widget.hint,
        icon: Icons.lock_outline_rounded,
        helperText: widget.helperText,
        suffixIcon: IconButton(
          tooltip: _obscured ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
          onPressed: widget.enabled ? _toggleVisibility : null,
          icon: Icon(
            _obscured
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 21,
          ),
        ),
      ),
    );
  }
}

InputDecoration authInputDecoration({
  required String label,
  String? hint,
  IconData? icon,
  Widget? suffixIcon,
  String? helperText,
  String? counterText,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helperText,
    counterText: counterText,
    alignLabelWithHint: false,
    prefixIcon: icon == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
            child: Icon(icon, size: 20),
          ),
    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    suffixIcon: suffixIcon,
    suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
  );
}

/// Validation and normalization helpers. No `intl` dependency is required.
abstract final class AuthValidators {
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$',
  );
  static final RegExp _mobilePattern = RegExp(r'^01[0125][0-9]{8}$');
  static final RegExp _nameLetterPattern = RegExp(r'[A-Za-z\u0600-\u06FF]');

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'أدخل البريد الإلكتروني.';
    if (email.length > 254 || email.contains('..')) {
      return 'صيغة البريد الإلكتروني غير صحيحة.';
    }
    final at = email.indexOf('@');
    if (at <= 0 || at > 64 || !_emailPattern.hasMatch(email)) {
      return 'صيغة البريد الإلكتروني غير صحيحة.';
    }
    return null;
  }

  static String? password(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'أدخل كلمة المرور.';
    if (password.length < 8) {
      return 'كلمة المرور يجب أن تكون 8 أحرف على الأقل.';
    }
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'أعد إدخال كلمة المرور.';
    if (value != password) return 'كلمتا المرور غير متطابقتين.';
    return null;
  }

  static String? fullName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'أدخل الاسم الكامل.';
    if (name.length < 3) return 'الاسم قصير جدًا. أدخله كما يظهر في الهوية.';
    if (!_nameLetterPattern.hasMatch(name)) return 'أدخل اسمًا صحيحًا.';
    return null;
  }

  static String? entityName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'أدخل اسم الجهة.';
    if (name.length < 2) return 'اسم الجهة قصير جدًا.';
    return null;
  }

  /// Normalizes Arabic-Indic and Persian digits to ASCII and strips common
  /// separators before validating an Egyptian mobile number.
  static String normalizePhone(String? value) {
    var result = value ?? '';
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      result =
          result.replaceAll(arabicIndic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result.replaceAll(RegExp(r'[\s\u00A0\-()]'), '');
  }

  static String? egyptianMobile(String? value) {
    final mobile = normalizePhone(value);
    if (mobile.isEmpty) return 'أدخل رقم الموبايل.';
    if (!_mobilePattern.hasMatch(mobile)) {
      return 'أدخل رقم موبايل مصري صحيح يبدأ بـ 010 أو 011 أو 012 أو 015.';
    }
    return null;
  }
}
