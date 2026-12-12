// データモデル（仕様書 4. データ構造）
// 時刻はすべて「0時からの経過分（0〜1440）」で保持する。

import 'package:flutter/painting.dart';

/// 色を "#RRGGBB" 形式の文字列と相互変換する。
String colorToHex(Color c) {
  final v = c.toARGB32() & 0xFFFFFF;
  return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

Color hexToColor(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(0xFF000000 | int.parse(h, radix: 16));
}

/// 予定
class Event {
  final String id;
  final String date; // yyyy-MM-dd
  final String title;
  final String colorHex;
  final int startMinute; // 0..1435, 5の倍数
  final int endMinute; // 5..1440, 5の倍数
  final bool notify;

  const Event({
    required this.id,
    required this.date,
    required this.title,
    required this.colorHex,
    required this.startMinute,
    required this.endMinute,
    this.notify = true,
  });

  int get duration => endMinute - startMinute;
  Color get color => hexToColor(colorHex);

  Event copyWith({
    String? id,
    String? date,
    String? title,
    String? colorHex,
    int? startMinute,
    int? endMinute,
    bool? notify,
  }) => Event(
    id: id ?? this.id,
    date: date ?? this.date,
    title: title ?? this.title,
    colorHex: colorHex ?? this.colorHex,
    startMinute: startMinute ?? this.startMinute,
    endMinute: endMinute ?? this.endMinute,
    notify: notify ?? this.notify,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'title': title,
    'colorHex': colorHex,
    'startMinute': startMinute,
    'endMinute': endMinute,
    'notify': notify,
  };

  factory Event.fromJson(Map<String, dynamic> j) => Event(
    id: j['id'] as String,
    date: j['date'] as String,
    title: j['title'] as String,
    colorHex: j['colorHex'] as String,
    startMinute: j['startMinute'] as int,
    endMinute: j['endMinute'] as int,
    notify: j['notify'] as bool? ?? true,
  );
}

/// 予定名の履歴（最大100件）
class HistoryItem {
  final String title;
  final String colorHex;
  final DateTime lastUsedAt;

  const HistoryItem({required this.title, required this.colorHex, required this.lastUsedAt});

  Color get color => hexToColor(colorHex);

  Map<String, dynamic> toJson() => {'title': title, 'colorHex': colorHex, 'lastUsedAt': lastUsedAt.toIso8601String()};

  factory HistoryItem.fromJson(Map<String, dynamic> j) => HistoryItem(
    title: j['title'] as String,
    colorHex: j['colorHex'] as String,
    lastUsedAt: DateTime.parse(j['lastUsedAt'] as String),
  );
}

/// テンプレート内の1件（日付は持たない）
class TemplateItem {
  final String title;
  final String colorHex;
  final int startMinute;
  final int endMinute;

  const TemplateItem({required this.title, required this.colorHex, required this.startMinute, required this.endMinute});

  Map<String, dynamic> toJson() => {
    'title': title,
    'colorHex': colorHex,
    'startMinute': startMinute,
    'endMinute': endMinute,
  };

  factory TemplateItem.fromJson(Map<String, dynamic> j) => TemplateItem(
    title: j['title'] as String,
    colorHex: j['colorHex'] as String,
    startMinute: j['startMinute'] as int,
    endMinute: j['endMinute'] as int,
  );
}

class Template {
  final String id;
  final String name;
  final List<TemplateItem> items;

  const Template({required this.id, required this.name, required this.items});

  Template copyWith({String? name, List<TemplateItem>? items}) =>
      Template(id: id, name: name ?? this.name, items: items ?? this.items);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'items': items.map((e) => e.toJson()).toList()};

  factory Template.fromJson(Map<String, dynamic> j) => Template(
    id: j['id'] as String,
    name: j['name'] as String,
    items: (j['items'] as List).map((e) => TemplateItem.fromJson(e as Map<String, dynamic>)).toList(),
  );
}

/// 目標
class Goal {
  final String id;
  final String text;
  final DateTime createdAt;
  final DateTime? dueDate;
  final bool done;

  const Goal({required this.id, required this.text, required this.createdAt, this.dueDate, this.done = false});

  Goal copyWith({String? text, DateTime? dueDate, bool? done, bool clearDue = false}) => Goal(
    id: id,
    text: text ?? this.text,
    createdAt: createdAt,
    dueDate: clearDue ? null : (dueDate ?? this.dueDate),
    done: done ?? this.done,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    'dueDate': dueDate?.toIso8601String(),
    'done': done,
  };

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
    id: j['id'] as String,
    text: j['text'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String),
    dueDate: j['dueDate'] == null ? null : DateTime.parse(j['dueDate'] as String),
    done: j['done'] as bool? ?? false,
  );
}

/// ToDo
class Todo {
  final String id;
  final String text;
  final bool isDone;
  final int order;
  final DateTime createdAt;

  const Todo({
    required this.id,
    required this.text,
    required this.isDone,
    required this.order,
    required this.createdAt,
  });

  Todo copyWith({String? text, bool? isDone, int? order}) => Todo(
    id: id,
    text: text ?? this.text,
    isDone: isDone ?? this.isDone,
    order: order ?? this.order,
    createdAt: createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'isDone': isDone,
    'order': order,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Todo.fromJson(Map<String, dynamic> j) => Todo(
    id: j['id'] as String,
    text: j['text'] as String,
    isDone: j['isDone'] as bool? ?? false,
    order: j['order'] as int? ?? 0,
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

/// 設定
class AppSettings {
  /// 'system' / 'ja' / 'en'
  final String language;
  final bool eventNotify;
  final bool quoteNotify;
  final int quoteNotifyMinute; // 0時からの分
  final String defaultColorHex;

  /// 同じサイトの schedule.txt を起動時・復帰時に自動で取り込む
  final bool autoImport;

  const AppSettings({
    this.language = 'system',
    this.eventNotify = true,
    this.quoteNotify = false,
    this.quoteNotifyMinute = 7 * 60,
    this.defaultColorHex = '#4A90E2',
    this.autoImport = true,
  });

  AppSettings copyWith({
    String? language,
    bool? eventNotify,
    bool? quoteNotify,
    int? quoteNotifyMinute,
    String? defaultColorHex,
    bool? autoImport,
  }) => AppSettings(
    language: language ?? this.language,
    eventNotify: eventNotify ?? this.eventNotify,
    quoteNotify: quoteNotify ?? this.quoteNotify,
    quoteNotifyMinute: quoteNotifyMinute ?? this.quoteNotifyMinute,
    defaultColorHex: defaultColorHex ?? this.defaultColorHex,
    autoImport: autoImport ?? this.autoImport,
  );

  Map<String, dynamic> toJson() => {
    'language': language,
    'eventNotify': eventNotify,
    'quoteNotify': quoteNotify,
    'quoteNotifyMinute': quoteNotifyMinute,
    'defaultColorHex': defaultColorHex,
    'autoImport': autoImport,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    language: j['language'] as String? ?? 'system',
    eventNotify: j['eventNotify'] as bool? ?? true,
    quoteNotify: j['quoteNotify'] as bool? ?? false,
    quoteNotifyMinute: j['quoteNotifyMinute'] as int? ?? 7 * 60,
    defaultColorHex: j['defaultColorHex'] as String? ?? '#4A90E2',
    autoImport: j['autoImport'] as bool? ?? true,
  );
}
