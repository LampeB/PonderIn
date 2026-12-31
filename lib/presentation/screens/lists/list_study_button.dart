import 'dart:async' show unawaited;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widget_keys.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../navigation/shell_route_visibility.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../providers/quiz/session_choices_provider.dart';
import '../../widgets/pond_card.dart';

/// "24 mots".
String wordCountLabel(int count) =>
    '$count ${(count == 1 ? 'lists.list_word_count_one' : 'lists.list_word_count_other').tr()}';

/// "17 mots connus, 7 à étudier".
String knownAndToStudy(int known, int total) =>
    (known == 1 ? 'lists.known_and_study_one' : 'lists.known_and_study').tr(
      namedArgs: {'known': '$known', 'study': '${total - known}'},
    );

/// The one button that studies [list]: its words to study, or all of them once
/// they are known, asked both ways, in the last mode used. It says what it
/// starts.
class ListStudyButton extends ConsumerStatefulWidget {
  const ListStudyButton({
    super.key,
    required this.list,
    required this.known,
    required this.total,
  });

  final VocabularyList list;

  /// Null: the known words could not be read.
  final int? known;
  final int total;

  @override
  ConsumerState<ListStudyButton> createState() => _ListStudyButtonState();
}

class _ListStudyButtonState extends ConsumerState<ListStudyButton> {
  /// More cards than the words named by the button can have: none is left out.
  static const _allCards = 100;

  /// A session is opening: a second tap opens no other.
  bool _starting = false;

  Future<void> _start({required bool toStudyOnly, required int cards}) async {
    if (_starting) return;
    _starting = true;
    final choices = await ref.read(sessionChoicesProvider.future);
    if (!mounted) return;
    final list = widget.list;
    unawaited(
      context.push(
        '/quiz',
        extra: QuizArgs(
          source: QuizSource.list,
          listId: list.id,
          mode: choices.mode,
          direction: QuizDirectionChoice.both,
          cardLimit: cards,
          distinctCardsOnly: true,
          toStudyOnly: toStudyOnly,
          langA: list.langA,
          langB: list.langB,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        (ShellRouteVisibility.routeOf(context)?.isCurrent ?? true);
    if (!visible) _starting = false;
    final known = widget.known;
    final toStudy = known == null ? 0 : widget.total - known;
    // Each word gives two cards, one each way.
    final asked = toStudy > 0 ? toStudy : widget.total;
    final whole = asked * 2 <= defaultSessionCount;
    return PondMainButton(
      key: const ValueKey(WidgetKeys.listStudy),
      label: switch (asked) {
        _ when whole && known == widget.total => 'lists.review_all'.tr(),
        1 when whole => 'lists.study_words_one'.tr(),
        _ when whole => 'lists.study_words'.tr(
          namedArgs: {'count': '$asked'},
        ),
        _ => 'lists.study_cards'.tr(
          namedArgs: {'count': '$defaultSessionCount'},
        ),
      },
      onPressed: () => _start(
        toStudyOnly: toStudy > 0,
        cards: toStudy > 0 && whole ? _allCards : defaultSessionCount,
      ),
    );
  }
}
