import 'package:day_circle/notifications.dart';
import 'package:day_circle/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppStore store;
  const day = '2026-12-11';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await AppStore.load();
  });

  test('予定を保存して読み直せる', () async {
    expect(store.saveEvent(date: day, title: '勉強', colorHex: '#FF0000', start: 540, end: 600).ok, isTrue);
    final again = await AppStore.load();
    final list = again.eventsOn(day);
    expect(list.single.title, '勉強');
    expect(list.single.duration, 60);
  });

  test('重なる予定は保存できない', () {
    store.saveEvent(date: day, title: 'A', colorHex: '#FF0000', start: 540, end: 600);
    final r = store.saveEvent(date: day, title: 'B', colorHex: '#00FF00', start: 570, end: 630);
    expect(r.ok, isFalse);
    expect(r.conflict?.title, 'A');
    expect(store.eventsOn(day).length, 1);
  });

  test('日付をまたぐ予定は2日に分かれる', () {
    store.saveEvent(date: day, title: '睡眠', colorHex: '#0000FF', start: 23 * 60, end: 7 * 60);
    expect(store.eventsOn(day).single.endMinute, 1440);
    expect(store.eventsOn('2026-12-12').single.endMinute, 420);
  });

  test('編集では自分自身との重なりを無視する', () {
    store.saveEvent(date: day, title: 'A', colorHex: '#FF0000', start: 540, end: 600);
    final e = store.eventsOn(day).single;
    final r = store.saveEvent(original: e, date: day, title: 'A2', colorHex: '#FF0000', start: 550, end: 650);
    expect(r.ok, isTrue);
    expect(store.eventsOn(day).single.title, 'A2');
    expect(store.eventsOn(day).single.id, e.id);
  });

  test('移動は長さを保ち、範囲内に収める', () {
    store.saveEvent(date: day, title: 'A', colorHex: '#FF0000', start: 540, end: 600);
    final e = store.eventsOn(day).single;
    expect(store.moveEvent(e, 1420).ok, isTrue);
    final moved = store.eventsOn(day).single;
    expect((moved.startMinute, moved.endMinute), (1380, 1440));
  });

  test('移動先が重なれば拒否', () {
    store.saveEvent(date: day, title: 'A', colorHex: '#FF0000', start: 540, end: 600);
    store.saveEvent(date: day, title: 'B', colorHex: '#FF0000', start: 600, end: 660);
    final a = store.eventsOn(day).first;
    expect(store.moveEvent(a, 570).ok, isFalse);
  });

  test('履歴は最大100件、新しい順', () {
    for (var i = 0; i < 105; i++) {
      store.saveEvent(
        date: '2026-01-${(i % 28 + 1).toString().padLeft(2, '0')}',
        title: 'T$i',
        colorHex: '#FF0000',
        start: (i ~/ 28) * 60,
        end: (i ~/ 28) * 60 + 30,
      );
    }
    expect(store.history.length, kMaxHistory);
    expect(store.history.first.title, 'T104');
    expect(store.history.any((h) => h.title == 'T0'), isFalse);
  });

  test('前日のコピー', () {
    store.saveEvent(date: '2026-12-10', title: 'A', colorHex: '#FF0000', start: 0, end: 60);
    store.saveEvent(date: '2026-12-10', title: 'B', colorHex: '#FF0000', start: 60, end: 120);
    store.saveEvent(date: day, title: 'X', colorHex: '#FF0000', start: 30, end: 45);
    expect(store.copyFromPreviousDay(day), 1); // A は X と重なるので飛ばす
  });

  test('テンプレートの保存と適用', () {
    store.saveEvent(date: day, title: '仕事', colorHex: '#FF0000', start: 540, end: 1080);
    final t = store.saveTemplateFromDay('平日', day);
    store.saveEvent(date: '2026-12-14', title: '別', colorHex: '#FF0000', start: 0, end: 60);
    expect(store.applyTemplate(t, '2026-12-14'), 1);
    expect(store.eventsOn('2026-12-14').single.title, '仕事');
  });

  test('期間集計', () {
    store.saveEvent(date: '2026-12-10', title: 'A', colorHex: '#FF0000', start: 0, end: 60);
    store.saveEvent(date: day, title: 'A', colorHex: '#FF0000', start: 0, end: 30);
    expect(store.eventsInRange(DateTime(2026, 12, 5), 7).length, 2);
    expect(store.eventsInRange(DateTime(2026, 12, 11), 1).length, 1);
  });

  test('ToDoの並べ替え・完了・削除', () {
    store.addTodo('a');
    store.addTodo('b');
    store.addTodo('c');
    store.reorderTodo(2, 0);
    expect(store.todos.map((t) => t.text), ['c', 'a', 'b']);
    store.toggleTodo(store.todos.first.id);
    expect(store.todos.first.isDone, isTrue);
    store.deleteTodo(store.todos.first.id);
    expect(store.todos.length, 2);
  });

  test('日記と目標', () {
    store.setDiary(day, '明日は早起き');
    expect(store.diaryFor(day), '明日は早起き');
    store.setDiary(day, '  ');
    expect(store.diaryEntries, isEmpty);
    store.addGoal('資格に合格');
    store.updateGoal(store.goals.single.copyWith(done: true));
    expect(store.goals.single.done, isTrue);
  });

  test('通知は未来の予定だけを直近順に最大件数まで', () {
    store.saveEvent(date: day, title: 'past', colorHex: '#FF0000', start: 60, end: 120);
    store.saveEvent(date: day, title: 'later', colorHex: '#FF0000', start: 900, end: 960);
    store.saveEvent(date: day, title: 'soon', colorHex: '#FF0000', start: 700, end: 720);
    store.saveEvent(date: day, title: 'off', colorHex: '#FF0000', start: 800, end: 820, notify: false);
    final now = DateTime(2026, 12, 11, 10);
    final list = upcomingEventStarts(store.allEvents, now, 64);
    expect(list.map((x) => x.$1.title), ['soon', 'later']);
    expect(upcomingEventStarts(store.allEvents, now, 1).length, 1);
  });
}
