import 'package:flutter/material.dart';

class CodexCustomCursor extends StatefulWidget {
  const CodexCustomCursor({required this.child, super.key});
  final Widget child;

  @override
  State<CodexCustomCursor> createState() => _CodexCustomCursorState();
}

class _CodexCustomCursorState extends State<CodexCustomCursor> {
  Offset _position = Offset.zero;
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 850) return widget.child;
    final colors = Theme.of(context).colorScheme;
    return MouseRegion(
      opaque: false,
      cursor: SystemMouseCursors.none,
      onHover: (event) => setState(() {
        _position = event.localPosition;
        _visible = true;
      }),
      onExit: (_) => setState(() => _visible = false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_visible)
            AnimatedPositioned(
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 45),
              curve: Curves.easeOut,
              left: _position.dx - 11,
              top: _position.dy - 11,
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
            ),
        ],
      ),
    );
  }
}
