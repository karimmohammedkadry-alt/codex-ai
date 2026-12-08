import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/client.dart';
import 'clients_repository.dart';

class SupabaseClientsRepository implements ClientsRepository {
  SupabaseClientsRepository(this._client);
  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw StateError('يجب تسجيل الدخول أولاً.');
    return id;
  }

  @override
  Future<List<Client>> getClients() async {
    final rows = await _client.from('clients').select().eq('is_archived', false).order('updated_at', ascending: false);
    return rows.map((row) => _fromRow(row)).toList(growable: false);
  }

  @override
  Future<void> saveClient(Client client) async {
    final existing = await _client.from('clients').select('id,created_by_user_id,assigned_to_user_id')
        .eq('id', client.id).maybeSingle();
    final values = <String, dynamic>{
      'full_name': client.name.trim(),
      'company_name': _nullable(client.company),
      'phone': _nullable(client.phone),
      'email': _nullable(client.email),
      'source': _nullable(client.source ?? ''),
      'status': client.status.databaseValue,
      'notes': _nullable(client.notes),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (existing == null) {
      values['id'] = client.id;
      values['created_by_user_id'] = _uid;
      values['assigned_to_user_id'] = client.assignedToUserId;
      await _client.from('clients').insert(values);
    } else {
      await _client.from('clients').update(values).eq('id', client.id);
    }
  }

  @override
  Future<void> deleteClient(String id) async {
    await _client.from('clients').update({'is_archived': true, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
  }

  Client _fromRow(Map<String, dynamic> row) => Client(
    id: row['id'] as String,
    name: row['full_name'] as String? ?? '',
    company: row['company_name'] as String? ?? '',
    phone: row['phone'] as String? ?? '',
    email: row['email'] as String? ?? '',
    source: row['source'] as String?,
    status: _status(row['status'] as String?),
    notes: row['notes'] as String? ?? '',
    assignedToUserId: row['assigned_to_user_id'] as String?,
    createdByUserId: row['created_by_user_id'] as String?,
  );

  ClientStatus _status(String? value) => switch (value) {
    'contacted' => ClientStatus.contacted,
    'interested' => ClientStatus.interested,
    'not_interested' => ClientStatus.notInterested,
    'qualified' => ClientStatus.qualified,
    'converted' => ClientStatus.converted,
    'inactive' => ClientStatus.inactive,
    _ => ClientStatus.newLead,
  };

  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();
}
