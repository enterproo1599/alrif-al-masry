import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/settings/app_settings.dart';
import 'branding_models.dart';

/// شاشة opening مع نص الاعتماد الثابت لا يمكن إزالته.
///
/// يحترم مدة الرسم المتحرك من [BrandingConfig] (0.5–5 ثوانٍ) أو يُوقفها
/// بالكامل، ويُستدعى [onFinished] exactly once بعد انتهاء المدة أو عند الضعط
/// على "تخطي" (إن كان متاحاً).
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    required this.branding,
    required this.onFinished,
    this.logoBuilder,
    super.key,
  });

  final BrandingConfig branding;
  final VoidCallback onFinished;
  final Widget Function(BuildContext)? logoBuilder;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  Timer? _timer;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.branding.splashAnimationEnabled
          ? clampSplashDuration(widget.branding.splashDuration)
          : Duration.zero,
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    _scale = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);

    final duration = widget.branding.splashAnimationEnabled
        ? clampSplashDuration(widget.branding.splashDuration)
        : Duration.zero;
    if (duration.inMilliseconds > 0 &&
        !MediaQuery.of(context).disableAnimations) {
      _controller.forward();
      _timer = Timer(duration, _complete);
    } else {
      // التصوير المتوقف: اكتمل فوراً.
      WidgetsBinding.instance.addPostFrameCallback((_) => _complete());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _complete() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveDuration =
        clampSplashDuration(widget.branding.splashDuration);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Opacity(
                  opacity: _fade.value,
                  child: Transform.scale(
                    scale: 1.0 + 0.1 * _scale.value,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.logoBuilder != null)
                          ...[
                            const SizedBox(height: 24),
                            widget.logoBuilder!(context),
                            const SizedBox(height: 24),
                          ],
                        // نص الاعتماد الثابت (لا يمكن حذفه أو تعديله).
                        Semantics(
                          label: kSplashCredit,
                          child: Text(
                            kSplashCredit,
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                          ),
                        ),
                        const SizedBox(height: 16),
                        // مؤشر مدة العرض (غير تفاعلي).
                        if (widget.branding.splashAnimationEnabled &&
                            effectiveDuration.inMilliseconds > 0)
                          Text(
                            '${(effectiveDuration.inMilliseconds / 1000).toStringAsFixed(1)} ث',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                          ),
                        const SizedBox(height: 24),
                        if (!MediaQuery.of(context).disableAnimations &&
                            widget.branding.splashAnimationEnabled)
                          TextButton(
                            onPressed: _timer == null ? null : _complete,
                            child: const Text('تخطي'),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// تذييل ثابت غير قابل للإزالة في شاشة "حول".
///
/// يستحضر [kFixedCreditFooter] حرفياً، مع عزل رقمي الهاتف لاتجاه الكتابة.
class CreditFooter extends StatelessWidget {
  const CreditFooter({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (compact
            ? theme.textTheme.bodySmall
            : theme.textTheme.bodyMedium)
        ?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          kFixedCreditFooter,
          style: style,
          textAlign: TextAlign.center,
          toolbarOptions: const ToolbarOptions(
            copy: true,
            selectAll: true,
          ),
        ),
      ),
    );
  }
}
