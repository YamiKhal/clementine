import 'package:flutter/material.dart';

import '../core/dictionary.dart';
import '../globals.dart';
import '../i18n.dart';
import '../theme.dart';

// ===========================================================================
// 🌐 Language button: a pill that pops open a small bouncy menu.
// ===========================================================================

class LangButton extends StatefulWidget {
  const LangButton({super.key});

  @override
  State<LangButton> createState() => _LangButtonState();
}

class _LangButtonState extends State<LangButton> with SingleTickerProviderStateMixin {
  static const _langs = [
    ('en', 'English', 'Aa'),
    ('ar', 'العربية', 'أب'),
  ];

  final _link = LayerLink();
  final _portal = OverlayPortalController();
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 180),
  );

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _open() {
    _portal.show();
    _anim.forward(from: 0);
  }

  Future<void> _close() async {
    await _anim.reverse();
    if (mounted && _portal.isShowing) _portal.hide();
  }

  Future<void> _pick(String code) async {
    await _close();
    if (code != appLang.value) await setLang(code);
  }

  @override
  Widget build(BuildContext context) {
    final current = _langs.firstWhere((l) => l.$1 == appLang.value, orElse: () => _langs.first);
    final scale = CurvedAnimation(parent: _anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
    final fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => Stack(children: [
          Positioned.fill(
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close),
          ),
          CompositedTransformFollower(
            link: _link,
            // hang from the button's end edge so it never runs off-screen
            targetAnchor: AlignmentDirectional.bottomEnd.resolve(Directionality.of(context)),
            followerAnchor: AlignmentDirectional.topEnd.resolve(Directionality.of(context)),
            offset: const Offset(0, 8),
            child: FadeTransition(
              opacity: fade,
              child: ScaleTransition(
                scale: Tween(begin: 0.55, end: 1.0).animate(scale),
                alignment: AlignmentDirectional.topEnd.resolve(Directionality.of(context)),
                child: Material(
                  color: Colors.white,
                  elevation: 8,
                  shadowColor: C.brown.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: IntrinsicWidth(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < _langs.length; i++)
                            _Option(
                              lang: _langs[i],
                              selected: _langs[i].$1 == appLang.value,
                              // little stagger so options pop in one after another
                              anim: CurvedAnimation(
                                parent: _anim,
                                curve: Interval(0.15 + i * 0.2, 1, curve: Curves.easeOutBack),
                              ),
                              onTap: () => _pick(_langs[i].$1),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
        child: Material(
          color: Colors.white,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _portal.isShowing ? _close() : _open(),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🌐', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 6),
                Text(current.$2, style: const TextStyle(fontWeight: FontWeight.w800, color: C.cocoa)),
                RotationTransition(
                  turns: Tween(begin: 0.0, end: 0.5).animate(fade),
                  child: const Icon(Icons.expand_more_rounded, color: C.muted, size: 20),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.lang, required this.selected, required this.anim, required this.onTap});
  final (String, String, String) lang;
  final bool selected;
  final Animation<double> anim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: anim,
        builder: (context, child) => Opacity(
          opacity: anim.value.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, (1 - anim.value) * -8), child: child),
        ),
        child: Material(
          color: selected ? C.latte : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? C.brown : C.latte,
                    shape: BoxShape.circle,
                  ),
                  child: Text(lang.$3,
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          color: selected ? Colors.white : C.brown)),
                ),
                const SizedBox(width: 10),
                Text(lang.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(width: 16),
                const Spacer(),
                AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.check_rounded, color: C.brown, size: 18),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ===========================================================================
// Name field with a subtle "other language" drawer.
//   main  = name in the viewer's language
//   other = the same name in the other language (optional — left empty, the
//           app fills it automatically: dictionary now, online before syncing)
// ===========================================================================

class NameFields {
  NameFields({required String main, required String other})
      : main = TextEditingController(text: main),
        other = TextEditingController(text: other),
        mainInitial = main,
        otherInitial = other;

  /// Prefills from a stored (English-canonical) name + optional Arabic.
  factory NameFields.of(String name, String? ar) {
    if (isAr) {
      final shownAr = ar ?? (isArabic(name) ? name : (dict.toAr(name) ?? name));
      return NameFields(main: shownAr, other: isArabic(name) ? '' : name);
    }
    return NameFields(main: name, other: ar ?? '');
  }

  final TextEditingController main;
  final TextEditingController other;
  final String mainInitial;
  final String otherInitial;

  bool get otherFilled => other.text.trim().isNotEmpty;

  /// Stored form: (English-canonical name, Arabic name, user taught a pair?)
  ({String name, String? ar, bool teach}) resolve() => store.resolveNames(
        main.text,
        other.text,
        mainInitial: mainInitial,
        otherInitial: otherInitial,
      );

  void dispose() {
    main.dispose();
    other.dispose();
  }
}

class BilingualNameField extends StatefulWidget {
  const BilingualNameField({
    super.key,
    required this.fields,
    required this.hint,
    this.icon,
    this.style,
    this.autofocus = false,
    this.onChanged,
    this.initiallyOpen = false,
  });

  final NameFields fields;
  final String hint;
  final IconData? icon;
  final TextStyle? style;
  final bool autofocus;
  final VoidCallback? onChanged;

  /// Show the other-language box from the start.
  final bool initiallyOpen;

  @override
  State<BilingualNameField> createState() => _BilingualNameFieldState();
}

class _BilingualNameFieldState extends State<BilingualNameField> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final f = widget.fields;
    final suggestion = _suggest(f.main.text);
    final filled = f.otherFilled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: f.main,
          autofocus: widget.autofocus,
          textCapitalization: TextCapitalization.sentences,
          style: widget.style,
          onChanged: (_) {
            setState(() {});
            widget.onChanged?.call();
          },
          decoration: deco(
            widget.hint,
            icon: widget.icon,
            suffix: IconButton(
              tooltip: tx('Name in Arabic', 'الاسم بالإنجليزي'),
              onPressed: () => setState(() => _open = !_open),
              icon: AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 250),
                child: Icon(
                  _open ? Icons.expand_less_rounded : Icons.translate_rounded,
                  size: 20,
                  color: filled || _open ? C.brown : C.tan,
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsetsDirectional.only(top: 8, start: 18),
                  child: TextField(
                    controller: f.other,
                    textDirection: isAr ? TextDirection.ltr : TextDirection.rtl,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    decoration: deco(
                      suggestion ??
                          tx('الاسم بالعربي — auto if empty', 'English name — تلقائي إذا تركته فاضي'),
                      icon: Icons.subdirectory_arrow_right_rounded,
                    ).copyWith(
                      fillColor: C.latte.withValues(alpha: 0.6),
                      hintStyle: const TextStyle(color: C.tan, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  /// What the app would fill in automatically (shown as the hint).
  String? _suggest(String main) {
    final t = main.trim();
    if (t.isEmpty) return null;
    if (isArabic(t)) {
      final en = dict.toEn(t);
      return en == null ? null : en[0].toUpperCase() + en.substring(1);
    }
    return dict.toAr(t);
  }
}
