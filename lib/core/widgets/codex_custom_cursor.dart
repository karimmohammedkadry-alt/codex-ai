import 'package:flutter/material.dart';

class CodexCustomCursor extends StatefulWidget {
  const CodexCustomCursor({required this.child, super.key});
  final Widget child;

  @override
  State<CodexCustomCursor> createState() => _CodexCustomCursorState();
}

class _CodexCustomCursorState extends State<CodexCustomCursor> {
  final ValueNotifier<Offset?> _cursorPosition = ValueNotifier<Offset?>(null);

  @override
  void dispose() {
    _cursorPosition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 850) return widget.child;
    final colors = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return MouseRegion(
      opaque: false,
      cursor: SystemMouseCursors.none,
      onHover: (event) => _cursorPosition.value = event.localPosition,
      onExit: (_) => _cursorPosition.value = null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          ValueListenableBuilder<Offset?>(
            valueListenable: _cursorPosition,
            builder: (context, position, _) {
              if (position == null) return const SizedBox.shrink();
              return AnimatedPositioned(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 45),
                curve: Curves.easeOut,
                left: position.dx - 11,
                top: position.dy - 11,
                child: IgnorePointer(
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.primary, width: 1.5),
                      color: colors.primary.withOpacity(.10),
                      boxShadow: [
                        BoxShadow(
                          color: colors.primary.withOpacity(.22),
                          blurRadius: 12,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}