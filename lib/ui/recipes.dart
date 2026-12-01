import 'package:flutter/material.dart';

import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';
import 'import_recipe.dart';
import 'recipe_bulk.dart';
import 'recipe_editor.dart';

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  String _q = '';
  int _filter = 0; // 0 all · 1 ready · 2 favorites · 3 no photo

  /// Mass editing: tap cards to pick them, then act on all at once.
  bool _selecting = false;
  final Set<String> _sel = {};

  /// Ids currently shown (search + filter), for "select all".
  List<String> _visible = const [];

  List<Recipe> get _chosen => [
        for (final id in _sel)
          if (store.recipe(id) case final r?) r,
      ];

  void _startSelecting([String? id]) => setState(() {
        _selecting = true;
        if (id != null) _sel.add(id);
      });

  void _stopSelecting() => setState(() {
        _selecting = false;
        _sel.clear();
      });

  void _toggle(String id) => setState(() => _sel.contains(id) ? _sel.remove(id) : _sel.add(id));

  bool get _allVisibleSelected => _visible.isNotEmpty && _visible.every(_sel.contains);

  void _selectAll() => setState(() => _allVisibleSelected ? _sel.removeAll(_visible) : _sel.addAll(_visible));

  void _invert() => setState(() {
        for (final id in _visible) {
          _sel.contains(id) ? _sel.remove(id) : _sel.add(id);
        }
      });

  Future<void> _act(String action) async {
    final list = _chosen;
    final n = list.length;
    switch (action) {
      case 'fav':
        bulkEdit(list, (r) => r.fav = true, tx('❤️ $n favorites', '❤️ $n بالمفضلة'));
      case 'unfav':
        bulkEdit(list, (r) => r.fav = false, tx('Removed $n from favorites', 'انشالت $n من المفضلة'));
      case 'tag':
        final t = await askTag(context, remove: false);
        if (t == null) return;
        bulkEdit(list, (r) {
          if (!r.tags.any((x) => x.toLowerCase() == t.toLowerCase())) r.tags.add(t);
        }, tx('🏷 "$t" added to $n recipes', '🏷 انضاف "$t" لـ $n وصفات'));
      case 'untag':
        final t = await askTag(context, remove: true, from: list);
        if (t == null) return;
        bulkEdit(list, (r) => r.tags.removeWhere((x) => x.toLowerCase() == t.toLowerCase()),
            tx('🏷 "$t" removed', '🏷 انشال "$t"'));
      case 'servings':
        final s = await askServings(context);
        if (s == null) return;
        bulkEdit(list, (r) => r.servings = s, tx('🍽 $n recipes now serve $s', '🍽 $n وصفات صارت لـ $s'));
      case 'photos':
        await bulkPhotos(context, list);
      case 'nophotos':
        final withPhotos = list.where((r) => r.photos.isNotEmpty).toList();
        if (withPhotos.isEmpty) return toast(tx('No photos to remove', 'ما في صور لتنشال'));
        if (!await confirm(context,
            tx('Remove the photos of ${withPhotos.length} recipes?', 'نشيل صور ${withPhotos.length} وصفات؟'),
            action: tx('Remove', 'شيل'))) {
          return;
        }
        bulkEdit(withPhotos, (r) => r.photos = [], tx('Photos removed', 'انشالت الصور'));
      case 'export':
        await exportRecipes(list);
      case 'delete':
        if (!await confirm(context, tx('Delete $n recipes?', 'نحذف $n وصفات؟'), action: tx('Delete', 'احذف'))) return;
        bulkDelete(list);
        if (mounted) _stopSelecting();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_selecting,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _selecting) _stopSelecting();
        },
        child: Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: _selecting
              ? null
              : FloatingActionButton(
                  heroTag: 'recipes-fab',
                  tooltip: tx('New recipe', 'وصفة جديدة'),
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const RecipeEditor())),
                  child: const Icon(Icons.add_rounded),
                ),
          bottomNavigationBar: _selecting ? _actionBar() : null,
          body: ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final q = _q.trim().toLowerCase();
              var list = store.recipes.live
                  .where((r) => q.isEmpty || r.searchText.contains(q) || r.label.toLowerCase().contains(q) || r.ingredients.any((i) => i.label.toLowerCase().contains(q)))
                  .toList();
              if (_filter == 1) list = list.where(store.canMake).toList();
              if (_filter == 2) list = list.where((r) => r.fav).toList();
              if (_filter == 3) list = list.where((r) => r.photos.isEmpty).toList();
              list.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
              _visible = [for (final r in list) r.id];
              _sel.removeWhere((id) => store.recipe(id) == null); // deleted meanwhile
              final total = store.recipes.live.length;

              return Column(children: [
                if (_selecting)
                  Header(
                    tx('${_sel.length} selected', '${_sel.length} محددة'),
                    emoji: '☑️',
                    subtitle: tx('Tap recipes to pick them', 'اضغط على الوصفات لتختارها'),
                    actions: [
                      IconButton(
                        tooltip: _allVisibleSelected ? tx('Select none', 'شيل التحديد') : tx('Select all', 'حدد الكل'),
                        onPressed: _visible.isEmpty ? null : _selectAll,
                        icon: Icon(_allVisibleSelected ? Icons.deselect_rounded : Icons.select_all_rounded),
                      ),
                      IconButton(
                        tooltip: tx('Invert selection', 'اعكس التحديد'),
                        onPressed: _visible.isEmpty ? null : _invert,
                        icon: const Icon(Icons.flip_rounded),
                      ),
                      IconButton(
                        tooltip: tx('Done', 'خلصنا'),
                        onPressed: _stopSelecting,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  )
                else
                  Header(tx('Recipes', 'الوصفات'), emoji: '📖', subtitle: tx('$total saved', '$total وصفة'), actions: [
                    if (total > 0)
                      IconButton(
                        tooltip: tx('Select & edit many', 'حدد وعدّل كذا وصفة'),
                        onPressed: _startSelecting,
                        icon: const Icon(Icons.checklist_rounded),
                      ),
                    IconButton(
                      tooltip: tx('Add recipes: link, JSON or CSV', 'أضف وصفات: رابط، JSON أو CSV'),
                      onPressed: () => importRecipe(context),
                      icon: const Icon(Icons.add_link_rounded),
                    ),
                  ]),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: deco(tx('Search recipes or ingredients', 'ابحث عن وصفة أو مكوّن'), icon: Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                ChipRow([
                  cuteChip(tx('All', 'الكل'), selected: _filter == 0, onTap: () => setState(() => _filter = 0)),
                  cuteChip(tx('✨ Ready to cook', '✨ جاهزة للطبخ'),
                      selected: _filter == 1, onTap: () => setState(() => _filter = 1)),
                  cuteChip(tx('❤️ Favorites', '❤️ المفضلة'),
                      selected: _filter == 2, onTap: () => setState(() => _filter = 2)),
                  if (_selecting || _filter == 3)
                    cuteChip(tx('🖼 No photo', '🖼 بلا صورة'),
                        selected: _filter == 3, onTap: () => setState(() => _filter = 3)),
                ]),
                Expanded(
                  child: list.isEmpty
                      ? EmptyState(
                          emoji: total == 0 ? '🍳' : '🔍',
                          title: total == 0 ? tx('No recipes yet', 'ما في وصفات بعد') : tx('Nothing here', 'ما في شي هون'),
                          subtitle: total == 0 ? tx('Tap + to add your first one', 'اضغط + لتضيف أول وصفة') : null,
                        )
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, _selecting ? 16 : 96),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 230,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            childAspectRatio: 0.8,
                          ),
                          itemCount: list.length,
                          itemBuilder: (context, i) {
                            final r = list[i];
                            return RecipeCard(
                              r,
                              selected: _selecting ? _sel.contains(r.id) : null,
                              onTap: _selecting ? () => _toggle(r.id) : null,
                              onLongPress: () => _selecting ? _toggle(r.id) : _startSelecting(r.id),
                            );
                          },
                        ),
                ),
              ]);
            },
          ),
        ),
      );

  Widget _actionBar() {
    final none = _sel.isEmpty;
    Widget btn(String action, IconData icon, String label, {bool always = false, Color? color, String? tip}) {
      final enabled = always || !none;
      final c = enabled ? (color ?? C.brown) : C.tan;
      final b = InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? () => _act(action) : null,
        child: SizedBox(
          width: 78,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: c),
              const SizedBox(height: 4),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c)),
            ]),
          ),
        ),
      );
      return tip == null ? b : Tooltip(message: tip, child: b);
    }

    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: C.brown.withValues(alpha: 0.2),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              btn('photos', Icons.add_photo_alternate_rounded, tx('Photos', 'صور'),
                  always: true,
                  tip: none
                      ? tx('Upload many photos, matched to recipes by file name',
                          'ارفع كذا صورة، بتنطابق مع الوصفات حسب اسم الملف')
                      : tx('Upload photos for the selected recipes, matched by file name',
                          'ارفع صور للوصفات المحددة، حسب اسم الملف')),
              btn('fav', Icons.favorite_rounded, tx('Favorite', 'مفضلة'), color: C.blush),
              btn('unfav', Icons.heart_broken_rounded, tx('Unfavorite', 'شيل مفضلة')),
              btn('tag', Icons.sell_rounded, tx('Add tag', 'زيد تاغ')),
              btn('untag', Icons.label_off_rounded, tx('Remove tag', 'شيل تاغ')),
              btn('servings', Icons.restaurant_rounded, tx('Servings', 'الحصص')),
              btn('export', Icons.ios_share_rounded, tx('Export', 'تصدير')),
              btn('nophotos', Icons.hide_image_rounded, tx('No photos', 'بلا صور')),
              btn('delete', Icons.delete_rounded, tx('Delete', 'احذف'), color: C.blush),
            ],
          ),
        ),
      ),
    );
  }
}

