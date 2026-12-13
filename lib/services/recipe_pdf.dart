import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';

/// One recipe, already in the reader's language (the PDF is built in a
/// background isolate, which has no app state).
class _PdfRecipe {
  _PdfRecipe({
    required this.name,
    required this.meta,
    required this.ingredients,
    required this.steps,
    required this.notes,
    this.photo,
  });
  final String name;
  final List<String> meta;
  final List<(String, String)> ingredients; // (name, amount)
  final List<String> steps;
  final String notes;
  final Uint8List? photo;
}

class _PdfJob {
  _PdfJob(this.recipes, this.rtl, this.fonts, this.words);
  final List<_PdfRecipe> recipes;
  final bool rtl;

  /// regular, bold, arabic regular, arabic bold (plain bytes: asset
  /// ByteData doesn't cross isolates intact)
  final List<Uint8List> fonts;

  /// title, subtitle, ingredients, steps, notes, page
  final Map<String, String> words;
}

/// Exports every recipe to a neat PDF (one page each, photo on the side),
/// saves it (Downloads on Windows) and opens it. Returns the file, or null.
Future<File?> exportRecipesPdf(List<Recipe> list, {void Function(String)? progress}) async {
  if (list.isEmpty) return null;
  final bytes = await buildRecipesPdf(list, progress: progress);
  final name = tx('Clementine recipes ${dayKey(DateTime.now())}.pdf', 'وصفات كليمنتين ${dayKey(DateTime.now())}.pdf');
  Directory dir;
  if (Platform.isAndroid) {
    dir = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
  } else {
    dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  }
  final file = File('${dir.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(bytes, flush: true);
  await OpenFilex.open(file.path, type: 'application/pdf');
  return file;
}

/// The PDF itself: a cover, then one page per recipe (A–Z).
Future<Uint8List> buildRecipesPdf(List<Recipe> list, {void Function(String)? progress}) async {
  final sorted = [...list]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

  final recipes = <_PdfRecipe>[];
  for (final r in sorted) {
    progress?.call(tx('Preparing ${recipes.length + 1}/${sorted.length}…', 'عم نجهّز ${recipes.length + 1}/${sorted.length}…'));
    Uint8List? photo;
    if (r.photos.isNotEmpty) {
      try {
        final f = await store.imageFile(r.photos.first);
        if (f != null) photo = await f.readAsBytes();
      } catch (_) {}
    }
    recipes.add(_PdfRecipe(
      name: _clean(r.label),
      meta: [
        r.servings == 1 ? tx('1 serving', 'حصة وحدة') : tx('${r.servings} servings', '${r.servings} حصص'),
        if (r.minutes != null) tx('${r.minutes} min', '${r.minutes} دقيقة'),
        for (final t in r.tags) '#${_clean(t)}',
      ],
      ingredients: [
        for (final i in r.ingredients) (_clean(i.label), i.qty == null ? tx('to taste', 'حسب الرغبة') : pretty(i.qty, i.unit)),
      ],
      steps: [for (final s in r.steps) _clean(s)],
      notes: _clean(r.notes),
      photo: photo,
    ));
  }

  Future<Uint8List> font(String f) async {
    final b = await rootBundle.load('assets/fonts/$f.ttf');
    return Uint8List.fromList(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
  }

  final job = _PdfJob(
    recipes,
    isAr,
    await Future.wait([font('Nunito-400'), font('Nunito-800'), font('Tajawal-Regular'), font('Tajawal-Bold')]),
    {
      'title': tx('Our recipes', 'وصفاتنا'),
      'subtitle': tx('${recipes.length} recipes · ${dayKey(DateTime.now())}', '${recipes.length} وصفة · ${dayKey(DateTime.now())}'),
      'ingredients': tx('Ingredients', 'المكونات'),
      'steps': tx('Steps', 'الطريقة'),
      'notes': tx('Notes', 'ملاحظات'),
    },
  );
  progress?.call(tx('Making the PDF…', 'عم نعمل الـ PDF…'));
  return Isolate.run(() => _build(job));
}

/// PDF fonts have no emoji: drop them (and other pictographs).
String _clean(String s) => s
    .replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}\u{2B00}-\u{2BFF}]', unicode: true), '')
    .replaceAll(RegExp(r'[ \t]+'), ' ')
    .replaceAllMapped(RegExp(r' ([.,!?:;،؛])'), (m) => m[1]!)
    .trim();

// ------------------------------------------------------------ in the isolate

const _brown = PdfColor.fromInt(0xFF8B5A3C);
const _cocoa = PdfColor.fromInt(0xFF4A2F22);
const _muted = PdfColor.fromInt(0xFF9A8171);
const _latte = PdfColor.fromInt(0xFFF2E6D8);
const _cream = PdfColor.fromInt(0xFFFBF5EE);

