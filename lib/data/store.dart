import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../core/dictionary.dart';
import '../core/emoji.dart';
import '../core/units.dart';
import '../i18n.dart';
import '../models.dart';
import 'github.dart';
import 'settings.dart';
import 'translator.dart';

typedef Change = ({Entity? before, Entity after});
typedef Snapshot = Map<String, Map<String, String>>;

// ---------------------------------------------------------------------------
// One synced JSON file (data/<name>.json) + its local copy.
//
// Works like git with a single branch:
//   base   = the last version we saw on GitHub (common ancestor)
//   items  = our working copy (edited offline freely)
//   remote = what GitHub has now
// Each item is 3-way merged: one-sided changes are taken as-is, and when both
// sides changed the same item, fields are merged one by one. Pantry
// quantities merge additively (Mom used 200 g, Dad bought 1 kg → both count).
// ---------------------------------------------------------------------------

class Collection<T extends Entity> {
  Collection(this.name, this.fromJson);

  final String name;
  final T Function(Map<String, dynamic>) fromJson;
  final Map<String, T> items = {};

  /// id -> json of the item as last seen on GitHub.
  Map<String, String> base = {};
  String? sha;
  String? etag;
  bool dirty = false;

  /// Bumped on every change (local or merged).
  int rev = 0;

  static const _tombstoneTtl = Duration(days: 60);

  String get remotePath => 'data/$name.json';
  Iterable<T> get live => items.values.where((e) => !e.deleted);

  T? get(String? id) {
    if (id == null) return null;
    final e = items[id];
    return (e == null || e.deleted) ? null : e;
  }

  void put(T e) {
    items[e.id] = e;
    dirty = true;
    rev++;
  }

  List<T> _decodeList(Object? list) => list is List
      ? list.whereType<Map>().map((m) => fromJson(Map<String, dynamic>.from(m))).toList()
      : <T>[];

  int get _cutoff => nowMs() - _tombstoneTtl.inMilliseconds;

  /// Removed pantry items that carry product metadata (barcodes, names,
  /// pack sizes) are kept forever, so scanning them later brings them back.
  static bool _keepForever(Entity e) => e is PantryItem && e.products.isNotEmpty;

  void purge() {
    final c = _cutoff;
    items.removeWhere((_, e) => e.deleted && e.updatedAt < c && !_keepForever(e));
  }

  bool _differsFromBase() =>
      items.length != base.length ||
      items.values.any((e) => base[e.id] != jsonEncode(e.toJson()));

  /// File bytes to push + the base we'll have once the push succeeds.
  (List<int>, Map<String, String>) encodeRemote() {
    purge();
    final list = items.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    final snap = {for (final e in list) e.id: jsonEncode(e.toJson())};
    final bytes = utf8.encode(const JsonEncoder.withIndent(' ').convert({
      'version': 1,
      'items': [for (final e in list) e.toJson()],
    }));
    return (bytes, snap);
  }

  Map<String, dynamic> toLocal() => {
        'sha': sha,
        'etag': etag,
        'dirty': dirty,
        'items': [for (final e in items.values) e.toJson()],
        'base': base,
      };

  void loadLocal(Map<String, dynamic> j) {
    items
      ..clear()
      ..addEntries(_decodeList(j['items']).map((e) => MapEntry(e.id, e)));
    base = j['base'] is Map ? Map<String, String>.from(j['base'] as Map) : {};
    sha = j['sha'] as String?;
    etag = j['etag'] as String?;
    dirty = j['dirty'] == true || _differsFromBase();
    rev++;
  }

  void reset() {
    items.clear();
    base = {};
    sha = null;
    etag = null;
    dirty = false;
    rev++;
  }

  static Map<String, dynamic> _merge3(
      Map<String, dynamic> b, Map<String, dynamic> l, Map<String, dynamic> r) {
    final lNewer = ((l['updatedAt'] as num?) ?? 0) >= ((r['updatedAt'] as num?) ?? 0);
    final out = <String, dynamic>{};
    for (final k in {...b.keys, ...l.keys, ...r.keys}) {
      final bv = b[k], lv = l[k], rv = r[k];
      final be = jsonEncode(bv), le = jsonEncode(lv), re = jsonEncode(rv);
      Object? v;
      if (le == re) {
        v = lv;
      } else if (le == be) {
        v = rv;
      } else if (re == be) {
        v = lv;
      } else if (k == 'qty' && bv is num && lv is num && rv is num) {
        v = max<num>(0, bv + (lv - bv) + (rv - bv));
      } else {
        v = lNewer ? lv : rv;
      }
      if (v != null) out[k] = v;
    }
    out['updatedAt'] = nowMs();
    return out;
  }

  /// Merges GitHub's version into ours. Returns what changed locally.
  List<Change> mergeRemote(List<int> bytes) {
    final j = jsonDecode(utf8.decode(bytes));
    final c = _cutoff;
    final remote = <String, T>{
      for (final e in _decodeList(j is Map ? j['items'] : null))
        if (!(e.deleted && e.updatedAt < c && !_keepForever(e))) e.id: e,
    };
    final remoteJson = {for (final e in remote.values) e.id: jsonEncode(e.toJson())};
    purge();

    final changes = <Change>[];
    for (final r in remote.values) {
      final l = items[r.id];
      final rj = remoteJson[r.id]!;
      if (l == null) {
        items[r.id] = r;
        changes.add((before: null, after: r));
        continue;
      }
      final lj = jsonEncode(l.toJson());
      if (lj == rj) continue;
      final b = base[r.id];
      if (b == lj) {
        // only GitHub changed it
        items[r.id] = r;
        changes.add((before: l, after: r));
        continue;
      }
      if (b == rj) continue; // only we changed it → will push
      final T merged = b == null
          ? (r.updatedAt > l.updatedAt ? r : l)
          : fromJson(_merge3(jsonDecode(b) as Map<String, dynamic>, l.toJson(), r.toJson()));
      if (!identical(merged, l) && jsonEncode(merged.toJson()) != lj) {
        items[r.id] = merged;
        changes.add((before: l, after: merged));
      }
    }
    // Gone from GitHub (purged) and untouched here -> remove here too.
    for (final id in base.keys) {
      final l = items[id];
      if (remote.containsKey(id) || l == null) continue;
      if (jsonEncode(l.toJson()) == base[id]) {
        items.remove(id);
        if (!l.deleted) changes.add((before: l, after: l..deleted = true));
      }
    }
    base = remoteJson;
    dirty = _differsFromBase();
    rev++;
    return changes;
  }

  Map<String, String> snapshot() => {for (final e in items.values) e.id: jsonEncode(e.toJson())};

