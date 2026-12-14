// AppStore の同期まわり（store.dart の一部）
//  - 保存のたびに中身の変化を調べ、変わった項目に更新時刻、消えた項目に削除済みの印を付ける
//  - 同期データ（SyncData）への書き出しと、同期結果の当てはめ

part of 'store.dart';

extension AppStoreSync on AppStore {
  /// 今の中身を「ID → JSON にできる値」で返す
  Map<String, Object> _currentRecords(String coll) {
    switch (coll) {
      case SyncCollections.events:
        return {for (final e in allEvents) e.id: e.toJson()};
      case SyncCollections.diary:
        return Map<String, Object>.of(_diary);
      case SyncCollections.goals:
        return {for (final g in _goals) g.id: g.toJson()};
      case SyncCollections.todos:
        return {for (final t in _todos) t.id: t.toJson()};
      case SyncCollections.templates:
        return {for (final t in _templates) t.id: t.toJson()};
      case SyncCollections.history:
        return {for (final h in _history) h.title: h.toJson()};
      case SyncCollections.settings:
        return {
          for (final e in _settings.toJson().entries)
            if (e.value != null) e.key: e.value as Object,
        };
      case SyncCollections.autoImported:
        return {for (final k in _autoImported) k: true};
    }
    return const {};
  }

  void _loadSyncMeta() {
    Map<String, Map<String, int>> read(String key) {
      final raw = _prefs.getString(key);
      if (raw == null) return {};
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return {for (final c in j.entries) c.key: (c.value as Map<String, dynamic>).cast<String, int>()};
    }

    _syncMeta.addAll(read(AppStore._kSyncMeta));
    _syncTombs.addAll(read(AppStore._kSyncTombs));
    for (final c in SyncCollections.all) {
      _syncSeen[c] = {for (final e in _currentRecords(c).entries) e.key: canonicalJson(e.value)};
    }
  }

  void _saveSyncMeta() {
    _prefs.setString(AppStore._kSyncMeta, jsonEncode(_syncMeta));
    _prefs.setString(AppStore._kSyncTombs, jsonEncode(_syncTombs));
  }

  /// 保存のたびに呼ぶ：前回からの変化に更新時刻・削除済みの印を付ける
  void _track(String coll) {
    final cur = {for (final e in _currentRecords(coll).entries) e.key: canonicalJson(e.value)};
    final prev = _syncSeen[coll] ?? const {};
    _syncSeen[coll] = cur;
    if (_applyingSync) return;

    final now = clock().millisecondsSinceEpoch;
    final meta = _syncMeta[coll] ??= {};
    final tombs = _syncTombs[coll] ??= {};
    var changed = false;
    for (final e in cur.entries) {
      if (prev[e.key] != e.value) {
        // 時計が戻っていても、前の時刻より新しくなるようにする
        final before = meta[e.key] ?? tombs[e.key] ?? 0;
        meta[e.key] = now > before ? now : before + 1;
        tombs.remove(e.key);
        changed = true;
      }
    }
    for (final id in prev.keys) {
      if (!cur.containsKey(id)) {
        final before = meta[id] ?? 0;
        tombs[id] = now > before ? now : before + 1;
        meta.remove(id);
        changed = true;
      }
    }
    if (changed) {
      _saveSyncMeta();
      onDataChanged?.call();
    }
  }

  /// 同期するデータ（今の中身＋更新時刻＋削除済みの印）
  SyncData syncSnapshot() {
    final out = <String, Map<String, SyncRecord>>{};
    for (final c in SyncCollections.all) {
      final meta = _syncMeta[c] ?? const {};
      final m = <String, SyncRecord>{
        for (final e in (_syncTombs[c] ?? const <String, int>{}).entries) e.key: SyncRecord.deleted(e.value),
      };
      for (final e in _currentRecords(c).entries) {
        m[e.key] = SyncRecord.alive(meta[e.key] ?? 0, e.value);
      }
      out[c] = m;
    }
    return out;
  }

  /// 同期の結果を端末のデータにする。読めないレコードは飛ばす（端末のデータは壊さない）。
  void applySyncData(SyncData data) {
    T? tryParse<T>(Object? d, T Function(Map<String, dynamic>) f) {
      try {
        return d is Map ? f(Map<String, dynamic>.from(d)) : null;
      } catch (_) {
        return null;
      }
    }

    Iterable<MapEntry<String, Object?>> alive(String c) => (data[c] ?? const <String, SyncRecord>{}).entries
        .where((e) => !e.value.deleted)
        .map((e) => MapEntry(e.key, e.value.d));

    final events = <String, List<Event>>{};
    for (final e in alive(SyncCollections.events)) {
      final ev = tryParse(e.value, Event.fromJson);
      if (ev != null) (events[ev.date] ??= []).add(ev);
    }
    final diary = <String, String>{
      for (final e in alive(SyncCollections.diary))
        if (e.value is String) e.key: e.value as String,
    };
    final goals = [for (final e in alive(SyncCollections.goals)) ?tryParse(e.value, Goal.fromJson)];
    final todos = [for (final e in alive(SyncCollections.todos)) ?tryParse(e.value, Todo.fromJson)]
      ..sort((a, b) {
        final c = a.order.compareTo(b.order);
        return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
      });
    final templates = [for (final e in alive(SyncCollections.templates)) ?tryParse(e.value, Template.fromJson)];
    final history = [for (final e in alive(SyncCollections.history)) ?tryParse(e.value, HistoryItem.fromJson)];
    final settingsJson = <String, dynamic>{...const AppSettings().toJson()};
    for (final e in alive(SyncCollections.settings)) {
      settingsJson[e.key] = e.value;
    }
    final settings = tryParse(settingsJson, AppSettings.fromJson) ?? _settings;
    final autoImported = {for (final e in alive(SyncCollections.autoImported)) e.key};

    _applyingSync = true;
    try {
      _events
        ..clear()
        ..addAll(events);
      _saveEvents();
      _diary
        ..clear()
        ..addAll(diary);
      _prefs.setString(AppStore._kDiary, jsonEncode(_diary));
      _track(SyncCollections.diary);
      _goals
        ..clear()
        ..addAll(goals);
      _saveList(AppStore._kGoals, _goals);
      _todos
        ..clear()
        ..addAll(todos);
      _saveList(AppStore._kTodos, _todos);
      _templates
        ..clear()
        ..addAll(templates);
      _saveList(AppStore._kTemplates, _templates);
      _history
        ..clear()
        ..addAll(history);
      _saveList(AppStore._kHistory, _history);
      _settings = settings;
      _prefs.setString(AppStore._kSettings, jsonEncode(settings.toJson()));
      _track(SyncCollections.settings);
      _autoImported
        ..clear()
        ..addAll(autoImported);
      _prefs.setStringList(AppStore._kAutoImported, _autoImported.toList());
      _track(SyncCollections.autoImported);

      // 更新時刻と削除済みの印も同期の結果にそろえる
      _syncMeta.clear();
      _syncTombs.clear();
      for (final c in data.entries) {
        for (final r in c.value.entries) {
          if (r.value.deleted) {
            (_syncTombs[c.key] ??= {})[r.key] = r.value.u;
          } else {
            (_syncMeta[c.key] ??= {})[r.key] = r.value.u;
          }
        }
      }
      _saveSyncMeta();
    } finally {
      _applyingSync = false;
    }
    _notifyAfterSync();
  }
}
