import 'dart:math' as math;

import 'package:day_circle/logic.dart';
import 'package:day_circle/main.dart';
import 'package:day_circle/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:day_circle/sync/sync_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<AppStore> _pump(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Future<String?> Function(Uri url)? scheduleFetcher,
  http.Client Function()? syncClient,
}) async {
  SharedPreferences.setMockInitialValues({'settings': '{"language":"ja"}', ...prefs});
  await initializeDateFormatting();
  late AppStore store;
  await tester.runAsync(() async => store = await AppStore.load());
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final sync = syncClient == null ? null : SyncService(store: store, clientFactory: syncClient);
  await tester.pumpWidget(DayCircleApp(store: store, scheduleFetcher: scheduleFetcher, sync: sync));
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('5つのタブが表示される', (tester) async {
    await _pump(tester);
    for (final t in ['ホーム', '合計', '推移', 'ノート', '設定']) {
      expect(find.text(t), findsWidgets);
    }
  });

  testWidgets('「+」から予定を追加すると円グラフと履歴に出る', (tester) async {
    final store = await _pump(tester);
    await tester.tap(find.byKey(const Key('addEvent')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('titleField')), '勉強');
    await tester.tap(find.byKey(const Key('saveEvent')));
    await tester.pumpAndSettle();

    final events = store.eventsOn(store.selectedKey);
    expect(events.single.title, '勉強');
    // 今日なら現在時刻以降の空き時間から、5分単位・1時間で作る
    expect(events.single.startMinute % 5, 0);
    expect(events.single.duration, anyOf(60, 1440 - events.single.startMinute));
    expect(store.history.single.title, '勉強');
    expect(find.text('勉強'), findsWidgets); // 履歴バー
  });

  testWidgets('円グラフの空き時間をタップすると、その時刻で新規作成', (tester) async {
    final store = await _pump(tester);
    final chart = find.byKey(const Key('homeChart'));
    final rect = tester.getRect(chart);
    final side = rect.shortestSide;
    final center = rect.center;
    // 右側（6時）をタップ
    await tester.tapAt(center + Offset(side / 2 - 60, 0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('titleField')), '朝食');
    await tester.tap(find.byKey(const Key('saveEvent')));
    await tester.pumpAndSettle();
    final e = store.eventsOn(store.selectedKey).single;
    expect(formatHM(e.startMinute), '06:00');
  });

  testWidgets('ノートでToDoを追加できる', (tester) async {
    final store = await _pump(tester);
    await tester.tap(find.text('ノート').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ToDo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('todoField')), '参考書を買う');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(store.todos.single.text, '参考書を買う');
    expect(find.text('参考書を買う'), findsOneWidget);
  });

  testWidgets('合計・推移タブが予定から集計を表示する', (tester) async {
    final store = await _pump(tester);
    store.saveEvent(date: store.selectedKey, title: '仕事', colorHex: '#3366FF', start: 540, end: 1080);
    await tester.pump();
    await tester.tap(find.text('合計').last);
    await tester.pumpAndSettle();
    expect(find.text('仕事'), findsWidgets);
    expect(find.text('9時間'), findsWidgets);
    await tester.tap(find.text('推移').last);
    await tester.pumpAndSettle();
    expect(find.text('仕事'), findsWidgets);
  });

  group('円グラフのジェスチャー', () {
    Offset at(WidgetTester tester, int minute, double fromEdge) {
      final rect = tester.getRect(find.byKey(const Key('homeChart')));
      final r = rect.shortestSide / 2 - 26 - fromEdge; // 外周の目盛り分を除いた半径の内側
      final a = minuteToAngle(minute);
      return rect.center + Offset(math.cos(a), math.sin(a)) * r;
    }

    testWidgets('長押しで移動できる', (tester) async {
      final store = await _pump(tester);
      store.saveEvent(date: store.selectedKey, title: '勉強', colorHex: '#66BB6A', start: 360, end: 420);
      await tester.pumpAndSettle();
      final g = await tester.startGesture(at(tester, 390, 30));
      await tester.pump(const Duration(milliseconds: 700));
      for (var m = 390; m <= 570; m += 30) {
        await g.moveTo(at(tester, m, 30));
        await tester.pump();
      }
      await g.up();
      await tester.pumpAndSettle();
      final e = store.eventsOn(store.selectedKey).single;
      expect(e.startMinute, 540);
      expect(e.duration, 60);
    });

    testWidgets('円の外で離すと確認のうえ削除', (tester) async {
      final store = await _pump(tester);
      store.saveEvent(date: store.selectedKey, title: '勉強', colorHex: '#66BB6A', start: 360, end: 420);
      await tester.pumpAndSettle();
      final g = await tester.startGesture(at(tester, 390, 30));
      await tester.pump(const Duration(milliseconds: 700));
      await g.moveTo(at(tester, 390, -10));
      await tester.pump();
      await g.moveTo(at(tester, 390, -60));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('「勉強」を削除しますか？'), findsOneWidget);
      await tester.tap(find.text('削除'));
      await tester.pumpAndSettle();
      expect(store.eventsOn(store.selectedKey), isEmpty);
    });

    testWidgets('履歴を円グラフへドラッグすると1時間の予定ができる', (tester) async {
      final store = await _pump(tester);
      // 履歴を作るため別の日に登録
      store.saveEvent(date: '2000-01-01', title: '運動', colorHex: '#EF5350', start: 0, end: 30);
      await tester.pumpAndSettle();
      final chip = find.text('運動').last;
      final g = await tester.startGesture(tester.getCenter(chip));
      await tester.pump(const Duration(milliseconds: 700));
      await g.moveTo(at(tester, 600, 40));
      await tester.pump();
      await g.moveTo(at(tester, 600, 30));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      final e = store.eventsOn(store.selectedKey).single;
      expect((e.title, e.startMinute, e.endMinute), ('運動', 600, 660));
    });
  });

  group('テキストの取り込み・書き出し', () {
    Future<void> openFromSettings(WidgetTester tester, String key) async {
      await tester.tap(find.text('設定').last);
      await tester.pumpAndSettle();
      final tile = find.byKey(Key(key));
      await tester.scrollUntilVisible(tile, 200, scrollable: find.byType(Scrollable).last);
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }

    testWidgets('設定から貼り付けて取り込み、飛ばした行が結果に出る', (tester) async {
      final store = await _pump(tester);
      store.saveEvent(date: '2026-12-14', title: '仕事', colorHex: '#123456', start: 540, end: 720);
      await tester.pump();
      await openFromSettings(tester, 'openImport');
      await tester.enterText(
        find.byKey(const Key('importField')),
        '2026-12-14 07:00-07:30 朝ごはん\n2026-12-14 11:00-13:00 打ち合わせ\nメモ',
      );
      await tester.tap(find.byKey(const Key('doImport')));
      await tester.pumpAndSettle();

      expect(find.text('1件を取り込みました'), findsOneWidget);
      expect(find.text('2行は取り込みませんでした'), findsOneWidget);
      expect(find.text('2行目  2026-12-14 11:00-13:00 打ち合わせ'), findsOneWidget);
      expect(find.text('「仕事」（2026-12-14 09:00-12:00）と重なっています'), findsOneWidget);
      expect(find.text('3行目  メモ'), findsOneWidget);
      expect(store.eventsOn('2026-12-14').map((e) => e.title), ['朝ごはん', '仕事']);

      // 飛ばした行だけを残して直せる
      await tester.tap(find.text('取り込まなかった行だけ残す'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byKey(const Key('importField')));
      expect(field.controller!.text, '2026-12-14 11:00-13:00 打ち合わせ\nメモ');
    });

    testWidgets('期間の予定を書き出してコピーできる', (tester) async {
      final store = await _pump(tester);
      final day = store.selectedKey;
      store.saveEvent(date: day, title: '仕事', colorHex: '#123456', start: 540, end: 720);
      store.saveEvent(date: day, title: '朝ごはん', colorHex: '#654321', start: 420, end: 450);
      await tester.pump();

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await openFromSettings(tester, 'openExport');
      final expected = '$day 07:00-07:30 朝ごはん\n$day 09:00-12:00 仕事';
      expect(tester.widget<SelectableText>(find.byKey(const Key('exportText'))).data, expected);
      await tester.tap(find.byKey(const Key('copyExport')));
      await tester.pumpAndSettle();
      expect(copied, expected);
      expect(find.text('コピーしました'), findsOneWidget);
    });
  });

  group('予定ファイルの自動取り込み', () {
    testWidgets('起動時に読み込み、「〇件追加、〇件スキップ」と表示する', (tester) async {
      final requested = <Uri>[];
      final store = await _pump(
        tester,
        scheduleFetcher: (u) async {
          requested.add(u);
          return '# 説明\n2026-12-14 07:00-07:30 朝ごはん\n2026-12-14 09:00-12:00 仕事\nメモ';
        },
      );
      await tester.pumpAndSettle();
      expect(requested.single.path, 'schedule.txt');
      expect(find.text('2件追加、1件スキップ'), findsOneWidget);
      expect(store.eventsOn('2026-12-14').length, 2);
      // 表示を消してタイマーを残さない
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('アプリに戻ってきたときにも読み込む', (tester) async {
      var text = '2026-12-14 07:00-07:30 朝ごはん';
      var calls = 0;
      final store = await _pump(
        tester,
        scheduleFetcher: (u) async {
          calls++;
          return text;
        },
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(calls, 1);

      text = '$text\n2026-12-14 12:00-13:00 昼ごはん';
      // 時計を進めて、間隔の制限を越えてから戻ってくる
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 11)));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('1件追加、0件スキップ'), findsOneWidget);
      expect(store.eventsOn('2026-12-14').length, 2);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }, timeout: const Timeout(Duration(seconds: 60)));

    testWidgets('設定タブに「自動取り込み」があり、初期値はオン、オフにすると読み込まない', (tester) async {
      var calls = 0;
      final store = await _pump(
        tester,
        prefs: {'settings': '{"language":"ja","autoImport":false}'},
        scheduleFetcher: (u) async {
          calls++;
          return '';
        },
      );
      await tester.pumpAndSettle();
      expect(calls, 0);

      await tester.tap(find.text('設定').last);
      await tester.pumpAndSettle();
      final sw = find.byKey(const Key('autoImportSwitch'));
      await tester.scrollUntilVisible(sw, 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('自動取り込み'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(sw).value, isFalse);
      // オンにするとすぐ読み込む
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(store.settings.autoImport, isTrue);
      expect(calls, 1);
    });
  });

  group('同期', () {
    const token = 'test-token-123';

    Future<void> openSync(WidgetTester tester) async {
      await tester.tap(find.text('設定').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('syncNowButton')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('「データ」に同期欄があり、トークンは伏せ字で、保存後は画面に出さない', (tester) async {
      final sent = <http.Request>[];
      final store = await _pump(
        tester,
        syncClient: () => MockClient((req) async {
          sent.add(req);
          return http.Response('{"message":"Not Found"}', 404);
        }),
      );
      await openSync(tester);
      expect(find.text('同期'), findsWidgets);
      expect(find.text('まだ同期していません'), findsOneWidget);
      // リポジトリ名は最初から入っている
      expect(tester.widget<TextField>(find.byKey(const Key('syncRepoField'))).controller!.text, 'sou721/dayc-data');

      final field = find.byKey(const Key('syncTokenField'));
      expect(tester.widget<TextField>(field).obscureText, isTrue);
      await tester.enterText(field, token);
      await tester.pump();
      expect(tester.widget<TextField>(field).obscureText, isTrue);

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('syncSaveButton')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(store.prefs.getString('syncToken'), token);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('設定済み（変更するときだけ入力）'), findsOneWidget);
      expect(sent, isNotEmpty);
      // リポジトリが無いのでエラーを表示する（トークンは出さない）
      expect(find.byKey(const Key('syncError')), findsOneWidget);
      expect(find.textContaining(token), findsNothing);
      expect(find.textContaining('test-token'), findsNothing);
      // 同期データにもトークンは入らない
      expect(store.prefs.getString('events') ?? '', isNot(contains(token)));
    });

    testWidgets('トークンを削除できる', (tester) async {
      final store = await _pump(
        tester,
        prefs: {'syncToken': token, 'syncRepo': 'owner/dayc-data'},
        syncClient: () => MockClient((req) async => http.Response('', 500)),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      await openSync(tester);
      final clear = find.byKey(const Key('syncClearTokenButton'));
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      expect(store.prefs.getString('syncToken'), isNull);
      expect(find.byKey(const Key('syncClearTokenButton')), findsNothing);
    });
  });
}
