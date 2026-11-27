import 'package:flutter/material.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../theme.dart';
import 'kit.dart';
import 'recipe_editor.dart';
import 'cook_mode.dart';
import 'sheets.dart';

class RecipeDetail extends StatelessWidget {
  const RecipeDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final r = store.recipe(id);
          if (r == null) {
            return Scaffold(
              appBar: AppBar(),
              body: EmptyState(emoji: '🫥', title: tx('This recipe was removed', 'هالوصفة انحذفت')),
            );
          }
          final lines = store.cookPreview(r, 1);
          final have = lines.where((l) => l.ok).length;
          final hasPhotos = r.photos.isNotEmpty;

          return Scaffold(
            body: CustomScrollView(slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: hasPhotos ? 300 : null,
                backgroundColor: C.cream,
                surfaceTintColor: Colors.transparent,
                actions: [
                  IconButton(
                    tooltip: tx('Favorite', 'مفضلة'),
                    onPressed: () => store.toggleFav(r),
                    icon: Icon(r.fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: r.fav ? C.blush : C.cocoa),
                  ),
                  IconButton(
                    tooltip: tx('We made it', 'طبخناها'),
                    onPressed: () => showCookSheet(context, r),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                  ),
                  IconButton(
                    tooltip: tx('Edit', 'تعديل'),
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => RecipeEditor(recipe: r))),
                    icon: const Icon(Icons.edit_rounded),
                  ),
                ],
                flexibleSpace: hasPhotos
                    ? FlexibleSpaceBar(background: _PhotoPager(r.photos))
                    : null,
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text(r.icon, style: const TextStyle(fontSize: 34)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(r.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w900)),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        Pill('🍽 ${r.servings} ${tx('servings', 'حصص')}'),
                        if (r.minutes != null) Pill('⏱ ${r.minutes} ${tx('min', 'دقيقة')}'),
                        for (final t in r.tags) Pill('#$t', bg: Colors.white),
                      ]),
                      if (r.notes.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(r.notes, style: mutedStyle),
                      ],
                      if (r.ingredients.isNotEmpty) ...[
                        _title(tx('Ingredients', 'المكونات'), tx('$have/${lines.length} at home', '$have/${lines.length} بالبيت')),
                        Soft(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Column(children: [
                            for (final l in lines)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                child: Row(children: [
                                  Text(emojiFor(l.ing.name), style: const TextStyle(fontSize: 20)),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(l.ing.label, style: bold)),
                                  Text(pretty(l.ing.qty, l.ing.unit), style: mutedStyle),
                                  const SizedBox(width: 10),
                                  Icon(
                                    l.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                                    size: 20,
                                    color: l.ok ? C.sage : C.blush,
                                  ),
                                ]),
                              ),
                          ]),
                        ),
                      ],
                      if (r.steps.isNotEmpty) ...[
                        _title(tx('Steps', 'الطريقة'), null),
                        for (var i = 0; i < r.steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Soft(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Bubble('${i + 1}', size: 30, color: C.latte),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(r.steps[i],
                                          style: const TextStyle(fontSize: 15.5, height: 1.4)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ]),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showPlanSheet(context, recipe: r),
                      icon: const Icon(Icons.calendar_month_rounded),
                      label: Text(tx('Plan', 'خطط')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => openCookMode(context, r),
                      icon: const Icon(Icons.soup_kitchen_rounded),
                      label: Text(tx('Cook', 'اطبخ')),
                    ),
                  ),
                ]),
              ),
            ),
          );
        },
      );

  Widget _title(String text, String? trailing) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: Row(children: [
          Expanded(
            child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          ),
          if (trailing != null) Text(trailing, style: mutedStyle),
        ]),
      );
}

class _PhotoPager extends StatefulWidget {
  const _PhotoPager(this.photos);
  final List<String> photos;

  @override
  State<_PhotoPager> createState() => _PhotoPagerState();
}

class _PhotoPagerState extends State<_PhotoPager> {
  int _page = 0;

  @override
  Widget build(BuildContext context) => Stack(children: [
        PageView.builder(
          itemCount: widget.photos.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(
                backgroundColor: Colors.black,
                appBar: AppBar(
                    backgroundColor: Colors.black, foregroundColor: Colors.white),
                body: InteractiveViewer(
                  child: Center(child: RepoImage(widget.photos[i], fit: BoxFit.contain)),
                ),
              ),
            )),
            child: RepoImage(widget.photos[i], cacheWidth: 1200),
          ),
        ),
        if (widget.photos.length > 1)
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.photos.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _page ? 18 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: i == _page ? 1 : 0.6),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ),
      ]);
}
