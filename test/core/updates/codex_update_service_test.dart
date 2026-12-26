import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/updates/codex_update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('compareCodexVersions', () {
    test('compares numeric version segments', () {
      expect(compareCodexVersions('2.1.0', '2.0.9'), greaterThan(0));
      expect(compareCodexVersions('2.0.9', '2.1.0'), lessThan(0));
    });

    test('treats omitted trailing zero segments as equal', () {
      expect(compareCodexVersions('2.0', '2.0.0'), 0);
    });

    test('ignores build metadata', () {
      expect(compareCodexVersions('2.0.0+8', '2.0.0+1'), 0);
    });

    test('strips a leading v from version tags before comparison', () {
      expect(compareCodexVersions('v2.1.0', '2.0.0'), greaterThan(0));
    });
  });

  group('parseCodexCampaign', () {
    test('recognizes the four explicit campaign names', () {
      expect(parseCodexCampaign('standard'), CodexCampaign.standard);
      expect(parseCodexCampaign('new_year'), CodexCampaign.newYear);
      expect(parseCodexCampaign('ramadan'), CodexCampaign.ramadan);
      expect(parseCodexCampaign('eid'), CodexCampaign.eid);
    });

    test('accepts hyphenated new year alias', () {
      expect(parseCodexCampaign('new-year'), CodexCampaign.newYear);
    });
  });

  test('all four seasonal illustrations are bundled as SVG assets', () async {
    const assets = [
      'assets/images/campaigns/standard.svg',
      'assets/images/campaigns/new_year.svg',
      'assets/images/campaigns/ramadan.svg',
      'assets/images/campaigns/eid.svg',
    ];
    for (final asset in assets) {
      final source = await rootBundle.loadString(asset);
      expect(source.trimLeft(), startsWith('<svg'));
    }
  });
}
