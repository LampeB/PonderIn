import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/number_format.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/utils/streak.dart' show civilDate;
import '../../../core/widget_keys.dart';
import '../../../data/datasources/local/daos/progress_dao.dart' show PondWord;
import '../../providers/grammar/grammar_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/pond_words.dart';
import '../../widgets/scroll_affordance.dart';
import 'pond_pads.dart';

/// The Pond (docs/design/charte-etang.md): one leaf per word of the current
/// language pair, under the name of its list, or per grammar rule of the
/// language studied. Touching a leaf names it on the card at the bottom.
class PondScreen extends ConsumerStatefulWidget {
  const PondScreen({super.key});

  @override
  ConsumerState<PondScreen> createState() => _PondScreenState();
}

/// What the card says of a leaf.
typedef _Leaf = ({
  String id,
  bool known,
  String name,
  String? under,
  String state,
  String? where,
});

/// The leaves that follow each other in the pond: those of one list, or every
/// rule.
typedef _Group = ({String? name, int start, List<_Leaf> leaves});

class _PondScreenState extends ConsumerState<PondScreen> {
  var _kind = PadKind.word;

  /// The leaf touched last in each pond.
  final _touched = <PadKind, String>{};

  void _touch(BuildContext pad, String id) {
    setState(() => _touched[_kind] = id);
    // The card may grow over the leaf.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!pad.mounted) return;
      Scrollable.ensureVisible(
        pad,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final pair = ref.watch(defaultPairProvider);
    final words = _kind == PadKind.word;
    // While a pond is read again, its leaves stay in place.
    final AsyncValue<List<Object>> read = words
        ? ref.watch(pondWordsProvider(pair))
        : ref.watch(ruleStatusesProvider(pair.$2));
    final groups = switch (read.valueOrNull) {
      final List<PondWord> words => _lists(words),
      final List<RuleStatus> rules => <_Group>[
        (
          name: null,
          start: 0,
          leaves: [for (final (i, rule) in rules.indexed) _rule(i, rule)],
        ),
      ],
      _ => null,
    };
    final leaves = groups?.expand((group) => group.leaves).toList();
    final touched = leaves
        ?.where((leaf) => leaf.id == _touched[_kind])
        .firstOrNull;
    final onWater = PondPalette.of(context).onWater;

    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenPond),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                Expanded(
                  child: ScrollAffordance.slivers(
                    hint: 'v3.scroll_hint'.tr(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    slivers: [
                      SliverToBoxAdapter(
                        child: _Header(
                          pair: pair,
                          kind: _kind,
                          known: leaves?.where((leaf) => leaf.known).length,
                          total: leaves?.length ?? 0,
                          onKind: (kind) => setState(() => _kind = kind),
                        ),
                      ),
                      if (leaves == null)
                        SliverToBoxAdapter(
                          child: PondReading(
                            loading: read.isLoading,
                            message:
                                (read.isLoading ? 'pond.loading' : 'pond.error')
                                    .tr(),
                            retryKey: const ValueKey(WidgetKeys.pondRetry),
                            onRetry: () => words
                                ? ref.invalidate(pondWordsProvider(pair))
                                : readLessonsAgain(ref, pair.$2),
                            onWater: true,
                          ),
                        )
                      else if (leaves.isEmpty)
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (words ? 'pond.empty' : 'grammar.no_curriculum')
                                    .tr(),
                                style: PondText.body.copyWith(color: onWater),
                              ),
                              if (words)
                                PondLink(
                                  key: const ValueKey(WidgetKeys.pondLists),
                                  label: 'pond.lists'.tr(),
                                  onPressed: () => context.go('/lists'),
                                  onWater: true,
                                ),
                            ],
                          ),
                        )
                      else
                        for (final group in groups!) ...[
                          if (group.name case final name?)
                            SliverToBoxAdapter(
                              child: _ListName(
                                name: name,
                                known: group.leaves
                                    .where((leaf) => leaf.known)
                                    .length,
                                total: group.leaves.length,
                              ),
                            ),
                          SliverGrid.builder(
                            // Every cell is a target of 48 or more.
                            gridDelegate:
                                SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: words ? 60 : 130,
                                  mainAxisExtent: words ? 54 : 112,
                                ),
                            itemCount: group.leaves.length,
                            itemBuilder: (_, i) =>
                                _pad(group.start + i, group.leaves[i], touched),
                          ),
                        ],
                    ],
                  ),
                ),
                if (leaves != null && leaves.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _Info(
                      leaf: touched,
                      hint: words
                          ? 'pond.touch_word'.tr()
                          : 'pond.touch_rule'.tr(),
                      // The leaves keep more than half of a small screen.
                      maxHeight: constraints.maxHeight * .45,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pad(int index, _Leaf leaf, _Leaf? touched) => Builder(
    builder: (context) => PondPad(
      key: ValueKey(WidgetKeys.pondPad(leaf.id)),
      kind: _kind,
      known: leaf.known,
      index: index,
      label: '${[leaf.name, ?leaf.under].join(', ')}. ${leaf.state}',
      selected: leaf.id == touched?.id,
      onTap: () => _touch(context, leaf.id),
    ),
  );

  /// The words come list by list. Two lists can have the same name.
  List<_Group> _lists(List<PondWord> words) {
    final groups = <_Group>[];
    String? list;
    for (final (i, word) in words.indexed) {
      if (word.listId != list) {
        list = word.listId;
        groups.add((name: word.listName, start: i, leaves: []));
      }
      groups.last.leaves.add(_word(word));
    }
    return groups;
  }

  _Leaf _word(PondWord word) => (
    id: word.id,
    known: word.known,
    name: word.target ?? word.base ?? '',
    under: word.target == null ? null : word.base,
    state: word.known
        ? [
            'list_detail.word_known'.tr(),
            if (word.nextReview case final next?) _review(next),
          ].join(', ')
        : 'list_detail.word_to_study'.tr(),
    where: word.listName,
  );

  _Leaf _rule(int index, RuleStatus status) {
    final known = status.availability == RuleAvailability.mastered;
    return (
      id: status.rule.id,
      known: known,
      name: status.rule.title(uiLocaleCode(context)),
      // Every lesson belongs to Level 1, as on the Path.
      under: 'pond.lesson'.tr(namedArgs: {'n': '${index + 1}', 'level': '1'}),
      state: (known ? 'pond.rule_known' : 'pond.rule_to_study').tr(),
      where: null,
    );
  }

  /// A card is due from the start of the day of its review.
  String _review(DateTime next) {
    final days = civilDate(
      next.toLocal(),
    ).difference(civilDate(DateTime.now())).inDays;
    return switch (days) {
      <= 0 => 'pond.review_today'.tr(),
      1 => 'pond.review_tomorrow'.tr(),
      _ => 'pond.review_in'.tr(
        namedArgs: {'count': formatCount(context, days)},
      ),
    };
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.pair,
    required this.kind,
    required this.known,
    required this.total,
    required this.onKind,
  });

  final (String, String) pair;
  final PadKind kind;

  /// Null: not read.
  final int? known;
  final int total;
  final ValueChanged<PadKind> onKind;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    final words = kind == PadKind.word;
    final known = this.known;
    Widget figure(String key, int count, {required bool known}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PondPadSign(kind: kind, known: known),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            key.tr(namedArgs: {'count': formatCount(context, count)}),
            style: PondText.button.copyWith(
              color: known ? palette.known : palette.toStudy,
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${pair.$1.toUpperCase()} → ${pair.$2.toUpperCase()}',
            style: PondText.label.copyWith(color: palette.onWater),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text(
              (words ? 'pond.words_title' : 'pond.rules_title').tr(),
              style: PondText.headline.copyWith(color: palette.onWater),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _KindButton(
                key: const ValueKey(WidgetKeys.pondWords),
                label: 'pond.words'.tr(),
                selected: words,
                onTap: () => onKind(PadKind.word),
              ),
              _KindButton(
                key: const ValueKey(WidgetKeys.pondRules),
                label: 'pond.rules'.tr(),
                selected: !words,
                onTap: () => onKind(PadKind.rule),
              ),
            ],
          ),
          if (known != null && total > 0) ...[
            const SizedBox(height: 12),
            Text(
              (words ? 'pond.words_explained' : 'pond.rules_explained').tr(),
              style: PondText.body.copyWith(color: palette.onWater),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 24,
              runSpacing: 4,
              children: [
                figure(
                  words ? 'pond.words_known' : 'pond.rules_known',
                  known,
                  known: true,
                ),
                figure('pond.to_study', total - known, known: false),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The name of a list above its leaves, and how many of its words are known.
class _ListName extends StatelessWidget {
  const _ListName({
    required this.name,
    required this.known,
    required this.total,
  });

  final String name;
  final int known, total;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: MergeSemantics(
        child: Semantics(
          header: true,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(name, style: PondText.button.copyWith(color: onWater)),
              Text(
                (known == 1 ? 'lists.known_of_one' : 'lists.known_of').tr(
                  namedArgs: {
                    'known': formatCount(context, known),
                    'total': formatCount(context, total),
                  },
                ),
                style: PondText.caption.copyWith(color: onWater),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the two ponds: filled when it is on display, outlined otherwise.
class _KindButton extends StatelessWidget {
  const _KindButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: PondTouch(
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            // The pair of the tab bar, readable both ways.
            backgroundColor: selected ? palette.onWater : null,
            foregroundColor: selected ? palette.tabBar : palette.onWater,
            side: BorderSide(color: palette.onWater, width: 1.5),
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: const StadiumBorder(),
            textStyle: PondText.button,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

/// What the leaf touched last is, or the [hint] that a leaf can be touched.
class _Info extends StatelessWidget {
  const _Info({
    required this.leaf,
    required this.hint,
    required this.maxHeight,
  });

  final _Leaf? leaf;
  final String hint;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final leaf = this.leaf;
    final caption = PondText.caption.copyWith(color: PondPalette.inkSecondary);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: PondCard(
        key: const ValueKey(WidgetKeys.pondInfo),
        child: Semantics(
          // The review and the list of a leaf are told here only. The label
          // stands on the live region itself: its change is what is announced.
          container: true,
          liveRegion: true,
          label: leaf == null
              ? hint
              : [
                  [leaf.name, ?leaf.under].join(', '),
                  leaf.state,
                  ?leaf.where,
                ].join('. '),
          excludeSemantics: true,
          child: SingleChildScrollView(
            // Each leaf is shown from its top.
            key: ValueKey(leaf?.id),
            child: SizedBox(
              width: double.infinity,
              child: leaf == null
                  ? Text(
                      hint,
                      style: PondText.body.copyWith(
                        color: PondPalette.inkSecondary,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PondWordRow(
                          target: leaf.name,
                          base: leaf.under ?? '',
                          known: leaf.known,
                          sayState: false,
                          stacked: true,
                        ),
                        Text(
                          leaf.state,
                          style: caption.copyWith(
                            color: leaf.known
                                ? PondPalette.knownOnPaper
                                : PondPalette.toStudyOnPaper,
                          ),
                        ),
                        if (leaf.where case final where?)
                          Text(where, style: caption),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
