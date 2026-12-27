import 'package:flutter/material.dart';

/// Quiet, low-contrast canvas shared by authenticated CODEX pages.
class CodexWorkspaceBackground extends StatelessWidget {
  const CodexWorkspaceBackground({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final dark = base.brightness == Brightness.dark;
    // Keep the workspace canvas aligned with the shared theme tokens.
    // A near-black override here made dark mode harsher than the approved
    // charcoal / blue-gray palette used by cards, navigation and dialogs.
    final background = dark
        ? base.colorScheme.surfaceContainerLowest
        : const Color(0xFFF7F9FC);
    return Theme(
      data: base.copyWith(scaffoldBackgroundColor: Colors.transparent),
      child: ColoredBox(
        color: background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PositionedDirectional(
              top: -110,
              end: -90,
              child: IgnorePointer(
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (dark ? const Color(0xFF2563EB) : const Color(0xFFDBEAFE))
                        .withOpacity(dark ? .055 : .28),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              bottom: -170,
              start: -130,
              child: IgnorePointer(
                child: Container(
                  width: 360,
                  height: 360,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (dark ? const Color(0xFF0EA5E9) : const Color(0xFFEFF6FF))
                        .withOpacity(dark ? .035 : .72),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}
