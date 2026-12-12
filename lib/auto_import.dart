// 予定ファイル（同じサイトの schedule.txt）の自動取り込み
//  - アプリの起動時と、アプリに戻ってきたときに読み込む
//  - URL に時刻を付け、no-store で取得して、毎回最新を読む
//  - 取り込みの判断（記録済みの行は飛ばす・重なりチェック）は AppStore.autoImportText

import 'dart:async';

import 'auto_import/fetch_stub.dart' if (dart.library.js_interop) 'auto_import/fetch_web.dart' as platform;
import 'store.dart';

/// 予定ファイルの中身を返す。取れなかったら null。
typedef ScheduleFetcher = Future<String?> Function(Uri url);

/// この端末で自動取り込みが動くか（Web 版のみ）
bool get scheduleFileSupported => platform.scheduleFileSupported;

const String kScheduleFileName = 'schedule.txt';

/// キャッシュされないよう、毎回ちがう URL にする。相対 URL なのでアプリと同じ場所（例 /First-R/）を指す。
Uri scheduleFileUrl(DateTime now) =>
    Uri(path: kScheduleFileName, queryParameters: {'t': '${now.millisecondsSinceEpoch}'});

class AutoImporter {
  AutoImporter({
    required this.store,
    ScheduleFetcher? fetch,
    this.minInterval = const Duration(seconds: 10),
    DateTime Function()? clock,
  }) : _fetch = fetch ?? (scheduleFileSupported ? platform.fetchScheduleFile : null),
       _clock = clock ?? DateTime.now;

  final AppStore store;
  final ScheduleFetcher? _fetch;

  /// 戻ってくるたびに読みに行きすぎないための間隔
  final Duration minInterval;
  final DateTime Function() _clock;

  DateTime? _lastRun;
  Future<AutoImportResult?>? _running;

  bool get enabled => _fetch != null && store.settings.autoImport;

  /// 読み込んで取り込む。オフ・取得失敗・間隔が短すぎるときは null。
  Future<AutoImportResult?> run({bool force = false}) {
    if (!enabled) return Future.value(null);
    if (_running != null) return Future.value(null); // 読み込み中（結果は先に呼んだほうが受け取る）
    final now = _clock();
    final last = _lastRun;
    if (!force && last != null && now.difference(last) < minInterval) return Future.value(null);
    _lastRun = now;
    final f = _runOnce(now);
    _running = f;
    return f.whenComplete(() => _running = null);
  }

  Future<AutoImportResult?> _runOnce(DateTime now) async {
    String? text;
    try {
      text = await _fetch!(scheduleFileUrl(now));
    } catch (_) {
      return null; // オフラインなど。次の機会にまた読む
    }
    if (text == null) return null;
    return store.autoImportText(text);
  }
}
