import 'package:flutter/material.dart';

import '../../core/auth/auth_controller.dart';
import 'auth_widgets.dart';
import 'guest_gate.dart';

/// Sign-in screen.
///
/// Integration:
/// * [onAuthenticated] is called whenever a session was created, including an
///   inactive account. The host should inspect `controller.status` and route
///   [SessionStatus.pending] users to `PendingScreen`.
/// * [onGuest] is called after the guest session was created inside
///   [GuestGate]; the host should only navigate.
/// * Password reset is handled in-place, so no extra callback is required.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.controller,
    required this.onAuthenticated,
    required this.onGuest,
    required this.onSignUpRequested,
  });

  final AuthController controller;
  final VoidCallback onAuthenticated;
  final VoidCallback onGuest;
  final VoidCallback onSignUpRequested;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  bool _attempted = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.controller.busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _attempted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final signedIn = await widget.controller.signIn(
      email: _email.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    if (signedIn && widget.controller.user != null) {
      widget.onAuthenticated();
    }
  }

  Future<void> _openGuestGate() async {
    if (widget.controller.busy) return;
    final entered = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => GuestGate(
          controller: widget.controller,
          onEntered: () => Navigator.of(context).pop(true),
          onCancel: () => Navigator.of(context).pop(false),
        ),
      ),
    );
    if (!mounted) return;
    if (entered == true) widget.onGuest();
  }

  void _openPasswordReset() {
    showAuthDialog<void>(
      context: context,
      builder: (_) => _PasswordResetDialog(
        controller: widget.controller,
        initialEmail: _email.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.busy;
        final error = widget.controller.errorMessage;
        final autovalidate = _attempted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled;

        return AuthScaffold(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthCard(
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AuthHeader(
                          badge: 'مساحة عمل ميدانية',
                          title: 'تسجيل الدخول',
                          subtitle:
                              'أدخل بريدك الإلكتروني وكلمة المرور للوصول إلى مشروعاتك ومهام الجودة.',
                        ),
                        const SizedBox(height: 22),
                        if (error != null && error.trim().isNotEmpty) ...[
                          AuthBanner(
                            title: 'تعذر تسجيل الدخول',
                            message: error,
                          ),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                          controller: _email,
                          focusNode: _emailFocus,
                          enabled: !busy,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.email,
                            AutofillHints.username,
                          ],
                          autovalidateMode: autovalidate,
                          validator: AuthValidators.email,
                          onFieldSubmitted: (_) =>
                              _passwordFocus.requestFocus(),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          style: const TextStyle(
                            color: AuthPalette.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: authInputDecoration(
                            label: 'البريد الإلكتروني',
                            hint: 'name@company.com',
                            icon: Icons.alternate_email_rounded,
                          ),
                        ),
                        const SizedBox(height: 14),
                        AuthPasswordField(
                          controller: _password,
                          focusNode: _passwordFocus,
                          enabled: !busy,
                          label: 'كلمة المرور',
                          hint: '8 أحرف على الأقل',
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          autovalidateMode: autovalidate,
                          validator: AuthValidators.password,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 2),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: AuthTextLink(
                            label: 'نسيت كلمة المرور؟',
                            onPressed: busy ? null : _openPasswordReset,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AuthPrimaryButton(
                          label: 'تسجيل الدخول',
                          icon: Icons.login_rounded,
                          loading: busy,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 20),
                        const AuthDivider(),
                        const SizedBox(height: 16),
                        AuthSecondaryButton(
                          label: 'المتابعة كضيف',
                          icon: Icons.visibility_outlined,
                          onPressed: busy ? null : _openGuestGate,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'وصول مجمّع للقراءة فقط، دون أسماء مقاولين أو تفاصيل طلبات WIR أو بيانات مالية.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AuthPalette.muted,
                            fontSize: 11.5,
                            height: 1.55,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Flexible(
                    child: Text(
                      'ليس لديك حساب؟',
                      style: TextStyle(
                        color: AuthPalette.muted,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  AuthTextLink(
                    label: 'إنشاء حساب جديد',
                    onPressed: busy ? null : widget.onSignUpRequested,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'الوصول مخصص للحسابات المعتمدة من مسؤول النظام. الحسابات الجديدة تحتاج إلى تفعيل.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AuthPalette.muted,
                  fontSize: 11.5,
                  height: 1.55,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({
    required this.controller,
    required this.initialEmail,
  });

  final AuthController controller;
  final String initialEmail;

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _email =
      TextEditingController(text: widget.initialEmail);
  bool _attempted = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (widget.controller.busy) return;
    setState(() => _attempted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    await widget.controller.requestPasswordReset(_email.text.trim());
    if (!mounted) return;
    if (widget.controller.errorMessage == null) {
      setState(() => _sent = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.busy;
        final error = widget.controller.errorMessage;
        final autovalidate = _attempted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled;

        return AlertDialog(
          backgroundColor: AuthPalette.surface,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          icon: Icon(
            _sent ? Icons.mark_email_read_outlined : Icons.lock_reset_rounded,
            color: AuthPalette.primary,
            size: 34,
          ),
          title: Text(
            _sent ? 'تحقق من بريدك' : 'إعادة تعيين كلمة المرور',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AuthPalette.ink,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: SingleChildScrollView(
              child: _sent
                  ? const Text(
                      'إن كان البريد مسجلًا لدينا فسيصلك رابط إعادة تعيين كلمة المرور خلال دقائق. تحقق أيضًا من مجلد البريد غير المرغوب فيه.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AuthPalette.muted,
                        fontSize: 13.5,
                        height: 1.7,
                      ),
                    )
                  : Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'أدخل بريد الحساب وسنرسل رابط إعادة التعيين إن كان البريد مسجلًا.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AuthPalette.muted,
                              fontSize: 13,
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (error != null && error.trim().isNotEmpty) ...[
                            AuthBanner(
                              title: 'تعذر إرسال الرابط',
                              message: error,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _email,
                            enabled: !busy,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.email],
                            autovalidateMode: autovalidate,
                            validator: AuthValidators.email,
                            onFieldSubmitted: (_) => _send(),
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.left,
                            decoration: authInputDecoration(
                              label: 'البريد الإلكتروني',
                              hint: 'name@company.com',
                              icon: Icons.alternate_email_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
          actions: _sent
              ? [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: AuthPalette.primary,
                        minimumSize: const Size(48, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text('إغلاق'),
                    ),
                  ),
                ]
              : [
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed:
                              busy ? null : () => Navigator.of(context).pop(),
                          child: const Text('إلغاء'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: busy ? null : _send,
                          style: FilledButton.styleFrom(
                            backgroundColor: AuthPalette.primary,
                            minimumSize: const Size(48, 50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: busy
                              ? const SizedBox(
                                  width: 19,
                                  height: 19,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('إرسال الرابط'),
                        ),
                      ),
                    ],
                  ),
                ],
        );
      },
    );
  }
}
