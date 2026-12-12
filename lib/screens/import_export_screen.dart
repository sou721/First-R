// 予定のテキスト取り込み・書き出し（設定タブから開く）
//   形式：1行1件「2026-12-14 07:00-07:30 朝ごはん」

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../schedule_text.dart';
import '../store.dart';
import '../widgets/common.dart';

String skipReasonText(BuildContext context, SkippedLine s) {
  switch (s.reason) {
    case SkipReason.format:
      return context.tr('reasonFormat');
    case SkipReason.invalidDate:
      return context.tr('reasonInvalidDate');
    case SkipReason.invalidTime:
      return context.tr('reasonInvalidTime');
    case SkipReason.notStep:
      return context.tr('reasonNotStep');
    case SkipReason.zeroLength:
      return context.tr('reasonZeroLength');
    case SkipReason.overlap:
      final c = s.conflict;
      if (c == null) return context.tr('reasonOverlapPlain');
      return context.tr('reasonOverlap', {
        'title': c.title,
        'date': c.date,
        'range': '${formatHM(c.startMinute)}-${formatHM(c.endMinute)}',
      });
  }
}

// ---------------------------------------------------------------- 取り込み

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _ctrl = TextEditingController();
  ImportResult? _result;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final t = data?.text;
      if (t == null || t.isEmpty) return;
      final cur = _ctrl.text;
      _ctrl.text = cur.isEmpty || cur.endsWith('\n') ? '$cur$t' : '$cur\n$t';
      setState(() => _result = null);
    } catch (_) {
      // ブラウザが読み取りを許可しないときは、テキスト欄の長押しで貼り付けてもらう
    }
  }

  void _import() {
    FocusScope.of(context).unfocus();
    final r = StoreScope.read(context).importText(_ctrl.text);
    setState(() => _result = r);
    if (r.imported == 0 && r.skipped.isEmpty) {
      showSnack(context, context.tr('nothingToImport'));
    }
  }

  /// 飛ばした行だけをテキスト欄に残し、直して取り込み直せるようにする
  void _keepSkipped() {
    final r = _result;
    if (r == null) return;
    _ctrl.text = r.skipped.map((s) => s.raw.trim()).join('\n');
    setState(() => _result = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('importEvents'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(context.tr('importHelp'), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          TextField(
            key: const Key('importField'),
            controller: _ctrl,
            minLines: 8,
            maxLines: 16,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
            decoration: InputDecoration(
              hintText: context.tr('importHint'),
              border: const OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
            onChanged: (_) {
              if (_result != null) setState(() => _result = null);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: Text(context.tr('paste')),
              ),
              const Spacer(),
              FilledButton.icon(
                key: const Key('doImport'),
                onPressed: _import,
                icon: const Icon(Icons.download),
                label: Text(context.tr('doImport')),
              ),
            ],
          ),
          if (r != null) ...[
            const SizedBox(height: 20),
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          context.tr('importedN', {'n': r.imported}),
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    if (r.skipped.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.warning_amber, color: theme.colorScheme.error),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr('skippedN', {'n': r.skipped.length}),
                              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.error),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      for (final s in r.skipped)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${context.tr('lineN', {'n': s.lineNo})}  ${s.raw.trim()}',
                                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(skipReasonText(context, s), style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        onPressed: _keepSkipped,
                        icon: const Icon(Icons.edit_note),
                        label: Text(context.tr('keepSkipped')),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 書き出し

class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    _from = StoreScope.read(context).selectedDate;
    _to = addDays(_from, 6);
  }

  int get _days =>
      DateTime.utc(_to.year, _to.month, _to.day).difference(DateTime.utc(_from.year, _from.month, _from.day)).inDays +
      1;

  Future<void> _pick(bool isFrom) async {
    final d = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() {
      if (isFrom) {
        _from = d;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = d;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
  }

  void _preset(int days) => setState(() => _to = addDays(_from, days - 1));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = context.l10n;
    final theme = Theme.of(context);
    final events = store.eventsInRange(_from, _days);
    final text = formatScheduleText(events);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('exportEvents'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: _DateButton(label: context.tr('from'), text: l.fullDate(_from), onTap: () => _pick(true)),
              ),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('–')),
              Expanded(
                child: _DateButton(label: context.tr('to'), text: l.fullDate(_to), onTap: () => _pick(false)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (n, key) in const [(1, 'days1'), (7, 'days7'), (30, 'days30')])
                ChoiceChip(label: Text(context.tr(key)), selected: _days == n, onSelected: (_) => _preset(n)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(context.tr('itemsN', {'n': events.length}), style: theme.textTheme.titleSmall)),
              FilledButton.icon(
                key: const Key('copyExport'),
                onPressed: events.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) showSnack(context, context.tr('copied'));
                      },
                icon: const Icon(Icons.copy),
                label: Text(context.tr('copy')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: events.isEmpty
                ? Text(context.tr('exportEmpty'), style: theme.textTheme.bodyMedium)
                : SelectableText(
                    text,
                    key: const Key('exportText'),
                    style: const TextStyle(height: 1.6, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({required this.label, required this.text, required this.onTap});
  final String label;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
