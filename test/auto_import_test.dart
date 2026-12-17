import 'dart:io';

import 'package:day_circle/auto_import.dart';
import 'package:day_circle/models.dart';
import 'package:day_circle/schedule_text.dart';
import 'package:day_circle/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await AppStore.load();
  });

  group('予定ファイルの取り込み（記録と重なり）', () {
    const file = '2026-12-14 07:00-07:30 朝ごはん\n2026-12-14 09:00-12:00 仕事';

    test('初回は取り込み、同じファイルをもう一度読んでも増えず、知らせもしない', () {
      final r1 = store.autoImportText(file);
      expect((r1.added, r1.skipped, r1.shouldNotify), (2, 0, true));
      final r2 = store.autoImportText(file);
      expect((r2.added, r2.skipped, r2.shouldNotify), (0, 0, false));
      expect(store.eventsOn('2026-12-14').length, 2);
    });

    test('アプリで消した予定は、ファイルに残っていても復活しない（読み直しても）', () async {
      store.autoImportText(file);
      store.deleteEvent(store.eventsOn('2026-12-14').firstWhere((e) => e.title == '朝ごはん'));
      final again = await AppStore.load(); // 再起動
      final r = again.autoImportText(file);
      expect(r.added, 0);
      expect(again.eventsOn('2026-12-14').map((e) => e.title), ['仕事']);
    });

    test('空白や全角の違いだけの行は同じ行とみなす', () {
      store.autoImportText('2026-12-14 07:00-07:30 朝ごはん');
      store.clearDay('2026-12-14');
      final r = store.autoImportText('２０２６－１２－１４　０７：００－０７：３０　朝ごはん');
      expect(r.added, 0);
    });

    test('新しく足した行だけを取り込む', () {
      store.autoImportText(file);
      final r = store.autoImportText('$file\n2026-12-14 12:00-13:00 昼ごはん');
      expect((r.added, r.skipped), (1, 0));
      expect(store.eventsOn('2026-12-14').length, 3);
    });

    test('重なる行はスキップして記録せず、予定が空けば次回取り込む', () {
      store.saveEvent(date: '2026-12-14', title: '会議', colorHex: '#123456', start: 420, end: 480);
      final r1 = store.autoImportText(file);
      expect((r1.added, r1.skipped, r1.shouldNotify), (1, 1, true));
      // 同じスキップは2回目以降は知らせない
      final r2 = store.autoImportText(file);
      expect((r2.added, r2.skipped, r2.shouldNotify), (0, 1, false));
      // 重なっていた予定を消すと、次に読んだときに入る
      store.deleteEvent(store.eventsOn('2026-12-14').firstWhere((e) => e.title == '会議'));
      final r3 = store.autoImportText(file);
      expect((r3.added, r3.skipped, r3.shouldNotify), (1, 0, true));
      expect(store.eventsOn('2026-12-14').map((e) => e.title), ['朝ごはん', '仕事']);
    });

    test('読めない行もスキップとして数え、新しいときだけ知らせる', () {
      final r1 = store.autoImportText('メモ');
      expect((r1.added, r1.skipped, r1.shouldNotify), (0, 1, true));
      final r2 = store.autoImportText('メモ');
      expect(r2.shouldNotify, isFalse);
      final r3 = store.autoImportText('メモ\n別のメモ');
      expect((r3.skipped, r3.shouldNotify), (2, true));
    });

    // docs/schedule.txt は実際の予定を書き足して使うので、雛形（web/schedule.txt）だけを確かめる
    test('説明行だけの雛形 web/schedule.txt は何も取り込まない', () {
      for (final path in ['web/schedule.txt']) {
        final text = File(path).readAsStringSync();
        expect(text.trim(), isNotEmpty, reason: path);
        for (final line in text.split('\n').where((l) => l.trim().isNotEmpty)) {
          expect(line.trimLeft().startsWith('#'), isTrue, reason: '$path: $line');
        }
        final r = store.autoImportText(text);
        expect((r.added, r.skipped, r.shouldNotify), (0, 0, false), reason: path);
      }
    });

    test('docs/schedule.txt は読める形で書かれている', () {
      final text = File('docs/schedule.txt').readAsStringSync();
      final r = parseScheduleText(text);
      expect(r.skipped.where((s) => s.reason != SkipReason.overlap), isEmpty);
    });
  });

  group('設定', () {
    test('自動取り込みの初期値はオン、切り替えは保存される', () async {
      expect(const AppSettings().autoImport, isTrue);
      expect(AppSettings.fromJson(const {}).autoImport, isTrue);
      expect(store.settings.autoImport, isTrue);
      store.updateSettings(store.settings.copyWith(autoImport: false));
      expect((await AppStore.load()).settings.autoImport, isFalse);
    });
  });

  group('読み込み（AutoImporter）', () {
    test('URL は相対の schedule.txt に毎回ちがう時刻を付ける', () {
      final a = scheduleFileUrl(DateTime.fromMillisecondsSinceEpoch(1000));
      final b = scheduleFileUrl(DateTime.fromMillisecondsSinceEpoch(2000));
      expect(a.toString(), 'schedule.txt?t=1000');
      expect(a, isNot(b));
      expect(a.hasScheme, isFalse); // アプリと同じ場所（/First-R/）を指す
    });

    test('読み込んで取り込み、間隔が短いと読みに行かない', () async {
      var now = DateTime(2026, 12, 12, 9);
      final urls = <Uri>[];
      final importer = AutoImporter(
        store: store,
        clock: () => now,
        fetch: (u) async {
          urls.add(u);
          return '2026-12-14 07:00-07:30 朝ごはん';
        },
      );
      expect((await importer.run())!.added, 1);
      now = now.add(const Duration(seconds: 3));
      expect(await importer.run(), isNull);
      now = now.add(const Duration(seconds: 30));
      expect((await importer.run())!.added, 0);
      expect(urls.length, 2);
      expect(urls[0], isNot(urls[1]));
    });

    test('読み込み中にもう一度呼ばれても二重に取り込まない', () async {
      var calls = 0;
      final importer = AutoImporter(
        store: store,
        fetch: (u) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return '2026-12-14 07:00-07:30 朝ごはん';
        },
      );
      final results = await Future.wait([importer.run(force: true), importer.run(force: true)]);
      expect(calls, 1);
      expect(results.whereType<AutoImportResult>().length, 1);
    });

    test('オフのときは読みに行かない', () async {
      store.updateSettings(store.settings.copyWith(autoImport: false));
      var calls = 0;
      final importer = AutoImporter(store: store, fetch: (u) async => (calls++).toString());
      expect(await importer.run(force: true), isNull);
      expect(calls, 0);
    });

    test('取得に失敗したら何もしない（オフライン・ファイルなし）', () async {
      final failing = AutoImporter(store: store, fetch: (u) async => throw Exception('offline'));
      expect(await failing.run(force: true), isNull);
      final missing = AutoImporter(store: store, fetch: (u) async => null);
      expect(await missing.run(force: true), isNull);
      expect(store.allEvents, isEmpty);
    });

    test('Web 以外（テスト環境）では既定の読み込み先が無く、動かない', () async {
      expect(scheduleFileSupported, isFalse);
      expect(AutoImporter(store: store).enabled, isFalse);
    });
  });
}
