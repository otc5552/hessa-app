// Two taps that were reported dead on the emulator: the pay button on the group
// screen, and "forgot my password" on the login screen. These pump the real
// widgets with the network swapped out, so a broken wiring shows up here in a
// second instead of on somebody's phone.
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hessa_app/features/auth/auth_screens.dart';
import 'package:hessa_app/features/student/pay_group_screen.dart';
import 'package:hessa_app/features/student/student_screens.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('ar'));

  final group = <String, dynamic>{
    'id': 'g1',
    'title': 'مراجعة رياضيات — الصف الأول',
    'status': 'published',
    'booked_seats': 0,
    'max_students': 6,
    'student_price_egp': 120,
    'duration_minutes': 60,
    'starts_at': DateTime.now().add(const Duration(days: 2)).toIso8601String(),
    'description': 'مراجعة شاملة.',
    'subjects': {'name_ar': 'الرياضيات'},
    'educational_stages': {'name_ar': 'ابتدائي'},
    'grades': {'name_ar': 'الصف الأول الابتدائي'},
    'teacher_profiles': {
      'profiles': {'full_name': 'أ. محمد'}
    },
  };

  testWidgets('the pay button opens the pay screen', (tester) async {
    final router = GoRouter(
      initialLocation: '/group/g1',
      routes: [
        GoRoute(path: '/group/:id', builder: (_, __) => const GroupDetailsScreen(groupId: 'g1')),
        GoRoute(path: '/pay/:groupId', builder: (_, __) => const Scaffold(body: Text('PAY SCREEN'))),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupDetailsProvider('g1')
            .overrideWith((ref) async => {'group': group, 'booking': null}),
        // The group screen reads the platform's receiving account; without the
        // override it would try the network in a widget test.
        receivingAccountProvider.overrideWith((ref) async => {
              'provider': 'vodafone_cash',
              'account_number': '01041157149',
              'account_holder_name': 'حِصّة',
            }),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, 'احجز مقعد');
    expect(button, findsOneWidget, reason: 'the pay button should be on the group screen');

    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('PAY SCREEN'), findsOneWidget, reason: 'tapping the pay button should open the pay screen');
  });

  testWidgets('forgot password asks for the email', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginScreen())));
    await tester.pumpAndSettle();

    final link = find.text('نسيت كلمة المرور؟');
    expect(link, findsOneWidget);

    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(find.text('ابعت الرابط'), findsOneWidget, reason: 'the reset dialog should be open');
  });
}
