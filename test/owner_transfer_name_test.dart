// The owner matches a transfer to a student by the name the student typed on
// it. A different name is allowed (a family member's wallet is real), so the
// card shows both instead of hiding the difference.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hessa_app/features/owner/owner_repo.dart';
import 'package:hessa_app/features/owner/owner_transfers.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('ar'));

  Map<String, dynamic> row({required String typedName, required String registered}) => {
        'id': 't1',
        'student_id': 's1',
        'group_id': 'g1',
        'amount_egp': 100,
        'sender_number': '01000000001',
        'sender_name': typedName,
        'transfer_date': '2026-12-24',
        'screenshot_path': null,
        'status': 'submitted',
        'decision_reason': null,
        'created_at': '2026-12-24T15:00:00Z',
        'student_name': registered,
        'group_title': 'مراجعة رياضيات — الصف الأول',
      };

  Future<void> pumpTab(WidgetTester tester, Map<String, dynamic> transfer) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ownerTransfersProvider('submitted').overrideWith((ref) async => [transfer]),
      ],
      child: const MaterialApp(home: Scaffold(body: OwnerTransfersTab())),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the card shows the name typed on the transfer', (tester) async {
    await pumpTab(tester, row(typedName: 'أحمد علي', registered: 'أحمد علي'));

    expect(find.textContaining('الاسم على التحويل: أحمد علي'), findsOneWidget);
    expect(find.textContaining('الاسم المسجل في الحساب'), findsNothing,
        reason: 'when the two names match there is nothing to flag');
  });

  testWidgets('a different name shows both, without blocking', (tester) async {
    await pumpTab(tester, row(typedName: 'منى علي', registered: 'أحمد علي'));

    expect(find.textContaining('الاسم على التحويل: منى علي'), findsOneWidget);
    expect(find.textContaining('الاسم المسجل في الحساب: أحمد علي'), findsOneWidget,
        reason: 'the owner has to see the difference at a glance');
    expect(find.text('اعتماد'), findsOneWidget,
        reason: 'a different name is not a reason to refuse the transfer');
  });
}
