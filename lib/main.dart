import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'auto_import.dart';
import 'l10n.dart';
import 'notifications.dart';
import 'screens/home_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/totals_screen.dart';
import 'screens/trends_screen.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final store = await AppStore.load();
  await NotificationService.instance.init();
  runApp(DayCircleApp(store: store));
}

/// 設定と端末の言語から、使う言語コードを決める
String resolveLanguage(String setting) {
  if (setting != 'system') return setting;
  final code = PlatformDispatcher.instance.locale.languageCode;
  return supportedLanguageCodes.contains(code) ? code : 'en';
}

class DayCircleApp extends StatefulWidget {
  const DayCircleApp({super.key, required this.store, this.scheduleFetcher});
  final AppStore store;

  /// 予定ファイルの読み込み方（テスト用に差し替えられる）。null なら Web 版だけ同じサイトから読む。
  final ScheduleFetcher? scheduleFetcher;

  @override
  State<DayCircleApp> createState() => _DayCircleAppState();
}

class _DayCircleAppState extends State<DayCircleApp> {
  String get _lang => resolveLanguage(widget.store.settings.language);

  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final AutoImporter _autoImporter;
  late final AppLifecycleListener _lifecycle;
  late bool _autoImportOn;

  @override
  void initState() {
    super.initState();
    widget.store.onScheduleChanged = () => NotificationService.instance.scheduleRefresh(widget.store, _lang);
    NotificationService.instance.scheduleRefresh(widget.store, _lang);

    // 予定ファイルの自動取り込み：起動時と、アプリに戻ってきたとき
    _autoImporter = AutoImporter(store: widget.store, fetch: widget.scheduleFetcher);
    _autoImportOn = widget.store.settings.autoImport;
    _lifecycle = AppLifecycleListener(onResume: _autoImport, onShow: _autoImport);
    widget.store.addListener(_onStoreChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoImport(force: true));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  /// 設定で自動取り込みをオンにしたら、すぐに一度読む
  void _onStoreChanged() {
    final on = widget.store.settings.autoImport;
    if (on && !_autoImportOn) _autoImport(force: true);
    _autoImportOn = on;
  }

  Future<void> _autoImport({bool force = false}) async {
    final r = await _autoImporter.run(force: force);
    if (r == null || !r.shouldNotify || !mounted) return;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(L10n(_lang).t('autoImportResult', {'added': r.added, 'skipped': r.skipped})),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  ThemeData _theme(Brightness b) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3F7FD9), brightness: b),
    useMaterial3: true,
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final lang = _lang;
        return StoreScope(
          store: widget.store,
          child: L10nScope(
            l10n: L10n(lang),
            child: MaterialApp(
              title: L10n(lang).t('appName'),
              debugShowCheckedModeBanner: false,
              scaffoldMessengerKey: _messenger,
              theme: _theme(Brightness.light),
              darkTheme: _theme(Brightness.dark),
              locale: Locale(lang),
              supportedLocales: [for (final c in supportedLanguageCodes) Locale(c)],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => L10nScope(l10n: L10n(lang), child: child!),
              home: const RootShell(),
            ),
          ),
        );
      },
    );
  }
}

/// 5つのタブ。狭い画面は下部のタブ、広い画面（iPad横向きなど）は左のレール。
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  static const _pages = [HomeScreen(), TotalsScreen(), TrendsScreen(), NotesScreen(), SettingsScreen()];

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.donut_large_outlined, Icons.donut_large, context.tr('tabHome')),
      (Icons.pie_chart_outline, Icons.pie_chart, context.tr('tabTotals')),
      (Icons.bar_chart_outlined, Icons.bar_chart, context.tr('tabTrends')),
      (Icons.edit_note_outlined, Icons.edit_note, context.tr('tabNotes')),
      (Icons.settings_outlined, Icons.settings, context.tr('tabSettings')),
    ];
    final body = IndexedStack(index: _index, children: _pages);
    final wide = MediaQuery.sizeOf(context).width >= 840;

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final (icon, sel, label) in items)
                  NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(sel), label: Text(label)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final (icon, sel, label) in items)
            NavigationDestination(icon: Icon(icon), selectedIcon: Icon(sel), label: label),
        ],
      ),
    );
  }
}
