import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// A teacher's standing by lessons actually taught.
///
/// One lesson is one session that ended, whatever the number of students in
/// the group: a group of five finishing one lesson is one lesson, not five,
/// and a cancelled or still-live session is not a lesson yet.
///
/// The five numbers are platform settings, not code, so they can change
/// without a release:
///   teacher_tier_skilled_min       (default 15)
///   teacher_tier_distinguished_min (default 35)
///   teacher_tier_pro_min           (default 60)
///   teacher_tier_vip_min           (default 90)
/// Beginner is everything below the first one.
class TeacherTier {
  const TeacherTier({required this.key, required this.lessons, this.nextMin});

  final String key;
  final int lessons;

  /// The lesson count that opens the next tier, or null at the top.
  final int? nextMin;

  String get label => switch (key) {
        'skilled' => 'متمكن',
        'distinguished' => 'متميز',
        'pro' => 'محترف',
        'vip' => 'VIP',
        _ => 'مبتدئ',
      };
}

final teacherTierProvider = FutureProvider<TeacherTier?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final db = ref.watch(supabaseProvider);
  final settings = await ref.watch(settingsProvider.future);

  int setting(String key, int fallback) {
    final raw = settings[key];
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }

  final skilled = setting('teacher_tier_skilled_min', 15);
  final distinguished = setting('teacher_tier_distinguished_min', 35);
  final pro = setting('teacher_tier_pro_min', 60);
  final vip = setting('teacher_tier_vip_min', 90);

  final groups = await db.from('lesson_groups').select('id').eq('teacher_id', user.id);
  final ids = [for (final g in groups) g['id'] as String];
  var lessons = 0;
  if (ids.isNotEmpty) {
    final rows = await db
        .from('lesson_sessions')
        .select('id')
        .eq('status', 'ended')
        .inFilter('group_id', ids);
    lessons = rows.length;
  }

  final key = lessons >= vip
      ? 'vip'
      : lessons >= pro
          ? 'pro'
          : lessons >= distinguished
              ? 'distinguished'
              : lessons >= skilled
                  ? 'skilled'
                  : 'beginner';
  final next = lessons < skilled
      ? skilled
      : lessons < distinguished
          ? distinguished
          : lessons < pro
              ? pro
              : lessons < vip
                  ? vip
                  : null;

  return TeacherTier(key: key, lessons: lessons, nextMin: next);
});
