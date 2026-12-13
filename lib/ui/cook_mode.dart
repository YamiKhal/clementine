import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../services/notifications.dart';
import '../theme.dart';
import 'kit.dart';
import 'sheets.dart';

/// Opens the step-by-step view. With a planned [entry], it starts at that
/// meal's servings and marks that meal cooked at the end.
Future<void> openCookMode(BuildContext context, Recipe r, {PlanEntry? entry}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CookMode(recipe: r, entry: entry)));

/// Minutes mentioned in a step: "bake 20 min", "10-15 minutes", "1 hour",
/// "٢٠ دقيقة", "نص ساعة".
List<int> findDurations(String step) {
  final s = westernDigits(step).toLowerCase();
  final out = <int>[];
  if (RegExp(r'half an hour|نص ساعه|نص ساعة|نصف ساعة|نصف ساعه').hasMatch(s)) out.add(30);
  final re = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(?:(?:-|–|to|إلى|الى|او|أو)\s*(\d+(?:[.,]\d+)?))?\s*'
    r'(minutes?|mins?|min\b|hours?|hrs?|hr\b|h\b|دقيقة|دقيقه|دقائق|دقايق|د\b|ساعة|ساعه|ساعات)',
  );
  for (final m in re.allMatches(s)) {
    final a = double.tryParse(m.group(1)!.replaceAll(',', '.')) ?? 0;
    final b = double.tryParse((m.group(2) ?? '').replaceAll(',', '.'));
    final n = b ?? a;
    final unit = m.group(3)!;
    final hours = unit.startsWith('h') || unit.startsWith('ساع');
    final mins = (hours ? n * 60 : n).round();
    if (mins > 0 && mins <= 24 * 60 && !out.contains(mins)) out.add(mins);
  }
  return out;
}

class _Running {
  _Running(this.id, this.label, this.ends);
  final int id;
  final String label;
  final DateTime ends;
}

/// Big, one-step-at-a-time cooking view. Screen stays on; any time in a
/// step becomes a one-tap timer (with a notification when it's done).
class CookMode extends StatefulWidget {
  const CookMode({super.key, required this.recipe, this.entry});
  final Recipe recipe;
  final PlanEntry? entry;

  @override
  State<CookMode> createState() => _CookModeState();
}

class _CookModeState extends State<CookMode> {
  final _pages = PageController();
  int _page = 0;
  final _timers = <_Running>[];
  Timer? _tick;
  static int _nextId = 5000;

