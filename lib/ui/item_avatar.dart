import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/emoji.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';

/// Pantry item picture: own photo → picked preset icon → automatic emoji.
class ItemAvatar extends StatelessWidget {
  const ItemAvatar(this.item, {super.key, this.size = 42});
  final PantryItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = item.photo;
    if (photo != null) {
      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: RepoImage(photo, cacheWidth: (size * 3).round()),
        ),
      );
    }
    return Bubble(item.icon ?? emojiFor(item.name), size: size);
  }
}

/// Preset pictures: common containers and staples.
const presetIcons = <String>[
  // containers
  '🥫', '🫙', '🍶', '🧴', '🍾', '🧃', '🥛', '🧂', '📦', '🛍️', '🧺', '🍱',
  // staples
  '🍚', '🌾', '🍝', '🍞', '🥚', '🧀', '🧈', '🍯', '🫒', '☕', '🍵', '🍫',
  // produce
  '🍅', '🥔', '🧅', '🧄', '🥕', '🥒', '🥬', '🍋', '🍎', '🍌', '🍊', '🍇',
  // fridge & freezer
  '🍗', '🥩', '🐟', '🦐', '🥓', '🌭', '🍦', '🧊', '🥟', '🍕', '🥙', '🌶️',
  // herbs, nuts, sweets
  '🌿', '🫘', '🥜', '🌰', '🍪', '🍰', '🍬', '🥤', '💧', '🧻', '🧼', '🧽',
];

/// Bottom sheet: pick a preset icon, take/choose a photo, or go back to auto.
/// Returns (icon, photo) or null when cancelled.
Future<({String? icon, String? photo})?> pickItemPicture(BuildContext context, PantryItem p) =>
    showModalBottomSheet<({String? icon, String? photo})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tx('Picture', 'الصورة'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final x = await _pick(ctx, 'pantry:${p.id}');
                      if (x == null || !ctx.mounted) return;
                      final path = await store.addPhoto(x);
                      if (ctx.mounted) Navigator.pop(ctx, (icon: null, photo: path));
                    },
                    icon: const Icon(Icons.add_a_photo_rounded),
                    label: Text(tx('Photo', 'صورة')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(ctx, (icon: null, photo: null)),
                    icon: Text(emojiFor(p.name)),
                    label: Text(tx('Automatic', 'تلقائي')),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              Flexible(
                child: GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 6,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [
                    for (final e in presetIcons)
                      Material(
                        color: p.icon == e ? C.brown : Colors.white,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.pop(ctx, (icon: e, photo: null)),
                          child: Center(child: Text(e, style: const TextStyle(fontSize: 24))),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

Future<XFile?> _pick(BuildContext context, String owner) async {
  final picker = ImagePicker();
  if (!Platform.isAndroid) return picker.pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 80);
  final src = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Text('📸', style: TextStyle(fontSize: 22)),
          title: Text(tx('Take a photo', 'صوّر'), style: bold),
          onTap: () => Navigator.pop(ctx, ImageSource.camera),
        ),
        ListTile(
          leading: const Text('🖼️', style: TextStyle(fontSize: 22)),
          title: Text(tx('From gallery', 'من المعرض'), style: bold),
          onTap: () => Navigator.pop(ctx, ImageSource.gallery),
        ),
      ]),
    ),
  );
  if (src == null) return null;
  return pickWithRecovery(src, owner, maxWidth: 800);
}

/// Android may close Clementine while the camera app is open (low memory).
/// We note who the photo is for, so [recoverLostPhoto] can attach it after
/// the restart instead of losing it.
Future<XFile?> pickWithRecovery(ImageSource src, String owner, {double maxWidth = 1600}) async {
  final prefs = await SharedPreferences.getInstance();
  if (src == ImageSource.camera) await prefs.setString('pendingPhoto', owner);
  try {
    return await ImagePicker().pickImage(source: src, maxWidth: maxWidth, imageQuality: 82);
  } finally {
    await prefs.remove('pendingPhoto');
  }
}

/// Called at start-up (Android): finishes a photo that was taken while the
/// app had been closed in the background.
Future<void> recoverLostPhoto() async {
  if (!Platform.isAndroid) return;
  try {
    final lost = await ImagePicker().retrieveLostData();
    final prefs = await SharedPreferences.getInstance();
    final owner = prefs.getString('pendingPhoto');
    await prefs.remove('pendingPhoto');
    final file = lost.file;
    if (lost.isEmpty || file == null || owner == null) return;
    final path = await store.addPhoto(file);
    final (kind, id) = (owner.split(':').first, owner.split(':').last);
    if (kind == 'pantry') {
      final item = store.pantry.get(id);
      if (item == null) return;
      item
        ..photo = path
        ..icon = null;
      store.savePantry(item);
      toast('📸 ${tx('Photo added to', 'انضافت الصورة لـ')} ${item.label}');
    } else if (kind == 'recipe') {
      final r = store.recipe(id);
      if (r == null) return;
      r.photos.add(path);
      store.saveRecipe(r);
      toast('📸 ${tx('Photo added to', 'انضافت الصورة لـ')} ${r.label}');
    }
  } catch (_) {}
}
