import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

enum SupabaseConnectionStatus { checking, online, unavailable }

/// Checks reachability of the configured Supabase Auth endpoint.
///
/// This is deliberately a reachability signal, not a claim that the user is
/// authenticated or that every Supabase service (Database/Storage/Functions)
/// is healthy.
class SupabaseConnectionMonitor {
  SupabaseConnectionMonitor({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  Future<SupabaseConnectionStatus> check() async {
    if (!AppConfig.hasSupabaseConfig) {
      return SupabaseConnectionStatus.unavailable;
    }

    final uri = Uri.parse(
      '${AppConfig.supabaseUrl.replaceFirst(RegExp(r'/+$'), '')}/auth/v1/health',
    );

    try {
      final response = await _client.get(
        uri,
        headers: {'apikey': AppConfig.supabasePublishableKey},
      ).timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) {
        return SupabaseConnectionStatus.unavailable;
      }
      final payload = jsonDecode(response.body);
      if (payload is! Map<String, dynamic> || payload['name'] != 'GoTrue') {
        return SupabaseConnectionStatus.unavailable;
      }
      return SupabaseConnectionStatus.online;
    } catch (_) {
      return SupabaseConnectionStatus.unavailable;
    }
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
