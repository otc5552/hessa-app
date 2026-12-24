import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'strings.dart';

final _money = NumberFormat('#,##0', 'en');
final _dateTime = DateFormat('EEEE d MMM', 'ar');
final _date = DateFormat('d MMM yyyy', 'ar');

/// One convention across the whole app: Western digits and a 12-hour clock,
/// so a price, a date and a timestamp never mix numeral systems.
final _arabicIndic = RegExp('[\u0660-\u0669]');

String _latin(String s) => s.replaceAllMapped(
    _arabicIndic, (m) => '${m[0]!.codeUnitAt(0) - 0x0660}');

String egp(num? v) => '${_money.format(v ?? 0)} ${S.egp}';
String fmtInt(num? v) => _money.format(v ?? 0);

String fmtTime(DateTime d) {
  final l = d.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final m = l.minute.toString().padLeft(2, '0');
  return '$h:$m ${l.hour < 12 ? 'ص' : 'م'}';
}

String fmtDateTime(DateTime d) => '${_latin(_dateTime.format(d.toLocal()))} • ${fmtTime(d)}';
String fmtDate(DateTime d) => _latin(_date.format(d.toLocal()));

DateTime? parseTs(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

/// Small pill used for every status in the product, so a teacher's wallet,
/// a group and a top-up all read the same way.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});
  final String label;
  final ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      ChipTone.success => (const Color(0xFFE6F4EA), AppColors.success),
      ChipTone.warn => (const Color(0xFFFFF4DB), AppColors.warn),
      ChipTone.danger => (const Color(0xFFFDE7E5), AppColors.danger),
      ChipTone.neutral => (const Color(0xFFEEF1EE), AppColors.muted),
      ChipTone.info => (const Color(0xFFE7F0EE), AppColors.primary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

enum ChipTone { success, warn, danger, neutral, info }

ChipTone toneForStatus(String? s) => switch (s) {
      'approved' || 'active' || 'confirmed' || 'published' || 'full' => ChipTone.success,
      'pending' || 'submitted' || 'under_review' || 'draft' || 'filling' || 'pending_review' =>
        ChipTone.warn,
      'rejected' || 'suspended' || 'cancelled' || 'closed' => ChipTone.danger,
      'open' => ChipTone.info,
      'pending' => ChipTone.warn,
      'resolved' => ChipTone.success,
      _ => ChipTone.neutral,
    };

String statusLabel(String? s) => switch (s) {
      'approved' => S.approved,
      'active' => S.accountActive,
      'pending' || 'pending_review' => S.pendingReview,
      'submitted' => S.submitted,
      'under_review' => S.pendingReview,
      'rejected' => S.rejected,
      'resubmission_required' => S.resubmission,
      'confirmed' => 'مؤكد',
      'cancelled' => 'ملغي',
      'completed' => 'مكتمل',
      'draft' => 'مسودة',
      'published' => 'منشورة',
      'filling' => 'بتتملي',
      'full' => S.full,
      'open' => 'مفتوح',
      'pending' => 'قيد المعالجة',
      'resolved' => 'تم الحل',
      'closed' => 'مقفول',
      'in_progress' => 'جارية',
      'suspended' => 'موقوف',
      _ => s ?? '—',
    };

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: [
          Text(title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const Spacer(),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    // A Container with a decoration is not a Material, so a ListTile inside it
    // (the profile menu, the documents list) paints its background and its ink
    // on nothing and Flutter asserts that they may be invisible. The Material
    // below gives those tiles a surface without changing how the card looks.
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(16),
        child: onTap == null
            ? content
            : InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: content),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          Icon(icon, size: 40, color: AppColors.muted),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
        ],
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFDE7E5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: AppColors.danger),
                const SizedBox(width: 10),
                Expanded(child: Text(message, style: const TextStyle(color: AppColors.danger))),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text(S.retry)),
          ],
        ],
      ),
    );
  }
}

/// Turns a raw Postgres/PostgREST error into something a user can act on.
String friendlyError(Object e) {
  final raw = e.toString();
  if (raw.contains('insufficient_credit')) return S.needCredit;
  if (raw.contains('wallet_not_approved')) return S.noWallet;
  if (raw.contains('teacher_not_approved')) return 'حساب المعلم لم يُعتمد بعد.';
  if (raw.contains('group_full')) return 'المجموعة اكتملت، جرّب مجموعة تانية.';
  if (raw.contains('already_booked')) return 'أنت محجوز في المجموعة دي بالفعل.';
  if (raw.contains('group_has_students')) return 'المجموعة فيها طلاب، لازم الإدارة تلغيها.';
  if (raw.contains('not_allowed')) return 'الإجراء ده مش مسموح لحسابك.';
  if (raw.contains('topup_below_minimum')) return 'الحد الأدنى للشحن ٤٠ جنيه.';
  if (raw.contains('reason_required')) return 'اكتب السبب أولًا.';
  if (raw.contains('Invalid login credentials')) return 'البريد أو كلمة المرور غير صحيحة.';
  if (raw.contains('account_pending')) return 'حسابك مستني موافقة الإدارة. هتقدر تستخدم التطبيق بعد الموافقة.';
  if (raw.contains('documents_missing')) return 'فيه مستندات ناقصة للمعلم، لازم تتوفر قبل الاعتماد.';
  if (raw.contains('national_id_expired')) return 'البطاقة منتهية، ارفع بطاقة سارية.';
  // Postgres check constraints arrive as 23514 with the constraint name in the
  // message. The app has to say what they mean instead of showing the code.
  if (raw.contains('23514') || raw.contains('violates check constraint')) {
    if (raw.contains('lesson_groups_price_range')) {
      return 'السعر لازم يكون بين 50 و1500 جنيه.';
    }
    if (raw.contains('teacher_topups_receipt_sha_format')) {
      return 'صورة الإيصال مش مقروءة، ارفعها تاني.';
    }
    return 'البيانات مش مطابقة لقواعد المنصة. راجع الحقول وجرّب تاني.';
  }
  if (raw.contains('23505')) return 'البيانات دي مسجّلة قبل كده.';
  if (raw.contains('23503')) return 'مش ممكن العملية لأن في بيانات مرتبطة بيها.';
  if (raw.contains('23502')) return 'في حقل مطلوب فاضي.';
  if (raw.contains('22P02')) return 'قيمة غير صحيحة في أحد الحقول.';
  if (raw.contains('42501')) return 'مالكش صلاحية للعملية دي.';
  if (raw.contains('User already registered')) return 'البريد مسجّل بالفعل، سجّل الدخول.';
  if (raw.contains('SocketException') || raw.contains('Failed host lookup')) {
    return 'مش قادر أوصل للسيرفر. اتأكد من الاتصال.';
  }
  return raw.length > 180 ? '${raw.substring(0, 180)}…' : raw;
}

class SeatsRow extends StatelessWidget {
  const SeatsRow({super.key, required this.booked, required this.cap});
  final int booked;
  final int cap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < cap; i++)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Icon(
              i < booked ? Icons.person : Icons.person_outline,
              size: 18,
              color: i < booked ? AppColors.primary : AppColors.line,
            ),
          ),
        const SizedBox(width: 6),
        Text('$booked/$cap', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ],
    );
  }
}
