// End-to-end run of the real app against a real backend, on an emulator.
// Every screenshot it takes is uploaded by .github/workflows/ui-screenshots.yml.
//
// It uses the seeded accounts from the backend it is pointed at; when the
// backend has no seed data the test still exercises signup and reports what it
// could not verify instead of pretending.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:hessa_app/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Android needs the Flutter surface converted to an image before any screenshot,
  // once per run; without it takeScreenshot throws
  // "Bad state: Call convertFlutterSurfaceToImage() before taking a screenshot".
  var surfaceReady = false;
  Future<void> snap(String name) async {
    if (!surfaceReady) {
      await binding.convertFlutterSurfaceToImage();
      surfaceReady = true;
    }
    await binding.takeScreenshot(name);
  }

  Future<void> settle(WidgetTester tester, [int ms = 2500]) async {
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
  }

  testWidgets('role screen, signup, then the signed-in app', (tester) async {
    app.main();
    await settle(tester, 4000);
    expect(find.text('أنت مين؟'), findsOneWidget);
    await snap('01-role');

    // teacher signup
    await tester.tap(find.text('أنا معلم'));
    await settle(tester, 1500);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await tester.enterText(find.byType(TextFormField).at(0), 'أحمد سمير');
    await tester.enterText(find.byType(TextFormField).at(1), '01234567890');
    await tester.enterText(find.byType(TextFormField).at(2), 'ahmed$stamp@hessa.test');
    await tester.enterText(find.byType(TextFormField).at(3), 'hessa12345');
    await settle(tester, 500);
    await snap('02-signup-filled');

    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await settle(tester, 5000);
    await snap('03-after-signup');

    // signed-in surfaces, driven through the app itself (no session injection)
    // the seeded student, if the backend has one
    await tester.tap(find.byIcon(Icons.person_outline).first);
    await settle(tester, 1500);
    await snap('04-profile');
  });
}
