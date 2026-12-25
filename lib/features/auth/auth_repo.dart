import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';

final authRepoProvider = Provider<AuthRepo>((ref) => AuthRepo(ref.watch(supabaseProvider)));

const walletProviders = <String, String>{
  'vodafone_cash': 'فودافون كاش',
  'etisalat_cash': 'اتصالات كاش',
  'orange_cash': 'أورنج كاش',
  'we_pay': 'WE Pay',
  'instapay': 'إنستا باي',
  'bank_transfer': 'تحويل بنكي',
  'other': 'أخرى',
};

/// An Egyptian mobile-wallet number: 11 digits, starting 010, 011, 012 or 015.
/// Spaces and dashes are ignored, so a number copied out of a message still
/// passes. The teacher's wallet is how the platform sends him his money, so it
/// is required and it has to be a real shape.
bool isEgyptianWalletNumber(String raw) =>
    RegExp(r'^01[0125][0-9]{8}$').hasMatch(raw.replaceAll(RegExp(r'[\s-]'), ''));

/// The providers whose number is a mobile wallet, so it has to look like one.
const mobileWalletProviders = {'vodafone_cash', 'etisalat_cash', 'orange_cash', 'we_pay'};

/// Null when the number is usable for that provider, otherwise the sentence to
/// show the teacher. Empty is never usable: the wallet is how the platform
/// sends him his money, so a teacher without one cannot be paid.
String? walletNumberProblem(String provider, String raw) {
  final value = raw.trim();
  if (value.isEmpty) {
    return 'رقم المحفظة مطلوب، وهو الطريقة اللي المنصة بتحوّل بيها فلوسك.';
  }
  if (mobileWalletProviders.contains(provider)) {
    return isEgyptianWalletNumber(value)
        ? null
        : 'رقم المحفظة لازم يكون ١١ رقم ويبدأ بـ 010 أو 011 أو 012 أو 015.';
  }
  return value.replaceAll(RegExp(r'[\s-]'), '').length < 6 ? 'رقم الحساب قصير أوي.' : null;
}

class AuthRepo {
  AuthRepo(this.db);
  final SupabaseClient db;

  String? get userId => db.auth.currentUser?.id;

  /// Creates the account. Returns true when the person is signed in, false when
  /// the project asks them to confirm the email first — a normal outcome, not a
  /// failure, so the screen can say so instead of showing an error.
  Future<bool> signUp({
    required String role,
    required String fullName,
    required String phone,
    required String email,
    required String password,
  }) async {
    final res = await db.auth.signUp(
      email: email.trim(),
      password: password,
      // the number rides along in the metadata too: the project's trigger reads it
      // from there to create the contact row, before any session exists
      data: {'full_name': fullName.trim(), 'role': role, 'phone': phone.trim()},
    );
    final user = res.user;
    if (user == null) {
      throw const AuthException('تعذّر إنشاء الحساب. جرّب تسجيل الدخول.');
    }
    if (db.auth.currentSession == null) return false;
    await db.from('profiles').upsert({
      'id': user.id,
      'role': role,
      'full_name': fullName.trim(),
      'status': 'active',
    });
    await db.from('profile_contacts').upsert({
      'profile_id': user.id,
      'phone': phone.trim(),
      'email': email.trim(),
    });
    if (role == 'teacher') {
      await db.from('teacher_profiles').upsert({'user_id': user.id});
    } else {
      await db.from('student_profiles').upsert({'user_id': user.id});
    }
    return true;
  }

  Future<void> signIn(String email, String password) async {
    await db.auth.signInWithPassword(email: email.trim(), password: password);
  }

  Future<void> signOut() => db.auth.signOut();

  Future<void> saveStudentProfile({
    required String stageId,
    required String gradeId,
  }) async {
    await db.from('student_profiles').upsert({
      'user_id': userId,
      'stage_id': stageId,
      'grade_id': gradeId,
      'onboarding_completed': true,
    });
  }

  Future<void> saveTeacherProfile({
    required String qualification,
    required int years,
    required String walletProvider,
    required String walletNumber,
    required String walletHolder,
  }) async {
    await db.from('teacher_profiles').upsert({
      'user_id': userId,
      'qualification': qualification.trim(),
      'years_experience': years,
    });
    await db.from('teacher_wallet_methods').insert({
      'teacher_id': userId,
      'provider': walletProvider,
      'account_type': 'personal',
      'account_number': walletNumber.trim(),
      'account_holder_name': walletHolder.trim(),
      'status': 'pending',
    });
  }
}
