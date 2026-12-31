import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../design/v3/v3_tokens.dart';
import '../../navigation/shell_route_visibility.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/quiz_mode_label.dart';
import '../../widgets/scroll_affordance.dart';

/// Whether no other screen or sheet covers the set-up. A build that reads it
/// runs again when that changes.
bool isSessionSetupVisible(BuildContext context) =>
    (ModalRoute.isCurrentOf(context) ?? true) &&
    (ShellRouteVisibility.routeOf(context)?.isCurrent ?? true);

/// The page where a session is prepared, for vocabulary
/// (`PrepareSessionScreen`) and for a lesson (`StartSessionScreen`): the way
/// out and the start [footer] stay in reach, the [cards] scroll.
class SessionSetup extends StatelessWidget {
  const SessionSetup({
    super.key,
    required this.pair,
    required this.cards,
    required this.footer,
  });

  final (String, String) pair;
  final List<Widget> cards;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenStartSession),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (context.canPop())
                      IconButton(
                        tooltip: 'common.close'.tr(),
                        color: palette.onWater,
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.close_rounded),
                      )
                    else
                      const SizedBox.square(dimension: 48),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '${pair.$1.toUpperCase()} → ${pair.$2.toUpperCase()}',
                          style: PondText.label.copyWith(
                            color: palette.onWater,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ScrollAffordance(
                  hint: 'v3.scroll_hint'.tr(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Semantics(
                          header: true,
                          child: Text(
                            'prepare.title'.tr(),
                            style: PondText.display.copyWith(
                              color: palette.onWater,
                            ),
                          ),
                        ),
                      ),
                      for (final card in cards) ...[
                        const SizedBox(height: 16),
                        card,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: footer,
          ),
        ),
      ),
    );
  }
}

/// The button that starts the session, with the number of [cards] it gives.
class SessionStartButton extends StatelessWidget {
  const SessionStartButton({super.key, this.cards, this.onPressed});

  final int? cards;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PondMainButton(
    key: const ValueKey(WidgetKeys.startSessionStart),
    label: cards == null
        ? 'start_session.start'.tr()
        : (cards == 1
                  ? 'start_session.start_with_count_one'
                  : 'start_session.start_with_count')
              .tr(namedArgs: {'count': '$cards'}),
    onPressed: onPressed,
  );
}

class SetupLabel extends StatelessWidget {
  const SetupLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: PondText.label.copyWith(color: PondPalette.action));
}

class SetupHeading extends StatelessWidget {
  const SetupHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: PondText.title.copyWith(color: PondPalette.ink)),
  );
}

/// What the session studies. The whole card opens the choice.
class SessionSourceCard extends StatelessWidget {
  const SessionSourceCard({
    super.key,
    required this.label,
    required this.name,
    required this.reading,
    required this.onTap,
  });

  final String label;
  final String name;

  /// Shown under the name while the source cannot be read.
  final Widget? reading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PondCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PondInk(
          key: const ValueKey(WidgetKeys.startSource),
          color: PondPalette.ink,
          onTap: onTap,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SetupLabel(label),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      style: PondText.title.copyWith(color: PondPalette.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const PondArrow(onPaper: true),
            ],
          ),
        ),
        if (reading case final reading?) ...[
          const SizedBox(height: 8),
          reading,
        ],
      ],
    ),
  );
}

/// How to answer: one mode among four. A mode in [closed] cannot be chosen and
/// shows why.
class SessionModeCard extends StatelessWidget {
  const SessionModeCard({
    super.key,
    required this.selected,
    required this.onSelected,
    this.closed = const {},
  });

  final QuizMode? selected;
  final ValueChanged<QuizMode> onSelected;
  final Map<QuizMode, String> closed;

  @override
  Widget build(BuildContext context) => PondCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetupLabel('prepare.mode'.tr()),
        for (final mode in const [
          QuizMode.flashcard,
          QuizMode.typing,
          QuizMode.voice,
          QuizMode.handsFree,
        ])
          PondChoice(
            key: ValueKey(WidgetKeys.startQuizType(mode.name)),
            label: sessionModeName(mode),
            hint:
                closed[mode] ??
                switch (mode) {
                  QuizMode.flashcard => 'prepare.mode_flashcard_hint',
                  QuizMode.typing => 'prepare.mode_typing_hint',
                  QuizMode.voice => 'prepare.mode_voice_hint',
                  QuizMode.handsFree => 'prepare.mode_hands_free_hint',
                }.tr(),
            selected: selected == mode,
            onTap: closed.containsKey(mode) ? null : () => onSelected(mode),
          ),
      ],
    ),
  );
}

/// The number of cards, under its heading.
class SessionCountChoices extends StatelessWidget {
  const SessionCountChoices({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SetupHeading('prepare.count'.tr()),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final count in const [10, 20, 50, 100])
            _CountChoice(
              key: ValueKey(WidgetKeys.startCount(count)),
              count: count,
              selected: selected == count,
              onTap: () => onSelected(count),
            ),
        ],
      ),
    ],
  );
}

class _CountChoice extends StatelessWidget {
  const _CountChoice({
    super.key,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? PondPalette.ink : Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(V3Radii.button),
          side: BorderSide(color: PondPalette.inkSecondary),
        ),
        child: PondInk(
          color: selected ? PondPalette.innerPaper : PondPalette.ink,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                '$count',
                style: PondText.button.copyWith(
                  color: selected ? PondPalette.innerPaper : PondPalette.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
