// GitHub の非公開リポジトリ（data.json）を使った同期
//
// タイミング：起動時・アプリに戻ってきたとき・変更してから数秒後・「今すぐ同期」
// 手順：読む → 端末のデータと合わせる → 端末に当てはめる → 違いがあれば書く
//   ほかの端末が先に書いていたら（sha が古い）、読み直してやり直す
// 失敗しても端末のデータは消さない（合わせた結果は、端末に元からあったものを必ず含む）
//
// トークンは端末の中（SharedPreferences）にだけ保存する。同期データ・ログ・エラー文言には入れない。

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../store.dart';
import 'github_client.dart';
import 'records.dart';

class SyncService extends ChangeNotifier {
  SyncService({
    required this.store,
    this._clientFactory,
    this.debounce = const Duration(seconds: 4),
    this.minInterval = const Duration(seconds: 10),
  }) {
    final last = store.prefs.getInt(_kLastAt);
    _lastSyncAt = last == null ? null : DateTime.fromMillisecondsSinceEpoch(last);
  }

  final AppStore store;
  final http.Client Function()? _clientFactory;

  /// 変更してから同期するまでの待ち時間
  final Duration debounce;

  /// 自動の同期（起動・復帰）をくり返しすぎないための間隔
  final Duration minInterval;

  // 端末の中だけに保存する項目
  static const _kRepo = 'syncRepo';
  static const _kToken = 'syncToken';
  static const _kLastAt = 'syncLastAt';
  static const _kFirstDoneRepo = 'syncFirstDoneRepo';

  DateTime? _lastSyncAt;
  DateTime? _lastAttempt;
  SyncError? _lastError;
  Future<SyncError?>? _running;
  bool _again = false;
  Timer? _timer;

  String get repo => store.prefs.getString(_kRepo) ?? kDefaultSyncRepo;
  bool get hasToken => (store.prefs.getString(_kToken) ?? '').isNotEmpty;
  bool get configured => hasToken && isValidRepoName(repo);
  DateTime? get lastSyncAt => _lastSyncAt;
  SyncError? get lastError => _lastError;
  bool get syncing => _running != null;

  /// リポジトリ名とトークンを保存する。[token] が空なら今のトークンを残す。
  void saveConfig({required String repo, String? token}) {
    final r = repo.trim();
    if (r != this.repo) {
      store.prefs.setString(_kRepo, r);
      _lastSyncAt = null;
      store.prefs.remove(_kLastAt);
    }
    final t = token?.trim() ?? '';
    if (t.isNotEmpty) store.prefs.setString(_kToken, t);
    _lastError = null;
    notifyListeners();
  }

  /// トークンを端末から消す（同期は止まる。予定などのデータはそのまま）
  void clearToken() {
    store.prefs.remove(_kToken);
    _timer?.cancel();
    notifyListeners();
  }

  /// 変更があったときに呼ぶ：少し待ってから同期する（続けて変更したらまとめて1回）
  void scheduleSoon() {
    if (!configured) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => sync(force: true));
  }

  /// 同期する。設定がなければ何もしない。自動のときは間隔が短すぎれば飛ばす（[force] で必ず行う）。
  /// 戻り値は失敗の理由（成功・飛ばしたときは null）。
  Future<SyncError?> sync({bool force = false}) {
    if (!configured) return Future.value(null);
    final running = _running;
    if (running != null) {
      _again = true; // 実行中に変更があった分は、終わってからもう一度
      return running;
    }
    final now = store.clock();
    final last = _lastAttempt;
    if (!force && last != null && now.difference(last) < minInterval) return Future.value(null);
    _lastAttempt = now;
    final f = _runLoop();
    _running = f;
    notifyListeners();
    return f.whenComplete(() {
      _running = null;
      notifyListeners();
    });
  }

  /// 「今すぐ同期」用：設定がなければ notConfigured を返す
  Future<SyncError?> syncNow() {
    if (!configured) return Future.value(isValidRepoName(repo) ? SyncError.notConfigured : SyncError.badRepoName);
    return sync(force: true);
  }

  Future<SyncError?> _runLoop() async {
    SyncError? err;
    do {
      _again = false;
      err = await _runOnce();
    } while (_again && err == null);
    return err;
  }

  Future<SyncError?> _runOnce() async {
    final token = store.prefs.getString(_kToken) ?? '';
    final repoName = repo;
    http.Client? client;
    try {
      client = _clientFactory?.call() ?? http.Client();
      final gh = GitHubContentsClient(repo: repoName, token: token, client: client, clock: store.clock);
      for (var attempt = 0; attempt < 4; attempt++) {
        final remote = await gh.read();
        final SyncData remoteData;
        try {
          remoteData = remote == null ? {} : decodeSyncText(remote.text);
        } on FormatException {
          throw const SyncException(SyncError.badData);
        }

        // ここから当てはめまで await しない（途中の変更を取りこぼさないため）
        final first = store.prefs.getString(_kFirstDoneRepo) != repoName;
        final local = store.syncSnapshot();
        final now = store.clock().millisecondsSinceEpoch;
        final merged = mergeSyncData(local, remoteData, preferRemoteOnTie: first);
        if (first) {
          joinDiaryForFirstSync(merged, local, remoteData, now);
          dedupeForFirstSync(merged, now);
        }
        dedupeEvents(merged, now);
        if (!sameSyncData(merged, local)) store.applySyncData(merged);

        if (remote == null || !sameSyncData(merged, remoteData)) {
          try {
            await gh.write(encodeSyncText(merged), sha: remote?.sha);
          } on SyncException catch (e) {
            if (e.error == SyncError.conflict) continue; // ほかの端末が先に書いた → 読み直す
            rethrow;
          }
        }
        store.prefs.setString(_kFirstDoneRepo, repoName);
        _lastSyncAt = store.clock();
        store.prefs.setInt(_kLastAt, _lastSyncAt!.millisecondsSinceEpoch);
        _lastError = null;
        return null;
      }
      throw const SyncException(SyncError.conflict);
    } on SyncException catch (e) {
      _lastError = e.error;
      return e.error;
    } catch (_) {
      // 予期しない失敗。中身（秘密が混ざるかもしれない）は捨てる
      _lastError = SyncError.server;
      return SyncError.server;
    } finally {
      client?.close();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class SyncScope extends InheritedNotifier<SyncService> {
  const SyncScope({super.key, required SyncService sync, required super.child}) : super(notifier: sync);

  static SyncService? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SyncScope>()?.notifier;
}
