import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/languages.dart';
import '../../../domain/entities/grammar_rule.dart';
import '../../../core/grammar/grammar_practice_policy.dart';
import '../../providers/grammar/grammar_provider.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../providers/quiz/quiz_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/v3_colors.dart';
import '../../../core/widget_keys.dart';
import '../../widgets/v3_pond.dart';
import '../../widgets/scroll_affordance.dart';
import '../../widgets/grammar_prerequisite_label.dart';
import '../../widgets/quiz_mode_label.dart';
import '../../providers/settings/default_pair_provider.dart';

/// Grammar session setup (start-session-screen.md). An accordion: one section
/// open at a time; selecting a value auto-advances to the next.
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
  static const _kTestMode = bool.fromEnvironment('TEST_MODE');

  // Sections: 0 rule · 1 quiz-type · 3 count. Everything starts EMPTY and
  // COLLAPSED (user feedback 2026-07-05: no preselected values); each choice
  // auto-opens the next section. E2E is the exception: the rule section starts
  // open and the count stays prefilled there, so emulator sessions keep the
  // tiny TEST_CARD_LIMIT instead of a 10-card minimum.
  static const _iRule = 0, _iMode = 1, _iCount = 3;
  int _open = _kTestMode ? _iRule : -1;
  String? _ruleId;
  String _ruleTitle = '';
  String _langA = 'fr';
  String _langB = 'ko';
  QuizMode? _mode;
  int? _count = _kTestMode
      ? const int.fromEnvironment('TEST_CARD_LIMIT', defaultValue: 20)
      : null;

  static const _limits = [10, 20, 50, 100];

  @override
  void initState() {
    super.initState();
    final pair = ref.read(defaultPairProvider);
    _langA = widget.initialLangA ?? pair.$1;
    _langB = widget.initialLangB ?? pair.$2;
    _ruleId = widget.initialRuleId;
    if (_ruleId != null) _open = _iMode;
  }

  void _select(int next) => setState(() => _open = next);

  @override
  Widget build(BuildContext context) {
    final selectedRule = ref
        .watch(ruleStatusesProvider(_langB))
        .valueOrNull
        ?.where((status) => status.rule.id == _ruleId)
        .firstOrNull;
    if (selectedRule != null) {
      _ruleTitle = selectedRule.rule.title(uiLocaleCode(context));
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? V3Colors.light : V3Colors.ink;
    final muted = dark ? V3Colors.light70 : V3Colors.ink60;
    final footer = dark ? V3Colors.block : V3Colors.paper2;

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
                    'start_session.title_grammar'.tr(),
                    style: AppTextStyles.serif(
                      24,
                      FontWeight.w400,
                    ).copyWith(color: foreground),
                  ),
                  const SizedBox(height: 16),
                  _Section(
                    index: _iRule,
                    isOpen: _open == _iRule,
                    label: 'start_session.section_rule'.tr(),
                    value: _ruleTitle,
                    onHeaderTap: () => _select(_iRule),
                    child: _ruleOptions(),
                  ),
                  const SizedBox(height: 10),
                  _Section(
                    index: _iMode,
                    isOpen: _open == _iMode,
                    label: 'quiz_setup.section_mode'.tr(),
                    value: _mode == null ? '' : _modeLabel(_mode!),
                    onHeaderTap: () => _select(_iMode),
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
                              _select(_iCount);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _Section(
                    index: _iCount,
                    isOpen: _open == _iCount,
                    label: 'quiz_setup.section_card_count'.tr(),
                    value: _count == null ? '' : '$_count',
                    onHeaderTap: () => _select(_iCount),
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

  String _modeLabel(QuizMode mode) => quizModeLabel(mode);

  // No field has a default, so every one must be chosen before starting.
  bool get _canStart {
    if (_mode == null || _count == null) return false;
    if (!_modeAllowed(_mode!)) return false;
    final selected = ref
        .read(ruleStatusesProvider(_langB))
        .valueOrNull
        ?.where((status) => status.rule.id == _ruleId)
        .firstOrNull;
    return selected != null &&
        selected.availability != RuleAvailability.locked &&
        selected.enoughWords;
  }

  bool _modeAllowed(QuizMode mode) {
    if (mode == QuizMode.flashcard || mode == QuizMode.typing) {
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
      extra: QuizArgs(
        source: QuizSource.grammar,
        ruleId: _ruleId,
        ruleTitle: _ruleTitle,
        mode: _mode!,
        direction: QuizDirectionChoice.frToKo,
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
    this.disabled = false,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? trailing;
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

    return MergeSemantics(
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          onPressed: disabled ? null : onTap,
          style: OutlinedButton.styleFrom(
            backgroundColor: background,
            disabledBackgroundColor: background,
            foregroundColor: fg,
            disabledForegroundColor: muted,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
