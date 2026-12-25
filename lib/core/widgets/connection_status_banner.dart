import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/core_providers.dart';
import '../services/supabase_connection_monitor.dart';

class ConnectionStatusBanner extends ConsumerWidget {
  const ConnectionStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(supabaseConnectionStatusProvider);
    final status = state.valueOrNull;
    if (status == null || status == SupabaseConnectionStatus.online ||
        status == SupabaseConnectionStatus.checking) {
      return const SizedBox.shrink();
    }

    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 9, 12, 9),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded,
                size: 19, color: theme.colorScheme.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isArabic
                    ? 'الاتصال بخدمة CODEX غير متاح؛ بعض عمليات الحفظ والمزامنة ممكن تفشل.'
                    : 'CODEX service is unreachable; some save and sync actions may fail.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => ref.invalidate(supabaseConnectionStatusProvider),
              child: Text(isArabic ? 'إعادة المحاولة' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
