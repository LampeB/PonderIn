import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../navigation/shell_route_visibility.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/quiz/quiz_availability_provider.dart';
import '../../providers/quiz/quiz_history_provider.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../providers/quiz/session_choices_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/list_preview_sheet.dart';
import '../../widgets/pond_card.dart';
import 'session_setup.dart';

GoRoute vocabularySessionRoute() => GoRoute(
  path: '/start-session',
  builder: (_, state) {
    final query = state.uri.queryParameters;
    final listId = query['list'];
    return PrepareSessionScreen(
      pair: switch ((query['langA'], query['langB'])) {
        (final langA?, final langB?) => (langA, langB),
        _ => null,
      },
      source: listId != null
          ? (source: QuizSource.list, listId: listId)
          : query['source'] == 'due'
          ? dueSource
          : null,
    );
  },
);

/// Where a session of [pair] is prepared, on [source] or on the last one.
String prepareSessionLocation((String, String) pair, {SessionSource? source}) =>
    Uri(
      path: '/start-session',
      queryParameters: {
        'langA': pair.$1,
        'langB': pair.$2,
        if (source != null)
          if (source.source == QuizSource.list)
            'list': source.listId
          else
            'source': 'due',
      },
    ).toString();

/// The lists of [pair], in the order [lists] gives them.
Iterable<VocabularyList> listsOfPair(
  (String, String) pair,
  List<VocabularyList> lists,
) => lists.where((list) => (list.langA, list.langB) == pair && !list.isDeleted);

/// Prepare a vocabulary session (docs/design/charte-etang.md): one screen,
/// filled with the last choices. What it shows is what starts.
///
/// A lesson is a separate flow (`StartSessionScreen`).
class PrepareSessionScreen extends ConsumerStatefulWidget {
  const PrepareSessionScreen({super.key, this.pair, this.source});

  /// The pair to study, or null for the current one.
  final (String, String)? pair;

  /// What to study, or null for the last choice.
  final SessionSource? source;

  @override
  ConsumerState<PrepareSessionScreen> createState() =>
      _PrepareSessionScreenState();
}

class _PrepareSessionScreenState extends ConsumerState<PrepareSessionScreen> {
  /// Kept once found: a count that changes behind the learner does not change
  /// what they were about to study.
  late SessionSource? _source = widget.source;

  // The choices made here. Null: the last ones.
  QuizMode? _mode;
  QuizDirectionChoice? _direction;
  int? _count;

  /// A session is opening: a second tap opens no other.
  bool _starting = false;

  void _start(QuizArgs args, int count) {
    if (_starting) return;
    _starting = true;
    unawaited(
      ref.read(sessionChoicesProvider.notifier).remember(args, count: count),
    );
    context.push('/quiz', extra: args);
  }

