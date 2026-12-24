import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// True only while the app holds a session that came from a password-recovery
/// link. The new-password screen refuses to save without it, so an ordinary
/// signed-in session can never change a password without the old one.
final recoveryPendingProvider = StateProvider<bool>((ref) => false);

/// Emits on sign-in, sign-out and token refresh so the router can react.
final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(supabaseProvider).auth.onAuthStateChange;
});

final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseProvider).auth.currentUser;
});

/// The signed-in user's row in public.profiles. RLS guarantees this returns
/// only the caller's own row.
final myProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final rows = await ref
      .watch(supabaseProvider)
      .from('profiles')
      .select('id, role, full_name, status, avatar_url')
      .eq('id', user.id)
      .limit(1);
  if (rows.isEmpty) return null;
  return rows.first;
});

final myTeacherProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final rows = await ref
      .watch(supabaseProvider)
      .from('teacher_profiles')
      .select('user_id, status, bio, qualification, years_experience, rating_avg, rating_count')
      .eq('user_id', user.id)
      .limit(1);
  return rows.isEmpty ? null : rows.first;
});

/// The teacher's row in the public directory: the platform rating (derived
/// from completed lessons) and the students' rating side by side.
final myDirectoryRowProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final rows = await ref
      .watch(supabaseProvider)
      .from('v_teacher_directory')
      .select('platform_rating, lessons_completed, rating_avg, rating_count')
      .eq('id', user.id)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

final myStudentProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final rows = await ref
      .watch(supabaseProvider)
      .from('student_profiles')
      .select('user_id, stage_id, grade_id, onboarding_completed')
      .eq('user_id', user.id)
      .limit(1);
  return rows.isEmpty ? null : rows.first;
});

/// Reference data the owner manages; the app only reads it.
final stagesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return ref
      .watch(supabaseProvider)
      .from('educational_stages')
      .select('id, code, name_ar, student_price_egp, total_for_four_egp')
      .eq('is_active', true)
      .order('sort_order');
});

final gradesProvider = FutureProvider.family<List<Map<String, dynamic>>, String?>((ref, stageId) {
  var q = ref.watch(supabaseProvider).from('grades').select('id, stage_id, name_ar').eq('is_active', true);
  if (stageId != null) q = q.eq('stage_id', stageId);
  return q.order('sort_order');
});

final subjectsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return ref
      .watch(supabaseProvider)
      .from('subjects')
      .select('id, name_ar')
      .eq('is_active', true)
      .order('sort_order');
});

final settingsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final rows = await ref.watch(supabaseProvider).from('platform_settings').select('key, value');
  return {for (final r in rows) r['key'] as String: r['value']};
});

/// One numeric platform setting, tolerant of a value stored as text.
///
/// The app prints several of these numbers in its own copy (the charge per
/// published group is the one people notice). A copy that hardcodes the number
/// starts lying the moment the owner changes the setting, so the words read the
/// same row the server charges from.
num settingNumber(Map<String, dynamic> settings, String key, num fallback) {
  final v = settings[key];
  if (v is num) return v;
  if (v is String) return num.tryParse(v) ?? fallback;
  return fallback;
}
