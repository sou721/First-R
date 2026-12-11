// 予定の編集シート：予定名（履歴から選択可）、色パレット、開始・終了（5分刻み）、通知、削除

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../palette.dart';
import '../store.dart';
import '../widgets/common.dart';

Future<void> showEventEditor(BuildContext context, {Event? event, int? start, HistoryItem? preset}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _EventEditor(event: event, start: start, preset: preset),
  );
}

class _EventEditor extends StatefulWidget {
  const _EventEditor({this.event, this.start, this.preset});
  final Event? event;
  final int? start;
  final HistoryItem? preset;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final TextEditingController _title;
  late String _color;
  late int _start;
  late int _end;
  late bool _notify;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final store = StoreScope.read(context);
    final e = widget.event;
    if (e != null) {
      _title = TextEditingController(text: e.title);
      _color = e.colorHex;
      _start = e.startMinute;
      _end = e.endMinute;
      _notify = e.notify;
    } else {
      final events = store.eventsOn(store.selectedKey);
      _title = TextEditingController(text: widget.preset?.title ?? '');
      _color = widget.preset?.colorHex ?? store.settings.defaultColorHex;
      final now = DateTime.now();
      final from = store.selectedKey == dateKey(now) ? now.hour * 60 + now.minute + kStep - 1 : 0;
      _start = (widget.start ?? firstFreeStart(events, from: from) ?? 0).clamp(0, kMinutesPerDay - kStep);
      final free = freeUntil(events, _start) ?? kMinutesPerDay;
      _end = (_start + 60).clamp(_start + kStep, kMinutesPerDay);
      if (free > _start && free < _end) _end = free;
      _notify = true;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final store = StoreScope.read(context);
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = context.tr('titleRequired'));
      return;
    }
    final r = store.saveEvent(
      original: widget.event,
      date: widget.event?.date ?? store.selectedKey,
      title: title,
      colorHex: _color,
      start: _start,
      end: _end,
      notify: _notify,
    );
    if (r.ok) {
      Navigator.pop(context);
    } else {
      setState(() => _error = overlapMessage(context, r.conflict!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final theme = Theme.of(context);
    final history = store.history;
    final overnight = _end <= _start;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(widget.event == null ? 'newEvent' : 'editEvent'),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (widget.event != null)
                  IconButton(
                    tooltip: context.tr('delete'),
                    icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                    onPressed: () {
                      Navigator.pop(context);
                      deleteWithUndo(context, widget.event!);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('titleField'),
              controller: _title,
              autofocus: widget.event == null && widget.preset == null,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: context.tr('title'),
                hintText: context.tr('titleHint'),
                border: const OutlineInputBorder(),
                prefixIcon: Padding(padding: const EdgeInsets.all(14), child: ColorDot(hexToColor(_color), size: 18)),
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _save(),
            ),
            if (history.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final h = history[i];
                    return ActionChip(
                      avatar: ColorDot(h.color),
                      label: Text(h.title),
                      onPressed: () => setState(() {
                        _title.text = h.title;
                        _color = h.colorHex;
                        _error = null;
                      }),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TimeField(
                    label: context.tr('start'),
                    value: _start,
                    max: kMinutesPerDay - kStep,
                    onChanged: (v) => setState(() {
                      _start = v;
                      _error = null;
                    }),
                  ),
                ),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.arrow_forward, size: 18)),
                Expanded(
                  child: TimeField(
                    label: context.tr('end'),
                    value: _end,
                    max: kMinutesPerDay,
                    onChanged: (v) => setState(() {
                      _end = v;
                      _error = null;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              overnight && _end != kMinutesPerDay
                  ? context.tr('overnightNote')
                  : context.l10n.duration((_end - _start).clamp(0, kMinutesPerDay)),
              style: theme.textTheme.bodySmall?.copyWith(
                color: overnight ? theme.colorScheme.tertiary : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Text(context.tr('color'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            ColorGrid(selected: _color, onSelected: (c) => setState(() => _color = c)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('notify')),
              value: _notify,
              onChanged: (v) => setState(() => _notify = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            FilledButton.icon(
              key: const Key('saveEvent'),
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: Text(context.tr('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// 5分刻みの時刻入力（時・分のドロップダウン）。24:00 も選べる。
class TimeField extends StatelessWidget {
  const TimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.max = kMinutesPerDay,
  });

  final String label;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final h = value ~/ 60;
    final m = value % 60;
    final maxHour = max ~/ 60;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<int>(
              value: h,
              isDense: true,
              iconSize: 18,
              underline: const SizedBox(),
              menuMaxHeight: 320,
              items: [
                for (var i = 0; i <= maxHour; i++)
                  DropdownMenuItem(value: i, child: Text(i.toString().padLeft(2, '0'))),
              ],
              onChanged: (v) {
                if (v == null) return;
                onChanged((v * 60 + (v == 24 ? 0 : m)).clamp(0, max));
              },
            ),
            const Text(' : '),
            DropdownButton<int>(
              value: m,
              isDense: true,
              iconSize: 18,
              underline: const SizedBox(),
              menuMaxHeight: 320,
              items: [
                for (var i = 0; i < 60; i += kStep)
                  DropdownMenuItem(value: i, child: Text(i.toString().padLeft(2, '0'))),
              ],
              onChanged: h == 24
                  ? null
                  : (v) {
                      if (v == null) return;
                      onChanged(h * 60 + v);
                    },
            ),
          ],
        ),
      ),
    );
  }
}

/// 120色のパレット
class ColorGrid extends StatelessWidget {
  const ColorGrid({super.key, required this.selected, required this.onSelected});
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: kPaletteColumns,
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
        ),
        itemCount: kPalette.length,
        itemBuilder: (_, i) {
          final hex = kPalette[i];
          final color = hexToColor(hex);
          final sel = hex.toUpperCase() == selected.toUpperCase();
          return InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onSelected(hex),
            child: Container(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: sel ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant,
                  width: sel ? 3 : 0.5,
                ),
              ),
              child: sel ? Icon(Icons.check, size: 16, color: onColor(color)) : null,
            ),
          );
        },
      ),
    );
  }
}
