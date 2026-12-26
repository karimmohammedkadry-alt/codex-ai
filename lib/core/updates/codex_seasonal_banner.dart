import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'codex_update_service.dart';

class CodexSeasonalBanner extends ConsumerWidget {
  const CodexSeasonalBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(codexUpdateProvider).valueOrNull;
    final campaign = update?.campaign ?? parseCodexCampaign(null);
    final english = Localizations.localeOf(context).languageCode == 'en';
    final colors = _campaignColors(campaign);
    final title = switch (campaign) {
      CodexCampaign.newYear => english ? 'A fresh year. Bigger goals.' : 'سنة جديدة.. إنجازات أكبر',
      CodexCampaign.ramadan => english ? 'A month of focus and growth' : 'رمضان كريم.. شهر الخير والإنجاز',
      CodexCampaign.eid => english ? 'Wishing you a joyful Eid' : 'عيد سعيد.. وأيام مليانة فرحة',
      _ => english ? 'Your work, beautifully organized' : 'كل شغلك.. في مساحة واحدة',
    };
    final subtitle = switch (campaign) {
      CodexCampaign.newYear => english ? 'Start the year with a clearer view of your business.' : 'ابدأ السنة برؤية أوضح لشغلك وأهدافك.',
      CodexCampaign.ramadan => english ? 'Wishing you a peaceful and productive month.' : 'نتمنالك شهر هادي ومليان بركة ونجاح.',
      CodexCampaign.eid => english ? 'From the CODEX team, have a wonderful celebration.' : 'فريق CODEX بيتمنالك عيد سعيد ومميز.',
      _ => english ? 'A clearer workspace for every part of your business.' : 'نظّم أعمالك وتابع تفاصيل شركتك بسهولة.',
    };

