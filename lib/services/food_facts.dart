import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/dictionary.dart';
import '../core/units.dart';

class ScannedProduct {
  ScannedProduct({required this.code, this.name, this.nameAr, this.qty, this.unit = '', this.imageUrl});
  final String code;
  final String? name;
  final String? nameAr;
  final double? qty;
  final String unit;
  final String? imageUrl;
}

/// Product lookup in Open Food Facts (free, open database, no key).
/// Only the barcode is sent.
abstract final class FoodFacts {
  static Future<ScannedProduct?> lookup(String code) async {
    try {
      final uri = Uri.https('world.openfoodfacts.org', '/api/v2/product/$code.json', {
        'fields': 'product_name,product_name_en,product_name_ar,generic_name,quantity,image_front_small_url',
      });
      final r = await http
          .get(uri, headers: {'User-Agent': 'Clementine/1.2 (family pantry app)'})
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (j['status'] != 1) return null;
      final p = (j['product'] as Map?) ?? const {};
      String? s(String k) {
        final v = p[k]?.toString().trim();
        return (v == null || v.isEmpty) ? null : v;
      }

      var en = s('product_name_en');
      var ar = s('product_name_ar');
      final any = s('product_name') ?? s('generic_name');
      if (any != null) {
        if (isArabic(any)) {
          ar ??= any;
        } else {
          en ??= any;
        }
      }
      // "1 kg", "500 g", "1.5 L" -> amount + unit
      final q = s('quantity');
      final parsed = q == null ? null : parseLine('$q x');
      return ScannedProduct(
        code: code,
        name: en,
        nameAr: ar,
        qty: parsed?.qty,
        unit: parsed?.unit == 'pcs' ? '' : (parsed?.unit ?? ''),
        imageUrl: s('image_front_small_url'),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>?> image(String url) async {
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      return r.statusCode == 200 ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }
}
