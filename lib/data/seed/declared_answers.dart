import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'seed_catalog.dart';

/// Declared answer variants of the starter catalogue (V1-09).
///
/// A seed word may list `accept` forms: answers that mean the same thing
/// ("hi" for "hello", "예" for "네"). They widen what a quiz accepts for a
/// starter concept without becoming study cards. A word the learner edited
/// no longer matches its seed text and so loses the seed's variants.
class DeclaredAnswers {
  DeclaredAnswers([AssetBundle? bundle]) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final _layers = <String, SeedLanguageLayer?>{};

  /// The declared variants of [word], the [lang] form of seed concept
  /// [seedId]. Empty when the concept, the word or the layer is unknown.
  Future<List<String>> forWord({
    required String? seedId,
    required String lang,
    required String word,
  }) async {
    if (seedId == null) return const [];
    // Loaded layers are kept as values, not futures: a session reads them
    // many times and a cached value needs no further asynchronous step.
    if (!_layers.containsKey(lang)) {
      SeedLanguageLayer? loaded;
      try {
        loaded = await SeedLanguageLayer.load(_bundle, lang);
      } catch (_) {
        loaded = null;
      }
      _layers[lang] = loaded;
    }
    final layer = _layers[lang];
    for (final seedWord in layer?.entries[seedId]?.words ?? const []) {
      if (seedWord.word == word) return seedWord.accept;
    }
    return const [];
  }
}
