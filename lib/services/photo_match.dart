import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Matches photo file names to recipe names, e.g.
///   "chicken_curry.jpg", "Chicken-Curry (2).png", "ChickenCurry.webp",
///   "chicken curry 1.jpeg", "IMG chicken curry final.jpg" → "Chicken curry".
abstract final class PhotoMatch {
  /// Below this a file is left unmatched (the user picks by hand).
  static const threshold = 0.62;

  static const _noise = {
    'img', 'image', 'photo', 'pic', 'picture', 'copy', 'final', 'edited', 'edit', 'small', 'large',
    'big', 'thumb', 'thumbnail', 'cover', 'scaled', 'resized', 'screenshot', 'whatsapp', 'dsc', 'pxl',
  };
  static const _stop = {'the', 'a', 'an', 'of', 'with', 'and', 'w', 'in', 'on', 'style'};

  /// File name without folders and extension.
  static String baseName(String fileName) {
    var s = fileName.split(RegExp(r'[\\/]')).last;
    final dot = s.lastIndexOf('.');
    if (dot > 0) s = s.substring(0, dot);
    return s;
  }

  /// Lowercase words: separators (_ - . + whitespace…), camelCase and
  /// letter/digit boundaries split; accents and Arabic letter variants folded;
  /// numbers and camera/"copy" noise dropped.
  static List<String> words(String s) {
    s = s
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAllMapped(RegExp(r'([A-Z]+)([A-Z][a-z])'), (m) => '${m[1]} ${m[2]}')
        .toLowerCase()
        .replaceAll('&', ' and ');
    s = _fold(s);
    s = s
        .replaceAllMapped(RegExp(r'([a-z؀-ۿ])(\d)|(\d)([a-z؀-ۿ])', unicode: true),
            (m) => m[1] != null ? '${m[1]} ${m[2]}' : '${m[3]} ${m[4]}')
        .replaceAll(RegExp(r'[^a-z0-9؀-ۿ]+', unicode: true), ' ');
    return [
      for (final w in s.split(' '))
        if (w.isNotEmpty && !RegExp(r'^\d+$').hasMatch(w) && !_noise.contains(w)) w,
    ];
  }

  static String _fold(String s) {
    const from = 'àáâãäåāăąçćčďèéêëēėęěìíîïīįłñńňòóôõöøōőřśšşťùúûüūůűųýÿžźżß';
    const to = 'aaaaaaaaacccdeeeeeeeeiiiiiilnnnoooooooorsssttuuuuuuuuyyzzzs';
    final b = StringBuffer();
    for (final ch in s.runes.map(String.fromCharCode)) {
      final i = from.indexOf(ch);
      if (i >= 0) {
        b.write(to[i]);
        continue;
      }
      switch (ch) {
        case 'أ' || 'إ' || 'آ' || 'ٱ':
          b.write('ا');
        case 'ة':
          b.write('ه');
        case 'ى':
          b.write('ي');
        case 'ؤ':
          b.write('و');
        case 'ئ':
          b.write('ي');
        case 'ـ': // tatweel
          break;
        default:
          // Arabic diacritics (tashkeel)
          if (RegExp(r'[ً-ْٰ]').hasMatch(ch)) break;
          b.write(ch);
      }
    }
    return b.toString();
  }

  static String _stem(String w) {
    if (w.length > 4 && w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
    if (w.length > 4 && w.endsWith('es') && !w.endsWith('ses')) return w.substring(0, w.length - 2);
    if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) return w.substring(0, w.length - 1);
    return w;
  }

  /// 0…1: how well [fileName] matches a recipe called [name] (or [nameAr]).
  static double score(String fileName, String name, [String? nameAr]) {
    final f = words(baseName(fileName));
    if (f.isEmpty) return 0;
    var best = _score(f, words(name));
    if (nameAr != null && nameAr.trim().isNotEmpty) best = math.max(best, _score(f, words(nameAr)));
    return best;
  }

  static double _score(List<String> f, List<String> r) {
    if (r.isEmpty) return 0;
    final fc = f.join(), rc = r.join();
    if (fc == rc) return 1;
    final fs = f.map(_stem).toList(), rs = r.map(_stem).toList();
    if (fs.join() == rs.join()) return 0.98;

    // Shared words (ignoring little words), tolerant of a typo in long words.
    final fk = fs.where((w) => !_stop.contains(w)).toList();
    final rk = rs.where((w) => !_stop.contains(w)).toList();
    final a = fk.isEmpty ? fs : fk, b = rk.isEmpty ? rs : rk;
    var common = 0;
    final used = <int>{};
    for (final w in a) {
      for (var j = 0; j < b.length; j++) {
        if (used.contains(j)) continue;
        if (b[j] == w || (w.length >= 5 && b[j].length >= 5 && _sim(w, b[j]) >= 0.8)) {
          used.add(j);
          common++;
          break;
        }
      }
    }
    final dice = 2 * common / (a.length + b.length);
    // "chickencurry" vs "chicken curry", small typos across the whole name.
    final whole = _sim(fs.join(), rs.join());
    return math.max(dice, whole >= 0.85 ? whole * 0.95 : 0);
  }

  /// 1 - normalized Levenshtein distance.
  static double _sim(String a, String b) {
    if (a == b) return 1;
    if (a.isEmpty || b.isEmpty) return 0;
    if ((a.length - b.length).abs() > math.max(a.length, b.length) / 2) return 0;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1),
            prev[j - 1] + (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1));
      }
      prev = cur;
    }
    return 1 - prev[b.length] / math.max(a.length, b.length);
  }

  /// Best candidate for [fileName], or null when nothing is close enough or
  /// two different candidates tie.
  static ({T item, double score})? best<T>(
      String fileName, Iterable<T> candidates, String Function(T) name, [String? Function(T)? nameAr]) {
    T? top;
    var topScore = 0.0, second = 0.0;
    for (final c in candidates) {
      final s = score(fileName, name(c), nameAr?.call(c));
      if (s > topScore) {
        second = topScore;
        topScore = s;
        top = c;
      } else if (s > second) {
        second = s;
      }
    }
    if (top == null || topScore < threshold) return null;
    if (topScore < 1 && (topScore - second).abs() < 0.001) return null; // ambiguous
    return (item: top, score: topScore);
  }
}

/// Shrinks a photo for the repo: fixes rotation, max [maxSide] px on the long
/// side, JPEG at [quality]. Transparent parts become white. Null when the
/// bytes aren't a readable image (e.g. HEIC). Run it with `compute`.
Uint8List? optimizePhoto(Uint8List bytes, {int maxSide = 1600, int quality = 82}) {
  img.Image? im;
  try {
    im = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (im == null) return null;
  if (im.numFrames > 1) im = im.frames.first;
  im = img.bakeOrientation(im);
  final long = math.max(im.width, im.height);
  if (long > maxSide) {
    im = im.width >= im.height
        ? img.copyResize(im, width: maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(im, height: maxSide, interpolation: img.Interpolation.average);
  }
  if (im.hasAlpha) {
    final bg = img.Image(width: im.width, height: im.height)..clear(img.ColorRgb8(255, 255, 255));
    im = img.compositeImage(bg, im);
  }
  final out = img.encodeJpg(im, quality: quality);
  // Already a small JPEG? Keep the original rather than re-compressing it.
  final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
  if (isJpeg && long <= maxSide && bytes.length <= out.length) return bytes;
  return out;
}

/// `compute`-friendly wrapper (top-level, single argument).
Uint8List? optimizePhotoTask(Uint8List bytes) => optimizePhoto(bytes);
