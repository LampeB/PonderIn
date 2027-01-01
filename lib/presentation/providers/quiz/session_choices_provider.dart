import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import 'quiz_provider.dart';

const _key = 'session_choices';

/// Cards of a session until the learner chooses another number.
const defaultSessionCount = int.fromEnvironment(
  'TEST_CARD_LIMIT',
  defaultValue: 20,
);

/// The numbers of cards to choose from.
const sessionCounts = [10, 20, 50, 100];

/// What a vocabulary session studies: a list, or the due or started cards of
/// every list ([listId] is null).
typedef SessionSource = ({QuizSource source, String? listId});

const dueSource = (source: QuizSource.allDue, listId: null);
const inProgressSource = (source: QuizSource.inProgress, listId: null);

/// The last choices made for a vocabulary session.
@immutable
class SessionChoices {
  const SessionChoices({
    this.mode = QuizMode.flashcard,
    this.direction = QuizDirectionChoice.both,
    this.count = defaultSessionCount,
    this.sources = const {},
  });

  /// A value that cannot be read gives its first choice back, alone.
  factory SessionChoices.decode(String saved) {
    final Object? json;
    try {
      json = jsonDecode(saved);
    } on FormatException {
      return const SessionChoices();
    }
    if (json is! Map) return const SessionChoices();
    const first = SessionChoices();
    final count = json['count'];
    final sources = json['sources'];
    return SessionChoices(
      mode: QuizMode.values.asNameMap()[json['mode']] ?? first.mode,
      direction:
          QuizDirectionChoice.values.asNameMap()[json['direction']] ??
          first.direction,
      count: count is int && count > 0 ? count : first.count,
      sources: {
        if (sources is Map)
          for (final MapEntry(:key, :value) in sources.entries)
            if (key is String && value is String) key: value,
      },
    );
  }

  final QuizMode mode;
  final QuizDirectionChoice direction;
  final int count;

  /// By language pair ("fr>ko"): `due`, `inProgress` or `list:<id>`.
  final Map<String, String> sources;

  static const _due = 'due';
  static const _inProgress = 'inProgress';
  static const _list = 'list:';

  static String _pairKey((String, String) pair) => '${pair.$1}>${pair.$2}';

  /// The last source prepared in [pair], or null before the first one.
  SessionSource? sourceFor((String, String) pair) =>
      switch (sources[_pairKey(pair)]) {
        _due => dueSource,
        _inProgress => inProgressSource,
        final saved? when saved.startsWith(_list) => (
          source: QuizSource.list,
          listId: saved.substring(_list.length),
        ),
        _ => null,
      };

  SessionChoices _with(QuizArgs args, int count) => SessionChoices(
    mode: args.mode,
    direction: args.direction,
    count: count,
    sources: {
      ...sources,
      _pairKey((args.langA, args.langB)): switch (args.source) {
        QuizSource.inProgress => _inProgress,
        QuizSource.list => '$_list${args.listId}',
        _ => _due,
      },
    },
  );

  SessionChoices _withMode(QuizMode mode) => SessionChoices(
    mode: mode,
    direction: direction,
    count: count,
    sources: sources,
  );

  String encode() => jsonEncode({
    'mode': mode.name,
    'direction': direction.name,
    'count': count,
    'sources': sources,
  });
}

/// Kept on the phone. It is a convenience: a phone that cannot read or write
/// it never stops a session.
final sessionChoicesProvider =
    AsyncNotifierProvider<SessionChoicesNotifier, SessionChoices>(
      SessionChoicesNotifier.new,
    );

class SessionChoicesNotifier extends AsyncNotifier<SessionChoices> {
  @override
  Future<SessionChoices> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.get(_key);
      return saved is String
          ? SessionChoices.decode(saved)
          : const SessionChoices();
    } catch (error) {
      debugPrint('The last session choices could not be read: $error');
      return const SessionChoices();
    }
  }

  /// A session started in [mode], from any screen.
  Future<void> rememberMode(QuizMode mode) =>
      _update((choices) => choices._withMode(mode));

  /// A session prepared with [args]. [count] is the number chosen, which the
  /// cards available may not reach.
  Future<void> remember(QuizArgs args, {required int count}) =>
      _update((choices) => choices._with(args, count));

  Future<void> _update(SessionChoices Function(SessionChoices) change) async {
    await future;
    final next = change(state.requireValue);
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, next.encode());
    } catch (error) {
      debugPrint('The last session choices could not be saved: $error');
    }
  }
}
