import 'package:flutter/material.dart';

class AppLockPatternPad extends StatefulWidget {
  const AppLockPatternPad({
    required this.onComplete,
    this.enabled = true,
    super.key,
  });

  final ValueChanged<String> onComplete;
  final bool enabled;

  @override
  State<AppLockPatternPad> createState() => _AppLockPatternPadState();
}

class _AppLockPatternPadState extends State<AppLockPatternPad> {
  final List<int> _selected = [];

  int? _hitTest(Offset point, Size size) {
    final cellWidth = size.width / 3;
    final cellHeight = size.height / 3;
    var bestDistance = double.infinity;
    int? best;
    for (var index = 0; index < 9; index++) {
      final center = Offset(
        cellWidth * (index % 3 + .5),
        cellHeight * (index ~/ 3 + .5),
      );
      final distance = (center - point).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = index;
      }
    }
    return bestDistance <= (cellWidth < cellHeight ? cellWidth : cellHeight) * .38
        ? best
        : null;
  }

  void _addAt(Offset point, Size size) {
    final index = _hitTest(point, size);
    if (index == null || _selected.contains(index)) return;
    setState(() {
      if (_selected.isNotEmpty) {
        final previous = _selected.last;
        final rowDelta = index ~/ 3 - previous ~/ 3;
        final columnDelta = index % 3 - previous % 3;
        if (rowDelta.abs() == 2 && columnDelta.abs() == 2) {
          final middle = ((previous ~/ 3 + index ~/ 3) ~/ 2) * 3 +
              ((previous % 3 + index % 3) ~/ 2);
          if (!_selected.contains(middle)) _selected.add(middle);
        } else if (rowDelta.abs() == 2 && columnDelta == 0) {
          final middle = ((previous ~/ 3 + index ~/ 3) ~/ 2) * 3 +
              previous % 3;
          if (!_selected.contains(middle)) _selected.add(middle);
        } else if (columnDelta.abs() == 2 && rowDelta == 0) {
          final middle = (previous ~/ 3) * 3 +
              ((previous % 3 + index % 3) ~/ 2);
          if (!_selected.contains(middle)) _selected.add(middle);
        }
      }
      _selected.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: widget.enabled
                ? (details) {
                    setState(_selected.clear);
                    _addAt(details.localPosition, size);
                  }
                : null,
            onPanUpdate: widget.enabled
                ? (details) => _addAt(details.localPosition, size)
                : null,
            onPanEnd: widget.enabled
                ? (_) {
                    final result = _selected.length >= 4
                        ? _selected.join(',')
                        : '';
                    widget.onComplete(result);
                  }
                : null,
            child: CustomPaint(
              painter: _PatternPainter(
                selected: List<int>.unmodifiable(_selected),
                color: Theme.of(context).colorScheme.primary,
                muted: Theme.of(context).colorScheme.outlineVariant,
              ),
              child: const SizedBox.expand(),
            ),
          );
        },
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter({
    required this.selected,
    required this.color,
    required this.muted,
  });

  final List<int> selected;
  final Color color;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final cellWidth = size.width / 3;
    final cellHeight = size.height / 3;
    Offset center(int index) => Offset(
          cellWidth * (index % 3 + .5),
          cellHeight * (index ~/ 3 + .5),
        );

    final linePaint = Paint()
      ..color = color.withValues(alpha: .8)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    if (selected.length > 1) {
      final path = Path()..moveTo(center(selected.first).dx, center(selected.first).dy);
      for (final index in selected.skip(1)) {
        path.lineTo(center(index).dx, center(index).dy);
      }
      canvas.drawPath(path, linePaint);
    }

    for (var index = 0; index < 9; index++) {
      final isSelected = selected.contains(index);
      final point = center(index);
      canvas.drawCircle(
        point,
        isSelected ? 13 : 9,
        Paint()..color = isSelected ? color : muted,
      );
      if (isSelected) {
        canvas.drawCircle(
          point,
          5,
          Paint()..color = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
              ? Colors.white
              : Colors.black,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.color != color ||
      oldDelegate.muted != muted;
}
