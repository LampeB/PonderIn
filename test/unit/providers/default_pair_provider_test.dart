import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/presentation/providers/settings/default_pair_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(String, String)> restore() async {
    final container = ProviderContainer();
    try {
      final notifier = container.read(defaultPairProvider.notifier);
      await notifier.restored;
      return container.read(defaultPairProvider);
    } finally {
      container.dispose();
    }
  }

  for (final pair in guidedLearningPairs) {
    test(
      'migrates a complete legacy $pair and restarts from one value',
      () async {
        SharedPreferences.setMockInitialValues({
          'settings_default_lang_a': pair.$1,
          'settings_default_lang_b': pair.$2,
        });
        expect(await restore(), pair);
        final prefs = await SharedPreferences.getInstance();
        expect(jsonDecode(prefs.getString('settings_default_pair_v2')!), [
          pair.$1,
          pair.$2,
        ]);
        // Simulate interrupted old two-key persistence: the atomic value wins.
        await prefs.setString('settings_default_lang_a', 'ko');
        await prefs.setString('settings_default_lang_b', 'ko');
        expect(await restore(), pair);
      },
    );
  }

  for (final saved in [null, 'not json', '["ko","ko"]', '["fr","es"]', '[]']) {
    test(
      'invalid or partial restored pair stays representable: $saved',
      () async {
        SharedPreferences.setMockInitialValues({
          'settings_default_lang_a': 'ko',
          'settings_default_lang_b': 'ko',
          'settings_default_pair_v2': ?saved,
        });
        expect(await restore(), ('fr', 'ko'));
        expect(await restore(), ('fr', 'ko'));
      },
    );
  }

  test(
    'early selection wins over restoration and concurrent writes restart whole',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings_default_lang_a': 'en',
        'settings_default_lang_b': 'ko',
      });
      final container = ProviderContainer();
      final notifier = container.read(defaultPairProvider.notifier);
      final first = notifier.set('ko', 'fr');
      final second = notifier.set('en', 'ko');
      expect(container.read(defaultPairProvider), ('en', 'ko'));
      await Future.wait([notifier.restored, first, second]);
      container.dispose();
      expect(await restore(), ('en', 'ko'));
    },
  );

  test(
    'rejects an unsupported guided pair before changing state or storage',
    () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(defaultPairProvider.notifier);
      await notifier.restored;
      await expectLater(notifier.set('ko', 'ko'), throwsArgumentError);
      await expectLater(notifier.set('fr', 'es'), throwsArgumentError);
      expect(container.read(defaultPairProvider), ('fr', 'ko'));
      expect(await restore(), ('fr', 'ko'));
    },
  );
}
