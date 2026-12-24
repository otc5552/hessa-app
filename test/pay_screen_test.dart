// The pay screen used to print the teacher's charge per group ("حوّل ٤٠ جنيه
// لكل مجموعة على الرقم ده") on a student's screen, while the seat it was
// selling cost 120. Both numbers now come from the group row. These pump the
// real screen with the network swapped out.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hessa_app/features/student/pay_group_screen.dart';
import 'package:hessa_app/features/student/student_screens.dart';

void main() {
  // What the receiving-account row says today. It is written for teachers
  // buying credit, and the screen must not print it to a student.
  const staleCopy = 'حوّل ٤٠ جنيه لكل مجموعة على الرقم ده، وبعدها ارفع المبلغ.';

  Future<void> pumpPay(WidgetTester tester, num price) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupDetailsProvider('g1').overrideWith((ref) async => {
              'group': {
                'title': 'مراجعة رياضيات — الصف الأول',
                'student_price_egp': price,
              },
              'booking': null,
              'target': null,
            }),
        receivingAccountProvider.overrideWith((ref) async => {
              'provider': 'vodafone_cash',
              'account_number': '01000000000',
              'account_holder_name': 'حِصّة',
              'instructions_ar': staleCopy,
            }),
        myTransferForGroupProvider('g1').overrideWith((ref) async => null),
      ],
      child: const MaterialApp(home: PayGroupScreen(groupId: 'g1')),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the pay screen states the seat price, not the teacher charge', (tester) async {
    await pumpPay(tester, 120);

    expect(find.textContaining('سعر المقعد: 120'), findsOneWidget,
        reason: 'the card should show the group price');
    expect(find.textContaining('حوّل 120'), findsOneWidget,
        reason: 'the instruction line should carry the same price');
    expect(find.textContaining('٤٠'), findsNothing,
        reason: "the teacher's charge must not appear on a student's pay screen");
  });

  testWidgets('a different group price moves both numbers together', (tester) async {
    await pumpPay(tester, 250);

    expect(find.textContaining('سعر المقعد: 250'), findsOneWidget);
    expect(find.textContaining('حوّل 250'), findsOneWidget);
    expect(find.textContaining('120'), findsNothing,
        reason: 'nothing on the screen should still carry the old price');
  });
}
