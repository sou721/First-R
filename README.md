# まるっと一日 / Day Circle

1日24時間を円グラフ（時計の文字盤）で表し、予定を色分けした扇形で管理するスケジュールアプリです。
「一日予定表クローン 開発仕様書」をもとに、**Flutter**（iOS / iPadOS / Android / macOS / Web）で実装しています。

> 仕様書の注意書きにならい、アプリ名・配色・名言の文章などは本アプリ独自のものを使っています。

## 実装した機能（仕様書との対応）

| 仕様書 | 内容 | 実装 |
| --- | --- | --- |
| 2-1 円グラフでの予定管理 | 24時間の円グラフ、0時が真上・時計回り、空き時間は薄いグレー、0・3・6…21時の目盛り、大きい扇形だけ予定名を表示 | `lib/widgets/clock_chart.dart` |
| | 空き時間をタップ → その時刻から新規作成（5分単位に丸め）／予定をタップ → 編集 | 同上 |
| | 「+」ボタンから追加（今日なら現在時刻以降の最初の空き時間を初期値に） | `lib/screens/home_screen.dart` |
| | 予定名は自由入力、色は 120 色から選択、時刻は 5 分単位 | `lib/screens/event_editor.dart`, `lib/palette.dart` |
| | 予定名の履歴（最大100件、古いものから削除）、履歴バーから円グラフへドラッグ＆ドロップで1時間の予定を作成 | `lib/store.dart`, `home_screen.dart` |
| | 長押しで移動モード、円の外で離すと確認のうえ削除（「元に戻す」付き） | `clock_chart.dart` |
| | 前日の予定をコピー | ホームの「…」メニュー |
| 2-2 合計 | 1日／7日間／30日間で予定名ごとの合計時間・割合・1日平均 | `lib/screens/totals_screen.dart` |
| 2-3 推移 | 1か月の積み上げ棒グラフ、予定名で絞り込み、日をタップするとその日の内訳 | `lib/screens/trends_screen.dart` |
| | 1年の振り返り（年間ランキング・月ごとの推移） | `lib/screens/year_review_screen.dart` |
| 2-4 一覧表示 | その日の予定を時刻順に（スワイプで削除） | `lib/screens/day_list_screen.dart` |
| 2-5〜2-8 日記・目標・ToDo | ノートタブで切り替え。ToDo は完了チェック・並べ替え・削除、目標は期限付き | `lib/screens/notes_screen.dart` |
| 2-7 テンプレート | 表示中の日をテンプレート保存、別の日に「置き換え」または「空き時間に追加」で適用 | `lib/screens/templates_screen.dart` |
| 2-9 通知 | 予定の開始時に通知（保存・変更・削除のたびに再登録、直近から最大64件）、名言通知（時刻設定可・日替わり） | `lib/notifications.dart`, `lib/quotes.dart` |
| 2-11 カレンダー | 月表示で各日に小さな円グラフ、タップでその日へ | `lib/screens/calendar_screen.dart` |
| | ヘルプ、お問い合わせ | `lib/screens/settings_screen.dart` |
| 追加機能 | テキストからの一括取り込み（設定 →「予定を取り込む」）。1行1件「2026-12-14 07:00-07:30 朝ごはん」。色は履歴の同名の色、なければパレットから自動。重なる行・読めない行は取り込まず、行番号と理由を表示 | `lib/schedule_text.dart`, `lib/screens/import_export_screen.dart` |
| | 指定した期間の予定を同じ形式で書き出してコピー（設定 →「予定を書き出す」） | 同上 |
| | 予定ファイルの自動取り込み（Web版）。起動時とアプリに戻ったときに `docs/schedule.txt` を読み込む（URL に時刻を付け no-store で取得、service worker は登録しない）。一度取り込んだ行は記録して二度と取り込まない。設定 →「自動取り込み」でオン・オフ（初期値オン） | `lib/auto_import.dart`, `lib/store.dart` |
| | GitHub の非公開リポジトリ（`data.json`）を使った同期。予定・日記・目標・ToDo・テンプレート・履歴・設定・「取り込み済み」の記録を、スマホとPCで共有。起動時・アプリに戻ったとき・変更の数秒後に同期。項目ごとに ID と更新時刻を持ち、新しいほうを残す。消した項目は「削除済み」の印で、ほかの端末でも消える | `lib/sync/`, `lib/store_sync.dart`, `lib/screens/sync_section.dart` |
| 3 画面構成 | 下部5タブ（ホーム・合計・推移・ノート・設定）。iPad 横画面など広い画面では左レール＋円グラフの右に一覧 | `lib/main.dart` |
| 4 データ構造 | Event / HistoryItem / Template / DiaryEntry / Goal / Todo / Settings。時刻は0時からの分（0〜1440） | `lib/models.dart` |
| | 日付をまたぐ予定（例 23:00〜7:00）は「当日23:00〜24:00」「翌日0:00〜7:00」の2件に分けて保存 | `lib/logic.dart` |
| 5-3 重なりチェック | 重なる場合は保存しない方針（相手の予定名と時間を表示） | `lib/logic.dart`, `lib/store.dart` |
| 5-7 多言語化 | 日本語・英語（端末の設定に合わせる／手動切り替え）。日付表記は言語に合わせる | `lib/l10n.dart` |

