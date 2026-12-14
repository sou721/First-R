// 同期データの形とマージ（画面や通信に依存しない純粋な処理）
//
// データは「コレクション → ID → レコード」の形で持つ。
//   レコード = 中身（JSON）と更新時刻 u（ミリ秒）。消したものは中身の代わりに「削除済み」の印を持つ。
// 2台で同じ ID が違っていたら、更新時刻の新しいほうを残す（Last-Writer-Wins）。
// 削除済みの印も同じ規則で比べるので、消した予定はほかの端末でも消える。

import 'dart:convert';

/// 同期するコレクション名
abstract final class SyncCollections {
  static const events = 'events';
  static const diary = 'diary';
  static const goals = 'goals';
  static const todos = 'todos';
  static const templates = 'templates';
  static const history = 'history';
  static const settings = 'settings';
  static const autoImported = 'autoImported';

  static const all = [events, diary, goals, todos, templates, history, settings, autoImported];
}

const String kSyncFormat = 'dayc-sync';
const int kSyncVersion = 1;

/// 1件のレコード
class SyncRecord {
  /// 更新時刻（ミリ秒）。同期を入れる前からあるデータは 0。
  final int u;

  /// 中身（JSON にできる値）。削除済みなら null。
  final Object? d;
  final bool deleted;

  const SyncRecord.alive(this.u, Object this.d) : deleted = false;
  const SyncRecord.deleted(this.u) : d = null, deleted = true;

  Map<String, Object?> toJson() => deleted ? {'u': u, 'x': 1} : {'u': u, 'd': d};

  static SyncRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final u = j['u'];
    if (u is! int) return null;
    if (j['x'] != null) return SyncRecord.deleted(u);
    final d = j['d'];
    if (d == null) return null;
    return SyncRecord.alive(u, d);
  }

  String get canonical => canonicalJson(toJson());

  @override
  bool operator ==(Object other) => other is SyncRecord && other.canonical == canonical;

  @override
  int get hashCode => canonical.hashCode;
}

/// コレクション名 → ID → レコード
typedef SyncData = Map<String, Map<String, SyncRecord>>;

/// キーを並べ替えた JSON（同じ中身なら必ず同じ文字列になる）
String canonicalJson(Object? v) => jsonEncode(_sortKeys(v));

Object? _sortKeys(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: _sortKeys(v[k])};
  }
  if (v is List) return v.map(_sortKeys).toList();
  return v;
}

/// [a] と [b] のどちらを残すか。[a] を残すなら true。
/// 時刻が同じときは、[preferB] なら b、そうでなければ「削除済み」→ 中身の文字列の大きいほう、で必ず同じ答えにする。
bool keepFirst(SyncRecord a, SyncRecord b, {bool preferB = false}) {
  if (a.u != b.u) return a.u > b.u;
  if (preferB) return false;
  if (a.deleted != b.deleted) return a.deleted;
  return a.canonical.compareTo(b.canonical) >= 0;
}

/// 2つのデータを合わせる。[preferRemoteOnTie] は初回同期用（同じ時刻ならリポジトリ側を採る）。
SyncData mergeSyncData(SyncData local, SyncData remote, {bool preferRemoteOnTie = false}) {
  final out = <String, Map<String, SyncRecord>>{};
  for (final coll in {...local.keys, ...remote.keys}) {
    final l = local[coll] ?? const {};
    final r = remote[coll] ?? const {};
    final m = <String, SyncRecord>{};
    for (final id in {...l.keys, ...r.keys}) {
      final a = l[id];
      final b = r[id];
      if (a == null) {
        m[id] = b!;
      } else if (b == null) {
        m[id] = a;
      } else {
        m[id] = keepFirst(a, b, preferB: preferRemoteOnTie) ? a : b;
      }
    }
    out[coll] = m;
  }
  return out;
}

/// data.json の中身にする
Map<String, Object?> encodeSyncData(SyncData data) => {
  'format': kSyncFormat,
  'version': kSyncVersion,
  'collections': {
    for (final c in data.entries)
      if (c.value.isNotEmpty) c.key: {for (final r in c.value.entries) r.key: r.value.toJson()},
  },
};

