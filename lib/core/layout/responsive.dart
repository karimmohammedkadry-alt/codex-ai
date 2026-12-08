import 'package:flutter/widgets.dart';

/// Shared breakpoints for phone, tablet and desktop layouts.
class CodexBreakpoints {
  CodexBreakpoints._();

  static const double compact = 600;
  static const double medium = 900;
  static const double expanded = 1200;
  static const double contentMaxWidth = 1480;

  static bool isCompact(double width) => width < compact;
  static bool isMedium(double width) => width >= compact && width < medium;
  static bool isExpanded(double width) => width >= medium;
}

/// Centers page content on large displays without changing phone/tablet sizing.
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent({required this.child, this.maxWidth = CodexBreakpoints.contentMaxWidth, super.key});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(
          width: constraints.maxWidth.isFinite && constraints.maxWidth < maxWidth
              ? constraints.maxWidth
              : maxWidth,
          child: child,
        ),
      ),
    ),
  );
}
