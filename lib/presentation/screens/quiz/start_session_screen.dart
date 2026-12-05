import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../../core/languages.dart';
import '../../../domain/entities/grammar_rule.dart';
import '../../../core/grammar/grammar_practice_policy.dart';
import '../../providers/grammar/grammar_provider.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/v3_colors.dart';
import '../../../core/widget_keys.dart';
import '../../widgets/v3_pond.dart';
import '../../widgets/scroll_affordance.dart';
import '../../widgets/list_preview_sheet.dart';
import '../../widgets/grammar_prerequisite_label.dart';
import '../../widgets/quiz_mode_label.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../navigation/shell_route_visibility.dart';

GoRoute vocabularySessionRoute() => GoRoute(
  path: '/start-session',
  builder: (_, state) => StartSessionScreen(
    initialListId: state.uri.queryParameters['list'],
    initialLangA: state.uri.queryParameters['langA'],
    initialLangB: state.uri.queryParameters['langB'],
  ),
);

/// Session setup (start-session-screen.md). An accordion: one section open
/// at a time; selecting a value auto-advances to the next.
///
/// Vocabulary and grammar are SEPARATE flows (product decision 2026-07-05):
/// the default screen is vocabulary-only — list + quiz type + direction +
/// count, no grammar anywhere. `grammar: true` (its own route, entered from
/// the Home grammar card) swaps the flow to rule + quiz type + count.
class StartSessionScreen extends ConsumerStatefulWidget {
  const StartSessionScreen({
    super.key,
    this.grammar = false,
    this.initialListId,
    this.initialRuleId,
    this.initialLangA,
    this.initialLangB,
  });

  final bool grammar;
  final String? initialListId, initialRuleId, initialLangA, initialLangB;

  @override
  ConsumerState<StartSessionScreen> createState() => _StartSessionScreenState();
}

class _StartSessionScreenState extends ConsumerState<StartSessionScreen> {
  static const _kTestMode = bool.fromEnvironment('TEST_MODE');

  // Sections: 0 list|rule · 1 quiz-type · 2 direction (vocab only) · 3 count.
  // Everything starts EMPTY and COLLAPSED (user feedback 2026-07-05: no
  // preselected values); each choice auto-opens the next section. E2E is the
  // exception: the list section starts open and direction/count stay
  // prefilled there, so emulator sessions keep the tiny TEST_CARD_LIMIT
  // instead of a 10-card minimum.
  int _open = _kTestMode ? 0 : -1;
  bool get _grammar => widget.grammar;
  String? _ruleId;
  String _ruleTitle = '';
  String? _listId;
  QuizSource _source = QuizSource.list;
  String _listName = '';
  // The selected list's language pair drives the direction labels (smart
  // sources span lists — all FR/KR today, so they use the defaults).
  String _langA = 'fr';
  String _langB = 'ko';
  // Language-first flow (vocab only): the pair must be chosen before the list
  // section reveals the lists for that language. Prefilled under test.
  bool _langChosen = _kTestMode;
  QuizMode? _mode;
  QuizDirectionChoice? _dir = _kTestMode ? QuizDirectionChoice.frToKo : null;
  int? _count = _kTestMode
      ? const int.fromEnvironment('TEST_CARD_LIMIT', defaultValue: 20)
      : null;

  static const _limits = [10, 20, 50, 100];

  @override
  void initState() {
    super.initState();
    if (_grammar) {
      final pair = ref.read(defaultPairProvider);
      _langA = widget.initialLangA ?? pair.$1;
      _langB = widget.initialLangB ?? pair.$2;
      _ruleId = widget.initialRuleId;
      if (_ruleId != null) _open = 1;
    } else if (widget.initialListId != null &&
        widget.initialLangA != null &&
        widget.initialLangB != null) {
      _listId = widget.initialListId;
      _langA = widget.initialLangA!;
      _langB = widget.initialLangB!;
      _langChosen = true;
      _open = 2;
    }
  }

  void _select(int next) => setState(() => _open = next);

