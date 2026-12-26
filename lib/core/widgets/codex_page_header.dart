import 'package:flutter/material.dart';
import '../theme/codex_theme.dart';

/// Shared responsive page heading for CODEX modules.
class CodexPageHeader extends StatelessWidget {
  const CodexPageHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.eyebrow,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    final dark = theme.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final identity = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: compact ? 42 : 50,
              height: compact ? 42 : 50,
              decoration: BoxDecoration(
                color: color.withOpacity(.09),
                borderRadius: BorderRadius.circular(CodexColors.radiusMd),
                border: Border.all(color: color.withOpacity(.13)),
              ),
              child: Icon(icon, color: color, size: compact ? 21 : 25),
            ),
            const SizedBox(width: CodexColors.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null && eyebrow!.trim().isNotEmpty) ...[
                    Text(
                      eyebrow!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .25,
                      ),
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: compact ? 17 : null,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: compact ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        return Container(
          padding: EdgeInsets.all(compact ? 13 : CodexColors.spacingLg),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(CodexColors.radiusLg),
            border: Border.all(color: theme.dividerColor.withOpacity(.82)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(dark ? .10 : .025),
                blurRadius: 18,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    if (action != null) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: action!,
                      ),
                    ],
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: identity),
                    if (action != null) ...[
                      const SizedBox(width: 16),
                      action!,
                    ],
                  ],
                ),
        );
      },
    );
  }
}
