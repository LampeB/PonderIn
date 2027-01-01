import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/number_format.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_radii.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/utils/list_mastery.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/script_course.dart';
import '../../providers/grammar/grammar_provider.dart';
import '../../providers/script/script_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/grammar_prerequisite_label.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';
import '../script/script_letters_sheet.dart';
import 'path_trail.dart';

/// The Path (docs/design/charte-etang.md): a winding path of lily pads, one per
/// lesson of the language studied, grouped by level. The groups of Level 0 come
/// first when that language has a writing course; they are optional.
///
/// One card is open, beside its pad: the current lesson at first (or the first
/// letters, [fromAlphabet]), then the pad
/// touched last. The card of a closed lesson names the lists that open it.
class PathScreen extends ConsumerStatefulWidget {
  const PathScreen({super.key, this.fromAlphabet = false});

  /// Opens on the first group of letters: after the first launch.
  final bool fromAlphabet;

  @override
  ConsumerState<PathScreen> createState() => _PathScreenState();
}

class _PathScreenState extends ConsumerState<PathScreen> {
  /// The widest path: beyond, a card would be far from its pad.
  static const _maxWidth = 560.0;

  String? _lang;

  /// The pad touched last; none shows the current lesson.
  String? _touched;

  /// The pad the path has scrolled to by itself: again when the current lesson
  /// changes (learnt, or read at last).
  String? _placedOn;
  final _steps = <String, GlobalKey>{};

  /// The room of the "scroll to continue" cue under a card.
  static const _cue = 32.0;

