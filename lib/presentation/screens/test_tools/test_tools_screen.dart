import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/test_tools.dart';
import '../../../data/datasources/local/daos/local_profile_dao.dart'
    show shortOwnerId;
import '../../providers/profile/local_profile_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/settings/dev_grammar_unlock_provider.dart';
import '../../providers/test_tools/test_tools_providers.dart';
import '../../../domain/entities/vocabulary_list.dart';

/// Hidden admin screen of the test builds (docs/test-tools.md), opened by a
/// two-finger long press on the Settings page. It cannot be left while one of
/// its tools writes progress, so no quiz can run meanwhile. Test-only tooling: deliberately not
/// localized. Everything it does applies to the local profile; the app holds
/// no admin key.
class TestToolsScreen extends ConsumerWidget {
  const TestToolsScreen({super.key});

  static const routePath = '/test-tools';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(localProfileProvider).valueOrNull;
    final server = Uri.tryParse(AppConfig.supabaseUrl)?.host;
    return PopScope(
      canPop: !ref.watch(testToolsBusyProvider),
      child: Scaffold(
        appBar: AppBar(title: const Text('Outils de test')),
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            const _Header('Environnement'),
            _Info(
              'Serveur',
              server == null || server.isEmpty ? AppConfig.supabaseUrl : server,
            ),
            _Info('Commit', buildCommit.isEmpty ? 'inconnu' : buildCommit),
            const _Info('Build', kDebugMode ? 'debug' : 'release (recette)'),
            // The owner id shortened, as the local identity page asks.
            _Info(
              'Profil local',
              profile == null
                  ? 'en préparation'
                  : '${shortOwnerId(profile.id)} (${profile.source})',
            ),
            const Divider(),
            const _Header('Grammaire'),
            SwitchListTile(
              key: const ValueKey('test-tools-grammar-unlock'),
              title: const Text('Grammaire : tout débloquer'),
              subtitle: const Text('Ignore les prérequis (test uniquement)'),
              value: ref.watch(devGrammarUnlockProvider),
              onChanged: (v) =>
                  ref.read(devGrammarUnlockProvider.notifier).set(v),
            ),
            const Divider(),
            const _Header('Listes'),
            ...ref
                .watch(myListsProvider)
                .when(
                  data: (lists) => lists.isEmpty
                      ? [const ListTile(title: Text('Aucune liste'))]
                      : [
                          for (final list in lists)
                            _ListRow(
                              list,
                              key: ValueKey('test-tools-list-${list.id}'),
                            ),
                        ],
                  loading: () => [
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (e, _) => [ListTile(title: Text('Erreur : $e'))],
                ),
            const Divider(),
            const _Header('Progression'),
            if (profile != null) const _ResetProgressTile(),
          ],
        ),
      ),
    );
  }
}

/// One list with its « Marquer connue » action: every word goes to review,
/// 21 days, 3 reps, for the local profile (MarkListKnown).
class _ListRow extends ConsumerStatefulWidget {
  const _ListRow(this.list, {super.key});

  final VocabularyList list;

  @override
  ConsumerState<_ListRow> createState() => _ListRowState();
}

class _ListRowState extends ConsumerState<_ListRow> {
  bool _busy = false;

  Future<void> _markKnown() async {
    final busy = ref.read(testToolsBusyProvider.notifier);
    if (busy.state) return;
    busy.state = true;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final list = widget.list;
    String message;
    try {
      final count = await ref.read(markListKnownProvider)(list);
      message = '${list.name} : $count cartes marquées connues';
    } catch (e) {
      message = 'Échec pour ${list.name} : $e';
    } finally {
      busy.state = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    return ListTile(
      title: Text(list.name),
      subtitle: Text('${list.langA} → ${list.langB}'),
      trailing: _busy
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : TextButton(
              onPressed: ref.watch(testToolsBusyProvider) ? null : _markKnown,
              child: const Text('Marquer connue'),
            ),
    );
  }
}

/// « Remettre à zéro » : after a confirmation, deletes the word progress of
/// the local profile on this device (ResetProgress; V1 has no server).
class _ResetProgressTile extends ConsumerStatefulWidget {
  const _ResetProgressTile();

  @override
  ConsumerState<_ResetProgressTile> createState() => _ResetProgressTileState();
}

class _ResetProgressTileState extends ConsumerState<_ResetProgressTile> {
  bool _busy = false;

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remettre la progression à zéro ?'),
        content: const Text(
          'Tous les mots du profil local redeviennent nouveaux sur ce '
          'téléphone. Les leçons de grammaire pas encore réussies '
          'se reverrouillent ; celles déjà réussies restent ouvertes. '
          "Les listes, l'historique des révisions et la série de jours sont "
          'conservés. '
          'Cette action ne peut pas être annulée.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('test-tools-reset-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            key: const ValueKey('test-tools-reset-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remettre à zéro'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final busy = ref.read(testToolsBusyProvider.notifier);
    if (busy.state) return;
    busy.state = true;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      final count = await ref.read(resetProgressProvider)();
      message =
          'Progression remise à zéro ($count cartes effacées sur ce téléphone)';
    } catch (e) {
      message = 'Échec de la remise à zéro : $e';
    } finally {
      busy.state = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: const Text('Progression des mots'),
    subtitle: const Text('Ce téléphone, pour le profil local'),
    trailing: _busy
        ? const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : TextButton(
            key: const ValueKey('test-tools-reset-progress'),
            onPressed: ref.watch(testToolsBusyProvider) ? null : _reset,
            child: const Text('Remettre à zéro'),
          ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(label),
    subtitle: SelectableText(value),
  );
}
