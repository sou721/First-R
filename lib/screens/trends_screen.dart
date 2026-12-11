// 推移：月の切り替え、日ごとの積み上げ棒グラフ、予定名で絞り込むフィルター

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/stacked_bar_chart.dart';
import 'totals_screen.dart';
import 'year_review_screen.dart';

/// 予定の一覧から、色付きの積み上げセグメントを作る（予定名ごとに1つ）
List<BarSegment> segmentsFor(Iterable<Event> events, {String? filter, required List<String> order}) {
  final totals = {for (final t in totalsByTitle(events)) t.title: t};
  return [
    for (final title in order)
      if (totals[title] != null && (filter == null || filter == title))
        BarSegment(hexToColor(totals[title]!.colorHex), totals[title]!.minutes / 60),
  ];
}

class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key});

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  DateTime? _month;
  String? _filter;
  int? _selectedDay;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = context.l10n;
    final theme = Theme.of(context);
    final sel = store.selectedDate;
    final month = _month ?? DateTime(sel.year, sel.month);
    final days = daysInMonth(month.year, month.month);

    final monthEvents = store.eventsInRange(month, days);
    final monthTotals = totalsByTitle(monthEvents);
    final order = monthTotals.map((t) => t.title).toList();
    final filter = order.contains(_filter) ? _filter : null;

    final columns = <List<BarSegment>>[];
    final labels = <String>[];
    for (var i = 0; i < days; i++) {
      final key = dateKey(DateTime(month.year, month.month, i + 1));
      columns.add(segmentsFor(store.eventsOn(key), filter: filter, order: order));
      labels.add(i == 0 || (i + 1) % 5 == 0 ? '${i + 1}' : '');
    }

    // 下の一覧：日を選んでいればその日、なければ月全体
    final listEvents = _selectedDay == null
        ? monthEvents
        : store.eventsOn(dateKey(DateTime(month.year, month.month, _selectedDay! + 1)));
    final listTotals = totalsByTitle(listEvents).where((t) => filter == null || t.title == filter).toList();
    final listSum = listTotals.fold<int>(0, (s, t) => s + t.minutes);
    final listMax = listTotals.isEmpty ? 1 : listTotals.first.minutes;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('tabTrends')),
        actions: [
          IconButton(
            tooltip: context.tr('yearReview'),
            icon: const Icon(Icons.emoji_events_outlined),
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => YearReviewScreen(initialYear: month.year))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          StepperHeader(
            label: l.monthTitle(month),
            onPrev: () => setState(() {
              _month = DateTime(month.year, month.month - 1);
              _selectedDay = null;
            }),
            onNext: () => setState(() {
              _month = DateTime(month.year, month.month + 1);
              _selectedDay = null;
            }),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String?>(
              initialValue: filter,
              key: ValueKey('filter-$filter-${order.length}'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.filter_list),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: null, child: Text(context.tr('filterAll'))),
                for (final t in monthTotals)
                  DropdownMenuItem(
                    value: t.title,
                    child: Row(children: [ColorDot(hexToColor(t.colorHex)), const SizedBox(width: 8), Text(t.title)]),
                  ),
              ],
              onChanged: (v) => setState(() => _filter = v),
            ),
          ),
          const SizedBox(height: 12),
          if (monthEvents.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(context.tr('trendsEmpty'))),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
              child: SizedBox(
                height: 220,
                child: StackedBarChart(
                  columns: columns,
                  labels: labels,
                  maxValue: filter == null ? 24 : null,
                  gridStep: filter == null ? 6 : null,
                  formatAxis: (v) => '${v.toStringAsFixed(v < 10 && v != v.roundToDouble() ? 1 : 0)}h',
                  selected: _selectedDay,
                  onSelect: (i) => setState(() => _selectedDay = _selectedDay == i ? null : i),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                _selectedDay == null
                    ? '${l.monthTitle(month)}  ${l.duration(listSum)}'
                    : '${l.fullDate(DateTime(month.year, month.month, _selectedDay! + 1))}  ${l.duration(listSum)}',
                style: theme.textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (final t in listTotals)
                    TotalRow(
                      total: t,
                      fraction: t.minutes / listMax,
                      percent: listSum == 0 ? 0 : t.minutes / listSum * 100,
                      valueText: l.duration(t.minutes),
                      textStyle: theme.textTheme.bodyMedium,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