  /// Brings the pad [id] and its card on screen once they are laid out.
  void _reveal(String id) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final step = _steps[id]?.currentContext;
    if (step == null || !step.mounted) return;
    final object = step.findRenderObject()!;
    final viewport = RenderAbstractViewport.of(object);
    final position = Scrollable.of(step).position;
    final top = viewport.getOffsetToReveal(object, 0).offset;
    final bottom = viewport.getOffsetToReveal(object, 1).offset + _cue;
    // The top of a card taller than the screen comes first.
    final target = math
        .min(math.max(position.pixels, bottom), top)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target != position.pixels) position.jumpTo(target);
  });

  void _open(String id) {
    setState(() => _touched = id);
    _reveal(id);
  }

  @override
  Widget build(BuildContext context) {
    final (source, lang) = ref.watch(defaultPairProvider);
    if (lang != _lang) {
      _lang = lang;
      _touched = null;
      _placedOn = null;
      _steps.clear();
    }
    final hasScript = scriptCourseLangs.contains(lang);
    final statuses = ref.watch(ruleStatusesProvider(lang));
    final course = hasScript ? ref.watch(scriptCourseProvider(lang)) : null;
    final best = hasScript
        ? ref.watch(scriptBestScoresProvider(lang)).valueOrNull
        : null;
    final catalogNames =
        ref.watch(grammarPrerequisiteNameKeysProvider).valueOrNull ??
        const <String, String>{};
    final lessons = statuses.valueOrNull ?? const <RuleStatus>[];
    final groups = course?.valueOrNull?.clusters ?? const <ScriptCluster>[];

    // The lesson Today shows: the first one not learnt yet.
    final current =
        lessons
            .where((s) => s.availability != RuleAvailability.mastered)
            .firstOrNull ??
        lessons.lastOrNull;
    final letters = groups.firstOrNull?.id;
    final open =
        _touched ??
        (widget.fromAlphabet ? letters : null) ??
        current?.rule.id ??
        letters;
    if (_touched == null &&
        open != null &&
        open != _placedOn &&
        !statuses.isLoading &&
        course?.isLoading != true) {
      _placedOn = open;
      _reveal(open);
    }

    PathStep step(String id, {required PadState state, required Widget card}) =>
        PathStep(
          key: _steps.putIfAbsent(id, GlobalKey.new),
          id: id,
          state: state,
          open: id == open,
          onTap: () => _open(id),
          card: card,
        );

    final palette = PondPalette.of(context);
    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenPath),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              _Header(groups: groups),
              Expanded(
                child: ScrollAffordance(
                  hint: 'v3.scroll_hint'.tr(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: _maxWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (course != null) ...[
                            _LevelTitle(
                              'script.entry_title'.tr(),
                              detail: 'script.entry_desc'.tr(),
                            ),
                            if (course.valueOrNull == null)
                              _reading(
                                course,
                                retryKey: WidgetKeys.pathScriptRetry,
                                onRetry: () =>
                                    ref.invalidate(scriptCourseProvider(lang)),
                              ),
                            PathTrail(
                              steps: [
                                for (final (i, group) in groups.indexed)
                                  step(
                                    group.id,
                                    state: switch (best?[group.id]) {
                                      null => PadState.ready,
                                      >= scriptPassScore => PadState.learnt,
                                      _ => PadState.started,
                                    },
                                    card: _GroupCard(
                                      lang: lang,
                                      number: i + 1,
                                      group: group,
                                      best: best?[group.id],
                                    ),
                                  ),
                              ],
                              label: (i) => 'path.group'.tr(
                                namedArgs: {
                                  'n': '${i + 1}',
                                  'title': groups[i].title(
                                    uiLocaleCode(context),
                                  ),
                                },
                              ),
                            ),
                          ],
                          if (statuses.valueOrNull == null)
                            _reading(
                              statuses,
                              retryKey: WidgetKeys.pathLessonsRetry,
                              onRetry: () => readLessonsAgain(ref, lang),
                            )
                          else if (lessons.isEmpty)
                            // Studyable language without a curriculum yet: lists
                            // and quizzes work, lessons arrive later.
                            Text(
                              'grammar.no_curriculum'.tr(),
                              style: PondText.body.copyWith(
                                color: palette.onWater,
                              ),
                            )
                          else ...[
                            _LevelTitle('path.level'.tr(namedArgs: {'n': '1'})),
                            PathTrail(
                              steps: [
                                for (final (i, status) in lessons.indexed)
                                  step(
                                    status.rule.id,
                                    state: switch (status.availability) {
                                      RuleAvailability.mastered =>
                                        PadState.learnt,
                                      RuleAvailability.locked =>
                                        PadState.closed,
                                      RuleAvailability.unlocked =>
                                        status.correct > 0
                                            ? PadState.started
                                            : PadState.ready,
                                    },
                                    card: _LessonCard(
                                      number: i + 1,
                                      status: status,
                                      catalogNames: catalogNames,
                                      sourceLang: source,
                                    ),
                                  ),
                              ],
                              label: (i) => 'path.lesson'.tr(
                                namedArgs: {
                                  'n': '${i + 1}',
                                  'title': lessons[i].rule.title(
                                    uiLocaleCode(context),
                                  ),
                                },
                              ),
                            ),
                            const _NextLevel(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _reading(
    AsyncValue<Object?> value, {
    required String retryKey,
    required VoidCallback onRetry,
  }) => PondReading(
    loading: value.isLoading,
    message: (value.isLoading ? 'v3.lessons_loading' : 'v3.lessons_error').tr(),
    onWater: true,
    retryKey: ValueKey(retryKey),
    onRetry: onRetry,
  );
}

/// Stays above the path while it scrolls: the hangul table is always at hand.
class _Header extends StatelessWidget {
  const _Header({required this.groups});

  final List<ScriptCluster> groups;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (context.canPop())
                  IconButton(
                    tooltip: 'common.back'.tr(),
                    color: onWater,
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    onPressed: () => context.pop(),
                  ),
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'path.title'.tr(),
                      style: PondText.headline.copyWith(color: onWater),
                    ),
                  ),
                ),
              ],
            ),
            if (groups.isNotEmpty)
              PondLink(
                key: const ValueKey(WidgetKeys.pathHangulTable),
                label: 'path.hangul_table'.tr(),
                onWater: true,
                onPressed: () => showScriptLetters(
                  context,
                  title: 'path.hangul_table'.tr(),
                  groups: groups,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LevelTitle extends StatelessWidget {
  const _LevelTitle(this.title, {this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: PondText.title.copyWith(color: onWater)),
          ),
          if (detail case final detail?)
            Text(detail, style: PondText.body.copyWith(color: onWater)),
        ],
      ),
    );
  }
}

