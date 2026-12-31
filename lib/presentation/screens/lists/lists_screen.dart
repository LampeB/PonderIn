import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/failure.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../data/datasources/local/daos/progress_dao.dart'
    show ListProgress;
import '../../../domain/entities/vocabulary_list.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/quiz/quiz_history_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/pond_words.dart';
import '../../widgets/scroll_affordance.dart';
import '../quiz/prepare_session_screen.dart' show listsOfPair;
import 'list_dialogs.dart';
import 'list_study_button.dart';

String _location(VocabularyList list) =>
    '/lists/${Uri.encodeComponent(list.id)}';

/// Lists (docs/design/charte-etang.md): the list studied last in the current
/// pair as a large card that starts its session, the others as rows with their
/// progress.
class ListsScreen extends ConsumerWidget {
  const ListsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lists = ref.watch(myListsProvider);
    final recent = ref.watch(recentlyStudiedListIdsProvider);
    final progress = ref.watch(listProgressProvider);
    // The progress or the history may fail: the lists are shown without them.
    final loading = lists.isLoading || recent.isLoading || progress.isLoading;
    final failed = !loading && lists.hasError;
    final items = loading || failed
        ? null
        : orderByRecentStudy(
            lists.requireValue,
            (list) => list.id,
            recent.valueOrNull,
          );
    final empty = items != null && items.isEmpty;
    final current = items == null || empty
        ? null
        : listsOfPair(ref.watch(defaultPairProvider), items).firstOrNull ??
              items.first;
    final others = [
      for (final list in items ?? const <VocabularyList>[])
        if (list.id != current?.id) list,
    ];

    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    final create = PondOutlineButton(
      key: const ValueKey(WidgetKeys.listsFab),
      label: 'lists.fab_new'.tr(),
      icon: Icons.add_rounded,
      color: PondPalette.of(context).onWater,
      onPressed: () => showCreateListDialog(context, ref),
    );

    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenLists),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // The button stays in reach, unless it would hide the lists.
              final pinned =
                  constraints.maxHeight >=
                  400 * MediaQuery.textScalerOf(context).scale(16) / 16;
              final page = ScrollAffordance.slivers(
                hint: 'v3.scroll_hint'.tr(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                slivers: [
                  box(_Header(onImport: () => _importList(context, ref))),
                  if (loading || failed)
                    box(
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: PondReading(
                          loading: loading,
                          message:
                              (loading
                                      ? 'v3.lists_loading'
                                      : 'lists.error_loading')
                                  .tr(),
                          retryKey: const ValueKey(WidgetKeys.listsRetry),
                          onRetry: () => ref.invalidate(myListsProvider),
                          onWater: true,
                        ),
                      ),
                    ),
                  if (empty)
                    box(
                      _NoList(
                        onCreate: () => showCreateListDialog(context, ref),
                      ),
                    ),
                  if (current != null)
                    box(
                      _CurrentList(
                        key: ValueKey(current.id),
                        list: current,
                        progress: progress.valueOrNull?[current.id],
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  SliverList.builder(
                    itemCount: others.length,
                    itemBuilder: (_, i) => _ListRow(
                      key: ValueKey(others[i].id),
                      list: others[i],
                      progress: progress.valueOrNull?[others[i].id],
                    ),
                  ),
                  if (!pinned && !empty) ...[
                    const SliverToBoxAdapter(child: SizedBox(height: 16)),
                    box(create),
                  ],
                ],
              );
              // One shape, pinned or not: the page keeps its scroll when a
              // keyboard takes the room.
              return Column(
                children: [
                  Expanded(child: page),
                  if (pinned && !empty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: create,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _importList(BuildContext context, WidgetRef ref) async {
    final isCurrent = captureListSession(context, ref);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref.read(listActionsProvider.notifier).importList();
    if (result == null || !isCurrent()) return;
    if (result.isFailure) {
      final error = result.exceptionOrNull;
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (error) {
            ImportException(reason: ImportFailureReason.tooLarge) =>
              'lists.import_error_too_large'.tr(),
            ImportException(reason: ImportFailureReason.pickerUnavailable) =>
              'lists.import_error_picker'.tr(),
            ImportException(reason: ImportFailureReason.unreadable) =>
              'lists.import_error_unreadable'.tr(),
            ImportException(reason: ImportFailureReason.notAnExport) =>
              'lists.import_error_not_export'.tr(),
            ImportException(reason: ImportFailureReason.saveFailed) =>
              'lists.import_error_save'.tr(),
            // Never the exception's raw message.
            _ => 'lists.import_snackbar_error_fallback'.tr(),
          }),
        ),
      );
    } else {
      final list = result.valueOrNull!;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '"${list.name}" ${'lists.import_snackbar_success'.tr(namedArgs: {'wordCount': list.wordCount.toString()})}',
          ),
        ),
      );
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 4, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: PondLink(
            key: const ValueKey(WidgetKeys.listsImport),
            label: 'lists.menu_import'.tr(),
            onPressed: onImport,
            onWater: true,
          ),
        ),
        Semantics(
          header: true,
          child: Text(
            'lists.title'.tr(),
            style: PondText.display.copyWith(
              color: PondPalette.of(context).onWater,
            ),
          ),
        ),
      ],
    ),
  );
}

