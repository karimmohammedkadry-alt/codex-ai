import 'package:flutter/material.dart';

/// Shared, lightweight CODEX brand atmosphere behind every authenticated page.
class CodexWorkspaceBackground extends StatelessWidget {
  const CodexWorkspaceBackground({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final dark = base.brightness == Brightness.dark;
    final themed = base.copyWith(scaffoldBackgroundColor: Colors.transparent);
    return Theme(
      data: themed,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: dark
                    ? const [Color(0xFF0B1424), Color(0xFF101D32), Color(0xFF0C1728)]
                    : const [Color(0xFFF8FAFF), Color(0xFFF0F5FD), Color(0xFFEAF2FC)],
              ),
            ),
          ),
          Positioned.fill(child: CustomPaint(painter: _CodexAtmospherePainter(dark: dark))),
          child,
        ],
      ),
    );
  }
}

class _CodexAtmospherePainter extends CustomPainter {
  const _CodexAtmospherePainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final blue = const Color(0xFF168BFF);
    final pale = dark ? Colors.white : const Color(0xFF8CB8E8);
    final line = Paint()
      ..color = (dark ? blue : pale).withOpacity(dark ? .055 : .10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final corner = Path()
      ..moveTo(size.width * .72, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * .28)
      ..quadraticBezierTo(size.width * .88, size.height * .18, size.width * .72, 0);
    canvas.drawPath(corner, line);

    final lower = Path()
      ..moveTo(0, size.height * .82)
      ..quadraticBezierTo(size.width * .18, size.height * .68, size.width * .36, size.height)
      ..lineTo(0, size.height);
    canvas.drawPath(lower, line);

    final dot = Paint()..color = (dark ? Colors.white : blue).withOpacity(dark ? .08 : .09);
    final startX = size.width * .72;
    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 8; col++) {
        canvas.drawCircle(Offset(startX + col * 13, 26 + row * 13), 1.7, dot);
      }
    }

    // A quiet city silhouette anchors the lower edge without competing with content.
    final skyline = Paint()
      ..color = (dark ? Colors.white : const Color(0xFF8BAFD9)).withOpacity(dark ? .035 : .075);
    final baseline = size.height * .94;
    final buildings = <Rect>[
      Rect.fromLTWH(size.width * .02, baseline - 38, 18, 38),
      Rect.fromLTWH(size.width * .05, baseline - 58, 23, 58),
      Rect.fromLTWH(size.width * .09, baseline - 31, 17, 31),
      Rect.fromLTWH(size.width * .13, baseline - 74, 25, 74),
      Rect.fromLTWH(size.width * .18, baseline - 45, 21, 45),
      Rect.fromLTWH(size.width * .22, baseline - 62, 18, 62),
      Rect.fromLTWH(size.width * .27, baseline - 34, 25, 34),
    ];
    for (final building in buildings) {
      canvas.drawRRect(RRect.fromRectAndRadius(building, const Radius.circular(2)), skyline);
    }
    final watermark = Paint()
      ..color = (dark ? blue : const Color(0xFF2E78C8)).withOpacity(dark ? .035 : .045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18;
    final mark = Path()
      ..moveTo(size.width * .76, size.height * .55)
      ..lineTo(size.width * .84, size.height * .55)
      ..lineTo(size.width * .88, size.height * .49)
      ..lineTo(size.width * .84, size.height * .43)
      ..lineTo(size.width * .76, size.height * .43)
      ..lineTo(size.width * .72, size.height * .49)
      ..lineTo(size.width * .72, size.height * .59)
      ..lineTo(size.width * .76, size.height * .64)
      ..lineTo(size.width * .84, size.height * .64);
    canvas.drawPath(mark, watermark);
  }

  @override
  bool shouldRepaint(covariant _CodexAtmospherePainter oldDelegate) => oldDelegate.dark != dark;
}
