import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_history_provider.dart';
import '../../providers/quiz/quiz_provider.dart' show QuizDirectionChoice;
import '../../widgets/pond_card.dart';
import '../../widgets/pond_settings.dart';
import '../../widgets/quiz_mode_label.dart';
import '../quiz/quiz_summary.dart';
import 'sessions_screen.dart' show sessionDay;

/// The summary of a session of the history, as it was at its end.
class PastSessionScreen extends ConsumerWidget {
  const PastSessionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(quizHistoryProvider);
    final session = history.valueOrNull
        ?.where((session) => session.id == sessionId)
        .firstOrNull;
    if (session == null) {
      return PondSubpage(
        screenKey: WidgetKeys.screenPastSession,
        title: 'sessions.title'.tr(),
        slivers: [
          SliverToBoxAdapter(
            child: history.hasValue
                ? Text(
                    'sessions.gone'.tr(),
                    style: PondText.body.copyWith(
                      color: PondPalette.of(context).onWater,
                    ),
                  )
                : PondReading(
                    loading: !history.hasError,
                    message:
                        (history.hasError
                                ? 'sessions.error'
                                : 'sessions.loading')
                            .tr(),
                    onRetry: () => ref.invalidate(quizHistoryProvider),
                    onWater: true,
                  ),
          ),
        ],
      );
    }
    final direction = switch (session.direction) {
      QuizDirectionChoice.frToKo => 'sessions.direction_list',
      QuizDirectionChoice.koToFr => 'sessions.direction_reverse',
      QuizDirectionChoice.both => 'sessions.direction_both',
    };
    return QuizSummary(
      title: session.listName,
      detail: [
        sessionModeName(session.mode),
        direction.tr(),
        sessionDay(session.completedAt),
      ].join(' · '),
      note: session.words == null ? 'sessions.words_not_kept'.tr() : null,
      correct: session.correctCount,
      total: session.cardCount,
      toStudy: session.words?.toStudy ?? const [],
      known: session.words?.known ?? const [],
      notSaved: false,
      onDone: () => context.canPop() ? context.pop() : context.go('/sessions'),
    );
  }
}
