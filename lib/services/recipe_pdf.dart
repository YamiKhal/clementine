import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/arabic_shape.dart';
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
        _clean(r.servings == 1 ? tx('1 serving', 'حصة وحدة') : tx('${r.servings} servings', '${r.servings} حصص')),
        if (r.minutes != null) _clean(tx('${r.minutes} min', '${r.minutes} دقيقة')),
        for (final t in r.tags) '#${_clean(t)}',
      ],
      ingredients: [
        for (final i in r.ingredients) (_clean(i.label), _clean(i.qty == null ? tx('to taste', 'حسب الرغبة') : pretty(i.qty, i.unit))),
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
      'subtitle': tx('${recipes.length} recipes', '${recipes.length} وصفة'),
      'date': dayKey(DateTime.now()),
      'ingredients': tx('Ingredients', 'المكونات'),
      'steps': tx('Steps', 'الطريقة'),
      'notes': tx('Notes', 'ملاحظات'),
    }.map((k, v) => MapEntry(k, _clean(v))),
  );
  progress?.call(tx('Making the PDF…', 'عم نعمل الـ PDF…'));
  return Isolate.run(() => _build(job));
}

const _fractions = {
  '½': '1/2', '⅓': '1/3', '⅔': '2/3', '¼': '1/4', '¾': '3/4', '⅕': '1/5', '⅖': '2/5', '⅗': '3/5', //
  '⅘': '4/5', '⅙': '1/6', '⅚': '5/6', '⅛': '1/8', '⅜': '3/8', '⅝': '5/8', '⅞': '7/8',
};

