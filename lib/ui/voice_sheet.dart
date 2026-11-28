import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../theme.dart';

final _speech = SpeechToText();

/// 🎤 Say it: "two kilos of rice", "we need milk", "٢ كيلو طحين".
/// Goes to the pantry, or to the shopping list when you say buy/need/list.
Future<void> showVoiceAdd(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _VoiceSheet(),
    );

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet();

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);
  String _text = '';
  bool _listening = false;

  /// Language we listen in ('en' / 'ar'); remembered, starts as the app language.
  String _lang = isAr ? 'ar' : 'en';
  String? _error;
  bool _toShop = false;

  static final _shopWords = RegExp(
    r'\b(buy|need|shopping|list|get)\b|اشتري|اشترِ|لازم|محتاجين|نحتاج|قائمة|قائمه|نجيب|جيب',
    caseSensitive: false,
  );
  static final _fillers = RegExp(
    r'\b(add|please|to the|pantry|shopping list|the list|we need|i need|need to buy|buy|get|some)\b|'
    r'أضف|ضيف|زيد|من فضلك|للمؤونة|للمؤونه|عالمؤونة|للقائمة|لقائمة التسوق|لازم نشتري|لازم نجيب|محتاجين|نحتاج|اشتري|جيب|شوية',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final saved = p.getString('voiceLang');
      if (saved != null && saved != _lang && mounted) setState(() => _lang = saved);
      _start();
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _speech.stop();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final ok = await _speech.initialize(onError: (e) {
        if (mounted) setState(() => _error = tx('Didn\'t catch that — tap the mic', 'ما سمعت منيح — اضغط المايك'));
      }, onStatus: (s) {
        if (mounted) setState(() => _listening = s == 'listening');
      });
      if (!ok) {
        setState(() => _error = tx('Voice isn\'t available on this device', 'الصوت مش متاح على هالجهاز'));
        return;
      }
      // Prefer a locale the phone lists; otherwise ask for it explicitly —
      // Google's recognizer understands Arabic even when it isn't listed.
      final want = _lang;
      final ids = [for (final l in await _speech.locales()) l.localeId];
      String? locale;
      for (final pref in want == 'ar' ? const ['ar-SA', 'ar_SA', 'ar-JO', 'ar_JO', 'ar-EG', 'ar_EG', 'ar'] : const ['en-US', 'en_US', 'en-GB', 'en_GB', 'en']) {
        locale = ids.where((id) => id.toLowerCase().startsWith(pref.toLowerCase())).firstOrNull;
        if (locale != null) break;
      }
      locale ??= want == 'ar' ? 'ar-SA' : null;
      await _speech.stop();
      setState(() {
        _error = null;
        _text = '';
      });
      await _speech.listen(
        onResult: (r) {
          if (!mounted) return;
          setState(() {
            _text = r.recognizedWords;
            _toShop = _shopWords.hasMatch(_text);
          });
        },
        listenOptions: SpeechListenOptions(
          localeId: locale,
          partialResults: true,
          listenFor: const Duration(seconds: 12),
          pauseFor: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = tx('Voice isn\'t available on this device', 'الصوت مش متاح على هالجهاز'));
    }
  }

  String get _cleaned => _text.replaceAll(_fillers, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  void _commit() {
    final t = _cleaned;
    if (t.isEmpty) return;
    final snap = store.snapshot();
    if (_toShop) {
      store.addShop(t);
      Navigator.pop(context);
      toast('🛒 ${tx('On the list', 'عالقائمة')}: $t', undo: snap);
    } else {
      final it = store.addPantryText(t);
      Navigator.pop(context);
      if (it != null) toast('${emojiFor(it.name)} ${it.label} · ${pretty(it.qty, it.unit)}', undo: snap);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _cleaned.isEmpty ? null : parseLine(_cleaned);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: C.brown,
                selectedForegroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
              segments: const [
                ButtonSegment(value: 'en', label: Text('EN')),
                ButtonSegment(value: 'ar', label: Text('ع')),
              ],
              selected: {_lang},
              onSelectionChanged: (s) {
                setState(() => _lang = s.first);
                SharedPreferences.getInstance().then((p) => p.setString('voiceLang', _lang));
                _start();
              },
            ),
          ),
          GestureDetector(
            onTap: _listening ? _speech.stop : _start,
            child: ScaleTransition(
              scale: Tween(begin: 1.0, end: _listening ? 1.12 : 1.0).animate(
                  CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _listening ? C.brown : C.latte,
                  boxShadow: [
                    if (_listening) BoxShadow(color: C.brown.withValues(alpha: 0.35), blurRadius: 24),
                  ],
                ),
                child: Icon(Icons.mic_rounded, size: 40, color: _listening ? Colors.white : C.brown),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _error ??
                (_text.isEmpty
                    ? tx('Say something like "two kilos of rice"', 'قول مثلاً "٢ كيلو رز"')
                    : _text),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: _text.isEmpty ? 15 : 20,
              fontWeight: FontWeight.w800,
              color: _error != null ? C.blush : (_text.isEmpty ? C.muted : C.cocoa),
            ),
          ),
          if (parsed != null) ...[
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              ChoiceChip(
                label: Text(tx('🧺 Pantry', '🧺 المؤونة')),
                selected: !_toShop,
                onSelected: (_) => setState(() => _toShop = false),
                showCheckmark: false,
                selectedColor: C.brown,
                labelStyle: TextStyle(fontWeight: FontWeight.w800, color: !_toShop ? Colors.white : C.cocoa),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(tx('🛒 Shopping list', '🛒 قائمة التسوق')),
                selected: _toShop,
                onSelected: (_) => setState(() => _toShop = true),
                showCheckmark: false,
                selectedColor: C.brown,
                labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _toShop ? Colors.white : C.cocoa),
              ),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _commit,
                child: Text(
                  '${emojiFor(parsed.name)} ${parsed.qty != null ? '${pretty(parsed.qty, parsed.unit)} ' : ''}${parsed.name}',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
