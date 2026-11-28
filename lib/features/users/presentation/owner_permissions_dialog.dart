import 'package:flutter/material.dart';
import '../../../core/security/access_policy.dart';
import '../data/user_management_repository.dart';

/// Owner-only editor for per-user permission overrides.
/// PostgreSQL RPC/RLS remains authoritative; this widget only presents the editor.
class OwnerPermissionsDialog extends StatefulWidget {
  const OwnerPermissionsDialog({
    required this.user,
    required this.repository,
    required this.isArabic,
    super.key,
  });

  final ManagedUser user;
  final UserManagementRepository repository;
  final bool isArabic;

  @override
  State<OwnerPermissionsDialog> createState() => _OwnerPermissionsDialogState();
}

class _OwnerPermissionsDialogState extends State<OwnerPermissionsDialog> {
  late Future<Map<String, bool>> _loading;
  final Map<CodexPermission, bool?> _draft = {};
  Map<String, bool> _initial = {};
  bool _saving = false;
  String? _error;

  bool get _ar => widget.isArabic;

  static const Map<String, List<CodexPermission>> _groups = {
    'workspace': [
      CodexPermission.viewHome,
      CodexPermission.viewClients,
      CodexPermission.viewAllClients,
      CodexPermission.updateAssignedClients,
      CodexPermission.manageClients,
      CodexPermission.deleteClients,
      CodexPermission.exportAllClients,
      CodexPermission.importClients,
      CodexPermission.assignClients,
    ],
    'customer': [
      CodexPermission.viewCrm,
      CodexPermission.manageCrm,
      CodexPermission.deleteCrmActivities,
    ],
    'operations': [
      CodexPermission.viewTasks,
      CodexPermission.manageTasks,
      CodexPermission.manageTeamTasks,
      CodexPermission.viewProjects,
      CodexPermission.manageProjects,
      CodexPermission.viewTeam,
    ],
    'finance': [
      CodexPermission.viewAssignedFinance,
      CodexPermission.createFinanceTransaction,
      CodexPermission.updateAssignedFinance,
      CodexPermission.archiveAssignedFinance,
      CodexPermission.manageFinanceAccounts,
      CodexPermission.manageFinanceCategories,
      CodexPermission.createFinanceInvoices,
      CodexPermission.updateAssignedFinanceInvoices,
      CodexPermission.issueFinanceInvoices,
      CodexPermission.cancelFinanceInvoices,
      CodexPermission.recordFinancePayments,
      CodexPermission.viewAssignedFinanceReports,
      CodexPermission.exportAssignedFinance,
    ],
    'administration': [
      CodexPermission.manageUsers,
      CodexPermission.viewReports,
      CodexPermission.viewAllReports,
      CodexPermission.viewSettings,
      CodexPermission.manageSettings,
      CodexPermission.viewNotifications,
      CodexPermission.viewAuditLogs,
      CodexPermission.announceTeam,
    ],
  };

  @override
  void initState() {
    super.initState();
    _loading = _load();
  }

  Future<Map<String, bool>> _load() async {
    final values = await widget.repository.getOverrides(widget.user.uid);
    _initial = Map<String, bool>.from(values);
    for (final permission in CodexPermission.values) {
      _draft[permission] = values[permissionKey(permission)];
    }
    return values;
  }

  bool get _hasChanges => CodexPermission.values.any(
        (permission) => _draft[permission] != _initial[permissionKey(permission)],
      );

