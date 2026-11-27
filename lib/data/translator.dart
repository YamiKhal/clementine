import 'dart:convert';

import 'package:http/http.dart' as http;

/// Free online translation for single food words (MyMemory, no key needed).
/// Only used when online and the built-in/family dictionary doesn't know a word.
/// Results are saved to the shared dictionary, so each word is fetched once
/// for the whole family.
abstract final class Translator {
  static Future<String?> translate(String text, {required String from, required String to}) async {
    final q = text.trim();
    if (q.isEmpty) return null;
    try {
      final uri = Uri.https('api.mymemory.translated.net', '/get', {
        'q': q,
        'langpair': '$from|$to',
      });
      final r = await http.get(uri).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final out = (j['responseData'] as Map?)?['translatedText']?.toString().trim();
      if (out == null || out.isEmpty) return null;
      final lower = out.toLowerCase();
      if (lower.contains('mymemory') || lower.contains('quota') || lower == q.toLowerCase()) {
        return null;
      }
      return out.replaceAll(RegExp(r'[.!]+$'), '');
    } catch (_) {
      return null;
    }
  }
}
