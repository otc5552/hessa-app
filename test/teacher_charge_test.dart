// The teacher's screens used to print a literal ٤٠ next to the credit balance
// and in the publish copy, while the server charges whatever
// platform_settings.group_charge_egp holds. These set that row to something
// else and check the words follow it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hessa_app/core/providers.dart';
import 'package:hessa_app/features/inbox/inbox_screens.dart';
import 'package:hessa_app/features/teacher/teacher_screens.dart';

void main() {
  Future<void> pumpHome(WidgetTester tester, num charge) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        settingsProvider.overrideWith((ref) async => {'group_charge_egp': charge}),
        myProfileProvider.overrideWith((ref) async => {
              'role': 'teacher',
              'status': 'active',
              'full_name': 'أ. محمد',
            }),
        myTeacherProfileProvider.overrideWith((ref) async => {
              'status': 'approved',
              'rating_avg': 4.5,
              'rating_count': 3,
              'bio': 'مدرس رياضيات.',
            }),
        creditAccountProvider.overrideWith((ref) async => {
              'available_balance': 500,
              'collected_balance': 40,
              'held_balance': 0,
            }),
        myGroupsProvider.overrideWith((ref) async => <Map<String, dynamic>>[]),
        unreadCountProvider.overrideWith((ref) async => 0),
      ],
      child: const MaterialApp(home: TeacherHomeScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the credit card prints the configured charge', (tester) async {
    await pumpHome(tester, 65);

    expect(find.textContaining('65 ج.م لكل مجموعة'), findsOneWidget,
        reason: 'the card should print the setting, not a literal 40');
    expect(find.textContaining('٤٠'), findsNothing);
  });

  testWidgets('and it follows the setting when the charge changes', (tester) async {
    await pumpHome(tester, 40);

    expect(find.textContaining('40 ج.م لكل مجموعة'), findsOneWidget);
    expect(find.textContaining('65'), findsNothing);
  });
}
