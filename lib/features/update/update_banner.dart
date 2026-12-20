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
///
/// The download starts on its own as soon as a newer build is known, so the
/// person is not waiting on a button: they see progress, then one install tap.
/// Android's own installer screen still appears after that tap - the app says
/// so instead of pretending it can install silently.
class UpdateBanner extends ConsumerStatefulWidget {
  const UpdateBanner({super.key});

  @override
  ConsumerState<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends ConsumerState<UpdateBanner> {
  double? _progress;
  String? _path;
  String? _error;
  bool _downloading = false;
  bool _started = false;

  Future<void> _download(UpdateInfo info) async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _error = null;
      _path = null;
      _progress = 0;
    });
    try {
      final path = await Updater().download(info, onProgress: (p) {
        if (mounted) setState(() => _progress = p.clamp(0, 1));
      });
      if (mounted) setState(() => _path = path);
    } on UpdateException catch (e) {
      if (mounted) setState(() => _error = e.messageAr);
    } catch (_) {
      if (mounted) setState(() => _error = 'مش قادر أنزّل التحديث. التطبيق شغال عادي.');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _install() async {
    final path = _path;
    if (path == null) return;
    setState(() => _error = null);
    try {
      final allowed = await Installer.canInstallPackages();
      if (!allowed) {
        await Installer.requestInstallPermission();
        if (mounted) {
          setState(() => _error = 'سماح التثبيت: فعّل الخيار في الشاشة اللي فتحت، وبعدها اضغط تثبيت تاني.');
        }
        return;
      }
      await Installer.install(path);
      if (mounted) setState(() => _error = 'المثبّت اتفتح. كمّل التثبيت من الشاشة.');
    } on UpdateException catch (e) {
      if (mounted) setState(() => _error = e.messageAr);
    } catch (_) {
      if (mounted) setState(() => _error = 'مش قادر أفتح مثبّت أندرويد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(updateProvider).valueOrNull;
    if (info == null) return const SizedBox.shrink();

    // download as soon as the update is known, once per launch
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _download(info);
      });
    }

    final ready = _path != null;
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
                Icon(ready ? Icons.download_done : Icons.system_update_alt,
                    size: 20, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ready ? 'التحديث جاهز (${info.version})' : 'فيه تحديث جديد (${info.version})',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                if (ready)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _install,
                    child: const Text('تثبيت'),
                  )
                else if (_error != null && !_downloading)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => _download(info),
                    child: const Text('جرّب تاني'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              ready
                  ? 'دوس تثبيت، وأندرويد هيفتح شاشة التثبيت بتاعته. أول مرة بس هيسألك تسمح بالتثبيت من ${S.appName}.'
                  : 'بينزّل في الخلفية. أول مرة بس أندرويد هيسألك تسمح بالتثبيت من ${S.appName}.',
              style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.5),
            ),
            if (_downloading) ...[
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
