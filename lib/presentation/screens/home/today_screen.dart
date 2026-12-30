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
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../navigation/shell_route_visibility.dart';
import '../../providers/grammar/grammar_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/quiz/quiz_availability_provider.dart';
import '../../providers/quiz/quiz_history_provider.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../providers/quiz/session_choices_provider.dart';
import '../../providers/quiz/streak_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/quiz_mode_label.dart';
import '../../widgets/scroll_affordance.dart';
import '../quiz/prepare_session_screen.dart' show prepareSessionLocation;

/// Minutes a session of [cards] takes, at 25 s a card.
int sessionMinutes(int cards) => (cards * 25 / 60).ceil();

/// Today (docs/design/charte-etang.md): one large card that starts a session
/// in one tap, the current lesson, and the way to another activity.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  /// A session is opening: a second tap opens no other.
  bool _starting = false;

  /// What was last shown, kept while a sheet or another screen covers this one:
  /// nothing is counted then.
  Widget? _card;
  ({int known, int total})? _known;

  Future<void> _start(
    (String, String) pair,
    SessionSource source,
    int cards,
  ) async {
    if (_starting) return;
    _starting = true;
    final choices = await ref.read(sessionChoicesProvider.future);
    if (!mounted) return;
    unawaited(
      context.push(
        '/quiz',
        extra: QuizArgs(
          source: source.source,
          listId: source.listId,
          mode: choices.mode,
          direction: QuizDirectionChoice.both,
          cardLimit: cards,
          distinctCardsOnly: true,
          langA: pair.$1,
          langB: pair.$2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pair = ref.watch(defaultPairProvider);
    final palette = PondPalette.of(context);
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        (ShellRouteVisibility.routeOf(context)?.isCurrent ?? true);
    if (visible) {
      _card = _session(pair);
      _known = ref.watch(knownWordsProvider(pair)).valueOrNull;
    } else {
      _starting = false;
    }
    final known = _known;
    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenHome),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ScrollAffordance(
            hint: 'v3.scroll_hint'.tr(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(pair: pair),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'today.greeting'.tr(),
                      style: PondText.display.copyWith(color: palette.onWater),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                PondCard(tilted: true, child: _card ?? const SizedBox()),
                const SizedBox(height: 24),
                _CurrentLesson(lang: pair.$2),
                const SizedBox(height: 8),
                PondRow(
                  key: const ValueKey(WidgetKeys.todayOther),
                  onTap: () => context.push(prepareSessionLocation(pair)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'today.other_activity'.tr(),
                          style: PondText.body.copyWith(color: palette.onWater),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const PondArrow(),
                    ],
                  ),
                ),
                if (known != null && known.total > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      (known.known == 1
                              ? 'today.known_words_one'
                              : 'today.known_words')
                          .tr(
                            namedArgs: {
                              'known': '${known.known}',
                              'total': '${known.total}',
                            },
                          ),
                      style: PondText.body.copyWith(color: palette.onWater),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The large card: the due cards of every list, or else the list studied
  /// last.
  Widget _session((String, String) pair) {
    final due = ref.watch(dueCountForPairProvider(pair));
    if (due.isLoading || !due.hasValue || due.hasError) {
      return _SessionCard(
        pair: pair,
        reading: PondReading(
          loading: due.isLoading,
          message:
              (due.isLoading ? 'v3.review_due_loading' : 'v3.review_due_error')
                  .tr(),
          retryKey: const ValueKey(WidgetKeys.reviewDueRetry),
          onRetry: () => ref.invalidate(dueCountForPairProvider(pair)),
        ),
      );
    }
    final dueCount = due.requireValue;
    if (dueCount > 0) {
      final cards = math.min(dueCount, defaultSessionCount);
      return _SessionCard(
        pair: pair,
        source: dueSource,
        title: (dueCount == 1 ? 'v3.words_due_one' : 'v3.words_due').tr(
          namedArgs: {'count': '$dueCount'},
        ),
        detail: '${'today.all_lists'.tr()} ${_duration(cards)}',
        button: 'v3.start'.tr(),
        onPressed: () => _start(pair, dueSource, cards),
      );
    }

    final lists = ref.watch(myListsProvider);
    final recent = ref.watch(recentlyStudiedListIdsProvider);
    if (lists.isLoading || lists.hasError || recent.isLoading) {
      return _listsReading(
        pair,
        loading: !lists.hasError,
        onRetry: () => ref.invalidate(myListsProvider),
      );
    }
    final list = orderByRecentStudy(
      lists.requireValue.where(
        (list) => (list.langA, list.langB) == pair && !list.isDeleted,
      ),
      (list) => list.id,
      recent.valueOrNull,
    ).firstOrNull;
    if (list == null) {
      return _SessionCard(
        pair: pair,
        title: 'v3.prepare_list'.tr(),
        detail: 'v3.few_words'.tr(),
        button: 'v3.create_list'.tr(),
        onPressed: () => context.push('/lists'),
      );
    }

    final source = (source: QuizSource.list, listId: list.id);
    final cardsProvider = quizAvailabilityProvider((
      pair: pair,
      source: source.source,
      direction: QuizDirectionChoice.both,
      listId: source.listId,
    ));
    final available = ref.watch(cardsProvider);
    if (available.isLoading || available.hasError) {
      return _listsReading(
        pair,
        loading: available.isLoading,
        onRetry: () => ref.invalidate(cardsProvider),
      );
    }
    final cards = math.min(available.requireValue, defaultSessionCount);
    return cards == 0
        ? _SessionCard(
            pair: pair,
            source: source,
            title: list.name,
            detail: 'v3.few_words'.tr(),
            button: 'v3.add_words'.tr(),
            onPressed: () =>
                context.push('/lists/${Uri.encodeComponent(list.id)}'),
          )
        : _SessionCard(
            pair: pair,
            source: source,
            title: list.name,
            detail: '${'today.nothing_due'.tr()} ${_duration(cards)}',
            button: 'v3.start'.tr(),
            onPressed: () => _start(pair, source, cards),
          );
  }

  Widget _listsReading(
    (String, String) pair, {
    required bool loading,
    required VoidCallback onRetry,
  }) => _SessionCard(
    pair: pair,
    reading: PondReading(
      loading: loading,
      message: (loading ? 'v3.lists_loading' : 'v3.lists_error').tr(),
      retryKey: const ValueKey(WidgetKeys.homeListsRetry),
      onRetry: onRetry,
    ),
  );

  static String _duration(int cards) =>
      'today.duration'.tr(namedArgs: {'count': '${sessionMinutes(cards)}'});
}

class _Header extends ConsumerWidget {
  const _Header({required this.pair});

  final (String, String) pair;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = PondPalette.of(context);
    final style = PondText.label.copyWith(color: palette.onWater);
    final streak = ref.watch(displayedStreakProvider);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        PondTouch(
          child: TextButton(
            key: const ValueKey(WidgetKeys.homePairPicker),
            onPressed: () => _pickPair(context, ref),
            style: TextButton.styleFrom(
              foregroundColor: palette.onWater,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    '${pair.$1.toUpperCase()} → ${pair.$2.toUpperCase()}',
                    style: style,
                  ),
                ),
                const Icon(Icons.expand_more_rounded, size: 20),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            (streak == 1 ? 'v3.streak_days_one' : 'v3.streak_days').tr(
              namedArgs: {'count': '$streak'},
            ),
            style: style,
          ),
        ),
      ],
    );
  }

  void _pickPair(BuildContext context, WidgetRef ref) => showPondSheet<void>(
    context,
    title: 'v3.current_pair'.tr(),
    builder: (sheetContext) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'v3.pair_path'.tr(),
          style: PondText.body.copyWith(color: PondPalette.inkSecondary),
        ),
        const SizedBox(height: 8),
        for (final option in guidedLearningPairs)
          PondChoice(
            key: ValueKey(WidgetKeys.homePair(option.$1, option.$2)),
            label:
                '${Languages.flagFor(option.$1)}  '
                '${Languages.autonym(option.$1)} → '
                '${Languages.autonym(option.$2)}',
            // Without the flag.
            spokenLabel:
                '${Languages.autonym(option.$1)} → '
                '${Languages.autonym(option.$2)}',
            selected: option == pair,
            onTap: () {
              ref.read(defaultPairProvider.notifier).set(option.$1, option.$2);
              Navigator.pop(sheetContext);
            },
          ),
      ],
    ),
  );
}

