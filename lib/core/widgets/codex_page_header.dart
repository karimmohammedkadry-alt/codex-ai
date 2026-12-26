import 'package:flutter/material.dart';
import '../theme/codex_theme.dart';

/// Shared CODEX page heading used to keep module screens visually consistent.
class CodexPageHeader extends StatelessWidget {
  const CodexPageHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 380;
        final iconSize = compact ? 42.0 : 50.0;
        return Container(
          padding: EdgeInsets.all(
            compact ? CodexColors.spacingMd : CodexColors.spacingLg,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(CodexColors.radiusLg),
            border: Border.all(color: theme.dividerColor.withOpacity(.8)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? .10 : .025),
                blurRadius: 20,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: iconSize,
                height: iconSize,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [primary.withOpacity(.16), primary.withOpacity(.055)],
                  ),
                  borderRadius: BorderRadius.circular(CodexColors.radiusMd),
                  border: Border.all(color: primary.withOpacity(.13)),
                ),
                child: Icon(icon, color: primary, size: compact ? 21 : 25),
              ),
              SizedBox(width: compact ? 10 : CodexColors.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: compact ? 16 : null,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.2,
                      ),
                    ),
                    const SizedBox(height: CodexColors.spacingXs),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.55,
                      ),
                      maxLines: compact ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 3,
                height: 42,
                decoration: BoxDecoration(
                  color: primary.withOpacity(.7),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
