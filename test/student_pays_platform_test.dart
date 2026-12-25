// Two rules from the owner, as tests rather than comments:
//  1. No screen may tell a student to transfer to a teacher. The group page
//     used to print the teacher's own wallet, frozen at publish time, and said
//     the money was between the student and him.
//  2. A teacher must give a real Egyptian wallet number, because that is how
//     the platform sends him his money.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:hessa_app/core/strings.dart';
import 'package:hessa_app/features/auth/auth_repo.dart';
import 'package:hessa_app/features/student/pay_group_screen.dart';
import 'package:hessa_app/features/student/student_screens.dart';

void main() {
  // The group screen formats its date with intl; without this the Arabic date
  // data is missing and the widget throws before anything can be asserted.
  setUpAll(() async => initializeDateFormatting('ar'));

  final bookedGroup = <String, dynamic>{
    'id': 'g1',
    'title': 'مراجعة رياضيات — الصف الأول',
    'status': 'published',
    'booked_seats': 1,
    'max_students': 6,
    'student_price_egp': 120,
    'duration_minutes': 60,
    'starts_at': DateTime.now().add(const Duration(days: 2)).toIso8601String(),
    'subjects': {'name_ar': 'الرياضيات'},
    'educational_stages': {'name_ar': 'ابتدائي', 'student_price_egp': 100},
    'grades': {'name_ar': 'الصف الأول الابتدائي'},
    'teacher_profiles': {
      'profiles': {'full_name': 'أ. محمد'}
    },
  };

  Future<void> pumpGroup(WidgetTester tester, {Map<String, dynamic>? teacherWallet}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        groupDetailsProvider('g1').overrideWith((ref) async => {
              'group': bookedGroup,
              'booking': {
                'id': 'b1',
                'booking_number': 'HS-1001',
                'seat_status': 'confirmed',
              },
            }),
        receivingAccountProvider.overrideWith((ref) async => {
              'provider': 'vodafone_cash',
              'account_number': '01041157149',
              'account_holder_name': 'حِصّة',
            }),
        myTransferForGroupProvider('g1').overrideWith((ref) async => null),
        groupSessionProvider('g1').overrideWith((ref) async => null),
      ],
      child: const MaterialApp(home: GroupDetailsScreen(groupId: 'g1')),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the booked group points at the platform wallet, never a teacher',
      (tester) async {
    await pumpGroup(tester);

    expect(find.textContaining('01041157149'), findsWidgets,
        reason: "the platform's number is what the student transfers to");
    expect(find.textContaining('للمعلم على'), findsNothing,
        reason: 'no card may tell a student to transfer to a teacher');
    expect(find.textContaining('مش بتستلم فلوس الطلاب'), findsNothing);
    expect(find.textContaining('بينك وبين المعلم'), findsNothing);
  });

  test('the fallback cancellation copy sends the student to the platform only', () {
    expect(S.noRefundNotice.contains('للمعلم'), isFalse);
    expect(S.noRefundNotice.contains('بينك وبينه'), isFalse);
    expect(S.noRefundNotice.contains('حساب المنصة'), isTrue);
  });

  group('the teacher wallet number rule', () {
    test('accepts the four Egyptian prefixes', () {
      expect(isEgyptianWalletNumber('01041157149'), isTrue);
      expect(isEgyptianWalletNumber('01123456789'), isTrue);
      expect(isEgyptianWalletNumber('01234567890'), isTrue);
      expect(isEgyptianWalletNumber('01555667788'), isTrue);
      expect(isEgyptianWalletNumber('0104 115 7149'), isTrue, reason: 'spaces are ignored');
      expect(isEgyptianWalletNumber('010-4115-7149'), isTrue, reason: 'dashes are ignored');
    });

    test('refuses empty, short, long and foreign numbers', () {
      expect(isEgyptianWalletNumber(''), isFalse);
      expect(isEgyptianWalletNumber('   '), isFalse);
      expect(isEgyptianWalletNumber('0104115714'), isFalse, reason: 'ten digits');
      expect(isEgyptianWalletNumber('010411571499'), isFalse, reason: 'twelve digits');
      expect(isEgyptianWalletNumber('01341157149'), isFalse, reason: 'no such prefix');
      expect(isEgyptianWalletNumber('+201041157149'), isFalse, reason: 'not a local wallet number');
      expect(isEgyptianWalletNumber('vodafone'), isFalse);
    });
  });

  group('a teacher cannot save an unusable wallet', () {
    test('empty is refused for every provider', () {
      for (final provider in walletProviders.keys) {
        expect(walletNumberProblem(provider, '   '), isNotNull, reason: provider);
      }
    });

    test('a mobile wallet must be an Egyptian number', () {
      expect(walletNumberProblem('vodafone_cash', '01041157149'), isNull);
      expect(walletNumberProblem('etisalat_cash', '01041157149'), isNull,
          reason: 'the shape is what matters, not which mobile provider');
      expect(walletNumberProblem('orange_cash', '01341157149'), isNotNull);
      expect(walletNumberProblem('we_pay', '0104115714'), isNotNull);
    });

    test('instapay and bank keep the wider rule but are still required', () {
      expect(walletNumberProblem('instapay', 'mostafa@instapay'), isNull);
      expect(walletNumberProblem('bank_transfer', 'EG380019000500000000263180002'), isNull);
      expect(walletNumberProblem('bank_transfer', '123'), isNotNull);
    });
  });
}
