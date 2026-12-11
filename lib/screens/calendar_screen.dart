// カレンダー：月表示。各日に小さな円グラフを描き、タップでその日のホームへ移動する

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../store.dart';
import '../widgets/clock_chart.dart';
import '../widgets/common.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final d = StoreScope.read(context).selectedDate;
    _month = DateTime(d.year, d.month);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = context.l10n;
    final theme = Theme.of(context);
    final first = _month;
    // 日曜始まり
    final leading = first.weekday % 7;
    final days = daysInMonth(first.year, first.month);
    final cells = ((leading + days) / 7).ceil() * 7;
    final todayKey = dateKey(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('calendar'))),
      body: SafeArea(
        child: Column(
          children: [
            StepperHeader(
              label: l.monthTitle(_month),
              onPrev: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              onNext: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
            ),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        l.weekdayShort(DateTime(2023, 1, 1 + i)), // 2023/1/1 は日曜
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: i == 0 ? Colors.red.shade400 : (i == 6 ? Colors.blue.shade400 : null),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  childAspectRatio: 0.72,
                ),
                itemCount: cells,
                itemBuilder: (context, i) {
                  final dayNum = i - leading + 1;
                  if (dayNum < 1 || dayNum > days) return const SizedBox();
                  final d = DateTime(first.year, first.month, dayNum);
                  final key = dateKey(d);
                  final selected = key == store.selectedKey;
                  final isToday = key == todayKey;
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      store.selectedDate = d;
                      Navigator.pop(context);
                    },
                    child: Container(
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: selected ? theme.colorScheme.primaryContainer : null,
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: isToday
                                ? BoxDecoration(
                                    color: theme.colorScheme.primary,
                                    borderRadius: BorderRadius.circular(10),
                                  )
                                : null,
                            child: Text(
                              '$dayNum',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: isToday ? theme.colorScheme.onPrimary : null,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: ClockChart(events: store.eventsOn(key), compact: true),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