  Future<void> _save() async {
    if (_saving || !_hasChanges) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      for (final permission in CodexPermission.values) {
        final key = permissionKey(permission);
        final before = _initial[key];
        final after = _draft[permission];
        if (before == after) continue;
        if (after == null) {
          await widget.repository.clearOverride(widget.user.uid, key);
        } else {
          await widget.repository.setOverride(widget.user.uid, key, after);
        }
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = _ar
              ? 'لم يتم حفظ كل التغييرات. راجع الاتصال وحاول مرة أخرى؛ قد تكون بعض الصلاحيات حُفظت بالفعل.'
              : 'Some changes could not be saved. Check the connection and retry; earlier changes may already have been saved.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_ar ? 'صلاحيات ${widget.user.fullName}' : 'Permissions for ${widget.user.fullName}'),
        content: SizedBox(
          width: (MediaQuery.sizeOf(context).width - 48).clamp(0.0, 620.0).toDouble(),
          height: (MediaQuery.sizeOf(context).height * .68).clamp(260.0, 620.0).toDouble(),
          child: FutureBuilder<Map<String, bool>>(
            future: _loading,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return SizedBox(
                  height: 180,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_ar ? 'تعذر تحميل الصلاحيات' : 'Could not load permissions'),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _loading = _load()),
                        icon: const Icon(Icons.refresh),
                        label: Text(_ar ? 'إعادة المحاولة' : 'Retry'),
                      ),
                    ]),
                  ),
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _ar
                        ? 'حدد صلاحيات هذا المستخدم. الافتراضي يتبع دوره (مدير أو عضو)، والسماح أو المنع يضيف استثناءً لهذا المستخدم فقط.'
                        : 'Set this user’s access. Default follows their role (Admin or Member); Allow or Deny creates a per-user override.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final entry in _groups.entries)
                          ExpansionTile(
                            initiallyExpanded: true,
                            tilePadding: EdgeInsets.zero,
                            title: Text(_groupLabel(entry.key), style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(_ar
                                ? '${entry.value.where((p) => _draft[p] != null).length} استثناءات مخصصة'
                                : '${entry.value.where((p) => _draft[p] != null).length} custom overrides'),
                            children: [
                              for (final permission in entry.value)
                                ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsetsDirectional.only(start: 8, end: 4),
                                  title: Text(_permissionLabel(permission)),
                                  subtitle: Text(_draft[permission] == null
                                      ? (_ar ? 'حسب الدور' : 'Role default')
                                      : _draft[permission]!
                                          ? (_ar ? 'مسموح لهذا المستخدم' : 'Allowed for this user')
                                          : (_ar ? 'ممنوع لهذا المستخدم' : 'Denied for this user')),
                                  trailing: DropdownButton<bool?>(
                                    value: _draft[permission],
                                    onChanged: _saving ? null : (value) => setState(() => _draft[permission] = value),
                                    items: [
                                      DropdownMenuItem<bool?>(value: null, child: Text(_ar ? 'افتراضي' : 'Default')),
                                      DropdownMenuItem<bool?>(value: true, child: Text(_ar ? 'سماح' : 'Allow')),
                                      DropdownMenuItem<bool?>(value: false, child: Text(_ar ? 'منع' : 'Deny')),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(false),
            child: Text(_ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton.icon(
            onPressed: _saving || !_hasChanges ? null : _save,
            icon: _saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? (_ar ? 'جارٍ الحفظ...' : 'Saving...') : (_ar ? 'حفظ التغييرات' : 'Save changes')),
          ),
        ],
      );

  String _groupLabel(String key) {
    const labels = {
      'workspace': ['مساحة العمل والعملاء', 'Workspace & clients'],
      'customer': ['إدارة علاقات العملاء', 'Customer relationships'],
      'operations': ['المهام والمشاريع والفريق', 'Tasks, projects & team'],
      'finance': ['الإدارة المالية', 'Finance'],
      'administration': ['التقارير وإدارة النظام', 'Reports & administration'],
    };
    final pair = labels[key]!;
    return pair[_ar ? 0 : 1];
  }

  String _permissionLabel(CodexPermission permission) {
    const labels = <CodexPermission, List<String>>{
      CodexPermission.viewHome: ['عرض لوحة التحكم', 'View dashboard'],
      CodexPermission.viewClients: ['عرض العملاء', 'View clients'],
      CodexPermission.viewAllClients: ['عرض كل العملاء', 'View all clients'],
      CodexPermission.updateAssignedClients: ['تعديل العملاء المعيّنين', 'Update assigned clients'],
      CodexPermission.manageClients: ['إدارة العملاء', 'Manage clients'],
      CodexPermission.deleteClients: ['حذف العملاء', 'Delete clients'],
      CodexPermission.exportAllClients: ['تصدير بيانات العملاء', 'Export all clients'],
      CodexPermission.importClients: ['استيراد العملاء', 'Import clients'],
      CodexPermission.assignClients: ['تعيين العملاء', 'Assign clients'],
      CodexPermission.viewCrm: ['عرض إدارة العلاقات', 'View CRM'],
      CodexPermission.manageCrm: ['إدارة أنشطة العملاء', 'Manage CRM activities'],
      CodexPermission.deleteCrmActivities: ['حذف أنشطة العملاء', 'Delete CRM activities'],
      CodexPermission.viewTasks: ['عرض المهام', 'View tasks'],
      CodexPermission.manageTasks: ['إدارة المهام', 'Manage tasks'],
      CodexPermission.manageTeamTasks: ['إدارة مهام الفريق', 'Manage team tasks'],
      CodexPermission.viewProjects: ['عرض المشاريع', 'View projects'],
      CodexPermission.manageProjects: ['إدارة المشاريع', 'Manage projects'],
      CodexPermission.viewTeam: ['عرض الفريق', 'View team'],
      CodexPermission.manageUsers: ['إدارة المستخدمين', 'Manage users'],
      CodexPermission.viewReports: ['عرض التقارير', 'View reports'],
      CodexPermission.viewAllReports: ['عرض كل التقارير', 'View all reports'],
      CodexPermission.viewSettings: ['عرض الإعدادات', 'View settings'],
      CodexPermission.manageSettings: ['إدارة الإعدادات', 'Manage settings'],
      CodexPermission.viewNotifications: ['عرض الإشعارات', 'View notifications'],
      CodexPermission.viewAuditLogs: ['عرض سجل المراجعة', 'View audit log'],
      CodexPermission.announceTeam: ['إرسال إعلانات للفريق', 'Send team announcements'],
      CodexPermission.viewAssignedFinance: ['عرض السجلات المالية المخصصة', 'View assigned financial records'],
      CodexPermission.createFinanceTransaction: ['إنشاء حركة مالية', 'Create financial transaction'],
      CodexPermission.updateAssignedFinance: ['تعديل الحركات المخصصة', 'Update assigned transactions'],
      CodexPermission.archiveAssignedFinance: ['أرشفة الحركات المخصصة', 'Archive assigned transactions'],
      CodexPermission.manageFinanceAccounts: ['إدارة الحسابات المالية', 'Manage finance accounts'],
      CodexPermission.manageFinanceCategories: ['إدارة التصنيفات المالية', 'Manage finance categories'],
      CodexPermission.createFinanceInvoices: ['إنشاء الفواتير', 'Create invoices'],
      CodexPermission.updateAssignedFinanceInvoices: ['تعديل الفواتير المخصصة', 'Update assigned invoices'],
      CodexPermission.issueFinanceInvoices: ['اعتماد وإصدار الفواتير', 'Issue invoices'],
      CodexPermission.cancelFinanceInvoices: ['إلغاء الفواتير غير المدفوعة', 'Cancel unpaid invoices'],
      CodexPermission.recordFinancePayments: ['تسجيل المدفوعات', 'Record payments'],
      CodexPermission.viewAssignedFinanceReports: ['عرض التقارير المالية المخصصة', 'View assigned finance reports'],
      CodexPermission.exportAssignedFinance: ['تصدير البيانات المالية المخصصة', 'Export assigned financial data'],
    };
    final pair = labels[permission]!;
    return pair[_ar ? 0 : 1];
  }
}
