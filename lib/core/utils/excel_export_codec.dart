import 'dart:convert';

const financePaymentExcelColumns = <String, String>{
  'ID':'id','Client ID':'client_id','Project ID':'project_id','Amount':'amount','Currency':'currency',
  'Payment Type':'payment_type','Milestone':'milestone_name','Status':'status','Due Date':'due_date',
  'Paid At':'paid_at','Payment Method':'payment_method','Reference':'reference','Notes':'notes',
  'Created By UID':'created_by_uid','Created At':'created_at','Invoice ID':'invoice_id',
};

const financeReversalExcelColumns = <String, String>{
  'ID':'id','Payment ID':'payment_id','Invoice ID':'invoice_id','Project ID':'project_id',
  'Amount':'amount','Currency':'currency','Reason':'reason','Reference':'reference',
  'Status':'status','Requested By UID':'requested_by_uid','Reviewed By UID':'reviewed_by_uid',
  'Reviewed At':'reviewed_at','Created At':'created_at','Request Key':'request_key',
};

const financeExpenseExcelColumns = <String, String>{
  'ID':'id','Title':'title','Category':'category','Amount':'amount','Currency':'currency',
  'Expense Date':'expense_date','Project ID':'project_id','Payment Method':'payment_method','Reference':'reference',
  'Notes':'notes','Created By UID':'created_by_uid','Created At':'created_at',
};

const projectFinancialExcelColumns = <String, String>{
  'ID':'id','Project ID':'project_id','Contract Amount':'contract_amount','Estimated Cost':'estimated_cost',
  'Actual Cost':'actual_cost','Currency':'currency','Payment Terms':'payment_terms','Notes':'notes',
  'Updated By UID':'updated_by_uid','Created At':'created_at','Updated At':'updated_at',
};

const employeeExcelColumns = <String, String>{
  'Employee UID':'firebase_uid','Full Name':'full_name','Username':'username','Role':'role',
  'Job Title':'job_title','Department':'department','Active':'is_active','Created At':'created_at',
};

const attendanceExcelColumns = <String, String>{
  'Record ID':'id','Employee UID':'employee_uid','Work Date':'work_date','Check In':'check_in_at',
  'Check Out':'check_out_at','Status':'status','Source':'source','Notes':'notes','Created At':'created_at',
};

const employeeTargetExcelColumns = <String, String>{
  'Target ID':'id','Employee UID':'employee_uid','Metric Key':'metric_key','Metric Label':'metric_label',
  'Period Type':'period_type','Period Start':'period_start','Period End':'period_end',
  'Target Value':'target_value','Actual Value':'actual_value','Unit':'unit','Department':'department_key',
  'Notes':'notes','Created At':'created_at',
};

String excelExportCellValue(dynamic value) {
  if (value == null) return '';
  if (value is Map || value is List) return jsonEncode(value);
  return value.toString();
}

List<String> excelExportHeaderValues(Map<String, String> columns) => columns.keys.toList();

List<String> excelExportRowValues(
  Map<String, String> columns,
  Map<String, dynamic> row,
) => columns.values.map((key) => excelExportCellValue(row[key])).toList();