/// Level 2: closed, no lesson yet. Its test does not exist either: the button
/// only says that it comes later (Thomas's choice of 30 December 2026).
class _NextLevel extends StatelessWidget {
  const _NextLevel();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _LevelTitle(
        'path.level'.tr(namedArgs: {'n': '2'}),
        detail: 'path.level_closed'.tr(),
      ),
      PondLink(
        key: const ValueKey(WidgetKeys.pathTestLevel),
        label: 'path.soon'.tr(namedArgs: {'action': 'path.test_level'.tr()}),
        onWater: true,
        onPressed: () => showPondSheet<void>(
          context,
          title: 'path.test_level'.tr(),
          builder: (_) => Text(
            'path.test_level_soon'.tr(),
            style: PondText.body.copyWith(color: PondPalette.ink),
          ),
        ),
      ),
    ],
  );
}

/// The card of a group of letters of Level 0.
class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.lang,
    required this.number,
    required this.group,
    required this.best,
  });

  final String lang;
  final int number;
  final ScriptCluster group;
  final int? best;

  @override
  Widget build(BuildContext context) {
    final locale = uiLocaleCode(context);
    return PondCard(
      key: ValueKey(WidgetKeys.scriptCluster(group.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(group.title(locale)),
          if (best case final best?)
            _State(
              'script.best'.tr(namedArgs: {'score': '$best'}),
              learnt: best >= scriptPassScore,
            ),
          const SizedBox(height: 8),
          Text(
            group.intro(locale),
            style: PondText.body.copyWith(color: PondPalette.inkSecondary),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PondLink(
              key: ValueKey(WidgetKeys.scriptLetters(group.id)),
              label: 'path.see_letters'.tr(),
              onPressed: () => showScriptLetters(
                context,
                title: group.title(locale),
                groups: [group],
              ),
            ),
          ),
          const SizedBox(height: 8),
          PondMainButton(
            key: ValueKey(WidgetKeys.scriptPractice(group.id)),
            label: 'script.practice'.tr(),
            onPressed: () => context.push('/script/$lang/${group.id}'),
          ),
        ],
      ),
    );
  }
}

/// The card of a lesson: its progress and its button; closed, the button greyed
/// and the vocabulary that opens it.
class _LessonCard extends StatelessWidget {
  const _LessonCard({
    required this.number,
    required this.status,
    required this.catalogNames,
    required this.sourceLang,
  });

  final int number;
  final RuleStatus status;
  final Map<String, String> catalogNames;
  final String sourceLang;

