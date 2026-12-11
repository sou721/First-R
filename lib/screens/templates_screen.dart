// テンプレートの選択・管理。pickMode のときはタップで表示中の日に適用する。

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/clock_chart.dart';
import '../widgets/common.dart';

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key, this.pickMode = false});
  final bool pickMode;

  Future<void> _apply(BuildContext context, AppStore store, Template t) async {
    final hasEvents = store.eventsOn(store.selectedKey).isNotEmpty;
    var replace = true;
    if (hasEvents) {
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(c.tr('applyTemplateQ', {'name': t.name})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('cancel'))),
            TextButton(onPressed: () => Navigator.pop(c, 'merge'), child: Text(c.tr('merge'))),
            FilledButton(onPressed: () => Navigator.pop(c, 'replace'), child: Text(c.tr('replace'))),
          ],
        ),
      );
      if (choice == null) return;
      replace = choice == 'replace';
    }
    final n = store.applyTemplate(t, store.selectedKey, replace: replace);
    if (!context.mounted) return;
    showSnack(context, context.tr('appliedN', {'n': n}));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final templates = store.templates;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr(pickMode ? 'applyTemplate' : 'templates'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await promptText(
            context,
            title: context.tr('templateName'),
            hint: context.tr('templateNameHint'),
          );
          if (name == null || name.isEmpty) return;
          store.saveTemplateFromDay(name, store.selectedKey);
          if (context.mounted) showSnack(context, context.tr('templateSaved'));
        },
        icon: const Icon(Icons.add),
        label: Text(context.tr('saveAsTemplate')),
      ),
      body: templates.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(context.tr('templatesEmpty'), textAlign: TextAlign.center),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final t in templates)
                  ListTile(
                    leading: SizedBox(
                      width: 44,
                      height: 44,
                      child: ClockChart(
                        compact: true,
                        events: [
                          for (final (i, it) in t.items.indexed)
                            Event(
                              id: '$i',
                              date: '',
                              title: it.title,
                              colorHex: it.colorHex,
                              startMinute: it.startMinute,
                              endMinute: it.endMinute,
                            ),
                        ],
                      ),
                    ),
                    title: Text(t.name),
                    subtitle: Text(context.tr('itemsN', {'n': t.items.length})),
                    onTap: () => _apply(context, store, t),
                    trailing: PopupMenuButton<String>(
                      onSelected: (a) async {
                        if (a == 'rename') {
                          final name = await promptText(context, title: context.tr('rename'), initial: t.name);
                          if (name != null && name.isNotEmpty) store.renameTemplate(t.id, name);
                        } else if (a == 'delete') {
                          store.deleteTemplate(t.id);
                        }
                      },
                      itemBuilder: (c) => [
                        PopupMenuItem(value: 'rename', child: Text(c.tr('rename'))),
                        PopupMenuItem(value: 'delete', child: Text(c.tr('delete'))),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
