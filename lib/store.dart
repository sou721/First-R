// アプリ全体の状態と保存処理。端末内（SharedPreferences）にJSONで保存する。

import 'dart:convert';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'logic.dart';
import 'models.dart';
import 'palette.dart';
import 'schedule_text.dart';
import 'sync/records.dart';

part 'store_sync.dart';

const int kMaxHistory = 100;
const _uuid = Uuid();

String newId() => _uuid.v4();

/// 保存結果。重なりがあれば [conflict] に相手の予定が入る。
class SaveResult {
  final bool ok;
  final Event? conflict;
  const SaveResult.ok() : ok = true, conflict = null;
  const SaveResult.conflict(this.conflict) : ok = false;
}

class AppStore extends ChangeNotifier {
  AppStore._(this._prefs);

  final SharedPreferences _prefs;

  /// 端末の中の保存先（同期の設定などもここに置く。同期データには入らない）
  SharedPreferences get prefs => _prefs;

  static const _kEvents = 'events';
  static const _kHistory = 'history';
  static const _kTemplates = 'templates';
  static const _kDiary = 'diary';
  static const _kGoals = 'goals';
  static const _kTodos = 'todos';
  static const _kSettings = 'settings';
  static const _kAutoImported = 'autoImportedLines';
  static const _kAutoReportedSkips = 'autoReportedSkips';
  static const _kSyncMeta = 'syncMeta';
  static const _kSyncTombs = 'syncTombs';

  /// 日付 → その日の予定
  final Map<String, List<Event>> _events = {};
  final List<HistoryItem> _history = [];
  final List<Template> _templates = [];
  final Map<String, String> _diary = {};
  final List<Goal> _goals = [];
  final List<Todo> _todos = [];
  AppSettings _settings = const AppSettings();

  /// 自動取り込みで一度取り込んだ行（二度と取り込まない）
  final Set<String> _autoImported = {};

  /// 前回の自動取り込みで「スキップ」として知らせた行（同じ知らせをくり返さない）
  Set<String> _autoReportedSkips = {};

  DateTime _selectedDate = dateOnly(DateTime.now());

  // ---- 同期用の記録（store_sync.dart）
  /// コレクション → ID → 更新時刻（ミリ秒）
  final Map<String, Map<String, int>> _syncMeta = {};

  /// コレクション → ID → 削除した時刻（削除済みの印）
  final Map<String, Map<String, int>> _syncTombs = {};

  /// コレクション → ID → 前回保存したときの中身（変化を見つけるため）
  final Map<String, Map<String, String>> _syncSeen = {};

  /// 同期の結果を当てはめている最中（このときの保存は「変更」と数えない）
  bool _applyingSync = false;

  /// 更新時刻に使う時計（テストで差し替える）
  DateTime Function() clock = DateTime.now;

  /// 同期の対象になるデータが変わったときに呼ばれる（少し後に同期するため）
  VoidCallback? onDataChanged;

  /// 予定や通知設定が変わったときに呼ばれる（通知の再登録用）
  VoidCallback? onScheduleChanged;