  /// Puts items back the way they were in [snap] (Undo).
  bool restore(Map<String, String> snap) {
    var changed = false;
    for (final id in {...items.keys, ...snap.keys}) {
      final cur = items[id];
      final old = snap[id];
      if ((cur == null ? null : jsonEncode(cur.toJson())) == old) continue;
      if (old == null) {
        cur!
          ..deleted = true
          ..updatedAt = nowMs();
      } else {
        items[id] = fromJson(jsonDecode(old) as Map<String, dynamic>)..updatedAt = nowMs();
      }
      changed = true;
    }
    if (changed) {
      dirty = true;
      rev++;
    }
    return changed;
  }
}

// ---------------------------------------------------------------------------
// Derived helper types
// ---------------------------------------------------------------------------

/// One ingredient of a recipe matched against the pantry.
class CookLine {
  CookLine(this.ing, this.item, this.need, this.needInItemUnit);
  final Ingredient ing;
  final PantryItem? item;
  final double? need;
  final double? needInItemUnit;

  bool get missing => item == null || item!.qty <= 0;
  bool get short => !missing && needInItemUnit != null && needInItemUnit! > item!.qty + 1e-9;
  bool get ok => !missing && !short;

  double? get take =>
      (item == null || needInItemUnit == null) ? null : min(needInItemUnit!, max(0.0, item!.qty));
}

class ShopLine {
  ShopLine({
    required this.name,
    this.ar,
    this.qty,
    this.unit = '',
    required this.kind,
    this.manual,
    this.override,
    this.recipes = const [],
    this.have,
    required this.key,
  });
  final String name;
  final String? ar;

  /// What to buy, in the shopping unit (null = not decided yet).
  final double? qty;
  final String unit;

  /// plan | low | out | extra
  final String kind;

  /// The entry itself for extras someone typed in.
  final ShopItem? manual;

  /// Amount/unit someone chose for an automatic line (list-only).
  final ShopItem? override;
  final String key;
  final List<Recipe> recipes;
  final PantryItem? have;

  String get label => showName(name, ar);

  String get note {
    if (kind == 'out') return tx('ran out', 'خلص');
    if (kind == 'low') return tx('only ${pretty(have?.qty, have?.unit ?? '')} left', 'باقي ${pretty(have?.qty, have?.unit ?? '')} بس');
    if (recipes.isEmpty) return '';
    final names = recipes.take(2).map((r) => r.label).join(isAr ? '، ' : ', ');
    return '${tx('for', 'لـ')} $names${recipes.length > 2 ? '…' : ''}';
  }
}

class _Need {
  _Need(this.name, this.ar, this.unit);
  final String name;
  final String? ar;
  final String unit;
  double amount = 0;
  bool hasAmount = false;
  final recipes = <Recipe>{};
}

// ---------------------------------------------------------------------------
// The app state. One instance in the UI isolate, a throwaway one in the
// Android background worker. Always works offline; GitHub is synced when
// reachable.
// ---------------------------------------------------------------------------

class AppStore extends ChangeNotifier {
  final pantry = Collection<PantryItem>('pantry', PantryItem.fromJson);
  final recipes = Collection<Recipe>('recipes', Recipe.fromJson);
  final plan = Collection<PlanEntry>('plan', PlanEntry.fromJson);
  final shopping = Collection<ShopItem>('shopping', ShopItem.fromJson);
  final words = Collection<Word>('dictionary', Word.fromJson);
  late final List<Collection<Entity>> _all = [words, pantry, recipes, plan, shopping];

  final settings = Settings();
  GitHub? _gh;
  late Directory _dir;
  bool ready = false;
  bool syncing = false;

  /// Did the last sync reach GitHub?
  bool online = false;
  String? syncError;
  DateTime? lastSync;
  List<String> _uploads = [];

  VoidCallback? onDataChanged;
  void Function(List<Change> changes)? onIncoming;

  Timer? _saveTimer, _syncTimer, _schedTimer;
  Future<void> _saving = Future.value();
  bool _again = false;

  bool get connected => _gh != null;
  String get repoLabel => '${settings.owner}/${settings.repo}';

  /// Local edits not yet on GitHub.
  int get pendingChanges => _all.where((c) => c.dirty).length + _uploads.length;

  // ------------------------------------------------------------------ setup

  Future<void> init() async {
    _dir = await getApplicationSupportDirectory();
    await Directory('${_dir.path}/images').create(recursive: true);
    await settings.load();
    _connect();
    for (final c in _all) {
      final f = _colFile(c);
      if (await f.exists()) {
        try {
          c.loadLocal(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
        } catch (e) {
          debugPrint('load ${c.name}: $e');
        }
      }
    }
    final up = File('${_dir.path}/uploads.json');
    if (await up.exists()) {
      try {
        _uploads = List<String>.from(jsonDecode(await up.readAsString()) as List);
      } catch (_) {}
    }
    _applyWords();
    ready = true;
    notifyListeners();
  }

  void _connect() {
    final s = settings;
    _gh = (s.token.isNotEmpty && s.owner.isNotEmpty && s.repo.isNotEmpty)
        ? GitHub(token: s.token, owner: s.owner, repo: s.repo)
        : null;
  }

  Future<void> connect({
    required String name,
    required String token,
    required String owner,
    required String repo,
  }) async {
    settings
      ..name = name
      ..token = token
      ..owner = owner
      ..repo = repo;
    await settings.save();
    _connect();
    notifyListeners();
    await sync();
  }

  Future<void> replaceToken(String token) async {
    settings.token = token.trim();
    await settings.save();
    _connect();
    notifyListeners();
    await sync();
  }

  Future<void> disconnect() async {
    settings
      ..token = ''
      ..owner = ''
      ..repo = '';
    await settings.save();
    _gh = null;
    for (final c in _all) {
      c.reset();
    }
    _uploads.clear();
    await _queueSave();
    notifyListeners();
  }

  // ---------------------------------------------------------- persistence

  File _colFile(Collection c) => File('${_dir.path}/${c.name}.json');

  Future<void> _queueSave() {
    _saveTimer?.cancel();
    return _saving = _saving.then((_) => _saveNow()).catchError((Object e) {
      debugPrint('save: $e');
    });
  }

  Future<void> _saveNow() async {
    for (final c in _all) {
      await _write(_colFile(c), jsonEncode(c.toLocal()));
    }
    await _write(File('${_dir.path}/uploads.json'), jsonEncode(_uploads));
  }

  Future<void> _write(File f, String s) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(s, flush: true);
    await tmp.rename(f.path);
  }

