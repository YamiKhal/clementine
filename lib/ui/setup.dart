import 'package:flutter/material.dart';

import '../data/github.dart';
import '../globals.dart';
import '../i18n.dart';
import '../services/notifications.dart';
import '../theme.dart';
import 'bilingual.dart';
import 'kit.dart';

/// First run: join with an invite code, or connect a new private repo.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _name = TextEditingController(text: store.settings.name);
  final _code = TextEditingController();
  final _token = TextEditingController();
  final _repo = TextEditingController();
  bool _join = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _code, _token, _repo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _go() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(
          () => _error = tx('Tell us your name first 🙂', 'قلنا اسمك أول 🙂'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String token, owner, repo;
      if (_join) {
        final inv = Invite.decode(_code.text);
        token = inv.token;
        owner = inv.owner;
        repo = inv.repo;
      } else {
        token = _token.text.trim();
        if (token.isEmpty)
          throw FormatException(
              tx('Paste your GitHub token 🔑', 'الصق رمز GitHub 🔑'));
        final parts = _repo.text.trim().split('/');
        owner = parts.length == 2 ? parts[0].trim() : '';
        repo = parts.last.trim();
      }
      final login = await GitHub(token: token, owner: '', repo: '').login();
      if (owner.isEmpty) owner = login;
      if (repo.isEmpty) repo = 'clementine-data';
      final gh = GitHub(token: token, owner: owner, repo: repo);
      if (!await gh.repoExists()) {
        if (_join)
          throw FormatException(tx('That family space can\'t be found 🤔',
              'ما لقينا مساحة العيلة 🤔'));
        try {
          await gh.createRepo(login);
        } catch (_) {
          throw FormatException(tx(
              'Couldn\'t create $owner/$repo. Create it as a private repo on github.com, then try again.',
              'ما قدرنا ننشئ $owner/$repo. أنشئه كمستودع خاص على github.com وجرب مرة تانية.'));
        }
      }
      await store.connect(name: name, token: token, owner: owner, repo: repo);
      await Notifs.requestPermission();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Stack(children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                          child: Image.asset('assets/icon.png',
                              width: 120, height: 120)),
                      const SizedBox(height: 10),
                      Text(tx('Clementine', 'كليمنتين'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                  fontWeight: FontWeight.w900, color: C.brown)),
                      Text(
                          tx('our little family kitchen', 'مطبخ عيلتنا الصغير'),
                          textAlign: TextAlign.center,
                          style: mutedStyle),
                      const SizedBox(height: 28),
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: deco(
                            tx('Your name (Mom, Dad, …)',
                                'اسمك (ماما، بابا، …)'),
                            icon: Icons.face_rounded),
                      ),
                      const SizedBox(height: 14),
                      Center(
                        child: Wrap(children: [
                          cuteChip(tx('👪 Join family', '👪 انضم للعيلة'),
                              selected: _join,
                              onTap: () => setState(() => _join = true)),
                          cuteChip(tx('🌱 Start fresh', '🌱 ابدأ من جديد'),
                              selected: !_join,
                              onTap: () => setState(() => _join = false)),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      if (_join)
                        TextField(
                          controller: _code,
                          minLines: 1,
                          maxLines: 3,
                          decoration: deco(
                              tx('Paste invite code', 'الصق رمز الدعوة'),
                              icon: Icons.key_rounded),
                        )
                      else ...[
                        TextField(
                          controller: _token,
                          obscureText: true,
                          decoration: deco(tx('GitHub token', 'رمز GitHub'),
                              icon: Icons.key_rounded),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _repo,
                          decoration: deco(
                              tx('owner/repo  (optional)',
                                  'owner/repo  (اختياري)'),
                              icon: Icons.inventory_2_outlined),
                        ),
                      ],
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: C.blush, fontWeight: FontWeight.w700)),
                        ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _go,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.white))
                            : Text(tx("Let's cook 🍊", 'يلا نطبخ 🍊')),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _join
                            ? tx(
                                'Whoever set up Clementine can copy an invite code in Settings → Invite family.',
                                'اللي جهّز كليمنتين بيقدر ينسخ رمز الدعوة من الإعدادات ← ادعُ العيلة.')
                            : tx(
                                'Make a token at github.com → Settings → Developer settings → Fine-grained tokens. '
                                    'Give it one private repo with "Contents: Read and write". '
                                    'Leave repo empty to use <you>/clementine-data.',
                                'اعمل رمز من github.com ← Settings ← Developer settings ← Fine-grained tokens. '
                                    'اعطيه مستودع خاص واحد مع صلاحية "Contents: Read and write". '
                                    'اترك المستودع فاضي لنستخدم <you>/clementine-data.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: C.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const PositionedDirectional(top: 12, end: 16, child: LangButton()),
          ]),
        ),
      );
}
