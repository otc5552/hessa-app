import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';

/// Reads and writes for the owner console.
///
/// None of this is the security gate. Every table the console touches is
/// scoped in Postgres to `app.is_admin()`, and the four review functions
/// (`review_topup`, `review_wallet_method`, `review_teacher`,
/// `review_account`) check it inside the database. A non-admin build that
/// called these would get an empty list or a 42501 whatever the client does.
class OwnerRepo {
  OwnerRepo(this.db);

  final SupabaseClient db;

  static const receiptsBucket = 'receipts';

  // ---------------------------------------------------------------------
  // طلبات الشحن
  // ---------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> topups(String filter) async {
    final base = db.from('teacher_topups').select(
        'id, topup_number, teacher_id, amount_egp, payer_provider, payer_account_number, transfer_date, receipt_path, status, submitted_at, decision_reason');
    final rows = filter == 'all'
        ? await base.order('submitted_at', ascending: false).limit(200)
        : await base.eq('status', filter).order('submitted_at', ascending: false).limit(200);
    final list = List<Map<String, dynamic>>.from(rows);
    final names = await _names({for (final r in list) r['teacher_id'] as String?});
    return [
      for (final r in list) {...r, 'teacher_name': names[r['teacher_id']] ?? r['teacher_id']},
    ];
  }

  Future<void> reviewTopup({
    required String topupId,
    required String decision,
    num? approvedAmount,
    String? reason,
  }) async {
    await db.rpc('review_topup', params: {
      'p_topup_id': topupId,
      'p_decision': decision,
      'p_approved_amount': approvedAmount,
      'p_reason': reason,
    });
  }

  // ---------------------------------------------------------------------
  // الاعتمادات
  // ---------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> approvals() async {
    final rows = await db
        .from('profiles')
        .select('id, full_name, role, status, created_at')
        .eq('status', 'pending')
        .order('created_at');
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      final id = r['id'] as String;
      final contacts = await db
          .from('profile_contacts')
          .select('phone, email')
          .eq('profile_id', id)
          .maybeSingle();
      Map<String, dynamic>? teacher;
      List<Map<String, dynamic>> docs = const [];
      List<String> missing = const [];
      Map<String, dynamic>? wallet;
      if (r['role'] == 'teacher') {
        teacher = await db
            .from('teacher_profiles')
            .select('status, qualification, years_experience, bio')
            .eq('user_id', id)
            .maybeSingle();
        docs = List<Map<String, dynamic>>.from(await db
            .from('teacher_documents')
            .select('document_type, storage_path, status, national_id_expiry, duration_seconds, byte_size')
            .eq('teacher_id', id));
        final m = await db.rpc('teacher_missing_documents', params: {'p_teacher_id': id});
        missing = List<String>.from((m ?? const []) as List);
        wallet = await db
            .from('teacher_wallet_methods')
            .select('id, provider, account_number, status')
            .eq('teacher_id', id)
            .maybeSingle();
      }
      out.add({
        ...r,
        'phone': contacts?['phone'],
        'email': contacts?['email'],
        'teacher': teacher,
        'docs': docs,
        'missing': missing,
        'wallet': wallet,
      });
    }
    return out;
  }

  Future<void> reviewTeacher(String teacherId, String decision, {String? reason}) async {
    await db.rpc('review_teacher', params: {
      'p_teacher_id': teacherId,
      'p_decision': decision,
      'p_reason': reason,
    });
  }

  Future<void> reviewAccount(String profileId, String decision, {String? reason}) async {
    await db.rpc('review_account', params: {
      'p_profile_id': profileId,
      'p_decision': decision,
      'p_reason': reason,
    });
  }

  Future<void> reviewWallet(String walletId, String decision) async {
    await db.rpc('review_wallet_method', params: {
      'p_wallet_id': walletId,
      'p_decision': decision,
    });
  }

  // ---------------------------------------------------------------------
  // المجموعات والعمولات
  // ---------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> groups() async {
    final res = await Future.wait([
      db
          .from('lesson_groups')
          .select('id, title, status, booked_seats, max_students, starts_at, teacher_id, student_price_egp')
          .order('starts_at', ascending: false)
          .limit(200),
      db.from('platform_commissions').select('group_id, amount_egp, status, collected_at, reversal_reason'),
    ]);
    final groups = List<Map<String, dynamic>>.from(res[0] as List);
    final charges = <String, Map<String, dynamic>>{
      for (final c in (res[1] as List)) (c['group_id'] as String): Map<String, dynamic>.from(c as Map),
    };
    final names = await _names({for (final g in groups) g['teacher_id'] as String?});
    return [
      for (final g in groups)
        {
          ...g,
          'teacher_name': names[g['teacher_id']] ?? '',
          'commission': charges[g['id']],
        },
    ];
  }

  // ---------------------------------------------------------------------
  // الدعم والتذاكر
  // ---------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> tickets(String filter) async {
    final base = db.from('support_tickets').select('id, profile_id, subject, category, status, created_at, updated_at');
    final rows = filter == 'all'
        ? await base.order('created_at', ascending: false).limit(200)
        : await base.eq('status', filter).order('created_at', ascending: false).limit(200);
    final list = List<Map<String, dynamic>>.from(rows);
    final names = await _names({for (final t in list) t['profile_id'] as String?});
    return [
      for (final t in list) {...t, 'who': names[t['profile_id']] ?? t['profile_id']},
    ];
  }

  Future<List<Map<String, dynamic>>> messages(String ticketId) async {
    final rows = await db
        .from('support_ticket_messages')
        .select('id, sender_id, body, created_at')
        .eq('ticket_id', ticketId)
        .order('created_at');
    final me = db.auth.currentUser?.id;
    return [
      for (final r in rows) {...Map<String, dynamic>.from(r), 'mine': r['sender_id'] == me},
    ];
  }

  Future<void> reply(String ticketId, String body) async {
    final me = db.auth.currentUser!.id;
    await db.from('support_ticket_messages').insert({
      'ticket_id': ticketId,
      'sender_id': me,
      'body': body,
    });
    await db.from('support_tickets').update({'status': 'pending'}).eq('id', ticketId);
  }

  Future<void> setTicketStatus(String ticketId, String status) async {
    final patch = <String, dynamic>{'status': status};
    if (status == 'closed') patch['closed_at'] = DateTime.now().toUtc().toIso8601String();
    await db.from('support_tickets').update(patch).eq('id', ticketId);
  }

  // ---------------------------------------------------------------------
  // تحويلات الطلاب
  // ---------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> studentTransfers(String filter) async {
    final base = db.from('student_transfers').select(
        'id, student_id, group_id, amount_egp, sender_number, sender_name, transfer_date, screenshot_path, status, decision_reason, created_at');
    final rows = filter == 'all'
        ? await base.order('created_at', ascending: false).limit(200)
        : await base.eq('status', filter).order('created_at', ascending: false).limit(200);
    final list = List<Map<String, dynamic>>.from(rows);
    final names = await _names({for (final r in list) r['student_id'] as String?});
    final groupIds = {for (final r in list) r['group_id'] as String?}.whereType<String>().toList();
    final titles = <String, String>{};
    if (groupIds.isNotEmpty) {
      final groups = await db.from('lesson_groups').select('id, title').inFilter('id', groupIds);
      for (final g in groups) {
        titles[g['id'] as String] = (g['title'] as String?) ?? '';
      }
    }
    return [
      for (final r in list)
        {
          ...r,
          'student_name': names[r['student_id']] ?? '',
          'group_title': titles[r['group_id']] ?? '',
        },
    ];
  }

  Future<void> reviewStudentTransfer({
    required String transferId,
    required String decision,
    String? reason,
  }) async {
    await db.rpc('review_student_transfer', params: {
      'p_transfer_id': transferId,
      'p_decision': decision,
      'p_reason': reason,
    });
  }

  // ---------------------------------------------------------------------
  // الناس (قراءة فقط)
  // ---------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> people() async {
    final rows = await db
        .from('profiles')
        .select('id, full_name, role, status, created_at')
        .order('created_at', ascending: false)
        .limit(200);
    return List<Map<String, dynamic>>.from(rows);
  }

  // ---------------------------------------------------------------------
  // الملفات
  // ---------------------------------------------------------------------
  /// A short-lived link to one uploaded file. The buckets are private, so the
  /// signed URL is the only way in; the admin's own policy is what allows it.
  Future<String> fileUrl(String bucket, String path) async {
    try {
      return await db.storage.from(bucket).createSignedUrl(path, 600);
    } catch (_) {
      return db.storage.from(bucket).getPublicUrl(path);
    }
  }

  Future<Map<String, String>> _names(Set<String?> ids) async {
    final wanted = ids.whereType<String>().toSet().toList();
    if (wanted.isEmpty) return const {};
    final rows = await db.from('profiles').select('id, full_name').inFilter('id', wanted);
    return {
      for (final r in rows) r['id'] as String: (r['full_name'] as String?) ?? '',
    };
  }
}

final ownerRepoProvider = Provider<OwnerRepo>((ref) => OwnerRepo(ref.watch(supabaseProvider)));

final ownerTopupsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, filter) {
  return ref.watch(ownerRepoProvider).topups(filter);
});

final ownerApprovalsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return ref.watch(ownerRepoProvider).approvals();
});

final ownerGroupsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return ref.watch(ownerRepoProvider).groups();
});

final ownerTicketsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, filter) {
  return ref.watch(ownerRepoProvider).tickets(filter);
});

final ownerTicketThreadProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, ticketId) {
  return ref.watch(ownerRepoProvider).messages(ticketId);
});

final ownerPeopleProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  return ref.watch(ownerRepoProvider).people();
});

final ownerTransfersProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, filter) {
  return ref.watch(ownerRepoProvider).studentTransfers(filter);
});
