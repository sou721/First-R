import 'dart:convert';
import 'dart:io';

import 'package:day_circle/store.dart';
import 'package:day_circle/sync/github_client.dart';
import 'package:day_circle/sync/records.dart';
import 'package:day_circle/sync/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// テスト用の仮のトークン（本物ではない）
const kToken = 'test-token-123';
const kRepo = 'owner/dayc-data';
const day = '2026-12-14';

/// GitHub の contents API をまねたメモリ上のサーバー
class FakeGitHub {
  String? text; // data.json の中身（null ならファイルが無い）
  int version = 0;
  bool repoExists = true;
  bool large = false; // 1MB 超えのふり（content が空で返る）
  int? failStatus; // すべての要求をこの状態で失敗させる
  bool offline = false;
  int requests = 0;
  int puts = 0;
  final bodies = <String>[]; // 送られてきた本文
  final urls = <Uri>[];
  Future<void> Function()? beforePut; // 書き込みの直前に割り込む処理

  String get sha => 'sha$version';

  void setText(String t) {
    text = t;
    version++;
  }

  SyncData get data => decodeSyncText(text ?? '');

  http.Client client() => MockClient((req) async {
    requests++;
    urls.add(req.url);
    bodies.add(req.body);
    if (offline) throw http.ClientException('offline');
    if (failStatus != null) return http.Response('{"message":"x"}', failStatus!);
    if (req.headers['Authorization'] != 'Bearer $kToken') return http.Response('{"message":"Bad credentials"}', 401);
    final path = req.url.path;
    if (path == '/repos/$kRepo' && req.method == 'GET') {
      return http.Response(repoExists ? '{"full_name":"$kRepo"}' : '{"message":"Not Found"}', repoExists ? 200 : 404);
    }
    if (path != '/repos/$kRepo/contents/data.json' || !repoExists) return http.Response('{"message":"Not Found"}', 404);
    if (req.method == 'GET') {
      if (text == null) return http.Response('{"message":"Not Found"}', 404);
      final bytes = utf8.encode(text!);
      if (req.headers['Accept'] == 'application/vnd.github.raw+json') {
        return http.Response.bytes(bytes, 200);
      }
      // GitHub と同じく、60文字ごとに改行を入れた base64
      final b64 = base64.encode(bytes);
      final lines = [
        for (var i = 0; i < b64.length; i += 60) b64.substring(i, i + 60 > b64.length ? b64.length : i + 60),
      ];
      return http.Response(
        jsonEncode({'type': 'file', 'sha': sha, 'size': bytes.length, 'content': large ? '' : lines.join('\n')}),
        200,
      );
    }
    if (req.method == 'PUT') {
      final hook = beforePut;
      beforePut = null;
      if (hook != null) await hook();
      final j = jsonDecode(req.body) as Map<String, dynamic>;
      if (text != null && j['sha'] != sha) return http.Response('{"message":"conflict"}', 409);
      if (text == null && j['sha'] != null) return http.Response('{"message":"conflict"}', 409);
      final created = text == null;
      setText(utf8.decode(base64.decode(j['content'] as String)));
      puts++;
      return http.Response('{"content":{"sha":"$sha"}}', created ? 201 : 200);
    }
    return http.Response('', 405);
  });
}

/// 1台の端末（それぞれ別の保存先と時計を持つ）
class Device {
  Device(this.store, this.sync);
  final AppStore store;
  final SyncService sync;
  late DateTime now;

  static Future<Device> create(FakeGitHub server, {DateTime? at, bool configure = true}) async {
    // SharedPreferences は1つしか作れないので、作り直して端末ごとに別の中身にする
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    final store = await AppStore.load();
    final sync = SyncService(store: store, clientFactory: server.client, debounce: const Duration(milliseconds: 20));
    final d = Device(store, sync)..now = at ?? DateTime(2026, 12, 14, 9);
    store.clock = () => d.now;
    if (configure) sync.saveConfig(repo: kRepo, token: kToken);
    return d;
  }

  void tick([Duration by = const Duration(minutes: 1)]) => now = now.add(by);

  bool add(String title, int start, int end, {String date = day}) =>
      store.saveEvent(date: date, title: title, colorHex: '#4A90E2', start: start, end: end).ok;

