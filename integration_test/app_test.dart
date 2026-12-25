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
    // The emulator's screenshot pipeline hands back the frame that was on the
    // surface before the newest one, so a shot taken the instant content
    // appears is the spinner that preceded it. Let a couple of frames present
    // first.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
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

  /// Waits for [text] to appear, without ever waiting on a quiet frame stream.
  Future<bool> waitFor(WidgetTester tester, String text, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      if (find.text(text).evaluate().isNotEmpty) return true;
      await settle(tester, 1000);
    }
    return find.text(text).evaluate().isNotEmpty;
  }

  /// Drags the list up until [text] is on screen, so a row below the fold is
  /// reachable without guessing offsets. A screen that is still loading has no
  /// scrollable at all, so it waits for one instead of dragging nothing (which
  /// threw "Bad state: No element" and ended the whole walk after three shots).
  Future<bool> scrollTo(WidgetTester tester, String text) async {
    for (var i = 0; i < 8; i++) {
      if (find.text(text).evaluate().isNotEmpty) return true;
      final scrollables = find.byType(Scrollable);
      if (scrollables.evaluate().isEmpty) {
        await settle(tester, 900);
        continue;
      }
      await tester.drag(scrollables.first, const Offset(0, -260));
      await settle(tester, 500);
    }
    return find.text(text).evaluate().isNotEmpty;
  }

  /// Taps an icon in the AppBar only. find.byIcon on its own matched the seat
  /// icons inside the group cards (they use the same person_outline glyph), and
  /// a tap on one of those sits inside the card's InkWell, so it opened the
  /// group instead of the profile.
  Future<bool> tapAppBarIcon(WidgetTester tester, IconData icon) async {
    final f = find.descendant(of: find.byType(AppBar), matching: find.byIcon(icon));
    if (f.evaluate().isEmpty) {
      debugPrint('MISS appbar icon $icon');
      return false;
    }
    await tester.tap(f.first);
    await settle(tester, 1800);
    return true;
  }

  /// One screen of the walk. A screen that cannot be reached says so and is
  /// skipped; it never costs the screens behind it.
  Future<void> step(WidgetTester tester, String name, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      debugPrint('FAIL $name: $e');
      await settle(tester, 400);
    }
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

  /// Back one screen. The system back route is not reliable under the test
  /// binding here (two calls left the walk on the group screen), so tap the
  /// AppBar's own back button - the last one, which belongs to the route on
  /// top - and fall back to the route pop.
  Future<void> goBack(WidgetTester tester) async {
    final back = find.byType(BackButton);
    if (back.evaluate().isNotEmpty) {
      await tester.tap(back.last);
      await settle(tester, 1800);
      return;
    }
    final arrow = find.byIcon(Icons.arrow_back);
    if (arrow.evaluate().isNotEmpty) {
      await tester.tap(arrow.last);
      await settle(tester, 1800);
      return;
    }
    await tester.binding.handlePopRoute();
    await settle(tester, 1800);
  }

  testWidgets('screens: login, student, group, pay, owner, reports, whiteboard', timeout: const Timeout(Duration(minutes: 8)), (tester) async {
    app.main();
    await settle(tester, 5000);

    // Android will not hand over a screenshot of the Flutter surface until it
    // has been converted to an image once; without this every takeScreenshot
    // throws "Call convertFlutterSurfaceToImage() before taking a screenshot".
    await binding.convertFlutterSurfaceToImage();
    await tester.pump(const Duration(milliseconds: 200));

    // 1. The first screen and the login form.
    await step(tester, '01-welcome', () async {
      await snap('01-welcome');
      await tapText(tester, 'عندي حساب');
      await snap('02-login');
      // The reset link has to answer on a real device too, not only in a
      // widget test: it was reported dead on the emulator.
      if (await tapText(tester, 'نسيت كلمة المرور؟')) {
        final open = find.text('ابعت الرابط').evaluate().isNotEmpty;
        debugPrint(open ? 'OK reset dialog' : 'FAIL reset dialog did not open');
        if (open) {
          await tapText(tester, 'إلغاء');
          await settle(tester, 800);
        }
      } else {
        debugPrint('MISS reset link');
      }
    });

    // 2. Student home.
    await step(tester, '03-student-home', () async {
      await signIn(tester, studentEmail, studentPassword);
      // The header shows up before the lists do, and on the emulator the two
      // queries behind the home take several seconds: wait for the seeded
      // group card itself, so the shot is the home and not a spinner.
      final ready = await waitFor(tester, 'مراجعة رياضيات — الصف الأول', 40);
      debugPrint(ready ? 'OK student home' : 'FAIL student home did not load');
      // The home reloads once when the session settles, which puts it back on
      // its spinner; let that pass before the shot.
      await settle(tester, 3000);
      await snap('03-student-home');
    });

    // 3. A group with the pay button, and the pay screen behind it.
    await step(tester, '04-05-group-pay', () async {
      await scrollTo(tester, 'مراجعة رياضيات — الصف الأول');
      final openGroup = find.text('مراجعة رياضيات — الصف الأول');
      if (openGroup.evaluate().isEmpty) {
        debugPrint('MISS open group card');
        return;
      }
      await tester.tap(openGroup.first);
      // The details screen is another round trip: wait for the pay bar, or the
      // shot is the spinner behind it.
      final details = await waitFor(tester, 'احجز مقعد', 25);
      debugPrint(details ? 'OK group details' : 'FAIL group details did not load');
      await snap('04-group');
      final payButton = find.text('احجز مقعد');
      if (payButton.evaluate().isEmpty) {
        debugPrint('MISS pay button');
      } else {
        await tester.tap(payButton.first);
        final onPay = await waitFor(tester, 'الدفع والتحويل', 20);
        // Proof, in the log, that the tap reached the button: the pay screen
        // has its own title. The price and the platform's account are two more
        // queries, so wait for the price line before the shot.
        await waitFor(tester, 'سعر المقعد', 20);
        await settle(tester, 1500);
        debugPrint(onPay ? 'OK pay screen' : 'FAIL pay screen did not open');
        await snap('05-pay');
        await goBack(tester);
      }
      await goBack(tester);
    });

    // 4. The reports form, from the profile. A fresh sign-in lands on the home
    // every time, which is more reliable here than backing out of the group.
    await step(tester, '06-07-profile-report', () async {
      await signOut(tester);
      await settle(tester, 1500);
      await signIn(tester, studentEmail, studentPassword);
      final home = await waitFor(tester, 'المعلمون', 40);
      debugPrint(home ? 'OK home before the profile' : 'FAIL home before the profile');
      await tapAppBarIcon(tester, Icons.person_outline);
      await settle(tester, 2000);
      // The profile is a query behind a spinner as well.
      final row = await waitFor(tester, 'بلاغ عن مشكلة', 25);
      debugPrint(row ? 'OK profile report row' : 'FAIL profile report row');
      await snap('06-profile');
      if (await scrollTo(tester, 'بلاغ عن مشكلة') && await tapText(tester, 'بلاغ عن مشكلة')) {
        await settle(tester, 2000);
        await snap('07-report-form');
        await goBack(tester);
      } else {
        debugPrint('MISS report row');
      }
    });

    // 5. The group's chat room: one room for the group, not one per student.
    await step(tester, '14-16-chat', () async {
      await signOut(tester);
      await settle(tester, 1500);
      await signIn(tester, studentEmail, studentPassword);
      if (!await waitFor(tester, 'المعلمون', 40)) {
        debugPrint('MISS home before the chat');
        return;
      }
      if (!await tapAppBarIcon(tester, Icons.chat_bubble_outline)) return;
      final listed = await waitFor(tester, 'تأسيس عربي — مجموعة مغلقة', 25);
      debugPrint(listed ? 'OK chats list' : 'FAIL chats list did not load');
      await snap('14-chats');
      if (!listed) return;
      await tapText(tester, 'تأسيس عربي — مجموعة مغلقة');
      final open = await waitFor(tester, 'المحادثة', 25);
      debugPrint(open ? 'OK chat room' : 'FAIL chat room did not open');
      await tester.enterText(find.byType(TextField).first, 'السلام عليكم');
      await settle(tester, 800);
      await snap('15-chat-room');
      if (await tapIcon(tester, Icons.send)) {
        await settle(tester, 2500);
        await snap('16-chat-sent');
      } else {
        debugPrint('MISS send');
      }
      await goBack(tester);
    });

    // 5. The lesson screen and its whiteboard, from the bookings list.
    await step(tester, '08-10-lesson-board', () async {
      await signOut(tester);
      await settle(tester, 1500);
      await signIn(tester, studentEmail, studentPassword);
      if (!await waitFor(tester, 'مراجعة رياضيات — الصف الأول', 40)) {
        debugPrint('MISS student home after the second sign-in');
        return;
      }
      if (!await tapAppBarIcon(tester, Icons.event_note_outlined)) return;
      final listed = await waitFor(tester, 'تأسيس عربي — مجموعة مغلقة', 25);
      debugPrint(listed ? 'OK bookings list' : 'FAIL bookings list did not load');
      await snap('08-bookings');
      final booking = find.text('تأسيس عربي — مجموعة مغلقة');
      if (booking.evaluate().isEmpty) {
        debugPrint('MISS booked group');
        return;
      }
      await tester.tap(booking.first);
      await settle(tester, 2000);
      // A booking card opens the group, and the lesson is the button there.
      await waitFor(tester, 'ادخل الحصة', 25);
      // The booked group page is what the owner asked to see: the platform's
      // number and no teacher wallet.
      await snap('09-group-booked');
      // The button sits under the booking card, so bring it into view before
      // tapping it: a widget below the fold fails the tap, not the finder.
      final join = await scrollTo(tester, 'ادخل الحصة');
      if (!join) {
        debugPrint('MISS join lesson button');
        await snap('09-group-booked');
        await goBack(tester);
        return;
      }
      await tapText(tester, 'ادخل الحصة');
      final inLesson = await waitFor(tester, 'السبورة', 30);
      debugPrint(inLesson ? 'OK lesson screen' : 'FAIL lesson screen did not open');
      await settle(tester, 2000);
      await snap('09-lesson');
      if (await tapIcon(tester, Icons.open_in_full)) {
        await settle(tester, 1500);
        await snap('10-whiteboard-full');
      } else {
        debugPrint('MISS whiteboard expand');
      }
      await goBack(tester);
      await goBack(tester);
    });

    // 6. The owner's console: transfers, then the reports queue.
    await step(tester, '11-13-owner', () async {
      await signOut(tester);
      await settle(tester, 1500);
      await signIn(tester, ownerEmail, ownerPassword);
      await settle(tester, 4000);
      await waitFor(tester, 'لوحة المالك', 25);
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
  });
}
