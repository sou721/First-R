// 画面の文字列（仕様書 5-7）。言語を足すときは _strings にマップを追加する。

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

const supportedLanguageCodes = ['ja', 'en'];

const Map<String, Map<String, String>> _strings = {
  'ja': {
    'appName': 'まるっと一日',
    'tabHome': 'ホーム',
    'tabTotals': '合計',
    'tabTrends': '推移',
    'tabNotes': 'ノート',
    'tabSettings': '設定',
    'today': '今日',
    'prevDay': '前日',
    'nextDay': '翌日',
    'add': '追加',
    'save': '保存',
    'cancel': 'キャンセル',
    'delete': '削除',
    'close': '閉じる',
    'ok': 'OK',
    'edit': '編集',
    'rename': '名前を変更',
    'newEvent': '新しい予定',
    'editEvent': '予定を編集',
    'title': '予定名',
    'titleHint': '例：勉強、睡眠、仕事',
    'color': '色',
    'start': '開始',
    'end': '終了',
    'notify': '開始時に通知',
    'history': '履歴',
    'historyEmpty': '予定を登録すると、ここに予定名の履歴が並びます。長押しして円グラフへドラッグすると追加できます。',
    'titleRequired': '予定名を入力してください',
    'overlap': '「{title}」（{range}）と重なっているため保存できません',
    'noRoom': 'この時刻には空きがありません',
    'overnightNote': '終了が開始より前なので、翌日にまたがる予定として2件に分けて保存します',
    'deleteEventQ': '「{title}」を削除しますか？',
    'deleted': '削除しました',
    'undo': '元に戻す',
    'total': '合計',
    'scheduled': '予定あり',
    'free': '空き',
    'now': '現在',
    'copyPrevDay': '前日の予定をコピー',
    'copiedN': '{n}件の予定をコピーしました',
    'nothingToCopy': 'コピーできる予定がありません',
    'clearDay': 'この日の予定をすべて削除',
    'clearDayQ': 'この日の予定をすべて削除しますか？',
    'calendar': 'カレンダー',
    'list': '一覧',
    'listEmpty': 'この日の予定はまだありません',
    'templates': 'テンプレート',
    'applyTemplate': 'テンプレートを適用',
    'applyTemplateQ': '「{name}」を適用します。この日の予定はどうしますか？',
    'replace': '置き換える',
    'merge': '空き時間に追加',
    'appliedN': '{n}件の予定を追加しました',
    'saveAsTemplate': 'この日をテンプレートとして保存',
    'templateName': 'テンプレート名',
    'templateNameHint': '例：平日、休日、試験前',
    'templateSaved': 'テンプレートを保存しました',
    'templatesEmpty': 'テンプレートはまだありません。ホームの「…」メニューから、表示中の日をテンプレートとして保存できます。',
    'itemsN': '{n}件',
    'days1': '1日',
    'days7': '7日間',
    'days30': '30日間',
    'totalsEmpty': 'この期間の予定はありません',
    'periodTotal': '期間の合計',
    'dailyAvg': '1日平均',
    'filterAll': 'すべての予定',
    'trendsEmpty': 'この月の予定はありません',
    'yearReview': '1年の振り返り',
    'ranking': 'ランキング',
    'monthly': '月ごとの推移',
    'yearEmpty': 'この年の予定はありません',
    'diary': '日記',
    'goals': '目標',
    'todo': 'ToDo',
    'diaryHint': '今日のこと、明日の予定のメモ、自分へのメッセージなど',
    'pastDiary': 'これまでの日記',
    'goalHint': '新しい目標',
    'dueDate': '期限',
    'noDue': '期限なし',
    'goalsEmpty': '目標を登録しましょう',
    'todoHint': '新しいToDo',
    'todoEmpty': 'ToDoはありません',
    'settings': '設定',
    'notifications': '通知',
    'eventNotify': '予定の開始時に通知',
    'quoteNotify': '名言を毎日届ける',
    'quoteTime': '名言の通知時刻',
    'notifyUnsupported': 'この環境では通知を利用できません（iOS / Android / macOS アプリで利用できます）',
    'defaultColor': '新しい予定の色',
    'clearHistory': '予定名の履歴を消去',
    'clearHistoryQ': '予定名の履歴をすべて消去しますか？',
    'language': '言語',
    'langSystem': '端末の設定に合わせる',
    'help': 'ヘルプ',
    'contact': 'お問い合わせ',
    'contactBody': 'ご意見・不具合のご報告は下記までお送りください。',
    'copied': 'コピーしました',
    'version': 'バージョン',
    'selectColor': '色を選択',
    'pickDate': '日付を選択',
    'hours': '{h}時間',
    'hoursMinutes': '{h}時間{m}分',
    'minutes': '{m}分',
    'dataSection': 'データ',
    'autoImport': '自動取り込み',
    'autoImportDesc': '起動時とアプリに戻ったときに、サイトの schedule.txt から予定を取り込みます',
    'autoImportUnsupported': 'Web版（Safariで開いたもの・ホーム画面に追加したもの）で使えます',
    'autoImportResult': '{added}件追加、{skipped}件スキップ',
    'sync': '同期',
    'syncDesc': 'GitHub の非公開リポジトリ（data.json）を使って、スマホとPCで同じ予定・日記・設定を使えます',
    'syncRepo': 'リポジトリ（持ち主/名前）',
    'syncToken': '個人用アクセストークン',
    'syncTokenHint': 'github_pat_ で始まるトークン',
    'syncTokenSet': '設定済み（変更するときだけ入力）',
    'syncTokenNote': 'トークンはこの端末の中だけに保存します。fine-grained トークンで、対象をこのリポジトリだけ、権限を Contents の読み書きだけにしてください。',
    'syncSave': '保存',
    'syncSaved': '同期の設定を保存しました',
    'syncNow': '今すぐ同期',
    'syncDone': '同期しました',
    'syncClearToken': 'トークンを削除',
    'syncClearTokenQ': 'この端末からトークンを削除しますか？（予定などのデータは消えません）',
    'syncLast': '最後に同期：{time}',
    'syncNever': 'まだ同期していません',
    'syncing': '同期中…',
    'syncErr_notConfigured': 'リポジトリとトークンを入力してください',
    'syncErr_badRepoName': 'リポジトリ名は「持ち主/名前」の形で入力してください',
    'syncErr_network': '接続できませんでした。電波のよい所でもう一度お試しください',
    'syncErr_badToken': 'トークンが正しくないか、期限が切れています',
    'syncErr_forbidden': 'トークンにこのリポジトリの書き込み権限がないか、回数制限に達しました',
    'syncErr_repoNotFound': 'リポジトリが見つかりません（名前とトークンの対象を確認してください）',
    'syncErr_badData': 'リポジトリの data.json を読み取れませんでした（書き換えていません）',
    'syncErr_conflict': 'ほかの端末と同時に同期したため完了できませんでした。もう一度お試しください',
    'syncErr_server': 'GitHub でエラーが起きました。しばらくしてからお試しください',
    'importEvents': '予定を取り込む',
    'exportEvents': '予定を書き出す',
    'importHelp': '1行に1件ずつ「日付 開始-終了 予定名」の形で貼り付けてください。時刻は5分単位です。終了が開始より前（例 23:00-07:00）なら翌日までの予定になります。色は、履歴に同じ予定名があればその色、なければ自動で選びます。',
    'importHint': '2026-12-14 07:00-07:30 朝ごはん\n2026-12-14 09:00-12:00 仕事\n2026-12-14 23:00-07:00 睡眠',
    'paste': '貼り付け',
    'doImport': '取り込む',
    'importedN': '{n}件を取り込みました',
    'skippedN': '{n}行は取り込みませんでした',
    'nothingToImport': '取り込める行がありません',
    'lineN': '{n}行目',
    'reasonFormat': '「日付 開始-終了 予定名」の形になっていません',
    'reasonInvalidDate': '存在しない日付です',
    'reasonInvalidTime': '存在しない時刻です',
    'reasonNotStep': '時刻が5分単位ではありません',
    'reasonZeroLength': '開始と終了が同じです',
    'reasonOverlap': '「{title}」（{date} {range}）と重なっています',
    'reasonOverlapPlain': '既存の予定と重なっています',
    'keepSkipped': '取り込まなかった行だけ残す',
    'from': '開始日',
    'to': '終了日',
    'copy': 'コピー',
    'exportEmpty': 'この期間の予定はありません',
    'helpBody': '''■ 予定を追加する
・円グラフの空いている所をタップすると、その時刻から予定を作れます。
・右下の「+」ボタンからも追加できます。
・下の履歴バーの予定名を長押しして円グラフへドラッグすると、離した時刻から1時間の予定を作ります。
・履歴の予定名をタップすると、その名前で新しい予定を作れます。

■ 予定を編集・移動・削除する
・予定をタップすると編集できます。時間は5分単位です。
・予定を長押しすると移動モードになり、指を動かすと時刻がずれます。
・移動モードのまま円グラフの外で指を離すと削除できます。
・終了を開始より前にすると（例：23:00〜7:00）、翌日にまたがる予定として2件に分けて保存します。

■ 振り返る
・「合計」タブで、1日／7日間／30日間の予定ごとの合計時間を確認できます。
・「推移」タブで、1か月の推移を棒グラフで確認できます。予定名で絞り込めます。
・「推移」タブ右上から、1年の振り返りを開けます。

■ その他
・ノートタブで日記・目標・ToDoを管理できます。
・よく使う1日の流れはテンプレートとして保存し、別の日に適用できます。
・前日と同じ予定は、ホームの「…」メニューの「前日の予定をコピー」で追加できます。

■ テキストで取り込む・書き出す
・設定タブの「予定を取り込む」に、1行1件で貼り付けます。例：2026-12-14 07:00-07:30 朝ごはん
・既存の予定と重なる行は取り込まず、結果に行番号と理由を表示します。
・「予定を書き出す」では、選んだ期間の予定を同じ形式で表示し、コピーできます。

■ 予定ファイルの自動取り込み（Web版）
・アプリを開いたときと、アプリに戻ってきたときに、サイトの schedule.txt を読み込みます。
・一度取り込んだ行は記録し、二度と取り込みません（アプリで消した予定は戻りません）。
・既存の予定と重なる行は取り込まず、予定が空いたら次回取り込みます。
・設定タブの「自動取り込み」でオン・オフできます。

■ GitHub で同期する
・設定タブの「同期」に、非公開リポジトリの名前と個人用アクセストークンを入れて保存します。
・起動時、アプリに戻ってきたとき、変更してから数秒後に自動で同期します。
・2台で同じ予定を変えたときは、あとから変えたほうが残ります。消した予定はほかの端末でも消えます。
・電波がないときもいつもどおり使えます。次につながったときに同期します。''',
  },
  'en': {
    'appName': 'Day Circle',
    'tabHome': 'Home',
    'tabTotals': 'Totals',
    'tabTrends': 'Trends',
    'tabNotes': 'Notes',
    'tabSettings': 'Settings',
    'today': 'Today',
    'prevDay': 'Previous day',
    'nextDay': 'Next day',
    'add': 'Add',
    'save': 'Save',
    'cancel': 'Cancel',
    'delete': 'Delete',
    'close': 'Close',
    'ok': 'OK',
    'edit': 'Edit',
    'rename': 'Rename',
    'newEvent': 'New event',
    'editEvent': 'Edit event',
    'title': 'Title',
    'titleHint': 'e.g. Study, Sleep, Work',
    'color': 'Color',
    'start': 'Start',
    'end': 'End',
    'notify': 'Notify at start',
    'history': 'History',
    'historyEmpty': 'Titles you use appear here. Long-press one and drag it onto the chart to add it.',
    'titleRequired': 'Please enter a title',
    'overlap': 'Overlaps with "{title}" ({range}), so it cannot be saved',
    'noRoom': 'There is no free time at this point',
    'overnightNote': 'The end is before the start, so this will be saved as two events spanning midnight',
    'deleteEventQ': 'Delete "{title}"?',
    'deleted': 'Deleted',
    'undo': 'Undo',
    'total': 'Total',
    'scheduled': 'Planned',
    'free': 'Free',
    'now': 'Now',
    'copyPrevDay': "Copy previous day's events",
    'copiedN': 'Copied {n} events',
    'nothingToCopy': 'Nothing to copy',
    'clearDay': 'Delete all events on this day',
    'clearDayQ': 'Delete all events on this day?',
    'calendar': 'Calendar',
    'list': 'List',
    'listEmpty': 'No events on this day yet',
    'templates': 'Templates',
    'applyTemplate': 'Apply template',
    'applyTemplateQ': 'Apply "{name}". What should happen to this day\'s events?',
    'replace': 'Replace',
    'merge': 'Fill free time',
    'appliedN': 'Added {n} events',
    'saveAsTemplate': 'Save this day as a template',
    'templateName': 'Template name',
    'templateNameHint': 'e.g. Weekday, Holiday, Exam week',
    'templateSaved': 'Template saved',
    'templatesEmpty': 'No templates yet. Use the "…" menu on Home to save the current day as a template.',
    'itemsN': '{n} items',
    'days1': '1 day',
    'days7': '7 days',
    'days30': '30 days',
    'totalsEmpty': 'No events in this period',
    'periodTotal': 'Period total',
    'dailyAvg': 'Daily average',
    'filterAll': 'All events',
    'trendsEmpty': 'No events this month',
    'yearReview': 'Year in review',
    'ranking': 'Ranking',
    'monthly': 'By month',
    'yearEmpty': 'No events this year',
    'diary': 'Diary',
    'goals': 'Goals',
    'todo': 'To-do',
    'diaryHint': "Today's notes, plans for tomorrow, a message to yourself…",
    'pastDiary': 'Past entries',
    'goalHint': 'New goal',
    'dueDate': 'Due',
    'noDue': 'No due date',
    'goalsEmpty': 'Add your first goal',
    'todoHint': 'New to-do',
    'todoEmpty': 'Nothing to do',
    'settings': 'Settings',
    'notifications': 'Notifications',
    'eventNotify': 'Notify when events start',
    'quoteNotify': 'Daily quote',
    'quoteTime': 'Quote time',
    'notifyUnsupported': 'Notifications are not available here (they work in the iOS / Android / macOS apps)',
    'defaultColor': 'Default color for new events',
    'clearHistory': 'Clear title history',
    'clearHistoryQ': 'Clear all title history?',
    'language': 'Language',
    'langSystem': 'Device setting',
    'help': 'Help',
    'contact': 'Contact',
    'contactBody': 'Send feedback and bug reports to:',
    'copied': 'Copied',
    'version': 'Version',
    'selectColor': 'Select color',
    'pickDate': 'Pick a date',
    'hours': '{h}h',
    'hoursMinutes': '{h}h {m}m',
    'minutes': '{m}m',
    'dataSection': 'Data',
    'autoImport': 'Auto import',
    'autoImportDesc': 'Imports events from the site\'s schedule.txt at launch and when you return to the app',
    'autoImportUnsupported': 'Available in the web version (opened in a browser or added to the home screen)',
    'autoImportResult': '{added} added, {skipped} skipped',
    'sync': 'Sync',
    'syncDesc': 'Use the same events, diary and settings on your phone and computer through a private GitHub repository (data.json)',
    'syncRepo': 'Repository (owner/name)',
    'syncToken': 'Personal access token',
    'syncTokenHint': 'A token starting with github_pat_',
    'syncTokenSet': 'Saved (enter only to change it)',
    'syncTokenNote': 'The token is stored only on this device. Use a fine-grained token limited to this repository with Contents read and write only.',
    'syncSave': 'Save',
    'syncSaved': 'Sync settings saved',
    'syncNow': 'Sync now',
    'syncDone': 'Synced',
    'syncClearToken': 'Remove token',
    'syncClearTokenQ': 'Remove the token from this device? (Your events and other data stay.)',
    'syncLast': 'Last synced: {time}',
    'syncNever': 'Not synced yet',
    'syncing': 'Syncing…',
    'syncErr_notConfigured': 'Enter the repository and token',
    'syncErr_badRepoName': 'Enter the repository as "owner/name"',
    'syncErr_network': 'Could not connect. Try again with a better connection',
    'syncErr_badToken': 'The token is wrong or has expired',
    'syncErr_forbidden': 'The token cannot write to this repository, or the rate limit was reached',
    'syncErr_repoNotFound': 'Repository not found (check the name and the token\'s repository access)',
    'syncErr_badData': 'Could not read data.json in the repository (it was not changed)',
    'syncErr_conflict': 'Another device was syncing at the same time. Please try again',
    'syncErr_server': 'GitHub returned an error. Please try again later',
    'importEvents': 'Import events',
    'exportEvents': 'Export events',
    'importHelp': 'Paste one event per line as "date start-end title". Times use 5-minute steps. If the end is before the start (e.g. 23:00-07:00), the event runs into the next day. A title already in your history keeps its color; new titles get one automatically.',
    'importHint': '2026-12-14 07:00-07:30 Breakfast\n2026-12-14 09:00-12:00 Work\n2026-12-14 23:00-07:00 Sleep',
    'paste': 'Paste',
    'doImport': 'Import',
    'importedN': 'Imported {n} events',
    'skippedN': '{n} lines were not imported',
    'nothingToImport': 'Nothing to import',
    'lineN': 'Line {n}',
    'reasonFormat': 'Not in the "date start-end title" format',
    'reasonInvalidDate': 'That date does not exist',
    'reasonInvalidTime': 'That time does not exist',
    'reasonNotStep': 'Times must be in 5-minute steps',
    'reasonZeroLength': 'Start and end are the same',
    'reasonOverlap': 'Overlaps with "{title}" ({date} {range})',
    'reasonOverlapPlain': 'Overlaps with an existing event',
    'keepSkipped': 'Keep only the lines not imported',
    'from': 'From',
    'to': 'To',
    'copy': 'Copy',
    'exportEmpty': 'No events in this period',
    'helpBody': '''■ Adding events
• Tap a free part of the chart to create an event starting at that time.
• You can also use the "+" button.
• Long-press a title in the history bar and drag it onto the chart to create a one-hour event where you release it.
• Tap a history title to create a new event with that title.

■ Editing, moving and deleting
• Tap an event to edit it. Times use 5-minute steps.
• Long-press an event to move it, then drag around the circle.
• While moving, release outside the circle to delete it.
• If the end is before the start (e.g. 23:00–7:00), it is saved as two events spanning midnight.

■ Looking back
• The Totals tab shows time per title for 1, 7 or 30 days.
• The Trends tab shows a monthly bar chart, which you can filter by title.
• Open the Year in review from the top right of Trends.

■ More
• Keep a diary, goals and to-dos in the Notes tab.
• Save a typical day as a template and apply it to other days.
• Use "Copy previous day's events" in the Home "…" menu to repeat yesterday.

■ Importing and exporting text
• In Settings, "Import events" takes one event per line, e.g. 2026-12-14 07:00-07:30 Breakfast
• Lines that overlap existing events are not imported; the result lists them with line numbers and reasons.
• "Export events" shows the chosen period in the same format, ready to copy.

■ Auto import from the schedule file (web version)
• At launch and whenever you return to the app, the site's schedule.txt is read.
• Lines already imported are remembered and never imported again, so events you delete stay deleted.
• Lines that overlap existing events are skipped and tried again next time.
• Turn it on or off with "Auto import" in Settings.

■ Syncing with GitHub
• In Settings, enter a private repository name and a personal access token under "Sync", then save.
• Syncs at launch, when you return to the app, and a few seconds after each change.
• If both devices change the same event, the later change wins. Deleted events are deleted on the other device too.
• Works offline as usual; changes sync the next time you are connected.''',
  },
};