/// Shrinks a photo so a 100-recipe book stays small.
Uint8List? _shrink(Uint8List? bytes) {
  if (bytes == null) return null;
  try {
    final im = img.decodeImage(bytes);
    if (im == null) return null;
    final small = im.width > 700 ? img.copyResize(im, width: 700) : im;
    return Uint8List.fromList(img.encodeJpg(small, quality: 78));
  } catch (_) {
    return null;
  }
}

Future<Uint8List> _build(_PdfJob job) async {
  pw.Font f(int i) => pw.Font.ttf(ByteData.sublistView(job.fonts[i]));
  final latin = f(0), latinBold = f(1), arabic = f(2), arabicBold = f(3);
  final dir = job.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  final theme = pw.ThemeData.withFont(
    base: job.rtl ? arabic : latin,
    bold: job.rtl ? arabicBold : latinBold,
    fontFallback: job.rtl ? [latin] : [arabic],
  );
  final boldFallback = job.rtl ? [latinBold] : [arabicBold];
  final doc = pw.Document(title: job.words['title'], creator: 'Clementine', theme: theme);
  const format = PdfPageFormat.a4;
  const margin = 36.0;
  final width = format.width - 2 * margin;

  pw.TextStyle st(double size, {bool bold = false, PdfColor color = _cocoa}) => pw.TextStyle(
        fontSize: size,
        color: color,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        fontFallback: bold ? boldFallback : const [],
        lineSpacing: 2,
      );

  // cover
  doc.addPage(pw.Page(
    pageFormat: format,
    margin: const pw.EdgeInsets.all(margin),
    textDirection: dir,
    build: (_) => pw.Container(
      decoration: const pw.BoxDecoration(color: _cream, borderRadius: pw.BorderRadius.all(pw.Radius.circular(24))),
      alignment: pw.Alignment.center,
      child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Container(width: 56, height: 56, decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF59E3B), shape: pw.BoxShape.circle)),
        pw.SizedBox(height: 18),
        pw.Text(job.words['title']!, style: st(34, bold: true)),
        pw.SizedBox(height: 6),
        pw.Text(job.words['subtitle']!, style: st(13, color: _muted)),
      ]),
    ),
  ));

  for (final r in job.recipes) {
    final photo = _shrink(r.photo);
    final top = pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      if (photo != null) ...[
        pw.ClipRRect(
          horizontalRadius: 14,
          verticalRadius: 14,
          child: pw.Image(pw.MemoryImage(photo), width: 190, height: 190, fit: pw.BoxFit.cover),
        ),
        pw.SizedBox(width: 18),
      ],
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(r.name, style: st(22, bold: true)),
          if (r.meta.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(r.meta.join('  ·  '), style: st(10, color: _muted)),
          ],
          if (r.ingredients.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(job.words['ingredients']!, style: st(13, bold: true, color: _brown)),
            pw.SizedBox(height: 4),
            for (final (name, amount) in r.ingredients)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text('•  ', style: st(10.5, color: _brown)),
                  pw.Expanded(child: pw.Text(name, style: st(10.5))),
                  if (amount.isNotEmpty) pw.Text(amount, style: st(10.5, color: _muted)),
                ]),
              ),
          ],
        ]),
      ),
    ]);

    final body = pw.SizedBox(
      width: width,
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        top,
        if (r.steps.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Text(job.words['steps']!, style: st(13, bold: true, color: _brown)),
          pw.SizedBox(height: 6),
          for (var i = 0; i < r.steps.length; i++)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Container(
                  width: 18,
                  height: 18,
                  alignment: pw.Alignment.center,
                  decoration: const pw.BoxDecoration(color: _latte, shape: pw.BoxShape.circle),
                  child: pw.Text('${i + 1}', style: st(9, bold: true, color: _brown)),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(child: pw.Text(r.steps[i], style: st(10.5))),
              ]),
            ),
        ],
        if (r.notes.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: const pw.BoxDecoration(color: _cream, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(job.words['notes']!, style: st(10, bold: true, color: _brown)),
              pw.SizedBox(height: 2),
              pw.Text(r.notes, style: st(10)),
            ]),
          ),
        ],
      ]),
    );

    doc.addPage(pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(margin),
      textDirection: dir,
      // one page at most: long recipes are shrunk to fit
      build: (_) => pw.FittedBox(fit: pw.BoxFit.scaleDown, alignment: pw.Alignment.topCenter, child: body),
    ));
  }
  return doc.save();
}