データは端末内（SharedPreferences）に JSON で保存します。同期を設定すると、GitHub の非公開リポジトリにも保存します（下の「スマホとPCで同期する」）。

## まだ実装していないもの

- **アプリ版（iOS / Android）のネイティブのウィジェット**（仕様書 2-10 / 5-6）：WidgetKit（Swift）と AppWidget の実装が必要です。iPhone では代わりに Scriptable のウィジェットを使えます（下の「ウィジェット」）。
- **日本語・英語以外の8言語**（中国語簡体・繁体、フランス語、ドイツ語、韓国語、ポルトガル語、ロシア語、スペイン語）：`lib/l10n.dart` の `_strings` に言語を追加し、`supportedLanguageCodes` に加えれば対応できます。
- Apple Vision 向けの調整、アプリアイコン（Flutter の初期アイコンのまま）。
- お問い合わせ先は仮のアドレス（`lib/screens/settings_screen.dart` の `kSupportEmail`）です。公開前に差し替えてください。

## iPhone の Safari で開いてホーム画面に追加する

Web 版を `docs/` に書き出してあります。GitHub Pages で公開すると、Safari から URL で開けます。

1. GitHub のリポジトリで **Settings → Pages** を開く
2. **Build and deployment** の Source を「Deploy from a branch」にし、Branch で `claude/wonderful-allen-dod5eu`、フォルダで `/docs` を選んで Save
3. 1〜2分後に `https://sou721.github.io/First-R/` を iPhone の Safari で開く
4. 共有ボタン →「ホーム画面に追加」

- GitHub Pages は1つのリポジトリにつき1サイトです。別のブランチ（ケッペン気候区分クイズなど）を公開している場合、そのサイトはこのアプリに置き換わります。
- 予定などのデータは、その端末のブラウザ内に保存されます。Safari で開いたときとホーム画面から開いたときでは保存場所が別になるため、ホーム画面に追加してからはホーム画面のアイコンから使ってください。
- Web 版では通知は届きません（iOS / Android アプリ版で利用できます）。
- アプリを直したら `tool/build_pages.sh` を実行して `docs/` を作り直し、コミットしてください。`docs/` に直接置いた `.txt`（`schedule.txt`、`morning.txt` など）は消えずに残ります。
- 予定を自動で入れたいときは、GitHub 上で `docs/schedule.txt` を編集して1行1件で書き足します（例 `2026-12-14 07:00-07:30 朝ごはん`）。アプリを開いたとき・戻ったときに取り込まれます。`tool/build_pages.sh` を実行しても、このファイルの中身は消えません。

## 開発環境・実行方法

Flutter 3.50 系（Dart 3.14）で開発・確認しています。

```bash
flutter pub get
flutter run              # 接続中の端末・シミュレーターで起動
flutter run -d chrome    # ブラウザで起動
flutter test             # テスト（ロジック・保存処理・画面操作）
```

- iOS：`ios/Runner.xcworkspace` を Xcode で開き、署名チームを設定してから実行してください。通知の許可は設定タブで通知をオンにしたときに求めます。
- Android：通知の予約のため、core library desugaring と通知用レシーバーを設定済みです。

## スマホとPCで同期する（GitHub の非公開リポジトリ）

