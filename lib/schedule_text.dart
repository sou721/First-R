// 予定のテキスト形式（1行1件）の読み取りと書き出し
//   2026-12-14 07:00-07:30 朝ごはん
// ・終了が開始より前（例 23:00-07:00）は日付をまたぐ予定として扱う（保存時に2件に分かれる）
// ・終了には 24:00 も使える
// ・空行と # で始まる行は読み飛ばす

import 'logic.dart';
import 'models.dart';

/// 読み取れた1行
class ParsedLine {
  final int lineNo; // 1始まり
  final String raw;
  final String date; // yyyy-MM-dd
  final int start;
  final int end;
  final String title;

  const ParsedLine({
    required this.lineNo,
    required this.raw,
    required this.date,
    required this.start,
    required this.end,
    required this.title,
  });
}

/// 取り込めなかった理由
enum SkipReason {
  /// 「日付 開始-終了 予定名」の形になっていない
  format,

  /// 存在しない日付
  invalidDate,

  /// 存在しない時刻
  invalidTime,

  /// 5分単位でない
  notStep,

  /// 開始と終了が同じ
  zeroLength,

  /// 既存の予定（または先に取り込んだ行）と重なる
  overlap,
}

class SkippedLine {
  final int lineNo;
  final String raw;
  final SkipReason reason;

  /// 重なった相手の予定（reason == overlap のとき）
  final Event? conflict;

  const SkippedLine(this.lineNo, this.raw, this.reason, {this.conflict});
}

class ParseResult {
  final List<ParsedLine> lines;
  final List<SkippedLine> skipped;
  const ParseResult(this.lines, this.skipped);
}

final _lineRe = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})\s+(\d{1,2}):(\d{2})\s*[-~〜]\s*(\d{1,2}):(\d{2})\s+(.+)$');

/// 全角の数字・記号・空白を半角にそろえる（日本語入力のまま貼り付けても読めるように）
String normalizeScheduleLine(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0xFF10 && r <= 0xFF19) {
      b.writeCharCode(r - 0xFF10 + 0x30); // ０-９
    } else if (r == 0xFF1A) {
      b.write(':'); // ：
    } else if (r == 0xFF0D || r == 0x2212 || r == 0x2010 || r == 0x2013 || r == 0x2014 || r == 0x30FC) {
      b.write('-'); // －−‐–—ー
    } else if (r == 0xFF5E) {
      b.write('~'); // ～
    } else if (r == 0x3000) {
      b.write(' '); // 全角スペース
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString().trim();
}

/// テキストを1行ずつ読み取る。読めない行は理由つきで skipped に入る。
ParseResult parseScheduleText(String text) {
  final ok = <ParsedLine>[];
  final skipped = <SkippedLine>[];
  final rows = text.split(RegExp(r'\r\n|\r|\n'));
  for (var i = 0; i < rows.length; i++) {
    final raw = rows[i];
    final lineNo = i + 1;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    // 予定名は全角のまま残したいので、先頭の「日付 時刻」部分だけを正規化して照合する
    final m = _matchLine(trimmed);
    if (m == null) {
      skipped.add(SkippedLine(lineNo, raw, SkipReason.format));
      continue;
    }
    final (y, mo, d, sh, sm, eh, em, title) = m;

    final date = DateTime(y, mo, d);
    if (mo < 1 || mo > 12 || d < 1 || date.year != y || date.month != mo || date.day != d) {
      skipped.add(SkippedLine(lineNo, raw, SkipReason.invalidDate));
      continue;
    }
    final start = sh * 60 + sm;
    final end = eh * 60 + em;
    if (sh > 23 || sm > 59 || em > 59 || end > kMinutesPerDay) {
      skipped.add(SkippedLine(lineNo, raw, SkipReason.invalidTime));
      continue;
    }
    if (start % kStep != 0 || end % kStep != 0) {
      skipped.add(SkippedLine(lineNo, raw, SkipReason.notStep));
      continue;
    }
    if (start == end) {
      skipped.add(SkippedLine(lineNo, raw, SkipReason.zeroLength));
      continue;
    }
    ok.add(ParsedLine(lineNo: lineNo, raw: raw, date: dateKey(date), start: start, end: end, title: title));
  }
  return ParseResult(ok, skipped);
}

(int, int, int, int, int, int, int, String)? _matchLine(String line) {
  // 予定名の手前（3つ目の空白区切りまで）を正規化して照合し、予定名は元の文字のまま取り出す
  final norm = normalizeScheduleLine(line);
  final m = _lineRe.firstMatch(norm);
  if (m == null) return null;
  final title = _originalTitle(line, m.group(8)!.trim());
  if (title.isEmpty) return null;
  int g(int i) => int.parse(m.group(i)!);
  return (g(1), g(2), g(3), g(4), g(5), g(6), g(7), title);
}

/// 正規化後の予定名の長さを手がかりに、元の行から予定名を切り出す。
/// 正規化は1文字を1文字に置き換えるだけなので、末尾から同じ文字数を取ればよい。
String _originalTitle(String original, String normalizedTitle) {
  final runes = original.trim().runes.toList();
  final n = normalizedTitle.runes.length;
  if (n > runes.length) return normalizedTitle;
  return String.fromCharCodes(runes.sublist(runes.length - n)).trim();
}

/// 1件を1行に書き出す
String formatScheduleLine(Event e) => '${e.date} ${formatHM(e.startMinute)}-${formatHM(e.endMinute)} ${e.title}';

/// 日付・開始時刻順に並べて書き出す
String formatScheduleText(Iterable<Event> events) {
  final list = events.toList()
    ..sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : a.startMinute.compareTo(b.startMinute);
    });
  return list.map(formatScheduleLine).join('\n');
}
