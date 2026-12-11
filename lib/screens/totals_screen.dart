// 合計：期間の切り替え（1日／7日／30日）、予定ごとの合計時間と割合の横棒リスト

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';

class TotalsScreen extends StatefulWidget {
  const TotalsScreen({super.key});

  @override
  State<TotalsScreen> createState() => _TotalsScreenState();
}

class _TotalsScreenState extends State<TotalsScreen> {
  int _days = 1;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = context.l10n;
    final end = store.selectedDate;
    final from = addDays(end, -(_days - 1));
    final events = store.eventsInRange(from, _days);
    final totals = totalsByTitle(events);
    final sum = sumMinutes(events);
    final maxMinutes = totals.isEmpty ? 1 : totals.first.minutes;
    final theme = Theme.of(context);

    final rangeLabel = _days == 1 ? l.fullDate(end) : '${l.shortDate(from)} – ${l.shortDate(end)}';

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('tabTotals'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 1, label: Text(context.tr('days1'))),
                ButtonSegment(value: 7, label: Text(context.tr('days7'))),
                ButtonSegment(value: 30, label: Text(context.tr('days30'))),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
          ),
          StepperHeader(
            label: rangeLabel,
            onPrev: () => store.shiftSelectedDate(-_days),
            onNext: () => store.shiftSelectedDate(_days),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _Stat(label: context.tr('periodTotal'), value: l.duration(sum)),
                const SizedBox(width: 12),
                _Stat(label: context.tr('dailyAvg'), value: l.duration((sum / _days).round())),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: totals.isEmpty
                ? Center(child: Text(context.tr('totalsEmpty')))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: totals.length,
                    itemBuilder: (_, i) => TotalRow(
                      total: totals[i],
                      fraction: totals[i].minutes / maxMinutes,
                      percent: sum == 0 ? 0 : totals[i].minutes / sum * 100,
                      valueText: l.duration(totals[i].minutes),
                      textStyle: theme.textTheme.bodyMedium,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        elevation: 0,
        color: theme.colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.labelSmall),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 予定名・時間・割合と横棒
class TotalRow extends StatelessWidget {
  const TotalRow({
    super.key,
    required this.total,
    required this.fraction,
    required this.percent,
    required this.valueText,
    this.textStyle,
    this.rank,
  });

  final TitleTotal total;
  final double fraction;
  final double percent;
  final String valueText;
  final TextStyle? textStyle;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (rank != null)
                SizedBox(
                  width: 28,
                  child: Text('$rank', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ColorDot(hexToColor(total.colorHex)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(total.title, style: textStyle, overflow: TextOverflow.ellipsis),
              ),
              Text(valueText, style: textStyle?.copyWith(fontWeight: FontWeight.w600)),
              SizedBox(
                width: 56,
                child: Text(
                  '${percent.toStringAsFixed(1)}%',
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction.clamp(0, 1),
              minHeight: 8,
              color: hexToColor(total.colorHex),
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}
