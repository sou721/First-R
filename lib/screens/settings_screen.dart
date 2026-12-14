// 設定：通知、名言通知の時刻、テンプレート管理、色、言語、ヘルプ、問い合わせ

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../notifications.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../auto_import.dart';
import 'event_editor.dart';
import 'import_export_screen.dart';
import 'sync_section.dart';
import 'templates_screen.dart';

/// お問い合わせ先。公開前に実際の窓口に差し替えてください。
const kSupportEmail = 'support@example.com';
const kAppVersion = '1.0.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _pickQuoteTime(BuildContext context, AppStore store) async {
    final m = store.settings.quoteNotifyMinute;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (t != null) store.updateSettings(store.settings.copyWith(quoteNotifyMinute: t.hour * 60 + t.minute));
  }

  Future<void> _pickColor(BuildContext context, AppStore store) async {
    var selected = store.settings.defaultColorHex;
    final hex = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: Text(c.tr('selectColor')),
          content: SizedBox(
            width: 320,
            child: ColorGrid(selected: selected, onSelected: (h) => setState(() => selected = h)),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, selected), child: Text(c.tr('ok'))),
          ],
        ),
      ),
    );
    if (hex != null) store.updateSettings(store.settings.copyWith(defaultColorHex: hex));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = store.settings;
    final theme = Theme.of(context);

    Widget header(String key) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(context.tr(key), style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
    );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings'))),
      body: ListView(
        children: [
          header('notifications'),
          if (!notificationsSupported)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(context.tr('notifyUnsupported'), style: theme.textTheme.bodySmall),
            ),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: Text(context.tr('eventNotify')),
            value: s.eventNotify,
            onChanged: (v) {
              if (v) NotificationService.instance.requestPermission();
              store.updateSettings(s.copyWith(eventNotify: v));
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.format_quote_outlined),
            title: Text(context.tr('quoteNotify')),
            value: s.quoteNotify,
            onChanged: (v) {
              if (v) NotificationService.instance.requestPermission();
              store.updateSettings(s.copyWith(quoteNotify: v));
            },
          ),
          ListTile(
            enabled: s.quoteNotify,
            leading: const Icon(Icons.schedule),
            title: Text(context.tr('quoteTime')),
            trailing: Text(formatHM(s.quoteNotifyMinute), style: theme.textTheme.titleMedium),
            onTap: () => _pickQuoteTime(context, store),
          ),
          header('tabHome'),
          ListTile(
            leading: const Icon(Icons.dashboard_customize_outlined),
            title: Text(context.tr('templates')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TemplatesScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: Text(context.tr('defaultColor')),
            trailing: ColorDot(hexToColor(s.defaultColorHex), size: 22),
            onTap: () => _pickColor(context, store),
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(context.tr('clearHistory')),
            onTap: () async {
              if (await confirm(context, context.tr('clearHistoryQ'), danger: true)) store.clearHistory();
            },
          ),
          header('dataSection'),
          SwitchListTile(
            key: const Key('autoImportSwitch'),
            secondary: const Icon(Icons.sync),
            title: Text(context.tr('autoImport')),
            subtitle: Text(context.tr(scheduleFileSupported ? 'autoImportDesc' : 'autoImportUnsupported')),
            value: s.autoImport,
            onChanged: (v) => store.updateSettings(s.copyWith(autoImport: v)),
          ),
          ListTile(
            key: const Key('openImport'),
            leading: const Icon(Icons.file_download_outlined),
            title: Text(context.tr('importEvents')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportScreen())),
          ),
          ListTile(
            key: const Key('openExport'),
            leading: const Icon(Icons.file_upload_outlined),
            title: Text(context.tr('exportEvents')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExportScreen())),
          ),
          const Divider(indent: 16, endIndent: 16),
          const SyncSection(),
          header('language'),
          RadioGroup<String>(
            groupValue: s.language,
            onChanged: (v) => store.updateSettings(s.copyWith(language: v)),
            child: Column(
              children: [
                RadioListTile(value: 'system', title: Text(context.tr('langSystem'))),
                const RadioListTile(value: 'ja', title: Text('日本語')),
                const RadioListTile(value: 'en', title: Text('English')),
              ],
            ),
          ),
          header('help'),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: Text(context.tr('help')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.mail_outline),
            title: Text(context.tr('contact')),
            onTap: () => showDialog<void>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(c.tr('contact')),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.tr('contactBody')),
                    const SizedBox(height: 8),
                    const SelectableText(kSupportEmail, style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Text('${c.tr('version')} $kAppVersion', style: Theme.of(c).textTheme.bodySmall),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: kSupportEmail));
                      Navigator.pop(c);
                      showSnack(context, context.tr('copied'));
                    },
                    child: const Icon(Icons.copy),
                  ),
                  FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('close'))),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(context.tr('version')),
            trailing: const Text(kAppVersion),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('help'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SelectableText(context.tr('helpBody'), style: const TextStyle(height: 1.6)),
      ),
    );
  }
}
