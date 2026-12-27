import 'package:flutter/material.dart';

/// Shared CODEX brand mark used by app navigation and startup surfaces.
class CodexBrandMark extends StatelessWidget {
  const CodexBrandMark({
    this.size = 42,
    this.showShadow = true,
    super.key,
  });

  final double size;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF168BFF), Color(0xFF1646C7)],
        ),
        borderRadius: BorderRadius.circular(size * .30),
        boxShadow: showShadow
            ? const [
                BoxShadow(
                  color: Color(0x331646C7),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ]
            : const [],
      ),
      alignment: Alignment.center,
      child: Text(
        'C',
        style: TextStyle(
          color: Colors.white,
          fontSize: size * .70,
          height: 1,
          fontWeight: FontWeight.w900,
          fontFamily: 'Arial',
          fontStyle: FontStyle.italic,
          letterSpacing: -size * .08,
        ),
      ),
    );
  }
}
