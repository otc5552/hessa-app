// End-to-end run of the real app against the real backend, on an emulator.
//
// It signs in as the two fixture accounts the workflow creates for this run,
// walks the screens worth looking at, and saves one screenshot per screen.
// The fixtures are deleted by the workflow's teardown step, which runs even
// when this test fails, so no test account is ever left behind.
//
// Every step is guarded: a screen that cannot be reached records what it saw
// and carries on, so one missing button does not throw away the other shots.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:hessa_app/main.dart' as app;

const studentEmail = String.fromEnvironment('UI_STUDENT_EMAIL');
const studentPassword = String.fromEnvironment('UI_STUDENT_PASSWORD');
const ownerEmail = String.fromEnvironment('UI_OWNER_EMAIL');
const ownerPassword = String.fromEnvironment('UI_OWNER_PASSWORD');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> snap(String name) async {
    await binding.takeScreenshot(name);
    debugPrint('SHOT $name');
  }

  // pumpAndSettle waits for the frame stream to go quiet, and the real app has
  // screens that never do (a spinner, a blinking cursor, the realtime socket).
  // On the emulator that turned into a twenty-minute hang, so this waits with
  // bounded pumps instead: pump, wait wall-clock, pump.
  Future<void> settle(WidgetTester tester, [int ms = 1500]) async {
    await tester.pump(const Duration(milliseconds: 120));
    await Future<void>.delayed(Duration(milliseconds: ms));
    await tester.pump(const Duration(milliseconds: 120));
  }

  Future<bool> tapText(WidgetTester tester, String text, {bool last = false}) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) {
      debugPrint('MISS "$text"');
      return false;
    }
    await tester.tap(last ? f.last : f.first);
    await settle(tester);
    return true;
  }

  Future<bool> tapIcon(WidgetTester tester, IconData icon) async {
    final f = find.byIcon(icon);
    if (f.evaluate().isEmpty) {
      debugPrint('MISS icon $icon');
      return false;
    }
    await tester.tap(f.first);
    await settle(tester);
    return true;
  }

  /// Drags the list up until [text] is on screen, so a row below the fold is
  /// reachable without guessing offsets.
  Future<bool> scrollTo(WidgetTester tester, String text) async {
    for (var i = 0; i < 6; i++) {
      if (find.text(text).evaluate().isNotEmpty) return true;
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -260));
      await settle(tester, 500);
    }
    return find.text(text).evaluate().isNotEmpty;
  }

  Future<void> signIn(WidgetTester tester, String email, String password) async {
    // The welcome screen is the app's first page; its second door is
    // "عندي حساب", and the login screen's own submit button is "تسجيل الدخول".
    await tapText(tester, 'عندي حساب');
    final fields = find.byType(TextFormField);
    if (fields.evaluate().length >= 2) {
      // Tap each field first: enterText alone left the password box empty and
      // the app then answered "wrong email or password".
      await tester.tap(fields.at(0));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(fields.at(0), email);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(fields.at(1));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(fields.at(1), password);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester, 600);
      final submit = find.widgetWithText(FilledButton, 'تسجيل الدخول');
      if (submit.evaluate().isNotEmpty) {
        await tester.tap(submit.first);
      } else {
        debugPrint('MISS login submit');
      }
      await settle(tester, 6000);
    } else {
      debugPrint('MISS login form');
    }
  }

  Future<void> signOut(WidgetTester tester) async {
    await tapIcon(tester, Icons.person_outline);
    await settle(tester);
    await scrollTo(tester, 'تسجيل الخروج');
    final logout = find.text('تسجيل الخروج');
    if (logout.evaluate().isNotEmpty) {
      await tester.tap(logout.first);
      await settle(tester, 2500);
    } else {
      debugPrint('MISS logout');
    }
  }

  testWidgets('screens: login, student, group, pay, owner, reports, whiteboard', timeout: const Timeout(Duration(minutes: 6)), (tester) async {
    app.main();
    await settle(tester, 5000);

    // Android will not hand over a screenshot of the Flutter surface until it
    // has been converted to an image once; without this every takeScreenshot
    // throws "Call convertFlutterSurfaceToImage() before taking a screenshot".
    await binding.convertFlutterSurfaceToImage();
    await tester.pump(const Duration(milliseconds: 200));

    // 1. The first screen and the login form.
    await snap('01-welcome');
    await tapText(tester, 'عندي حساب');
    await snap('02-login');

    // 2. Student home.
    await signIn(tester, studentEmail, studentPassword);
    await snap('03-student-home');

    // 3. A group with the pay button.
    await scrollTo(tester, 'مراجعة رياضيات — الصف الأول');
    final openGroup = find.text('مراجعة رياضيات — الصف الأول');
    if (openGroup.evaluate().isNotEmpty) {
      await tester.tap(openGroup.first);
      await settle(tester, 3000);
      await snap('04-group');
      // 4. The pay screen, which carries the platform's receiving number.
      final payButton = find.text('احجز مقعد');
      if (payButton.evaluate().isNotEmpty) {
        await tester.tap(payButton.first);
        await settle(tester, 3000);
        await snap('05-pay');
        await tester.pageBack();
        await settle(tester, 1500);
      } else {
        debugPrint('MISS pay button');
      }
      await tester.pageBack();
      await settle(tester, 1500);
    } else {
      debugPrint('MISS open group card');
    }

    // 5. The reports form, from the profile.
    await tapIcon(tester, Icons.person_outline);
    await settle(tester);
    await snap('06-profile');
    if (await scrollTo(tester, 'بلاغ عن مشكلة') && await tapText(tester, 'بلاغ عن مشكلة')) {
      await settle(tester, 2000);
      await snap('07-report-form');
      await tester.pageBack();
      await settle(tester, 1200);
    }

    // 6. The lesson screen and its whiteboard, from the bookings list.
    await signOut(tester);
    await settle(tester, 2000);
    await signIn(tester, studentEmail, studentPassword);
    await settle(tester, 3000);
    if (await tapIcon(tester, Icons.event_note_outlined)) {
      await settle(tester, 2500);
      await snap('08-bookings');
      await scrollTo(tester, 'تأسيس عربي — مجموعة مغلقة');
      final booking = find.text('تأسيس عربي — مجموعة مغلقة');
      if (booking.evaluate().isNotEmpty) {
        await tester.tap(booking.first);
        await settle(tester, 3000);
        await snap('09-lesson');
        // The whiteboard is on the lesson screen; the toggle widens it.
        if (await tapIcon(tester, Icons.open_in_full)) {
          await settle(tester, 1500);
          await snap('10-whiteboard-full');
        }
      } else {
        debugPrint('MISS booked group');
      }
    }

    // 7. The owner's console: transfers, then the reports queue.
    await signOut(tester);
    await settle(tester, 2000);
    await signIn(tester, ownerEmail, ownerPassword);
    await settle(tester, 4000);
    await snap('11-owner');
    if (await tapText(tester, 'التحويلات')) {
      await settle(tester, 2500);
      await snap('12-owner-transfers');
    }
    if (await tapText(tester, 'البلاغات')) {
      await settle(tester, 2500);
      await snap('13-owner-reports');
    }
  });
}