/// テスト用：言語ごとのキー一覧
Map<String, Set<String>> get l10nKeysByLanguage => _strings.map((k, v) => MapEntry(k, v.keys.toSet()));

class L10n {
  L10n(this.languageCode);
  final String languageCode;

  String t(String key, [Map<String, Object> args = const {}]) {
    var s = _strings[languageCode]?[key] ?? _strings['en']![key] ?? key;
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  String duration(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return t('minutes', {'m': m});
    if (m == 0) return t('hours', {'h': h});
    return t('hoursMinutes', {'h': h, 'm': m});
  }

  /// 例：2026年12月11日(金) / Fri, Dec 11, 2026
  String fullDate(DateTime d) =>
      languageCode == 'ja' ? DateFormat('y年M月d日(E)', 'ja').format(d) : DateFormat.yMMMEd(languageCode).format(d);

  String monthTitle(DateTime d) =>
      languageCode == 'ja' ? DateFormat('y年M月', 'ja').format(d) : DateFormat.yMMMM(languageCode).format(d);

  String shortDate(DateTime d) => DateFormat.MMMd(languageCode).format(d);

  String weekdayShort(DateTime d) => DateFormat.E(languageCode).format(d);
}

class L10nScope extends InheritedWidget {
  const L10nScope({super.key, required this.l10n, required super.child});
  final L10n l10n;

  static L10n of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<L10nScope>()?.l10n ?? L10n('en');

  @override
  bool updateShouldNotify(L10nScope old) => old.l10n.languageCode != l10n.languageCode;
}

extension L10nX on BuildContext {
  L10n get l10n => L10nScope.of(this);
  String tr(String key, [Map<String, Object> args = const {}]) => l10n.t(key, args);
}
