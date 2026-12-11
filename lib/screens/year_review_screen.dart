// 1年の振り返り：年間の合計時間ランキングと月ごとの推移

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/stacked_bar_chart.dart';
import 'totals_screen.dart';
import 'trends_screen.dart';

class YearReviewScreen extends StatefulWidget {
  const YearReviewScreen({super.key, required this.initialYear});
  final int initialYear;

  @override
  State<YearReviewScreen> createState() => _YearReviewScreenState();
}

class _YearReviewScreenState extends State<YearReviewScreen> {
  late int _year = widget.initialYear;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = context.l10n;
    final theme = Theme.of(context);
    final start = DateTime(_year);
    final days = DateTime(_year + 1).difference(start).inDays;
    final yearEvents = store.eventsInRange(start, days);
    final totals = totalsByTitle(yearEvents);
    final sum = sumMinutes(yearEvents);
    final order = totals.map((t) => t.title).toList();

    final columns = [
      for (var m = 1; m <= 12; m++)
        segmentsFor(store.eventsInRange(DateTime(_year, m), daysInMonth(_year, m)), order: order),
    ];
    final labels = [for (var m = 1; m <= 12; m++) '$m'];

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('yearReview'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          StepperHeader(
            label: l.languageCode == 'ja' ? '$_year年' : '$_year',
            onPrev: () => setState(() => _year--),
            onNext: () => setState(() => _year++),
          ),
          if (yearEvents.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(context.tr('yearEmpty'))),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('${context.tr('total')}  ${l.duration(sum)}', style: theme.textTheme.titleMedium),
            ),
            _Section(context.tr('monthly')),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
              child: SizedBox(
                height: 200,
                child: StackedBarChart(columns: columns, labels: labels, formatAxis: (v) => '${v.round()}h'),
              ),
            ),
            _Section(context.tr('ranking')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (final (i, t) in totals.indexed)
                    TotalRow(
                      rank: i + 1,
                      total: t,
                      fraction: t.minutes / totals.first.minutes,
                      percent: t.minutes / sum * 100,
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

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
  );
}