  void _changed() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _queueSave);
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 3), sync);
    _schedTimer?.cancel();
    _schedTimer = Timer(const Duration(seconds: 2), () => onDataChanged?.call());
  }

  void _put<T extends Entity>(Collection<T> c, T e) {
    e.updatedAt = nowMs();
    e.by = settings.name;
    c.put(e);
    _changed();
  }

  Snapshot snapshot() => {for (final c in _all) c.name: c.snapshot()};

  void restore(Snapshot snap) {
    var changed = false;
    for (final c in _all) {
      if (c.restore(snap[c.name] ?? const {})) changed = true;
    }
    if (changed) _changed();
  }

  // ----------------------------------------------------------------- sync

  Future<List<Change>> sync() async {
    final gh = _gh;
    if (gh == null) return const [];
    if (syncing) {
      _again = true;
      return const [];
    }
    syncing = true;
    notifyListeners();
    final changes = <Change>[];
    try {
      await _uploadPhotos(gh);
      for (final c in _all) {
        changes.addAll(await _pull(gh, c));
        if (identical(c, words)) _applyWords();
      }
      online = true;
      // Before pushing: give every new name its other language (offline
      // entries typed in one language get translated here, then pushed).
      await _translatePending();
      for (final c in _all) {
        await _push(gh, c);
      }
      lastSync = DateTime.now();
      syncError = null;
    } catch (e) {
      syncError = friendlyError(e);
      online = !isNetworkError(e);
      debugPrint('sync: $e');
    }
    syncing = false;
    await _queueSave();
    notifyListeners();
    if (online) unawaited(_prefetchPhotos(gh));
    if (changes.isNotEmpty) {
      _schedTimer?.cancel();
      onDataChanged?.call();
      onIncoming?.call(changes);
    }
    if (_again) {
      _again = false;
      unawaited(sync());
    }
    return changes;
  }

  Future<List<Change>> _pull(GitHub gh, Collection<Entity> c) async {
    final r = await gh.fetch(c.remotePath, etag: c.etag);
    switch (r.state) {
      case FetchState.notModified:
        return const [];
      case FetchState.missing:
        c.sha = null;
        c.etag = null;
        c.base = {};
        if (c.items.isNotEmpty) c.dirty = true;
        return const [];
      case FetchState.ok:
        final changes = c.mergeRemote(r.bytes);
        c.sha = r.sha;
        c.etag = r.etag;
        return changes;
    }
  }

  Future<void> _push(GitHub gh, Collection<Entity> c) async {
    for (var attempt = 0; attempt < 4 && c.dirty; attempt++) {
      final rev = c.rev;
      final (bytes, snap) = c.encodeRemote();
      try {
        final who = settings.name.isEmpty ? 'clementine' : settings.name;
        c.sha = await gh.put(c.remotePath, bytes, sha: c.sha, message: '$who: ${c.name}');
        c.etag = null;
        c.base = snap;
        if (c.rev == rev) c.dirty = false;
      } on ConflictException {
        // Someone pushed first: merge their version (like git pull), then retry.
        c.etag = null;
        await _pull(gh, c);
      }
    }
  }

  // ------------------------------------------------------- translations

  void _applyWords() {
    for (final w in words.live) {
      dict.learn(w.en, w.ar);
    }
  }

  /// Teach the app (and the family) that [en] is [ar].
  void learnWord(String en, String ar) {
    final e = en.trim(), a = ar.trim();
    if (e.isEmpty || a.isEmpty || isArabic(e) || !isArabic(a)) return;
    if (dict.toEn(a)?.toLowerCase() == e.toLowerCase() && dict.toAr(e) == a) return;
    final id = 'w-${dict.key(e).replaceAll(' ', '-')}';
    final w = words.items[id] ?? Word(id: id, en: e, ar: a);
    w
      ..en = e
      ..ar = a
      ..deleted = false;
    dict.learn(e, a);
    _put(words, w);
    _upgradeNames();
  }

  /// Typed food name (any language) -> stored (name, ar).
  /// "طحين" -> ("Flour", "طحين"); "Flour" -> ("Flour", null); unknown Arabic
  /// stays Arabic until a translation is learned.
  (String, String?) splitName(String typed) {
    final t = typed.trim();
    if (t.isEmpty) return ('', null);
    if (isArabic(t)) {
      final en = dict.toEn(t);
      return en != null ? (cap(en), t) : (t, t);
    }
    return (cap(t), dict.toAr(t));
  }

  /// Names from a bilingual field pair -> stored (English name, Arabic name).
  /// Either box may hold either language; empty sides are filled from the
  /// dictionary now and online before the next push.
  ({String name, String? ar, bool teach}) resolveNames(
    String main,
    String other, {
    String mainInitial = '',
    String otherInitial = '',
  }) {
    final m = main.trim();
    var o = other.trim();
    final mainChanged = m != mainInitial.trim();
    final otherChanged = o != otherInitial.trim();
    // Renamed but the translation box was left as it was: it described the
    // old name, so drop it and let the app translate the new one.
    if (mainChanged && !otherChanged) o = '';
    String? en, ar;
    for (final t in [m, o]) {
      if (t.isEmpty) continue;
      if (isArabic(t)) {
        ar ??= t;
      } else {
        en ??= t;
      }
    }
    final teach = en != null && ar != null && otherChanged && o.isNotEmpty;
    if (en == null && ar != null) en = dict.toEn(ar);
    if (ar == null && en != null) ar = dict.toAr(en);
    final name = en ?? ar;
    if (name == null) return (name: '', ar: null, teach: false);
    return (name: cap(name), ar: ar, teach: teach);
  }

  /// Gives names their missing language once we know it: Arabic-only names
  /// get their English (canonical) name, English names get their Arabic.
  /// Returns the new (name, ar) or null when nothing to fill.
  (String, String?)? _fill(String name, String? ar) {
    if (isArabic(name)) {
      final en = dict.toEn(name);
      return en == null ? null : (cap(en), ar ?? name);
    }
    if (ar == null || ar.isEmpty) {
      final a = dict.toAr(name);
      return a == null ? null : (name, a);
    }
    return null;
  }

  void _upgradeNames() {
    for (final p in pantry.live.toList()) {
      final f = _fill(p.name, p.ar);
      if (f != null) {
        p
          ..name = f.$1
          ..ar = f.$2;
        _put(pantry, p);
      }
    }
    for (final s in shopping.live.toList()) {
      final f = _fill(s.name, s.ar);
      if (f != null) {
        s
          ..name = f.$1
          ..ar = f.$2;
        _put(shopping, s);
      }
    }
    for (final r in recipes.live.toList()) {
      var touched = false;
      final f = _fill(r.name, r.nameAr);
      if (f != null) {
        r
          ..name = f.$1
          ..nameAr = f.$2;
        touched = true;
      }
      for (final i in r.ingredients) {
        final fi = _fill(i.name, i.ar);
        if (fi != null) {
          i
            ..name = fi.$1
            ..ar = fi.$2;
          touched = true;
        }
      }
      if (touched) _put(recipes, r);
    }
  }

  bool _translating = false;

  /// Fill in translations nobody knows yet (online, max a few per sync), then
  /// write both languages onto every item that's missing one.
  Future<void> _translatePending() async {
    if (_translating) return;
    if (!settings.onlineTranslate) {
      _upgradeNames();
      return;
    }
    _translating = true;
    try {
      final arWords = <String>{}; // Arabic needing English
      final enWords = <String>{}; // English needing Arabic
      void check(String name, String? ar) {
        if (isArabic(name)) {
          if (dict.toEn(name) == null) arWords.add(name.trim());
        } else if ((ar == null || ar.isEmpty) && dict.toAr(name) == null) {
          enWords.add(name.trim());
        }
      }

      for (final p in pantry.live) {
        check(p.name, p.ar);
      }
      for (final s in shopping.live) {
        check(s.name, s.ar);
      }
      for (final r in recipes.live) {
        check(r.name, r.nameAr);
        for (final i in r.ingredients) {
          check(i.name, i.ar);
        }
      }
      // At most 8 words per sync, looked up in parallel, never more than ~8 s
      // in total: a slow translation service must not hold up syncing.
      final jobs = <Future<void>>[
        for (final a in arWords.take(8))
          Translator.translate(a, from: 'ar', to: 'en').then((en) {
            if (en != null && !isArabic(en)) learnWord(cap(en.toLowerCase()), a);
          }),
        for (final e in enWords.take(8 - min(8, arWords.length)))
          Translator.translate(e, from: 'en', to: 'ar').then((ar) {
            if (ar != null && isArabic(ar)) learnWord(e, ar);
          }),
      ];
      if (jobs.isNotEmpty) {
        await Future.wait(jobs).timeout(const Duration(seconds: 8), onTimeout: () => const []);
      }
      _upgradeNames();
    } finally {
      _translating = false;
    }
  }

  // --------------------------------------------------------------- photos

  final Map<String, Future<File?>> _imgJobs = {};

  File _imgFile(String repoPath) => File('${_dir.path}/images/${repoPath.split('/').last}');

  /// Local file for a repo photo, downloading it once if needed.
  Future<File?> imageFile(String repoPath) {
    final f = _imgFile(repoPath);
    if (f.existsSync()) return Future.value(f);
    return _imgJobs.putIfAbsent(repoPath, () async {
      try {
        final gh = _gh;
        if (gh == null) return null;
        await f.writeAsBytes(await gh.raw(repoPath), flush: true);
        return f;
      } catch (e) {
        debugPrint('image $repoPath: $e');
        return null;
      } finally {
        // ignore: unawaited_futures
        Future(() => _imgJobs.remove(repoPath));
      }
    });
  }

  bool _prefetching = false;

  /// Download every recipe photo so recipes look right offline too.
  Future<void> _prefetchPhotos(GitHub gh) async {
    if (_prefetching) return;
    _prefetching = true;
    try {
      for (final r in recipes.live.toList()) {
        for (final p in r.photos) {
          if (!_imgFile(p).existsSync()) await imageFile(p);
        }
      }
    } finally {
      _prefetching = false;
    }
  }

  /// Copies a picked photo into the cache and queues its upload.
  Future<String> addPhoto(XFile x) async {
    final dot = x.name.lastIndexOf('.');
    var ext = dot >= 0 ? x.name.substring(dot + 1).toLowerCase() : 'jpg';
    if (ext.length > 4 || ext.isEmpty) ext = 'jpg';
    final path = 'images/${newId()}.$ext';
    await _imgFile(path).writeAsBytes(await x.readAsBytes(), flush: true);
    _uploads.add(path);
    unawaited(_queueSave());
    return path;
  }

  /// Photos waiting to go up to GitHub.
  int get pendingPhotos => _uploads.length;

  /// (done, total) while photos upload, else null.
  final photoProgress = ValueNotifier<(int, int)?>(null);

  Future<void>? _photoJob;

  /// Uploads queued photos right now (throws when offline — they stay queued).
  Future<void> uploadPhotosNow() async {
    final gh = _gh;
    if (gh == null) return;
    await _uploadPhotos(gh);
  }

  /// One upload at a time; sync and a manual upload share the same job.
  Future<void> _uploadPhotos(GitHub gh) =>
      _photoJob ??= _doUploadPhotos(gh).whenComplete(() {
        _photoJob = null;
        photoProgress.value = null;
      });

  static const _photoBatch = 10;

  Future<void> _doUploadPhotos(GitHub gh) async {
    final todo = List.of(_uploads);
    if (todo.isEmpty) return;
    var done = 0;
    photoProgress.value = (0, todo.length);
    for (var i = 0; i < todo.length; i += _photoBatch) {
      final batch = todo.skip(i).take(_photoBatch).toList();
      final files = <String, List<int>>{};
      for (final p in batch) {
        final f = _imgFile(p);
        if (await f.exists()) files[p] = await f.readAsBytes();
      }
      if (batch.length == 1 && files.isNotEmpty) {
        await _putPhoto(gh, batch.first, files.values.first);
      } else if (files.isNotEmpty) {
        try {
          await gh.commitFiles(files,
              message: '${settings.name}: ${files.length} photo${files.length == 1 ? '' : 's'}');
        } on GitHubException catch (e) {
          // e.g. an empty repo without a branch yet: fall back to one by one.
          debugPrint('batch photos: $e');
          for (final e in files.entries) {
            await _putPhoto(gh, e.key, e.value);
          }
        }
      }
      _uploads.removeWhere(batch.contains);
      done += batch.length;
      photoProgress.value = (done, todo.length);
      await _queueSave();
    }
  }

  Future<void> _putPhoto(GitHub gh, String path, List<int> bytes) async {
    try {
      await gh.put(path, bytes, message: '${settings.name}: photo');
    } on ConflictException {
      // already uploaded
    }
  }

  // --------------------------------------------------------------- pantry

  Map<String, PantryItem>? _index;
  int _indexRev = -1, _indexDictRev = -1;

  Map<String, PantryItem> get _pantryIndex {
    if (_index == null || _indexRev != pantry.rev || _indexDictRev != dict.rev) {
      final m = <String, PantryItem>{};
      for (final p in pantry.live) {
        m.putIfAbsent(dict.key(p.name), () => p);
        if (p.ar != null && p.ar!.isNotEmpty) m.putIfAbsent(dict.key(p.ar!), () => p);
      }
      _index = m;
      _indexRev = pantry.rev;
      _indexDictRev = dict.rev;
    }
    return _index!;
  }

  /// Finds a pantry item by name in either language.
  PantryItem? findPantry(String name, [String? ar]) {
    final idx = _pantryIndex;
    final k = dict.key(name);
    if (k.isNotEmpty && idx[k] != null) return idx[k];
    if (ar != null && ar.isNotEmpty) return idx[dict.key(ar)];
    return null;
  }

  static double _r(double v) => (v * 1000).roundToDouble() / 1000;

  void savePantry(PantryItem p) => _put(pantry, p);

  void removePantry(PantryItem p) {
    p.deleted = true;
    _put(pantry, p);
  }

  void bumpQty(PantryItem p, double delta) {
    p.qty = max(0.0, _r(p.qty + delta));
    _put(pantry, p);
  }

  /// "2 kg flour" / "٢ كيلو طحين" -> adds to existing flour or creates it.
  /// Returns null when nothing changed (existing item, no amount given).
  PantryItem? addPantryText(String text) {
    final parsed = parseLine(text);
    final typed = parsed.name.trim().isEmpty ? text.trim() : parsed.name.trim();
    if (typed.isEmpty) return null;
    final (name, ar) = splitName(typed);
    final revived = findPantry(name, ar) == null ? _removedByName(name, ar) : null;
    if (revived != null) {
      // removed earlier: bring it back with its barcodes, picture and settings
      _revive(revived);
      _addAmount(revived, parsed.qty ?? revived.lastBuy ?? 1, parsed.qty == null ? revived.unit : parsed.unit);
      savePantry(revived);
      return revived;
    }
    final existing = findPantry(name, ar);
    if (existing != null) {
      final q = parsed.qty;
      if (q == null) return null;
      final add = convert(q, parsed.unit, existing.unit);
      if (add != null) {
        existing.qty = _r(existing.qty + add);
      } else {
        existing
          ..qty = q
          ..unit = parsed.unit;
      }
      savePantry(existing);
      return existing;
    }
    final item = PantryItem(
      name: name,
      ar: ar,
      qty: parsed.qty ?? 1,
      unit: parsed.unit,
      category: guessCategory(name),
    );
    savePantry(item);
    return item;
  }

  ({List<PantryItem> low, List<PantryItem> expiring}) alerts() => (
        low: pantry.live.where((p) => p.needsRestock).toList(),
        expiring: pantry.live.where((p) => !p.isOut && (p.expiresIn ?? 99) <= 2).toList(),
      );

  // -------------------------------------------------------------- recipes

  Recipe? recipe(String? id) => recipes.get(id);

  void saveRecipe(Recipe r) => _put(recipes, r);

  void toggleFav(Recipe r) {
    r.fav = !r.fav;
    _put(recipes, r);
  }

  void removeRecipe(Recipe r) {
    r.deleted = true;
    _put(recipes, r);
    final today = dayKey(DateTime.now());
    for (final e in plan.live.toList()) {
      if (e.recipeId == r.id && e.status == 'planned' && e.date.compareTo(today) >= 0) {
        e.deleted = true;
        _put(plan, e);
      }
    }
  }

  // ----------------------------------------------------------------- plan

  static int _bySlot(PlanEntry a, PlanEntry b) => slots.indexOf(a.slot).compareTo(slots.indexOf(b.slot));

  List<PlanEntry> planFor(DateTime day) {
    final k = dayKey(day);
    return plan.live.where((e) => e.date == k).toList()..sort(_bySlot);
  }

  Map<String, List<PlanEntry>> planByDay() {
    final m = <String, List<PlanEntry>>{};
    for (final e in plan.live) {
      (m[e.date] ??= []).add(e);
    }
    for (final l in m.values) {
      l.sort(_bySlot);
    }
    return m;
  }

  String mealName(PlanEntry e) =>
      recipe(e.recipeId)?.label ?? (e.title == null ? tx('Meal', 'وجبة') : showName(e.title!));
  String mealIcon(PlanEntry e) => recipe(e.recipeId)?.icon ?? slotEmoji[e.slot] ?? '🍽️';

  PlanEntry addPlan(DateTime day, String slot, {String? recipeId, String? title, double? servings}) {
    String? t = title;
    if (t != null) t = splitName(t).$1;
    final e = PlanEntry(date: dayKey(day), slot: slot, recipeId: recipeId, title: t, servings: servings);
    _put(plan, e);
    return e;
  }

  void setStatus(PlanEntry e, String status) {
    e.status = status;
    e.cookedBy = status == 'cooked' ? settings.name : null;
    _put(plan, e);
  }

  void movePlan(PlanEntry e, DateTime day) {
    e.date = dayKey(day);
    _put(plan, e);
  }

  void removePlan(PlanEntry e) {
    e.deleted = true;
    _put(plan, e);
  }

  // ------------------------------------------------------------- cooking

  /// Pantry item an ingredient comes from: the one linked by hand, else by name.
  PantryItem? pantryFor(Ingredient ing) {
    final linked = ing.pantryId == null ? null : pantry.get(ing.pantryId);
    if (linked != null && !linked.deleted) return linked;
    return findPantry(ing.name, ing.ar);
  }

  CookLine _line(Ingredient ing, double factor) {
    final item = pantryFor(ing);
    final need = ing.qty == null ? null : ing.qty! * factor;
    final inItem = (item == null || need == null) ? null : convert(need, ing.unit, item.unit);
    return CookLine(ing, item, need, inItem);
  }

  List<CookLine> cookPreview(Recipe r, double factor) => [for (final i in r.ingredients) _line(i, factor)];

  bool canMake(Recipe r) => r.ingredients.isNotEmpty && cookPreview(r, 1).every((l) => l.ok);

  List<String> missingNames(Recipe r, [double factor = 1]) =>
      [for (final l in cookPreview(r, factor)) if (!l.ok) l.ing.label];

  /// Subtracts ingredients and marks the meal as cooked.
  void cook(Recipe r, List<CookLine> lines, {PlanEntry? entry, double? servings}) {
    for (final l in lines) {
      final it = l.item, t = l.take;
      if (it != null && t != null && t > 0) {
        it.qty = max(0.0, _r(it.qty - t));
        _put(pantry, it);
      }
    }
    if (entry != null) {
      entry.servings = servings ?? entry.servings;
      setStatus(entry, 'cooked');
    } else {
      _put(
        plan,
        PlanEntry(
          date: dayKey(DateTime.now()),
          slot: slotForNow(),
          recipeId: r.id,
          servings: servings,
          status: 'cooked',
          cookedBy: settings.name,
        ),
      );
    }
  }

  // ------------------------------------------------------- barcodes etc

  PantryItem? findByBarcode(String code) {
    final c = normalizeBarcode(code);
    if (c == null) return null;
    for (final p in pantry.live) {
      if (p.products.any((r) => r.code == c)) return p;
    }
    return null;
  }

  /// A removed item that still knows this barcode.
  PantryItem? _removedByBarcode(String code) {
    final c = normalizeBarcode(code);
    if (c == null) return null;
    for (final p in pantry.items.values) {
      if (p.deleted && p.products.any((r) => r.code == c)) return p;
    }
    return null;
  }

  /// A removed item with this name (still holding its metadata).
  PantryItem? _removedByName(String name, [String? ar]) {
    final keys = {dict.key(name), if (ar != null && ar.isNotEmpty) dict.key(ar)}..remove('');
    for (final p in pantry.items.values) {
      if (!p.deleted || p.isLeftover) continue;
      if (keys.contains(dict.key(p.name)) || (p.ar != null && keys.contains(dict.key(p.ar!)))) return p;
    }
    return null;
  }

  /// Brings a removed item back (empty), with all its products/picture/settings.
  PantryItem _revive(PantryItem p) {
    p
      ..deleted = false
      ..qty = 0;
    return p;
  }

  /// Live item with this name, or a removed one brought back.
  PantryItem? findOrRevive(String name, [String? ar]) {
    final live = findPantry(name, ar);
    if (live != null) return live;
    final removed = _removedByName(name, ar);
    return removed == null ? null : _revive(removed);
  }

  ProductRef? productByBarcode(PantryItem item, String code) {
    final c = normalizeBarcode(code);
    return item.products.where((r) => r.code == c).firstOrNull;
  }

  /// Adds [qty] [unit] to [item] (converted to the item's unit when possible).
  /// Returns what was actually added in the item's unit.
  double _addAmount(PantryItem item, double qty, String unit) {
    final add = convert(qty, unit, item.unit);
    if (add != null) {
      item.qty = _r(item.qty + add);
      return add;
    }
    if (item.qty <= 0) {
      // nothing left in the old unit: switch to the product's unit
      item
        ..qty = qty
        ..unit = unit;
      return qty;
    }
    final step = item.lastBuy ?? stepFor(item.unit);
    item.qty = _r(item.qty + step);
    return step;
  }

  /// Scan of a barcode we already know: add that product's pack size to its
  /// pantry item, no questions asked. null = unknown barcode.
  ({PantryItem item, double added})? scanKnown(String code) {
    var item = findByBarcode(code);
    if (item == null) {
      final removed = _removedByBarcode(code);
      if (removed == null) return null;
      item = _revive(removed); // removed earlier: comes back with its history
    }
    final ref = productByBarcode(item, code)!;
    final added = ref.qty != null
        ? _addAmount(item, ref.qty!, ref.unit)
        : _addAmount(item, item.lastBuy ?? stepFor(item.unit), item.unit);
    _put(pantry, item);
    return (item: item, added: added);
  }

  /// First scan of a new barcode: link it (with its pack size) to the item
  /// called [name] — an existing one, e.g. "Ketchup", or a new one — and add
  /// one pack. [original] = the product's name on the package.
  PantryItem addScanned({
    required String code,
    required String name,
    String? ar,
    String? original,
    double? qty,
    String unit = '',
    String? photo,
  }) {
    final known = scanKnown(code);
    if (known != null) return known.item;
    final ref = ProductRef(code: code, name: original ?? '', qty: qty, unit: unit);
    var item = findOrRevive(name, ar);
    if (item == null) {
      item = PantryItem(
        name: name,
        ar: ar,
        qty: qty ?? 1,
        unit: qty == null ? '' : unit,
        category: guessCategory(name),
        photo: photo,
        products: [ref],
      );
    } else {
      _addAmount(item, qty ?? item.lastBuy ?? stepFor(item.unit), qty == null ? item.unit : unit);
      _attach(item, ref);
      item.photo ??= photo;
    }
    _put(pantry, item);
    return item;
  }

  /// Sets an item's amount (adjust window).
  void setQty(PantryItem p, double qty) {
    p.qty = max(0.0, _r(qty));
    _put(pantry, p);
  }

  /// Saves edits to a linked product (name / pack size).
  void updateProduct(PantryItem item, ProductRef ref, {String? name, double? qty, String? unit}) {
    if (name != null) ref.name = name.trim();
    ref.qty = qty;
    if (unit != null) ref.unit = unit;
    _put(pantry, item);
  }

  /// Adds [ref] to [item] unless it's already there (same barcode or name).
  void _attach(PantryItem item, ProductRef ref) {
    final key = productKey(ref.name);
    for (final p in item.products) {
      final sameCode = ref.code != null && p.code == ref.code;
      final sameName = ref.code == null && key.isNotEmpty && productKey(p.name) == key;
      if (sameCode || sameName) {
        if (p.name.isEmpty && ref.name.isNotEmpty) p.name = ref.name;
        return;
      }
    }
    // the same barcode can only belong to one item
    if (ref.code != null) {
      for (final other in pantry.live) {
        if (!identical(other, item) && other.products.any((p) => p.code == ref.code)) {
          other.products.removeWhere((p) => p.code == ref.code);
          _put(pantry, other);
        }
      }
    }
    item.products.add(ref);
  }

  void attachProduct(PantryItem item, ProductRef ref) {
    _attach(item, ref);
    _put(pantry, item);
  }

  void detachProduct(PantryItem item, ProductRef ref) {
    item.products.remove(ref);
    _put(pantry, item);
  }

  /// [from] joins [into]: amounts add up, products (barcodes, names) move over.
  PantryItem mergeInto(PantryItem from, PantryItem into) {
    final add = convert(from.qty, from.unit, into.unit);
    into.qty = _r(into.qty + (add ?? (into.qty <= 0 ? from.qty : 0)));
    if (add == null && into.qty <= 0) into.unit = from.unit;
    for (final p in List.of(from.products)) {
      _attach(into, p);
    }
    into
      ..photo ??= from.photo
      ..icon ??= from.icon
      ..ar ??= from.ar;
    from.deleted = true;
    _put(pantry, from);
    _put(pantry, into);
    return into;
  }

  /// Normalised product text for matching package names:
  /// lowercase, no sizes ("500g", "1,5l"), no punctuation, no stray numbers.
  static String productKey(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\d+[.,]?\d*\s*(kg|g|gr|ml|l|ltr|cl|stk|st|x|pcs|pack)\b'), ' ')
      // keep Latin (incl. accents/umlauts) and Arabic letters
      .replaceAll(RegExp(r'[^a-zÀ-ɏ؀-ۿ ]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Saves downloaded/picked bytes as a repo photo (uploaded on next sync).
  Future<String> addPhotoBytes(List<int> bytes, {String ext = 'jpg'}) async {
    final path = 'images/${newId()}.$ext';
    await _imgFile(path).writeAsBytes(bytes, flush: true);
    _uploads.add(path);
    unawaited(_queueSave());
    return path;
  }

  /// "On the table": everyday items and leftovers, for one-tap use on Today.
  List<PantryItem> tableItems() => pantry.live
      .where((p) => (p.everyday || p.isLeftover) && !(p.isLeftover && p.isOut))
      .toList()
    ..sort((a, b) {
      if (a.isLeftover != b.isLeftover) return a.isLeftover ? -1 : 1;
      return a.label.compareTo(b.label);
    });

  double portionOf(PantryItem p) => p.portion ?? (p.unit == 'serving' ? 1 : stepFor(p.unit));

  /// Takes one portion of an everyday item / leftover out of the pantry.
  void useTable(PantryItem p) {
    p.qty = max(0.0, _r(p.qty - portionOf(p)));
    if (p.isLeftover && p.qty <= 0) p.deleted = true; // leftovers just disappear
    _put(pantry, p);
  }

  /// Leftovers of a cooked recipe go into the fridge for 3 days.
  PantryItem addLeftovers(Recipe r, int servings) {
    final existing = pantry.live.where((p) => p.leftoverOf == r.id).firstOrNull;
    final item = existing ??
        PantryItem(
          name: 'Leftover ${r.name}',
          ar: 'بواقي ${r.nameAr ?? dict.toAr(r.name) ?? r.name}',
          unit: 'serving',
          category: 'Fridge',
          icon: '🍱',
          leftoverOf: r.id,
        );
    item
      ..qty = _r((existing?.qty ?? 0) + servings)
      ..expires = dayKey(addDays(DateTime.now(), 3))
      ..deleted = false;
    _put(pantry, item);
    return item;
  }

  /// Meal slots this family plans, in day order.
  List<String> get mealSlots {
    final s = [for (final x in slots) if (settings.mealSlots.contains(x)) x];
    return s.isEmpty ? const ['dinner'] : s;
  }

  void setMealSlots(List<String> s) {
    settings.mealSlots = s;
    settings.save();
    notifyListeners();
    onDataChanged?.call();
  }

  /// Best default slot for a day: by time for today, else the first planned meal.
  String defaultSlot(DateTime day) {
    final enabled = mealSlots;
    if (daysBetween(DateTime.now(), day) == 0) {
      final now = slotForNow();
      if (enabled.contains(now)) return now;
      final later = enabled.where((s) => slots.indexOf(s) >= slots.indexOf(now));
      if (later.isNotEmpty) return later.first;
    }
    return enabled.contains('dinner') ? 'dinner' : enabled.first;
  }

  // ------------------------------------------------------- plan my week

  /// Suggestions for empty slots over the next [days] days.
  List<({DateTime day, String slot, Recipe recipe})> suggestWeek({int days = 7}) {
    final pool = recipes.live.where((r) => r.ingredients.isNotEmpty || r.steps.isNotEmpty).toList();
    if (pool.isEmpty) return const [];
    final today = dayOnly(DateTime.now());

    // last time each recipe was cooked/planned
    final last = <String, DateTime>{};
    for (final e in plan.live) {
      final id = e.recipeId;
      if (id == null || e.status == 'skipped') continue;
      final d = parseDay(e.date);
      if (last[id] == null || d.isAfter(last[id]!)) last[id] = d;
    }
    final expiring = {
      for (final p in pantry.live)
        if (!p.isOut && (p.expiresIn ?? 99) <= 4) dict.key(p.name),
    };

    double score(Recipe r, Set<String> usedThisWeek) {
      var s = 0.0;
      final lines = cookPreview(r, 1);
      if (lines.isNotEmpty) s += 4 * lines.where((l) => l.ok).length / lines.length;
      s += 2.5 * r.ingredients.where((i) => expiring.contains(dict.key(pantryFor(i)?.name ?? i.name))).length;
      if (r.fav) s += 1.5;
      final l = last[r.id];
      if (l != null) {
        final ago = daysBetween(l, today);
        if (ago >= 0 && ago < 10) s -= (10 - ago) * 0.5;
      } else {
        s += 0.5; // never cooked: worth a try
      }
      if (usedThisWeek.contains(r.id)) s -= 100;
      return s;
    }

    final byDay = planByDay();
    final used = <String>{
      for (var i = 0; i < days; i++)
        for (final e in byDay[dayKey(addDays(today, i))] ?? const <PlanEntry>[])
          if (e.recipeId != null) e.recipeId!,
    };
    final out = <({DateTime day, String slot, Recipe recipe})>[];
    for (var i = 0; i < days; i++) {
      final day = addDays(today, i);
      final taken = {for (final e in byDay[dayKey(day)] ?? const <PlanEntry>[]) e.slot};
      for (final slot in mealSlots) {
        if (taken.contains(slot)) continue;
        if (i == 0 && slots.indexOf(slot) < slots.indexOf(slotForNow())) continue; // already past
        final ranked = [...pool]..sort((a, b) => score(b, used).compareTo(score(a, used)));
        final pick = ranked.first;
        if (score(pick, used) < -50) continue; // everything used already
        used.add(pick.id);
        out.add((day: day, slot: slot, recipe: pick));
      }
    }
    return out;
  }

  /// Next-best alternative to [current] for a suggestion row.
  Recipe? alternative(Recipe current, Set<String> exclude) {
    final pool = recipes.live.where((r) => r.id != current.id && !exclude.contains(r.id)).toList()
      ..sort((a, b) {
        double s(Recipe r) {
          final lines = cookPreview(r, 1);
          return (lines.isEmpty ? 0 : lines.where((l) => l.ok).length / lines.length) + (r.fav ? 0.5 : 0);
        }

        return s(b).compareTo(s(a));
      });
    return pool.firstOrNull;
  }

  // ------------------------------------------------------------ shopping

  void addShop(String text) {
    final p = parseLine(text);
    final (name, ar) = splitName(p.name.trim().isEmpty ? text : p.name);
    if (name.isEmpty) return;
    _put(shopping, ShopItem(name: name, ar: ar, qty: p.qty, unit: p.unit));
  }

  void setShopDays(int days) {
    settings.shopDays = days;
    settings.save();
    notifyListeners();
  }

  /// The automatic shopping list: planned meals in the next [days] minus the
  /// pantry, plus running-low items, plus manual extras. Works offline.
  List<ShopLine> shoppingLines({int? days}) {
    final today = dayOnly(DateTime.now());
    final end = addDays(today, days ?? settings.shopDays);
    final needs = <String, _Need>{};
    for (final e in plan.live) {
      if (e.status != 'planned') continue;
      final d = parseDay(e.date);
      if (d.isBefore(today) || !d.isBefore(end)) continue;
      final r = recipes.get(e.recipeId);
      if (r == null) continue;
      final f = e.factor(r);
      for (final ing in r.ingredients) {
        // linked by hand to a pantry item: shop for that item
        final linked = ing.pantryId == null ? null : pantry.get(ing.pantryId);
        final (name, ar) = linked != null && !linked.deleted ? (linked.name, linked.ar) : (ing.name, ing.ar);
        final key = dict.key(name);
        if (key.isEmpty) continue;
        final n = needs.putIfAbsent(key, () => _Need(name, ar, ing.unit));
        n.recipes.add(r);
        final q = ing.qty;
        if (q == null) continue;
        final add = convert(q * f, ing.unit, n.unit);
        if (add != null) {
          n.amount += add;
          n.hasAmount = true;
        }
      }
    }

    // amounts/units chosen on the list for automatic lines
    final overrides = {
      for (final m in shopping.live)
        if (m.forKey != null) m.forKey!: m,
    };
    final out = <ShopLine>[];
    final planned = <String>{};
    needs.forEach((key, n) {
      final item = findPantry(n.name, n.ar);
      final lk = 'plan:$key';
      final ov = overrides[lk];
      double? qty;
      if (!n.hasAmount) {
        if (item != null && !item.isOut) return;
      } else {
        var have = 0.0;
        if (item != null) {
          have = convert(item.qty, item.unit, n.unit) ?? (item.qty > 0 ? double.infinity : 0.0);
        }
        final rem = n.amount - have;
        if (rem <= 1e-6) return;
        qty = roundUpNice(rem, n.unit);
      }
      planned.add(key);
      out.add(ShopLine(
        name: n.name,
        ar: n.ar,
        qty: ov != null ? ov.qty : qty,
        unit: ov != null ? ov.unit : n.unit,
        kind: 'plan',
        recipes: n.recipes.toList(),
        have: item,
        override: ov,
        key: lk,
      ));
    });

    // ⭐ essentials below their restock level: listed, amount up to you
    for (final p in pantry.live) {
      if (!p.needsRestock || p.isLeftover || planned.contains(dict.key(p.name))) continue;
      final lk = 'restock:${p.id}';
      final ov = overrides[lk];
      out.add(ShopLine(
        name: p.name,
        ar: p.ar,
        qty: ov?.qty,
        unit: ov?.unit ?? p.buyUnit ?? p.unit,
        kind: p.isOut ? 'out' : 'low',
        have: p,
        override: ov,
        key: lk,
      ));
    }
    for (final m in shopping.live) {
      if (m.forKey != null) continue;
      out.add(ShopLine(name: m.name, ar: m.ar, qty: m.qty, unit: m.unit, kind: 'extra', manual: m, key: 'extra:${m.id}'));
    }
    return out;
  }

  /// Stable id of a shopping line (in-store checklist, list-only amounts).
  static String lineKey(ShopLine l) => l.key;

  /// [qty] [unit] expressed in the item's own unit, using real conversions
  /// (g↔kg…) or the item's learned pack size (1 pack = 5 pcs).
  double? toItemUnits(PantryItem item, double qty, String unit) {
    final c = convert(qty, unit, item.unit);
    if (c != null) return c;
    final f = item.buyFactor;
    if (f != null && item.buyUnit == unit) return qty * f;
    return null;
  }

  /// True when [unit] can't be converted to the item's unit without a pack size.
  bool needsPackSize(PantryItem? item, String unit) =>
      item != null && item.unit != unit && convert(1, unit, item.unit) == null;

  /// Remembers "1 [unit] = [factor] × item unit" for this item.
  void setPackSize(PantryItem item, String unit, double factor) {
    item
      ..buyUnit = unit
      ..buyFactor = factor;
    _put(pantry, item);
  }

  /// Sets what to buy for a line — only the list changes, never the pantry.
  void planPurchase(ShopLine l, double? qty, String unit) {
    final m = l.manual;
    if (m != null) {
      m
        ..qty = qty
        ..unit = unit;
      _put(shopping, m);
      return;
    }
    final ov = l.override ?? ShopItem(name: l.name, ar: l.ar, forKey: l.key);
    ov
      ..qty = qty
      ..unit = unit
      ..deleted = false;
    _put(shopping, ov);
  }

  /// Takes a line off the list without touching the pantry.
  void dropLine(ShopLine l) {
    final e = l.manual ?? l.override;
    if (e == null) return;
    e.deleted = true;
    _put(shopping, e);
  }

  /// Shopping mode "Done": everything ticked goes into the pantry.
  int buyAll(List<ShopLine> lines) {
    var n = 0;
    for (final l in lines) {
      receive(l);
      n++;
    }
    return n;
  }

  /// Bought: [qty] [unit] (default: what the line says) go into the pantry,
  /// converted to the item's unit (3 packs → 15 pcs). The line then goes away.
  PantryItem receive(ShopLine l, {double? qty, String? unit}) {
    var item = l.have ?? findOrRevive(l.name, l.ar);
    var q = qty ?? l.qty;
    var u = unit ?? l.unit;
    if (q == null) {
      // nothing decided: the usual amount
      q = item?.lastBuy ?? (item != null ? defaultBuy(item.unit) : 1);
      u = item?.unit ?? u;
    }
    if (item == null) {
      item = PantryItem(name: l.name, ar: l.ar, qty: q, unit: u, category: guessCategory(l.name));
      item.lastBuy = q;
    } else {
      final add = toItemUnits(item, q, u);
      if (add != null) {
        item.qty = _r(item.qty + add);
        item.lastBuy = add;
      } else if (item.qty <= 0) {
        item
          ..qty = q
          ..unit = u;
      } else {
        item.qty = _r(item.qty + (item.lastBuy ?? stepFor(item.unit)));
      }
    }
    _put(pantry, item);
    final e = l.manual ?? l.override;
    if (e != null) {
      e.deleted = true;
      _put(shopping, e);
    }
    return item;
  }
}
