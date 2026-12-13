import 'dart:io';

import 'package:flutter/material.dart';

import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';

/// White rounded card with a soft brown shadow.
class Soft extends StatelessWidget {
  const Soft({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.radius = 22,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          BoxShadow(
            color: C.brown.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: color,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          onSecondaryTap: onLongPress, // right-click on desktop
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class Header extends StatelessWidget {
  const Header(this.title, {super.key, this.emoji, this.subtitle, this.actions = const []});

  final String title;
  final String? emoji;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
        child: Row(
          children: [
            if (emoji != null) ...[
              Text(emoji!, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w900, color: C.cocoa),
                  ),
                  if (subtitle != null) Text(subtitle!, style: mutedStyle),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class Bubble extends StatelessWidget {
  const Bubble(this.emoji, {super.key, this.size = 44, this.color = C.latte});
  final String emoji;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.bg = C.latte, this.fg = C.cocoa});
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.emoji, required this.title, this.subtitle, this.action});
  final String emoji;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 56)),
              const SizedBox(height: 10),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(subtitle!, textAlign: TextAlign.center, style: mutedStyle),
                ),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      );
}

/// Pill-shaped choice chip in brown & white.
Widget cuteChip(String label, {required bool selected, required VoidCallback onTap}) =>
    Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: C.brown,
        backgroundColor: Colors.white,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          fontWeight: FontWeight.w800,
          color: selected ? Colors.white : C.cocoa,
        ),
      ),
    );

class ChipRow extends StatelessWidget {
  const ChipRow(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: children,
        ),
      );
}

class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.suffix = '',
    this.minValue = 1,
  });
  final int value;
  final ValueChanged<int> onChanged;
  final String suffix;
  final int minValue;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: value > minValue ? () => onChanged(value - 1) : null,
              icon: const Icon(Icons.remove_rounded),
            ),
            Text('$value$suffix', style: bold),
            IconButton(
              onPressed: () => onChanged(value + 1),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
      );
}

/// − 🍽 2 servings + with ½ steps (½, 1, 1½, 2, 3, 4…).
class ServingsStepper extends StatelessWidget {
  const ServingsStepper({super.key, required this.value, required this.onChanged, this.big = false});
  final double value;
  final ValueChanged<double> onChanged;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final label = fmtServings(value);
    final text = value == 1 ? tx('1 serving', 'حصة وحدة') : tx('$label servings', '$label حصص');
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: tx('Fewer', 'أقل'),
          onPressed: value > 0.5 ? () => onChanged(servingsStep(value, up: false)) : null,
          icon: const Icon(Icons.remove_rounded),
        ),
        Text('🍽 $text', style: bold.copyWith(fontSize: big ? 16 : null)),
        IconButton(
          tooltip: tx('More', 'أكتر'),
          onPressed: value < 99 ? () => onChanged(servingsStep(value, up: true)) : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ]),
    );
  }
}

/// Photo stored in the GitHub repo, cached on device.
class RepoImage extends StatefulWidget {
  const RepoImage(this.path, {super.key, this.fit = BoxFit.cover, this.cacheWidth});
  final String path;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  State<RepoImage> createState() => _RepoImageState();
}

class _RepoImageState extends State<RepoImage> {
  late Future<File?> _file = store.imageFile(widget.path);

  @override
  void didUpdateWidget(RepoImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _file = store.imageFile(widget.path);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<File?>(
        future: _file,
        builder: (context, snap) {
          final f = snap.data;
          if (f == null) {
            return Container(
              color: C.latte,
              alignment: Alignment.center,
              child: snap.connectionState == ConnectionState.waiting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: C.tan))
                  : const Icon(Icons.image_not_supported_outlined, color: C.muted),
            );
          }
          return Image.file(
            f,
            fit: widget.fit,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: widget.cacheWidth,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => Container(color: C.latte),
          );
        },
      );
}

/// First photo of a recipe, or its emoji on latte.
class RecipeCover extends StatelessWidget {
  const RecipeCover(this.recipe, {super.key, this.cacheWidth = 600, this.emojiSize = 48});
  final Recipe recipe;
  final int cacheWidth;
  final double emojiSize;

  @override
  Widget build(BuildContext context) => recipe.photos.isNotEmpty
      ? RepoImage(recipe.photos.first, cacheWidth: cacheWidth)
      : Container(
          color: C.latte,
          alignment: Alignment.center,
          child: Text(recipe.icon, style: TextStyle(fontSize: emojiSize)),
        );
}

class RecipeThumb extends StatelessWidget {
  const RecipeThumb(this.recipe, {super.key, this.size = 56});
  final Recipe recipe;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.3),
        child: SizedBox(
          width: size,
          height: size,
          child: RecipeCover(recipe, cacheWidth: (size * 3).round(), emojiSize: size * 0.5),
        ),
      );
}

/// Cloud icon in headers: shows sync state, tap to sync.
class SyncBadge extends StatelessWidget {
  const SyncBadge({super.key});

  /// A plain "sync now" button (no endless spinner). Background syncs stay
  /// silent; a manual tap reports the result.
  @override
  Widget build(BuildContext context) {
    final err = store.syncError;
    final offline = err != null && !store.online;
    return IconButton(
      tooltip: err ?? tx('Sync now', 'زامن هلأ'),
      onPressed: store.syncing
          ? null
          : () async {
              await store.sync();
              toast(store.syncError ?? tx('Up to date ✓', 'كل شي محدّث ✓'));
            },
      icon: Icon(
        offline ? Icons.cloud_off_rounded : Icons.sync_rounded,
        color: err == null ? C.muted : C.blush,
      ),
    );
  }
}

Future<DateTime?> pickDay(BuildContext context, DateTime initial) => showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

Future<bool> confirm(BuildContext context, String title, {String? action}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.cream,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tx('Cancel', 'إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action ?? tx('Yes', 'نعم'))),
      ],
    ),
  );
  return ok ?? false;
}

/// Disposes controllers of a dialog/sheet once it has finished animating
/// away (disposing right after `await showDialog` breaks the closing frames).
void disposeLater(Iterable<ChangeNotifier> controllers) =>
    Future.delayed(const Duration(milliseconds: 600), () {
      for (final c in controllers) {
        c.dispose();
      }
    });
