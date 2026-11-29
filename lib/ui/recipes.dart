import 'package:flutter/material.dart';

import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';
import 'import_recipe.dart';
import 'recipe_editor.dart';

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  String _q = '';
  int _filter = 0; // 0 all · 1 ready · 2 favorites

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton(
          heroTag: 'recipes-fab',
          tooltip: tx('New recipe', 'وصفة جديدة'),
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const RecipeEditor())),
          child: const Icon(Icons.add_rounded),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final q = _q.trim().toLowerCase();
            var list = store.recipes.live
                .where((r) => q.isEmpty || r.searchText.contains(q) || r.label.toLowerCase().contains(q) || r.ingredients.any((i) => i.label.toLowerCase().contains(q)))
                .toList();
            if (_filter == 1) list = list.where(store.canMake).toList();
            if (_filter == 2) list = list.where((r) => r.fav).toList();
            list.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
            final total = store.recipes.live.length;

            return Column(children: [
              Header(tx('Recipes', 'الوصفات'), emoji: '📖', subtitle: tx('$total saved', '$total وصفة'), actions: [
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
              ]),
              Expanded(
                child: list.isEmpty
                    ? EmptyState(
                        emoji: total == 0 ? '🍳' : '🔍',
                        title: total == 0 ? tx('No recipes yet', 'ما في وصفات بعد') : tx('Nothing here', 'ما في شي هون'),
                        subtitle: total == 0 ? tx('Tap + to add your first one', 'اضغط + لتضيف أول وصفة') : null,
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 230,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.8,
                        ),
                        itemCount: list.length,
                        itemBuilder: (context, i) => RecipeCard(list[i]),
                      ),
              ),
            ]);
          },
        ),
      );
}

class RecipeCard extends StatelessWidget {
  const RecipeCard(this.recipe, {super.key});
  final Recipe recipe;

  @override
  Widget build(BuildContext context) {
    final r = recipe;
    final ready = store.canMake(r);
    return Soft(
      padding: EdgeInsets.zero,
      onTap: () => openRecipe(context, r.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              RecipeCover(r, cacheWidth: 500),
              if (ready)
                PositionedDirectional(
                    start: 8, top: 8, child: Pill(tx('Ready', 'جاهزة'), bg: C.sage, fg: Colors.white)),
              if (r.fav)
                const PositionedDirectional(end: 8, top: 6, child: Text('❤️', style: TextStyle(fontSize: 18))),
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
  }
}
