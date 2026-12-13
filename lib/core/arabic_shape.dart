/// Arabic for places that can't do it themselves (the PDF): joins letters
/// into their connected forms and puts them in drawing order.
///
/// The PDF library draws glyphs left to right, one after another. So an
/// Arabic word is handed over already shaped (initial / medial / final
/// forms, lam-alef ligatures) and already reversed. Lines are laid out a word
/// at a time by the caller, right to left, so wrapping stays correct.
library;

/// Arabic letters (not its comma or digits: "Cook،" is still English).
final _arabic = RegExp(r'[\u0620-\u064A\u066E-\u06D3\u06D5\u06EE\u06EF\u06FA-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFC]');
final _latin = RegExp(r'[A-Za-z\u00C0-\u024F]');

bool hasArabic(String s) => _arabic.hasMatch(s);
bool hasLatin(String s) => _latin.hasMatch(s);

// ------------------------------------------------------------------ shaping

/// Letters U+0621…U+064A with how many forms they have in the
/// U+FE80 block: 1 = isolated only, 2 = isolated + final, 4 = all four.
const _formCounts = <int, int>{
  0x0621: 1, 0x0622: 2, 0x0623: 2, 0x0624: 2, 0x0625: 2, 0x0626: 4, 0x0627: 2, //
  0x0628: 4, 0x0629: 2, 0x062A: 4, 0x062B: 4, 0x062C: 4, 0x062D: 4, 0x062E: 4,
  0x062F: 2, 0x0630: 2, 0x0631: 2, 0x0632: 2, 0x0633: 4, 0x0634: 4, 0x0635: 4,
  0x0636: 4, 0x0637: 4, 0x0638: 4, 0x0639: 4, 0x063A: 4, 0x0641: 4, 0x0642: 4,
  0x0643: 4, 0x0644: 4, 0x0645: 4, 0x0646: 4, 0x0647: 4, 0x0648: 2, 0x0649: 2,
  0x064A: 4,
};

/// letter → [isolated, final, initial, medial] (null: use the letter itself)
final Map<int, List<int?>> _forms = () {
  final m = <int, List<int?>>{};
  var code = 0xFE80;
  final letters = _formCounts.keys.toList()..sort();
  for (final c in letters) {
    final n = _formCounts[c]!;
    // the isolated form is the plain letter: fonts draw it the same, and
    // some (Tajawal) only map the plain one
    m[c] = n == 1 ? [null, null, null, null] : n == 2 ? [null, code + 1, null, null] : [null, code + 1, code + 2, code + 3];
    code += n;
  }
  // alef maksura is sometimes written mid-word
  m[0x0649] = [null, 0xFEF0, 0xFBE8, 0xFBE9];
  return m;
}();

/// lam + alef → [isolated, final]
const _lamAlef = <int, List<int>>{
  0x0622: [0xFEF5, 0xFEF6],
  0x0623: [0xFEF7, 0xFEF8],
  0x0625: [0xFEF9, 0xFEFA],
  0x0627: [0xFEFB, 0xFEFC],
};

const _lam = 0x0644;
const _tatweel = 0x0640;

/// Marks that sit on a letter without taking part in joining.
bool _isMark(int c) =>
    (c >= 0x064B && c <= 0x065F) || c == 0x0670 || (c >= 0x0610 && c <= 0x061A) || (c >= 0x06D6 && c <= 0x06ED);

/// Can this letter connect to the one after it (to its left)?
bool _joinsForward(int c) => c == _tatweel || (_forms[c] != null && (_formCounts[c] == 4 || c == 0x0649));

/// Can this letter connect to the one before it?
bool _joinsBack(int c) => c == _tatweel || (_forms[c] != null && c != 0x0621);

