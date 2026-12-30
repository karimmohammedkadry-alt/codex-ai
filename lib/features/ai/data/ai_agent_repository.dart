import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

class AiAgentException implements Exception {
  const AiAgentException(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Client for the authenticated CODEX Operations Agent runtime.
///
/// All authorization and data scoping are enforced again by the Edge Function;
/// this class intentionally contains no direct business-table reads or writes.
class AiAgentRepository {
  AiAgentRepository(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> loadOperationsAgent() async {
    final row = await _client
        .from('codex_ai_agents')
        .select('id,name,agent_key,enabled,department_key,memory_enabled')
        .eq('agent_key', 'codex_operations_assistant')
        .eq('enabled', true)
        .maybeSingle();

    if (row == null) {
      throw const AiAgentException('مساعد العمليات غير متاح حاليًا.');
    }
    return Map<String, dynamic>.from(row);
  }


  /// Loads only runs visible under the caller's RLS policies:
  /// own runs for employees, and the wider review scope for AI managers.
  Future<List<Map<String, dynamic>>> loadRecentRuns({int limit = 25}) async {
    final rows = await _client
        .from('codex_ai_agent_runs')
        .select(
          'id,status,input_summary,output_summary,error_message,created_at,'
          'finished_at,approval_required,requested_by_uid,tool_trace',
        )
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> plan({
    required String agentId,
    required String prompt,
  }) {
    return _invoke({
      'action': 'plan',
      'agent_id': agentId,
      'prompt': prompt,
    });
  }

  Future<Map<String, dynamic>> review({
    required String runId,
    required String decision,
    String? comment,
  }) {
    return _invoke({
      'action': 'review',
      'run_id': runId,
      'decision': decision,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
    });
  }

  Future<Map<String, dynamic>> execute(String runId) {
    return _invoke({'action': 'execute', 'run_id': runId});
  }

  Future<Map<String, dynamic>> cancel(String runId) {
    return _invoke({'action': 'cancel', 'run_id': runId});
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(
        'codex-ai-agent-runtime',
        body: body,
      );

      final raw = response.data;
      final Map<String, dynamic> data;
      if (raw is Map) {
        data = Map<String, dynamic>.from(raw);
      } else if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) {
          throw const AiAgentException('استجابة المساعد غير مفهومة.');
        }
        data = Map<String, dynamic>.from(decoded);
      } else {
        data = <String, dynamic>{};
      }

      if (response.status < 200 || response.status >= 300) {
        throw AiAgentException(
          data['error']?.toString() ?? 'تعذر تنفيذ طلب المساعد.',
          code: data['code']?.toString(),
        );
      }
      return data;
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map) {
        throw AiAgentException(
          details['error']?.toString() ?? 'تعذر تنفيذ طلب المساعد.',
          code: details['code']?.toString(),
        );
      }
      throw AiAgentException('تعذر تنفيذ طلب المساعد (${error.status}).');
    }
  }
}
}