  List<String> titles([String date = day]) => [for (final e in store.eventsOn(date)) e.title];
}

void main() {
  late FakeGitHub server;
  setUp(() => server = FakeGitHub());

  group('レコードのマージ', () {
    SyncData one(String id, SyncRecord r) => {
      'events': {id: r},
    };

    test('新しいほうが残る', () {
      final a = one('x', const SyncRecord.alive(10, {'t': 'A'}));
      final b = one('x', const SyncRecord.alive(20, {'t': 'B'}));
      expect(mergeSyncData(a, b)['events']!['x']!.d, {'t': 'B'});
      expect(mergeSyncData(b, a)['events']!['x']!.d, {'t': 'B'});
    });

    test('削除済みの印は、それより古い変更に勝つ', () {
      final a = one('x', const SyncRecord.deleted(30));
      final b = one('x', const SyncRecord.alive(20, {'t': 'B'}));
      expect(mergeSyncData(a, b)['events']!['x']!.deleted, isTrue);
      // 消したあとで変えたものは残る
      final c = one('x', const SyncRecord.alive(40, {'t': 'C'}));
      expect(mergeSyncData(a, c)['events']!['x']!.deleted, isFalse);
    });

    test('同じ時刻なら、どちらから合わせても同じ結果', () {
      final a = one('x', const SyncRecord.alive(10, {'t': 'A'}));
      final b = one('x', const SyncRecord.alive(10, {'t': 'B'}));
      final d = one('x', const SyncRecord.deleted(10));
      expect(sameSyncData(mergeSyncData(a, b), mergeSyncData(b, a)), isTrue);
      expect(mergeSyncData(a, d)['events']!['x']!.deleted, isTrue);
      expect(mergeSyncData(d, a)['events']!['x']!.deleted, isTrue);
    });

    test('書き出して読み直すと同じ。知らない形式や新しい版は読まない', () {
      final a = {
        'events': {
          'x': const SyncRecord.alive(10, {'t': 'A'}),
          'y': const SyncRecord.deleted(5),
        },
        'diary': {day: const SyncRecord.alive(3, 'メモ')},
      };
      expect(sameSyncData(decodeSyncText(encodeSyncText(a)), a), isTrue);
      expect(decodeSyncText(''), isEmpty);
      expect(() => decodeSyncText('not json'), throwsFormatException);
      expect(() => decodeSyncText('{"format":"other","version":1}'), throwsFormatException);
      expect(() => decodeSyncText('{"format":"dayc-sync","version":99,"collections":{}}'), throwsFormatException);
    });

    test('まったく同じ予定が2件あれば1件にまとめる', () {
      Map<String, Object> ev(String id) => {
        'id': id,
        'date': day,
        'title': '朝ごはん',
        'colorHex': '#4A90E2',
        'start': 420,
        'end': 450,
        'notify': true,
      };
      final data = <String, Map<String, SyncRecord>>{
        'events': {'b': SyncRecord.alive(1, ev('b')), 'a': SyncRecord.alive(2, ev('a'))},
      };
      dedupeEvents(data, 100);
      expect(data['events']!['a']!.deleted, isFalse);
      expect(data['events']!['b']!.deleted, isTrue);
    });
  });

  group('変更の記録', () {
    test('追加・変更・削除に更新時刻と削除済みの印が付く', () async {
      final d = await Device.create(server, configure: false);
      var changes = 0;
      d.store.onDataChanged = () => changes++;
      d.add('勉強', 540, 600);
      final id = d.store.eventsOn(day).single.id;
      final u1 = d.store.syncSnapshot()['events']![id]!.u;
      expect(u1, d.now.millisecondsSinceEpoch);
      expect(changes, greaterThan(0));

      d.tick();
      final e = d.store.eventsOn(day).single;
      d.store.saveEvent(original: e, date: day, title: '数学', colorHex: '#4A90E2', start: 540, end: 600);
      final id2 = d.store.eventsOn(day).single.id;
      expect(d.store.syncSnapshot()['events']![id2]!.u, greaterThan(u1));

      d.tick();
      d.store.deleteEvent(d.store.eventsOn(day).single);
      final rec = d.store.syncSnapshot()['events']![id2]!;
      expect(rec.deleted, isTrue);
      expect(rec.u, d.now.millisecondsSinceEpoch);
    });

    test('同期結果の当てはめは「変更」として数えない', () async {
      final d = await Device.create(server, configure: false);
      d.add('勉強', 540, 600);
      final snap = d.store.syncSnapshot();
      var changes = 0;
      d.store.onDataChanged = () => changes++;
      d.store.applySyncData(snap);
      expect(changes, 0);
      expect(sameSyncData(d.store.syncSnapshot(), snap), isTrue);
    });

    test('同期の記録は再起動しても残る', () async {
      final d = await Device.create(server, configure: false);
      d.add('勉強', 540, 600);
      d.store.deleteEvent(d.store.eventsOn(day).single);
      final again = await AppStore.load();
      expect(sameSyncData(again.syncSnapshot(), d.store.syncSnapshot()), isTrue);
    });
  });

  group('2台で同期', () {
    test('片方で作った予定がもう片方に届く', () async {
      final a = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      expect(await a.sync.sync(force: true), isNull);
      expect(server.puts, 1);
      expect(a.sync.lastSyncAt, a.now);

      final b = await Device.create(server);
      expect(await b.sync.sync(force: true), isNull);
      expect(b.titles(), ['朝ごはん']);
      expect(b.store.eventsOn(day).single.id, a.store.eventsOn(day).single.id);
      // 変わっていなければ書かない
      expect(server.puts, 1);
    });

    test('消した予定はほかの端末でも消える', () async {
      final a = await Device.create(server);
      final b = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      expect(b.titles(), ['朝ごはん']);

      a.tick();
      a.store.deleteEvent(a.store.eventsOn(day).single);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      expect(b.titles(), isEmpty);
      // 削除済みの印が残っている
      expect(server.data['events']!.values.single.deleted, isTrue);
    });

    test('同じ予定を2台で変えたら、あとから変えたほうが残る', () async {
      final a = await Device.create(server);
      final b = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);

      Future<void> rename(Device d, String title) async {
        final e = d.store.eventsOn(day).single;
        d.store.saveEvent(original: e, date: day, title: title, colorHex: e.colorHex, start: 420, end: 450);
      }

      a.tick(const Duration(minutes: 5));
      await rename(a, 'A の変更');
      b.tick(const Duration(minutes: 10)); // b のほうがあと
      await rename(b, 'B の変更');

      await b.sync.sync(force: true);
      await a.sync.sync(force: true); // 古い a の変更は負ける
      await b.sync.sync(force: true);
      expect(a.titles(), ['B の変更']);
      expect(b.titles(), ['B の変更']);
    });

    test('違う予定を2台で足したら、両方残る', () async {
      final a = await Device.create(server);
      final b = await Device.create(server);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      a.add('朝ごはん', 420, 450);
      b.add('散歩', 600, 660);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      await a.sync.sync(force: true);
      expect(a.titles()..sort(), ['散歩', '朝ごはん']..sort());
      expect(b.titles()..sort(), ['散歩', '朝ごはん']..sort());
    });

    test('日記・目標・ToDo・設定も同期する', () async {
      final a = await Device.create(server);
      final b = await Device.create(server);
      a.store.setDiary(day, '今日は晴れ');
      a.store.addGoal('毎日走る');
      a.store.addTodo('牛乳を買う');
      a.store.updateSettings(a.store.settings.copyWith(defaultColorHex: '#FF0000'));
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      expect(b.store.diaryFor(day), '今日は晴れ');
      expect(b.store.goals.single.text, '毎日走る');
      expect(b.store.todos.single.text, '牛乳を買う');
      expect(b.store.settings.defaultColorHex, '#FF0000');
    });

    test('初めての同期では、端末とリポジトリのデータを重複なしで合体する', () async {
      // a が先に同期済み
      final a = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      a.add('勉強', 540, 600);
      a.store.addGoal('毎日走る');
      a.store.setDiary(day, '晴れ');
      await a.sync.sync(force: true);

      // b は同期前から別に使っていた（同じ予定・同じ目標・違う日記がある）
      final b = await Device.create(server, configure: false);
      b.tick(const Duration(hours: 1));
      b.add('朝ごはん', 420, 450);
      b.add('散歩', 700, 730);
      b.store.addGoal('毎日走る');
      b.store.setDiary(day, '午後は雨');
      b.sync.saveConfig(repo: kRepo, token: kToken);
      expect(await b.sync.sync(force: true), isNull);

      expect(b.titles()..sort(), ['勉強', '散歩', '朝ごはん']..sort());
      expect(b.store.goals.length, 1);
      expect(b.store.diaryFor(day), allOf(contains('晴れ'), contains('午後は雨')));

      await a.sync.sync(force: true);
      expect(a.titles()..sort(), ['勉強', '散歩', '朝ごはん']..sort());
      expect(a.store.goals.length, 1);
      expect(a.store.diaryFor(day), b.store.diaryFor(day));
    });

    test('「取り込み済み」も同期し、2台で二重に取り込まない', () async {
      final a = await Device.create(server);
      final b = await Device.create(server);
      const text = '2026-12-14 07:00-07:30 朝ごはん';
      expect(a.store.autoImportText(text).added, 1);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      expect(b.titles(), ['朝ごはん']);
      expect(b.store.autoImportText(text).added, 0);

      // a で消しても、b の取り込みで戻ってこない
      a.tick();
      a.store.deleteEvent(a.store.eventsOn(day).single);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      expect(b.store.autoImportText(text).added, 0);
      expect(b.titles(), isEmpty);
    });

    test('ほかの端末と書き込みがぶつかったら、読み直してやり直す', () async {
      final a = await Device.create(server);
      final b = await Device.create(server);
      await a.sync.sync(force: true);
      await b.sync.sync(force: true);
      a.add('朝ごはん', 420, 450);
      b.add('散歩', 600, 660);
      // a が書く直前に b が書き込む
      server.beforePut = () => b.sync.sync(force: true);
      expect(await a.sync.sync(force: true), isNull);
      expect(a.titles()..sort(), ['散歩', '朝ごはん']..sort());
      final names = [for (final r in server.data['events']!.values) (r.d as Map)['title']];
      expect(names..sort(), ['散歩', '朝ごはん']..sort());
    });

    test('同期の途中で変えた予定も失わない', () async {
      final a = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      server.beforePut = () async {
        a.tick();
        a.add('昼ごはん', 720, 780);
      };
      await a.sync.sync(force: true);
      expect(a.titles()..sort(), ['昼ごはん', '朝ごはん']..sort());
      await a.sync.sync(force: true);
      final names = [for (final r in server.data['events']!.values) (r.d as Map)['title']];
      expect(names..sort(), ['昼ごはん', '朝ごはん']..sort());
    });

    test('大きなファイルは生のまま読み直す', () async {
      final a = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      await a.sync.sync(force: true);
      server.large = true;
      final b = await Device.create(server);
      expect(await b.sync.sync(force: true), isNull);
      expect(b.titles(), ['朝ごはん']);
    });
  });

  group('タイミング', () {
    test('変更してから少しあとに同期する（続けた変更は1回にまとめる）', () async {
      final a = await Device.create(server);
      a.store.onDataChanged = a.sync.scheduleSoon;
      a.add('朝ごはん', 420, 450);
      a.add('散歩', 600, 660);
      expect(server.requests, 0);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(server.puts, 1);
      expect(server.data['events']!.length, 2);
    });

    test('自動の同期は短い間隔ではくり返さない', () async {
      final a = await Device.create(server);
      await a.sync.sync();
      final n = server.requests;
      await a.sync.sync();
      expect(server.requests, n);
      a.tick(const Duration(seconds: 11));
      await a.sync.sync();
      expect(server.requests, greaterThan(n));
    });

    test('設定していなければ通信しない', () async {
      final a = await Device.create(server, configure: false);
      a.add('朝ごはん', 420, 450);
      expect(await a.sync.sync(force: true), isNull);
      expect(await a.sync.syncNow(), SyncError.notConfigured);
      expect(server.requests, 0);
    });
  });

  group('失敗しても端末のデータは消さない', () {
    Future<Device> withEvent() async {
      final d = await Device.create(server);
      d.add('朝ごはん', 420, 450);
      return d;
    }

    for (final (name, setup, expected) in [
      ('電波がない', (FakeGitHub s) => s.offline = true, SyncError.network),
      ('サーバーのエラー', (FakeGitHub s) => s.failStatus = 500, SyncError.server),
      ('トークンが違う', (FakeGitHub s) => s.failStatus = 401, SyncError.badToken),
      ('権限がない', (FakeGitHub s) => s.failStatus = 403, SyncError.forbidden),
      ('リポジトリが無い', (FakeGitHub s) => s.repoExists = false, SyncError.repoNotFound),
    ]) {
      test(name, () async {
        final d = await withEvent();
        setup(server);
        expect(await d.sync.sync(force: true), expected);
        expect(d.sync.lastError, expected);
        expect(d.titles(), ['朝ごはん']);
        expect(d.sync.lastSyncAt, isNull);
        // 直れば同期できる
        server
          ..offline = false
          ..failStatus = null
          ..repoExists = true;
        expect(await d.sync.sync(force: true), isNull);
        expect(d.sync.lastError, isNull);
      });
    }

    test('リポジトリのファイルが読めなければ、書き換えない', () async {
      final d = await withEvent();
      server.setText('これは JSON ではない');
      expect(await d.sync.sync(force: true), SyncError.badData);
      expect(server.text, 'これは JSON ではない');
      expect(server.puts, 0);
      expect(d.titles(), ['朝ごはん']);
    });
  });

  group('トークンの扱い', () {
    test('同期データ・URL・エラーにトークンが出ない', () async {
      final a = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      await a.sync.sync(force: true);
      expect(server.text, isNot(contains(kToken)));
      expect(encodeSyncText(a.store.syncSnapshot()), isNot(contains(kToken)));
      expect(a.store.exportText(DateTime(2026, 12, 14), 1), isNot(contains(kToken)));
      for (final u in server.urls) {
        expect(u.toString(), isNot(contains(kToken)));
      }
      for (final b in server.bodies) {
        expect(b, isNot(contains(kToken)));
      }

      server.offline = true;
      final c = GitHubContentsClient(repo: kRepo, token: kToken, client: server.client());
      try {
        await c.read();
        fail('should throw');
      } on SyncException catch (e) {
        expect(e.toString(), isNot(contains(kToken)));
      }
    });

    test('トークンは同期で別の端末に渡らない', () async {
      final a = await Device.create(server);
      await a.sync.sync(force: true);
      final b = await Device.create(server, configure: false);
      b.sync.saveConfig(repo: kRepo, token: 'test-token-other');
      await b.sync.sync(force: true); // 違うトークンなので失敗する
      expect(b.sync.lastError, SyncError.badToken);
      expect(b.store.prefs.getString('syncToken'), 'test-token-other');
    });

    test('トークンを削除すると同期しない（データは残る）', () async {
      final a = await Device.create(server);
      a.add('朝ごはん', 420, 450);
      a.sync.clearToken();
      expect(a.sync.hasToken, isFalse);
      expect(await a.sync.sync(force: true), isNull);
      expect(server.requests, 0);
      expect(a.titles(), ['朝ごはん']);
    });

    test('リポジトリ名の確認', () {
      expect(isValidRepoName('sou721/dayc-data'), isTrue);
      expect(isValidRepoName('owner'), isFalse);
      expect(isValidRepoName('a/b/c'), isFalse);
      expect(isValidRepoName('owner/..'), isFalse);
      expect(() => GitHubContentsClient(repo: 'bad', token: kToken), throwsA(isA<SyncException>()));
    });
  });

  test('ウィジェット（Scriptable）のテストで使うデータを、アプリが読める', () {
    // test/scriptable/fixture_data.json はアプリの書き出し形式。両方で同じ形を読めることを確かめる
    final data = decodeSyncText(File('test/scriptable/fixture_data.json').readAsStringSync());
    final events = data['events']!;
    expect(events.values.where((r) => !r.deleted).length, 9);
    expect(events.values.where((r) => r.deleted).length, 1);
    final first = events.values.firstWhere((r) => !r.deleted).d as Map;
    expect(first.keys, containsAll(['id', 'date', 'title', 'colorHex', 'startMinute', 'endMinute']));
  });
}