  @override
  Widget build(BuildContext context) {
    final rule = status.rule;
    final locked = status.availability == RuleAvailability.locked;
    final learnt = status.availability == RuleAvailability.mastered;
    return PondCard(
      key: ValueKey(WidgetKeys.grammarRuleCard(rule.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(rule.title(uiLocaleCode(context))),
          _State(
            (learnt
                    ? 'grammar.status_mastered'
                    : locked
                    ? 'grammar.status_locked'
                    : 'grammar.status_unlocked')
                .tr(),
            learnt: learnt,
            closed: locked,
          ),
          const SizedBox(height: 12),
          if (locked) ...[
            // Greyed: seen, but closed until the vocabulary below is known.
            PondMainButton(
              key: ValueKey(WidgetKeys.grammarRuleClosedLesson(rule.id)),
              label: 'grammar.open_lesson'.tr(),
              icon: Icons.lock_outline_rounded,
            ),
            const SizedBox(height: 12),
            Text(
              'path.learn_first'.tr(),
              style: PondText.body.copyWith(color: PondPalette.ink),
            ),
            for (final token in rule.prerequisiteLists) ...[
              const SizedBox(height: 8),
              _Vocabulary(
                key: ValueKey(WidgetKeys.grammarPrerequisiteList(token)),
                name: grammarPrerequisiteLabel(
                  token,
                  status.prereqNames,
                  catalogNames,
                  sources: status.prereqSources,
                  source: sourceLang,
                ),
                progress: status.prerequisite(token),
                // A lone list is also the total.
                minimum: rule.prerequisiteLists.length == 1
                    ? kPrerequisiteUnlockThreshold
                    : kPrerequisiteListMinimum,
                onTap: switch (status.prereqListIds[token]) {
                  null => null,
                  final listId => () => context.push('/lists/$listId'),
                },
              ),
            ],
            if (rule.prerequisiteLists.length > 1)
              if (status.prerequisiteTotal case final total?) ...[
                const SizedBox(height: 8),
                _Vocabulary(
                  name: 'path.vocabulary_total'.tr(),
                  progress: total,
                  minimum: kPrerequisiteUnlockThreshold,
                ),
              ],
          ] else ...[
            _Bar(
              label: 'grammar.mastery_progress'.tr(
                namedArgs: {
                  'correct': '${status.correct}',
                  'target': '$ruleMasteryTarget',
                },
              ),
              fraction: status.correct / ruleMasteryTarget,
            ),
            const SizedBox(height: 16),
            PondMainButton(
              key: ValueKey(WidgetKeys.grammarRuleOpenLesson(rule.id)),
              label:
                  (learnt
                          ? 'path.review'
                          : status.correct > 0
                          ? 'path.continue'
                          : 'grammar.open_lesson')
                      .tr(),
              onPressed: () => context.push('/grammar/${rule.id}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Text(title, style: PondText.title.copyWith(color: PondPalette.ink));
}

/// The state of a lesson in words, with a tick once it is [learnt] and a lock
/// while it is [closed].
class _State extends StatelessWidget {
  const _State(this.text, {required this.learnt, this.closed = false});

  final String text;
  final bool learnt;
  final bool closed;

  @override
  Widget build(BuildContext context) {
    final color = learnt ? PondPalette.knownOnPaper : PondPalette.inkSecondary;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          if (learnt || closed) ...[
            Icon(
              learnt ? Icons.check_rounded : Icons.lock_outline_rounded,
              size: 20,
              color: color,
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(text, style: PondText.body.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

/// The progress of a lesson, with its name and percentage.
class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.fraction});

  final String label;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final value = fraction.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: PondText.body.copyWith(color: PondPalette.ink)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  color: PondPalette.knownOnPaper,
                  backgroundColor: PondPalette.innerPaper,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatPercent(context, (value * 100).round()),
                style: PondText.caption.copyWith(
                  color: PondPalette.inkSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Vocabulary that a closed lesson needs: a ring, never the bar of a lesson,
/// with the words known and how many it takes. With [onTap], a framed row that
/// opens the list; without, a plain line.
class _Vocabulary extends StatelessWidget {
  const _Vocabulary({
    super.key,
    required this.name,
    required this.progress,
    required this.minimum,
    this.onTap,
  });

  final String name;
  final PrerequisiteProgress progress;

  /// The share of the words it takes.
  final double minimum;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final PrerequisiteProgress(:known, :total, :fraction) = progress;
    final enough = total > 0 && fraction >= minimum;
    final color = enough
        ? PondPalette.knownOnPaper
        : PondPalette.toStudyOnPaper;
    final detail = total == 0
        ? 'path.vocabulary_empty'.tr()
        : [
            (known == 1 ? 'lists.known_of_one' : 'lists.known_of').tr(
              namedArgs: {'known': '$known', 'total': '$total'},
            ),
            if (!enough)
              'path.words_needed'.tr(
                namedArgs: {'needed': '${progress.needed(minimum)}'},
              ),
          ].join('\n');
    final row = Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          ExcludeSemantics(
            child: SizedBox.square(
              dimension: 28,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: fraction,
                    strokeWidth: 4,
                    color: color,
                    backgroundColor: PondPalette.innerPaper,
                  ),
                  if (enough) Icon(Icons.check_rounded, size: 18, color: color),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  name,
                  style: onTap == null
                      ? PondText.body.copyWith(color: PondPalette.ink)
                      : PondText.button.copyWith(color: PondPalette.link),
                ),
                Text(
                  detail,
                  style: PondText.caption.copyWith(
                    color: PondPalette.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null)
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: PondPalette.link,
            ),
        ],
      ),
    );
    if (onTap == null) return row;
    return PondTouch(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(PondRadii.button),
          border: Border.all(color: PondPalette.link, width: 1.5),
        ),
        child: PondInk(color: PondPalette.ink, onTap: onTap, child: row),
      ),
    );
  }
}
