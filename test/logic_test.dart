import 'dart:math' as math;

import 'package:day_circle/l10n.dart';
import 'package:day_circle/logic.dart';
import 'package:day_circle/models.dart';
import 'package:day_circle/palette.dart';
import 'package:flutter_test/flutter_test.dart';

Event ev(String id, int s, int e, {String title = 'A', String date = '2026-12-11'}) =>
    Event(id: id, date: date, title: title, colorHex: '#FF0000', startMinute: s, endMinute: e);

void main() {
  group('角度と時刻', () {
    const c = Offset(100, 100);

    test('0時は真上、6時は右、12時は真下、18時は左', () {
      expect(offsetToStepMinute(const Offset(100, 0), c), 0);
      expect(offsetToStepMinute(const Offset(200, 100), c), 360);
      expect(offsetToStepMinute(const Offset(100, 200), c), 720);
      expect(offsetToStepMinute(const Offset(0, 100), c), 1080);
    });

    test('1分 = 0.25度、開始角度は -90度から', () {
      expect(minuteToAngle(0), closeTo(-math.pi / 2, 1e-9));
      expect(minuteToAngle(4) - minuteToAngle(0), closeTo(math.pi / 180, 1e-9));
    });

    test('5分単位に丸め、24:00付近は0時に戻す', () {
      expect(roundToStep(62), 60);
      expect(roundToStep(63), 65);
      final nearMidnight = c + Offset(math.cos(minuteToAngle(1439)), math.sin(minuteToAngle(1439))) * 50;
      expect(offsetToStepMinute(nearMidnight, c), 0);
    });

    test('移動量は0時をまたいでも連続', () {
      expect(wrapDelta(1430), -10);
      expect(wrapDelta(-1430), 10);
      expect(wrapDelta(30), 30);
    });

    test('時刻の表示', () {
      expect(formatHM(0), '00:00');
      expect(formatHM(545), '09:05');
      expect(formatHM(1440), '24:00');
    });
  });

  group('重なり', () {
    final events = [ev('1', 60, 120), ev('2', 180, 240)];

    test('境界が接しているだけなら重ならない', () {
      expect(findOverlap(events, 120, 180), isNull);
      expect(findOverlap(events, 0, 60), isNull);
    });

    test('一部でも重なれば検出', () {
      expect(findOverlap(events, 110, 130)?.id, '1');
      expect(findOverlap(events, 100, 300)?.id, '1');
    });

    test('自分自身は除外', () {
      expect(findOverlap(events, 70, 110, ignoreId: '1'), isNull);
    });

    test('空き時間の終わり', () {
      expect(freeUntil(events, 120), 180);
      expect(freeUntil(events, 240), 1440);
      expect(freeUntil(events, 90), isNull);
      expect(nextFreeStart(events), 240);
      expect(firstFreeStart(events), 0);
      expect(firstFreeStart(events, from: 62), 120);
      expect(firstFreeStart([ev('x', 0, 1440)]), isNull);
    });
  });

  group('日付またぎ', () {
    test('23:00〜7:00 は2件に分ける', () {
      final r = splitAcrossMidnight('2026-12-31', 23 * 60, 7 * 60);
      expect(r.length, 2);
      expect((r[0].date, r[0].start, r[0].end), ('2026-12-31', 1380, 1440));
      expect((r[1].date, r[1].start, r[1].end), ('2027-01-01', 0, 420));
    });

    test('終了が0:00なら翌日分は作らない', () {
      final r = splitAcrossMidnight('2026-12-11', 1380, 0);
      expect(r.length, 1);
      expect(r[0].end, 1440);
    });

    test('通常の予定はそのまま', () {
      expect(splitAcrossMidnight('2026-12-11', 60, 120).length, 1);
    });
  });

  test('集計：予定名ごとに合計して多い順', () {
    final t = totalsByTitle([
      ev('1', 0, 60, title: '勉強'),
      ev('2', 60, 420, title: '睡眠'),
      ev('3', 600, 720, title: '勉強'),
    ]);
    expect(t.map((x) => (x.title, x.minutes)).toList(), [('睡眠', 360), ('勉強', 180)]);
  });

  test('日付キー', () {
    expect(dateKey(DateTime(2026, 3, 5)), '2026-03-05');
    expect(parseDateKey('2026-03-05'), DateTime(2026, 3, 5));
    expect(dateKey(addDays(DateTime(2026, 2, 28), 1)), '2026-03-01');
  });

  test('パレットは100色以上で重複なし', () {
    expect(kPalette.length, greaterThanOrEqualTo(100));
    expect(kPalette.toSet().length, kPalette.length);
  });

  test('すべての言語に同じ文字列キーがある', () {
    final keys = l10nKeysByLanguage;
    for (final lang in keys.keys) {
      expect(keys[lang], keys['ja'], reason: lang);
    }
  });

  test('時間の表示', () {
    expect(L10n('ja').duration(125), '2時間5分');
    expect(L10n('en').duration(60), '1h');
    expect(L10n('en').duration(5), '5m');
  });
}
