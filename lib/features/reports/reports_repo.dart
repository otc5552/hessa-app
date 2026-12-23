import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';

/// What a report can be about. The same list the table accepts; the database
/// rejects anything else, so this is a convenience, not the gate.
const reportKinds = <String, String>{
  'no_show': 'ميحضرش',
  'late': 'بيتأخر',
  'left_early': 'بيمشي بدري',
  'behavior': 'سلوك',
  'content_quality': 'محتوى الحصة',
  'safety': 'أمان',
  'payment': 'فلوس',
  'other': 'حاجة تانية',
};

const reportStatuses = <String, String>{
  'open': 'مفتوح',
  'reviewed': 'تمت المراجعة',
  'closed': 'مغلق',
};

/// One table for both directions: a student about a teacher, or a teacher
/// about a student.
///
/// The writes go through `submit_lesson_report`, which reads the reporter and
/// their role from the signed-in account. Nothing here can name someone the
/// wrong way round or notify the reporter about themselves.
class ReportsRepo {
  ReportsRepo(this.db);

  final SupabaseClient db;

  String get _uid => db.auth.currentUser!.id;

  Future<String> submit({
    required String subjectId,
    required String kind,
    required String details,
    String? groupId,
    String? sessionId,
  }) async {
    final id = await db.rpc('submit_lesson_report', params: {
      'p_subject_id': subjectId,
      'p_kind': kind,
      'p_details': details.trim(),
      'p_group_id': groupId,
      'p_session_id': sessionId,
    });
    return id as String;
  }

  /// The people this account has actually shared a lesson with: a student's
  /// teachers, a teacher's students. A report is about someone from a group,
  /// not a stranger picked out of a directory.
  Future<List<Map<String, dynamic>>> people(String myRole) async {
    final byId = <String, Map<String, dynamic>>{};

    if (myRole == 'student') {
      final rows = await db
          .from('group_bookings')
          .select('group_id, lesson_groups(id, title, teacher_id)')
          .eq('student_id', _uid)
          .limit(200);
      for (final r in rows) {
        final g = r['lesson_groups'] as Map<String, dynamic>?;
        final tid = g?['teacher_id'] as String?;
        if (g == null || tid == null) continue;
        byId.putIfAbsent(tid, () => {
              'id': tid,
              'group_id': g['id'],
              'group_title': g['title'],
            });
      }
    } else if (myRole == 'teacher') {
      final groups = await db
          .from('lesson_groups')
          .select('id, title')
          .eq('teacher_id', _uid)
          .limit(200);
      final titles = {for (final g in groups) g['id'] as String: g['title']};
      final ids = titles.keys.toList();
      if (ids.isNotEmpty) {
        final rows = await db
            .from('group_bookings')
            .select('group_id, student_id')
            .inFilter('group_id', ids)
            .limit(500);
        for (final r in rows) {
          final sid = r['student_id'] as String?;
          if (sid == null) continue;
          byId.putIfAbsent(sid, () => {
                'id': sid,
                'group_id': r['group_id'],
                'group_title': titles[r['group_id']],
              });
        }
      }
    }

    await _addNames(byId);
    final list = byId.values.toList()
      ..sort((a, b) => '${a['name'] ?? ''}'.compareTo('${b['name'] ?? ''}'));
    return list;
  }

  Future<void> _addNames(Map<String, Map<String, dynamic>> byId) async {
    if (byId.isEmpty) return;
    final rows = await db
        .from('profiles')
        .select('id, full_name')
        .inFilter('id', byId.keys.toList());
    for (final r in rows) {
      final entry = byId[r['id']];
      if (entry != null) entry['name'] = r['full_name'];
    }
  }

  /// The owner's queue. `status` is 'open', 'reviewed', 'closed' or 'all'.
  Future<List<Map<String, dynamic>>> reports(String status) async {
    final base = db.from('lesson_reports').select(
        'id, kind, details, status, owner_note, created_at, reviewed_at, '
        'group_id, reporter_id, reporter_role, subject_id, subject_role');
    final rows = status == 'all'
        ? await base.order('created_at', ascending: false).limit(200)
        : await base
            .eq('status', status)
            .order('created_at', ascending: false)
            .limit(200);
    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return list;

    final ids = <String>{};
    for (final r in list) {
      if (r['reporter_id'] is String) ids.add(r['reporter_id'] as String);
      if (r['subject_id'] is String) ids.add(r['subject_id'] as String);
    }
    final names = <String, String>{};
    if (ids.isNotEmpty) {
      final people =
          await db.from('profiles').select('id, full_name').inFilter('id', ids.toList());
      for (final p in people) {
        names[p['id'] as String] = '${p['full_name'] ?? ''}';
      }
    }
    return [
      for (final r in list)
        {
          ...r,
          'reporter_name': names[r['reporter_id']] ?? '—',
          'subject_name': names[r['subject_id']] ?? '—',
        }
    ];
  }

  Future<void> review({
    required String reportId,
    required String status,
    String? note,
  }) async {
    await db.rpc('review_lesson_report', params: {
      'p_report_id': reportId,
      'p_status': status,
      'p_note': note,
    });
  }
}

final reportsRepoProvider =
    Provider<ReportsRepo>((ref) => ReportsRepo(ref.watch(supabaseProvider)));

/// The people the signed-in account can report about.
final reportablePeopleProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final profile = await ref.watch(myProfileProvider.future);
  final role = profile?['role'] as String?;
  if (role != 'student' && role != 'teacher') return const [];
  return ref.watch(reportsRepoProvider).people(role!);
});

final ownerReportsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, status) async {
  return ref.watch(reportsRepoProvider).reports(status);
});
