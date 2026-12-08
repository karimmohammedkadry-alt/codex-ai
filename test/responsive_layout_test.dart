import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/layout/responsive.dart';

void main() {
  group('CODEX responsive layout', () {
    test('breakpoints classify phone, tablet and desktop widths', () {
      expect(CodexBreakpoints.isCompact(390), isTrue);
      expect(CodexBreakpoints.isMedium(768), isTrue);
      expect(CodexBreakpoints.isExpanded(1280), isTrue);
    });

    for (final size in <Size>[
      const Size(320, 720),
      const Size(390, 844),
      const Size(768, 1024),
      const Size(1024, 768),
      const Size(1366, 768),
      const Size(1920, 1080),
    ]) {
      test('content stays within viewport width', () async {
        final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
        view.physicalSize = size;
        view.devicePixelRatio = 1;
        addTearDown(() {
          view.resetPhysicalSize();
          view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ResponsiveContent(
                maxWidth: 800,
                child: SizedBox.expand(
                  key: const Key('responsive-content'),
                  child: const ColoredBox(color: Colors.blue),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final rendered = tester.getSize(find.byKey(const Key('responsive-content')));
        expect(rendered.width, lessThanOrEqualTo(size.width));
        expect(rendered.width, lessThanOrEqualTo(800));
      });
    }
  });
}