  /// How many servings we're cooking; every amount scales with it.
  late double _servings = widget.entry?.servings ?? widget.recipe.servings.toDouble();
  double get _factor => _servings / max(1, widget.recipe.servings);

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    _tick?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _onTick() {
    if (_timers.isEmpty || !mounted) return;
    final now = DateTime.now();
    final done = _timers.where((t) => !t.ends.isAfter(now)).toList();
    for (final t in done) {
      _timers.remove(t);
      toast('⏰ ${t.label} — ${tx('time\'s up!', 'خلص الوقت!')}');
    }
    setState(() {});
  }

  Future<void> _start(int minutes, int step) async {
    final id = _nextId++;
    final label = tx('Step ${step + 1} · $minutes min', 'الخطوة ${step + 1} · $minutes د');
    final ends = DateTime.now().add(Duration(minutes: minutes));
    setState(() => _timers.add(_Running(id, label, ends)));
    await Notifs.requestPermission();
    await Notifs.at(id, ends, '⏰ ${widget.recipe.label}', '$label — ${tx('time\'s up!', 'خلص الوقت!')}');
  }

  void _cancel(_Running t) {
    setState(() => _timers.remove(t));
    Notifs.cancel(t.id);
  }

  String _left(DateTime ends) {
    final d = ends.difference(DateTime.now());
    final s = d.inSeconds.clamp(0, 86400);
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.recipe;
    final steps = r.steps.isEmpty ? [tx('Enjoy cooking!', 'طبخة هنية!')] : r.steps;
    final total = steps.length + 1; // + ingredients page
    return Scaffold(
      appBar: AppBar(
        backgroundColor: C.cream,
        surfaceTintColor: Colors.transparent,
        title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: Column(children: [
        _servingsBar(r),
        // progress dots
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (_page + 1) / total,
              minHeight: 8,
              backgroundColor: C.latte,
              color: C.brown,
            ),
          ),
        ),
        if (_timers.isNotEmpty)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final t in _timers)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: InputChip(
                      backgroundColor: C.honey.withValues(alpha: 0.35),
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      avatar: const Text('⏰'),
                      label: Text('${_left(t.ends)}  ·  ${t.label}', style: bold),
                      onDeleted: () => _cancel(t),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: total,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => i == 0 ? _ingredients(r) : _step(steps[i - 1], i - 1, steps.length),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            if (_page > 0)
              IconButton.filledTonal(
                onPressed: () => _pages.previousPage(
                    duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic),
                icon: Icon(isAr ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: _page < total - 1
                  ? FilledButton(
                      onPressed: () => _pages.nextPage(
                          duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic),
                      child: Text(_page == 0 ? tx('Start cooking', 'يلا نطبخ') : tx('Next step', 'الخطوة الجاية')),
                    )
                  : FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        await showCookSheet(context, r, entry: widget.entry, servings: _servings);
                      },
                      icon: const Icon(Icons.celebration_rounded),
                      label: Text(tx('We made it!', 'طبخناها!')),
                    ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _ingredients(Recipe r) {
    final lines = store.cookPreview(r, _factor);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(tx('You\'ll need', 'رح تحتاج'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Icon(l.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                  color: l.ok ? C.sage : C.blush),
              const SizedBox(width: 12),
              Expanded(child: Text(l.ing.label, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
              Text(l.ing.qty == null ? tx('to taste', 'حسب الرغبة') : prettyScaled(l.ing.qty, l.ing.unit, _factor),
                  style: TextStyle(
                      fontSize: 17,
                      color: _factor == 1 ? C.muted : C.brown,
                      fontWeight: _factor == 1 ? FontWeight.w600 : FontWeight.w800)),
            ]),
          ),
      ],
    );
  }

  /// 🍽 servings to cook, at the top of every page.
  Widget _servingsBar(Recipe r) {
    final f = _factor;
    final note = f == 1
        ? tx('As written', 'متل الوصفة')
        : tx('${fmtFraction(f)}× the recipe (made for ${r.servings})', '${fmtFraction(f)}× الوصفة (معمولة لـ ${r.servings})');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
      child: Soft(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
        radius: 20,
        color: C.latte,
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(tx('Cooking for', 'عم نطبخ لـ'), style: bold),
              Text(note, style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (f != 1)
            IconButton(
              tooltip: tx('Back to the recipe', 'رجّع متل الوصفة'),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _servings = r.servings.toDouble()),
              icon: const Icon(Icons.restart_alt_rounded, color: C.brown, size: 20),
            ),
          ServingsStepper(value: _servings, onChanged: (v) => setState(() => _servings = v)),
        ]),
      ),
    );
  }

  Widget _step(String text, int i, int count) {
    final durations = findDurations(text);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Bubble('${i + 1}', size: 48, color: C.latte),
        const SizedBox(height: 6),
        Text(tx('Step ${i + 1} of $count', 'الخطوة ${i + 1} من $count'), style: mutedStyle),
        const SizedBox(height: 16),
        Text(text, style: const TextStyle(fontSize: 26, height: 1.45, fontWeight: FontWeight.w700)),
        const SizedBox(height: 24),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final m in durations)
            ActionChip(
              backgroundColor: C.brown,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              avatar: const Text('⏰'),
              label: Text(tx('Start $m min timer', 'شغّل مؤقت $m د'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              onPressed: () => _start(m, i),
            ),
        ]),
      ]),
    );
  }
}
