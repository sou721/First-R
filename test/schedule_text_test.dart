import 'package:day_circle/models.dart';
import 'package:day_circle/palette.dart';
import 'package:day_circle/schedule_text.dart';
import 'package:day_circle/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('テキストの読み取り', () {
    test('1行1件の基本形', () {
      final r = parseScheduleText('2026-12-14 07:00-07:30 朝ごはん');
      expect(r.skipped, isEmpty);
      final l = r.lines.single;
      expect((l.lineNo, l.date, l.start, l.end, l.title), (1, '2026-12-14', 420, 450, '朝ごはん'));
    });

    test('空行と # の行は読み飛ばし、行番号は元の行のまま', () {
      final r = parseScheduleText('# 月曜\n\n2026-12-14 09:00-12:00 仕事\n');
      expect(r.skipped, isEmpty);
      expect(r.lines.single.lineNo, 3);
    });

    test('予定名の空白はそのまま、前後の空白は除く', () {
      final r = parseScheduleText('  2026-12-14 09:00-12:00  英語 の 勉強  ');
      expect(r.lines.single.title, '英語 の 勉強');
    });

    test('日付をまたぐ予定と 24:00 を受け付ける', () {
      final r = parseScheduleText('2026-12-14 23:00-07:00 睡眠\n2026-12-14 22:00-24:00 読書');
      expect(r.skipped, isEmpty);
      expect((r.lines[0].start, r.lines[0].end), (1380, 420));
      expect(r.lines[1].end, 1440);
    });

    test('全角の数字・記号、「〜」区切り、1桁の月日・時も読める', () {
      final r = parseScheduleText('２０２６－１２－１４　７：００〜７：３０　コーヒー\n2026-1-5 9:00~9:30 散歩');
      expect(r.skipped, isEmpty);
      expect((r.lines[0].date, r.lines[0].start, r.lines[0].title), ('2026-12-14', 420, 'コーヒー'));
      expect((r.lines[1].date, r.lines[1].start), ('2026-01-05', 540));
    });

    test('読めない行は理由つきで飛ばす', () {
      final r = parseScheduleText(
        [
          '明日 7:00 朝ごはん', // 1 形が違う
          '2026-12-14 07:00-07:30', // 2 予定名なし
          '2026-02-30 07:00-07:30 朝ごはん', // 3 存在しない日付
          '2026-12-14 25:00-26:00 夜', // 4 存在しない時刻
          '2026-12-14 07:03-07:30 朝ごはん', // 5 5分単位でない
          '2026-12-14 07:00-07:00 朝ごはん', // 6 長さ0
          '2026-12-14 07:00-24:30 長い', // 7 24:30 は無い
        ].join('\n'),
      );
      expect(r.lines, isEmpty);
      expect(r.skipped.map((s) => (s.lineNo, s.reason)).toList(), [
        (1, SkipReason.format),
        (2, SkipReason.format),
        (3, SkipReason.invalidDate),
        (4, SkipReason.invalidTime),
        (5, SkipReason.notStep),
        (6, SkipReason.zeroLength),
        (7, SkipReason.invalidTime),
      ]);
    });
  });

  test('書き出しは日付・開始時刻順で、取り込みと同じ形式', () {
    Event e(String d, int s, int en, String t) =>
        Event(id: '$d$s', date: d, title: t, colorHex: '#000000', startMinute: s, endMinute: en);
    final text = formatScheduleText([
      e('2026-12-15', 0, 420, '睡眠'),
      e('2026-12-14', 540, 720, '仕事'),
      e('2026-12-14', 420, 450, '朝ごはん'),
      e('2026-12-14', 1380, 1440, '睡眠'),
    ]);
    expect(
      text,
      '2026-12-14 07:00-07:30 朝ごはん\n'
      '2026-12-14 09:00-12:00 仕事\n'
      '2026-12-14 23:00-24:00 睡眠\n'
      '2026-12-15 00:00-07:00 睡眠',
    );
  });

  group('ストアへの取り込み', () {
    late AppStore store;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = await AppStore.load();
    });

    test('履歴に同じ予定名があればその色を使う', () {
      store.saveEvent(date: '2026-12-01', title: '仕事', colorHex: '#123456', start: 0, end: 60);
      final r = store.importText('2026-12-14 09:00-12:00 仕事');
      expect(r.imported, 1);
      expect(store.eventsOn('2026-12-14').single.colorHex, '#123456');
    });

    test('新しい予定名はパレットから自動で選び、同じ取り込み内の同名は同じ色・別名は別の色', () {
      store.importText('2026-12-14 07:00-07:30 朝ごはん\n2026-12-14 09:00-12:00 仕事\n2026-12-15 07:00-07:30 朝ごはん');
      final day1 = store.eventsOn('2026-12-14');
      final breakfast1 = day1.firstWhere((e) => e.title == '朝ごはん').colorHex;
      final work = day1.firstWhere((e) => e.title == '仕事').colorHex;
      final breakfast2 = store.eventsOn('2026-12-15').single.colorHex;
      expect(kPalette, contains(breakfast1));
      expect(breakfast2, breakfast1);
      expect(work, isNot(breakfast1));
      // 取り込んだ予定名は履歴に入る
      expect(store.history.map((h) => h.title), containsAll(['朝ごはん', '仕事']));
    });

    test('自動の色は履歴で使っている色を避ける', () {
      final first = store.colorForTitle('読書');
      store.saveEvent(date: '2026-12-01', title: '別の予定', colorHex: first, start: 0, end: 60);
      expect(store.colorForTitle('読書'), isNot(first));
    });

    test('既存の予定や先の行と重なる行は飛ばし、相手の予定を結果に残す', () {
      store.saveEvent(date: '2026-12-14', title: '仕事', colorHex: '#123456', start: 540, end: 720);
      final r = store.importText(
        [
          '2026-12-14 07:00-07:30 朝ごはん', // 1 取り込む
          '2026-12-14 11:00-13:00 打ち合わせ', // 2 既存の「仕事」と重なる
          '2026-12-14 07:15-08:00 散歩', // 3 1行目と重なる
          'メモ', // 4 形が違う
          '2026-12-14 12:00-13:00 昼ごはん', // 5 取り込む
        ].join('\n'),
      );
      expect(r.imported, 2);
      expect(r.skipped.map((s) => (s.lineNo, s.reason)).toList(), [
        (2, SkipReason.overlap),
        (3, SkipReason.overlap),
        (4, SkipReason.format),
      ]);
      expect(r.skipped[0].conflict?.title, '仕事');
      expect(r.skipped[1].conflict?.title, '朝ごはん');
      expect(store.eventsOn('2026-12-14').map((e) => e.title), ['朝ごはん', '仕事', '昼ごはん']);
    });

    test('日付をまたぐ行は2日に分けて取り込み、翌日側の重なりも検出する', () {
      expect(store.importText('2026-12-14 23:00-07:00 睡眠').imported, 1);
      expect(store.eventsOn('2026-12-15').single.endMinute, 420);
      final r = store.importText('2026-12-15 23:30-06:00 夜ふかし\n2026-12-15 06:30-07:30 朝');
      expect(r.imported, 1);
      expect(r.skipped.single.lineNo, 2);
    });

    test('取り込みは保存され、読み直しても残る', () async {
      store.importText('2026-12-14 07:00-07:30 朝ごはん');
      final again = await AppStore.load();
      expect(again.eventsOn('2026-12-14').single.title, '朝ごはん');
    });

    test('書き出したテキストを別の端末に取り込むと同じ予定になる', () async {
      const src =
          '2026-12-14 07:00-07:30 朝ごはん\n'
          '2026-12-14 09:00-12:00 仕事\n'
          '2026-12-14 23:00-07:00 睡眠\n'
          '2026-12-16 18:00-19:00 ジム';
      store.importText(src);
      final exported = store.exportText(DateTime(2026, 12, 14), 3);
      expect(exported.split('\n'), [
        '2026-12-14 07:00-07:30 朝ごはん',
        '2026-12-14 09:00-12:00 仕事',
        '2026-12-14 23:00-24:00 睡眠',
        '2026-12-15 00:00-07:00 睡眠',
        '2026-12-16 18:00-19:00 ジム',
      ]);

      SharedPreferences.setMockInitialValues({});
      final other = await AppStore.load();
      expect(other.importText(exported).skipped, isEmpty);
      expect(other.exportText(DateTime(2026, 12, 14), 3), exported);
    });
  });
}