String encodeSyncText(SyncData data) =>
    '${const JsonEncoder.withIndent(' ').convert(_sortKeys(encodeSyncData(data)))}\n';

/// data.json を読む。形が違えば FormatException（その場合は上書きしない）。
SyncData decodeSyncText(String text) {
  if (text.trim().isEmpty) return {};
  final j = jsonDecode(text);
  if (j is! Map) throw const FormatException('not an object');
  if (j.isEmpty) return {};
  if (j['format'] != kSyncFormat) throw const FormatException('unknown format');
  final v = j['version'];
  if (v is! int || v > kSyncVersion) throw const FormatException('unsupported version');
  final colls = j['collections'];
  if (colls is! Map) return {};
  final out = <String, Map<String, SyncRecord>>{};
  for (final c in colls.entries) {
    if (c.value is! Map) continue;
    final m = <String, SyncRecord>{};
    for (final r in (c.value as Map).entries) {
      final rec = SyncRecord.fromJson(r.value);
      if (rec != null) m[r.key.toString()] = rec;
    }
    out[c.key.toString()] = m;
  }
  return out;
}

/// 中身が同じか（書き込みが必要かの判断に使う）
bool sameSyncData(SyncData a, SyncData b) => canonicalJson(encodeSyncData(a)) == canonicalJson(encodeSyncData(b));

// ---------------------------------------------------------------- 重複の整理

/// 中身が同じ予定（日付・開始・終了・予定名が同じ）が複数あれば、ID が最小のものだけ残し、ほかは削除済みにする。
/// どの端末でも同じものを残すので、2台が別々に整理しても結果が一致する。
/// 2台で同じ行を同時に自動取り込みした場合などの重複もこれで消える。
void dedupeEvents(SyncData data, int now) => _dedupe(data, SyncCollections.events, now, (d) {
  if (d is! Map) return null;
  return '${d['date']}|${d['startMinute']}|${d['endMinute']}|${d['title']}';
});

/// 初回同期用：目標・ToDo・テンプレートで中身が同じものを1つにする
void dedupeForFirstSync(SyncData data, int now) {
  _dedupe(data, SyncCollections.goals, now, (d) => d is Map ? '${d['text']}|${d['done']}|${d['dueDate']}' : null);
  _dedupe(data, SyncCollections.todos, now, (d) => d is Map ? '${d['text']}|${d['isDone']}' : null);
  _dedupe(data, SyncCollections.templates, now, (d) => d is Map ? canonicalJson([d['name'], d['items']]) : null);
}

void _dedupe(SyncData data, String coll, int now, String? Function(Object? d) keyOf) {
  final m = data[coll];
  if (m == null) return;
  final groups = <String, List<String>>{};
  for (final e in m.entries) {
    if (e.value.deleted) continue;
    final k = keyOf(e.value.d);
    if (k != null) (groups[k] ??= []).add(e.key);
  }
  for (final ids in groups.values) {
    if (ids.length < 2) continue;
    ids.sort();
    for (final id in ids.skip(1)) {
      final u = m[id]!.u >= now ? m[id]!.u + 1 : now;
      m[id] = SyncRecord.deleted(u);
    }
  }
}

/// 初回同期用：同じ日の日記が両方にあって中身が違えば、つなげて1つにする（どちらも消さない）
void joinDiaryForFirstSync(SyncData merged, SyncData local, SyncData remote, int now) {
  final l = local[SyncCollections.diary] ?? const {};
  final r = remote[SyncCollections.diary] ?? const {};
  final m = merged[SyncCollections.diary] ??= {};
  for (final date in l.keys) {
    final a = l[date]!;
    final b = r[date];
    if (b == null || a.deleted || b.deleted) continue;
    final ta = a.d.toString().trim();
    final tb = b.d.toString().trim();
    if (ta == tb) continue;
    final String text;
    if (tb.contains(ta)) {
      text = tb;
    } else if (ta.contains(tb)) {
      text = ta;
    } else {
      text = '$tb\n\n$ta';
    }
    final cur = m[date];
    if (cur != null && !cur.deleted && cur.d.toString().trim() == text) continue;
    m[date] = SyncRecord.alive(now, text);
  }
}
