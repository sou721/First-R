import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';

void showSnack(BuildContext context, String text, {SnackBarAction? action}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(text), action: action, behavior: SnackBarBehavior.floating));
}

String overlapMessage(BuildContext context, Event conflict) => context.tr('overlap', {
  'title': conflict.title,
  'range': '${formatHM(conflict.startMinute)}-${formatHM(conflict.endMinute)}',
});

/// 保存結果を表示し、成功なら true
bool reportSave(BuildContext context, SaveResult r) {
  if (!r.ok && r.conflict != null) showSnack(context, overlapMessage(context, r.conflict!));
  return r.ok;
}

Future<bool> confirm(BuildContext context, String message, {String? okLabel, bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(okLabel ?? c.tr('ok')),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> promptText(BuildContext context, {required String title, String initial = '', String? hint}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(c, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: Text(c.tr('save'))),
      ],
    ),
  );
}

/// 削除して「元に戻す」を出す
void deleteWithUndo(BuildContext context, Event e) {
  final store = StoreScope.read(context);
  store.deleteEvent(e);
  showSnack(
    context,
    context.tr('deleted'),
    action: SnackBarAction(label: context.tr('undo'), onPressed: () => store.restoreEvent(e)),
  );
}

/// 色の丸
class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key, this.size = 14});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 0.5),
    ),
  );
}

/// 前へ／次へ の矢印付き見出し
class StepperHeader extends StatelessWidget {
  const StepperHeader({
    super.key,
    required this.label,
    required this.onPrev,
    required this.onNext,
    this.onTapLabel,
    this.trailing,
  });

  final String label;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback? onTapLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(onPressed: onPrev, icon: const Icon(Icons.chevron_left), tooltip: context.tr('prevDay')),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTapLabel,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right), tooltip: context.tr('nextDay')),
        ?trailing,
      ],
    );
  }
}