/// The large card: the list of the moment, and the button that studies it.
class _CurrentList extends StatelessWidget {
  const _CurrentList({super.key, required this.list, required this.progress});

  final VocabularyList list;

  /// Null: it could not be read.
  final ListProgress? progress;

  @override
  Widget build(BuildContext context) {
    void open() => context.push(_location(list));
    final progress = this.progress;
    final total = progress?.total ?? list.wordCount;
    // The arrow beside it says the same to a screen reader.
    final about = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: open,
      excludeFromSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HangulText(list.name, style: PondText.title),
          Text(
            '${total > 0 && progress != null ? knownAndToStudy(progress.known, total) : wordCountLabel(total)}'
            ' · ${_pair(list)}',
            style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
          ),
        ],
      ),
    );
    final view = IconButton(
      key: const ValueKey(WidgetKeys.listsViewCurrent),
      tooltip: 'lists.view'.tr(),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        padding: const EdgeInsets.all(8),
        visualDensity: VisualDensity.standard,
      ),
      onPressed: open,
      icon: const PondArrow(onPaper: true),
    );
    return PondCard(
      key: const ValueKey(WidgetKeys.listsCurrent),
      tilted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            // With large text, a long word of the name needs the whole width.
            builder: (context, constraints) =>
                isTooNarrow(context, constraints.maxWidth, needed: 200)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      about,
                      Align(alignment: Alignment.centerRight, child: view),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: about),
                      view,
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          if (total > 0 && progress != null) ...[
            PondShareBar(known: progress.known, total: total, onPaper: true),
            const SizedBox(height: 12),
          ],
          if (total == 0)
            PondMainButton(
              key: const ValueKey(WidgetKeys.listStudy),
              label: 'v3.add_words'.tr(),
              onPressed: open,
            )
          else
            ListStudyButton(list: list, known: progress?.known, total: total),
        ],
      ),
    );
  }
}

String _pair(VocabularyList list) =>
    '${list.langA.toUpperCase()} → ${list.langB.toUpperCase()}';

class _ListRow extends StatelessWidget {
  const _ListRow({super.key, required this.list, required this.progress});

  final VocabularyList list;

  /// Null: it could not be read.
  final ListProgress? progress;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    final progress = this.progress;
    final total = progress?.total ?? list.wordCount;
    final started = progress != null && progress.started && total > 0;
    final detail = started
        ? (progress.known == 1 ? 'lists.known_of_one' : 'lists.known_of').tr(
            namedArgs: {'known': '${progress.known}', 'total': '$total'},
          )
        : [
            wordCountLabel(total),
            if (progress != null && total > 0) 'lists.not_started'.tr(),
          ].join(', ');
    return PondRow(
      onTap: () => context.push(_location(list)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HangulText(list.name, style: PondText.title, color: onWater),
                Text(
                  '$detail · ${_pair(list)}',
                  style: PondText.caption.copyWith(color: onWater),
                ),
                if (started) ...[
                  const SizedBox(height: 8),
                  PondShareBar(known: progress.known, total: total),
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

class _NoList extends StatelessWidget {
  const _NoList({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => PondCard(
    tilted: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'lists.empty_title'.tr(),
          style: PondText.headline.copyWith(color: PondPalette.ink),
        ),
        const SizedBox(height: 8),
        Text(
          'lists.empty_subtitle'.tr(),
          style: PondText.body.copyWith(color: PondPalette.inkSecondary),
        ),
        const SizedBox(height: 16),
        PondMainButton(
          key: const ValueKey(WidgetKeys.listsFab),
          label: 'lists.empty_button'.tr(),
          onPressed: onCreate,
        ),
      ],
    ),
  );
}
