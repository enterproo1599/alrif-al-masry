import 'package:flutter/material.dart';

/// Arabic warning banner shared by the WIR form and segment editor.
///
/// Used for non-blocking advisories such as an overlap with approved work or a
/// missing previous-layer approval. Errors keep using `ErrorState`.
class WirWarningBanner extends StatelessWidget {
  const WirWarningBanner({
    super.key,
    required this.title,
    required this.messages,
  });

  final String title;
  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.tertiary;
    return Card(
      margin: EdgeInsets.zero,
      color: color.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final message in messages)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        message,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
