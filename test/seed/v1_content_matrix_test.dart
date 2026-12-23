import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;
import 'package:ponderin/core/utils/answer_validator.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart'
    show guidedLearningPairs;

/// V1 content gate (decision 2026-11-29,
/// docs/decisions/2026-11-29-v1-content-scope.md).
///
/// 1. **Direction matrix** — for each of the six V1 directions, the content a
///    learner meets must exist in the base (explanation) language, and every
///    rule's lesson must hold at least one well-formed fixed quick check. Missing
///    items are listed in `test/seed/v1_known_gaps.json`. That file is a
///    RATCHET: a new gap fails, and a gap that has been filled fails too until
///    it is removed from the file, so the list can only shrink.
///    With `--dart-define=V1_RELEASE_GATE=true` the list must be empty.
/// 2. **Text hygiene** — every shipped seed and UI string is NFC-normalised
///    and has no double spaces; seed strings also have no outer whitespace.
/// 3. **Interface parity** — fr, en and ko UI translations carry the same keys.
/// 4. **Declared answer variants** — every `accept` form of a seed word is a
///    new answer once normalised, and no declared form also answers another
///    concept of the same list.
/// 5. **Review manifest** — `docs/reviews/content/manifest.json` follows the
///    cross-review contract (two different models per reviewed unit).
/// 6. **Reviewed texts** — `docs/reviews/content/reviewed-texts.json` holds the
///    fingerprint of every V1 content text as it was cross-reviewed: a new or
///    changed text fails until it has been reviewed again.
void main() {
  const releaseGate = bool.fromEnvironment('V1_RELEASE_GATE');

  /// The six V1 directions as (base, target): "je parle base, j'apprends target".
  const v1Directions = <(String, String)>[
    ('fr', 'ko'),
    ('en', 'ko'),
    ('ko', 'fr'),
    ('ko', 'en'),
    ('fr', 'en'),
    ('en', 'fr'),
  ];

  Map<String, dynamic> readJson(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  final registry = readJson('assets/seed/vocab/registry.json');
  final lists = (registry['lists'] as List).cast<Map<String, dynamic>>();

  Map<String, dynamic> layer(String lang) =>
      readJson('assets/seed/vocab/lang/$lang.json')['entries']
          as Map<String, dynamic>;

  List<Map<String, dynamic>> rules(String lang) =>
      (readJson('assets/seed/grammar/$lang/rules.json')['rules'] as List)
          .map(
            (r) => (r as Map<String, dynamic>)['rule'] as Map<String, dynamic>,
          )
          .toList();

  bool hasText(Object? localized, String locale) {
    if (localized is! Map) return false;
    final v = localized[locale];
    return v is String && v.trim().isNotEmpty;
  }

  List<String> currentGaps() {
    final gaps = <String>[];
    for (final (base, target) in v1Directions) {
      final dir = '$base->$target';
      if (!guidedLearningPairs.contains((base, target))) {
        gaps.add('$dir not-offered');
      }

      final targetLayer = layer(target);
      final baseLayer = layer(base);
      for (final list in lists) {
        final scoped = (list['target_langs'] as List?)?.cast<String>();
        if (scoped != null && !scoped.contains(target)) continue;
        for (final id in (list['concepts'] as List).cast<String>()) {
          final t = targetLayer[id] as Map<String, dynamic>?;
          final b = baseLayer[id] as Map<String, dynamic>?;
          final ok =
              (t?['example'] as String?)?.trim().isNotEmpty == true &&
              (b?['example'] as String?)?.trim().isNotEmpty == true;
          if (!ok) gaps.add('$dir example $id');
          // A teaching note, when there is one, must be readable in the base.
          final notes = t?['notes'] as Map<String, dynamic>?;
          if (notes != null && !hasText(notes, base)) {
            gaps.add('$dir note $id');
          }
        }
      }

      for (final rule in rules(target)) {
        final id = rule['id'] as String;
        for (final field in const ['title', 'description', 'explanation']) {
          if (!hasText(rule[field], base)) {
            gaps.add('$dir grammar-text $id $field');
          }
        }
        final examples = (rule['worked_examples'] as List? ?? const [])
            .cast<Map>();
        if (examples.any((e) => !hasText(e['translations'], base))) {
          gaps.add('$dir grammar-text $id worked_examples');
        }
        final pages = (rule['lesson_pages'] as List? ?? const []).cast<Map>();
        // A lesson is complete with at least one fixed quick check (decision
        // 2026-11-29: fixed authored exercises). A check names 2+ target
        // choices, the index of the right one and a base-language feedback.
        bool checkOk(Map p) {
          final choices = p['choices'];
          final answer = p['answer'];
          return choices is List &&
              choices.length >= 2 &&
              choices.every((c) => c is String && c.trim().isNotEmpty) &&
              choices.toSet().length == choices.length &&
              answer is int &&
              answer >= 0 &&
              answer < choices.length &&
              hasText(p['feedback'], base);
        }

        final pagesOk =
            pages.isNotEmpty &&
            pages.any((p) => p['type'] == 'check') &&
            pages.every((p) {
              if (!hasText(p['text'], base)) return false;
              if (p['type'] == 'check' && !checkOk(p)) return false;
              final ex = p['example'];
              if (ex is! Map) return true;
              return hasText(ex['translations'], base) &&
                  (ex['detail'] == null || hasText(ex['detail'], base));
            });
        if (!pagesOk) gaps.add('$dir lesson-pages $id');
      }
    }
    return gaps..sort();
  }

  test('V1 direction matrix only shrinks (ratchet on known gaps)', () {
    final known =
        ((jsonDecode(File('test/seed/v1_known_gaps.json').readAsStringSync())
                    as Map<String, dynamic>)['gaps']
                as List)
            .cast<String>()
            .toSet();
    final current = currentGaps().toSet();

    final introduced = current.difference(known).toList()..sort();
    final filled = known.difference(current).toList()..sort();
    final snapshot = const JsonEncoder.withIndent(
      '  ',
    ).convert({'gaps': current.toList()..sort()});

    expect(
      introduced,
      isEmpty,
      reason:
          'New V1 content gaps. Complete the content in the base '
          'language instead of listing it as known. Current list:\n$snapshot',
    );
    expect(
      filled,
      isEmpty,
      reason:
          'These gaps are now filled: remove them from '
          'test/seed/v1_known_gaps.json. Current list:\n$snapshot',
    );
    if (releaseGate) {
      expect(
        current,
        isEmpty,
        reason: 'V1 release gate: every direction must be complete.',
      );
    }
  });

  test('declared answer variants are new and unambiguous', () {
    final problems = <String>[];
    for (final lang in ['fr', 'en', 'ko', 'es', 'de', 'it']) {
      final entries = layer(lang);
      Set<String> keys(String id, {required bool withAccept}) => {
        for (final w
            in ((entries[id] as Map?)?['words'] as List? ?? const [])
                .cast<Map<String, dynamic>>()) ...[
          for (final form in AnswerValidator.typedForms(w['word'] as String))
            AnswerValidator.typedKey(form),
          if (withAccept)
            for (final a in (w['accept'] as List? ?? const []))
              for (final form in AnswerValidator.typedForms('$a'))
                AnswerValidator.typedKey(form),
        ],
      };

      for (final MapEntry(key: id, value: e) in entries.entries) {
        for (final w
            in ((e as Map)['words'] as List).cast<Map<String, dynamic>>()) {
          final accept = w['accept'];
          if (accept == null) continue;
          if (accept is! List || accept.isEmpty) {
            problems.add('$lang $id: accept must be a non-empty list');
            continue;
          }
          final own = keys(id, withAccept: false);
          final seen = <String>{};
          for (final a in accept) {
            final key = a is String ? AnswerValidator.typedKey(a) : '';
            if (key.isEmpty) {
              problems.add('$lang $id: empty accept form');
            } else if (own.contains(key)) {
              problems.add('$lang $id: "$a" is already accepted as the word');
            } else if (!seen.add(key)) {
              problems.add('$lang $id: "$a" is declared twice');
            }
          }
        }
      }

      // A declared form must not answer another concept of the same list.
      // Homonyms the curriculum already pairs (the two "au revoir") stay.
      for (final list in lists) {
        final ids = (list['concepts'] as List).cast<String>();
        for (final id in ids) {
          final declared = keys(
            id,
            withAccept: true,
          ).difference(keys(id, withAccept: false));
          for (final other in ids) {
            if (other == id) continue;
            for (final key in declared.intersection(
              keys(other, withAccept: true),
            )) {
              problems.add(
                '$lang ${list['id']}: "$key" answers both $id and $other',
              );
            }
          }
        }
      }
    }
    expect(problems, isEmpty);
  });

  group('text hygiene of shipped strings', () {
    Iterable<(String, String)> strings(Object? node, String path) sync* {
      if (node is String) {
        yield (path, node);
      } else if (node is Map) {
        for (final e in node.entries) {
          yield* strings(e.value, '$path.${e.key}');
        }
      } else if (node is List) {
        for (var i = 0; i < node.length; i++) {
          yield* strings(node[i], '$path[$i]');
        }
      }
    }

    final files = [
      'assets/seed/vocab/registry.json',
      ...Directory(
        'assets/seed/vocab/lang',
      ).listSync().whereType<File>().map((f) => f.path),
      ...Directory('assets/seed/grammar')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => f.path),
      ...Directory(
        'assets/translations',
      ).listSync().whereType<File>().map((f) => f.path),
    ]..sort();

    for (final path in files) {
      test(path, () {
        final problems = <String>[];
        for (final (where, s) in strings(readJson(path), r'$')) {
          if (unorm.nfc(s) != s) problems.add('$where is not NFC');
          // UI prefixes such as "Réponse : " end with a deliberate space.
          final isUi = path.startsWith('assets/translations/');
          if (!isUi && s != s.trim()) {
            problems.add('$where has outer whitespace');
          }
          if (s.contains('  ')) problems.add('$where has a double space');
        }
        expect(problems, isEmpty);
      });
    }
  });

  test('fr, en and ko interfaces carry the same translation keys', () {
    Set<String> keys(Object? node, [String prefix = '']) => {
      if (node is Map)
        for (final e in node.entries)
          ...(e.value is Map
              ? keys(e.value, '$prefix${e.key}.')
              : {'$prefix${e.key}'}),
    };
    final fr = keys(readJson('assets/translations/fr.json'));
    for (final lang in const ['en', 'ko']) {
      final other = keys(readJson('assets/translations/$lang.json'));
      expect(other.difference(fr), isEmpty, reason: '$lang has keys fr lacks');
      expect(fr.difference(other), isEmpty, reason: '$lang lacks keys of fr');
    }
  });

  test('content review manifest follows the cross-review contract', () {
    const models = {'claude', 'codex'};
    const statuses = {'draft', 'reviewed', 'disputed'};
    final manifest = readJson('docs/reviews/content/manifest.json');
    expect(manifest['version'], 1);
    final units = (manifest['units'] as List).cast<Map<String, dynamic>>();
    final ids = units.map((u) => u['id']).toList();
    expect(ids.toSet().length, ids.length, reason: 'unit ids must be unique');
    for (final u in units) {
      final id = u['id'];
      expect(statuses, contains(u['status']), reason: '$id status');
      expect(models, contains(u['author']), reason: '$id author');
      expect((u['scope'] as List?)?.isNotEmpty, isTrue, reason: '$id scope');
      if (u['status'] == 'draft') continue;
      expect(models, contains(u['reviewer']), reason: '$id reviewer');
      expect(
        u['reviewer'],
        isNot(u['author']),
        reason: '$id must be reviewed by the other model',
      );
      expect(
        (u['references'] as List?)?.isNotEmpty,
        isTrue,
        reason: '$id must cite its reference curriculum',
      );
      final report = u['report'] as String?;
      expect(
        report != null && File(report).existsSync(),
        isTrue,
        reason: '$id report file must exist',
      );
    }
  });

  /// Every V1 content text in French, English and Korean, by id. The three
  /// languages of a text share one entry: changing one side of a translation
  /// asks for a new review of the whole. The other languages are not in V1.
  Map<String, Object?> contentTexts() {
    const locales = {'fr', 'en', 'ko'};
    const otherLocales = {'de', 'es', 'it', 'ja'};
    // Only a map that holds a V1 language is a localized text: elsewhere,
    // « es » or « it » can be a word.
    Object? v1Only(Object? node) => switch (node) {
      Map() => {
        for (final e in node.entries)
          if (!otherLocales.contains(e.key) || !node.keys.any(locales.contains))
            e.key as String: v1Only(e.value),
      },
      List() => [for (final e in node) v1Only(e)],
      _ => node,
    };

    final texts = <String, Object?>{};
    final layers = {for (final lang in locales) lang: layer(lang)};
    for (final id in layers.values.expand((l) => l.keys).toSet()) {
      texts['vocab/$id'] = v1Only({
        for (final MapEntry(key: lang, value: entries) in layers.entries)
          lang: entries[id],
      });
    }
    // Everything else in a rule reaches the learner or grades the answers, so
    // a field added later is covered without a change here.
    const notShown = {
      'id',
      'prerequisite_lists',
      'min_known_words',
      'applies_to_categories',
      'test_vectors',
    };
    for (final lang in locales) {
      for (final rule in rules(lang)) {
        texts['grammar/$lang/${rule['id']}'] = v1Only({
          for (final MapEntry(key: field, :value) in rule.entries)
            if (!notShown.contains(field)) field: value,
        });
      }
    }
    final clusters = readJson('assets/seed/script/ko.json')['clusters'] as List;
    for (final cluster in clusters.cast<Map<String, dynamic>>()) {
      texts['script/${cluster['id']}'] = v1Only(cluster);
    }
    // List names, drill instructions and the Level 0 course live with the
    // interface texts.
    const sections = {'seed', 'grammar', 'script'};
    final ui = {
      for (final lang in locales)
        lang: readJson('assets/translations/$lang.json'),
    };
    for (final key in ui.values.expand((t) => t.keys).toSet()) {
      if (!sections.contains(key.split('.').first)) continue;
      texts['ui/$key'] = {
        for (final MapEntry(key: lang, value: t) in ui.entries) lang: t[key],
      };
    }
    return texts;
  }

  /// Same text, same fingerprint, whatever the order of the JSON keys.
  String fingerprint(Object? text) {
    Object? sorted(Object? node) => switch (node) {
      Map() => {
        for (final key in node.keys.cast<String>().toList()..sort())
          key: sorted(node[key]),
      },
      List() => [for (final e in node) sorted(e)],
      _ => node,
    };
    return sha256.convert(utf8.encode(jsonEncode(sorted(text)))).toString();
  }

  /// What separates the shipped [texts] from the [reviewed] fingerprints.
  List<String> reviewProblems(
    Map<String, Object?> texts,
    Map<String, String> reviewed,
  ) => [
    for (final MapEntry(key: id, value: text) in texts.entries)
      if (reviewed[id] == null)
        '$id was never cross-reviewed (${fingerprint(text)})'
      else if (reviewed[id] != fingerprint(text))
        '$id changed since its cross-review (${fingerprint(text)})',
    for (final id in reviewed.keys)
      if (!texts.containsKey(id)) '$id no longer exists: remove its line',
  ]..sort();

  test('every V1 content text was cross-reviewed in its current wording', () {
    final units = {
      for (final u
          in (readJson('docs/reviews/content/manifest.json')['units'] as List)
              .cast<Map<String, dynamic>>())
        u['id']: u['status'],
    };
    final ledger = readJson('docs/reviews/content/reviewed-texts.json');
    expect(ledger['version'], 1);
    final reviewed = <String, String>{};
    for (final MapEntry(key: unit, value: lines)
        in (ledger['units'] as Map<String, dynamic>).entries) {
      expect(units[unit], 'reviewed', reason: '$unit in the review manifest');
      for (final MapEntry(key: id, value: hash)
          in (lines as Map<String, dynamic>).entries) {
        expect(reviewed, isNot(contains(id)), reason: '$id is listed twice');
        reviewed[id] = hash as String;
      }
    }

    final problems = reviewProblems(contentTexts(), reviewed);
    expect(
      problems,
      isEmpty,
      reason:
          'Have the other model review these texts, then record the '
          'fingerprint in parentheses in '
          'docs/reviews/content/reviewed-texts.json (see '
          'docs/seed-content-authoring.md):\n${problems.join('\n')}',
    );
  });

  test('a new, changed or removed text shows as not reviewed', () {
    final texts = contentTexts();
    final reviewed = {
      for (final e in texts.entries) e.key: fingerprint(e.value),
    };
    expect(reviewProblems(texts, reviewed), isEmpty);

    final entry = jsonDecode(jsonEncode(texts['vocab/bonjour'])) as Map;
    (entry['ko'] as Map)['example'] = '안녕히 가세요, 선생님!';
    final prompt = {
      ...texts['ui/script.prompt_read'] as Map<String, dynamic>,
      'ko': '이 단어는 무엇입니까?',
    };
    const plural = 'grammar/en/en-plural-s-es';
    final rule = jsonDecode(jsonEncode(texts[plural])) as Map;
    (rule['mechanics'] as Map)['irregulars'] = {'photo': 'photoes'};
    final problems = reviewProblems(
      {
        ...texts,
        'vocab/bonjour': entry,
        'vocab/new-word': entry,
        plural: rule,
        'ui/script.prompt_read': prompt,
      }..remove('script/basic-vowels'),
      reviewed,
    );
    expect(problems, [
      startsWith('$plural changed since its cross-review'),
      startsWith('script/basic-vowels no longer exists'),
      startsWith('ui/script.prompt_read changed since its cross-review'),
      startsWith('vocab/bonjour changed since its cross-review'),
      startsWith('vocab/new-word was never cross-reviewed'),
    ]);
  });
}
