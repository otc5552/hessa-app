import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/brand.dart';
import '../../core/strings.dart';

/// The first screen: one question, two doors. Before this, the app opened on
/// the role chooser, which is the signup path, so somebody who already had an
/// account had to work out that the way in was the small link at the bottom.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: BrandBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Row(
                  children: [
                    const BrandMark(size: 52, radius: 14),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(S.appName,
                            style: TextStyle(
                                fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink)),
                        Text(S.tagline, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  ],
                ),
                const Spacer(),
                const Text(
                  'أهلاً بيك',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
                const SizedBox(height: 6),
                const Text(
                  'اختار الطريق المناسب لك.',
                  style: TextStyle(fontSize: 14, color: AppColors.muted),
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: () => context.push('/login'),
                  child: const Text('عندي حساب'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () => context.push('/role'),
                  child: const Text('حساب جديد'),
                ),
                const SizedBox(height: 18),
                const Text(
                  'الحساب الجديد بيتراجع قبل ما يشتغل، وده بيحافظ على جودة المجموعات.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
