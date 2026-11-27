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

  String statusLabelForLocale({required bool isArabic}) => isArabic ? statusLabel : switch (status) {
    ClientStatus.newLead => 'New',
    ClientStatus.contacted => 'Contacted',
    ClientStatus.interested => 'Interested',
    ClientStatus.notInterested => 'Not interested',
    ClientStatus.qualified => 'Qualified',
    ClientStatus.converted => 'Converted',
    ClientStatus.inactive => 'Inactive',
  };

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
