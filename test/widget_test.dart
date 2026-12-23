import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hessa_app/core/strings.dart';
import 'package:hessa_app/features/auth/auth_screens.dart';
import 'package:hessa_app/features/auth/welcome_screen.dart';

void main() {
  testWidgets('role selection offers both account types', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: RoleSelectScreen()),
      ),
    );
    expect(find.text(S.iAmStudent), findsOneWidget);
    expect(find.text(S.iAmTeacher), findsOneWidget);
  });

  testWidgets('the first screen offers both doors', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: WelcomeScreen()),
      ),
    );
    expect(find.text('عندي حساب'), findsOneWidget);
    expect(find.text('حساب جديد'), findsOneWidget);
  });
}
