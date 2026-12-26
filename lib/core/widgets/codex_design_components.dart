import 'package:flutter/material.dart';

import '../theme/codex_theme.dart';

/// Reusable page heading used across CODEX web and mobile workspaces.
class CodexPageHeading extends StatelessWidget {
  const CodexPageHeading({
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.headlineSmall),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(subtitle!, style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        if (compact) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 12),
                    ],
                    heading,
                  ],
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 12),
              ],
              heading,
              if (actions.isNotEmpty) ...[
                const SizedBox(width: 12),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Premium metric tile with a tinted icon well and optional trend indicator.
class CodexMetricCard extends StatelessWidget {
  const CodexMetricCard({
    required this.label,
    required this.value,
    required this.icon,
    this.caption,
    this.trend,
    this.accent = CodexColors.primary,
    this.onTap,
    super.key,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? caption;
  final String? trend;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final positiveBackground = isDark ? const Color(0xFF12372F) : CodexColors.successSoft;
    final positiveForeground = isDark ? const Color(0xFF6EE7B7) : CodexColors.success;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(CodexColors.radiusLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CodexColors.radiusLg),
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CodexColors.radiusLg),
            border: Border.all(color: theme.dividerColor),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withOpacity(.20) : const Color(0x080D2740),
                blurRadius: 22,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(.11),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: accent, size: 21),
                  ),
                  const Spacer(),
                  if (trend != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: positiveBackground,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        trend!,
                        style: TextStyle(color: positiveForeground, fontSize: 10, fontWeight: FontWeight.w900),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
              if (caption != null) ...[
                const SizedBox(height: 8),
                Text(caption!, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Consistent section surface for charts, tables, activity and detail panels.
class CodexPanel extends StatelessWidget {
  const CodexPanel({
    required this.child,
    this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(20),
    this.margin = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(CodexColors.radiusLg),
        border: Border.all(color: theme.dividerColor),
        boxShadow: [
          BoxShadow(
            color: theme.brightness == Brightness.dark
                ? Colors.black.withOpacity(.18)
                : const Color(0x070D2740),
            blurRadius: theme.brightness == Brightness.dark ? 16 : 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || subtitle != null || trailing != null) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 520;
                final heading = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        maxLines: compact ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        maxLines: compact ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                );

                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      heading,
                      if (trailing != null) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: trailing!,
                        ),
                      ],
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: heading),
                    if (trailing != null) ...[
                      const SizedBox(width: 12),
                      Flexible(child: trailing!),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
          ],
          child,
        ],
      ),
    );
  }
}

/// Compact semantic status label for invoices, projects, leads and tasks.
class CodexStatusPill extends StatelessWidget {
  const CodexStatusPill({
    required this.label,
    this.tone = CodexStatusTone.neutral,
    super.key,
  });

  final String label;
  final CodexStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (background, foreground) = switch (tone) {
      CodexStatusTone.success => isDark
          ? (const Color(0xFF12372F), const Color(0xFF6EE7B7))
          : (CodexColors.successSoft, CodexColors.success),
      CodexStatusTone.warning => isDark
          ? (const Color(0xFF3D2D14), const Color(0xFFFBBF64))
          : (CodexColors.warningSoft, CodexColors.warning),
      CodexStatusTone.danger => isDark
          ? (const Color(0xFF421F27), const Color(0xFFFF929C))
          : (CodexColors.dangerSoft, CodexColors.danger),
      CodexStatusTone.info => isDark
          ? (const Color(0xFF15334D), const Color(0xFF8BD3FF))
          : (CodexColors.infoSoft, CodexColors.primaryDark),
      CodexStatusTone.neutral => isDark
          ? (const Color(0xFF26364D), const Color(0xFFB7C6D9))
          : (CodexColors.surfaceSoft, CodexColors.secondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(30)),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: foreground, fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }
}

enum CodexStatusTone { neutral, info, success, warning, danger }

/// Search field style shared by directory, CRM, invoices and task lists.
class CodexSearchField extends StatelessWidget {
  const CodexSearchField({
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.width,
    super.key,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hintText,
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }
}