  @override
  Widget build(BuildContext context) {
    final listsAsync = ref.watch(myListsProvider);
    RuleStatus? selectedRule;
    if (_grammar) {
      selectedRule = ref
          .watch(ruleStatusesProvider(_langB))
          .valueOrNull
          ?.where((status) => status.rule.id == _ruleId)
          .firstOrNull;
      if (selectedRule != null) {
        _ruleTitle = selectedRule.rule.title(uiLocaleCode(context));
      }
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? V3Colors.light : V3Colors.ink;
    final muted = dark ? V3Colors.light70 : V3Colors.ink60;
    final footer = dark ? V3Colors.block : V3Colors.paper2;

    // Section indices. Vocab gains a Language step at 0, shifting the rest;
    // grammar keeps its Rule → Type → Count layout (no language/list/direction).
    final iList = _grammar ? 0 : 1; // grammar: Rule; vocab: List
    final iMode = _grammar ? 1 : 2;
    const iDir = 3; // vocab only
    final iCount = _grammar ? 3 : 4;
    final listVisible =
        !_grammar &&
        _langChosen &&
        _open == iList &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        (ShellRouteVisibility.routeOf(context)?.isCurrent ?? true);

    return Scaffold(
      key: const ValueKey(WidgetKeys.screenStartSession),
      backgroundColor: dark ? V3Colors.app : V3Colors.paper,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: foreground,
        automaticallyImplyLeading: false,
        leading: context.canPop()
            ? IconButton(
                tooltip: 'common.back'.tr(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                onPressed: () => context.pop(),
              )
            : null,
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: V3Pond(animate: false)),
          ScrollAffordance.slivers(
            hint: 'v3.scroll_hint'.tr(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            slivers: [
              SliverList.list(
                children: [
                  Text(
                    'v3.configure'.tr(),
                    style: AppTextStyles.mono(
                      10,
                      FontWeight.w700,
                    ).copyWith(letterSpacing: 1.2, color: muted),
                  ),
                  Text(
                    (_grammar
                            ? 'start_session.title_grammar'
                            : 'start_session.title')
                        .tr(),
                    style: AppTextStyles.serif(
                      24,
                      FontWeight.w400,
                    ).copyWith(color: foreground),
                  ),
                  const SizedBox(height: 16),
                  // 0 — Langue (vocab only). Pick the pair; the list section then
                  // shows only that language's lists.
                  if (!_grammar) ...[
                    _Section(
                      index: 0,
                      isOpen: _open == 0,
                      label: 'start_session.section_language'.tr(),
                      value: _langChosen
                          ? '${Languages.flagFor(_langA)} → ${Languages.flagFor(_langB)}  '
                                '${Languages.autonym(_langB)}'
                          : '',
                      onHeaderTap: () => _select(0),
                      child: listsAsync.when(
                        loading: () => _loadingBox(),
                        error: (_, _) => _errorBox(),
                        data: (lists) => _languageOptions(lists),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  // iList — Liste (vocab) | Règle (grammar).
                  _Section(
                    index: iList,
                    isOpen: _open == iList,
                    label:
                        (_grammar
                                ? 'start_session.section_rule'
                                : 'start_session.section_list')
                            .tr(),
                    value: _grammar
                        ? _ruleTitle
                        : _selectedList(listsAsync)?.name ?? _listName,
                    onHeaderTap: () => _select(iList),
                    child: _grammar
                        ? _ruleOptions()
                        : listVisible
                        ? listsAsync.when(
                            loading: () => _loadingBox(),
                            error: (_, _) => _errorBox(),
                            data: (lists) => _listOptions(lists),
                          )
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 10),
                  // iMode — Type de quiz.
                  _Section(
                    index: iMode,
                    isOpen: _open == iMode,
                    label: 'quiz_setup.section_mode'.tr(),
                    value: _mode == null ? '' : _modeLabel(_mode!),
                    onHeaderTap: () => _select(iMode),
                    child: Column(
                      children: [
                        for (final m in QuizMode.values) ...[
                          if (m != QuizMode.values.first)
                            const SizedBox(height: 8),
                          _OptionTile(
                            key: ValueKey(WidgetKeys.startQuizType(m.name)),
                            label: _modeLabel(m),
                            selected: _mode == m,
                            disabled: !_modeAllowed(m),
                            trailing: _modeAllowed(m)
                                ? null
                                : 'grammar.written_only'.tr(),
                            onTap: () {
                              setState(() => _mode = m);
                              _select(_grammar ? iCount : iDir);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // iDir — Sens (vocab only: grammar drills are FR → KR by nature).
                  if (!_grammar)
                    _Section(
                      index: iDir,
                      isOpen: _open == iDir,
                      label: 'quiz_setup.section_direction'.tr(),
                      value: _dir == null ? '' : _dirLabel(_dir!),
                      onHeaderTap: () => _select(iDir),
                      child: Column(
                        children: [
                          for (final d in QuizDirectionChoice.values) ...[
                            if (d != QuizDirectionChoice.values.first)
                              const SizedBox(height: 8),
                            _OptionTile(
                              key: ValueKey(WidgetKeys.startDirection(d.name)),
                              label: _dirLabel(d),
                              selected: _dir == d,
                              onTap: () {
                                setState(() => _dir = d);
                                _select(iCount);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  // iCount — Nombre de mots.
                  _Section(
                    index: iCount,
                    isOpen: _open == iCount,
                    label: 'quiz_setup.section_card_count'.tr(),
                    value: _count == null ? '' : '$_count',
                    onHeaderTap: () => _select(iCount),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final n in _limits)
                          _CountChip(
                            key: ValueKey(WidgetKeys.startCount(n)),
                            n: n,
                            selected: _count == n,
                            // Last choice: picking the count folds the accordion.
                            onTap: () {
                              setState(() => _count = n);
                              _select(-1);
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: footer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: dark ? V3Colors.ruleDark : V3Colors.edgeWarm2,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (selectedRule != null &&
                      (selectedRule.availability == RuleAvailability.locked ||
                          !selectedRule.enoughWords))
                    _grammarBlock(selectedRule),
                  ElevatedButton.icon(
                    key: const ValueKey(WidgetKeys.startSessionStart),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      backgroundColor: V3Colors.terra,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _canStart ? _start : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 22),
                    label: Text(
                      _count == null
                          ? 'start_session.start'.tr()
                          : 'start_session.start_with_count'.tr(
                              namedArgs: {'count': _count.toString()},
                            ),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.fig(15, FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _grammarBlock(RuleStatus status) {
    final tokens = status.missingLists.isEmpty
        ? status.rule.prerequisiteLists
        : status.missingLists;
    final listId = tokens
        .map((token) => status.prereqListIds[token])
        .whereType<String>()
        .firstOrNull;
    return Padding(
      key: const ValueKey(WidgetKeys.startGrammarBlocked),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'start_session.rule_not_enough_words'.tr(),
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          TextButton(
            key: const ValueKey(WidgetKeys.startGrammarPrerequisite),
            onPressed: () => context.push(
              listId == null
                  ? '/grammar'
                  : '/lists/${Uri.encodeComponent(listId)}',
            ),
            child: Text(
              (listId == null
                      ? 'v3.see_lessons'
                      : 'quiz.open_prerequisite_list')
                  .tr(),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadingBox() => const Padding(
    padding: EdgeInsets.all(16),
    child: Center(
      child: CircularProgressIndicator(color: AppColors.clay, strokeWidth: 2),
    ),
  );

  Widget _errorBox() => Padding(
    padding: const EdgeInsets.all(16),
    child: Text('common.error'.tr()),
  );

  Widget _groupLabel(String text, {Key? key}) => Align(
    key: key,
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 2),
      child: Text(
        text.toUpperCase(),
        style: AppTextStyles.eyebrowSm.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ),
  );

  /// Step ①: the distinct language pairs the user actually has lists for.
  /// Since langA is the user's own language, each row reads as the target
  /// language; selecting one reveals its lists in step ②.
  Widget _languageOptions(List<VocabularyList> lists) {
    final pairs =
        <(String, String)>{for (final l in lists) (l.langA, l.langB)}.toList()
          ..sort(
            (a, b) => Languages.displayName(
              a.$2,
            ).compareTo(Languages.displayName(b.$2)),
          );

    if (pairs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'start_session.empty_lists'.tr(),
          style: AppTextStyles.body.copyWith(color: AppColors.muted),
        ),
      );
    }
    return Column(
      children: [
        for (final (i, p) in pairs.indexed) ...[
          if (i != 0) const SizedBox(height: 8),
          _OptionTile(
            key: ValueKey(WidgetKeys.startLanguagePair(p.$1, p.$2)),
            label:
                '${Languages.flagFor(p.$1)} → ${Languages.flagFor(p.$2)}'
                '   ${Languages.autonym(p.$2)}',
            selected: _langChosen && _langA == p.$1 && _langB == p.$2,
            onTap: () {
              setState(() {
                _langA = p.$1;
                _langB = p.$2;
                _langChosen = true;
                // The previously-selected list may not belong to this pair.
                _listId = null;
                _listName = '';
                _source = QuizSource.list;
              });
              _select(1); // open the list step
            },
          ),
        ],
      ],
    );
  }

  /// Step ②: lists for the chosen language, split into "currently studying"
  /// (≥1 reviewed card) and "not yet studied", plus the two cross-list smart
  /// sources — scoped to this language via the pair carried into QuizArgs.
  Widget _listOptions(List<VocabularyList> all) {
    final studyState = ref.watch(studiedListIdsProvider);
    final studied = studyState.isLoading ? null : studyState.asData?.value;
    // Only this language's lists, STABLE alphabetical (the provider streams by
    // updatedAt; a background re-sort between glance and tap picks the wrong
    // list — field report 2026-07-07).
    final lists =
        all.where((l) => l.langA == _langA && l.langB == _langB).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    final studying = studied == null
        ? const <VocabularyList>[]
        : lists.where((l) => studied.contains(l.id)).toList();
    final fresh = studied == null
        ? const <VocabularyList>[]
        : lists.where((l) => !studied.contains(l.id)).toList();

    // Scoped to the chosen pair so "to study now" counts THIS language's due
    // cards, not every language's (the session itself is already pair-scoped).
    final dueProvider = dueCountForPairProvider((_langA, _langB));
    final due = ref.watch(dueProvider);
    final dueCount = due.isLoading ? null : due.asData?.value;
    final smartTiles = [
      _OptionTile(
        key: ValueKey(WidgetKeys.startSmart('due')),
        label: 'start_session.smart_due'.tr(),
        trailing: dueCount?.toString(),
        disabled: dueCount == null,
        selected: _source == QuizSource.allDue,
        onTap: () =>
            _selectSmart(QuizSource.allDue, 'start_session.smart_due'.tr()),
      ),
      if (dueCount == null) ...[
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            (due.isLoading ? 'v3.review_due_loading' : 'v3.review_due_error')
                .tr(),
          ),
        ),
        if (!due.isLoading && due.hasError)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey(WidgetKeys.reviewDueRetry),
              onPressed: () => ref.invalidate(dueProvider),
              child: Text('common.retry'.tr()),
            ),
          ),
      ],
      const SizedBox(height: 8),
      _OptionTile(
        key: ValueKey(WidgetKeys.startSmart('inprogress')),
        label: 'start_session.smart_in_progress'.tr(),
        selected: _source == QuizSource.inProgress,
        onTap: () => _selectSmart(
          QuizSource.inProgress,
          'start_session.smart_in_progress'.tr(),
        ),
      ),
    ];

    if (lists.isEmpty && dueCount == 0) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'start_session.empty_lists'.tr(),
          style: AppTextStyles.body.copyWith(color: AppColors.muted),
        ),
      );
    }

    Widget tile(VocabularyList l) => _OptionTile(
      label: l.name,
      trailing: '${l.wordCount}',
      onPreview: l.wordCount > 0 ? () => _showListPreview(context, l) : null,
      selected: _source == QuizSource.list && _listId == l.id,
      onTap: () {
        setState(() {
          _source = QuizSource.list;
          _listId = l.id;
          _listName = l.name;
          _langA = l.langA;
          _langB = l.langB;
        });
        _select(2); // open the mode step
      },
    );

    return Column(
      children: [
        ...smartTiles,
        if (studied == null && lists.isNotEmpty) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(
              (studyState.isLoading
                      ? 'free_practice.study_loading'
                      : 'free_practice.study_error')
                  .tr(),
            ),
          ),
          if (!studyState.isLoading && studyState.hasError)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey(WidgetKeys.startStudiedRetry),
                onPressed: () => ref.invalidate(studiedListIdsProvider),
                child: Text('common.retry'.tr()),
              ),
            ),
          for (final l in lists) ...[const SizedBox(height: 8), tile(l)],
        ],
        if (studying.isNotEmpty) ...[
          const SizedBox(height: 14),
          _groupLabel(
            'start_session.group_studying'.tr(),
            key: ValueKey(WidgetKeys.startStudyGroup(true)),
          ),
          for (final l in studying) ...[const SizedBox(height: 8), tile(l)],
        ],
        if (fresh.isNotEmpty) ...[
          const SizedBox(height: 14),
          _groupLabel(
            'start_session.group_not_studied'.tr(),
            key: ValueKey(WidgetKeys.startStudyGroup(false)),
          ),
          for (final l in fresh) ...[const SizedBox(height: 8), tile(l)],
        ],
      ],
    );
  }

  Widget _ruleOptions() {
    final statusesAsync = ref.watch(ruleStatusesProvider(_langB));
    final catalogNames =
        ref.watch(grammarPrerequisiteNameKeysProvider).valueOrNull ??
        const <String, String>{};
    return statusesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(
            color: AppColors.clay,
            strokeWidth: 2,
          ),
        ),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('common.error'.tr()),
      ),
      data: (statuses) => Column(
        children: [
          for (final st in statuses) ...[
            if (st != statuses.first) const SizedBox(height: 8),
            _OptionTile(
              key: ValueKey(WidgetKeys.startRule(st.rule.id)),
              label: st.rule.title(uiLocaleCode(context)),
              selected: _ruleId == st.rule.id,
              disabled:
                  st.availability == RuleAvailability.locked || !st.enoughWords,
              trailing: switch (st.availability) {
                RuleAvailability.mastered => 'start_session.rule_mastered'.tr(),
                RuleAvailability.unlocked when !st.enoughWords =>
                  'start_session.rule_not_enough_words'.tr(),
                RuleAvailability.unlocked => '${st.correct}/$ruleMasteryTarget',
                RuleAvailability.locked => 'start_session.rule_locked'.tr(
                  namedArgs: {
                    'lists': st.missingLists
                        .map(
                          (token) => grammarPrerequisiteLabel(
                            token,
                            st.prereqNames,
                            catalogNames,
                            sources: st.prereqSources,
                            source: _langA,
                          ),
                        )
                        .join(', '),
                  },
                ),
              },
              onTap: () => _showLessonSheet(st.rule),
            ),
          ],
        ],
      ),
    );
  }

  /// Stage-2 lesson: the rule explanation + worked examples, then start.
  Future<void> _showLessonSheet(GrammarRule rule) async {
    final start = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: ScrollAffordance(
            hint: 'v3.scroll_hint'.tr(),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.title(uiLocaleCode(ctx)),
                  style: AppTextStyles.grotesk(
                    22,
                    FontWeight.w700,
                  ).copyWith(color: cs.onSurface),
                ),
                const SizedBox(height: 12),
                Text(
                  rule.explanation(_langA),
                  style: AppTextStyles.body.copyWith(color: cs.onSurface),
                ),
                const SizedBox(height: 16),
                Text(
                  'grammar.lesson.examples'.tr(),
                  style: AppTextStyles.eyebrow.copyWith(color: cs.onSurface),
                ),
                const SizedBox(height: 8),
                for (final e in rule.workedExamples) ...[
                  Text(
                    e.target,
                    style:
                        (Languages.usesHangul(_langB)
                                ? AppTextStyles.kr(16, FontWeight.w600)
                                : AppTextStyles.fig(16, FontWeight.w600))
                            .copyWith(color: cs.onSurface),
                  ),
                  Text(
                    e.translation(_langA),
                    style: AppTextStyles.caption.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey(WidgetKeys.grammarLessonStart),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('grammar.lesson.start'.tr()),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (start == true && mounted) {
      setState(() {
        _ruleId = rule.id;
        _ruleTitle = rule.title(uiLocaleCode(context));
      });
      _select(1);
    }
  }

  void _selectSmart(QuizSource source, String label) {
    // Keep the chosen language pair — the smart source scopes to it (a due
    // row's direction is 'a>b', so QuizArgs' pair filters to this language).
    setState(() {
      _source = source;
      _listId = null;
      _listName = label;
    });
    _select(2); // open the mode step
  }

  /// Peek at a list's words without leaving the quiz setup — the "what's in it"
  /// bottom sheet (user request 2026-07-19).
  Future<void> _showListPreview(BuildContext context, VocabularyList list) =>
      showListPreviewSheet(context, list);

  String _modeLabel(QuizMode mode) => quizModeLabel(mode);

  // Direction labels are DERIVED from the selected list's language pair —
  // never hardcoded (generic-language-pairs epic). The enum values keep their
  // legacy names until the generic-direction sub-task lands.
  String _dirLabel(QuizDirectionChoice d) {
    final a = _cap(Languages.displayName(_langA));
    final b = _cap(Languages.displayName(_langB));
    return switch (d) {
      QuizDirectionChoice.frToKo => '$a → $b',
      QuizDirectionChoice.koToFr => '$b → $a',
      QuizDirectionChoice.both => 'quiz_setup.dir_both_sub'.tr(),
    };
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // No field has a default, so every one must be chosen before starting.
  bool get _canStart {
    if (_mode == null || _count == null) return false;
    if (!_modeAllowed(_mode!)) return false;
    if (_grammar) {
      final selected = ref
          .read(ruleStatusesProvider(_langB))
          .valueOrNull
          ?.where((status) => status.rule.id == _ruleId)
          .firstOrNull;
      return selected != null &&
          selected.availability != RuleAvailability.locked &&
          selected.enoughWords;
    }
    if (!_langChosen) return false; // vocab: language is the first choice
    if (_dir == null) return false;
    return _source != QuizSource.list ||
        _selectedList(ref.read(myListsProvider)) != null;
  }

  VocabularyList? _selectedList(AsyncValue<List<VocabularyList>> lists) {
    if (lists.isLoading) return null;
    return lists.asData?.value
        .where(
          (list) =>
              list.id == _listId &&
              list.langA == _langA &&
              list.langB == _langB,
        )
        .firstOrNull;
  }

  bool _modeAllowed(QuizMode mode) {
    if (!_grammar || mode == QuizMode.flashcard || mode == QuizMode.typing) {
      return true;
    }
    final selected = ref
        .read(ruleStatusesProvider(_langB))
        .valueOrNull
        ?.where((status) => status.rule.id == _ruleId)
        .firstOrNull;
    return selected != null && supportsSpokenGrammar(selected.rule, _langB);
  }

  void _start() {
    context.push(
      '/quiz',
      extra: _grammar
          ? QuizArgs(
              source: QuizSource.grammar,
              ruleId: _ruleId,
              ruleTitle: _ruleTitle,
              mode: _mode!,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: _count!,
              langA: _langA,
              langB: _langB,
            )
          : QuizArgs(
              listId: _listId,
              source: _source,
              mode: _mode!,
              direction: _dir!,
              cardLimit: _count!,
              langA: _langA,
              langB: _langB,
            ),
    );
  }
}

// ── Accordion section ─────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  const _Section({
    required this.index,
    required this.isOpen,
    required this.label,
    required this.value,
    required this.onHeaderTap,
    required this.child,
  });
  final int index;
  final bool isOpen;
  final String label;
  final String value;
  final VoidCallback onHeaderTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? V3Colors.light70 : V3Colors.ink60;
    final foreground = dark ? V3Colors.light : V3Colors.ink;
    final bg = dark
        ? (isOpen ? V3Colors.chip : V3Colors.block)
        : (isOpen ? V3Colors.paper3 : V3Colors.paper2);
    final border = dark ? V3Colors.ruleDark : V3Colors.edgeWarm2;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          InkWell(
            key: ValueKey(WidgetKeys.startSection(index)),
            onTap: onHeaderTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: AppTextStyles.eyebrow.copyWith(color: muted),
                    ),
                  ),
                  if (!isOpen && value.isNotEmpty)
                    Flexible(
                      child: Text(
                        value,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.fig(
                          14,
                          FontWeight.w600,
                        ).copyWith(color: foreground),
                      ),
                    ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: isOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    child: Icon(Icons.expand_more, color: muted, size: 20),
                  ),
                ],
              ),
            ),
          ),
          // Open/close slides the body in and out (user feedback 2026-07-05).
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: isOpen
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: child,
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Option tile (unified filled selected style) ───────────────────────────────

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
    this.onPreview,
    this.disabled = false,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? trailing;
  // When set, a peek icon appears that opens a word preview (not selection).
  final VoidCallback? onPreview;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? V3Colors.light70 : V3Colors.ink60;
    final fg = selected
        ? Colors.white
        : disabled
        ? muted
        : (dark ? V3Colors.light : V3Colors.ink);
    final background = selected
        ? V3Colors.terra
        : (dark ? V3Colors.block2 : V3Colors.paper);
    final border = selected
        ? V3Colors.terra
        : (dark ? V3Colors.ruleDark : V3Colors.edgeWarm2);

    return Stack(
      alignment: AlignmentDirectional.centerEnd,
      children: [
        MergeSemantics(
          child: Semantics(
            selected: selected,
            child: OutlinedButton(
              onPressed: disabled ? null : onTap,
              style: OutlinedButton.styleFrom(
                backgroundColor: background,
                disabledBackgroundColor: background,
                foregroundColor: fg,
                disabledForegroundColor: muted,
                padding: EdgeInsetsDirectional.fromSTEB(
                  16,
                  14,
                  onPreview == null ? 16 : 56,
                  14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                side: BorderSide(color: border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: AppTextStyles.fig(
                        15,
                        FontWeight.w600,
                      ).copyWith(color: fg),
                    ),
                  ),
                  if (trailing != null)
                    Flexible(
                      child: Text(
                        trailing!,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: AppTextStyles.caption.copyWith(
                          color: selected ? Colors.white : muted,
                        ),
                      ),
                    ),
                  if (selected)
                    const Padding(
                      padding: EdgeInsetsDirectional.only(start: 8),
                      child: Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (onPreview != null)
          PositionedDirectional(
            end: 4,
            child: IconButton(
              tooltip: 'common.preview'.tr(),
              onPressed: onPreview,
              icon: Icon(
                Icons.visibility_outlined,
                size: 18,
                color: selected ? Colors.white70 : muted,
              ),
            ),
          ),
      ],
    );
  }
}

// ── Count chip ────────────────────────────────────────────────────────────────

class _CountChip extends StatelessWidget {
  const _CountChip({
    super.key,
    required this.n,
    required this.selected,
    required this.onTap,
  });
  final int n;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? V3Colors.light70 : V3Colors.ink60;
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            backgroundColor: selected
                ? V3Colors.terra
                : (dark ? V3Colors.block2 : V3Colors.paper),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            side: BorderSide(
              color: selected
                  ? V3Colors.terra
                  : (dark ? V3Colors.ruleDark : V3Colors.edgeWarm2),
            ),
          ),
          child: Text(
            '$n',
            style: AppTextStyles.fig(
              14,
              FontWeight.w700,
            ).copyWith(color: selected ? Colors.white : muted),
          ),
        ),
      ),
    );
  }
}
