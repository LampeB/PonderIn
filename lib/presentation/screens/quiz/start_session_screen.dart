import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/grammar/grammar_practice_policy.dart';
import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../providers/grammar/grammar_provider.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/grammar_prerequisite_label.dart';
import '../../widgets/pond_card.dart';
import '../grammar/lesson_summary.dart';
import 'session_setup.dart';

/// Prepare the exercises of a lesson (docs/design/charte-etang.md): the
/// lesson, the mode and the number of cards on one screen. The learner chooses
/// the mode and the number each time: cards to turn never raise the mastery of a
/// lesson, written and spoken answers do, so no earlier choice is taken over.
///
/// Vocabulary is a separate flow, `PrepareSessionScreen`.
class StartSessionScreen extends ConsumerStatefulWidget {
  const StartSessionScreen({
    super.key,
    this.initialRuleId,
    this.initialLangA,
    this.initialLangB,
  });

  final String? initialRuleId, initialLangA, initialLangB;

  @override
  ConsumerState<StartSessionScreen> createState() => _StartSessionScreenState();
}

class _StartSessionScreenState extends ConsumerState<StartSessionScreen> {
  late String? _ruleId = widget.initialRuleId;
  late final (String, String) _pair;
  QuizMode? _mode;
  int? _count;

  /// A session is opening: a second tap opens no other.
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    final (a, b) = ref.read(defaultPairProvider);
    _pair = (widget.initialLangA ?? a, widget.initialLangB ?? b);
  }

  @override
  Widget build(BuildContext context) {
    if (!isSessionSetupVisible(context)) _starting = false;
    final provider = ruleStatusesProvider(_pair.$2);
    final statuses = ref.watch(provider);
    final status = statuses.valueOrNull
        ?.where((status) => status.rule.id == _ruleId)
        .firstOrNull;
    final title = status?.rule.title(uiLocaleCode(context));
    final closed = {
      if (status == null || !supportsSpokenGrammar(status.rule, _pair.$2))
        for (final mode in const [QuizMode.voice, QuizMode.handsFree])
          mode: 'grammar.written_only'.tr(),
    };
    // Another lesson may close the mode chosen for the first one.
    final mode = closed.containsKey(_mode) ? null : _mode;
    final count = _count;
    final open = status != null && _canPractise(status);

    return SessionSetup(
      pair: _pair,
      cards: [
        SessionSourceCard(
          label: 'prepare.lesson'.tr(),
          name: title ?? 'prepare.lesson_title'.tr(),
          reading: statuses.hasValue
              ? null
              : PondReading(
                  loading: statuses.isLoading,
                  message:
                      (statuses.isLoading
                              ? 'v3.lessons_loading'
                              : 'v3.lessons_error')
                          .tr(),
                  onRetry: () => ref.invalidate(provider),
                ),
          onTap: _pickLesson,
        ),
        SessionModeCard(
          selected: mode,
          closed: closed,
          onSelected: (choice) => setState(() => _mode = choice),
        ),
        PondCard(
          child: SessionCountChoices(
            selected: count,
            onSelected: (choice) => setState(() => _count = choice),
          ),
        ),
      ],
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status != null && !open) _Blocked(status),
          SessionStartButton(
            cards: count,
            onPressed: open && mode != null && count != null
                ? () => _start(title!, mode, count)
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _pickLesson() async {
    final picked = await showPondSheet<String>(
      context,
      title: 'prepare.lesson_title'.tr(),
      builder: (_) => _LessonChoices(pair: _pair, selected: _ruleId),
    );
    if (picked != null && mounted) setState(() => _ruleId = picked);
  }

  void _start(String title, QuizMode mode, int count) {
    if (_starting) return;
    _starting = true;
    context.push(
      '/quiz',
      extra: QuizArgs(
        source: QuizSource.grammar,
        ruleId: _ruleId,
        ruleTitle: title,
        mode: mode,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: count,
        langA: _pair.$1,
        langB: _pair.$2,
      ),
    );
  }
}

bool _canPractise(RuleStatus status) =>
    status.availability != RuleAvailability.locked && status.enoughWords;

/// Why the chosen lesson cannot be practised yet, and the way to its words.
class _Blocked extends StatelessWidget {
  const _Blocked(this.status);

  final RuleStatus status;

  @override
  Widget build(BuildContext context) {
    final tokens = status.missingLists.isEmpty
        ? status.rule.prerequisiteLists
        : status.missingLists;
    final listId = tokens
        .map((token) => status.prereqListIds[token])
        .whereType<String>()
        .firstOrNull;
    return Column(
      key: const ValueKey(WidgetKeys.startGrammarBlocked),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'start_session.rule_not_enough_words'.tr(),
          style: PondText.body.copyWith(color: PondPalette.of(context).onWater),
        ),
        PondLink(
          key: const ValueKey(WidgetKeys.startGrammarPrerequisite),
          label:
              (listId == null
                      ? 'v3.see_lessons'
                      : 'quiz.open_prerequisite_list')
                  .tr(),
          onWater: true,
          onPressed: () => context.push(
            listId == null ? '/path' : '/lists/${Uri.encodeComponent(listId)}',
          ),
        ),
      ],
    );
  }
}

