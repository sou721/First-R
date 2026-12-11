// 画面に依存しない計算処理（円グラフの角度計算・重なりチェック・集計など）

import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'models.dart';

const int kMinutesPerDay = 1440;
const int kStep = 5; // 5分単位

// ---------------------------------------------------------------- 日付

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// 夏時間の影響を受けないよう、年月日で日数を足す。
DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

// ---------------------------------------------------------------- 時刻

String formatHM(int minute) {
  final h = minute ~/ 60;
  final m = minute % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

int roundToStep(num minute, {int step = kStep}) => (minute / step).round() * step;

int clampMinute(int m) => m.clamp(0, kMinutesPerDay);

// ---------------------------------------------------------------- 円グラフの角度
// 0時を真上に置き、時計回りに進める。1分 = 0.25度。

/// 分 → 角度（ラジアン。0 = 右方向、時計回りが正。Canvasの座標系と同じ）
double minuteToAngle(num minute) => minute / kMinutesPerDay * 2 * math.pi - math.pi / 2;

/// 中心からの座標 → 0..1440 の分（丸めなし）
double offsetToMinute(Offset point, Offset center) {
  final d = point - center;
  var a = math.atan2(d.dy, d.dx) + math.pi / 2; // 真上を0に
  if (a < 0) a += 2 * math.pi;
  if (a >= 2 * math.pi) a -= 2 * math.pi;
  return a / (2 * math.pi) * kMinutesPerDay;
}

/// タップ位置 → 5分単位に丸めた時刻（1440 は 0 に戻す）
int offsetToStepMinute(Offset point, Offset center) {
  final m = roundToStep(offsetToMinute(point, center));
  return m >= kMinutesPerDay ? 0 : m;
}

/// 移動中の角度差を -720..720 の分に変換する（0時をまたいでも連続になるように）
double wrapDelta(double deltaMinutes) {
  var d = deltaMinutes;
  while (d > kMinutesPerDay / 2) {
    d -= kMinutesPerDay;
  }
  while (d < -kMinutesPerDay / 2) {
    d += kMinutesPerDay;
  }
  return d;
}

// ---------------------------------------------------------------- 重なり

bool rangesOverlap(int s1, int e1, int s2, int e2) => s1 < e2 && s2 < e1;

/// [events] の中で [start, end) と重なる予定を返す（[ignoreId] は除外）
Event? findOverlap(List<Event> events, int start, int end, {String? ignoreId}) {
  for (final e in events) {
    if (e.id == ignoreId) continue;
    if (rangesOverlap(start, end, e.startMinute, e.endMinute)) return e;
  }
  return null;
}

/// [minute] から空いている区間の終わり（次の予定の開始 or 1440）。
/// [minute] がすでに予定の中なら null。
int? freeUntil(List<Event> events, int minute, {String? ignoreId}) {
  var limit = kMinutesPerDay;
  for (final e in events) {
    if (e.id == ignoreId) continue;
    if (e.startMinute <= minute && minute < e.endMinute) return null;
    if (e.startMinute >= minute && e.startMinute < limit) limit = e.startMinute;
  }
  return limit;
}

/// 指定時刻にある予定
Event? eventAt(List<Event> events, double minute) {
  for (final e in events) {
    if (e.startMinute <= minute && minute < e.endMinute) return e;
  }
  return null;
}

/// [from] 以降で最初に空いている5分単位の時刻（なければ0時から探し直し、全部埋まっていれば null）
int? firstFreeStart(List<Event> events, {int from = 0}) {
  final start = (from ~/ kStep) * kStep;
  for (var i = 0; i < kMinutesPerDay; i += kStep) {
    final m = (start + i) % kMinutesPerDay;
    if (eventAt(events, m.toDouble()) == null) return m;
  }
  return null;
}

/// 予定を入れる候補の開始時刻（最後の予定の終わり）
int nextFreeStart(List<Event> events) {
  var latest = 0;
  for (final e in events) {
    if (e.endMinute > latest) latest = e.endMinute;
  }
  return latest >= kMinutesPerDay ? 0 : latest;
}

// ---------------------------------------------------------------- 日付またぎの分割

class DayRange {
  final String date;
  final int start;
  final int end;
  const DayRange(this.date, this.start, this.end);

  @override
  String toString() => 'DayRange($date, $start, $end)';
}

/// 開始 >= 終了 のときは翌日にまたがるとみなし、2件に分ける。
/// 例：23:00〜7:00 → 当日 23:00〜24:00 ＋ 翌日 0:00〜7:00
List<DayRange> splitAcrossMidnight(String date, int start, int end) {
  if (end > start) return [DayRange(date, start, end)];
  final next = dateKey(addDays(parseDateKey(date), 1));
  return [DayRange(date, start, kMinutesPerDay), if (end > 0) DayRange(next, 0, end)];
}

// ---------------------------------------------------------------- 集計

class TitleTotal {
  final String title;
  final String colorHex;
  final int minutes;
  const TitleTotal(this.title, this.colorHex, this.minutes);
}

/// 予定名ごとに (endMinute - startMinute) を足して、多い順に並べる。
List<TitleTotal> totalsByTitle(Iterable<Event> events) {
  final minutes = <String, int>{};
  final colors = <String, String>{};
  for (final e in events) {
    minutes[e.title] = (minutes[e.title] ?? 0) + e.duration;
    colors.putIfAbsent(e.title, () => e.colorHex);
  }
  final list = minutes.entries.map((m) => TitleTotal(m.key, colors[m.key]!, m.value)).toList()
    ..sort((a, b) {
      final c = b.minutes.compareTo(a.minutes);
      return c != 0 ? c : a.title.compareTo(b.title);
    });
  return list;
}

int sumMinutes(Iterable<Event> events) => events.fold(0, (s, e) => s + e.duration);
