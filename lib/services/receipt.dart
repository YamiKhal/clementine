import 'dart:math';
import 'dart:ui' show Rect;

/// One bought product read from a receipt.
class ReceiptItem {
  ReceiptItem(this.name, {this.count = 1, this.price});
  final String name;
  int count;
  final double? price;
}

/// A piece of OCR text and where it sits on the photo.
class OcrLine {
  OcrLine(this.text, this.box);
  final String text;
  final Rect box;
}

/// Turns receipt OCR into product lines. Works on any layout where each
/// product sits on one row with its price at the end ("KETCHUP 500ML 1,99 A").
abstract final class ReceiptParser {
  /// Rebuilds visual rows: OCR often returns the product name and the price
  /// as separate pieces; pieces at the same height belong together.
  static List<String> rows(List<OcrLine> lines) {
    if (lines.isEmpty) return const [];
    final sorted = [...lines]..sort((a, b) => a.box.center.dy.compareTo(b.box.center.dy));
    final heights = sorted.map((l) => l.box.height).toList()..sort();
    final h = heights[heights.length ~/ 2];
    final rows = <List<OcrLine>>[];
    for (final l in sorted) {
      final last = rows.isEmpty ? null : rows.last;
      if (last != null && (l.box.center.dy - last.first.box.center.dy).abs() < h * 0.6) {
        last.add(l);
      } else {
        rows.add([l]);
      }
    }
    return [
      for (final r in rows) (r..sort((a, b) => a.box.left.compareTo(b.box.left))).map((l) => l.text).join('  '),
    ];
  }

  static final _price = RegExp(r'(-?\d{1,4}[.,]\d{2})\s*(?:€|eur)?\s*[a-z*]{0,2}\s*$', caseSensitive: false);
  static final _qtyLine = RegExp(r'^\s*(\d{1,2})\s*[x×*]\s*(?:\d{1,4}[.,]\d{2})?', caseSensitive: false);
  static final _skip = RegExp(
    r'\b(summe|zwischensumme|gesamt|total|subtotal|sum|mwst|ust|steuer|tax|vat|netto|brutto|'
    r'bar|cash|karte|card|kreditkarte|ec[- ]?karte|girocard|visa|mastercard|maestro|paypal|'
    r'r[üu]ckgeld|change|gegeben|zahlung|payment|bezahlt|paid|kasse|kassierer|bon|beleg|'
    r'datum|date|uhrzeit|time|tel|telefon|www|http|danke|thank|kunde|customer|filiale|store|'
    r'pfand|deposit|leergut|rabatt|discount|coupon|gutschein|punkte|payback|trinkgeld|tip|'
    r'المجموع|الاجمالي|الإجمالي|ضريبة|نقدا|بطاقة|شكرا)\b',
    caseSensitive: false,
  );

  /// Product lines from receipt rows.
  static List<ReceiptItem> parse(List<String> rows) {
    final out = <ReceiptItem>[];
    for (final raw in rows) {
      final row = raw.trim();
      if (row.isEmpty) continue;
      // "2 x 0,99" under the product = quantity of the line above
      final q = _qtyLine.firstMatch(row);
      if (q != null && out.isNotEmpty && row.replaceAll(_qtyLine, '').replaceAll(_price, '').trim().isEmpty) {
        out.last.count = max(1, int.tryParse(q.group(1)!) ?? 1);
        continue;
      }
      if (_skip.hasMatch(row)) continue;
      final m = _price.firstMatch(row);
      if (m == null) continue;
      final price = double.tryParse(m.group(1)!.replaceAll(',', '.'));
      if (price == null || price <= 0) continue; // refunds, discounts
      var name = row.substring(0, m.start);
      var count = 1;
      // "2x KETCHUP" / "2 X KETCHUP"
      final lead = RegExp(r'^\s*(\d{1,2})\s*[x×*]\s+', caseSensitive: false).firstMatch(name);
      if (lead != null) {
        count = int.tryParse(lead.group(1)!) ?? 1;
        name = name.substring(lead.end);
      }
      name = name
          .replaceAll(RegExp(r'\b\d{5,}\b'), ' ') // article numbers
          .replaceAll(RegExp(r'\s\d{1,4}[.,]\d{2}\b'), ' ') // unit prices in the middle
          .replaceAll(RegExp(r'[*#|_]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (RegExp(r'[a-zA-ZÀ-ɏ؀-ۿ]{2,}').hasMatch(name)) {
        out.add(ReceiptItem(name, count: count, price: price));
      }
    }
    return out;
  }

  /// "TOMATEN KETCHUP 500ML" -> "Tomaten ketchup" (a suggestion for new items).
  static String cleanName(String receiptName) {
    final s = receiptName
        .replaceAll(RegExp(r'\d+[.,]?\d*\s*(kg|g|gr|ml|l|ltr|cl|stk|st|x)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\d+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    return s.isEmpty ? receiptName : s[0].toUpperCase() + s.substring(1);
  }
}
