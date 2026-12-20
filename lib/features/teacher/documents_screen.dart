import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';

const docKinds = <String, String>{
  'national_id_front': 'بطاقة الرقم القومي — الوجه الأمامي',
  'national_id_back': 'بطاقة الرقم القومي — الوجه الخلفي',
  'qualification': 'إثبات المؤهل',
  'cv': 'السيرة الذاتية',
};

const docBucket = 'teacher-documents';

final myDocumentsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db
      .from('teacher_documents')
      .select('document_type, storage_path, status, national_id_expiry, rejection_reason')
      .eq('teacher_id', db.auth.currentUser!.id);
  return List<Map<String, dynamic>>.from(rows);
});

final missingDocumentsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db.rpc('teacher_missing_documents', params: {'p_teacher_id': db.auth.currentUser!.id});
  return List<String>.from(rows ?? const []);
});

/// The teacher's side of the approval: the four documents the owner reviews,
/// uploaded to a private bucket, with the ID expiry the review checks.
class TeacherDocumentsScreen extends ConsumerStatefulWidget {
  const TeacherDocumentsScreen({super.key});

  @override
  ConsumerState<TeacherDocumentsScreen> createState() => _TeacherDocumentsScreenState();
}

class _TeacherDocumentsScreenState extends ConsumerState<TeacherDocumentsScreen> {
  String? _busyKind;
  String? _error;
  DateTime? _expiry;

  Future<void> _pick(String kind) async {
    setState(() {
      _busyKind = kind;
      _error = null;
    });
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (picked == null) return;
      final bytes = Uint8List.fromList(await picked.readAsBytes());
      final db = ref.read(supabaseProvider);
      final uid = db.auth.currentUser!.id;
      final ext = picked.name.split('.').last.toLowerCase();
      final path = '$uid/$kind-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await db.storage.from(docBucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
          );
      await db.from('teacher_documents').upsert({
        'teacher_id': uid,
        'document_type': kind,
        'storage_path': path,
        'status': 'pending',
        if (kind.startsWith('national_id') && _expiry != null)
          'national_id_expiry': _expiry!.toIso8601String().substring(0, 10),
      }, onConflict: 'teacher_id,document_type');
      ref.invalidate(myDocumentsProvider);
      ref.invalidate(missingDocumentsProvider);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busyKind = null);
    }
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now.add(const Duration(days: 365 * 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 20)),
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(myDocumentsProvider);
    final missing = ref.watch(missingDocumentsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('أوراق الاعتماد')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const AppCard(
            child: Text(
              'قبل ما الإدارة تعتمد حسابك، لازم ترفع الأربع أوراق دي. الملفات بتتخزن في مكان خاص، والإدارة بس اللي بتشوفها.',
              style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
            ),
          ),
          const SizedBox(height: 10),
          missing.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (list) => list.isEmpty
                ? const AppCard(
                    child: Row(children: [
                      Icon(Icons.check_circle, color: AppColors.success, size: 18),
                      SizedBox(width: 8),
                      Text('كل الأوراق مرفوعة. استنى مراجعة الإدارة.', style: TextStyle(fontSize: 13)),
                    ]),
                  )
                : AppCard(
                    child: Text('ناقص: ${list.map((k) => docKinds[k] ?? k).join('، ')}',
                        style: const TextStyle(fontSize: 13, color: AppColors.warn)),
                  ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickExpiry,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'تاريخ انتهاء البطاقة (سارية)'),
              child: Text(_expiry == null ? 'اختار التاريخ' : fmtDate(_expiry!)),
            ),
          ),
          const SizedBox(height: 12),
          docs.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
            error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(myDocumentsProvider)),
            data: (rows) => Column(
              children: [
                for (final kind in docKinds.keys)
                  _DocTile(
                    kind: kind,
                    label: docKinds[kind]!,
                    row: rows.where((r) => r['document_type'] == kind).cast<Map<String, dynamic>?>().firstWhere(
                          (r) => r != null,
                          orElse: () => null,
                        ),
                    busy: _busyKind == kind,
                    onPick: () => _pick(kind),
                  ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
          const SizedBox(height: 8),
          Text(S.documentsNote, style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.6)),
        ],
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.kind,
    required this.label,
    required this.row,
    required this.busy,
    required this.onPick,
  });

  final String kind;
  final String label;
  final Map<String, dynamic>? row;
  final bool busy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final status = row?['status'] as String?;
    final uploaded = row != null;
    final rejected = status == 'rejected';
    return AppCard(
      child: Row(
        children: [
          Icon(
            uploaded ? (rejected ? Icons.error_outline : Icons.check_circle_outline) : Icons.upload_file,
            color: uploaded ? (rejected ? AppColors.danger : AppColors.success) : AppColors.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                if (rejected)
                  Text('مرفوض: ${row?['rejection_reason'] ?? 'راجع الإدارة'}',
                      style: const TextStyle(fontSize: 11, color: AppColors.danger)),
                if (kind.startsWith('national_id') && row?['national_id_expiry'] != null)
                  Text('تنتهي ${row!['national_id_expiry']}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ),
          ),
          if (busy)
            const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            TextButton(onPressed: onPick, child: Text(uploaded ? 'استبدال' : 'رفع')),
        ],
      ),
    );
  }
}