/// The sheet that chooses the lesson. A closed one says what opens it; the
/// others show their summary without being chosen.
class _LessonChoices extends ConsumerWidget {
  const _LessonChoices({required this.pair, required this.selected});

  final (String, String) pair;
  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = ruleStatusesProvider(pair.$2);
    final statuses = ref.watch(provider);
    if (!statuses.hasValue) {
      return PondReading(
        loading: statuses.isLoading,
        message:
            (statuses.isLoading ? 'v3.lessons_loading' : 'v3.lessons_error')
                .tr(),
        onRetry: () => ref.invalidate(provider),
      );
    }
    final names =
        ref.watch(grammarPrerequisiteNameKeysProvider).valueOrNull ??
        const <String, String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final status in statuses.requireValue)
          _choice(context, status, names),
      ],
    );
  }

  Widget _choice(
    BuildContext context,
    RuleStatus status,
    Map<String, String> names,
  ) {
    final rule = status.rule;
    final title = rule.title(uiLocaleCode(context));
    return Row(
      children: [
        Expanded(
          child: PondChoice(
            key: ValueKey(WidgetKeys.startRule(rule.id)),
            label: title,
            hint: _hint(status, names),
            selected: selected == rule.id,
            onTap: _canPractise(status)
                ? () => Navigator.pop(context, rule.id)
                : null,
          ),
        ),
        if (status.availability != RuleAvailability.locked)
          IconButton(
            key: ValueKey(WidgetKeys.startRuleSummary(rule.id)),
            tooltip: 'lesson.summary_of'.tr(namedArgs: {'title': title}),
            color: PondPalette.inkSecondary,
            onPressed: () =>
                showLessonSummary(context, rule: rule, base: pair.$1),
            icon: const Icon(Icons.visibility_outlined),
          ),
      ],
    );
  }

  String _hint(RuleStatus status, Map<String, String> names) =>
      switch (status.availability) {
        RuleAvailability.locked => 'start_session.rule_locked'.tr(
          namedArgs: {
            'lists': [
              for (final token in status.missingLists)
                grammarPrerequisiteLabel(
                  token,
                  status.prereqNames,
                  names,
                  sources: status.prereqSources,
                  source: pair.$1,
                ),
            ].join(', '),
          },
        ),
        _ when !status.enoughWords =>
          'start_session.rule_not_enough_words'.tr(),
        RuleAvailability.mastered => 'start_session.rule_mastered'.tr(),
        RuleAvailability.unlocked => 'grammar.mastery_progress'.tr(
          namedArgs: {
            'correct': '${status.correct}',
            'target': '$ruleMasteryTarget',
          },
        ),
      };
}
