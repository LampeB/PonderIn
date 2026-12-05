import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/test_tools.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/settings/dev_grammar_unlock_provider.dart';
import '../../providers/test_tools/test_tools_providers.dart';
import '../../../domain/entities/vocabulary_list.dart';

/// Hidden admin screen of the test builds (docs/test-tools.md), opened by a
/// two-finger long press anywhere. Test-only tooling: deliberately not
/// localized. Everything it does goes through the signed-in account's own
/// session and RLS; the app holds no admin key.
class TestToolsScreen extends ConsumerWidget {
  const TestToolsScreen({super.key});

  static const routePath = '/test-tools';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final server = Uri.tryParse(AppConfig.supabaseUrl)?.host;
    return Scaffold(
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
          _Info(
            'Compte',
            user == null ? 'non connecté' : '${user.email}\n${user.id}',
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
        ],
      ),
    );
  }
}

/// One list with its « Marquer connue » action: every word goes to review,
/// 21 days, 3 reps, for the signed-in account (MarkListKnown).
class _ListRow extends ConsumerStatefulWidget {
  const _ListRow(this.list, {super.key});

  final VocabularyList list;

  @override
  ConsumerState<_ListRow> createState() => _ListRowState();
}

class _ListRowState extends ConsumerState<_ListRow> {
  bool _busy = false;

  Future<void> _markKnown() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final list = widget.list;
    String message;
    try {
      final count = await ref.read(markListKnownProvider)(list);
      message = '${list.name} : $count cartes marquées connues';
    } catch (e) {
      message = 'Échec pour ${list.name} : $e';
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
              onPressed: _markKnown,
              child: const Text('Marquer connue'),
            ),
    );
  }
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
