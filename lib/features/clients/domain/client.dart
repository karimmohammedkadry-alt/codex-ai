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

  /// Imported directory leads must be manually verified before WhatsApp outreach.
  bool get isImportedLead => source == 'CODEX Sales Contact Pack';

  bool get isPhoneManuallyVerified =>
      customFields['phone_status']?.toString() == 'تم التحقق يدويًا';

  bool get hasUsablePhone {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 10 && digits.length <= 13;
  }

  bool get canUseWhatsApp =>
      hasUsablePhone && (!isImportedLead || isPhoneManuallyVerified);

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
