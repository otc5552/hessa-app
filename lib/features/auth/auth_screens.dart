import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/brand.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import 'auth_repo.dart';

class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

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
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink)),
                      Text(S.tagline, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 40),
              const Text(S.chooseRole,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 6),
              const Text(S.chooseRoleHint, style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 24),
              _RoleCard(
                title: S.iAmStudent,
                hint: S.studentRoleHint,
                icon: Icons.school_outlined,
                onTap: () => context.push('/signup?role=student'),
              ),
              _RoleCard(
                title: S.iAmTeacher,
                hint: S.teacherRoleHint,
                icon: Icons.co_present_outlined,
                onTap: () => context.push('/signup?role=teacher'),
              ),
              const Spacer(),
              Center(
                child: TextButton(
                  onPressed: () => context.push('/login'),
                  child: const Text(S.haveAccount),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.title, required this.hint, required this.icon, required this.onTap});
  final String title;
  final String hint;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F0EE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppColors.primary, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink)),
                    const SizedBox(height: 3),
                    Text(hint, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_ios_new, size: 16, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key, required this.role});
  final String role;

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  /// The account was created and the project wants the email confirmed first.
  bool _needsConfirmation = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await ref.read(authRepoProvider).signUp(
            role: widget.role,
            fullName: _name.text,
            phone: _phone.text,
            email: _email.text,
            password: _password.text,
          );
      if (!mounted) return;
      if (signedIn) {
        context.go('/start');
      } else {
        setState(() => _needsConfirmation = true);
      }
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTeacher = widget.role == 'teacher';
    if (_needsConfirmation) {
      return Scaffold(
        appBar: AppBar(title: const Text('تأكيد البريد')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.mark_email_unread_outlined, size: 56, color: AppColors.muted),
                const SizedBox(height: 18),
                const Text(
                  'الحساب اتعمل.',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  'بعتنالك رسالة تأكيد على ${_email.text.trim()}. افتح اللينك اللي فيها، وبعدها سجّل الدخول.',
                  style: const TextStyle(color: AppColors.muted, height: 1.6),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 26),
                FilledButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('رجوع لتسجيل الدخول'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(isTeacher ? 'حساب معلم جديد' : 'حساب طالب جديد')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ابدأ بحسابك، وبعدها نكمّل بياناتك.',
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: S.fullName),
                  validator: (v) => (v == null || v.trim().length < 3) ? 'اكتب الاسم بالكامل' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: S.phone, hintText: '+2010…'),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(t)) return 'رقم غير صحيح';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: S.email),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) return 'بريد غير صحيح';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  decoration: const InputDecoration(labelText: S.password),
                  validator: (v) => (v == null || v.length < 6) ? '٦ أحرف على الأقل' : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorView(message: _error!),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text(S.signup),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => context.push('/login'),
                  child: const Text(S.haveAccount),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepoProvider).signIn(_email.text, _password.text);
      if (!mounted) return;
      context.go('/start');
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A reset link comes back into the app through the `hessa://reset` scheme
  /// the manifest declares, so the new password is chosen here and not in a
  /// browser tab the person cannot return from.
  Future<void> _forgot() async {
    final controller = TextEditingController(text: _email.text.trim());
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('نسيت كلمة المرور'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('اكتب بريدك، وهنبعتلك رابط على البريد تفتحه وتغيّر منه كلمة المرور.',
                style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              decoration: const InputDecoration(labelText: S.email),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text(S.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('ابعت الرابط'),
          ),
        ],
      ),
    );
    if (email == null || email.isEmpty || !mounted) return;
    try {
      await ref.read(supabaseProvider).auth.resetPasswordForEmail(
            email,
            redirectTo: 'hessa://reset',
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لو البريد مسجل عندنا، هيوصلك رابط. افتحه من نفس الموبايل. لو ماجالكش، بص في السبام أو استنى شوية وجرب تاني.'),
          duration: Duration(seconds: 7),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(S.login)),
      body: BrandBackground(
        child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: BrandMark(size: 104)),
              const SizedBox(height: 18),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: S.email),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: S.password),
              ),
              // Directly under the password field, not under the login button:
              // with the keyboard up the bottom of the form sits behind it and
              // a tap there lands on the keyboard instead of the link.
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _busy ? null : _forgot,
                  child: const Text('نسيت كلمة المرور؟'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorView(message: _error!),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text(S.login),
              ),

            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Decides where a signed-in user belongs: onboarding, student home or
/// teacher home.
class StartRouterScreen extends ConsumerWidget {
  const StartRouterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    return profile.when(
      loading: () => const Scaffold(
        body: BrandBackground(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandMark(size: 120),
                SizedBox(height: 20),
                SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
          ),
        ),
      ),
      error: (e, _) => Scaffold(
        body: ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(myProfileProvider)),
      ),
      data: (p) {
        if (p == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('مفيش ملف شخصي للحساب ده.', style: TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => ref.invalidate(myProfileProvider),
                      child: const Text(S.retry),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final role = p['role'] as String;
        // every new account waits for the owner's approval before it can be used
        if (p['status'] != 'active' && role != 'admin') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.go('/pending');
          });
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (role == 'teacher' || role == 'admin') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.go(role == 'teacher' ? '/teacher' : '/owner');
          });
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        // A student's home depends on a second query, and the first version of
        // this read that query instead of watching it: on a cold start the row
        // had not loaded yet, valueOrNull was null, and every student was sent
        // to the onboarding form even with a stage and a grade already saved.
        // Wait for the row, then decide.
        return ref.watch(myStudentProfileProvider).when(
          loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (e, _) => Scaffold(
            body: ErrorView(
              message: friendlyError(e),
              onRetry: () => ref.invalidate(myStudentProfileProvider),
            ),
          ),
          data: (student) {
            final done = student?['onboarding_completed'] == true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) context.go(done ? '/home' : '/onboarding/student');
            });
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          },
        );
      },
    );
  }
}

