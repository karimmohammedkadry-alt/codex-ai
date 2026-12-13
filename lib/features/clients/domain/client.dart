enum ClientStatus { newLead, contacted, interested, notInterested, qualified, converted, inactive }

class Client {
  const Client({
    required this.id,
    required this.name,
    required this.company,
    required this.phone,
    required this.email,
    required this.status,
    required this.notes,
    this.assignedToUserId,
    this.createdByUserId,
    this.source,
    this.address = '',
    this.customFields = const {},
    this.importBatchId,
    this.lastContactedAt,
    this.nextFollowUpAt,
    this.createdAt,
    this.updatedAt,
    this.isArchived = false,
  });

  final String id;
  final String name;
  final String company;
  final String phone;
  final String email;
  final ClientStatus status;
  final String notes;
  final String? assignedToUserId;
  final String? createdByUserId;
  final String? source;
  final String address;
  final Map<String, dynamic> customFields;
  final String? importBatchId;
  final String? lastContactedAt;
  final String? nextFollowUpAt;
  final String? createdAt;
  final String? updatedAt;
  final bool isArchived;

  String get statusLabel => switch (status) {
    ClientStatus.newLead => 'جديد',
    ClientStatus.contacted => 'تم التواصل',
    ClientStatus.interested => 'مهتم',
    ClientStatus.notInterested => 'غير مهتم',
    ClientStatus.qualified => 'مؤهل',
    ClientStatus.converted => 'تم التحويل',
    ClientStatus.inactive => 'غير نشط',
  };
}

extension ClientStatusDatabaseValue on ClientStatus {
  String get databaseValue => switch (this) {
    ClientStatus.newLead => 'new',
    ClientStatus.contacted => 'contacted',
    ClientStatus.interested => 'interested',
    ClientStatus.notInterested => 'not_interested',
    ClientStatus.qualified => 'qualified',
    ClientStatus.converted => 'converted',
    ClientStatus.inactive => 'inactive',
  };
}
