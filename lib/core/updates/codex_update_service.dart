import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

enum CodexCampaign { standard, newYear, ramadan, eid }

CodexCampaign parseCodexCampaign(String? value) {
  final requested = value?.toLowerCase();
  switch (requested) {
    case 'new_year':
    case 'new-year':
      return CodexCampaign.newYear;
    case 'ramadan':
      return CodexCampaign.ramadan;
    case 'eid':
      return CodexCampaign.eid;
    case 'standard':
      return CodexCampaign.standard;
  }
  if (requested == null || requested == 'auto') {
    switch (AppConfig.campaignOverride.toLowerCase()) {
      case 'new_year':
      case 'new-year':
        return CodexCampaign.newYear;
      case 'ramadan':
        return CodexCampaign.ramadan;
      case 'eid':
        return CodexCampaign.eid;
      case 'standard':
        return CodexCampaign.standard;
    }
  }
  final now = DateTime.now();
  if ((now.month == 12 && now.day >= 25) || (now.month == 1 && now.day <= 7)) {
    return CodexCampaign.newYear;
  }
  return CodexCampaign.standard;
}

class CodexUpdateInfo {
  const CodexUpdateInfo({
    required this.version,
    required this.minimumVersion,
    required this.forceUpdate,
    required this.campaign,
    required this.titleArabic,
    required this.titleEnglish,
    required this.notesArabic,
    required this.notesEnglish,
    required this.downloadUrl,
  });

  final String version;
  final String minimumVersion;
  final bool forceUpdate;
  final CodexCampaign campaign;
  final String titleArabic;
  final String titleEnglish;
  final List<String> notesArabic;
  final List<String> notesEnglish;
  final String? downloadUrl;

  bool get updateAvailable =>
      forceUpdate ||
      compareCodexVersions(version, AppConfig.appVersion) > 0 ||
      (minimumVersion.isNotEmpty &&
          compareCodexVersions(AppConfig.appVersion, minimumVersion) < 0);
  bool get isMandatory =>
      downloadUrl != null &&
      downloadUrl!.startsWith('https://') &&
      (forceUpdate ||
          (minimumVersion.isNotEmpty &&
              compareCodexVersions(AppConfig.appVersion, minimumVersion) < 0));
}

final codexUpdateProvider = FutureProvider<CodexUpdateInfo?>((ref) async {
  final manifestUrl = AppConfig.updateManifestUrl.trim();
  if (manifestUrl.isEmpty) return null;

  try {
    final uri = Uri.parse(manifestUrl);
    if (uri.scheme != 'https') return null;
    final response = await http.get(uri, headers: const {
      'Accept': 'application/json',
      'Cache-Control': 'no-cache',
    }).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) return null;
    final platforms = decoded['platforms'];
    final platformMap = platforms is Map<String, dynamic>
        ? platforms[updatePlatformKey]
        : null;
    final platformInfo = platformMap is Map<String, dynamic>
        ? platformMap
        : const <String, dynamic>{};

    List<String> notes(String key) {
      final value = decoded[key];
      return value is List
          ? value.whereType<String>().take(5).toList(growable: false)
          : const <String>[];
    }

    final version = decoded['version'] is String
        ? decoded['version'] as String
        : '';
    if (version.isEmpty) return null;

    return CodexUpdateInfo(
      version: version,
      minimumVersion: decoded['minimum_supported_version'] is String
          ? decoded['minimum_supported_version'] as String
          : '',
      forceUpdate: decoded['force_update'] == true,
      campaign: parseCodexCampaign(decoded['campaign'] as String?),
      titleArabic: decoded['title_ar'] as String? ?? 'تحديث جديد متاح',
      titleEnglish: decoded['title_en'] as String? ?? 'A new update is available',
      notesArabic: notes('release_notes_ar'),
      notesEnglish: notes('release_notes_en'),
      downloadUrl: platformInfo['url'] as String?,
    );
  } catch (_) {
    // An unavailable update service must never block access to the workspace.
    return null;
  }
});

String get updatePlatformKey {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    TargetPlatform.windows => 'windows',
    TargetPlatform.macOS => 'macos',
    TargetPlatform.linux => 'linux',
    TargetPlatform.fuchsia => 'android',
  };
}

/// Compares numeric dotted versions while ignoring build metadata.
int compareCodexVersions(String left, String right) {
  List<int> parts(String value) {
    final normalized = value.split('+').first.split('-').first;
    return normalized
        .split('.')
        .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }

  final a = parts(left);
  final b = parts(right);
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av != bv) return av.compareTo(bv);
  }
  return 0;
}
