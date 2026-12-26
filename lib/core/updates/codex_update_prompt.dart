import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import 'codex_update_service.dart';

class CodexUpdatePrompt extends ConsumerStatefulWidget {
  const CodexUpdatePrompt({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<CodexUpdatePrompt> createState() => _CodexUpdatePromptState();
}

class _CodexUpdatePromptState extends ConsumerState<CodexUpdatePrompt> {
  static const _storage = FlutterSecureStorage();
  static const _deferredKey = 'codex.deferred_update_version';
  bool _dialogVisible = false;

  @override
  Widget build(BuildContext context) {
    ref.listen(codexUpdateProvider, (previous, next) {
      next.whenData((info) {
        if (info == null || !info.updateAvailable || _dialogVisible) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showUpdateDialog(info);
        });
      });
    });
    ref.watch(codexUpdateProvider);
    return widget.child;
  }

  Future<void> _showUpdateDialog(CodexUpdateInfo info) async {
    if (_dialogVisible || !mounted) return;
    _dialogVisible = true;
    String? deferredVersion;
    try {
      deferredVersion = await _storage.read(key: _deferredKey);
    } catch (_) {}
    if (!mounted) {
      _dialogVisible = false;
      return;
    }
    if (!info.isMandatory && deferredVersion == info.version) {
      _dialogVisible = false;
      return;
    }

    final english = Localizations.localeOf(context).languageCode == 'en';
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: !info.isMandatory,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final notes = english ? info.notesEnglish : info.notesArabic;
        final title = english ? info.titleEnglish : info.titleArabic;
        return PopScope(
          canPop: !info.isMandatory,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            icon: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(.09),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(Icons.system_update_alt_rounded,
                  size: 30, color: theme.colorScheme.primary),
            ),
            title: Text(title, textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w900)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    english
                        ? 'CODEX version ' + info.version + ' is ready.'
                        : 'في إصدار جديد من CODEX متاح للتحديث.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'v' + info.version,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(english ? 'What’s new' : 'أهم التحديثات',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final note in notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle_outline_rounded,
                                size: 17, color: theme.colorScheme.primary),
                            const SizedBox(width: 8),
                            Expanded(child: Text(note)),
                          ],
                        ),
                      ),
                  ],
                  if (info.isMandatory) ...[
                    const SizedBox(height: 12),
                    Text(
                      english
                          ? 'This version is required to continue using CODEX.'
                          : 'التحديث ده مطلوب عشان تقدر تكمل استخدام CODEX.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              if (!info.isMandatory)
                TextButton(
                  onPressed: () async {
                    try {
                      await _storage.write(key: _deferredKey, value: info.version);
                    } catch (_) {}
                    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  },
                  child: Text(english ? 'Later' : 'لاحقاً'),
                ),
              FilledButton.icon(
                onPressed: info.downloadUrl == null || info.downloadUrl!.isEmpty
                    ? null
                    : () async {
                        final uri = Uri.tryParse(info.downloadUrl!);
                        if (uri == null || uri.scheme != 'https') return;
                        final opened = await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                        if (opened && dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      },
                icon: const Icon(Icons.download_rounded),
                label: Text(english ? 'Update now' : 'تحديث الآن'),
              ),
            ],
          ),
        );
      },
    );
    _dialogVisible = false;
  }
}
