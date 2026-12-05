import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/test_tools.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/settings/dev_grammar_unlock_provider.dart';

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
        ],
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
