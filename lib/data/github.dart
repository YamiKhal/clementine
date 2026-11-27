import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../i18n.dart';

class GitHubException implements Exception {
  GitHubException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => 'GitHub $status: $message';
}

/// The file changed on GitHub since we last read it (sha mismatch).
class ConflictException extends GitHubException {
  ConflictException(super.status, super.message);
}

enum FetchState { ok, notModified, missing }

class Fetched {
  Fetched(this.state, {this.bytes = const [], this.sha, this.etag});
  final FetchState state;
  final List<int> bytes;
  final String? sha;
  final String? etag;
}

/// Tiny GitHub REST client: the private repo is our database.
/// Uses the Contents API with sha-based optimistic locking.
class GitHub {
  GitHub({required this.token, required this.owner, required this.repo})
      : _c = http.Client();

  final String token;
  final String owner;
  final String repo;
  final http.Client _c;

  static const _host = 'api.github.com';
  static const _timeout = Duration(seconds: 30);

  Map<String, String> _h([Map<String, String>? extra]) => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'clementine-pantry-app',
        ...?extra,
      };

  Uri _contents(String path) =>
      Uri.https(_host, '/repos/$owner/$repo/contents/$path');

  void _check(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    var msg = r.reasonPhrase ?? 'error';
    try {
      msg = (jsonDecode(r.body) as Map)['message']?.toString() ?? msg;
    } catch (_) {}
    throw GitHubException(r.statusCode, msg);
  }

  /// Login of the token owner. Also validates the token.
  Future<String> login() async {
    final r = await _c.get(Uri.https(_host, '/user'), headers: _h()).timeout(_timeout);
    _check(r);
    return (jsonDecode(r.body) as Map)['login'] as String;
  }

  Future<bool> repoExists() async {
    final r = await _c
        .get(Uri.https(_host, '/repos/$owner/$repo'), headers: _h())
        .timeout(_timeout);
    if (r.statusCode == 404) return false;
    _check(r);
    return true;
  }

  Future<void> createRepo(String login) async {
    final uri = owner.toLowerCase() == login.toLowerCase()
        ? Uri.https(_host, '/user/repos')
        : Uri.https(_host, '/orgs/$owner/repos');
    final r = await _c
        .post(uri,
            headers: _h({'Content-Type': 'application/json'}),
            body: jsonEncode({
              'name': repo,
              'private': true,
              'auto_init': true,
              'description': 'Clementine family pantry data 🍊',
            }))
        .timeout(_timeout);
    _check(r);
  }

  /// Reads a file. Pass the last [etag] to get a cheap 304 when unchanged
  /// (304s don't count against the rate limit).
  Future<Fetched> fetch(String path, {String? etag}) async {
    final r = await _c
        .get(_contents(path), headers: _h({if (etag != null) 'If-None-Match': etag}))
        .timeout(_timeout);
    if (r.statusCode == 304) return Fetched(FetchState.notModified);
    if (r.statusCode == 404) return Fetched(FetchState.missing);
    _check(r);
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final sha = j['sha'] as String;
    final content = (j['content'] as String?) ?? '';
    final size = (j['size'] as num?)?.toInt() ?? 0;
    final bytes = (content.isEmpty && size > 0)
        ? await _blob(sha) // files > 1 MB come without inline content
        : base64.decode(content.replaceAll(RegExp(r'\s'), ''));
    return Fetched(FetchState.ok, bytes: bytes, sha: sha, etag: r.headers['etag']);
  }

  Future<List<int>> _blob(String sha) async {
    final r = await _c
        .get(Uri.https(_host, '/repos/$owner/$repo/git/blobs/$sha'),
            headers: _h({'Accept': 'application/vnd.github.raw'}))
        .timeout(_timeout);
    _check(r);
    return r.bodyBytes;
  }

  /// Raw bytes of a file (photos).
  Future<List<int>> raw(String path) async {
    final r = await _c
        .get(_contents(path), headers: _h({'Accept': 'application/vnd.github.raw'}))
        .timeout(const Duration(seconds: 90));
    _check(r);
    return r.bodyBytes;
  }

  /// Creates or updates a file. Returns the new blob sha.
  /// Throws [ConflictException] when [sha] is stale.
  Future<String> put(String path, List<int> bytes,
      {String? sha, String message = 'update'}) async {
    final r = await _c
        .put(_contents(path),
            headers: _h({'Content-Type': 'application/json'}),
            body: jsonEncode({
              'message': message,
              'content': base64.encode(bytes),
              if (sha != null) 'sha': sha,
            }))
        .timeout(const Duration(seconds: 90));
    if (r.statusCode == 409 || (r.statusCode == 422 && r.body.contains('sha'))) {
      throw ConflictException(r.statusCode, 'File changed on GitHub');
    }
    _check(r);
    return ((jsonDecode(r.body) as Map)['content'] as Map)['sha'] as String;
  }
}

/// Code that lets another family device join the same repo.
/// Contains the token — share it privately.
class Invite {
  const Invite(this.owner, this.repo, this.token);
  final String owner, repo, token;

  String encode() {
    final raw = jsonEncode({'o': owner, 'r': repo, 't': token});
    return 'CLEM-${base64Url.encode(utf8.encode(raw)).replaceAll('=', '')}';
  }

  static Invite decode(String code) {
    try {
      var t = code.trim().replaceAll(RegExp(r'\s'), '');
      if (t.startsWith('CLEM-')) t = t.substring(5);
      final j = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(t))))
          as Map<String, dynamic>;
      return Invite(j['o'] as String, j['r'] as String, j['t'] as String);
    } catch (_) {
      throw FormatException(tx('That invite code looks off 🤔', 'رمز الدعوة غير صحيح 🤔'));
    }
  }
}

bool isNetworkError(Object e) =>
    e is SocketException || e is TimeoutException || e is http.ClientException || e is HandshakeException;

String friendlyError(Object e) {
  if (e is FormatException) return e.message;
  if (e is ConflictException) return tx('Someone saved at the same time — retrying', 'حدا حفظ بنفس الوقت — عم نعيد المحاولة');
  if (e is GitHubException) {
    return switch (e.status) {
      401 => tx('GitHub rejected the token. Replace it in Settings.', 'GitHub رفض الرمز. غيّره من الإعدادات.'),
      403 => tx('GitHub says no (${e.message}). Check token permissions.', 'GitHub رفض الطلب (${e.message}). تأكد من صلاحيات الرمز.'),
      404 => tx("Repository not found, or the token can't see it.", 'المستودع غير موجود أو الرمز لا يصل إليه.'),
      _ => 'GitHub ${e.status}: ${e.message}',
    };
  }
  if (isNetworkError(e)) return tx('Offline — changes are saved on this device', 'بدون إنترنت — التعديلات محفوظة على الجهاز');
  return e.toString();
}
