import 'package:flutter/material.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/models/app_user.dart';
import 'auth_widgets.dart';

/// شاشة إنشاء حساب جديد.
///
/// الدور الافتراضي للحساب الجديد هو `pending` حتى يعتمده المشرف الفائق، لذلك
/// تُستدعى [onSubmitted] بعد نجاح الطلب أو طلب تأكيد البريد، وتتولى بقية
/// الشاشات إظهار [PendingScreen] بحسب حالة [AuthController].
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onSubmitted,
  });

  final AuthController controller;
  final VoidCallback onBack;
  final VoidCallback onSubmitted;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _entity = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  Affiliation _affiliation = Affiliation.company;
  bool _attempted = false;
  String? _info;

  bool get _needsEntity =>
      _affiliation == Affiliation.company ||
      _affiliation == Affiliation.consultantOffice;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _entity.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _attempted = true;
      _info = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = await widget.controller.signUp(
      fullName: _name.text.trim(),
      email: _email.text.trim(),
      password: _password.text,
      phone: AuthValidators.normalizePhone(_phone.text),
      affiliation: _affiliation,
      entityName: _entity.text.trim().isEmpty ? null : _entity.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      widget.onSubmitted();
      return;
    }
    if (widget.controller.user == null &&
        widget.controller.errorMessage == null) {
      setState(() {
        _info = 'تم إنشاء الحساب. افتح رابط التأكيد المرسل إلى بريدك ثم سجّل '
            'الدخول؛ وسيبقى الحساب بانتظار اعتماد المشرف.';
      });
      return;
    }
    if (widget.controller.status == SessionStatus.pending) {
      widget.onSubmitted();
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
        return AuthScaffold(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'رجوع',
            onPressed: busy ? null : widget.onBack,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthCard(
                child: Form(
                  key: _formKey,
                  autovalidateMode: autovalidate,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const AuthHeader(
                        icon: Icons.person_add_alt_1_outlined,
                        badge: 'حساب جديد',
                        title: 'إنشاء حساب',
                        subtitle:
                            'تُراجع الحسابات من إدارة المشروع قبل التفعيل. '
                            'استخدم بياناتك الرسمية كما تظهر في الهوية.',
                      ),
                      const SizedBox(height: 18),
                      if (error != null) ...[
                        AuthBanner(message: error),
                        const SizedBox(height: 12),
                      ],
                      if (_info != null) ...[
                        AuthBanner(
                          message: _info!,
                          tone: AuthBannerTone.success,
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        validator: AuthValidators.fullName,
                        enabled: !busy,
                        decoration: authInputDecoration(
                          label: 'الاسم الكامل',
                          icon: Icons.person_outline,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        validator: AuthValidators.egyptianMobile,
                        enabled: !busy,
                        decoration: authInputDecoration(
                          label: 'رقم الموبايل',
                          hint: '01xxxxxxxxx',
                          icon: Icons.phone_outlined,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: AuthValidators.email,
                        enabled: !busy,
                        decoration: authInputDecoration(
                          label: 'البريد الإلكتروني',
                          icon: Icons.alternate_email,
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<Affiliation>(
                        initialValue: _affiliation,
                        decoration: authInputDecoration(
                          label: 'الانتماء',
                          icon: Icons.apartment_outlined,
                        ),
                        items: Affiliation.values
                            .where((a) => a != Affiliation.guest)
                            .map(
                              (a) => DropdownMenuItem<Affiliation>(
                                value: a,
                                child: Text(a.arabicLabel),
                              ),
                            )
                            .toList(),
                        onChanged: busy
                            ? null
                            : (value) {
                                if (value == null) return;
                                setState(() => _affiliation = value);
                              },
                      ),
                      if (_affiliation != Affiliation.guest) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _entity,
                          textInputAction: TextInputAction.next,
                          validator: (value) {
                            if (!_needsEntity) return null;
                            return AuthValidators.entityName(value);
                          },
                          enabled: !busy,
                          decoration: authInputDecoration(
                            label: _needsEntity
                                ? 'اسم الجهة'
                                : 'اسم الجهة (اختياري)',
                            icon: Icons.business_outlined,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      AuthPasswordField(
                        controller: _password,
                        label: 'كلمة المرور',
                        validator: AuthValidators.password,
                        helperText: '8 أحرف على الأقل.',
                        textInputAction: TextInputAction.next,
                        enabled: !busy,
                        autofillHints: const [AutofillHints.newPassword],
                      ),
                      const SizedBox(height: 12),
                      AuthPasswordField(
                        controller: _confirm,
                        label: 'تأكيد كلمة المرور',
                        validator: (value) => AuthValidators.confirmPassword(
                            value, _password.text),
                        textInputAction: TextInputAction.done,
                        enabled: !busy,
                        autofillHints: const [AutofillHints.newPassword],
                        onFieldSubmitted: busy ? null : (_) => _submit(),
                      ),
                      const SizedBox(height: 20),
                      AuthPrimaryButton(
                        label: 'إرسال طلب الحساب',
                        icon: Icons.how_to_reg_outlined,
                        loading: busy,
                        onPressed: busy ? null : _submit,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: AuthTextLink(
                          label: 'لدي حساب بالفعل',
                          icon: Icons.login_rounded,
                          onPressed: busy ? null : widget.onBack,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// شاشة الحساب المعلّق (بانتظار اعتماد المشرف أو تفعيل البريد).
class PendingScreen extends StatelessWidget {
  const PendingScreen({
    super.key,
    required this.user,
    required this.controller,
    required this.onSignOut,
    required this.onRefresh,
  });

  final AppUser user;
  final AuthController controller;
  final VoidCallback onSignOut;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final busy = controller.busy;
        final error = controller.errorMessage;
        return AuthScaffold(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthHeader(
                      icon: Icons.hourglass_top_rounded,
                      badge: 'بانتظار التفعيل',
                      title: 'حسابك قيد المراجعة',
                      subtitle:
                          'تم إنشاء الحساب بنجاح. يلزم اعتماد المشرف الفائق أو '
                          'تفعيل البريد الإلكتروني قبل الدخول إلى مساحة العمل.',
                    ),
                    const SizedBox(height: 8),
                    AuthDetailRow(label: 'الاسم', value: user.displayName),
                    if (user.email != null)
                      AuthDetailRow(label: 'البريد', value: user.email!),
                    AuthDetailRow(
                      label: 'الحالة',
                      value: user.activationStatus.arabicLabel,
                    ),
                    AuthDetailRow(
                      label: 'الدور',
                      value: user.role.arabicLabel,
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      AuthBanner(message: error),
                    ],
                    const SizedBox(height: 20),
                    AuthPrimaryButton(
                      label: 'تحديث الحالة',
                      icon: Icons.refresh_rounded,
                      loading: busy,
                      onPressed: busy ? null : onRefresh,
                    ),
                    const SizedBox(height: 10),
                    AuthSecondaryButton(
                      label: 'تسجيل الخروج',
                      icon: Icons.logout_rounded,
                      onPressed: busy ? null : onSignOut,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