  @override
  Widget build(BuildContext context) {
    final (String, String) pair = widget.pair ?? ref.watch(defaultPairProvider);
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        (ShellRouteVisibility.routeOf(context)?.isCurrent ?? true);
    if (!visible) _starting = false;

    final lists = ref.watch(myListsProvider);
    final choices = ref.watch(sessionChoicesProvider).valueOrNull;
    final (source, reading) = choices == null
        ? (null, null)
        : _findSource(pair, lists, choices);
    final mode = _mode ?? choices?.mode;
    final direction = _direction ?? choices?.direction;
    final count = _count ?? choices?.count;

    return SessionSetup(
      pair: pair,
      cards: [
        SessionSourceCard(
          label: 'prepare.source'.tr(),
          name: _sourceName(source, pair, lists) ?? 'prepare.source_title'.tr(),
          reading: reading,
          onTap: () => _pickSource(pair, source),
        ),
        SessionModeCard(
          selected: mode,
          onSelected: (choice) => setState(() => _mode = choice),
        ),
        PondCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SessionCountChoices(
                selected: count,
                onSelected: (choice) => setState(() => _count = choice),
              ),
              const SizedBox(height: 16),
              SetupHeading('prepare.direction'.tr()),
              for (final choice in const [
                QuizDirectionChoice.both,
                QuizDirectionChoice.frToKo,
                QuizDirectionChoice.koToFr,
              ])
                PondChoice(
                  key: ValueKey(WidgetKeys.startDirection(choice.name)),
                  label: _directionName(pair, choice),
                  selected: direction == choice,
                  onTap: () => setState(() => _direction = choice),
                ),
            ],
          ),
        ),
      ],
      footer:
          source == null || mode == null || direction == null || count == null
          ? const SessionStartButton()
          : _startSession(pair, source, mode, direction, count, visible),
    );
  }

  /// What to study and, while it is not known, the reading that stands in for
  /// it. Neither when there is no list.
  (SessionSource?, Widget?) _findSource(
    (String, String) pair,
    AsyncValue<List<VocabularyList>> lists,
    SessionChoices choices,
  ) {
    final known = lists.isLoading || lists.hasError
        ? null
        : listsOfPair(pair, lists.requireValue).toList();
    // A list read as absent is gone; one not read yet may still be there.
    bool gone(SessionSource source) =>
        source.source == QuizSource.list &&
        known != null &&
        !known.any((list) => list.id == source.listId);

    if (_source case final source? when !gone(source)) return (source, null);
    _source = null;
    final last = choices.sourceFor(pair);
    if (last != null && last != dueSource && !gone(last)) {
      if (last.source == QuizSource.list && known == null) {
        return (null, _listsReading(lists));
      }
      return (_source = last, null);
    }
    final due = ref.watch(dueCountForPairProvider(pair));
    if (due.isLoading || due.hasError) {
      return (
        null,
        PondReading(
          loading: due.isLoading,
          message:
              (due.isLoading ? 'v3.review_due_loading' : 'v3.review_due_error')
                  .tr(),
          retryKey: const ValueKey(WidgetKeys.reviewDueRetry),
          onRetry: () => ref.invalidate(dueCountForPairProvider(pair)),
        ),
      );
    }
    if (due.requireValue > 0) return (_source = dueSource, null);
    if (known == null) return (null, _listsReading(lists));
    final recent = ref.watch(recentlyStudiedListIdsProvider);
    if (recent.isLoading) return (null, null);
    final list = orderByRecentStudy(
      known,
      (list) => list.id,
      recent.valueOrNull,
    ).firstOrNull;
    return list == null
        ? (null, null)
        : (_source = (source: QuizSource.list, listId: list.id), null);
  }

  Widget _listsReading(AsyncValue<Object?> lists) => PondReading(
    loading: lists.isLoading,
    message: (lists.isLoading ? 'v3.lists_loading' : 'v3.lists_error').tr(),
    retryKey: const ValueKey(WidgetKeys.homeListsRetry),
    onRetry: () => ref.invalidate(myListsProvider),
  );

  String? _sourceName(
    SessionSource? source,
    (String, String) pair,
    AsyncValue<List<VocabularyList>> lists,
  ) => switch (source?.source) {
    null =>
      lists.hasValue && listsOfPair(pair, lists.requireValue).isEmpty
          ? 'start_session.empty_lists'.tr()
          : null,
    QuizSource.list =>
      lists.valueOrNull
          ?.where((list) => list.id == source!.listId)
          .firstOrNull
          ?.name,
    QuizSource.inProgress => 'start_session.smart_in_progress'.tr(),
    _ => 'start_session.smart_due'.tr(),
  };

  Future<void> _pickSource(
    (String, String) pair,
    SessionSource? current,
  ) async {
    final picked = await showPondSheet<SessionSource>(
      context,
      title: 'prepare.source_title'.tr(),
      builder: (_) => _SourceChoices(pair: pair, selected: current),
    );
    if (picked != null && mounted) setState(() => _source = picked);
  }

  Widget _startSession(
    (String, String) pair,
    SessionSource source,
    QuizMode mode,
    QuizDirectionChoice direction,
    int count,
    bool visible,
  ) {
    final cards = quizAvailabilityProvider((
      pair: pair,
      source: source.source,
      direction: direction,
      listId: source.listId,
    ));
    // Nothing is counted while another screen covers this one.
    final available = visible ? ref.watch(cards) : const AsyncLoading<int>();
    if (available.isLoading) return const SessionStartButton();
    if (available.hasError) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PondReading(
            loading: false,
            message: 'common.error'.tr(),
            onWater: true,
            retryKey: const ValueKey(WidgetKeys.startCountRetry),
            onRetry: () => ref.invalidate(cards),
          ),
          const SessionStartButton(),
        ],
      );
    }
    final limit = math.min(available.requireValue, count);
    if (limit == 0) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              'quiz.no_cards_available'.tr(),
              style: PondText.body.copyWith(
                color: PondPalette.of(context).onWater,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const SessionStartButton(),
        ],
      );
    }
    return SessionStartButton(
      cards: limit,
      onPressed: () => _start(
        QuizArgs(
          source: source.source,
          listId: source.listId,
          mode: mode,
          direction: direction,
          cardLimit: limit,
          distinctCardsOnly: true,
          langA: pair.$1,
          langB: pair.$2,
        ),
        count,
      ),
    );
  }

  static String _directionName(
    (String, String) pair,
    QuizDirectionChoice direction,
  ) {
    final (a, b) = (
      Languages.displayName(pair.$1),
      Languages.displayName(pair.$2),
    );
    return switch (direction) {
      QuizDirectionChoice.both => 'quiz_setup.dir_both_sub'.tr(),
      QuizDirectionChoice.frToKo => '$a → $b',
      QuizDirectionChoice.koToFr => '$b → $a',
    };
  }
}

