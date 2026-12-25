import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import 'video_duration.dart';

const docKinds = <String, String>{
  'national_id_front': 'بطاقة الرقم القومي — الوجه الأمامي',
  'national_id_back': 'بطاقة الرقم القومي — الوجه الخلفي',
  'qualification': 'إثبات المؤهل الدراسي',
  'intro_video': 'فيديو ١ — بتشرح فيه درس',
  'teaching_video_2': 'فيديو ٢ — شرح إضافي (اختياري)',
  'syndicate_card': 'كارنيه النقابة (اختياري)',
  'cv': 'السيرة الذاتية (اختياري)',
};

/// Which kinds are a video. Two slots: the first is required and the second
/// is there for a teacher who wants to show a second lesson.
bool isVideoDoc(String kind) => kind == 'intro_video' || kind == 'teaching_video_2';

const docBucket = 'teacher-documents';

final myDocumentsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db
      .from('teacher_documents')
      .select('document_type, storage_path, status, national_id_expiry, rejection_reason, duration_seconds, byte_size')
      .eq('teacher_id', db.auth.currentUser!.id);
  return List<Map<String, dynamic>>.from(rows);
});

final missingDocumentsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db.rpc('teacher_missing_documents', params: {'p_teacher_id': db.auth.currentUser!.id});
  return List<String>.from(rows ?? const []);
});

/// The video's limits come from the platform's own settings, so what the app
/// shows and what the database refuses are the same three numbers.
final videoLimitsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db.rpc('teacher_video_limits');
  final row = (rows is List && rows.isNotEmpty) ? rows.first : (rows is Map ? rows : null);
  return Map<String, dynamic>.from(row as Map);
});

/// The teacher's side of the approval: the four documents the owner reviews,
/// uploaded to a private bucket, with the ID expiry and the video's length the
/// review checks.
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
    if (isVideoDoc(kind)) return _pickVideo(kind);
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

  /// Records a new clip or takes one from the device, then refuses it locally if
  /// it is longer, shorter or heavier than the platform allows. The length is
  /// read from the file itself - never guessed.
  Future<void> _pickVideo(String kind) async {
    final limits = await ref.read(videoLimitsProvider.future);
    final minSeconds = (limits['min_seconds'] as num).toInt();
    final maxSeconds = (limits['max_seconds'] as num).toInt();
    final maxBytes = (limits['max_bytes'] as num).toInt();
    if (!mounted) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('سجّل الفيديو دلوقتي'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('اختار فيديو من الجهاز'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    setState(() {
      _busyKind = kind;
      _error = null;
    });
    try {
      final picked = await ImagePicker().pickVideo(
        source: source,
        maxDuration: Duration(seconds: maxSeconds),
      );
      if (picked == null) return;
      final bytes = Uint8List.fromList(await picked.readAsBytes());
      if (bytes.length > maxBytes) {
        setState(() => _error = 'حجم الفيديو ${_mb(bytes.length)} ميجا، والحد الأقصى ${_mb(maxBytes)} ميجا.');
        return;
      }
      final seconds = await videoDurationSeconds(picked.path);
      if (seconds == null) {
        setState(() => _error = canReadVideoDuration
            ? 'مش قادر أقرأ طول الفيديو، جرّب تسجله من التطبيق تاني.'
            : 'رفع فيديو التعريف بيتم من تطبيق أندرويد.');
        return;
      }
      if (seconds < minSeconds || seconds > maxSeconds) {
        setState(() => _error =
            'طول الفيديو ${_clock(seconds)}، والمسموح من ${_clock(minSeconds)} إلى ${_clock(maxSeconds)}.');
        return;
      }

      final db = ref.read(supabaseProvider);
      final uid = db.auth.currentUser!.id;
      final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase() : 'mp4';
      final path = '$uid/$kind-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await db.storage.from(docBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '3600',
              upsert: false,
              contentType: switch (ext) {
                'mov' => 'video/quicktime',
                'webm' => 'video/webm',
                _ => 'video/mp4',
              },
            ),
          );
      await db.from('teacher_documents').upsert({
        'teacher_id': uid,
        'document_type': kind,
        'storage_path': path,
        'status': 'pending',
        'duration_seconds': seconds,
        'byte_size': bytes.length,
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
    final limits = ref.watch(videoLimitsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('أوراق الاعتماد')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const AppCard(
            child: Text(
              'قبل ما الإدارة تعتمد حسابك، لازم ترفع الأربع أوراق دي: البطاقة وجهين، إثبات المؤهل، وفيديو قصير بتشرح فيه. السيرة الذاتية وكارنيه النقابة وفيديو تاني اختياريين ومش شرط للاعتماد. الملفات بتتخزن في مكان خاص، والإدارة بس اللي بتشوفها.',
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
                    note: isVideoDoc(kind)
                        ? limits.maybeWhen(
                            data: (l) =>
                                'من ${_clock((l['min_seconds'] as num).toInt())} إلى ${_clock((l['max_seconds'] as num).toInt())} • أقصى حجم ${_mb((l['max_bytes'] as num).toInt())} ميجا',
                            orElse: () => null,
                          )
                        : null,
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

String _clock(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  if (m == 0) return '$s ثانية';
  return s == 0 ? '$m دقيقة' : '$m:${s.toString().padLeft(2, '0')} دقيقة';
}

String _mb(int bytes) {
  final mb = bytes / (1024 * 1024);
  return mb >= 10 ? mb.round().toString() : mb.toStringAsFixed(1);
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.kind,
    required this.label,
    required this.row,
    required this.busy,
    required this.onPick,
    this.note,
  });

  final String kind;
  final String label;
  final Map<String, dynamic>? row;
  final bool busy;
  final VoidCallback onPick;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final status = row?['status'] as String?;
    final uploaded = row != null;
    final rejected = status == 'rejected';
    final duration = row?['duration_seconds'] as num?;
    final size = row?['byte_size'] as num?;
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
                if (note != null)
                  Text(note!, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                if (duration != null)
                  Text('المدة ${_clock(duration.toInt())}${size == null ? '' : ' • ${_mb(size.toInt())} ميجا'}',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted)),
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
