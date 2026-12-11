// 一覧表示：その日の予定を時刻順に並べたリスト

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';
import 'event_editor.dart';

class DayListScreen extends StatelessWidget {
  const DayListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('list'))),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showEventEditor(context),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          StepperHeader(
            label: context.l10n.fullDate(store.selectedDate),
            onPrev: () => store.shiftSelectedDate(-1),
            onNext: () => store.shiftSelectedDate(1),
          ),
          Expanded(child: DayEventList(events: store.eventsOn(store.selectedKey))),
        ],
      ),
    );
  }
}

class DayEventList extends StatelessWidget {
  const DayEventList({super.key, required this.events});
  final List<Event> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(context.tr('listEmpty'), style: Theme.of(context).textTheme.bodyMedium),
        ),
      );
    }
    final total = sumMinutes(events);
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final e in events)
          Dismissible(
            key: ValueKey(e.id),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Theme.of(context).colorScheme.errorContainer,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              child: const Icon(Icons.delete_outline),
            ),
            onDismissed: (_) => deleteWithUndo(context, e),
            child: ListTile(
              leading: Container(
                width: 6,
                height: 36,
                decoration: BoxDecoration(color: e.color, borderRadius: BorderRadius.circular(3)),
              ),
              title: Text(e.title),
              subtitle: Text(
                '${formatHM(e.startMinute)} - ${formatHM(e.endMinute)}',
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (e.notify) const Icon(Icons.notifications_none, size: 16),
                  const SizedBox(width: 6),
                  Text(context.l10n.duration(e.duration)),
                ],
              ),
              onTap: () => showEventEditor(context, event: e),
            ),
          ),
        const Divider(),
        ListTile(dense: true, title: Text(context.tr('scheduled')), trailing: Text(context.l10n.duration(total))),
        ListTile(
          dense: true,
          title: Text(context.tr('free')),
          trailing: Text(context.l10n.duration(kMinutesPerDay - total)),
        ),
      ],
    );
  }
}
