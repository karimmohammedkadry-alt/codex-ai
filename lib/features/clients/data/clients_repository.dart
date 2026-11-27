import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/client.dart';

abstract interface class ClientsRepository {
  Future<List<Client>> getClients();
  Future<void> saveClient(Client client);
  Future<void> deleteClient(String id);
}

/// Production repository. All reads and writes are scoped by Supabase RLS.
class SupabaseClientsRepository implements ClientsRepository {
  SupabaseClientsRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<Client>> getClients() async {
    final rows = await _client
        .from('clients')
        .select('id,full_name,company_name,phone,email,status,notes,source,assigned_to_user_id,created_by_user_id')
        .eq('is_archived', false)
        .order('created_at', ascending: false);
    return rows.map((row) => _fromMap(row)).toList(growable: false);
  }

  @override
  Future<void> saveClient(Client client) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('يجب تسجيل الدخول قبل حفظ العميل.');

    final values = <String, dynamic>{
      'full_name': client.name.trim(),
      'company_name': _nullable(client.company),
      'phone': _nullable(client.phone),
      'email': _nullable(client.email),
      'status': client.status.databaseValue,
      'notes': _nullable(client.notes),
      'source': _nullable(client.source ?? ''),
    };

    if (client.createdByUserId == null) {
      await _client.from('clients').insert({
        'id': client.id,
        ...values,
        'created_by_user_id': uid,
        'assigned_to_user_id': client.assignedToUserId ?? uid,
      });
      return;
    }

    final updated = await _client
        .from('clients')
        .update(values)
        .eq('id', client.id)
        .select('id');
    if (updated.isEmpty) {
      throw StateError('لم يتم تحديث العميل. قد لا تملك صلاحية تعديله أو لم يعد متاحًا لك.');
    }
  }

  @override
  Future<void> deleteClient(String id) async {
    final deleted = await _client.from('clients').delete().eq('id', id).select('id');
    if (deleted.isEmpty) {
      throw StateError('لم يتم حذف العميل. تحقق من الصلاحيات أو من وجود السجل.');
    }
  }

  Client _fromMap(Map<String, dynamic> row) => Client(
        id: row['id'] as String,
        name: row['full_name'] as String? ?? '',
        company: row['company_name'] as String? ?? '',
        phone: row['phone'] as String? ?? '',
        email: row['email'] as String? ?? '',
        status: ClientStatus.values.firstWhere(
          (value) => value.databaseValue == row['status'],
          orElse: () => ClientStatus.newLead,
        ),
        notes: row['notes'] as String? ?? '',
        source: row['source'] as String?,
        assignedToUserId: row['assigned_to_user_id'] as String?,
        createdByUserId: row['created_by_user_id'] as String?,
      );

  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();
}