/// Text the PDF can print: no emoji (PDF fonts have none), and fraction
/// glyphs spelled out ("1½" → "1 1/2"; the fonts lack ⅓ and friends).
String _clean(String s) => s
    .replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}\u{2B00}-\u{2BFF}\u{200E}\u{200F}\u{202A}-\u{202E}\u{2066}-\u{2069}]', unicode: true), '')
    .replaceAllMapped(RegExp('(\\d?)([${_fractions.keys.join()}])'), (m) => '${m[1]!.isEmpty ? '' : '${m[1]} '}${_fractions[m[2]]}')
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
  final pageDir = job.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  // the page's own side: where headings, names and amounts line up
  final startAlign = job.rtl ? pw.TextAlign.right : pw.TextAlign.left;
  final theme = pw.ThemeData.withFont(
    base: job.rtl ? arabic : latin,
    bold: job.rtl ? arabicBold : latinBold,
    fontFallback: job.rtl ? [latin] : [arabic],
  );
  final doc = pw.Document(title: job.words['title'], creator: 'Clementine', theme: theme);
  const format = PdfPageFormat.a4;
  const margin = 36.0;
  final width = format.width - 2 * margin;

  pw.Widget dot() => pw.Container(width: 2.5, height: 2.5, decoration: const pw.BoxDecoration(color: _muted, shape: pw.BoxShape.circle));

  pw.TextStyle style(bool ar, double size, bool bold, PdfColor color) {
    final main = ar ? (bold ? arabicBold : arabic) : (bold ? latinBold : latin);
    final other = ar ? (bold ? latinBold : latin) : (bold ? arabicBold : arabic);
    return pw.TextStyle(
      font: main,
      fontNormal: main,
      fontBold: main,
      fontFallback: [other],
      fontSize: size,
      color: color,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      lineSpacing: 2,
    );
  }

  /// One piece of text, whatever its languages. Plain Latin is ordinary
  /// text. Anything with Arabic is laid out word by word (each word shaped
  /// and in drawing order: see arabic_shape.dart) in a wrap that runs in the
  /// text's own direction, so letters join, words read in order and long
  /// lines still break. [paragraph] text lines up with its own language's
  /// side; short labels with the page's.
  pw.Widget text(String s, double size, {bool bold = false, PdfColor color = _cocoa, bool paragraph = false}) {
    if (!hasArabic(s)) {
      return pw.Text(s, textDirection: pw.TextDirection.ltr, textAlign: paragraph ? pw.TextAlign.left : startAlign, style: style(false, size, bold, color));
    }
    final para = bidiRuns(s, fallbackRtl: job.rtl);
    final words = <pw.Widget>[];
    for (final run in para.runs) {
      if (run.rtl == para.rtl) {
        // in the paragraph's direction: one box per word, so lines can break
        final tokens = <String>[];
        for (final w in run.words) {
          // "1 1/2", "Dana Can Cook": numbers and Latin stay together, left to right
          if (para.rtl && !hasArabic(w) && tokens.isNotEmpty && !hasArabic(tokens.last)) {
            tokens.last = '${tokens.last} $w';
          } else {
            tokens.add(w);
          }
        }
        for (final w in tokens) {
          final ar = hasArabic(w);
          words.add(pw.Text(ar || (para.rtl && !hasLatin(w) && !RegExp(r'\d').hasMatch(w)) ? visualRtl(w) : w,
              textDirection: pw.TextDirection.ltr, style: style(ar, size, bold, color)));
        }
      } else {
        // a short run the other way (an English name in an Arabic step…): one box
        final ar = run.rtl;
        final visual = ar ? run.words.reversed.map(visualRtl).join(' ') : run.words.join(' ');
        words.add(pw.Text(visual, textDirection: pw.TextDirection.ltr, style: style(ar, size, bold, color)));
      }
    }
    final ownDir = para.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    // labels follow the page: an Arabic name on an English page sits on the left
    final align = paragraph || para.rtl == job.rtl ? pw.WrapAlignment.start : pw.WrapAlignment.end;
    return pw.Directionality(
      textDirection: ownDir,
      child: pw.Wrap(spacing: size * 0.28, runSpacing: size * 0.3, alignment: align, crossAxisAlignment: pw.WrapCrossAlignment.center, children: words),
    );
  }

  /// A row that reads in the direction of [s] (a step number goes on the
  /// side its sentence starts from).
  pw.Widget rowFor(String s, List<pw.Widget> children) => pw.Directionality(
        textDirection: hasArabic(s) && bidiRuns(s, fallbackRtl: job.rtl).rtl ? pw.TextDirection.rtl : (hasArabic(s) || hasLatin(s) ? pw.TextDirection.ltr : pageDir),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
      );

  // cover
  doc.addPage(pw.Page(
    pageFormat: format,
    margin: const pw.EdgeInsets.all(margin),
    textDirection: pageDir,
    build: (_) => pw.Container(
      decoration: const pw.BoxDecoration(color: _cream, borderRadius: pw.BorderRadius.all(pw.Radius.circular(24))),
      alignment: pw.Alignment.center,
      child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Container(width: 56, height: 56, decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF59E3B), shape: pw.BoxShape.circle)),
        pw.SizedBox(height: 18),
        text(job.words['title']!, 34, bold: true),
        pw.SizedBox(height: 6),
        text(job.words['subtitle']!, 13, color: _muted),
        pw.SizedBox(height: 2),
        text(job.words['date']!, 11, color: _muted),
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
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          text(r.name, 22, bold: true),
          if (r.meta.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            // each bit on its own, so an Arabic tag can't flip the order of the rest
            pw.Wrap(spacing: 5, runSpacing: 2, crossAxisAlignment: pw.WrapCrossAlignment.center, children: [
              for (var i = 0; i < r.meta.length; i++) ...[
                if (i > 0) dot(),
                text(r.meta[i], 10, color: _muted),
              ],
            ]),
          ],
          if (r.ingredients.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            text(job.words['ingredients']!, 13, bold: true, color: _brown),
            pw.SizedBox(height: 4),
            for (final (name, amount) in r.ingredients)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                constraints: const pw.BoxConstraints(minHeight: 17), // same rhythm in both scripts
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Container(
                    width: 4,
                    height: 4,
                    margin: const pw.EdgeInsets.only(top: 4.5),
                    decoration: const pw.BoxDecoration(color: _brown, shape: pw.BoxShape.circle),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(child: text(name, 10.5)),
                  if (amount.isNotEmpty) ...[
                    pw.SizedBox(width: 8),
                    text(amount, 10.5, color: _muted),
                  ],
                ]),
              ),
          ],
        ]),
      ),
    ]);

    final body = pw.SizedBox(
      width: width,
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        top,
        if (r.steps.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          text(job.words['steps']!, 13, bold: true, color: _brown),
          pw.SizedBox(height: 6),
          for (var i = 0; i < r.steps.length; i++)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: rowFor(r.steps[i], [
                pw.Container(
                  width: 18,
                  height: 18,
                  alignment: pw.Alignment.center,
                  decoration: const pw.BoxDecoration(color: _latte, shape: pw.BoxShape.circle),
                  child: pw.Text('${i + 1}', textDirection: pw.TextDirection.ltr, style: pw.TextStyle(font: latinBold, fontSize: 9, color: _brown)),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(child: pw.Padding(padding: const pw.EdgeInsets.only(top: 2), child: text(r.steps[i], 10.5, paragraph: true))),
              ]),
            ),
        ],
        if (r.notes.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: const pw.BoxDecoration(color: _cream, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              text(job.words['notes']!, 10, bold: true, color: _brown),
              pw.SizedBox(height: 2),
              text(r.notes, 10, paragraph: true),
            ]),
          ),
        ],
      ]),
    );

    doc.addPage(pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(margin),
      textDirection: pageDir,
      // one page at most: long recipes are shrunk to fit
      build: (_) => pw.FittedBox(fit: pw.BoxFit.scaleDown, alignment: pw.Alignment.topCenter, child: body),
    ));
  }
  return doc.save();
}
