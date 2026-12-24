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
import 'package:supabase_flutter/supabase_flutter.dart';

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

  // The login form's password field does not take text under flutter drive on
  // the emulator: the email lands, the password stays empty, and the app
  // answers "wrong email or password". Signing in through the same Supabase
  // client the app itself uses produces the identical session and lets the walk
  // reach the screens behind it. The login screen is still photographed.
  Future<void> signIn(WidgetTester tester, String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      throw StateError(
          'the fixture email or password is empty: the --dart-define values were not passed to the APK build');
    }
    await Supabase.instance.client.auth.signInWithPassword(email: email, password: password);
    await settle(tester, 3500);
  }

  Future<void> signOut(WidgetTester tester) async {
    await Supabase.instance.client.auth.signOut();
    await settle(tester, 2500);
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
