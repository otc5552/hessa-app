import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hessa_app/core/updater.dart';
import 'package:hessa_app/features/update/update_banner.dart';

Widget _app(UpdateInfo? info) => ProviderScope(
      overrides: [
        updateProvider.overrideWith((ref) => Future<UpdateInfo?>.value(info)),
      ],
      child: const MaterialApp(home: Scaffold(body: UpdateBanner())),
    );

void main() {
  testWidgets('with a newer release the banner names it and offers one button', (tester) async {
    await tester.pumpWidget(_app(const UpdateInfo(version: '1.0.0+57', apkUrl: 'https://example.invalid/a.apk')));
    await tester.pumpAndSettle();
    expect(find.text('فيه تحديث جديد (1.0.0+57)'), findsOneWidget);
    // the download starts on its own; there is no download button to press
    expect(find.text('تحديث'), findsNothing);
    // the one-time permission is said before it happens, not after it fails
    expect(find.textContaining('هيسألك تسمح بالتثبيت'), findsOneWidget);
  });

  testWidgets('with nothing new the banner takes no space', (tester) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحديث'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
