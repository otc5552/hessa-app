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

class AuthRepo {
  AuthRepo(this.db);
  final SupabaseClient db;

  String? get userId => db.auth.currentUser?.id;

  Future<void> signUp({
    required String role,
    required String fullName,
    required String phone,
    required String email,
    required String password,
  }) async {
    final res = await db.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim(), 'role': role},
    );
    final user = res.user;
    if (user == null) {
      throw const AuthException('تعذّر إنشاء الحساب. جرّب تسجيل الدخول.');
    }
    if (db.auth.currentSession == null) {
      throw const AuthException('الحساب اتعمل لكن مفيش جلسة. فعّل تأكيد البريد أو سجّل الدخول.');
    }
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