/// Shapes a run of Arabic text (logical order in, logical order out):
/// every letter gets the form that matches its neighbours.
String shapeArabic(String s) {
  final cs = s.runes.toList();
  int? neighbour(int i, int step) {
    for (var j = i + step; j >= 0 && j < cs.length; j += step) {
      if (!_isMark(cs[j])) return j;
    }
    return null;
  }

  final out = <int>[];
  for (var i = 0; i < cs.length; i++) {
    final c = cs[i];
    final forms = _forms[c];
    if (forms == null) {
      out.add(c);
      continue;
    }
    final p = neighbour(i, -1), n = neighbour(i, 1);
    final back = p != null && _joinsForward(cs[p]) && _joinsBack(c);

    // lam + alef make one letter
    if (c == _lam && n != null && _lamAlef.containsKey(cs[n])) {
      out.add(_lamAlef[cs[n]]![back ? 1 : 0]);
      // marks between them stay
      for (var j = i + 1; j < n; j++) {
        out.add(cs[j]);
      }
      i = n;
      continue;
    }

    final fwd = n != null && _joinsForward(c) && _joinsBack(cs[n]);
    final form = switch ((back, fwd)) {
      (true, true) => forms[3],
      (false, true) => forms[2],
      (true, false) => forms[1],
      _ => forms[0],
    };
    out.add(form ?? c);
  }
  return String.fromCharCodes(out);
}

// ----------------------------------------------------------------- ordering

const _mirror = {'(': ')', ')': '(', '[': ']', ']': '[', '{': '}', '}': '{', '<': '>', '>': '<', '«': '»', '»': '«'};

/// Numbers and Latin keep their own left-to-right order inside Arabic.
final _ltrPiece = RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9A-Za-z\u00C0-\u024F]+(?:[.,:/%\-][0-9\u0660-\u0669\u06F0-\u06F9A-Za-z\u00C0-\u024F]+)*%?');

/// One right-to-left word (or short run), ready to draw left to right:
/// shaped, reversed, brackets mirrored, numbers and Latin kept readable.
String visualRtl(String logical) {
  final shaped = shapeArabic(logical);
  final pieces = <String>[];
  var at = 0;
  for (final m in _ltrPiece.allMatches(shaped)) {
    if (m.start > at) pieces.add(_reverseRtl(shaped.substring(at, m.start)));
    pieces.add(m[0]!);
    at = m.end;
  }
  if (at < shaped.length) pieces.add(_reverseRtl(shaped.substring(at)));
  return pieces.reversed.join();
}

/// Reverses Arabic text, keeping each letter's marks with it.
String _reverseRtl(String s) {
  final clusters = <List<int>>[];
  for (final c in s.runes) {
    if (_isMark(c) && clusters.isNotEmpty) {
      clusters.last.add(c);
    } else {
      final ch = String.fromCharCode(c);
      clusters.add((_mirror[ch] ?? ch).runes.toList());
    }
  }
  // a mark is drawn where the pen is, without moving it: put it before its
  // letter so it lands on top of it
  return clusters.reversed.map((cl) => String.fromCharCodes([...cl.skip(1), cl.first])).join();
}

// --------------------------------------------------------------- paragraphs

/// A piece of a line that reads in one direction.
class TextRun {
  const TextRun(this.words, {required this.rtl});

  /// Words in reading order.
  final List<String> words;
  final bool rtl;

  @override
  String toString() => '${rtl ? 'RTL' : 'LTR'}$words';
}

/// Splits a paragraph into its base direction and runs of words that read
/// the same way. Numbers and punctuation join the run around them; between
/// two different runs they follow the paragraph.
({bool rtl, List<TextRun> runs}) bidiRuns(String text, {bool fallbackRtl = false}) {
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  bool? dirOf(String w) => hasArabic(w) ? true : (hasLatin(w) ? false : null);

  var base = fallbackRtl;
  for (final w in words) {
    final d = dirOf(w);
    if (d != null) {
      base = d;
      break;
    }
  }

  // each neutral word takes the direction it's surrounded by
  final dirs = words.map(dirOf).toList();
  for (var i = 0; i < dirs.length; i++) {
    if (dirs[i] != null) continue;
    bool? before, after;
    for (var j = i - 1; j >= 0 && before == null; j--) {
      before = dirs[j];
    }
    for (var j = i + 1; j < dirs.length && after == null; j++) {
      after = dirs[j];
    }
    dirs[i] = (before ?? base) == (after ?? base) ? (before ?? base) : base;
  }

  final runs = <TextRun>[];
  for (var i = 0; i < words.length; i++) {
    if (runs.isNotEmpty && runs.last.rtl == dirs[i]) {
      runs.last.words.add(words[i]);
    } else {
      runs.add(TextRun([words[i]], rtl: dirs[i]!));
    }
  }
  return (rtl: base, runs: runs);
}
