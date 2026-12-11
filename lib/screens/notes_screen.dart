// ノート：日記・目標・ToDo を上部のセグメントで切り替える

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('tabNotes'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 0, label: Text(context.tr('diary')), icon: const Icon(Icons.book_outlined)),
                ButtonSegment(value: 1, label: Text(context.tr('goals')), icon: const Icon(Icons.flag_outlined)),
                ButtonSegment(value: 2, label: Text(context.tr('todo')), icon: const Icon(Icons.checklist)),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => const _DiaryView(),
              1 => const _GoalsView(),
              _ => const _TodoView(),
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 日記

class _DiaryView extends StatefulWidget {
  const _DiaryView();

  @override
  State<_DiaryView> createState() => _DiaryViewState();
}

class _DiaryViewState extends State<_DiaryView> {
  final _ctrl = TextEditingController();
  String? _loadedKey;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final key = store.selectedKey;
    if (_loadedKey != key) {
      _loadedKey = key;
      _ctrl.text = store.diaryFor(key);
    }
    final entries = store.diaryEntries.where((e) => e.key != key).toList();
    final l = context.l10n;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        StepperHeader(
          label: l.fullDate(store.selectedDate),
          onPrev: () => store.shiftSelectedDate(-1),
          onNext: () => store.shiftSelectedDate(1),
        ),
        TextField(
          key: const Key('diaryField'),
          controller: _ctrl,
          minLines: 6,
          maxLines: 14,
          decoration: InputDecoration(hintText: context.tr('diaryHint'), border: const OutlineInputBorder()),
          onChanged: (v) => store.setDiary(key, v),
        ),
        if (entries.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(context.tr('pastDiary'), style: Theme.of(context).textTheme.titleSmall),
          for (final e in entries)
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: ListTile(
                title: Text(l.fullDate(parseDateKey(e.key)), style: Theme.of(context).textTheme.labelMedium),
                subtitle: Text(e.value, maxLines: 3, overflow: TextOverflow.ellipsis),
                onTap: () => store.selectedDate = parseDateKey(e.key),
              ),
            ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- 入力行

class _AddRow extends StatefulWidget {
  const _AddRow({required this.hint, required this.onAdd, this.fieldKey});
  final String hint;
  final ValueChanged<String> onAdd;
  final Key? fieldKey;

  @override
  State<_AddRow> createState() => _AddRowState();
}

class _AddRowState extends State<_AddRow> {
  final _ctrl = TextEditingController();

  void _submit() {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    widget.onAdd(t);
    _ctrl.clear();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: widget.fieldKey,
              controller: _ctrl,
              decoration: InputDecoration(hintText: widget.hint, isDense: true, border: const OutlineInputBorder()),
              onSubmitted: (_) => _submit(),
            ),
          ),
          IconButton(onPressed: _submit, icon: const Icon(Icons.add_circle), tooltip: context.tr('add')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 目標

class _GoalsView extends StatelessWidget {
  const _GoalsView();

  Future<void> _pickDue(BuildContext context, AppStore store, Goal g) async {
    final d = await showDatePicker(
      context: context,
      initialDate: g.dueDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) store.updateGoal(g.copyWith(dueDate: d));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final goals = store.goals;
    final l = context.l10n;
    return Column(
      children: [
        _AddRow(hint: context.tr('goalHint'), onAdd: store.addGoal, fieldKey: const Key('goalField')),
        Expanded(
          child: goals.isEmpty
              ? Center(child: Text(context.tr('goalsEmpty')))
              : ListView(
                  children: [
                    for (final g in goals)
                      Dismissible(
                        key: ValueKey(g.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          color: Theme.of(context).colorScheme.errorContainer,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(Icons.delete_outline),
                        ),
                        onDismissed: (_) => store.deleteGoal(g.id),
                        child: CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          value: g.done,
                          onChanged: (v) => store.updateGoal(g.copyWith(done: v ?? false)),
                          title: Text(
                            g.text,
                            style: g.done ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
                          ),
                          secondary: ActionChip(
                            avatar: const Icon(Icons.event, size: 16),
                            label: Text(g.dueDate == null ? context.tr('noDue') : l.shortDate(g.dueDate!)),
                            onPressed: () => _pickDue(context, store, g),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- ToDo

class _TodoView extends StatelessWidget {
  const _TodoView();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final todos = store.todos;
    return Column(
      children: [
        _AddRow(hint: context.tr('todoHint'), onAdd: store.addTodo, fieldKey: const Key('todoField')),
        Expanded(
          child: todos.isEmpty
              ? Center(child: Text(context.tr('todoEmpty')))
              : ReorderableListView(
                  buildDefaultDragHandles: true,
                  onReorderItem: store.reorderTodo,
                  children: [
                    for (final t in todos)
                      Dismissible(
                        key: ValueKey(t.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          color: Theme.of(context).colorScheme.errorContainer,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 48),
                          child: const Icon(Icons.delete_outline),
                        ),
                        onDismissed: (_) => store.deleteTodo(t.id),
                        child: CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          value: t.isDone,
                          onChanged: (_) => store.toggleTodo(t.id),
                          title: Text(
                            t.text,
                            style: t.isDone
                                ? TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                    color: Theme.of(context).colorScheme.outline,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
