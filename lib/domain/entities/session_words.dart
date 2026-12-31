import 'dart:convert';

/// A word of a finished session: in the studied language, then in the other.
typedef SessionWord = ({String target, String base});

typedef SessionWords = ({List<SessionWord> toStudy, List<SessionWord> known});

/// [words] as kept in the history.
String encodeSessionWords(SessionWords words) {
  List<List<String>> pairs(List<SessionWord> words) => [
    for (final word in words) [word.target, word.base],
  ];
  return jsonEncode({
    'toStudy': pairs(words.toStudy),
    'known': pairs(words.known),
  });
}

/// The words kept in the history, or null when there are none to read.
SessionWords? decodeSessionWords(String? saved) {
  if (saved == null) return null;
  List<SessionWord> words(Object? pairs) => [
    for (final pair in pairs! as List<Object?>)
      if (pair case [final String target, final String base])
        (target: target, base: base),
  ];
  try {
    final json = jsonDecode(saved) as Map<String, Object?>;
    return (toStudy: words(json['toStudy']), known: words(json['known']));
  } catch (_) {
    return null;
  }
}
