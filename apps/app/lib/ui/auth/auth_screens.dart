import 'package:flutter/material.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_repository.dart';
import '../../core/models/app_user.dart';

/// شريط إدخال مشترك مع التحقق والعرض/إخفاء كلمة المرور.
class _AppTextField extends StatelessWidget {
  const _AppTextField({
    required this.label,
    this.controller,
    this.obscureText = false,
    this.keyboardType,
    this.autofillHints,
    this.prefixIcon,
    this.suffix,
    this.validator,
    this.onChanged,
  });

  final String label;
  final TextEditingController? controller;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final IconData? prefixIcon;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      validator: validator,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 16),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
        suffix: suffix,
      ),
    );
  }
}

bool _isValidEmail(String value) {
  return RegExp(
    r'^[a-zA-Z0-9.]+@[a-zA-Z0-9]+\.[a-zA-Z]+',
    caseSensitive: false,
  ).hasMatch(value.trim());
}

bool _isValidEgyptianPhone(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  return RegExp(r'^01[0125][0-9]{8}$').hasMatch(digits);
}

/// شاشة تسجيل الدخول.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.controller,
    required this.onAuthenticated,
    required this.onGuest,
    required this.onSignUpRequested,
    super.key,
  });

  final AuthController controller;
  final VoidCallback onAuthenticated;
  final VoidCallback onGuest;
  final VoidCallback onSignUpRequested;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final ok = await widget.controller.signIn(
      email: _email.text.trim(),
      password: _password.text,
    );
    if (ok && mounted) widget.onAuthenticated();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تسجيل الدخول')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'مرحباً بعودتك',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'الدخول إلى نظام الريف المصرى',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),
                      _AppTextField(
                        label: 'البريد الإلكتروني',
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        prefixIcon: Icons.email,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'الرجاء إدخال البريد الإلكتروني';
                          }
                          if (!_isValidEmail(v)) {
                            return 'صيغة البريد الإلكتروني غير صحيحة';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _AppTextField(
                        label: 'كلمة المرور',
                        controller: _password,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        prefixIcon: Icons.lock,
                        suffix: IconButton(
                          icon: Icon(_obscure
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'الرجاء إدخال كلمة المرور';
                          }
                          if (v.length < 8) {
                            return 'كلمة المرور يجب أن تكون 8 أحرف على الأقل';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: widget.controller.busy
                              ? null
                              : () async {
                                  await widget.controller
                                      .requestPasswordReset(_email.text);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'تم إرسال رابط إعادة التعيين إلى بريدك إن وجد')),
                                    );
                                  }
                                },
                          child: const Text('نسيت كلمة المرور؟'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      LoadingButton(
                        label: 'تسجيل الدخول',
                        onPressed: _submit,
                        loading: widget.controller.busy,
                        icon: Icons.login,
                      ),
                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'أو',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant),
                          ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: widget.controller.busy
                              ? null
                              : widget.onGuest,
                          icon: const Icon(Icons.person_outline),
                          label: const Text('الدخول كضيف'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: widget.controller.busy
                              ? null
                              : widget.onSignUpRequested,
                          child: const Text('إنشاء حساب جديد'),
                        ),
                      ),
                      if (widget.controller.errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            widget.controller.errorMessage!,
                            style: TextStyle(
                                color: theme.colorScheme.onErrorContainer),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة إنشاء الحساب.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({
    required this.controller,
    required this.onSubmitted,
    required this.onBack,
    super.key,
  });

  final AuthController controller;
  final VoidCallback onSubmitted;
  final VoidCallback onBack;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _entity = TextEditingController();
  final _form = GlobalKey<FormState>();
  Affiliation _affiliation = Affiliation.company;
  bool _obscure = true;
  bool _obscureConfirm = true;
  bool _terms = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    _entity.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_terms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء الموافقة على الشروط والأحكام')),
      );
      return;
    }
    final ok = await widget.controller.signUp(
      fullName: _name.text.trim(),
      email: _email.text.trim(),
      password: _password.text,
      phone: _phone.text.trim(),
      affiliation: _affiliation,
      entityName:
          _affiliation == Affiliation.owner ? null : _entity.text.trim().isEmpty
              ? null
              : _entity.text.trim(),
    );
    if (ok && mounted) widget.onSubmitted();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إنشاء حساب جديد'),
          leading: BackButton(onPressed: widget.onBack),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'انضم إلى الريف المصرى',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      _AppTextField(
                        label: 'الاسم الكامل',
                        controller: _name,
                        prefixIcon: Icons.person,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'الرجاء إدخال الاسم الكامل';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _AppTextField(
                        label: 'البريد الإلكتروني',
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        prefixIcon: Icons.email,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'الرجاء إدخال البريد الإلكتروني';
                          }
                          if (!_isValidEmail(v)) {
                            return 'صيغة البريد الإلكتروني غير صحيحة';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _AppTextField(
                        label: 'رقم الجوال',
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        autofillHints: const [AutofillHints.phone],
                        prefixIcon: Icons.phone,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'الرجاء إدخال رقم الجوال';
                          }
                          if (!_isValidEgyptianPhone(v)) {
                            return 'صيغة رقم الجوال المصري غير صحيحة (مثال: 010xxxxxxxx)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<Affiliation>(
                        value: _affiliation,
                        items: Affiliation.values.where((a) => a != Affiliation.guest)
                            .map((a) => DropdownMenuItem(
                                  value: a,
                                  child: Text(a.arabicLabel),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _affiliation = v!),
                        decoration: const InputDecoration(
                          labelText: 'الصفة / جهة الانتماء',
                          prefixIcon: Icon(Icons.work_outline),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_affiliation != Affiliation.owner)
                        _AppTextField(
                          label: 'اسم الشركة / المكتب',
                          controller: _entity,
                          prefixIcon: Icons.business,
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'الرجاء إدخال اسم الشركة أو المكتب';
                            }
                            return null;
                          },
                        ),
                      const SizedBox(height: 16),
                      _AppTextField(
                        label: 'كلمة المرور',
                        controller: _password,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.newPassword],
                        prefixIcon: Icons.lock,
                        suffix: IconButton(
                          icon: Icon(_obscure
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'الرجاء إدخال كلمة المرور';
                          }
                          if (v.length < 8) {
                            return 'كلمة المرور يجب أن تكون 8 أحرف على الأقل';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _AppTextField(
                        label: 'تأكيد كلمة المرور',
                        controller: _confirm,
                        obscureText: _obscureConfirm,
                        prefixIcon: Icons.lock_outline,
                        suffix: IconButton(
                          icon: Icon(_obscureConfirm
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () =>
                              setState(() => _obscureConfirm = !_obscureConfirm),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'الرجاء تأكيد كلمة المرور';
                          }
                          if (v != _password.text) {
                            return 'كلمة المرور غير متطابقة';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Checkbox(
                            value: _terms,
                            onChanged: (v) => setState(() => _terms = v ?? false),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                text: 'أوافق على ',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      LoadingButton(
                        label: 'إنشاء الحساب',
                        onPressed: _submit,
                        loading: widget.controller.busy,
                        icon: Icons.person_add,
                      ),
                      const SizedBox(height: 16),
                      if (widget.controller.errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            widget.controller.errorMessage!,
                            style: TextStyle(
                                color: theme.colorScheme.onErrorContainer),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: widget.controller.busy
                            ? null
                            : widget.onBack,
                        child: const Text('العودة إلى تسجيل الدخول'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة انتظار التفعيل من المشرف.
class PendingScreen extends StatelessWidget {
  const PendingScreen({
    required this.user,
    required this.controller,
    required this.onSignOut,
    required this.onRefresh,
    super.key,
  });

  final AppUser user;
  final AuthController controller;
  final VoidCallback onSignOut;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusText = switch (user.activationStatus) {
      ActivationStatus.suspended => 'حالياً حسابك موقوف من قبل المشرف.',
      _ => 'تم إنشاء حسابك وهو بانتظار التفعيل من قبل مسؤول النظام.',
    };
    };
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الحساب قيد الانتظار')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ActivationBadge(status: user.activationStatus),
                    const SizedBox(height: 16),
                    Text(
                      statusText,
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    AppCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _DetailRow(label: 'الاسم', value: user.displayName),
                          _DetailRow(label: 'البريد', value: user.email ?? '—'),
                          _DetailRow(label: 'الجوال', value: user.phone ?? '—'),
                          _DetailRow(
                              label: 'الانتماء', value: user.affiliation.arabicLabel),
                          _DetailRow(label: 'الدور', value: user.role.arabicLabel),
                          if (user.companyName != null)
                            _DetailRow(
                                label: 'الشركة', value: user.companyName!),
                          if (user.entityName != null)
                            _DetailRow(
                                label: 'الكيان', value: user.entityName!),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: controller.busy ? null : onRefresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('تحقق من حالة التفعيل'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: controller.busy ? null : onSignOut,
                        child: const Text('تسجيل الخروج'),
                      ),
                    ),
                    if (controller.errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          controller.errorMessage!,
                          style: TextStyle(
                              color: theme.colorScheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// بوابة الدخول كضيف مع شرح القيود.
class GuestGate extends StatefulWidget {
  const GuestGate({
    required this.controller,
    required this.onEntered,
    required this.onCancel,
    super.key,
  });

  final AuthController controller;
  final VoidCallback onEntered;
  final VoidCallback onCancel;

  @override
  State<GuestGate> createState() => _GuestGateState();
}

class _GuestGateState extends State<GuestGate> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('الدخول كضيف'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                  'كمستخدم ضيف، يمكنك الاطلاع على البيانات المجمعة فقط (نسبة الإنجاز وحالة الخريطة).'),
              SizedBox(height: 8),
              Text(
                  'لا يمكنك رؤية أسماء المقاولين، تفاصيل WIR، القيم المالية، صور الموظفين، أو الدردشة.'),
              SizedBox(height: 8),
              Text('الجلسة محدودة ومعدلة بعدد الطلبات.', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: widget.onCancel,
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: widget.controller.busy ? null : () async {
              final ok = await widget.controller.continueAsGuest();
              if (ok && mounted) widget.onEntered();
            },
            child: const Text('متابعة كضيف'),
          ),
        ],
      ),
    );
  }
}
