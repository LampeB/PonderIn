/// A writing course (Niveau 0): learn to read a new script by recognition,
/// letters first, then syllables, then words (design/map/niveau-0.md).
/// V1 ships the Korean hangul course without audio.
class ScriptCourse {
  const ScriptCourse({required this.lang, required this.clusters});

  final String lang;
  final List<ScriptCluster> clusters;

  ScriptCluster? cluster(String id) {
    for (final c in clusters) {
      if (c.id == id) return c;
    }
    return null;
  }

  factory ScriptCourse.fromJson(Map<String, dynamic> json) => ScriptCourse(
    lang: json['lang'] as String,
    clusters: [
      for (final c in (json['clusters'] as List).cast<Map<String, dynamic>>())
        ScriptCluster.fromJson(c),
    ],
  );
}

/// One group of letters learnt together (basic consonants, basic vowels…),
/// with the syllables and words that practise them.
class ScriptCluster {
  const ScriptCluster({
    required this.id,
    required this.titles,
    required this.intros,
    required this.letters,
    required this.syllables,
    required this.words,
  });

  final String id;
  final Map<String, String> titles;
  final Map<String, String> intros;
  final List<ScriptItem> letters;
  final List<ScriptItem> syllables;
  final List<ScriptItem> words;

  String title(String locale) => titles[locale] ?? titles['en'] ?? id;
  String intro(String locale) => intros[locale] ?? intros['en'] ?? '';

  factory ScriptCluster.fromJson(Map<String, dynamic> json) {
    List<ScriptItem> items(String key) => [
      for (final i
          in (json[key] as List? ?? const []).cast<Map<String, dynamic>>())
        ScriptItem.fromJson(i),
    ];
    Map<String, String> texts(String key) =>
        (json[key] as Map<String, dynamic>? ?? const {}).cast<String, String>();
    return ScriptCluster(
      id: json['id'] as String,
      titles: texts('title'),
      intros: texts('intro'),
      letters: items('letters'),
      syllables: items('syllables'),
      words: items('words'),
    );
  }
}

/// A letter, syllable or word with its romanisation (Revised Romanization
/// for Korean) and, for words, its meaning in the learner's language.
class ScriptItem {
  const ScriptItem({
    required this.glyph,
    required this.romanization,
    this.meanings = const {},
  });

  final String glyph;
  final String romanization;
  final Map<String, String> meanings;

  String? meaning(String locale) => meanings[locale] ?? meanings['en'];

  factory ScriptItem.fromJson(Map<String, dynamic> json) => ScriptItem(
    glyph: json['glyph'] as String,
    romanization: json['rr'] as String,
    meanings: (json['meaning'] as Map<String, dynamic>? ?? const {})
        .cast<String, String>(),
  );
}