  static Future<AppStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = AppStore._(prefs);
    s._loadAll();
    return s;
  }

  void _loadAll() {
    final ev = _prefs.getString(_kEvents);
    if (ev != null) {
      final map = jsonDecode(ev) as Map<String, dynamic>;
      for (final entry in map.entries) {
        _events[entry.key] = (entry.value as List).map((e) => Event.fromJson(e as Map<String, dynamic>)).toList();
      }
    }
    _history.addAll(_decodeList(_kHistory, HistoryItem.fromJson));
    _templates.addAll(_decodeList(_kTemplates, Template.fromJson));
    _goals.addAll(_decodeList(_kGoals, Goal.fromJson));
    _todos.addAll(_decodeList(_kTodos, Todo.fromJson));
    _todos.sort((a, b) => a.order.compareTo(b.order));
    final d = _prefs.getString(_kDiary);
    if (d != null) _diary.addAll((jsonDecode(d) as Map<String, dynamic>).cast<String, String>());
    final st = _prefs.getString(_kSettings);
    if (st != null) _settings = AppSettings.fromJson(jsonDecode(st) as Map<String, dynamic>);
    _autoImported.addAll(_prefs.getStringList(_kAutoImported) ?? const []);
    _autoReportedSkips = (_prefs.getStringList(_kAutoReportedSkips) ?? const []).toSet();
    _loadSyncMeta();
  }

  List<T> _decodeList<T>(String key, T Function(Map<String, dynamic>) f) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => f(e as Map<String, dynamic>)).toList();
  }

  void _saveEvents() {
    _events.removeWhere((_, v) => v.isEmpty);
    _prefs.setString(_kEvents, jsonEncode(_events.map((k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()))));
    _track(SyncCollections.events);
  }

  static const _collectionOfKey = {
    _kHistory: SyncCollections.history,
    _kTemplates: SyncCollections.templates,
    _kGoals: SyncCollections.goals,
    _kTodos: SyncCollections.todos,
  };

  void _saveList(String key, List<dynamic> list) {
    _prefs.setString(key, jsonEncode(list.map((e) => e.toJson()).toList()));
    _track(_collectionOfKey[key]!);
  }

  /// 一括処理中は保存と通知をまとめて最後に1回だけ行う
  int _batchDepth = 0;
  bool _batchDirty = false;

  void _eventsChanged() {
    if (_batchDepth > 0) {
      _batchDirty = true;
      return;
    }
    _saveEvents();
    notifyListeners();
    onScheduleChanged?.call();
  }

  /// 同期の結果を当てはめたあとの再描画と通知の再登録
  void _notifyAfterSync() {
    notifyListeners();
    onScheduleChanged?.call();
  }

  // ------------------------------------------------------------ 表示中の日付

  DateTime get selectedDate => _selectedDate;
  String get selectedKey => dateKey(_selectedDate);

  set selectedDate(DateTime d) {
    _selectedDate = dateOnly(d);
    notifyListeners();
  }

  void shiftSelectedDate(int days) => selectedDate = addDays(_selectedDate, days);

  // ------------------------------------------------------------ 予定

  List<Event> eventsOn(String date) {
    final list = List<Event>.of(_events[date] ?? const []);
    list.sort((a, b) => a.startMinute.compareTo(b.startMinute));
    return list;
  }

  /// [from] から [days] 日分の予定
  List<Event> eventsInRange(DateTime from, int days) {
    final out = <Event>[];
    for (var i = 0; i < days; i++) {
      out.addAll(_events[dateKey(addDays(from, i))] ?? const []);
    }
    return out;
  }

  Iterable<Event> get allEvents => _events.values.expand((e) => e);

  /// これまでに使ったすべての予定名
  List<String> allTitles() {
    final set = <String>{for (final e in allEvents) e.title};
    return set.toList()..sort();
  }

  /// 予定を追加・更新する。開始 >= 終了 なら日付をまたぐ予定として2件に分ける。
  SaveResult saveEvent({
    Event? original,
    required String date,
    required String title,
    required String colorHex,
    required int start,
    required int end,
    bool notify = true,
  }) {
    final ranges = splitAcrossMidnight(date, start, end);
    for (final r in ranges) {
      final c = findOverlap(_events[r.date] ?? const [], r.start, r.end, ignoreId: original?.id);
      if (c != null) return SaveResult.conflict(c);
    }
    if (original != null) {
      _events[original.date]?.removeWhere((e) => e.id == original.id);
    }
    for (var i = 0; i < ranges.length; i++) {
      final r = ranges[i];
      final ev = Event(
        id: i == 0 && original != null ? original.id : newId(),
        date: r.date,
        title: title,
        colorHex: colorHex,
        startMinute: r.start,
        endMinute: r.end,
        notify: notify,
      );
      (_events[r.date] ??= []).add(ev);
    }
    _touchHistory(title, colorHex);
    _eventsChanged();
    return const SaveResult.ok();
  }

  /// 予定を同じ長さのまま [newStart] へ移動する
  SaveResult moveEvent(Event e, int newStart) {
    final start = newStart.clamp(0, kMinutesPerDay - e.duration);
    final end = start + e.duration;
    final list = _events[e.date] ?? [];
    final c = findOverlap(list, start, end, ignoreId: e.id);
    if (c != null) return SaveResult.conflict(c);
    final i = list.indexWhere((x) => x.id == e.id);
    if (i < 0) return const SaveResult.ok();
    list[i] = e.copyWith(startMinute: start, endMinute: end);
    _eventsChanged();
    return const SaveResult.ok();
  }

  void deleteEvent(Event e) {
    _events[e.date]?.removeWhere((x) => x.id == e.id);
    _eventsChanged();
  }

  // ------------------------------------------------------------ テキストからの取り込み

  /// 予定名に使う色：履歴に同じ予定名があればその色、なければパレットから自動で選ぶ。
  /// [taken] はこの取り込みで既に使った色（なるべく重ならないようにする）。
  String colorForTitle(String title, {Set<String> taken = const {}}) {
    for (final h in _history) {
      if (h.title == title) return h.colorHex;
    }
    final used = {for (final h in _history) h.colorHex.toUpperCase(), ...taken.map((c) => c.toUpperCase())};
    final candidates = kAutoColors;
    final startAt = stableHash(title) % candidates.length;
    for (var i = 0; i < candidates.length; i++) {
      final c = candidates[(startAt + i) % candidates.length];
      if (!used.contains(c.toUpperCase())) return c;
    }
    return candidates[startAt];
  }

  /// 読み取った行を順に取り込む。既存の予定や先に取り込んだ行と重なる行は飛ばす。
  ImportResult importLines(List<ParsedLine> lines) {
    final skipped = <SkippedLine>[];
    final assigned = <String, String>{}; // この取り込みで決めた 予定名 → 色
    var imported = 0;
    _batchDepth++;
    try {
      for (final l in lines) {
        final color = assigned[l.title] ?? colorForTitle(l.title, taken: assigned.values.toSet());
        final r = saveEvent(date: l.date, title: l.title, colorHex: color, start: l.start, end: l.end);
        if (r.ok) {
          assigned[l.title] = color;
          imported++;
        } else {
          skipped.add(SkippedLine(l.lineNo, l.raw, SkipReason.overlap, conflict: r.conflict));
        }
      }
    } finally {
      _batchDepth--;
    }
    if (_batchDirty) {
      _batchDirty = false;
      _eventsChanged();
    }
    return ImportResult(imported, skipped);
  }

  /// テキストを読み取って取り込む。読めなかった行と重なった行は、行番号順に skipped に入る。
  ImportResult importText(String text) {
    final parsed = parseScheduleText(text);
    final r = importLines(parsed.lines);
    final skipped = [...parsed.skipped, ...r.skipped]..sort((a, b) => a.lineNo.compareTo(b.lineNo));
    return ImportResult(r.imported, skipped);
  }

  // ------------------------------------------------------------ 予定ファイルの自動取り込み

  /// 自動取り込みで記録する行の目印。書式の揺れ（空白・全角など）では変わらないよう、読み取った中身で作る。
  static String autoImportKey(ParsedLine l) => '${l.date} ${formatHM(l.start)}-${formatHM(l.end)} ${l.title}';

  /// 取り込み済みとして記録している行の数
  int get autoImportedCount => _autoImported.length;

  /// 予定ファイルの中身を取り込む。
  /// ・記録済みの行は飛ばす（アプリで消した予定が復活しないように）
  /// ・取り込めた行は記録する
  /// ・重なって取り込めなかった行は記録せず、次回また試す（予定が空けば入る）
  /// ・読めない行・重なった行は「スキップ」として数える
  AutoImportResult autoImportText(String text) {
    final parsed = parseScheduleText(text);
    final fresh = parsed.lines.where((l) => !_autoImported.contains(autoImportKey(l))).toList();
    final r = importLines(fresh);
    final skippedNos = {for (final s in r.skipped) s.lineNo};
    final added = <String>[
      for (final l in fresh)
        if (!skippedNos.contains(l.lineNo)) autoImportKey(l),
    ];
    if (added.isNotEmpty) {
      _autoImported.addAll(added);
      _prefs.setStringList(_kAutoImported, _autoImported.toList());
      _track(SyncCollections.autoImported);
    }

    final byNo = {for (final l in fresh) l.lineNo: l};
    final skipKeys = <String>{
      for (final s in parsed.skipped) 'line:${s.raw.trim()}',
      for (final s in r.skipped) autoImportKey(byNo[s.lineNo]!),
    };
    // 追加がなく、スキップも前回知らせたものだけなら知らせない
    final hasNewSkip = skipKeys.any((k) => !_autoReportedSkips.contains(k));
    if (!setEquals(skipKeys, _autoReportedSkips)) {
      _autoReportedSkips = skipKeys;
      _prefs.setStringList(_kAutoReportedSkips, skipKeys.toList());
    }
    return AutoImportResult(
      added: added.length,
      skipped: skipKeys.length,
      shouldNotify: added.isNotEmpty || hasNewSkip,
    );
  }

  /// [from] から [days] 日分の予定をテキストに書き出す
  String exportText(DateTime from, int days) => formatScheduleText(eventsInRange(from, days));

  /// 削除の取り消し用。重なる場合は戻さない。
  SaveResult restoreEvent(Event e) {
    final list = _events[e.date] ??= [];
    final c = findOverlap(list, e.startMinute, e.endMinute, ignoreId: e.id);
    if (c != null) return SaveResult.conflict(c);
    list.removeWhere((x) => x.id == e.id);
    list.add(e);
    _eventsChanged();
    return const SaveResult.ok();
  }

  /// 前日の予定をコピーする。重なるものは飛ばし、追加した件数を返す。
  int copyFromPreviousDay(String date) {
    final prev = dateKey(addDays(parseDateKey(date), -1));
    var added = 0;
    for (final e in eventsOn(prev)) {
      if (findOverlap(_events[date] ?? const [], e.startMinute, e.endMinute) != null) continue;
      (_events[date] ??= []).add(e.copyWith(id: newId(), date: date));
      added++;
    }
    if (added > 0) _eventsChanged();
    return added;
  }

  void clearDay(String date) {
    _events.remove(date);
    _eventsChanged();
  }

  // ------------------------------------------------------------ 予定名の履歴

  /// 新しい順
  List<HistoryItem> get history {
    final list = List<HistoryItem>.of(_history);
    list.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    return list;
  }

  void _touchHistory(String title, String colorHex) {
    _history.removeWhere((h) => h.title == title);
    _history.add(HistoryItem(title: title, colorHex: colorHex, lastUsedAt: DateTime.now()));
    if (_history.length > kMaxHistory) {
      _history.sort((a, b) => a.lastUsedAt.compareTo(b.lastUsedAt));
      _history.removeRange(0, _history.length - kMaxHistory);
    }
    _saveList(_kHistory, _history);
  }

  void removeHistory(String title) {
    _history.removeWhere((h) => h.title == title);
    _saveList(_kHistory, _history);
    notifyListeners();
  }

  void clearHistory() {
    _history.clear();
    _saveList(_kHistory, _history);
    notifyListeners();
  }

  // ------------------------------------------------------------ テンプレート

  List<Template> get templates => List.unmodifiable(_templates);

  Template saveTemplateFromDay(String name, String date) {
    final t = Template(
      id: newId(),
      name: name,
      items: eventsOn(date)
          .map(
            (e) =>
                TemplateItem(title: e.title, colorHex: e.colorHex, startMinute: e.startMinute, endMinute: e.endMinute),
          )
          .toList(),
    );
    _templates.add(t);
    _saveList(_kTemplates, _templates);
    notifyListeners();
    return t;
  }

  void renameTemplate(String id, String name) {
    final i = _templates.indexWhere((t) => t.id == id);
    if (i < 0) return;
    _templates[i] = _templates[i].copyWith(name: name);
    _saveList(_kTemplates, _templates);
    notifyListeners();
  }

  void deleteTemplate(String id) {
    _templates.removeWhere((t) => t.id == id);
    _saveList(_kTemplates, _templates);
    notifyListeners();
  }

  /// テンプレートを適用する。[replace] が true ならその日の予定を置き換える。
  /// false のときは重なる項目を飛ばす。追加した件数を返す。
  int applyTemplate(Template t, String date, {bool replace = true}) {
    if (replace) _events.remove(date);
    var added = 0;
    for (final it in t.items) {
      if (findOverlap(_events[date] ?? const [], it.startMinute, it.endMinute) != null) continue;
      (_events[date] ??= []).add(
        Event(
          id: newId(),
          date: date,
          title: it.title,
          colorHex: it.colorHex,
          startMinute: it.startMinute,
          endMinute: it.endMinute,
        ),
      );
      added++;
    }
    _eventsChanged();
    return added;
  }

  // ------------------------------------------------------------ 日記

  String diaryFor(String date) => _diary[date] ?? '';

  /// 新しい順の (日付, 本文)
  List<MapEntry<String, String>> get diaryEntries {
    final list = _diary.entries.where((e) => e.value.trim().isNotEmpty).toList();
    list.sort((a, b) => b.key.compareTo(a.key));
    return list;
  }

  void setDiary(String date, String text) {
    if (text.trim().isEmpty) {
      _diary.remove(date);
    } else {
      _diary[date] = text;
    }
    _prefs.setString(_kDiary, jsonEncode(_diary));
    _track(SyncCollections.diary);
    notifyListeners();
  }

  // ------------------------------------------------------------ 目標

  List<Goal> get goals {
    final list = List<Goal>.of(_goals);
    list.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  void addGoal(String text, {DateTime? dueDate}) {
    _goals.add(Goal(id: newId(), text: text, createdAt: DateTime.now(), dueDate: dueDate));
    _saveList(_kGoals, _goals);
    notifyListeners();
  }

  void updateGoal(Goal g) {
    final i = _goals.indexWhere((x) => x.id == g.id);
    if (i < 0) return;
    _goals[i] = g;
    _saveList(_kGoals, _goals);
    notifyListeners();
  }

  void deleteGoal(String id) {
    _goals.removeWhere((g) => g.id == id);
    _saveList(_kGoals, _goals);
    notifyListeners();
  }

  // ------------------------------------------------------------ ToDo

  List<Todo> get todos => List.unmodifiable(_todos);

  void addTodo(String text) {
    final order = _todos.isEmpty ? 0 : _todos.last.order + 1;
    _todos.add(Todo(id: newId(), text: text, isDone: false, order: order, createdAt: DateTime.now()));
    _saveList(_kTodos, _todos);
    notifyListeners();
  }

  void toggleTodo(String id) {
    final i = _todos.indexWhere((t) => t.id == id);
    if (i < 0) return;
    _todos[i] = _todos[i].copyWith(isDone: !_todos[i].isDone);
    _saveList(_kTodos, _todos);
    notifyListeners();
  }

  void updateTodoText(String id, String text) {
    final i = _todos.indexWhere((t) => t.id == id);
    if (i < 0) return;
    _todos[i] = _todos[i].copyWith(text: text);
    _saveList(_kTodos, _todos);
    notifyListeners();
  }

  void deleteTodo(String id) {
    _todos.removeWhere((t) => t.id == id);
    _saveList(_kTodos, _todos);
    notifyListeners();
  }

  void reorderTodo(int oldIndex, int newIndex) {
    final t = _todos.removeAt(oldIndex);
    _todos.insert(newIndex, t);
    for (var i = 0; i < _todos.length; i++) {
      _todos[i] = _todos[i].copyWith(order: i);
    }
    _saveList(_kTodos, _todos);
    notifyListeners();
  }

  // ------------------------------------------------------------ 設定

  AppSettings get settings => _settings;

  void updateSettings(AppSettings s) {
    _settings = s;
    _prefs.setString(_kSettings, jsonEncode(s.toJson()));
    _track(SyncCollections.settings);
    notifyListeners();
    onScheduleChanged?.call();
  }
}

/// 自動取り込みの結果
class AutoImportResult {
  final int added;
  final int skipped;

  /// 画面に知らせるべきか（新しく追加した、または前回知らせていないスキップがある）
  final bool shouldNotify;
  const AutoImportResult({required this.added, required this.skipped, required this.shouldNotify});
}

/// 取り込みの結果
class ImportResult {
  final int imported;
  final List<SkippedLine> skipped;
  const ImportResult(this.imported, this.skipped);
}

/// ウィジェットツリーから AppStore を参照するための InheritedNotifier
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// 再描画の依存を作らずに取得する（ボタンの処理内など）
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
