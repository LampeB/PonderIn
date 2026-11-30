import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _keyLangA = 'settings_default_lang_a';
const _keyLangB = 'settings_default_lang_b';
const _keyPair = 'settings_default_pair_v2';

/// Guided V1 directions (decision 2026-11-29,
/// docs/decisions/2026-11-29-v1-content-scope.md). Free-list creation keeps
/// its separate, generic pair.
const guidedLearningPairs = <(String, String)>[
  ('fr', 'ko'),
  ('en', 'ko'),
  ('ko', 'fr'),
  ('ko', 'en'),
  ('fr', 'en'),
  ('en', 'fr'),
];

/// The user's global learning pair — "je parle [a] / j'apprends [b]".
/// Selected explicitly in the header. Free-list creation has its own remembered
/// pair and never changes this guided-learning context.
final defaultPairProvider =
    NotifierProvider<DefaultPairNotifier, (String, String)>(
      DefaultPairNotifier.new,
    );

class DefaultPairNotifier extends Notifier<(String, String)> {
  Future<void>? _restoration;
  Future<void> _writes = Future.value();
  bool _selected = false;
  int _generation = 0;

  Future<void> get restored => _restoration ?? Future.value();

  @override
  (String, String) build() {
    _selected = false;
    final generation = ++_generation;
    ref.onDispose(() => _generation++);
    _restoration = _load(generation);
    return guidedLearningPairs.first;
  }

  Future<void> _load(int generation) async {
    final prefs = await SharedPreferences.getInstance();
    if (_selected || generation != _generation) return;
    var pair = guidedLearningPairs.first;
    final saved = prefs.get(_keyPair);
    if (saved is String) {
      try {
        final decoded = jsonDecode(saved);
        if (decoded is List && decoded.length == 2) {
          final candidate = (decoded[0], decoded[1]);
          if (guidedLearningPairs.contains(candidate)) {
            pair = (decoded[0] as String, decoded[1] as String);
          }
        }
      } on FormatException {
        // A malformed preference cannot become a seeding pair.
      }
    } else if (saved == null) {
      final legacy = (prefs.get(_keyLangA), prefs.get(_keyLangB));
      if (guidedLearningPairs.contains(legacy)) {
        pair = (legacy.$1 as String, legacy.$2 as String);
      }
    }
    state = pair;
    // Migrate or repair in one write. Old keys are no longer authoritative.
    if (saved != jsonEncode([pair.$1, pair.$2])) {
      await _persist(pair, generation);
    }
  }

  Future<void> set(String langA, String langB) async {
    final pair = (langA, langB);
    if (!guidedLearningPairs.contains(pair)) {
      throw ArgumentError.value(pair, 'pair', 'Unsupported guided pair');
    }
    _selected = true;
    state = pair;
    await _persist(pair, _generation);
  }

  Future<void> _persist((String, String) pair, int generation) {
    final write = _writes.catchError((Object _) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (generation != _generation) return;
      if (!await prefs.setString(_keyPair, jsonEncode([pair.$1, pair.$2]))) {
        throw StateError('Could not save guided learning pair');
      }
    });
    _writes = write;
    return write;
  }
}
