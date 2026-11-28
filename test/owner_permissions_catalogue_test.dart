import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/core/security/access_policy.dart';

void main() {
  group('Owner permission catalogue', () {
    test('every declared permission has a non-empty unique backend key', () {
      final keys = CodexPermission.values.map(permissionKey).toList();
      expect(keys, hasLength(CodexPermission.values.length));
      expect(keys.toSet(), hasLength(keys.length));
      expect(keys.every((key) => key.isNotEmpty && key.contains('.')), isTrue);
    });

    test('catalogue retains the key actions shown in the Owner editor', () {
      final keys = CodexPermission.values.map(permissionKey).toSet();
      expect(keys, containsAll([
        'clients.view',
        'clients.manage',
        'clients.delete',
        'crm.view',
        'crm.manage',
        'tasks.view',
        'tasks.manage',
        'projects.view',
        'users.manage',
        'reports.view',
        'settings.manage',
        'audit.view',
        'finance.view_assigned',
        'finance.transaction.create',
        'finance.transaction.update_assigned',
        'finance.transaction.archive_assigned',
        'finance.accounts.manage',
        'finance.categories.manage',
        'finance.invoices.create',
        'finance.invoices.update_assigned',
        'finance.invoices.assign',
        'finance.invoices.issue',
        'finance.invoices.cancel',
        'finance.payments.record',
        'finance.reports.view_assigned',
        'finance.export_assigned',
      ]));
    });

    test('Admin Finance defaults are scoped operations only', () {
      final policy = AccessPolicy(CodexRole.admin);
      expect(policy.allows(CodexPermission.viewAssignedFinance), isTrue);
      expect(policy.allows(CodexPermission.createFinanceTransaction), isTrue);
      expect(policy.allows(CodexPermission.updateAssignedFinance), isTrue);
      expect(policy.allows(CodexPermission.createFinanceInvoices), isTrue);
      expect(policy.allows(CodexPermission.recordFinancePayments), isTrue);
      expect(policy.allows(CodexPermission.manageFinanceAccounts), isFalse);
      expect(policy.allows(CodexPermission.manageFinanceCategories), isFalse);
      expect(policy.allows(CodexPermission.assignFinanceInvoices), isFalse);
      expect(policy.allows(CodexPermission.issueFinanceInvoices), isFalse);
      expect(policy.allows(CodexPermission.cancelFinanceInvoices), isFalse);
      expect(policy.allows(CodexPermission.archiveAssignedFinance), isFalse);
      expect(policy.allows(CodexPermission.exportAssignedFinance), isFalse);
    });

    test('Admin and Member cannot receive Owner-only invoice lifecycle actions', () {
      for (final role in [CodexRole.admin, CodexRole.member]) {
        final policy = AccessPolicy(role, overrides: {
          CodexPermission.assignFinanceInvoices: true,
          CodexPermission.issueFinanceInvoices: true,
          CodexPermission.cancelFinanceInvoices: true,
        });
        expect(policy.allows(CodexPermission.assignFinanceInvoices), isFalse);
        expect(policy.allows(CodexPermission.issueFinanceInvoices), isFalse);
        expect(policy.allows(CodexPermission.cancelFinanceInvoices), isFalse);
      }
    });

    test('Finance route requires Finance visibility permission', () {
      expect(AccessPolicy(CodexRole.admin).allowsLocation('/finance'), isTrue);
      expect(AccessPolicy(CodexRole.member).allowsLocation('/finance'), isFalse);
      expect(AccessPolicy(CodexRole.member, overrides: {
        CodexPermission.viewAssignedFinance: true,
      }).allowsLocation('/finance'), isTrue);
    });

    test('Member has no Finance permissions by default', () {
      final policy = AccessPolicy(CodexRole.member);
      for (final permission in [
        CodexPermission.viewAssignedFinance,
        CodexPermission.createFinanceTransaction,
        CodexPermission.updateAssignedFinance,
        CodexPermission.archiveAssignedFinance,
        CodexPermission.manageFinanceAccounts,
        CodexPermission.manageFinanceCategories,
        CodexPermission.createFinanceInvoices,
        CodexPermission.updateAssignedFinanceInvoices,
        CodexPermission.assignFinanceInvoices,
        CodexPermission.issueFinanceInvoices,
        CodexPermission.cancelFinanceInvoices,
        CodexPermission.recordFinancePayments,
        CodexPermission.viewAssignedFinanceReports,
        CodexPermission.exportAssignedFinance,
      ]) {
        expect(policy.allows(permission), isFalse, reason: permissionKey(permission));
      }
    });

    test('Owner remains unrestricted even when a deny override is supplied', () {
      final policy = AccessPolicy(
        CodexRole.owner,
        overrides: {
          CodexPermission.manageUsers: false,
          CodexPermission.deleteClients: false,
        },
      );
      for (final permission in CodexPermission.values) {
        expect(policy.allows(permission), isTrue, reason: permissionKey(permission));
      }
    });
  });
}
