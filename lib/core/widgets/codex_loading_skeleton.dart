import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lightweight, dependency-free skeleton shown while CODEX prepares page data.
class CodexLoadingSkeleton extends StatefulWidget {
  const CodexLoadingSkeleton({
    this.title = 'جارٍ تحميل مساحة العمل',
    this.subtitle = 'بنجهّز البيانات والعناصر الخاصة بحسابك…',
    this.showBrand = true,
    this.onRetry,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool showBrand;
  final VoidCallback? onRetry;

  @override
  State<CodexLoadingSkeleton> createState() => _CodexLoadingSkeletonState();
}

class _CodexLoadingSkeletonState extends State<CodexLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
    lowerBound: .34,
    upperBound: .82,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _pulse.stop();
      _pulse.value = .58;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final base = dark ? const Color(0xFF20344D) : const Color(0xFFE4EAF2);
    final foreground = theme.colorScheme.onSurface;
    return Semantics(
      label: widget.title,
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final opacity = _pulse.value;
          Widget block({double? width, required double height, double radius = 10}) =>
              Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: base.withOpacity(opacity),
                  borderRadius: BorderRadius.circular(radius),
                ),
              );

          return LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxWidth < 640;
            final horizontalPadding = compact ? 18.0 : 28.0;
            final availableWidth = math.min(
              math.max(0.0, constraints.maxWidth - horizontalPadding * 2),
              1180.0,
            );
            final cardCount = availableWidth >= 900 ? 4 : availableWidth >= 420 ? 2 : 1;
            final cardWidth = (availableWidth - 14 * (cardCount - 1)) / cardCount;
            return SingleChildScrollView(
              padding: EdgeInsets.all(horizontalPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.showBrand) ...[
                        Row(children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withOpacity(.14),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'C',
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontSize: 29,
                                height: 1,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.title,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                      color: foreground, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 4),
                              Text(widget.subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant)),
                            ],
                          )),
                        ]),
                        const SizedBox(height: 28),
                      ],
                      if (!widget.showBrand) ...[
                        Text(
                          widget.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 22),
                      ],
                      Row(children: [
                        Expanded(child: block(height: 26, width: 210, radius: 7)),
                        const Spacer(),
                        if (!compact) block(width: 118, height: 38, radius: 12),
                      ]),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: List.generate(cardCount, (index) => SizedBox(
                          width: cardWidth,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: theme.dividerColor.withOpacity(.55)),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              block(width: 76, height: 11),
                              const SizedBox(height: 14),
                              block(width: 112, height: 25, radius: 7),
                              const SizedBox(height: 10),
                              block(width: 90, height: 9, radius: 6),
                            ]),
                          ),
                        )),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: theme.dividerColor.withOpacity(.55)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          block(width: 170, height: 17, radius: 7),
                          const SizedBox(height: 22),
                          block(height: compact ? 118 : 180, radius: 12),
                        ]),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: theme.dividerColor.withOpacity(.55)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          block(width: 145, height: 17, radius: 7),
                          const SizedBox(height: 18),
                          for (var i = 0; i < 4; i++) ...[
                            Row(children: [
                              block(width: 38, height: 38, radius: 12),
                              const SizedBox(width: 12),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                block(width: compact ? 105 : 190, height: 12, radius: 6),
                                const SizedBox(height: 8),
                                block(width: compact ? 150 : 260, height: 9, radius: 6),
                              ])),
                              if (!compact) block(width: 72, height: 27, radius: 9),
                            ]),
                            if (i != 3) Padding(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              child: Divider(height: 1, color: theme.dividerColor),
                            ),
                          ],
                        ]),
                      ),
                    if (widget.onRetry != null) ...[
                      const SizedBox(height: 20),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: widget.onRetry,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(isArabic ? 'إعادة المحاولة' : 'Try again'),
                        ),
                      ),
                    ],
                    ],
                  ),
                ),
              ),
            );
          });
        },
      ),
    );
  }
}
