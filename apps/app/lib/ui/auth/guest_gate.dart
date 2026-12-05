import 'package:flutter/material.dart';

import '../../core/auth/auth_controller.dart';
import 'auth_widgets.dart';

/// بوابة الدخول كضيف (قراءة فقط) التي يفتحها زر "الدخول كضيف".
///
/// تُعرض كصفحة كاملة داخل مسار `fullscreenDialog`، وتستدعي [onEntered] بعد
/// نجاح إنشاء جلسة الضيف، أو [onCancel] عند الرجوع دون إنشاء جلسة.
class GuestGate extends StatefulWidget {
  const GuestGate({
    super.key,
    required this.controller,
    required this.onEntered,
    required this.onCancel,
  });

  final AuthController controller;
  final VoidCallback onEntered;
  final VoidCallback onCancel;

  @override
  State<GuestGate> createState() => _GuestGateState();
}

class _GuestGateState extends State<GuestGate> {
  bool _submitting = false;

  Future<void> _enter() async {
    if (_submitting || widget.controller.busy) return;
    setState(() => _submitting = true);
    final ok = await widget.controller.continueAsGuest();
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      widget.onEntered();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final busy = _submitting || widget.controller.busy;
        final error = widget.controller.errorMessage;
        return AuthScaffold(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'إغلاق',
            onPressed: busy ? null : widget.onCancel,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthHeader(
                      icon: Icons.visibility_outlined,
                      badge: 'وضع الضيف',
                      title: 'دخول للاستعراض فقط',
                      subtitle:
                          'تتيح جلسة الضيف تصفح المشاريع والبيانات المعروضة دون '
                          'أي صلاحية للإنشاء أو التعديل أو الاعتماد.',
                    ),
                    const SizedBox(height: 8),
                    const AuthDetailRow(
                      label: 'المسموح',
                      value: 'تصفح المشاريع والطرق ومحاضر العمل المعروضة.',
                    ),
                    const AuthDetailRow(
                      label: 'غير المسموح',
                      value: 'رفع مستندات، إنشاء محضر، أو اعتماد أي إجراء.',
                    ),
                    const AuthDetailRow(
                      label: 'المدة',
                      value: 'تبدأ الجلسة تلقائيًا وتنتهي عند تسجيل الخروج.',
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      AuthBanner(message: error),
                    ],
                    const SizedBox(height: 20),
                    AuthPrimaryButton(
                      label: 'متابعة كضيف',
                      icon: Icons.login_rounded,
                      loading: busy,
                      onPressed: busy ? null : _enter,
                    ),
                    const SizedBox(height: 10),
                    AuthSecondaryButton(
                      label: 'رجوع',
                      icon: Icons.arrow_back_rounded,
                      onPressed: busy ? null : widget.onCancel,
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
