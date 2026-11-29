import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../services/food_facts.dart';
import '../theme.dart';
import 'bilingual.dart';
import 'kit.dart';
import 'unit_picker.dart';

/// Camera barcodes are Android-only here.
bool get canScan => Platform.isAndroid;

Future<void> openScanner(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen()));

/// Point at a barcode: known products are added straight away (scan again =
/// one more), new ones are looked up in Open Food Facts and confirmed once.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _cam = MobileScannerController(
    // We do our own pacing (cooldown below) so the same bottle can be
    // scanned again for a second pack.
    detectionSpeed: DetectionSpeed.normal,
    formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE],
  );
  bool _busy = false;
  int _added = 0;

  /// No new scan is taken until this moment (4 s after the last one).
  DateTime _readyAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const _cooldown = Duration(seconds: 4);

  @override
  void dispose() {
    _cam.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    final code = cap.barcodes.firstOrNull?.rawValue;
    if (code == null || _busy || DateTime.now().isBefore(_readyAt)) return;
    setState(() => _busy = true);
    try {
      // Known barcode: just add its pack size — no questions.
      final snap = store.snapshot();
      final known = store.scanKnown(code);
      if (known != null) {
        final it = known.item;
        _added++;
        toast(
          '${emojiFor(it.name)} ${it.label}  +${pretty(known.added, it.unit)}  →  ${pretty(it.qty, it.unit)}',
          undo: snap,
        );
      } else {
        final product = await FoodFacts.lookup(code);
        if (!mounted) return;
        await _confirm(code, product);
      }
    } finally {
      // cooldown starts when this scan is finished (after the form, if any)
      _readyAt = DateTime.now().add(_cooldown);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm(String code, ScannedProduct? p) async {
    final names = NameFields(
      main: (isAr ? p?.nameAr : p?.name) ?? (isAr ? p?.name : p?.nameAr) ?? '',
      other: (isAr ? p?.name : p?.nameAr) ?? '',
    );
    final qty = TextEditingController(text: p?.qty == null ? '1' : fmtNum(p!.qty!));
    var unit = p?.unit ?? '';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                if (p?.imageUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(p!.imageUrl!, width: 56, height: 56, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Bubble('📦', size: 56)),
                  )
                else
                  const Bubble('📦', size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p == null ? tx('New product', 'منتج جديد') : tx('Found it!', 'لقيناه!'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              BilingualNameField(
                fields: names,
                hint: tx('Name', 'الاسم'),
                autofocus: p?.name == null && p?.nameAr == null,
                onChanged: () => setLocal(() {}),
              ),
              // Same thing you already have? Tap it: this barcode joins that item.
              Builder(builder: (_) {
                final q = names.main.text.trim().toLowerCase();
                final hits = q.length < 2
                    ? const <PantryItem>[]
                    : store.pantry.live
                        .where((x) => !x.isLeftover && (x.label.toLowerCase().contains(q) || x.name.toLowerCase().contains(q)))
                        .take(4)
                        .toList();
                if (hits.isEmpty) return const SizedBox(height: 4);
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final x in hits)
                      ActionChip(
                        backgroundColor: C.latte,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        label: Text('🔗 ${x.label}', style: bold),
                        onPressed: () => setLocal(() {
                          names.main.text = x.label;
                          if (x.unit.isNotEmpty) unit = x.unit;
                        }),
                      ),
                  ]),
                );
              }),
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(tx('Pack size — added every time you scan it', 'حجم العبوة — بينضاف كل مرة بتمسحها'),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
              ),
              Row(children: [
                SizedBox(
                  width: 100,
                  child: TextField(
                    controller: qty,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: deco('1'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(alignment: AlignmentDirectional.centerStart, child: UnitPicker(unit: unit, onChanged: (u) => setLocal(() => unit = u))),
                ),
              ]),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tx('Into the pantry', 'عالمؤونة')),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      final n = names.resolve();
      if (n.name.isNotEmpty) {
        String? photo;
        if (p?.imageUrl != null) {
          final bytes = await FoodFacts.image(p!.imageUrl!);
          if (bytes != null) photo = await store.addPhotoBytes(bytes);
        }
        final snap = store.snapshot();
        final it = store.addScanned(
          code: code,
          name: n.name,
          ar: n.ar,
          original: [p?.name, p?.nameAr].whereType<String>().join(' / '),
          qty: parseNum(qty.text) ?? 1,
          unit: unit,
          photo: photo,
        );
        if (n.teach && n.ar != null) store.learnWord(n.name, n.ar!);
        _added++;
        toast('${emojiFor(it.name)} ${it.label} · ${pretty(it.qty, it.unit)}', undo: snap);
      }
    }
    disposeLater([names.main, names.other, qty]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(tx('Scan to add', 'امسح للإضافة'), style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            IconButton(
              tooltip: tx('Torch', 'ضو'),
              onPressed: _cam.toggleTorch,
              icon: const Icon(Icons.flashlight_on_rounded),
            ),
          ],
        ),
        body: Stack(children: [
          MobileScanner(controller: _cam, onDetect: _onDetect),
          // cute rounded viewfinder
          Center(
            child: Container(
              width: 260,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: C.honey, width: 4),
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
          PositionedDirectional(
            start: 16,
            end: 16,
            bottom: 32,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: C.cream, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                if (_busy)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  const Text('📷', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _added == 0
                        ? tx('Point at a barcode', 'وجّه الكاميرا عالباركود')
                        : tx('$_added added · keep scanning', 'انضاف $_added · كمّل مسح'),
                    style: bold,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tx('Done', 'خلصت')),
                ),
              ]),
            ),
          ),
        ]),
      );
}
