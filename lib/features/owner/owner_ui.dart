import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import 'owner_repo.dart';

/// Everything the owner console shares: the page header, the loading/error
/// wrapper, the confirmation the money actions go through, and the one plain
/// answer a non-admin gets.
class OwnerHeader extends StatelessWidget {
  const OwnerHeader(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
          ],
        ],
      ),
    );
  }
}

/// One shape for every list in the console: a spinner while it loads, the same
/// readable error everywhere, and an empty line that says what empty means.
class OwnerAsync<T> extends StatelessWidget {
  const OwnerAsync({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
    this.empty,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(BuildContext context, T data) builder;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => ErrorView(message: friendlyError(e), onRetry: onRetry),
      data: (data) {
        final isEmpty = data is List && data.isEmpty;
        if (isEmpty && empty != null) return EmptyState(message: empty!);
        return builder(context, data);
      },
    );
  }
}

class OwnerStat extends StatelessWidget {
  const OwnerStat({super.key, required this.label, required this.value, this.tone = AppColors.primary});
  final String label;
  final String value;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: tone)),
        ],
      ),
    );
  }
}

/// Two across on a phone, more on a tablet: the desktop dashboard's row of
/// fixed-width cards is what the owner is used to, this is the same numbers.
class OwnerStatsGrid extends StatelessWidget {
  const OwnerStatsGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900 ? 4 : (width >= 520 ? 3 : 2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.9,
        children: children,
      ),
    );
  }
}

/// The bar of status filters above a list.
class OwnerFilters extends StatelessWidget {
  const OwnerFilters({super.key, required this.options, required this.value, required this.onChanged});
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(o.$2),
                selected: value == o.$1,
                onSelected: (_) => onChanged(o.$1),
              ),
            ),
        ],
      ),
    );
  }
}

/// A money or approval action goes through here first. On a laptop a mis-tap
/// costs a second; on a phone it costs a teacher's top-up.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'تأكيد',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message, style: const TextStyle(height: 1.6)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text(S.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: danger ? AppColors.danger : AppColors.primary,
            minimumSize: const Size(96, 44),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Rejections and suspensions need a reason the person will read.
Future<String?> askReason(BuildContext context, String title) async {
  final controller = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        maxLines: 3,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(labelText: 'السبب (مطلوب)'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text(S.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
  return (reason == null || reason.isEmpty) ? null : reason;
}

/// The uploaded files are in private buckets, so a signed link is minted for
/// the one file being opened and it expires in ten minutes.
Future<void> openOwnerFile(
  BuildContext context,
  WidgetRef ref, {
  required String bucket,
  required String path,
  required String label,
  bool isVideo = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final url = await ref.read(ownerRepoProvider).fileUrl(bucket, path);
    if (!context.mounted) return;
    if (isVideo) {
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened) {
        messenger.showSnackBar(const SnackBar(content: Text('مش قادر أفتح الفيديو على الجهاز ده.')));
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('الملف مش صورة أو مش قابل للعرض.'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('مش قادر أفتح الملف: ${friendlyError(e)}')));
  }
}

/// What a signed-in student or teacher sees if they reach /owner. Plain on
/// purpose: it is not an error, they are just not the owner.
class OwnerDeniedScreen extends StatelessWidget {
  const OwnerDeniedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة المالك')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 44, color: AppColors.muted),
              const SizedBox(height: 14),
              const Text(
                'الحساب ده مش حساب إدارة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
              const SizedBox(height: 8),
              const Text(
                'لو انت صاحب المنصة، سجّل دخول بحساب الإدارة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('رجوع'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