/// What the large card holds: a session to start, or the [reading] that stands
/// in for it. The last mode used and the way to change it stay in both.
class _SessionCard extends ConsumerWidget {
  const _SessionCard({
    required this.pair,
    this.source,
    this.title,
    this.detail,
    this.button,
    this.onPressed,
    this.reading,
  });

  final (String, String) pair;
  final SessionSource? source;
  final String? title, detail, button;
  final VoidCallback? onPressed;
  final Widget? reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(sessionChoicesProvider).valueOrNull?.mode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'today.label'.tr(),
          style: PondText.label.copyWith(color: PondPalette.action),
        ),
        const SizedBox(height: 8),
        if (reading case final reading?)
          reading
        else ...[
          Text(
            title!,
            style: PondText.headline.copyWith(color: PondPalette.ink),
          ),
          const SizedBox(height: 8),
          Text(
            detail!,
            style: PondText.body.copyWith(color: PondPalette.inkSecondary),
          ),
          const SizedBox(height: 16),
          PondMainButton(
            key: const ValueKey(WidgetKeys.todayStart),
            label: button!,
            onPressed: onPressed,
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
              mode == null ? '' : sessionModeName(mode),
              style: PondText.body.copyWith(color: PondPalette.inkSecondary),
            ),
            PondLink(
              key: const ValueKey(WidgetKeys.todayChange),
              label: 'today.change'.tr(),
              onPressed: () =>
                  context.push(prepareSessionLocation(pair, source: source)),
            ),
          ],
        ),
      ],
    );
  }
}

