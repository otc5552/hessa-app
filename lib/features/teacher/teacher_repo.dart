import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TeacherRepo {
  TeacherRepo(this.db);
  final SupabaseClient db;

  String get _uid => db.auth.currentUser!.id;

  Future<Map<String, dynamic>?> creditAccount() async {
    final rows = await db
        .from('teacher_credit_accounts')
        .select('total_credited, available_balance, held_balance, collected_balance')
        .eq('teacher_id', _uid)
        .limit(1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, dynamic>>> myGroups() async {
    final rows = await db
        .from('lesson_groups')
        .select('id, title, status, starts_at, ends_at, student_price_egp, max_students, booked_seats, '
            'subjects(name_ar), educational_stages(name_ar), grades(name_ar)')
        .eq('teacher_id', _uid)
        .order('starts_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> walletMethods() async {
    final rows = await db
        .from('teacher_wallet_methods')
        .select('id, provider, account_number, account_holder_name, status, is_primary, created_at')
        .eq('teacher_id', _uid)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> addWalletMethod({
    required String provider,
    required String number,
    required String holder,
  }) async {
    await db.from('teacher_wallet_methods').insert({
      'teacher_id': _uid,
      'provider': provider,
      'account_type': 'personal',
      'account_number': number.trim(),
      'account_holder_name': holder.trim(),
      'status': 'pending',
    });
  }

  Future<List<Map<String, dynamic>>> myTopups() async {
    final rows = await db
        .from('teacher_topups')
        .select('id, topup_number, amount_egp, status, submitted_at, decision_reason, approved_amount_egp')
        .eq('teacher_id', _uid)
        .order('submitted_at', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> myCharges() async {
    final rows = await db
        .from('platform_commissions')
        .select('id, group_id, amount_egp, status, collected_at')
        .eq('teacher_id', _uid)
        .order('collected_at', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Uploads the receipt to the `receipts` bucket and returns (path, sha256).
  /// The database stores only the path and the hash; the image never goes
  /// through the SQL API.
  Future<({String path, String sha})> uploadReceipt(Uint8List bytes, String ext) async {
    final sha = sha256.convert(bytes).toString();
    final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await db.storage.from('receipts').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
        );
    return (path: path, sha: sha);
  }

  Future<void> submitTopUp({
    required num amount,
    required String provider,
    required String sendingNumber,
    required DateTime transferDate,
    required String receiptPath,
    required String receiptSha,
  }) async {
    await db.rpc('submit_topup', params: {
      'p_amount_egp': amount,
      'p_payer_provider': provider,
      'p_payer_account': sendingNumber.trim(),
      'p_transfer_date': transferDate.toIso8601String().substring(0, 10),
      'p_receipt_path': receiptPath,
      'p_receipt_sha256': receiptSha,
      'p_receiving_account_id': null,
    });
  }

  Future<Map<String, dynamic>> createGroup({
    required String title,
    required String description,
    required String subjectId,
    required String stageId,
    required String gradeId,
    required DateTime startsAt,
    required int durationMinutes,
    required int priceEgp,
    required int seats,
  }) async {
    final inserted = await db
        .from('lesson_groups')
        .insert({
          'teacher_id': _uid,
          'subject_id': subjectId,
          'stage_id': stageId,
          'grade_id': gradeId,
          'title': title.trim(),
          'description': description.trim(),
          'starts_at': startsAt.toUtc().toIso8601String(),
          'ends_at': startsAt.add(Duration(minutes: durationMinutes)).toUtc().toIso8601String(),
          'duration_minutes': durationMinutes,
          'student_price_egp': priceEgp,
          'max_students': seats,
          'status': 'draft',
        })
        .select('id')
        .single();
    final groupId = inserted['id'] as String;
    await db.rpc('publish_group', params: {'p_group_id': groupId});
    return {'id': groupId};
  }
}
