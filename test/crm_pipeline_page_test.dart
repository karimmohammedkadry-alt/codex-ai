import 'package:codex_system/features/crm/presentation/crm_pipeline_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sales pipeline renders all stages without fabricated deals', (tester) async {
    tester.view.physicalSize = const Size(1800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: CrmPipelinePage()));

    expect(find.text('مسار المبيعات'), findsOneWidget);
    expect(find.text('جديد'), findsOneWidget);
    expect(find.text('مؤهل'), findsOneWidget);
    expect(find.text('عرض سعر'), findsOneWidget);
    expect(find.text('تفاوض'), findsOneWidget);
    expect(find.text('مكتسب'), findsOneWidget);
    expect(find.text('لا توجد صفقات معروضة'), findsNWidgets(5));
    expect(find.text('بانتظار ربط البيانات'), findsNWidgets(5));
  });
}
