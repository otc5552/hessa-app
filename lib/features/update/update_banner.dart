import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/updater.dart';

/// Checked once per launch; a failure is silence, never a blocked screen.
final updateProvider = FutureProvider<UpdateInfo?>((ref) async {
  final info = await Updater().check();
  return info;
});

/// The banner a student or teacher actually sees, at the top of the home list.
/// It is absent when there is nothing new or when GitHub could not be reached.
class UpdateBanner extends ConsumerStatefulWidget {
  const UpdateBanner({super.key});

  @override
  ConsumerState<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends ConsumerState<UpdateBanner> {
  double? _progress;
  String? _error;
  bool _busy = false;

  Future<void> _update(UpdateInfo info) async {
    setState(() {
      _busy = true;
      _error = null;
      _progress = 0;
    });
    try {
      final path = await Updater().download(info, onProgress: (p) {
        if (mounted) setState(() => _progress = p.clamp(0, 1));
      });
      final allowed = await Installer.canInstallPackages();
      if (!allowed) {
        // One-time permission: take the user straight to the switch, then tell
        // them what to do next instead of leaving a dead button.
        await Installer.requestInstallPermission();
        if (mounted) {
          setState(() => _error = 'سماح التثبيت: فعّل الخيار في الشاشة اللي فتحت، وبعدها اضغط تحديث تاني.');
        }
        return;
      }
      await Installer.install(path);
      if (mounted) setState(() => _error = 'المثبّت اتفتح. كمّل التثبيت من الشاشة.');
    } on UpdateException catch (e) {
      if (mounted) setState(() => _error = e.messageAr);
    } catch (_) {
      if (mounted) setState(() => _error = 'التحديث مش ماشي حاليًا. التطبيق شغال عادي.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(updateProvider).valueOrNull;
    if (info == null) return const SizedBox.shrink();
    final pct = _progress == null ? null : (_progress! * 100).round();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFE7F0EE),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary.withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.system_update_alt, size: 20, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('فيه تحديث جديد (${info.version})',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ),
                if (!_busy)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _update(info),
                    child: const Text('تحديث'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'التطبيق مش على Google Play، فأول مرة أندرويد هيسألك تسمح بالتثبيت من ${S.appName} مرة واحدة.',
              style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.5),
            ),
            if (_busy) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 4),
              Text(pct == null ? 'بينزّل…' : 'بينزّل… $pct%',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
            ],
          ],
        ),
      ),
    );
  }
}
