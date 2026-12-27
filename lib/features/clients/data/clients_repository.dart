import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/client.dart';

abstract interface class ClientsRepository {
  Future<List<Client>> getClients({bool includeArchived = false});
  Future<Client?> getClientById(String id);
  Future<int> getActiveClientCount();
  Future<void> saveClient(Client client);
  Future<void> archiveClient(String id);
  Future<void> restoreClient(String id);
}

/// Supabase-backed repository. RLS remains the source of truth for visibility and writes.
class SupabaseClientsRepository implements ClientsRepository {
  SupabaseClientsRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<Client>> getClients({bool includeArchived = false}) async {
    const pageSize = 1000;
    var offset = 0;
    final clients = <Client>[];
    while (true) {
      final query = _client.from('clients').select(
        'id,full_name,company_name,phone,email,address,status,notes,assigned_to_user_id,created_by_user_id,source,custom_fields,import_batch_id,last_contacted_at,next_follow_up_at,created_at,updated_at,is_archived',
      );
      final filteredQuery = includeArchived
          ? query
          : query.eq('is_archived', false);
      final rows = await filteredQuery
        .order('created_at', ascending: false)
        .order('id', ascending: true)
        .range(offset, offset + pageSize - 1);
      clients.addAll(rows.map(_clientFromRow));
      if (rows.length < pageSize) break;
      offset += pageSize;
    }
    return clients;
  }

  @override
  Future<Client?> getClientById(String id) async {
    final row = await _client.from('clients').select(
      'id,full_name,company_name,phone,email,address,status,notes,assigned_to_user_id,created_by_user_id,source,custom_fields,import_batch_id,last_contacted_at,next_follow_up_at,created_at,updated_at,is_archived',
    ).eq('id', id).maybeSingle();
    return row == null ? null : _clientFromRow(Map<String, dynamic>.from(row));
  }

  @override
  Future<int> getActiveClientCount() async {
    return await _client.from('clients')
        .count(CountOption.exact)
        .eq('is_archived', false);
  }

  @override
  Future<void> saveClient(Client client) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final values = <String, dynamic>{
      'full_name': client.name.trim(),
      'company_name': client.company.trim().isEmpty ? null : client.company.trim(),
      'phone': client.phone.trim().isEmpty ? null : client.phone.trim(),
      'email': client.email.trim().isEmpty ? null : client.email.trim(),
      'address': client.address.trim().isEmpty ? null : client.address.trim(),
      'status': client.status.databaseValue,
      'notes': client.notes.trim().isEmpty ? null : client.notes.trim(),
      'source': client.source,
      'custom_fields': client.customFields,
      'last_contacted_at': client.lastContactedAt,
      'next_follow_up_at': client.nextFollowUpAt,
    };
    // created_by_user_id is nullable for legacy/imported rows; use the
    // database-generated created_at marker to distinguish a new form record.
    if (client.createdAt == null) {
      final inserted = await _client.from('clients').insert({
        'id': client.id,
        ...values,
        'created_by_user_id': uid,
      }).select('id').maybeSingle();
      if (inserted == null) {
        throw StateError('لم يتم إنشاء العميل؛ تحقق من الصلاحيات وحاول مرة أخرى.');
      }
    } else {
      final updated = await _client.from('clients').update(values)
          .eq('id', client.id).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث العميل؛ ربما لم يعد موجودًا أو لا تملك الصلاحية.');
      }
    }
  }

  @override
  Future<void> archiveClient(String id) async {
    final updated = await _client.from('clients').update({
      'is_archived': true,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id).eq('is_archived', false).select('id').maybeSingle();
    if (updated == null) {
      throw StateError('لم يتم أرشفة العميل؛ ربما لم يعد موجودًا أو لا تملك الصلاحية.');
    }
  }

  @override
  Future<void> restoreClient(String id) async {
    final updated = await _client.from('clients').update({
      'is_archived': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id).eq('is_archived', true).select('id').maybeSingle();
    if (updated == null) {
      throw StateError('لم تتم استعادة العميل؛ ربما لم يعد موجودًا أو لا تملك الصلاحية.');
    }
  }
}

class DemoClientsRepository implements ClientsRepository {
  final List<Client> _clients = [];
  @override
  Future<List<Client>> getClients({bool includeArchived = false}) async =>
      List.unmodifiable(_clients.where((client) => includeArchived || !client.isArchived));
  @override
  Future<Client?> getClientById(String id) async {
    for (final client in _clients) {
      if (client.id == id) return client;
    }
    return null;
  }
  @override
  Future<int> getActiveClientCount() async =>
      _clients.where((client) => !client.isArchived).length;

  @override
  Future<void> saveClient(Client client) async {
    final index = _clients.indexWhere((c) => c.id == client.id);
    if (index < 0) { _clients.add(client); } else { _clients[index] = client; }
  }
  @override
  Future<void> archiveClient(String id) async => _setArchived(id, true);
  @override
  Future<void> restoreClient(String id) async => _setArchived(id, false);

  Future<void> _setArchived(String id, bool archived) async {
    final index = _clients.indexWhere((client) => client.id == id);
    if (index < 0) throw StateError('Client not found.');
    final client = _clients[index];
    _clients[index] = Client(
      id: client.id,
      name: client.name,
      company: client.company,
      phone: client.phone,
      email: client.email,
      status: client.status,
      notes: client.notes,
      assignedToUserId: client.assignedToUserId,
      createdByUserId: client.createdByUserId,
      source: client.source,
      address: client.address,
      customFields: client.customFields,
      importBatchId: client.importBatchId,
      lastContactedAt: client.lastContactedAt,
      nextFollowUpAt: client.nextFollowUpAt,
      createdAt: client.createdAt,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      isArchived: archived,
    );
  }
}

Client _clientFromRow(Map<String, dynamic> row) => Client(
  id: row['id'] as String,
  name: row['full_name'] as String? ?? '',
  company: row['company_name'] as String? ?? '',
  phone: row['phone'] as String? ?? '',
  email: row['email'] as String? ?? '',
  status: _statusFromDb(row['status'] as String?),
  notes: row['notes'] as String? ?? '',
  assignedToUserId: row['assigned_to_user_id'] as String?,
  createdByUserId: row['created_by_user_id'] as String?,
  source: row['source'] as String?,
  address: row['address'] as String? ?? '',
  customFields: row['custom_fields'] is Map
      ? Map<String, dynamic>.from(row['custom_fields'] as Map)
      : const {},
  importBatchId: row['import_batch_id'] as String?,
  lastContactedAt: row['last_contacted_at'] as String?,
  nextFollowUpAt: row['next_follow_up_at'] as String?,
  createdAt: row['created_at'] as String?,
  updatedAt: row['updated_at'] as String?,
  isArchived: row['is_archived'] as bool? ?? false,
);

ClientStatus _statusFromDb(String? value) => switch (value) {
  'contacted' => ClientStatus.contacted,
  'interested' => ClientStatus.interested,
  'not_interested' => ClientStatus.notInterested,
  'qualified' => ClientStatus.qualified,
  'converted' => ClientStatus.converted,
  'inactive' => ClientStatus.inactive,
  _ => ClientStatus.newLead,
};
