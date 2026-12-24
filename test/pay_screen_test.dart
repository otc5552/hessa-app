// The pay screen used to print the teacher's charge per group ("حوّل ٤٠ جنيه
// لكل مجموعة على الرقم ده") on a student's screen, while the seat it was
// selling cost 120. Then the price it charged was the teacher's per-group
// number; it is now the stage's price from educational_stages. These pump the
// real screen with the network swapped out.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hessa_app/core/providers.dart';
import 'package:hessa_app/features/student/pay_group_screen.dart';
import 'package:hessa_app/features/student/student_screens.dart';

void main() {
  // What the receiving-account row says today. It is written for teachers
  // buying credit, and the screen must not print it to a student.
  const staleCopy = 'حوّل ٤٠ جنيه لكل مجموعة على الرقم ده، وبعدها ارفع المبلغ.';

  // stagePrice is the stage's price; groupPrice is the old per-group number the
  // teacher used to set, which must not reach the screen.
  Future<void> pumpPay(WidgetTester tester, num stagePrice, num groupPrice) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupDetailsProvider('g1').overrideWith((ref) async => {
              'group': {
                'title': 'مراجعة رياضيات — الصف الأول',
                'student_price_egp': groupPrice,
                'educational_stages': {
                  'name_ar': 'ابتدائي',
                  'student_price_egp': stagePrice,
                },
              },
              'booking': null,
              'target': null,
            }),
        receivingAccountProvider.overrideWith((ref) async => {
              'provider': 'vodafone_cash',
              'account_number': '01041157149',
              'account_holder_name': 'حِصّة',
              'instructions_ar': staleCopy,
            }),
        myTransferForGroupProvider('g1').overrideWith((ref) async => null),
        myProfileProvider.overrideWith((ref) async => {
              'full_name': 'طالب تجربة',
              'role': 'student',
            }),
      ],
      child: const MaterialApp(home: PayGroupScreen(groupId: 'g1')),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the pay screen charges the stage price, not the group price', (tester) async {
    await pumpPay(tester, 100, 999);

    expect(find.textContaining('سعر المقعد: 100'), findsOneWidget,
        reason: "the card should show the stage's price");
    expect(find.textContaining('حوّل 100'), findsOneWidget,
        reason: 'the instruction line should carry the same price');
    expect(find.textContaining('999'), findsNothing,
        reason: "the teacher's per-group price must not reach a student");
    expect(find.textContaining('٤٠'), findsNothing,
        reason: "the teacher's charge must not appear on a student's pay screen");
  });

  test('seatPrice prefers the stage price in either shape', () {
    // the group row, with the stage nested
    expect(seatPrice({'student_price_egp': 999, 'educational_stages': {'student_price_egp': 110}}), 110);
    // a row of v_open_groups, with the stage price flat
    expect(seatPrice({'student_price_egp': 999, 'stage_price_egp': 100}), 100);
    // a stage row with no price at all falls back to the group's own
    expect(seatPrice({'student_price_egp': 120}), 120);
    expect(seatPrice(null), 0);
  });

  testWidgets('the name field is prefilled with the registered name', (tester) async {
    await pumpPay(tester, 100, 999);

    expect(find.text('طالب تجربة'), findsOneWidget,
        reason: "the field should start with the name on the student's account");
  });

  testWidgets('an empty name is refused before anything is sent', (tester) async {
    await pumpPay(tester, 100, 999);

    await tester.enterText(find.byType(TextField).last, '');
    // The button sits at the bottom of a long list, so it is not built until
    // the list is scrolled to it.
    final button = find.widgetWithText(FilledButton, 'تم التحويل');
    await tester.scrollUntilVisible(button, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(button);
    await tester.pump();

    expect(find.text('اكتب اسمك زي ما سجلت دخولك في التطبيق.'), findsOneWidget,
        reason: 'the owner matches the transfer by this name');
  });

  testWidgets('a different stage price moves both numbers together', (tester) async {
    await pumpPay(tester, 110, 999);

    expect(find.textContaining('سعر المقعد: 110'), findsOneWidget);
    expect(find.textContaining('حوّل 110'), findsOneWidget);
    expect(find.textContaining('100'), findsNothing,
        reason: 'nothing on the screen should still carry the old price');
  });
}
