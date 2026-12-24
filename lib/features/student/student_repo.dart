import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/arabic.dart';

class StudentRepo {
  StudentRepo(this.db);
  final SupabaseClient db;

  String get _uid => db.auth.currentUser!.id;

  Future<List<Map<String, dynamic>>> openGroups({String? subjectId, String? stageId}) async {
    var q = db.from('v_open_groups').select();
    if (subjectId != null) q = q.eq('subject_id', subjectId);
    if (stageId != null) q = q.eq('stage_id', stageId);
    final rows = await q.order('starts_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> teachers() async {
    final rows = await db
        .from('v_teacher_directory')
        .select()
        .order('rating_avg', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>?> group(String id) async {
    final rows = await db
        .from('lesson_groups')
        .select('id, title, description, status, starts_at, ends_at, duration_minutes, student_price_egp, '
            'max_students, booked_seats, teacher_id, subjects(name_ar), '
            'educational_stages(name_ar, student_price_egp), '
            'grades(name_ar), teacher_profiles(profiles!teacher_profiles_user_id_fkey(full_name))')
        .eq('id', id)
        .limit(1);
    return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
  }

  Future<Map<String, dynamic>?> myBookingFor(String groupId) async {
    final rows = await db
        .from('group_bookings')
        .select('id, booking_number, seat_status, price_egp, confirmed_at, wallet_snapshot')
        .eq('group_id', groupId)
        .eq('student_id', _uid)
        .neq('seat_status', 'cancelled')
        .limit(1);
    return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
  }

  Future<List<Map<String, dynamic>>> myBookings() async {
    final rows = await db
        .from('group_bookings')
        .select('id, booking_number, seat_status, price_egp, confirmed_at, created_at, group_id, '
            'lesson_groups(title, starts_at, ends_at, status, student_price_egp, '
            'subjects(name_ar), educational_stages(name_ar), teacher_profiles(profiles!teacher_profiles_user_id_fkey(full_name)))')
        .eq('student_id', _uid)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// The teacher's approved wallet frozen at publish time. Readable only while
  /// the student holds a seat on this group.
  Future<Map<String, dynamic>?> paymentTarget(String groupId) async {
    final rows = await db
        .from('group_payment_targets')
        .select('provider, account_number, account_holder_name')
        .eq('group_id', groupId)
        .limit(1);
    return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
  }

  /// Arabic-aware search: the database folds letter variants (أ/ا, ى/ي, ة/ه)
  /// before matching, so a query typed without hamzas still finds the name.
  Future<List<Map<String, dynamic>>> searchGroups(String query) async {
    final rows = await db.rpc('search_groups', params: {'p_query': normalizeArabic(query)});
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> searchTeachers(String query) async {
    final rows = await db.rpc('search_teachers', params: {'p_query': normalizeArabic(query)});
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<Map<String, dynamic>> bookSeat(String groupId) async {
    final res = await db.rpc('reserve_seat', params: {'p_group_id': groupId});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> cancelBooking(String bookingId, {String? reason}) async {
    await db.rpc('cancel_booking', params: {'p_booking_id': bookingId, 'p_reason': reason});
  }

  Future<String> cancellationNotice() async {
    final rows = await db
        .from('platform_settings')
        .select('value')
        .eq('key', 'cancellation_notice_ar')
        .limit(1);
    if (rows.isEmpty) return '';
    return rows.first['value'] as String? ?? '';
  }
}
