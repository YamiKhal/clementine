import 'dart:io';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../services/updater.dart';
import '../theme.dart';

/// Little pill on top of every tab when a new version is out.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Updater.instance,
        builder: (context, _) {
          final rel = Updater.instance.available;
          return AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            child: rel == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Material(
                      color: C.brown,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => showUpdateSheet(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(children: [
                            const Text('✨', style: TextStyle(fontSize: 16)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tx('Clementine ${rel.version} is ready — tap to update',
                                    'كليمنتين ${rel.version} جاهز — اضغط للتحديث'),
                                style: const TextStyle(
                                    color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ),
                            Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                                color: Colors.white),
                          ]),
                        ),
                      ),
                    ),
                  ),
          );
        },
      );
}

Future<void> showUpdateSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _UpdateSheet(),
    );

class _UpdateSheet extends StatelessWidget {
  const _UpdateSheet();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Updater.instance,
        builder: (context, _) {
          final u = Updater.instance;
          final rel = u.available;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    rel == null
                        ? tx('You\'re up to date 🍊', 'عندك آخر نسخة 🍊')
                        : tx('Clementine ${rel.version} ✨', 'كليمنتين ${rel.version} ✨'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(tx('You have ${u.current}', 'عندك ${u.current}'), style: mutedStyle),
                  if (rel != null && rel.notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: Colors.white, borderRadius: BorderRadius.circular(18)),
                        child: SingleChildScrollView(
                          child: Text(rel.notes, style: const TextStyle(height: 1.45)),
                        ),
                      ),
                    ),
                  ],
                  if (u.error != null) ...[
                    const SizedBox(height: 10),
                    Text(u.error!,
                        style: const TextStyle(color: C.blush, fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 16),
                  if (u.busy) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (u.progress ?? 0) > 0 ? u.progress : null,
                        minHeight: 10,
                        backgroundColor: C.latte,
                        color: C.brown,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(tx('Downloading…', 'عم ننزّل…'),
                        textAlign: TextAlign.center, style: mutedStyle),
                  ] else if (rel != null)
                    FilledButton.icon(
                      onPressed: u.install,
                      icon: const Icon(Icons.system_update_alt_rounded),
                      label: Text(Platform.isWindows
                          ? tx('Update & restart', 'حدّث وأعد التشغيل')
                          : tx('Update now', 'حدّث هلأ')),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () => u.check(force: true),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(tx('Check again', 'تحقق مرة تانية')),
                    ),
                ],
              ),
            ),
          );
        },
      );
}