1. GitHub で**非公開**のリポジトリ `dayc-data` を作る（中身は空でよい。`data.json` はアプリが作ります）
2. GitHub の **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**
   - Repository access：**Only select repositories** で `dayc-data` だけを選ぶ
   - Permissions：**Contents** を **Read and write**（ほかは付けない）
   - 有効期限は短めにして、切れたら作り直すのがおすすめです
3. アプリの 設定 →「データ」→「同期」に、リポジトリ（`sou721/dayc-data`）とトークンを入れて「保存」
4. もう1台でも同じリポジトリとトークン（または別に作ったトークン）を入れて「保存」

- 同期するタイミング：起動時、アプリに戻ってきたとき、変更してから約4秒後、「今すぐ同期」を押したとき。
- 2台で同じ予定を変えたときは、あとから変えたほうが残ります（端末の時計で比べるので、時計が大きくずれていると逆になることがあります）。消した予定は「削除済み」の印が残り、ほかの端末でも消えます。
- 初めて同期するときは、端末のデータとリポジトリのデータを合体します。まったく同じ予定・目標・ToDo・テンプレートは1つにまとめ、同じ日の日記が違うときは両方をつなげます。時間が重なる別々の予定は両方残るので、必要なら片方を消してください。
- 同期に失敗しても端末のデータは消えません。電波がなくても今までどおり使え、次につながったときに同期します。リポジトリの `data.json` が読めない形になっていたら、上書きせずにエラーを表示します。
- `schedule.txt` の「取り込み済み」の記録も同期するので、2台で同じ行を二重に取り込みません。
- **トークンはその端末の中（ブラウザの保存領域）にだけ保存し、`data.json` やコード、このリポジトリには入れません。** 画面では伏せ字で、保存後は表示しません。
- 注意：GitHub Pages の `https://sou721.github.io/` の下にあるサイトはブラウザの保存領域を共有します。同じアカウントで公開しているほかのアプリからもトークンを読める状態なので、トークンは上の手順どおり `dayc-data` の Contents だけに絞ってください。使わなくなったら「トークンを削除」し、GitHub 側でも無効にしてください。
- Safari で開いたときとホーム画面から開いたときは保存場所が別なので、ホーム画面のアイコンから開いて設定してください。

## ウィジェット（iPhone・Scriptable）

Web 版はウィジェットを持てないので、無料アプリ「Scriptable」で動くウィジェットを用意しました。同期用リポジトリの `data.json` を読み、今日の円グラフと、今・次の予定を表示します。

- 入れ方のページ：`https://sou721.github.io/First-R/widget/`（Safari で開き「スクリプトをコピー」→ Scriptable に貼り付け → トークンを設定 → ホーム画面にウィジェットを追加）
- 大きさ：ホーム画面の小・中・大、ロック画面の円形・長方形・1行
- トークンは iPhone のキーチェーンにだけ保存します。電波がないときは前回読み込んだ予定を表示します。
- 先にアプリで同期を設定しておく必要があります。
- スクリプト本体は `web/widget/dayc-widget.js`。テストは `node --test test/scriptable/*.test.js`

## ファイル構成

```
lib/
  main.dart                アプリ本体、5タブ（広い画面ではナビゲーションレール）
  models.dart              データモデル
  logic.dart               角度⇔時刻の変換、重なり、日付またぎの分割、集計
  store.dart               状態管理と保存
  store_sync.dart          変更の記録（更新時刻・削除済みの印）と同期結果の当てはめ
  sync/records.dart        同期データの形とマージ（新しいほうを残す）
  sync/github_client.dart  GitHub contents API で data.json を読み書き
  sync/sync_service.dart   同期のタイミング・やり直し・端末だけの設定（トークン）
web/widget/
  dayc-widget.js           iPhone のウィジェット（Scriptable 用スクリプト）
  index.html               ウィジェットの入れ方とスクリプトのコピー
  l10n.dart                画面の文字列（日本語・英語）
  notifications.dart       予定開始・名言のローカル通知
  palette.dart / quotes.dart
  widgets/clock_chart.dart       24時間の円グラフ（描画とタップ・長押し・ドロップ）
  widgets/stacked_bar_chart.dart 積み上げ棒グラフ
  screens/                 各画面
test/
  logic_test.dart / store_test.dart / widget_test.dart / sync_test.dart など
```
