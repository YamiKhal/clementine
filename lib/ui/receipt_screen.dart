import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../core/emoji.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../services/receipt.dart';
import '../theme.dart';
import 'item_avatar.dart';
import 'kit.dart';

/// On-device receipt reading (ML Kit) is Android-only.
bool get canScanReceipt => Platform.isAndroid;

class _Row {
  _Row(this.item, this.match) : newName = ReceiptParser.cleanName(item.name);
  final ReceiptItem item;
  PantryItem? match;
  String newName;
  bool on = true;
}

/// 🧾 Photo of a receipt → products into the pantry.
Future<void> scanReceipt(BuildContext context) async {
  final src = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Text('📸', style: TextStyle(fontSize: 22)),
          title: Text(tx('Photo of the receipt', 'صوّر الفاتورة'), style: bold),
          subtitle: Text(tx('Flat, bright, whole receipt in view', 'مفرودة، بضو منيح، وكلها ظاهرة')),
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
  if (src == null) return;
  final x = await ImagePicker().pickImage(source: src, maxWidth: 2400, imageQuality: 95);
  if (x == null || !context.mounted) return;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: C.cream,
        content: Row(children: [
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 16),
          Expanded(child: Text(tx('Reading the receipt…', 'عم نقرأ الفاتورة…'), style: bold)),
        ]),
      ),
    ),
  );
  List<ReceiptItem> items;
  final recognizer = TextRecognizer();
  try {
    final text = await recognizer.processImage(InputImage.fromFilePath(x.path));
    final lines = [
      for (final b in text.blocks)
        for (final l in b.lines) OcrLine(l.text, Rect.fromLTRB(l.boundingBox.left, l.boundingBox.top, l.boundingBox.right, l.boundingBox.bottom)),
    ];
    items = ReceiptParser.parse(ReceiptParser.rows(lines));
  } catch (e) {
    items = const [];
  } finally {
    await recognizer.close();
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  if (items.isEmpty) {
    toast(tx('Couldn\'t read any products — try a flatter, brighter photo',
        'ما قدرنا نقرأ منتجات — جرّب صورة أوضح ومفرودة'));
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ReceiptReview(items)));
}

class _ReceiptReview extends StatefulWidget {
  const _ReceiptReview(this.items);
  final List<ReceiptItem> items;

  @override
  State<_ReceiptReview> createState() => _ReceiptReviewState();
}

class _ReceiptReviewState extends State<_ReceiptReview> {
  late final List<_Row> _rows = [for (final i in widget.items) _Row(i, store.matchProduct(i.name))];

  Future<void> _pickTarget(_Row r) async {
    final ctrl = TextEditingController(text: r.newName);
    String q = '';
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final list = store.pantry.live
              .where((p) => !p.isLeftover && (q.isEmpty || p.label.toLowerCase().contains(q) || p.name.toLowerCase().contains(q)))
              .toList()
            ..sort((a, b) => a.label.compareTo(b.label));
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(r.item.name, style: const TextStyle(color: C.muted, fontWeight: FontWeight.w700)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: ctrl,
                    onChanged: (v) => setLocal(() => q = v.trim().toLowerCase()),
                    decoration: deco(tx('Pantry item or new name', 'غرض من المؤونة أو اسم جديد'),
                        icon: Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    if (ctrl.text.trim().isNotEmpty)
                      ListTile(
                        leading: const Bubble('✨', size: 40),
                        title: Text('${tx('New', 'جديد')}: ${ctrl.text.trim()}', style: bold),
                        onTap: () => Navigator.pop(ctx, ctrl.text.trim()),
                      ),
                    for (final p in list)
                      ListTile(
                        leading: ItemAvatar(p, size: 40),
                        title: Text(p.label, style: bold),
                        onTap: () => Navigator.pop(ctx, p),
                      ),
                  ]),
                ),
              ]),
            ),
          );
        },
      ),
    );
    ctrl.dispose();
    if (picked == null) return;
    setState(() {
      if (picked is PantryItem) {
        r.match = picked;
      } else if (picked is String) {
        r.match = null;
        r.newName = picked;
      }
    });
  }

  void _add() {
    final chosen = _rows.where((r) => r.on).toList();
    if (chosen.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final snap = store.snapshot();
    for (final r in chosen) {
      store.addFromReceipt(
        receiptName: r.item.name,
        item: r.match,
        newName: r.newName,
        count: r.item.count.toDouble(),
      );
    }
    Navigator.pop(context);
    toast(tx('${chosen.length} products added 🧾', 'انضاف ${chosen.length} منتج 🧾'), undo: snap);
  }

  @override
  Widget build(BuildContext context) {
    final on = _rows.where((r) => r.on).length;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: C.cream,
        surfaceTintColor: Colors.transparent,
        title: Text(tx('🧾 Receipt', '🧾 الفاتورة'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Text(
              tx('Tap a line to choose which pantry item it is. Clementine remembers it for next time.',
                  'اضغط على السطر لتختار أي غرض بالمؤونة هو. كليمنتين بتتذكره المرة الجاية.'),
              style: mutedStyle,
            ),
          ),
          for (final r in _rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Opacity(
                opacity: r.on ? 1 : 0.45,
                child: Soft(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 10, 6),
                  onTap: r.on ? () => _pickTarget(r) : null,
                  child: Row(children: [
                    Checkbox(
                      value: r.on,
                      activeColor: C.brown,
                      onChanged: (v) => setState(() => r.on = v ?? false),
                    ),
                    r.match != null
                        ? ItemAvatar(r.match!, size: 38)
                        : Bubble(emojiFor(r.newName, fallback: '✨'), size: 38),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          r.match?.label ?? '${tx('New', 'جديد')}: ${r.newName}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: r.match != null ? C.cocoa : C.caramel,
                          ),
                        ),
                        Text(r.item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                    if (r.item.count > 1) Pill('×${r.item.count}'),
                  ]),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.kitchen_rounded),
            label: Text(tx('Add $on to the pantry', 'أضف $on للمؤونة')),
          ),
        ),
      ),
    );
  }
}