class RecipeCard extends StatelessWidget {
  const RecipeCard(this.recipe, {super.key, this.selected, this.onTap, this.onLongPress});
  final Recipe recipe;

  /// Non-null while mass editing: shows a check circle.
  final bool? selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final r = recipe;
    final ready = store.canMake(r);
    final sel = selected ?? false;
    final card = Soft(
      padding: EdgeInsets.zero,
      onTap: onTap ?? () => openRecipe(context, r.id),
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              RecipeCover(r, cacheWidth: 500),
              if (ready && selected == null)
                PositionedDirectional(
                    start: 8, top: 8, child: Pill(tx('Ready', 'جاهزة'), bg: C.sage, fg: Colors.white)),
              if (r.fav)
                const PositionedDirectional(end: 8, top: 6, child: Text('❤️', style: TextStyle(fontSize: 18))),
              if (selected != null) ...[
                if (sel) ColoredBox(color: C.brown.withValues(alpha: 0.18)),
                PositionedDirectional(
                  start: 8,
                  top: 8,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: sel ? C.brown : Colors.white.withValues(alpha: 0.9),
                      border: Border.all(color: sel ? C.brown : C.tan, width: 2),
                    ),
                    child: sel ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                  ),
                ),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  [if (r.minutes != null) '⏱ ${r.minutes} ${tx('min', 'د')}', '🍽 ${r.servings}'].join('   '),
                  style: const TextStyle(color: C.muted, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (selected == null) return card;
    return AnimatedScale(
      scale: sel ? 0.95 : 1,
      duration: const Duration(milliseconds: 150),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: sel ? C.brown : Colors.transparent, width: 3),
        ),
        child: card,
      ),
    );
  }
}
