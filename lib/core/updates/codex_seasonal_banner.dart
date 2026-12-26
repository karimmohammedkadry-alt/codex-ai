import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
                        child: SvgPicture.asset(
                          _campaignArtworkAsset(campaign),
                          fit: BoxFit.contain,
                          semanticsLabel: _campaignArtworkLabel(campaign, english),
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

String _campaignArtworkAsset(CodexCampaign campaign) => switch (campaign) {
  CodexCampaign.standard => 'assets/images/campaigns/standard.svg',
  CodexCampaign.newYear => 'assets/images/campaigns/new_year.svg',
  CodexCampaign.ramadan => 'assets/images/campaigns/ramadan.svg',
  CodexCampaign.eid => 'assets/images/campaigns/eid.svg',
};

String _campaignArtworkLabel(CodexCampaign campaign, bool english) => switch (campaign) {
  CodexCampaign.standard => english ? 'CODEX business workspace illustration' : 'رسم توضيحي لمساحة عمل CODEX',
  CodexCampaign.newYear => english ? 'New Year celebration illustration' : 'رسم احتفالي برأس السنة',
  CodexCampaign.ramadan => english ? 'Ramadan crescent and lantern illustration' : 'رسم هلال وفوانيس رمضان',
  CodexCampaign.eid => english ? 'Eid celebration illustration' : 'رسم احتفالي بالعيد',
};
