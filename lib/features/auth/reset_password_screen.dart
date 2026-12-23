import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';

/// The other half of the reset: the link in the email brings the person back
/// into the app with a recovery session, and this is where they choose the new
/// password. Without the session the link is stale, and the screen says so
/// instead of pretending to work.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final password = _password.text;
    if (password.length < 6) {
      setState(() => _error = 'كلمة المرور لازم ٦ حروف على الأقل.');
      return;
    }
    if (password != _again.text) {
      setState(() => _error = 'الكلمتين مش زي بعض.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(supabaseProvider).auth.updateUser(UserAttributes(password: password));
      // The recovery session has done its one job. Signing out means the next
      // sign-in proves the new password works.
      ref.read(recoveryPendingProvider.notifier).state = false;
      await ref.read(supabaseProvider).auth.signOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. ادخل بكلمة المرور الجديدة.')));
      context.go('/login');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A session is not enough: only a session that came back from the reset
    // link may set a new password.
    final hasRecovery =
        ref.watch(recoveryPendingProvider) && ref.watch(supabaseProvider).auth.currentSession != null;
    return Scaffold(
      appBar: AppBar(title: const Text('كلمة مرور جديدة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          if (!hasRecovery) ...[
            const Icon(Icons.link_off, size: 44, color: AppColors.muted),
            const SizedBox(height: 12),
            const Text(
              'الرابط مش صالح أو انتهى.',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'اطلب رابط جديد من شاشة تسجيل الدخول.',
              style: TextStyle(color: AppColors.muted, height: 1.6),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                ref.read(recoveryPendingProvider.notifier).state = false;
                context.go('/login');
              },
              child: const Text('رجوع لتسجيل الدخول'),
            ),
          ] else ...[
            const Text(
              'اختار كلمة مرور جديدة لحسابك.',
              style: TextStyle(color: AppColors.muted, height: 1.6),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _again,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorView(message: _error!),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text(S.save),
            ),
          ],
        ],
      ),
    );
  }
}
