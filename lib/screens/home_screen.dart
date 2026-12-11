// ホーム：日付と前日・翌日の矢印、24時間の円グラフ、予定名の履歴バー、「+」ボタン

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../palette.dart';
import '../store.dart';
import '../widgets/clock_chart.dart';
import '../widgets/common.dart';
import 'calendar_screen.dart';
import 'day_list_screen.dart';
import 'event_editor.dart';
import 'templates_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // 時計の針を進める
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _dropHistory(AppStore store, HistoryItem h, int minute) {
    final events = store.eventsOn(store.selectedKey);
    final free = freeUntil(events, minute);
    if (free == null || free <= minute) {
      showSnack(context, context.tr('noRoom'));
      return;
    }
    final end = (minute + 60).clamp(minute + kStep, free);
    reportSave(
      context,
      store.saveEvent(date: store.selectedKey, title: h.title, colorHex: h.colorHex, start: minute, end: end),
    );
  }

  Future<void> _deleteByDrag(Event e) async {
    final ok = await confirm(
      context,
      context.tr('deleteEventQ', {'title': e.title}),
      okLabel: context.tr('delete'),
      danger: true,
    );
    if (ok && mounted) deleteWithUndo(context, e);
  }

  Future<void> _menu(String action, AppStore store) async {
    switch (action) {
      case 'copy':
        final n = store.copyFromPreviousDay(store.selectedKey);
        showSnack(context, n == 0 ? context.tr('nothingToCopy') : context.tr('copiedN', {'n': n}));
      case 'apply':
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const TemplatesScreen(pickMode: true)));
      case 'saveTemplate':
        final name = await promptText(context, title: context.tr('templateName'), hint: context.tr('templateNameHint'));
        if (name == null || name.isEmpty || !mounted) return;
        store.saveTemplateFromDay(name, store.selectedKey);
        showSnack(context, context.tr('templateSaved'));
      case 'clear':
        if (await confirm(context, context.tr('clearDayQ'), okLabel: context.tr('delete'), danger: true)) {
          store.clearDay(store.selectedKey);
        }
    }
  }

  Future<void> _pickDate(AppStore store) async {
    final d = await showDatePicker(
      context: context,
      initialDate: store.selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) store.selectedDate = d;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = context.l10n;
    final date = store.selectedDate;
    final events = store.eventsOn(store.selectedKey);
    final isToday = dateKey(_now) == store.selectedKey;
    final nowMinute = _now.hour * 60 + _now.minute + _now.second / 60;
    final total = sumMinutes(events);

    final center = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isToday)
          Text(
            formatHM(_now.hour * 60 + _now.minute),
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        Text(context.tr('scheduled'), style: Theme.of(context).textTheme.labelSmall),
        Text(l.duration(total), style: Theme.of(context).textTheme.labelLarge),
      ],
    );

    final chart = Padding(
      padding: const EdgeInsets.all(12),
      child: ClockChart(
        key: const Key('homeChart'),
        events: events,
        now: isToday ? nowMinute : null,
        center: FittedBox(child: center),
        onTapEmpty: (m) => showEventEditor(context, start: m),
        onTapEvent: (e) => showEventEditor(context, event: e),
        onMoveEvent: (e, s) => reportSave(context, store.moveEvent(e, s)),
        onDeleteEvent: _deleteByDrag,
        onDropHistory: (h, m) => _dropHistory(store, h, m),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('appName')),
        actions: [
          IconButton(
            tooltip: context.tr('calendar'),
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen())),
          ),
          IconButton(
            tooltip: context.tr('list'),
            icon: const Icon(Icons.view_list_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DayListScreen())),
          ),
          PopupMenuButton<String>(
            onSelected: (a) => _menu(a, store),
            itemBuilder: (c) => [
              PopupMenuItem(value: 'copy', child: Text(c.tr('copyPrevDay'))),
              PopupMenuItem(value: 'apply', child: Text(c.tr('applyTemplate'))),
              PopupMenuItem(value: 'saveTemplate', child: Text(c.tr('saveAsTemplate'))),
              PopupMenuItem(value: 'clear', child: Text(c.tr('clearDay'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('addEvent'),
        tooltip: context.tr('add'),
        onPressed: () => showEventEditor(context),
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(
          children: [
            StepperHeader(
              label: l.fullDate(date),
              onPrev: () => store.shiftSelectedDate(-1),
              onNext: () => store.shiftSelectedDate(1),
              onTapLabel: () => _pickDate(store),
              trailing: isToday
                  ? null
                  : TextButton(onPressed: () => store.selectedDate = DateTime.now(), child: Text(context.tr('today'))),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  // iPad横画面など、横に広いときは右側に一覧を並べる
                  if (c.maxWidth > 720 && c.maxWidth > c.maxHeight) {
                    return Row(
                      children: [
                        Expanded(flex: 3, child: chart),
                        const VerticalDivider(width: 1),
                        Expanded(flex: 2, child: DayEventList(events: events)),
                      ],
                    );
                  }
                  return chart;
                },
              ),
            ),
            _HistoryBar(store: store),
            const SizedBox(height: 72), // 「+」ボタンの分
          ],
        ),
      ),
    );
  }
}

/// 予定名の履歴バー（横スクロール）。長押しで円グラフへドラッグできる。
class _HistoryBar extends StatelessWidget {
  const _HistoryBar({required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final history = store.history;
    final theme = Theme.of(context);
    return Container(
      height: 56,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: history.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: Text(
                  context.tr('historyEmpty'),
                  style: theme.textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: history.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final h = history[i];
                final chip = _HistoryChip(item: h);
                return LongPressDraggable<HistoryItem>(
                  data: h,
                  dragAnchorStrategy: pointerDragAnchorStrategy,
                  feedback: FractionalTranslation(
                    translation: const Offset(-0.5, -1.2),
                    child: Material(
                      color: Colors.transparent,
                      child: _HistoryChip(item: h, lifted: true),
                    ),
                  ),
                  childWhenDragging: Opacity(opacity: 0.4, child: chip),
                  child: GestureDetector(
                    onTap: () => showEventEditor(context, preset: h),
                    child: chip,
                  ),
                );
              },
            ),
    );
  }
}

class _HistoryChip extends StatelessWidget {
  const _HistoryChip({required this.item, this.lifted = false});
  final HistoryItem item;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.center,
      height: 40,
      decoration: BoxDecoration(
        color: item.color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: lifted ? const [BoxShadow(blurRadius: 8, color: Colors.black26, offset: Offset(0, 3))] : null,
      ),
      child: Text(
        item.title,
        style: TextStyle(color: onColor(item.color), fontWeight: FontWeight.w600),
      ),
    );
  }
}