    return Container(
      constraints: const BoxConstraints(minHeight: 154),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.accent.withOpacity(.18)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 470;
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _CampaignBackdropPainter(colors: colors, campaign: campaign),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 17 : 23,
                  vertical: compact ? 17 : 20,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: colors.accent.withOpacity(.10),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Text(
                              'C O D E X',
                              style: TextStyle(
                                color: colors.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                          const SizedBox(height: 11),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: colors.foreground,
                              fontWeight: FontWeight.w900,
                              height: 1.2,
                              fontSize: compact ? 17 : 21,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.foreground.withOpacity(.72),
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: compact ? 5 : 14),
                    Expanded(
                      flex: compact ? 4 : 5,
                      child: SizedBox(
                        height: compact ? 108 : 124,
                        child: CustomPaint(
                          painter: _CampaignArtworkPainter(colors: colors, campaign: campaign),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CampaignColors {
  const _CampaignColors(this.background, this.foreground, this.accent, this.secondary);
  final Color background;
  final Color foreground;
  final Color accent;
  final Color secondary;
}

_CampaignColors _campaignColors(CodexCampaign campaign) => switch (campaign) {
  CodexCampaign.newYear => const _CampaignColors(Color(0xFF101E3A), Color(0xFFF8FAFF), Color(0xFFE8B85B), Color(0xFF6AA9FF)),
  CodexCampaign.ramadan => const _CampaignColors(Color(0xFF142B3A), Color(0xFFFFF8E9), Color(0xFFE6C477), Color(0xFF7DC7C2)),
  CodexCampaign.eid => const _CampaignColors(Color(0xFFEAF4FF), Color(0xFF17345A), Color(0xFF2876C7), Color(0xFFE1B65C)),
  CodexCampaign.standard => const _CampaignColors(Color(0xFFF0F6FF), Color(0xFF17345A), Color(0xFF2876C7), Color(0xFF82B6F5)),
};

class _CampaignBackdropPainter extends CustomPainter {
  const _CampaignBackdropPainter({required this.colors, required this.campaign});
  final _CampaignColors colors;
  final CodexCampaign campaign;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = colors.accent.withOpacity(.045);
    canvas.drawCircle(Offset(size.width * .82, size.height * .5), size.height * .9, paint);
    paint.color = colors.secondary.withOpacity(.055);
    canvas.drawCircle(Offset(size.width * .12, size.height * 1.1), size.height * .65, paint);
    final line = Paint()
      ..color = colors.accent.withOpacity(.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(size.width * .88, size.height * .55), radius: 28 + i * 12),
        -math.pi * .72,
        math.pi * .45,
        false,
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CampaignBackdropPainter oldDelegate) =>
      oldDelegate.campaign != campaign || oldDelegate.colors != colors;
}

class _CampaignArtworkPainter extends CustomPainter {
  const _CampaignArtworkPainter({required this.colors, required this.campaign});
  final _CampaignColors colors;
  final CodexCampaign campaign;

  @override
  void paint(Canvas canvas, Size size) {
    switch (campaign) {
      case CodexCampaign.newYear:
        _fireworks(canvas, size);
        break;
      case CodexCampaign.ramadan:
        _ramadan(canvas, size);
        break;
      case CodexCampaign.eid:
        _eid(canvas, size);
        break;
      case CodexCampaign.standard:
        _workspace(canvas, size);
        break;
    }
  }

  void _fireworks(Canvas canvas, Size size) {
    _burst(canvas, Offset(size.width * .28, size.height * .32), 22, colors.accent);
    _burst(canvas, Offset(size.width * .75, size.height * .24), 16, colors.secondary);
    _burst(canvas, Offset(size.width * .68, size.height * .78), 11, colors.accent);
    final p = Paint()..color = colors.accent;
    for (var i = 0; i < 22; i++) {
      final x = (i * 37.0) % size.width;
      final y = (i * 23.0) % size.height;
      canvas.drawCircle(Offset(x, y), i.isEven ? 1.8 : 1.1, p);
    }
    final panel = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * .27, size.height * .48, size.width * .52, size.height * .34),
      const Radius.circular(10),
    );
    canvas.drawRRect(panel, Paint()..color = Colors.white.withOpacity(.10));
    canvas.drawRRect(panel, Paint()..color = colors.accent.withOpacity(.55)..style = PaintingStyle.stroke..strokeWidth = 1);
    canvas.drawLine(Offset(size.width * .36, size.height * .59), Offset(size.width * .68, size.height * .59), Paint()..color = colors.secondary..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.drawLine(Offset(size.width * .36, size.height * .69), Offset(size.width * .57, size.height * .69), Paint()..color = colors.accent..strokeWidth = 3..strokeCap = StrokeCap.round);
  }

  void _ramadan(Canvas canvas, Size size) {
    final moon = Offset(size.width * .48, size.height * .42);
    canvas.drawCircle(moon, size.height * .27, Paint()..color = colors.accent);
    canvas.drawCircle(moon.translate(size.height * .12, -size.height * .06), size.height * .25, Paint()..color = colors.background);
    _lantern(canvas, Offset(size.width * .16, size.height * .22), size.height * .72);
    _lantern(canvas, Offset(size.width * .78, size.height * .18), size.height * .58);
    final star = Paint()..color = colors.accent;
    for (final point in [
      Offset(size.width * .67, size.height * .15),
      Offset(size.width * .67, size.height * .56),
      Offset(size.width * .34, size.height * .82),
    ]) {
      canvas.drawCircle(point, 2.1, star);
    }
    final ground = Path()
      ..moveTo(size.width * .12, size.height * .91)
      ..quadraticBezierTo(size.width * .5, size.height * .78, size.width * .9, size.height * .91);
    canvas.drawPath(ground, Paint()..color = colors.secondary.withOpacity(.7)..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  void _eid(Canvas canvas, Size size) {
    final baseY = size.height * .86;
    final paint = Paint()..color = colors.accent.withOpacity(.8);
    canvas.drawRect(Rect.fromLTWH(size.width * .22, size.height * .52, size.width * .56, baseY - size.height * .52), paint);
    canvas.drawArc(Rect.fromLTWH(size.width * .33, size.height * .27, size.width * .34, size.height * .5), math.pi, math.pi, false, Paint()..color = colors.secondary);
    canvas.drawRect(Rect.fromLTWH(size.width * .45, size.height * .63, size.width * .1, size.height * .23), Paint()..color = colors.background.withOpacity(.9));
    canvas.drawRect(Rect.fromLTWH(size.width * .13, size.height * .66, size.width * .09, size.height * .2), Paint()..color = colors.secondary.withOpacity(.8));
    canvas.drawRect(Rect.fromLTWH(size.width * .78, size.height * .66, size.width * .09, size.height * .2), Paint()..color = colors.secondary.withOpacity(.8));
    canvas.drawLine(Offset(size.width * .5, size.height * .08), Offset(size.width * .5, size.height * .2), Paint()..color = colors.accent..strokeWidth = 2);
    canvas.drawCircle(Offset(size.width * .5, size.height * .07), 4, Paint()..color = colors.accent);
    _burst(canvas, Offset(size.width * .13, size.height * .24), 9, colors.secondary);
    _burst(canvas, Offset(size.width * .86, size.height * .22), 9, colors.secondary);
  }

  void _workspace(Canvas canvas, Size size) {
    final shadow = Paint()..color = colors.accent.withOpacity(.12);
    final cardPaint = Paint()..color = Colors.white;
    final border = Paint()..color = colors.accent.withOpacity(.5)..style = PaintingStyle.stroke..strokeWidth = 1;
    final cards = [
      Rect.fromLTWH(size.width * .12, size.height * .18, size.width * .53, size.height * .57),
      Rect.fromLTWH(size.width * .42, size.height * .34, size.width * .48, size.height * .5),
    ];
    for (var i = 0; i < cards.length; i++) {
      final rect = cards[i].shift(Offset(0, 3));
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(11)), shadow);
      canvas.drawRRect(RRect.fromRectAndRadius(cards[i], const Radius.circular(11)), cardPaint);
      canvas.drawRRect(RRect.fromRectAndRadius(cards[i], const Radius.circular(11)), border);
    }
    canvas.drawCircle(Offset(size.width * .25, size.height * .35), 8, Paint()..color = colors.secondary);
    canvas.drawLine(Offset(size.width * .38, size.height * .31), Offset(size.width * .56, size.height * .31), Paint()..color = colors.accent..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.drawLine(Offset(size.width * .2, size.height * .53), Offset(size.width * .54, size.height * .53), Paint()..color = colors.secondary.withOpacity(.7)..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.drawLine(Offset(size.width * .2, size.height * .64), Offset(size.width * .43, size.height * .64), Paint()..color = colors.accent.withOpacity(.55)..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.drawCircle(Offset(size.width * .75, size.height * .24), 8, Paint()..color = colors.secondary);
  }

  void _lantern(Canvas canvas, Offset center, double height) {
    final p = Paint()..color = colors.accent;
    final wire = Paint()..color = colors.accent.withOpacity(.8)..strokeWidth = 1.4;
    canvas.drawLine(Offset(center.dx, 0), Offset(center.dx, center.dy - height * .32), wire);
    final body = Rect.fromCenter(center: center, width: height * .22, height: height * .36);
    canvas.drawRRect(RRect.fromRectAndRadius(body, const Radius.circular(5)), p);
    canvas.drawRRect(RRect.fromRectAndRadius(body.deflate(4), const Radius.circular(3)), Paint()..color = colors.background);
    canvas.drawLine(Offset(center.dx, body.bottom), Offset(center.dx, body.bottom + height * .1), wire);
    canvas.drawCircle(Offset(center.dx, body.bottom + height * .12), 2, p);
  }

  void _burst(Canvas canvas, Offset center, double radius, Color color) {
    final p = Paint()..color = color..strokeWidth = 1.7..strokeCap = StrokeCap.round;
    for (var i = 0; i < 10; i++) {
      final angle = (math.pi * 2 * i) / 10;
      final start = center + Offset(math.cos(angle), math.sin(angle)) * (radius * .35);
      final end = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawLine(start, end, p);
    }
    canvas.drawCircle(center, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CampaignArtworkPainter oldDelegate) =>
      oldDelegate.campaign != campaign || oldDelegate.colors != colors;
}
