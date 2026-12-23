import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import 'reports_repo.dart';

/// بلاغ: a student about a teacher, or a teacher about a student.
///
/// The screen only collects the three things the database needs: who it is
/// about, what happened, and the details in the reporter's own words. The
/// reporter and their role are never chosen here; the database reads them from
/// the signed-in account.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _details = TextEditingController();
  String? _subjectId;
  String? _kind;
  bool _busy = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit(String myRole) async {
    final details = _details.text.trim();
    if (_subjectId == null) {
      _toast('اختار الشخص اللي البلاغ عنه.');
      return;
    }
    if (_kind == null) {
      _toast('اختار نوع المشكلة.');
      return;
    }
    if (details.length < 10) {
      _toast('اكتب تفاصيل أكتر شوية (١٠ حروف على الأقل).');
      return;
    }
    setState(() => _busy = true);
    try {
      final people = ref.read(reportablePeopleProvider).valueOrNull ?? const [];
      final person = people.firstWhere(
        (p) => p['id'] == _subjectId,
        orElse: () => const <String, dynamic>{},
      );
      await ref.read(reportsRepoProvider).submit(
            subjectId: _subjectId!,
            kind: _kind!,
            details: details,
            groupId: person['group_id'] as String?,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _toast('فشل الإرسال: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider);
    final role = profile.valueOrNull?['role'] as String?;
    final people = ref.watch(reportablePeopleProvider);
    final other = role == 'teacher' ? 'طالب' : 'معلم';

    return Scaffold(
      appBar: AppBar(title: const Text('بلاغ')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const Text(
            'البلاغ بيوصل لإدارة المنصة، ومحدش بيتعاقب تلقائيًا. اكتب اللي حصل بصراحة، '
            'والإدارة هتراجع وتقرر.',
            style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('البلاغ عن $other',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                people.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => ErrorView(
                    message: friendlyError(e),
                    onRetry: () => ref.invalidate(reportablePeopleProvider),
                  ),
                  data: (list) {
                    if (list.isEmpty) {
                      return Text(
                        role == 'teacher'
                            ? 'مفيش طلاب في مجموعاتك لسه.'
                            : 'مفيش معلمين في حجوزاتك لسه.',
                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
                      );
                    }
                    return DropdownButtonFormField<String>(
                      initialValue: _subjectId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'اختار الشخص',
                      ),
                      items: [
                        for (final p in list)
                          DropdownMenuItem(
                            value: p['id'] as String,
                            child: Text(
                              '${p['name'] ?? p['id']}${p['group_title'] == null ? '' : ' • ${p['group_title']}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _subjectId = v),
                    );
                  },
                ),
                const SizedBox(height: 14),
                const Text('المشكلة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in reportKinds.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: _kind == entry.key,
                        onSelected: (_) => setState(() => _kind = entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _details,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 800,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'التفاصيل',
                    hintText: 'إيه اللي حصل، وامتى، وفي أي مجموعة',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _busy || people.valueOrNull == null || (people.valueOrNull?.isEmpty ?? true)
                ? null
                : () => _submit(role ?? 'student'),
            child: _busy
                ? const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('إرسال البلاغ'),
          ),
        ],
      ),
    );
  }
}