/// The first lesson not learned yet. Which lessons are open is the business of
/// the lessons screen, which it opens.
class _CurrentLesson extends ConsumerWidget {
  const _CurrentLesson({required this.lang});

  final String lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(grammarRulesProvider(lang));
    final progress = ref.watch(grammarProgressProvider);
    final loading = rules.isLoading || progress.isLoading;
    if (loading || rules.hasError || progress.hasError) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: PondReading(
          loading: loading,
          message: (loading ? 'v3.lessons_loading' : 'v3.lessons_error').tr(),
          onWater: true,
          retryKey: const ValueKey(WidgetKeys.homeLessonsRetry),
          onRetry: () {
            if (rules.hasError) ref.invalidate(grammarRulesProvider(lang));
            if (progress.hasError) ref.invalidate(grammarProgressProvider);
          },
        ),
      );
    }
    final palette = PondPalette.of(context);
    final lessons = rules.requireValue;
    bool learned(String id) => progress.requireValue[id]?.mastered ?? false;
    final done = lessons.where((rule) => learned(rule.id)).length;
    final current = lessons.indexWhere((rule) => !learned(rule.id));
    return PondQuietCard(
      key: const ValueKey(WidgetKeys.todayLesson),
      onTap: () => context.push('/grammar'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (current >= 0) ...[
                  Text(
                    'today.lesson_position'.tr(
                      namedArgs: {
                        'n': '${current + 1}',
                        'total': '${lessons.length}',
                      },
                    ),
                    style: PondText.label.copyWith(color: palette.label),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  lessons.isEmpty
                      ? 'today.lessons'.tr()
                      : current < 0
                      ? 'today.lessons_done'.tr()
                      : lessons[current].title(uiLocaleCode(context)),
                  style: PondText.title.copyWith(color: palette.onWater),
                ),
                if (lessons.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: done / lessons.length,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    color: palette.known,
                    backgroundColor: palette.onWater.withValues(alpha: .25),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          const PondArrow(),
        ],
      ),
    );
  }
}