class StudentOnboardingScreen extends ConsumerStatefulWidget {
  const StudentOnboardingScreen({super.key});

  @override
  ConsumerState<StudentOnboardingScreen> createState() => _StudentOnboardingScreenState();
}

class _StudentOnboardingScreenState extends ConsumerState<StudentOnboardingScreen> {
  String? _stageId;
  String? _gradeId;
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final stages = ref.watch(stagesProvider);
    final grades = ref.watch(gradesProvider(_stageId));
    return Scaffold(
      appBar: AppBar(title: const Text('بياناتك الدراسية')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('اختار مرحلتك وصفك عشان نوريك المجموعات المناسبة.',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 18),
              stages.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => ErrorView(message: friendlyError(e)),
                data: (rows) => DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: S.stage),
                  value: _stageId,
                  items: [
                    for (final s in rows)
                      DropdownMenuItem(value: s['id'] as String, child: Text(s['name_ar'] as String)),
                  ],
                  onChanged: (v) => setState(() {
                    _stageId = v;
                    _gradeId = null;
                  }),
                ),
              ),
              const SizedBox(height: 12),
              grades.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => ErrorView(message: friendlyError(e)),
                data: (rows) => DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: S.grade),
                  value: _gradeId,
                  items: [
                    for (final g in rows)
                      DropdownMenuItem(value: g['id'] as String, child: Text(g['name_ar'] as String)),
                  ],
                  onChanged: _stageId == null ? null : (v) => setState(() => _gradeId = v),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorView(message: _error!),
              ],
              const SizedBox(height: 22),
              FilledButton(
                onPressed: (_stageId == null || _gradeId == null || _busy)
                    ? null
                    : () async {
                        setState(() {
                          _busy = true;
                          _error = null;
                        });
                        try {
                          await ref
                              .read(authRepoProvider)
                              .saveStudentProfile(stageId: _stageId!, gradeId: _gradeId!);
                          ref.invalidate(myStudentProfileProvider);
                          if (mounted) context.go('/home');
                        } catch (e) {
                          setState(() => _error = friendlyError(e));
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                child: _busy
                    ? const SizedBox(
                        height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text(S.continueLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TeacherOnboardingScreen extends ConsumerStatefulWidget {
  const TeacherOnboardingScreen({super.key});

  @override
  ConsumerState<TeacherOnboardingScreen> createState() => _TeacherOnboardingScreenState();
}

class _TeacherOnboardingScreenState extends ConsumerState<TeacherOnboardingScreen> {
  final _qualification = TextEditingController();
  final _years = TextEditingController(text: '1');
  final _walletNumber = TextEditingController();
  final _walletHolder = TextEditingController();
  String _provider = 'vodafone_cash';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _qualification.dispose();
    _years.dispose();
    _walletNumber.dispose();
    _walletHolder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(S.teacherSetup)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('بياناتك المهنية ووسيلة استقبال الأموال. الإدارة بتراجعها قبل التفعيل.',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              TextField(
                controller: _qualification,
                decoration: const InputDecoration(labelText: S.qualification),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _years,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: S.yearsExperience),
              ),
              const SizedBox(height: 20),
              const Text(S.walletMethod, style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _provider,
                decoration: const InputDecoration(labelText: S.walletProvider),
                items: [
                  for (final e in walletProviders.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => _provider = v ?? 'vodafone_cash'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _walletNumber,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                decoration: const InputDecoration(
                  labelText: '${S.walletNumber} (مطلوب)',
                  helperText: '١١ رقم، يبدأ بـ 010 أو 011 أو 012 أو 015.',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _walletHolder,
                decoration: const InputDecoration(labelText: S.walletHolder),
              ),
              const SizedBox(height: 8),
              const Text(S.walletPendingNote, style: TextStyle(fontSize: 12, color: AppColors.muted)),
              if (_error != null) ...[
                const SizedBox(height: 14),
                ErrorView(message: _error!),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() {
                          _busy = true;
                          _error = null;
                        });
                        // The wallet number is how the platform pays the
                        // teacher, so it cannot be skipped or saved empty.
                        if (_qualification.text.trim().isEmpty) {
                          setState(() {
                            _error = 'اكتب مؤهلك الدراسي.';
                            _busy = false;
                          });
                          return;
                        }
                        final walletProblem = walletNumberProblem(_provider, _walletNumber.text);
                        if (walletProblem != null) {
                          setState(() {
                            _error = walletProblem;
                            _busy = false;
                          });
                          return;
                        }
                        if (_walletHolder.text.trim().isEmpty) {
                          setState(() {
                            _error = 'اكتب اسم صاحب المحفظة.';
                            _busy = false;
                          });
                          return;
                        }
                        try {
                          await ref.read(authRepoProvider).saveTeacherProfile(
                                qualification: _qualification.text,
                                years: int.tryParse(_years.text.trim()) ?? 0,
                                walletProvider: _provider,
                                walletNumber: _walletNumber.text,
                                walletHolder: _walletHolder.text,
                              );
                          ref.invalidate(myTeacherProfileProvider);
                          if (mounted) context.go('/teacher');
                        } catch (e) {
                          setState(() => _error = friendlyError(e));
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                child: _busy
                    ? const SizedBox(
                        height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text(S.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
