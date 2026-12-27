enum CrmActivityType { call, whatsapp, email, meeting, note, followUp }
enum CrmFollowUpStatus { pending, completed, cancelled }
enum CrmPriority { low, medium, high }

class CrmActivity {
  const CrmActivity({required this.id, required this.clientId, required this.clientName, required this.title, required this.description, required this.type, required this.createdAt, this.followUpAt, this.status = CrmFollowUpStatus.pending, this.priority = CrmPriority.medium, this.performedByUid, this.outcome, this.clientPhone = '', this.clientEmail = '', this.isSalesActivity = false});
  final String id;
  final String clientId;
  final String clientName;
  final String title;
  final String description;
  final CrmActivityType type;
  final DateTime createdAt;
  final DateTime? followUpAt;
  final CrmFollowUpStatus status;
  final CrmPriority priority;
  final String? performedByUid;
  final String? outcome;
  final String clientPhone;
  final String clientEmail;
  final bool isSalesActivity;
  bool get isFollowUp => type == CrmActivityType.followUp || followUpAt != null;
  String get typeLabel => switch (type) { CrmActivityType.call => 'مكالمة', CrmActivityType.whatsapp => 'واتساب', CrmActivityType.email => 'بريد إلكتروني', CrmActivityType.meeting => 'اجتماع', CrmActivityType.note => 'ملاحظة', CrmActivityType.followUp => 'متابعة' };
  String get statusLabel => switch (status) { CrmFollowUpStatus.pending => 'معلقة', CrmFollowUpStatus.completed => 'مكتملة', CrmFollowUpStatus.cancelled => 'ملغاة' };
  String get priorityLabel => switch (priority) { CrmPriority.low => 'منخفضة', CrmPriority.medium => 'متوسطة', CrmPriority.high => 'عالية' };
}

extension CrmActivityTypeDatabaseValue on CrmActivityType {
  String get databaseValue => switch (this) {
    CrmActivityType.call => 'call',
    CrmActivityType.whatsapp => 'whatsapp',
    CrmActivityType.email => 'email',
    CrmActivityType.meeting => 'meeting',
    CrmActivityType.note => 'note',
    CrmActivityType.followUp => 'follow_up',
  };
}

extension CrmFollowUpStatusDatabaseValue on CrmFollowUpStatus {
  String get databaseValue => switch (this) {
    CrmFollowUpStatus.pending => 'pending',
    CrmFollowUpStatus.completed => 'completed',
    CrmFollowUpStatus.cancelled => 'cancelled',
  };
}

extension CrmPriorityDatabaseValue on CrmPriority {
  String get databaseValue => switch (this) {
    CrmPriority.low => 'low',
    CrmPriority.medium => 'medium',
    CrmPriority.high => 'high',
  };
}
