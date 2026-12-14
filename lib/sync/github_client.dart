// GitHub REST API の contents エンドポイントで data.json を読み書きする
//
// トークンの扱い：
//  - 通信の Authorization ヘッダーにだけ使う。例外・ログ・画面の文言には一切入れない
//  - 失敗は SyncError（種類）と HTTP ステータス番号だけで伝える（レスポンス本文も出さない）

import 'dart:convert';

import 'package:http/http.dart' as http;

const String kSyncFilePath = 'data.json';
const String kDefaultSyncRepo = 'sou721/dayc-data';

/// 同期が失敗した理由（画面では決まった文言に置き換える）
enum SyncError {
  /// リポジトリ名かトークンが未設定
  notConfigured,

  /// リポジトリ名の形が違う（owner/name）
  badRepoName,

  /// 電波がない・つながらない
  network,

  /// トークンが無効・期限切れ（401）
  badToken,

  /// 権限が足りない・回数制限（403）
  forbidden,

  /// リポジトリが見つからない（名前違い、またはトークンにそのリポジトリの権限がない）
  repoNotFound,

  /// data.json が読めない形（上書きしない）
  badData,

  /// ほかの端末と同時に書き込んで、やり直しても合わなかった
  conflict,

  /// そのほかのサーバーエラー
  server,
}

class SyncException implements Exception {
  final SyncError error;
  final int? status;
  const SyncException(this.error, [this.status]);

  /// 秘密を含まない説明（トークンや本文は入れない）
  @override
  String toString() => 'SyncException(${error.name}${status == null ? '' : ', $status'})';
}

/// リポジトリにある data.json
class RemoteFile {
  final String sha;
  final String text;
  const RemoteFile(this.sha, this.text);
}

final _repoRe = RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]{1,100}$');

bool isValidRepoName(String s) => _repoRe.hasMatch(s) && !s.endsWith('/.') && !s.endsWith('/..');

class GitHubContentsClient {
  GitHubContentsClient({required this.repo, required this._token, http.Client? client, DateTime Function()? clock})
    : _client = client ?? http.Client(),
      _clock = clock ?? DateTime.now {
    if (!isValidRepoName(repo)) throw const SyncException(SyncError.badRepoName);
  }

  final String repo;
  final String _token;
  final http.Client _client;
  final DateTime Function() _clock;

  static const _apiHost = 'api.github.com';

  Map<String, String> _headers({String accept = 'application/vnd.github+json'}) => {
    'Authorization': 'Bearer $_token',
    'Accept': accept,
    'X-GitHub-Api-Version': '2022-11-28',
  };

  Uri _contentsUri({bool bust = false}) => Uri.https(_apiHost, '/repos/$repo/contents/$kSyncFilePath', {
    // ブラウザなどのキャッシュを使わず、毎回最新を読む
    if (bust) 't': '${_clock().millisecondsSinceEpoch}',
  });

  Future<http.Response> _send(Future<http.Response> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 20));
    } catch (_) {
      // 例外の中身（URL など）は捨て、種類だけ伝える
      throw const SyncException(SyncError.network);
    }
  }

  Never _fail(int status) {
    switch (status) {
      case 401:
        throw SyncException(SyncError.badToken, status);
      case 403:
      case 429:
        throw SyncException(SyncError.forbidden, status);
      case 404:
        throw SyncException(SyncError.repoNotFound, status);
      case 409:
        throw SyncException(SyncError.conflict, status);
      default:
        throw SyncException(SyncError.server, status);
    }
  }

  /// data.json を読む。ファイルがまだ無ければ null。
  Future<RemoteFile?> read() async {
    final res = await _send(() => _client.get(_contentsUri(bust: true), headers: _headers()));
    if (res.statusCode == 404) {
      // ファイルが無いのか、リポジトリが無い（見えない）のかを確かめる
      final repoRes = await _send(
        () => _client.get(
          Uri.https(_apiHost, '/repos/$repo', {'t': '${_clock().millisecondsSinceEpoch}'}),
          headers: _headers(),
        ),
      );
      if (repoRes.statusCode == 200) return null;
      _fail(repoRes.statusCode);
    }
    if (res.statusCode != 200) _fail(res.statusCode);

    final Object? j;
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const SyncException(SyncError.badData);
    }
    if (j is! Map || j['type'] != 'file' || j['sha'] is! String) throw const SyncException(SyncError.badData);
    final sha = j['sha'] as String;
    final content = (j['content'] as String?) ?? '';
    final size = (j['size'] as int?) ?? 0;

    if (content.isEmpty && size > 0) {
      // 1MB を超えると content が空になるので、生のファイルを取り直す
      final raw = await _send(
        () => _client.get(_contentsUri(bust: true), headers: _headers(accept: 'application/vnd.github.raw+json')),
      );
      if (raw.statusCode != 200) _fail(raw.statusCode);
      return RemoteFile(sha, utf8.decode(raw.bodyBytes));
    }
    try {
      return RemoteFile(sha, utf8.decode(base64.decode(content.replaceAll(RegExp(r'\s'), ''))));
    } catch (_) {
      throw const SyncException(SyncError.badData);
    }
  }

  /// data.json を書く。[sha] は読んだときのもの（無ければ新規作成）。ほかの端末が先に書いていたら conflict。
  Future<void> write(String text, {String? sha}) async {
    final body = jsonEncode({
      'message': 'Sync data from まるっと一日',
      'content': base64.encode(utf8.encode(text)),
      'sha': ?sha,
    });
    final res = await _send(
      () => _client.put(_contentsUri(), headers: {..._headers(), 'Content-Type': 'application/json'}, body: body),
    );
    if (res.statusCode == 200 || res.statusCode == 201) return;
    // sha が古い（ほかの端末が先に書いた）と 409 か 422 になる
    if (res.statusCode == 409 || res.statusCode == 422) throw SyncException(SyncError.conflict, res.statusCode);
    _fail(res.statusCode);
  }
}