/// The sheet that chooses what to study. The study history is read only while
/// it is open.
class _SourceChoices extends ConsumerWidget {
  const _SourceChoices({required this.pair, required this.selected});

  final (String, String) pair;
  final SessionSource? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = ref.watch(dueCountForPairProvider(pair));
    final lists = ref.watch(myListsProvider);
    final history = ref.watch(studiedListIdsProvider);
    final studied = history.isLoading || history.hasError
        ? null
        : history.requireValue;
    // By name: a list does not move between a glance and a tap.
    final own = listsOfPair(pair, lists.valueOrNull ?? const []).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    Widget choice(
      String key,
      SessionSource source,
      String label, [
      String? hint,
    ]) => PondChoice(
      key: ValueKey(key),
      label: label,
      hint: hint,
      selected: source == selected,
      onTap: () => Navigator.pop(context, source),
    );
    Widget listChoice(VocabularyList list) => Row(
      children: [
        Expanded(
          child: choice(WidgetKeys.startList(list.id), (
            source: QuizSource.list,
            listId: list.id,
          ), list.name),
        ),
        IconButton(
          tooltip: 'free_practice.list_preview'.tr(
            namedArgs: {'name': list.name},
          ),
          color: PondPalette.inkSecondary,
          onPressed: () => showListPreviewSheet(context, list),
          icon: const Icon(Icons.visibility_outlined),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        choice(
          WidgetKeys.startSmart('due'),
          dueSource,
          'start_session.smart_due'.tr(),
          due.isLoading
              ? 'v3.review_due_loading'.tr()
              : due.hasError
              ? 'v3.review_due_error'.tr()
              : (due.requireValue == 1 ? 'v3.words_due_one' : 'v3.words_due')
                    .tr(namedArgs: {'count': '${due.requireValue}'}),
        ),
        choice(
          WidgetKeys.startSmart('inprogress'),
          inProgressSource,
          'start_session.smart_in_progress'.tr(),
        ),
        if (lists.isLoading || lists.hasError)
          PondReading(
            loading: lists.isLoading,
            message: (lists.isLoading ? 'v3.lists_loading' : 'v3.lists_error')
                .tr(),
            onRetry: () => ref.invalidate(myListsProvider),
          ),
        if (studied == null && own.isNotEmpty) ...[
          const SizedBox(height: 16),
          PondReading(
            loading: history.isLoading,
            message:
                (history.isLoading
                        ? 'free_practice.study_loading'
                        : 'free_practice.study_error')
                    .tr(),
            retryKey: const ValueKey(WidgetKeys.startStudiedRetry),
            onRetry: () => ref.invalidate(studiedListIdsProvider),
          ),
          for (final list in own) listChoice(list),
        ],
        if (studied != null)
          for (final group in [true, false])
            if (own.where((list) => studied.contains(list.id) == group).toList()
                case final lists when lists.isNotEmpty) ...[
              const SizedBox(height: 16),
              SetupHeading(
                (group
                        ? 'start_session.group_studying'
                        : 'start_session.group_not_studied')
                    .tr(),
                key: ValueKey(WidgetKeys.startStudyGroup(group)),
              ),
              for (final list in lists) listChoice(list),
            ],
      ],
    );
  }
}
