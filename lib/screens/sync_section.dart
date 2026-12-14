// 設定タブ「データ」の「同期」欄
//
// トークンは伏せ字で入力し、保存後は入力欄を空に戻す（画面にもう一度出さない）。

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../sync/github_client.dart';
import '../sync/sync_service.dart';
import '../widgets/common.dart';

class SyncSection extends StatefulWidget {
  const SyncSection({super.key});

  @override
  State<SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends State<SyncSection> {
  final _repo = TextEditingController();
  final _token = TextEditingController();
  bool _repoLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = SyncScope.of(context);
    if (!_repoLoaded && sync != null) {
      _repo.text = sync.repo;
      _repoLoaded = true;
    }
  }

  @override
  void dispose() {
    _repo.dispose();
    _token.dispose();
    super.dispose();
  }

  String _errorText(SyncError e) => context.tr('syncErr_${e.name}');

  Future<void> _save(SyncService sync, {bool thenSync = true}) async {
    final repo = _repo.text.trim();
    if (!isValidRepoName(repo)) {
      showSnack(context, _errorText(SyncError.badRepoName));
      return;
    }
    sync.saveConfig(repo: repo, token: _token.text);
    _token.clear(); // 入力したトークンは画面から消す
    FocusScope.of(context).unfocus();
    showSnack(context, context.tr('syncSaved'));
    if (thenSync && sync.configured) await _syncNow(sync);
  }

  Future<void> _syncNow(SyncService sync) async {
    final err = await sync.syncNow();
    if (!mounted) return;
    showSnack(context, err == null ? context.tr('syncDone') : _errorText(err));
  }

  @override
  Widget build(BuildContext context) {
    final sync = SyncScope.of(context);
    if (sync == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final last = sync.lastSyncAt;
        final lang = Localizations.localeOf(context).languageCode;
        final status = sync.syncing
            ? context.tr('syncing')
            : last == null
            ? context.tr('syncNever')
            : context.tr('syncLast', {'time': DateFormat.yMd(lang).add_Hm().format(last)});
        final err = sync.lastError;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_sync_outlined, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 16),
                  Expanded(child: Text(context.tr('sync'), style: theme.textTheme.titleMedium)),
                ],
              ),
              const SizedBox(height: 4),
              Text(context.tr('syncDesc'), style: theme.textTheme.bodySmall),
              const SizedBox(height: 12),
              TextField(
                key: const Key('syncRepoField'),
                controller: _repo,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: context.tr('syncRepo'),
                  hintText: kDefaultSyncRepo,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('syncTokenField'),
                controller: _token,
                obscureText: true, // 伏せ字。表示に切り替えるボタンは置かない
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                decoration: InputDecoration(
                  labelText: context.tr('syncToken'),
                  hintText: sync.hasToken ? context.tr('syncTokenSet') : context.tr('syncTokenHint'),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: sync.hasToken ? const Icon(Icons.check_circle_outline) : null,
                ),
                onSubmitted: (_) => _save(sync),
              ),
              const SizedBox(height: 4),
              Text(context.tr('syncTokenNote'), style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(
                    key: const Key('syncSaveButton'),
                    onPressed: sync.syncing ? null : () => _save(sync),
                    child: Text(context.tr('syncSave')),
                  ),
                  FilledButton.icon(
                    key: const Key('syncNowButton'),
                    onPressed: sync.syncing || !sync.configured ? null : () => _syncNow(sync),
                    icon: sync.syncing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync),
                    label: Text(context.tr('syncNow')),
                  ),
                  if (sync.hasToken)
                    TextButton(
                      key: const Key('syncClearTokenButton'),
                      onPressed: () async {
                        if (await confirm(context, context.tr('syncClearTokenQ'), danger: true)) sync.clearToken();
                      },
                      child: Text(context.tr('syncClearToken')),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(status, key: const Key('syncStatus'), style: theme.textTheme.bodySmall),
              if (err != null && !sync.syncing)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    _errorText(err),
                    key: const Key('syncError'),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
